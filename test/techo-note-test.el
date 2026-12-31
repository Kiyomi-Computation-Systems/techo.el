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
(require 'org-archive)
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

;; Org's ID table is the suite's, never a person's (R12, slice M4b3):
;; Org's archive puts IDs in it.
(require 'org-id)
(setq org-id-locations-file (expand-file-name "techo-no-such-directory/org-id-locations"
                                              temporary-file-directory))

;; The prototype, to hold the port to.  Its names are techo-body-*.
(load (expand-file-name "../.plans/body-contract.el" techo-note-test-directory)
      nil t)
(declare-function techo-body-project "body-contract" (text &optional config))
(declare-function techo-body-inject "body-contract"
                  (text value &optional config))
(declare-function techo-body-merge "body-contract" (base local remote))
(declare-function techo-body-org-type-p "body-contract" (type))
(declare-function techo-body-contact-problems "body-contract" (props base))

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
   ;; A body that is not Org, in the slice since M3d1.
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
    "#+title: t\n* Log\n:LOGBOOK:\n- Note taken on [2026-12-01 Tue 10:00]\n:END:\n")
   ;; Links, read since slice M3d3: a member listed twice is one.
   (concat
    (techo-note-test-drawer
     (concat ":TECHO_MENTIONS: [\"019ae000-0000-7000-8000-000000000009\", "
             "\"019ae000-0000-7000-8000-000000000008\", \"019ae000-0000-7000-8000-000000000009\"]"))
    "x\n")
   (concat
    (techo-note-test-drawer
     ":TECHO_BLOCKS: [\"019ae000-0000-7000-8000-000000000005\"]"
     ":TECHO_MENTIONS: []"
     ":TECHO_RELATED: [\"019ae000-0000-7000-8000-000000000006\"]"
     ":TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000005]]")
    "x\n"))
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
Then its link sets, each that lists a node, a sorted list, as the
port's value has them (slice M3d3): the prototype's are vectors, each
there empty or not.  Its parent last, when it has one, as the port's
value has it (slice M3b3)."
  (append (cl-loop for key in techo-note-test-fields append
                   (list key (plist-get value key)))
          (cl-loop for key in '(:mentions :related :blocks)
                   for set = (plist-get value key)
                   when (> (length set) 0)
                   append (list key (sort (delete-dups (append set nil)) #'string<)))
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
  "A text the slice cannot write back is refused, naming what it holds.
A body that is not Org is in the slice since M3d1, and links since
M3d3: read into the value, for the shell to refuse till M3d4."
  (should (equal (mapcar (lambda (text)
                           (plist-get (techo-note-project text) :detail))
                         (seq-subseq techo-note-test-texts 13 15))
                 '(title-not-first "TECHO_ID")))
  (should (equal (techo-note-project (nth 15 techo-note-test-texts))
                 (list :value (list :id "019ae000-0000-7000-8000-000000000002" :kind "note"
                                    :title "" :body "x\n" :content-type :keep
                                    :tags :keep :props nil
                                    :related '("019ae000-0000-7000-8000-000000000007")))))
  (should (equal (techo-note-project (nth 16 techo-note-test-texts))
                 (list :value (list :id "019ae000-0000-7000-8000-000000000002" :kind "note"
                                    :title "" :body "# Hi\n" :content-type "text/markdown"
                                    :tags :keep :props nil)))))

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

(ert-deftest techo-note-test-the-id-a-parent-line-holds-is-read-whatever-it-is ()
  "The ID in a TECHO_PARENT value, as written: a link's, or the whole value.
An Org ID of any form too, which names no node (slice M4c2)."
  (dolist (id (list "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11" "winter" techo-note-test-parent
                    (upcase techo-note-test-parent)))
    (dolist (form '("%s" "[[id:%s]]" "[[id:%s][Winter edition]]"))
      (should (equal (list form (techo-note-parent-written (format form id))) (list form id)))))
  (should (equal (list (techo-note-parent-written nil) (techo-note-parent-written "")) '(nil nil))))

(ert-deftest techo-note-test-a-parent-line-s-value-is-read-as-written ()
  "The value of a node's own TECHO_PARENT line, refused by the contract or not.
Never one of a drawer in its body, nor one of a drawer Org does not read."
  (dolist (case '((":TECHO_PARENT: winter" "winter") (":TECHO_PARENT:" "") (nil nil)
                  (":techo_parent: [[id:x][A b]]" "[[id:x][A b]]")))
    (let ((text (techo-note-test-parented (car case))))
      (should (equal (list case (techo-note-parent-value text 'file)) (list case (cadr case))))
      (should (equal (list case (techo-note-parent-value (concat "* TODO Milk\n" text) 'heading))
                     (list case (cadr case))))))
  (should-not (techo-note-parent-value
               (concat (techo-note-test-parented nil)
                       "* Inner\n:PROPERTIES:\n:TECHO_PARENT: winter\n:END:\n")
               'file))
  (should-not (techo-note-parent-value "#+title: Plain\n" 'file)))

(defconst techo-note-test-parent-changes
  (let* ((other "019ae000-0000-7000-8000-0000000000f0")
         (line (concat ":TECHO_PARENT: [[id:" other "][Spring]]")))
    (list (list nil other "Spring" line)
          (list (concat ":TECHO_PARENT: [[id:" techo-note-test-parent "][Old]]") other "Spring" line)
          (list (concat ":TECHO_PARENT: " techo-note-test-parent) other nil
                (concat ":TECHO_PARENT: [[id:" other "]]"))
          ;; Its indentation and its key's case stay.
          (list (concat "  :Techo_Parent: " techo-note-test-parent) other "Spring"
                (concat "  :Techo_Parent: [[id:" other "][Spring]]"))
          (list ":TECHO_PARENT:" other "Spring" line)
          ;; An Org ID there, which the contract refuses.
          (list ":TECHO_PARENT: [[id:1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11][Spring]]" other "Spring"
                line)
          (list ":TECHO_PARENT: winter" nil nil nil)
          (list (concat ":TECHO_PARENT: " techo-note-test-parent) nil nil nil)))
  "(LINE PARENT TITLE NEW): a drawer's line, the parent asked for, the line then.")

(ert-deftest techo-note-test-a-parent-line-is-changed-alone ()
  "One node's TECHO_PARENT line is made PARENT's, every other byte kept (M4c2).
In its place, or last in the drawer when there was none; the top level
takes it out.  What it held need not have been a parent."
  (pcase-dolist (`(,line ,parent ,title ,new) techo-note-test-parent-changes)
    (dolist (after '("" ":CATEGORY:   mine  \n:TECHO_TAGS: [ \"b\",\"a\" ]\n"))
      (cl-flet ((text (line) (string-replace
                              ":END:\n" (concat after ":END:\n")
                              (techo-note-test-parented line))))
        ;; With no line before, the new one goes after the others.
        (let ((want (if (or line (null new)) (text new)
                      (string-replace ":END:\n" (concat after new "\n:END:\n")
                                      (techo-note-test-parented nil)))))
          (should (equal (list line after (techo-note-with-parent (text line) 'file parent title))
                         (list line after (list :text want)))))))))

(ert-deftest techo-note-test-a-heading-s-parent-line-is-changed-alone ()
  "A Task's subtree takes it in its own drawer, its headings and their drawers kept."
  (pcase-dolist (`(,line ,parent ,title ,new) techo-note-test-parent-changes)
    (cl-flet ((task (line)
                (concat "** TODO [#A] Milk  :home:\nDEADLINE: <2026-12-04 Fri +1w>\n:PROPERTIES:\n"
                        ":ID: 019ae000-0000-7000-8000-000000000002\n:TECHO_KIND: task\n"
                        (if line (concat line "\n") "")
                        ":END:\nWords.\n*** Inner\n:PROPERTIES:\n:TECHO_PARENT: winter\n:END:\n")))
      (should (equal (list line (techo-note-with-parent (task line) 'heading parent title))
                     (list line (list :text (task new))))))))

(ert-deftest techo-note-test-a-line-that-names-the-parent-already-keeps-its-bytes ()
  "Asked for the parent it has, a node's text is the same, its description too.
So is one at the top level asked for the top level, an empty line kept."
  (dolist (line (list (concat ":TECHO_PARENT: [[id:" techo-note-test-parent "][My own words]]")
                      (concat ":TECHO_PARENT: " (upcase techo-note-test-parent))))
    (let ((text (techo-note-test-parented line)))
      (should (equal (list line (techo-note-with-parent text 'file techo-note-test-parent "Spring"))
                     (list line (list :text text))))))
  (dolist (line '(nil ":TECHO_PARENT:"))
    (let ((text (techo-note-test-parented line)))
      (should (equal (list line (techo-note-with-parent text 'file nil))
                     (list line (list :text text)))))))

(ert-deftest techo-note-test-no-parent-line-goes-where-the-node-does-not-read ()
  "A text that is no node by itself is given back as no text, with its rule.
A second TECHO_PARENT line is the drawer's fault, not one to choose from.
A pair is read under its config, as every projection is."
  (let ((parent techo-note-test-parent) (org-id "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11"))
    (pcase-dolist (`(,text ,rule)
                   `(("#+title: Plain\n" not-managed)
                     (,(techo-note-test-parented ":TECHO_PARENT: winter\n:TECHO_PARENT: spring")
                      property-invalid)
                     (,(techo-note-test-parented ":TECHO_TAGS: work, home") tags-invalid)))
      (let ((new (techo-note-with-parent text 'file parent "Spring")))
        (should (equal (list text (plist-get new :refused) (plist-get new :text))
                       (list text rule nil)))))
    (let ((pair (string-replace ":ID: " (concat ":ID: " org-id "\n:TECHO_ID: ")
                                (techo-note-test-parented nil))))
      (should (equal (plist-get (techo-note-with-parent pair 'file parent "Spring") :refused)
                     'outside-slice))
      (should (equal (techo-note-with-parent pair 'file parent "Spring" nil '(:any-pair t))
                     (list :text (string-replace
                                  ":END:\n" (concat ":TECHO_PARENT: [[id:" parent "][Spring]]\n:END:\n")
                                  pair)))))))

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
  "Anchors past both bounds refuse the write: the tables' and the edit's.
Myers' diff matches them first, of the lines left once those common at
either end are taken out, within `techo-note-anchor-max-distance'
lines removed and added; past that, the line tables do, within
`techo-note-merge-cells' cells (slices M3c8d, M3c8e).  Within
either the body is written; past both, refused, `unrepresentable', the
detail `:too-large', and no text given.  A Note with no local text
needs no anchors, and takes a body whatever its size."
  (let* ((old (mapconcat (lambda (n) (format "b%d\n" n)) (number-sequence 1 9) ""))
         (new (mapconcat (lambda (n) (format "r%d\n" n)) (number-sequence 1 9) ""))
         (logged (techo-note-test-note (concat "* H\n" techo-note-test-logbook old)))
         (plain (techo-note-test-note (concat "* H\n" old)))
         (want (techo-note-test-note (concat "* H\n" techo-note-test-logbook new)))
         ;; Nine old lines removed and nine new added, after the heading:
         ;; a table of (9 + 1) * (9 + 1) cells.
         (body (concat "* H\n" new)))
    (let ((techo-note-merge-cells 99) (techo-note-anchor-max-distance 18))
      (should (equal (techo-note-test-written logged body) want)))
    (let ((techo-note-merge-cells 100) (techo-note-anchor-max-distance 17))
      (should (equal (techo-note-test-written logged body) want)))
    (let ((techo-note-merge-cells 99) (techo-note-anchor-max-distance 17))
      (should (equal (techo-note-inject logged (plist-put (copy-sequence
                                                          (plist-get (techo-note-project logged)
                                                                     :value))
                                                         :body body))
                     '(:refused unrepresentable :detail :too-large)))
      (should (equal (techo-note-test-written plain body) (techo-note-test-note body))))
    (should (= techo-note-anchor-max-distance 1000))))

(defun techo-note-test-long-note (first last)
  "Return a Note of 2,002 lines after its title, local text in 100 places of it.
FIRST, then 100 sections of 20 lines, each a heading, a LOGBOOK under
it and prose, with blank lines and an item repeated in every section;
then LAST."
  (techo-note-test-note
   (concat first
           (mapconcat (lambda (i)
                        (concat (format "* Section %d\n" i) techo-note-test-logbook
                                (mapconcat (lambda (j)
                                             (pcase (% j 4)
                                               (0 "\n")
                                               (1 "- [ ] the item every section holds\n")
                                               (_ (format "Line %d.%d.\n" i j))))
                                           (number-sequence 1 16) "")))
                      (number-sequence 1 100) "")
           last)))

(ert-deftest techo-note-test-a-long-note-edited-at-both-ends-keeps-its-local-text ()
  "A 2,000-line Note with 100 runs, its first and last lines changed: written.
Each run stays under its heading, the rest of the file as it was.
Within the bound: two lines removed and two added (slice M3c8d).  The
line tables refused it, their cells past a million."
  (let ((old (techo-note-test-long-note "Opening.\n" "Closing.\n"))
        (new (techo-note-test-long-note "Opening, edited.\n" "Closing, edited.\n")))
    (should (= (length (techo-note-test-local old)) 100))
    (should (equal (techo-note-test-written old (techo-note-test-body new)) new))))

(ert-deftest techo-note-test-a-rewrite-the-line-tables-took-is-written ()
  "A rewrite the line tables could match is written, however long its edit.
M3c8d's review: 333 sections, each a heading, a LOGBOOK and two prose
lines; the server's version rewrites every prose line.  That is 1,332
lines removed and added, past `techo-note-anchor-max-distance', but the
tables need fewer cells than `techo-note-merge-cells' and write it:
Myers' diff gives up on it, the tables match it (slice M3c8e), and
each LOGBOOK stays under its heading."
  (let* ((note (lambda (prose logged)
                 (mapconcat (lambda (i)
                              (format "* H%d\n%s%s%d.1\n%s%d.2\n" i
                                      (if logged techo-note-test-logbook "") prose i prose i))
                            (number-sequence 1 333) "")))
         (old (techo-note-test-note (funcall note "p" t)))
         (codes (techo-note--line-codes
                 (mapcar (lambda (body) (vconcat (techo-note--lines body)))
                         (list (techo-note-test-body old) (funcall note "q" nil))))))
    ;; Every prose line removed and added: 666 each way.
    (should (<= (techo-note--cells (car codes) (cadr codes)) techo-note-merge-cells))
    (should (> (* 2 666) techo-note-anchor-max-distance))
    (should (equal (techo-note-test-written old (funcall note "q" nil))
                   (techo-note-test-note (funcall note "q" t))))))

(defun techo-note-test-matched (text body cells distance)
  "Return (RESULT . TABLES): TEXT, a Note's, with BODY written in.
RESULT is what `techo-note-inject' returns with `techo-note-merge-cells'
bound to CELLS and `techo-note-anchor-max-distance' to DISTANCE, nil
leaving either as it is.  TABLES lists the line tables called while it
ran, `techo-note--lcs' and `techo-note--lcs-late', each once."
  (let* ((tables nil)
         (lcs (symbol-function 'techo-note--lcs))
         (lcs-late (symbol-function 'techo-note--lcs-late))
         (value (plist-put (copy-sequence (plist-get (techo-note-project text) :value))
                           :body body)))
    (cl-letf (((symbol-function 'techo-note--lcs)
               (lambda (a b) (cl-pushnew 'techo-note--lcs tables) (funcall lcs a b)))
              ((symbol-function 'techo-note--lcs-late)
               (lambda (a b) (cl-pushnew 'techo-note--lcs-late tables) (funcall lcs-late a b))))
      (let ((techo-note-merge-cells (or cells techo-note-merge-cells))
            (techo-note-anchor-max-distance (or distance techo-note-anchor-max-distance)))
        (cons (techo-note-inject text value) tables)))))

(ert-deftest techo-note-test-anchors-are-myers-then-the-line-tables ()
  "Myers' diff matches the anchors first, the line tables once it gives up.
Within `techo-note-anchor-max-distance' lines removed and added, Myers'
diff matches them and no table is built, within the tables' cells or
past them.  Past that distance and within `techo-note-merge-cells'
cells, the tables match them, so no write they took is refused; past
both, the write is refused, `unrepresentable', the detail `:too-large',
and no table built (slice M3c8e).  Nine lines removed and nine added
after the heading: an edit of 18, a table of (9 + 1) * (9 + 1) cells."
  (let* ((old (mapconcat (lambda (n) (format "b%d\n" n)) (number-sequence 1 9) ""))
         (new (mapconcat (lambda (n) (format "r%d\n" n)) (number-sequence 1 9) ""))
         (logged (techo-note-test-note (concat "* H\n" techo-note-test-logbook old)))
         (want (list :text (techo-note-test-note (concat "* H\n" techo-note-test-logbook new))))
         (body (concat "* H\n" new)))
    ;; Within the distance: within the cells, and past them.
    (should (equal (techo-note-test-matched logged body 100 18) (list want)))
    (should (equal (techo-note-test-matched logged body 99 18) (list want)))
    ;; Past the distance, within the cells.
    (pcase-let ((`(,written . ,tables) (techo-note-test-matched logged body 100 17)))
      (should (equal written want))
      (should (seq-set-equal-p tables '(techo-note--lcs techo-note--lcs-late))))
    ;; Past both.
    (should (equal (techo-note-test-matched logged body 99 17)
                   '((:refused unrepresentable :detail :too-large))))))

(ert-deftest techo-note-test-a-small-edit-to-a-long-note-builds-no-table ()
  "A small edit spread over a long Note is matched by Myers' diff alone.
M3c8e's review: 999 body lines, the first and the last changed, a
LOGBOOK under a heading between them.  The line tables would fill
\(999 + 1) * (999 + 1) cells, within `techo-note-merge-cells', for an
edit of four lines.  Written, the LOGBOOK under its heading, and no
table built."
  (let* ((note (lambda (first last logged)
                 (concat first
                         (mapconcat (lambda (i) (format "Line %d.\n" i)) (number-sequence 1 498) "")
                         "* H\n" (if logged techo-note-test-logbook "")
                         (mapconcat (lambda (i) (format "Line %d.\n" i)) (number-sequence 499 996) "")
                         last)))
         (old (techo-note-test-note (funcall note "Opening.\n" "Closing.\n" t)))
         (body (funcall note "Opening, edited.\n" "Closing, edited.\n" nil))
         (codes (techo-note--line-codes
                 (mapcar (lambda (text) (vconcat (techo-note--lines text)))
                         (list (techo-note-test-body old) body)))))
    (should (= (length (car codes)) 999))
    (should (= (techo-note--cells (car codes) (cadr codes)) (* 1000 1000)))
    (should (<= (* 1000 1000) techo-note-merge-cells))
    (should (equal (techo-note-test-matched old body nil nil)
                   (list (list :text (techo-note-test-note
                                      (funcall note "Opening, edited.\n" "Closing, edited.\n" t))))))))

(defconst techo-note-test-anchor-lines
  ["" "" "" "* Standup" "* Standup" "** Notes" "** Notes" "- item" "Prose." "Done."
   "#+begin_src" "#+end_src"]
  "The few distinct lines the anchors' fuzz builds bodies from, blanks the most.")

(defun techo-note-test-anchor-body (size)
  "Return a vector of SIZE lines drawn from `techo-note-test-anchor-lines'."
  (let ((lines techo-note-test-anchor-lines))
    (vconcat (mapcar (lambda (_) (aref lines (random (length lines))))
                     (make-list size nil)))))

(defun techo-note-test-anchor-edit (lines)
  "Return the vector LINES with up to four random edits made to it.
Each removes a line, adds one, replaces one, repeats a run or swaps
two lines."
  (let ((out (append lines nil)))
    (dotimes (_ (random 5))
      (let ((at (random (1+ (length out))))
            (line (aref techo-note-test-anchor-lines (random (length techo-note-test-anchor-lines)))))
        (setq out
              (pcase (random 5)
                (0 (append (seq-take out at) (seq-drop out (1+ at))))
                (1 (append (seq-take out at) (list line) (seq-drop out at)))
                (2 (append (seq-take out at) (list line) (seq-drop out (1+ at))))
                (3 (append (seq-take out at) (seq-subseq out at (min (length out) (+ at 3)))
                           (seq-drop out at)))
                (_ (if (< (1+ at) (length out))
                       (append (seq-take out at) (list (nth (1+ at) out) (nth at out))
                               (seq-drop out (+ at 2)))
                     out))))))
    (vconcat out)))

(ert-deftest techo-note-test-anchor-match-is-the-line-tables-pair ()
  "Myers' diff matches the anchors as the two line tables do, index for index.
A seeded fuzz (slice M3c8d): 1,500 bodies of up to 24 lines from a few
distinct ones, blank lines the most and headings repeated, each
against an edit of itself or another such body.  `techo-note--diff'
gives what `techo-note--lcs' gives and `techo-note--diff-late' what
`techo-note--lcs-late' does, so a line's image, its match under both,
is the one it was, never another, and no line loses one.  Given a
bound below the edit's length, in lines removed and added, as the
tables count it, each gives nil; at it or above, the match."
  (random "techo-note-anchor-fuzz")
  (let ((bad nil))
    (dotimes (_ 1500)
      (pcase-let* ((a (techo-note-test-anchor-body (random 25)))
                   (b (if (zerop (random 3)) (techo-note-test-anchor-body (random 25))
                        (techo-note-test-anchor-edit a)))
                   (`(,ca ,cb) (techo-note--line-codes (list a b)))
                   (early (techo-note--lcs ca cb))
                   (late (techo-note--lcs-late ca cb))
                   (distance (- (+ (length ca) (length cb)) (* 2 (cl-count-if #'identity early))))
                   (limit (random (+ distance 3))))
        (unless (and (equal (techo-note--diff ca cb distance) early)
                     (equal (techo-note--diff-late ca cb distance) late)
                     (eq (null (techo-note--diff ca cb limit)) (> distance limit))
                     (eq (null (techo-note--diff-late ca cb limit)) (> distance limit)))
          (push (list a b limit) bad))))
    (should (equal bad nil))))

;;;; Local-only text in Org's own hands, C2 (slice M3c1)

(defun techo-note-test-org-logs (text heading note &optional purpose state previous)
  "Return TEXT, a Note's, with NOTE logged under HEADING by Org itself.
Org's own `org-store-log-note', as `org-add-note' ends, for PURPOSE,
`note' by default, from the state PREVIOUS to STATE; Org's settings
as they are bound, and TEXT's own options, as a buffer visiting it
reads them."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (org-set-regexps-and-options)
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
Org's settings as they are bound, and TEXT's own options, as a buffer
visiting it reads them."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (org-set-regexps-and-options)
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

;;;; A Task: a heading in a Task file (slice M3c2)

(defconst techo-note-test-keywords-line "#+TODO: TODO NEXT | DONE CANCELLED\n"
  "A Task file's keyword line, CANCELLED a done keyword as F9 asks.")

(defconst techo-note-test-config
  '(:todo ("TODO" "NEXT") :done ("DONE" "CANCELLED") :wontdo ("CANCELLED"))
  "The prototype's configuration for `techo-note-test-keywords-line'.")

(defun techo-note-test-id (digits)
  "Return the fixture node ID ending in the hex DIGITS."
  (concat "019ae000-0000-7000-8000-" (string-pad digits 12 ?0 t)))

(defconst techo-note-test-task
  (concat "** DONE [#A] Buy milk :errand:\n"
          "DEADLINE: <2026-12-04 Fri +1w> SCHEDULED: <2026-12-01 Tue 09:00>"
          " CLOSED: [2026-11-30 Mon 10:00]\n"
          ":PROPERTIES:\n:ID: " (techo-note-test-id "4") "\n:TECHO_KIND: task\n"
          ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:CLIENT: Maya\n:END:\n"
          ":LOGBOOK:\n- State \"DONE\"       from \"TODO\"       [2026-11-30 Mon 10:00]\n"
          "CLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n:END:\n"
          "- Note taken on [2026-11-30 Mon 08:00] \\\\\n  outside the drawer\n"
          "Body prose.\n*** Shop list\n- [ ] milk\n")
  "The prototype's level-2 Task, `techo-bc-task', but its TECHO_BLOCKS.
Links were outside the slice when it was written; the specs of slice
M3d3 read them.")

(defconst techo-note-test-task-value
  (list :id (techo-note-test-id "4") :kind "task" :title "Buy milk"
        :body "Body prose.\n* Shop list\n- [ ] milk\n" :content-type "text/org" :tags []
        :props '((status . "DONE") (deadline . "2026-12-04") (scheduled . "2026-12-01T09:00")))
  "What `techo-note-test-task' projects to.")

(defun techo-note-test-task-at (level body &optional extra heading)
  "Return a Task's subtree at LEVEL stars holding BODY.
EXTRA goes last in its drawer.  HEADING follows the stars, \"TODO Task\"
by default."
  (concat (make-string level ?*) " " (or heading "TODO Task") "\n:PROPERTIES:\n:ID: "
          (techo-note-test-id "c") "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n"
          ":TECHO_CONTENT_TYPE: text/org\n" (or extra "") ":END:\n" body))

(defun techo-note-test-planned (planning &optional body)
  "Return a Task at level 1 whose planning line is PLANNING, holding BODY."
  (concat "* TODO T\n" planning (substring (techo-note-test-task-at 1 (or body "")) 12)))

(defun techo-note-test-tasks (&rest parts)
  "Return a Task file: `techo-note-test-keywords-line', then PARTS."
  (apply #'concat techo-note-test-keywords-line parts))

(defun techo-note-test-node (text &optional n)
  "Return the Nth managed heading of TEXT, the first by default."
  (nth (or n 0) (techo-note-file-nodes text)))

(defvar techo-note-test-task-config nil
  "The config `techo-note-test-projected' reads a Task under.
A promotion's specs name its Task's pair in it (slice M4b5).")

(defun techo-note-test-projected (text &optional n)
  "Return what TEXT's Nth Task projects to: its value, or the rule refusing it."
  (let* ((node (techo-note-test-node text n))
         (result (techo-note-heading-project text (plist-get node :start) (plist-get node :end)
                                             nil techo-note-test-task-config)))
    (or (plist-get result :refused) (plist-get result :value))))

(defun techo-note-test-injected (text value &optional n zone)
  "Return TEXT with VALUE written into its Nth Task, or the rule refusing it.
A moment shown in ZONE; the new subtree put in by `techo-note-splice'."
  (let* ((node (techo-note-test-node text n))
         (start (plist-get node :start)) (end (plist-get node :end))
         (result (techo-note-heading-inject text start end value nil zone)))
    (if (plist-get result :refused)
        (plist-get result :refused)
      (let ((spliced (techo-note-splice text start end (plist-get result :text))))
        (or (plist-get spliced :refused) (plist-get spliced :text))))))

(defun techo-note-test-change (value &rest fields)
  "Return a copy of VALUE with FIELDS, a plist, put in it."
  (let ((copy (copy-sequence value)))
    (while fields
      (setq copy (plist-put copy (pop fields) (pop fields))))
    copy))

(defun techo-note-test-edited (text &rest fields)
  "Return TEXT, a Task file, with FIELDS, a plist, put in its first Task.
Into the value the Task projects to; or the rule refusing the write."
  (techo-note-test-injected text (apply #'techo-note-test-change
                                        (techo-note-test-projected text) fields)))

(defun techo-note-test-rule (result)
  "Return the rule RESULT, a refusal's, or `none' for a text or a value."
  (if (and result (symbolp result)) result 'none))

(defun techo-note-test-task-local (text &optional n)
  "Return the local-only text of TEXT's Nth Task as the port gives it.
A list of (RUN . HEADINGS), HEADINGS the relative heading lines above
RUN in the body, outermost first, without their newlines, as the
prototype's residue gives them."
  (let* ((node (techo-note-test-node text n))
         (doc (techo-note--parse-heading
               (substring text (plist-get node :start) (plist-get node :end))
               (techo-note-file-context text)))
         (lines (vconcat (mapcar (lambda (line) (techo-note--relative line (plist-get doc :level)))
                                 (techo-note--body-lines (plist-get doc :elements))))))
    (mapcar (lambda (run)
              (cons (car run) (mapcar (lambda (i) (techo-note--bare (aref lines i))) (cdr run))))
            (techo-note--runs (plist-get doc :elements)))))

(ert-deftest techo-note-test-task-projects-exactly ()
  "A level-2 Task with planning, a priority, native tags and local text.
Its title is the heading's without keyword, cookie or native tags, its
body the rest of the subtree with its heading made relative, its props
the keyword's status and the planning line's dates.  Its local text is
one run at its own log position.  As the prototype reads it; its own
value written back changes nothing (law 2)."
  (let* ((text (techo-note-test-tasks "* Errands\n" techo-note-test-task "* Later\nLater prose.\n"))
         (node (techo-note-test-node text))
         (prototype (techo-body-project techo-note-test-task techo-note-test-config)))
    (should (equal (list (plist-get node :id) (plist-get node :kind) (plist-get node :level)
                         (substring text (plist-get node :start) (plist-get node :end)))
                   (list (techo-note-test-id "4") "task" 2 techo-note-test-task)))
    (should (equal (techo-note-test-projected text) techo-note-test-task-value))
    (should (equal (techo-note-test-pick (plist-get prototype :value)) techo-note-test-task-value))
    (should (equal (techo-note-test-task-local text)
                   (list (list (concat ":LOGBOOK:\n- State \"DONE\"       from \"TODO\"       "
                                       "[2026-11-30 Mon 10:00]\nCLOCK: [2026-11-29 Sun 09:00]--"
                                       "[2026-11-29 Sun 09:30] =>  0:30\n:END:\n"
                                       "- Note taken on [2026-11-30 Mon 08:00] \\\\\n"
                                       "  outside the drawer\n")))))
    (should (equal (techo-note-test-task-local text)
                   (plist-get (plist-get prototype :residue) :local)))
    (should (equal (techo-note-test-injected text techo-note-test-task-value) text))))

(ert-deftest techo-note-test-heading-levels-are-relative ()
  "A Task's body holds its headings relative to its own, at any level (D1)."
  (should (equal (mapcar (lambda (level)
                           (plist-get (techo-note-test-projected
                                       (techo-note-test-tasks
                                        (techo-note-test-task-at
                                         level (concat "Prose.\n" (make-string (+ level 1) ?*) " Sub\n"
                                                       (make-string (+ level 2) ?*) " Deeper\n"
                                                       "*not a heading\n"))))
                                      :body))
                         '(1 2 3))
                 (make-list 3 "Prose.\n* Sub\n** Deeper\n*not a heading\n"))))

(ert-deftest techo-note-test-incoming-headings-are-demoted-not-siblings ()
  "D1: a body's top-level heading goes under the Task, never beside it.
Written into the first of two Tasks, the second's text is untouched,
and Org reads the same tree.  Put in as it came, the section would be
the Task's sibling, as Org itself shows."
  (let* ((first (techo-note-test-task-at 1 "Old prose.\n"))
         (second (concat "* TODO Second\n:PROPERTIES:\n:ID: " (techo-note-test-id "f")
                         "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:END:\nSecond prose.\n"))
         (file (techo-note-test-tasks first second))
         (incoming "Remote prose.\n* Section from another client\n** Its child\nMore.\n")
         (demoted (techo-note-test-task-at 1 (concat "Remote prose.\n** Section from another client\n"
                                                     "*** Its child\nMore.\n")))
         (written (techo-note-test-edited file :body incoming)))
    (should (equal written (techo-note-test-tasks demoted second)))
    (should (equal (mapcar (lambda (node) (substring written (plist-get node :start) (plist-get node :end)))
                           (techo-note-file-nodes written))
                   (list demoted second)))
    (with-temp-buffer
      (insert written)
      (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
      (should (equal (org-map-entries (lambda () (cons (org-current-level) (org-get-heading t t t t))))
                     '((1 . "Task") (2 . "Section from another client") (3 . "Its child")
                       (1 . "Second")))))
    (with-temp-buffer
      (insert (techo-note-test-tasks first incoming second))
      (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
      (should (equal (org-map-entries #'org-current-level) '(1 1 2 1))))))

(ert-deftest techo-note-test-heading-too-deep ()
  "A heading as deep as an inline task, 15 stars, is refused (C2).
In an incoming body put under the Task, in the Task's own text, and as
the Task's own heading, each counted at its absolute level."
  (let ((file (techo-note-test-tasks (techo-note-test-task-at 2 ""))))
    (should (equal (mapcar (lambda (stars)
                             (techo-note-test-rule
                              (techo-note-test-edited file :body (concat (make-string stars ?*) " Deep\n"))))
                           '(12 13))
                   '(none heading-too-deep)))
    (should (equal (mapcar (lambda (stars)
                             (techo-note-test-rule
                              (techo-note-test-projected
                               (techo-note-test-tasks
                                (techo-note-test-task-at 2 (concat (make-string stars ?*) " Deep\n"))))))
                           '(14 15))
                   '(none heading-too-deep)))
    (should (equal (techo-note-test-projected (techo-note-test-tasks (techo-note-test-task-at 15 "")))
                   'heading-too-deep))))

(ert-deftest techo-note-test-keywords-map-to-status ()
  "Decision 5: the keyword's status, by the file's own keywords.
A done keyword in the WONTDO set is WONTDO, any other done keyword
DONE, and any other keyword, or none, TODO.  A word that is no keyword
of the file is title text.  By default only CANCELLED is won't-do."
  (let ((status (lambda (heading &optional wontdo)
                  (let* ((text (concat "#+TODO: TODO NEXT WAITING | DONE CANCELLED DROPPED\n"
                                       (techo-note-test-task-at 1 "" nil heading)))
                         (node (techo-note-test-node text))
                         (value (plist-get (techo-note-heading-project
                                            text (plist-get node :start) (plist-get node :end)
                                            (techo-note-file-context text wontdo))
                                           :value)))
                    (list (alist-get 'status (plist-get value :props)) (plist-get value :title))))))
    (should (equal (mapcar (lambda (heading) (funcall status heading '("CANCELLED" "DROPPED")))
                           '("TODO Task" "NEXT Task" "WAITING Task" "DONE Task" "CANCELLED Task"
                             "DROPPED Task" "OTHER Task" "Task"))
                   '(("TODO" "Task") ("TODO" "Task") ("TODO" "Task") ("DONE" "Task")
                     ("WONTDO" "Task") ("WONTDO" "Task") ("TODO" "OTHER Task") ("TODO" "Task"))))
    (should (equal (mapcar (lambda (heading) (car (funcall status heading)))
                           '("CANCELLED Task" "DROPPED Task"))
                   '("WONTDO" "DONE")))))

(ert-deftest techo-note-test-status-keeps-a-keyword-that-shows-it ()
  "An incoming status is shown by the keyword: one that shows it stays.
NEXT stays for TODO.  Otherwise the first keyword that shows it goes
in: DONE, CANCELLED, TODO.  With no keyword to show it, the write is
refused by the status's rule, and nothing is written."
  (let ((next (techo-note-test-tasks (techo-note-test-task-at 1 "" nil "NEXT Task")))
        (heading (lambda (text) (if (stringp text) (nth 1 (techo-note--lines text)) text)))
        (to (lambda (text status) (techo-note-test-edited text :props `((status . ,status))))))
    (should (equal (mapcar (lambda (status) (funcall heading (funcall to next status)))
                           '("TODO" "DONE" "WONTDO"))
                   '("* NEXT Task\n" "* DONE Task\n" "* CANCELLED Task\n")))
    (should (equal (funcall heading (funcall to (techo-note-test-tasks
                                                 (techo-note-test-task-at 1 "" nil "CANCELLED Task"))
                                             "TODO"))
                   "* TODO Task\n"))
    (let ((only-next (concat "#+TODO: NEXT | DONE\n" (techo-note-test-task-at 1 "" nil "NEXT Task"))))
      (should (equal (mapcar (lambda (status) (techo-note-test-rule (funcall to only-next status)))
                             '("WONTDO" "DONE"))
                     '(no-wontdo-keyword none))))
    (should (equal (techo-note-test-rule
                    (funcall to (concat "#+TODO: NEXT | CANCELLED\n"
                                        (techo-note-test-task-at 1 "" nil "NEXT Task"))
                             "DONE"))
                   'no-done-keyword))
    (should (equal (techo-note-test-rule
                    (funcall to (concat "#+TODO: | DONE\n" (techo-note-test-task-at 1 "" nil "DONE Task"))
                             "TODO"))
                   'no-todo-keyword))))

(ert-deftest techo-note-test-planning-line-to-props ()
  "The planning line gives `deadline' and `scheduled' as Whens.
A range end, a repeater and a warning are local text, and so is
`CLOSED:'; the day name is not read, nor the line's indentation."
  (should (equal (mapcar (lambda (planning)
                           (cdr (plist-get (techo-note-test-projected
                                            (techo-note-test-tasks (techo-note-test-planned planning)))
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

(ert-deftest techo-note-test-planning-unreadable ()
  "A planning line the contract cannot read is refused, `planning-unreadable'.
An inactive timestamp, an impossible date, an hour past 23, junk on
the line, a key given twice, a date range.  A planning line on a
Contact is `planning-not-task'."
  (should (equal (mapcar (lambda (planning)
                           (techo-note-test-projected (techo-note-test-tasks (techo-note-test-planned planning))))
                         '("DEADLINE: [2026-12-01 Tue]\n" "DEADLINE: <2026-02-30 Mon>\n"
                           "DEADLINE: <2026-12-01 Tue 24:00>\n" "DEADLINE: <2026-12-01 Tue> junk\n"
                           "DEADLINE: <2026-12-01 Tue> DEADLINE: <2026-12-02 Wed>\n"
                           "DEADLINE: <2026-12-01 Tue>--<2026-12-02 Wed>\n"))
                 (make-list 6 'planning-unreadable)))
  (should (equal (techo-note-test-projected
                  (techo-note-test-tasks "* C\nSCHEDULED: <2026-12-01 Tue>\n:PROPERTIES:\n:ID: "
                                         (techo-note-test-id "1") "\n:TECHO_KIND: contact\n:END:\n"))
                 'planning-not-task)))

(ert-deftest techo-note-test-planning-line-written-in-place ()
  "A write replaces only the timestamp whose When changed.
Its repeater and warning stay, and its range end while it has a time;
a timestamp the value no longer has goes, a new one goes at the end of
the line, or on a line of its own right after the heading, and a line
left empty goes.  `CLOSED:' stays where it is."
  (let* ((text (techo-note-test-tasks
                (techo-note-test-planned
                 "DEADLINE: <2026-12-04 Fri 10:00-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n")))
         (planning (lambda (props)
                     (let ((written (techo-note-test-edited text :props props)))
                       (if (stringp written) (nth 2 (techo-note--lines written)) written)))))
    (should (equal (mapcar planning '(((status . "TODO") (deadline . "2026-12-05T08:30"))
                                      ((status . "TODO") (deadline . "2026-12-05"))
                                      ((status . "TODO"))
                                      ((status . "TODO") (deadline . "2026-12-04T10:00")
                                       (scheduled . "2026-12-01"))))
                   '("DEADLINE: <2026-12-05 Sat 08:30-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n"
                     "DEADLINE: <2026-12-05 Sat +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n"
                     "CLOSED: [2026-12-01 Tue 10:00]\n"
                     "DEADLINE: <2026-12-04 Fri 10:00-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00] SCHEDULED: <2026-12-01 Tue>\n"))))
  (let ((plain (techo-note-test-tasks (techo-note-test-task-at 1 "Body.\n")))
        (scheduled (techo-note-test-tasks "* TODO Task\nSCHEDULED: <2026-12-01 Tue>\n"
                                          (substring (techo-note-test-task-at 1 "Body.\n") 12))))
    (should (equal (techo-note-test-edited plain :props '((status . "TODO") (scheduled . "2026-12-01")))
                   scheduled))
    (should (equal (techo-note-test-injected scheduled (techo-note-test-projected plain)) plain))))

(ert-deftest techo-note-test-moments-are-kept-whole ()
  "A moment shows as the local time where it is written, kept exactly beside it.
In TECHO_DEADLINE, with the offset used (F3).  Read back it is the
moment, written again in another zone it changes nothing; once the
person moves the time it is a local time, and the next write takes the
stale property away.  A property that is no moment is `when-invalid'."
  (let* ((plain (techo-note-test-tasks (techo-note-test-task-at 1 "")))
         (value (techo-note-test-change (techo-note-test-projected plain)
                                        :props '((status . "TODO") (deadline . "2026-12-01T23:30:15Z"))))
         (text (techo-note-test-injected plain value nil 3600)))
    (should (equal text (techo-note-test-tasks
                         "* TODO Task\nDEADLINE: <2026-12-02 Wed 00:30>\n"
                         (string-replace ":END:\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z +0100\n:END:\n"
                                         (substring (techo-note-test-task-at 1 "") 12)))))
    (should (equal (alist-get 'deadline (plist-get (techo-note-test-projected text) :props))
                   "2026-12-01T23:30:15Z"))
    (should (equal (techo-note-test-injected text value nil -18000) text))
    (let ((moved (string-replace "00:30>" "09:00>" text)))
      (should (equal (alist-get 'deadline (plist-get (techo-note-test-projected moved) :props))
                     "2026-12-02T09:00"))
      (should-not (string-search "TECHO_DEADLINE" (techo-note-test-injected
                                                   moved (techo-note-test-projected moved)))))
    (should (equal (techo-note-test-projected (string-replace "+0100" "+01" text)) 'when-invalid))))

(ert-deftest techo-note-test-moments-at-other-offsets ()
  "A moment is shown and kept in zones with minutes, and west of UTC."
  (let* ((plain (techo-note-test-tasks (techo-note-test-task-at 1 "")))
         (value (techo-note-test-change (techo-note-test-projected plain)
                                        :props '((status . "TODO") (deadline . "2026-12-01T23:30:15Z")))))
    (should (equal (mapcar (lambda (zone)
                             (let ((text (techo-note-test-injected plain value nil zone)))
                               (list (nth 2 (techo-note--lines text))
                                     (seq-find (lambda (line) (string-prefix-p ":TECHO_DEADLINE:" line))
                                               (techo-note--lines text))
                                     (alist-get 'deadline (plist-get (techo-note-test-projected text) :props)))))
                           '(19800 -12600 -18000))
                   '(("DEADLINE: <2026-12-02 Wed 05:00>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z +0530\n"
                      "2026-12-01T23:30:15Z")
                     ("DEADLINE: <2026-12-01 Tue 20:00>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z -0330\n"
                      "2026-12-01T23:30:15Z")
                     ("DEADLINE: <2026-12-01 Tue 18:30>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z -0500\n"
                      "2026-12-01T23:30:15Z"))))))

(ert-deftest techo-note-test-nested-managed-heading-is-refused ()
  "F5: a managed heading inside a Task is refused for the outer one.
The inner one syncs on its own.  A Note holding one is refused too, and
an incoming body bringing one.  A drawer with no TECHO_KIND makes no
managed heading."
  (let ((nested (techo-note-test-tasks
                 (techo-note-test-task-at 1 (concat "** Child\n:PROPERTIES:\n:ID: " (techo-note-test-id "2")
                                                    "\n:TECHO_KIND: task\n:END:\nChild prose.\n")))))
    (should (equal (mapcar (lambda (node) (plist-get node :id)) (techo-note-file-nodes nested))
                   (list (techo-note-test-id "c") (techo-note-test-id "2"))))
    (should (equal (techo-note-test-projected nested) 'nested-managed))
    (should (equal (plist-get (techo-note-test-projected nested 1) :body) "Child prose.\n"))
    (should (equal (plist-get (techo-note-project
                               (techo-note-test-note (concat "* Child\nDEADLINE: <2026-12-01 Tue>\n"
                                                             ":PROPERTIES:\n:techo_kind: task\n:END:\n")))
                              :refused)
                   'nested-managed))
    (should (equal (plist-get (techo-note-test-projected
                               (techo-note-test-tasks
                                (techo-note-test-task-at 1 "** Child\n:PROPERTIES:\n:CUSTOM_ID: c\n:END:\n")))
                              :body)
                   "* Child\n:PROPERTIES:\n:CUSTOM_ID: c\n:END:\n"))
    (should (equal (techo-note-test-edited (techo-note-test-tasks (techo-note-test-task-at 1 "Prose.\n"))
                                           :body (concat "* Child\n:PROPERTIES:\n:ID: " (techo-note-test-id "2")
                                                         "\n:TECHO_KIND: task\n:END:\n"))
                   'nested-managed))))

(ert-deftest techo-note-test-new-task-shows-its-status ()
  "A new Task's heading has the first keyword that shows its status.
So a TODO Task shows as `* TODO'.  It projects back to its value.  A
heading with no keyword, written to, keeps having none."
  (let ((value (list :id (techo-note-test-id "e9") :kind "task" :title "Buy milk" :body ""
                     :content-type "text/org" :tags [] :props '((status . "TODO"))))
        (keywords (techo-note-file-context techo-note-test-keywords-line)))
    (should (equal (mapcar (lambda (status)
                             (car (techo-note--lines
                                   (plist-get (techo-note-heading-new
                                               (techo-note-test-change value :props `((status . ,status)))
                                               1 keywords)
                                              :text))))
                           '("TODO" "DONE" "WONTDO"))
                   '("* TODO Buy milk\n" "* DONE Buy milk\n" "* CANCELLED Buy milk\n")))
    (let ((new (plist-get (techo-note-heading-new value 2 keywords) :text)))
      (should (equal (techo-note-heading-project new 0 (length new) keywords)
                     (list :value (techo-note-normal value)))))
    (let ((bare (techo-note-test-tasks (concat "* Task" (substring (techo-note-test-task-at 1 "Body.\n") 11)))))
      (should (equal (techo-note-test-edited bare :body "Edited.\n")
                     (techo-note-test-tasks
                      (concat "* Task" (substring (techo-note-test-task-at 1 "Edited.\n") 11))))))))

(ert-deftest techo-note-test-status-change-leaves-closed-alone ()
  "An incoming status never adds, changes or removes Org's `CLOSED:' line.
It is local text (decision 6): the keyword alone changes."
  (let ((text (techo-note-test-tasks "* DONE T\nCLOSED: [2026-11-30 Mon 10:00]\n"
                                     (substring (techo-note-test-task-at 1 "") 12))))
    (should (equal (mapcar (lambda (status)
                             (seq-take (cdr (techo-note--lines
                                             (techo-note-test-edited text :props `((status . ,status)))))
                                       2))
                           '("TODO" "WONTDO"))
                   '(("* TODO T\n" "CLOSED: [2026-11-30 Mon 10:00]\n")
                     ("* CANCELLED T\n" "CLOSED: [2026-11-30 Mon 10:00]\n")))))
  (let ((open (techo-note-test-tasks (techo-note-test-task-at 1 ""))))
    (should (equal (seq-take (cdr (techo-note--lines (techo-note-test-edited open :props '((status . "DONE")))))
                             2)
                   '("* DONE Task\n" ":PROPERTIES:\n")))))

(ert-deftest techo-note-test-planning-key-org-does-not-read-is-refused ()
  "Org's parser reads DEADLINE and SCHEDULED in upper case only (f16).
A key in another case is never read, nor sent: `planning-unreadable'."
  (should (equal (mapcar (lambda (planning)
                           (techo-note-test-rule
                            (techo-note-test-projected (techo-note-test-tasks (techo-note-test-planned planning)))))
                         '("deadline: <2026-12-01 Tue>\n" "Deadline: <2026-12-01 Tue>\n"
                           "scheduled: <2026-12-01 Tue>\n"
                           "DEADLINE: <2026-12-01 Tue> deadline: <2026-12-02 Wed>\n"
                           "DEADLINE: <2026-12-01 Tue> DEADLINE: <2026-12-02 Wed>\n"
                           "closed: [2026-12-01 Tue]\n" "DEADLINE: <2026-12-01 Tue>\n"))
                 '(planning-unreadable planning-unreadable planning-unreadable planning-unreadable
                                       planning-unreadable planning-unreadable none)))
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert "* TODO T\ndeadline: <2026-12-01 Tue>\n")
    (should-not (org-element-map (org-element-parse-buffer) 'planning
                  (lambda (planning) (org-element-property :deadline planning)) nil t))))

(ert-deftest techo-note-test-native-tags-are-local ()
  "T6: the tags Org's `org-set-tags' puts on a heading are local text.
They change no value, and a new title keeps them."
  (let* ((text (techo-note-test-tasks (techo-note-test-task-at 1 "Body.\n")))
         (tagged (with-temp-buffer
                   (insert text)
                   (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
                   (goto-char (point-min))
                   (re-search-forward "^\\* ")
                   (org-set-tags '("home"))
                   (buffer-string))))
    (should (string-match-p "^\\* TODO Task[ \t]+:home:$" tagged))
    (should (equal (techo-note-test-projected tagged) (techo-note-test-projected text)))
    (should (string-match-p "^\\* TODO Renamed[ \t]+:home:$"
                            (techo-note-test-edited tagged :title "Renamed")))))

(ert-deftest techo-note-test-local-text-after-incoming-planning-and-drawer-in-a-task ()
  "A run at a sub-heading's log position goes after its new metadata.
After its new planning line and drawer, in a Task as in a Note (review
round 2, f06): Org still reads them as the sub-heading's."
  (let* ((old (techo-note-test-tasks (techo-note-test-task-at 1 (concat "** Sub\n" techo-note-test-logbook
                                                                        "Sub text.\n"))))
         (meta (concat "** Sub\nSCHEDULED: <2026-12-03 Thu>\n:PROPERTIES:\n"
                       ":ID: 6f1c2a9e-3b4d-4e5f-8a7b-9c0d1e2f3a4b\n:END:\n"))
         (written (techo-note-test-edited old :body (concat (substring meta 1) "Sub text.\n"))))
    (should (equal written (techo-note-test-tasks
                            (techo-note-test-task-at 1 (concat meta techo-note-test-logbook "Sub text.\n")))))
    (with-temp-buffer
      (insert written)
      (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
      (goto-char (point-min))
      (re-search-forward "^\\*\\* Sub")
      (should (equal (list (org-entry-get nil "SCHEDULED") (org-entry-get nil "ID"))
                     '("<2026-12-03 Thu>" "6f1c2a9e-3b4d-4e5f-8a7b-9c0d1e2f3a4b"))))))

(ert-deftest techo-note-test-a-task-s-own-drawers-name-its-local-drawers ()
  "The Task's own LOG_INTO_DRAWER and CLOCK_INTO_DRAWER name local drawers (C2).
Org itself logs a note and clocks into them; neither reaches the body,
and a body of the server's keeps them where they are."
  (let* ((text (techo-note-test-tasks
                (techo-note-test-task-at 1 "Prose.\n" ":LOG_INTO_DRAWER: Journal\n:CLOCK_INTO_DRAWER: Hours\n")))
         (logged (techo-note-test-org-clocks (techo-note-test-org-logs text "* TODO Task" "a remark")
                                             "* TODO Task")))
    (should (string-search ":Journal:\n- Note taken on " logged))
    (should (string-search ":Hours:\nCLOCK: [" logged))
    (should (equal (plist-get (techo-note-test-projected logged) :body) "Prose.\n"))
    (should (equal (mapcar #'car (techo-note-test-task-local logged))
                   (mapcar #'car (techo-note-test-task-local (techo-note-test-edited logged :body "Prose.\nMore.\n")))))
    (should (string-suffix-p "Prose.\nMore.\n" (techo-note-test-edited logged :body "Prose.\nMore.\n")))))

;;;; The splice, the file's keywords and the headings' bounds (slice M3c2)

(ert-deftest techo-note-test-two-adjacent-tasks ()
  "Two Tasks next to each other share no character, and leave none out.
The first's subtree takes the blank line before the second, as Org's
does.  A write into either keeps the other's bytes, and the text
before them."
  (let* ((a (techo-note-test-task-at 1 "A body.\n\n" nil "TODO A"))
         (b (concat "* TODO B\n:PROPERTIES:\n:ID: " (techo-note-test-id "b")
                    "\n:TECHO_KIND: task\n:END:\nB body.\n"))
         (text (techo-note-test-tasks a b))
         (nodes (techo-note-file-nodes text)))
    (should (equal (mapcar (lambda (node) (list (plist-get node :start) (plist-get node :end))) nodes)
                   (list (list (length techo-note-test-keywords-line)
                               (+ (length techo-note-test-keywords-line) (length a)))
                         (list (+ (length techo-note-test-keywords-line) (length a)) (length text)))))
    (should (equal (plist-get (techo-note-test-projected text) :body) "A body.\n\n"))
    (should (equal (techo-note-test-edited text :body "New.\n")
                   (techo-note-test-tasks (techo-note-test-task-at 1 "New.\n" nil "TODO A") b)))
    (should (equal (techo-note-test-injected text (techo-note-test-change (techo-note-test-projected text 1)
                                                                          :title "B, renamed")
                                             1)
                   (techo-note-test-tasks a (string-replace "* TODO B\n" "* TODO B, renamed\n" b))))))

(ert-deftest techo-note-test-a-task-last-in-its-file ()
  "A Task last in its file, with a final newline and without.
Without one, the body is read as if it had one, and the subtree written
ends in one: the only change, and inside the subtree."
  (let* ((with (techo-note-test-tasks "Preamble.\n" (techo-note-test-task-at 1 "Body.\n")))
         (without (string-remove-suffix "\n" with)))
    (should (equal (techo-note-test-injected with (techo-note-test-projected with)) with))
    (should (equal (plist-get (techo-note-test-projected without) :body) "Body.\n"))
    (should (equal (techo-note-test-injected without (techo-note-test-projected without)) with))
    (should (equal (techo-note-test-edited without :body "Body.\nMore.\n")
                   (techo-note-test-tasks "Preamble.\n" (techo-note-test-task-at 1 "Body.\nMore.\n"))))
    (let ((node (techo-note-test-node without)))
      (should (equal (plist-get node :end) (length without))))))

(ert-deftest techo-note-test-odd-levels-count-stars ()
  "With Org's odd levels, a Task's levels are its stars, not Org's levels (C2).
A body's heading two stars under the Task has two stars in the body,
and an incoming one goes as many stars under it.  Org reads the same
subtree."
  (let* ((text (concat "#+STARTUP: odd\n" techo-note-test-keywords-line "* Plans\n"
                       (techo-note-test-task-at 3 "Prose.\n***** Step\nStep prose.\n")
                       "* Later\n"))
         (node (techo-note-test-node text)))
    (should (equal (plist-get node :level) 3))
    (should (equal (plist-get (techo-note-test-projected text) :body) "Prose.\n** Step\nStep prose.\n"))
    (let ((written (techo-note-test-edited text :body "Prose.\n** Step\nStep prose.\n* New\n")))
      (should (string-search "Step prose.\n**** New\n* Later\n" written))
      (with-temp-buffer
        (insert written)
        (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
        (should org-odd-levels-only)
        (should (equal (org-element-map (org-element-parse-buffer) 'headline
                         (lambda (headline) (org-element-property :true-level headline)))
                       '(1 3 5 4 1)))
        (goto-char (point-min))
        (re-search-forward "^\\*\\*\\* TODO Task")
        (beginning-of-line)
        (should (equal (list (1- (point)) (progn (org-end-of-subtree t t) (1- (point))))
                       (let ((new (techo-note-test-node written)))
                         (list (plist-get new :start) (plist-get new :end)))))))))

(ert-deftest techo-note-test-a-file-s-keywords-are-its-own ()
  "A file's keywords are its #+TODO:, #+SEQ_TODO: and #+TYP_TODO: lines.
As Org reads them: in any case, the type lines first, a fast-access
key no part of a keyword, a line with no bar its last word done, not
a line inside a block; else the default value of `org-todo-keywords'.
No mode hook runs."
  (let* ((hooks 0) (org-mode-hook (list (lambda () (setq hooks (1+ hooks))))))
    (should (equal (mapcar (lambda (text) (seq-take (techo-note-file-context text) 4))
                           (list "* TODO a\n"
                                 "#+todo: TODO(t) NEXT(n!) | DONE(d@/!) CANCELLED(c)\n"
                                 "#+SEQ_TODO: NEXT WAIT | FINISHED\n#+TYP_TODO: Fred Sara | DONE\n"
                                 "#+TODO: TODO NEXT\n"
                                 "#+begin_src org\n#+TODO: FOO | BAR\n#+end_src\n* FOO x\n"
                                 "#+TODO: A | B\n* H\n#+TODO: C | D\n"))
                   '((:todo ("TODO") :done ("DONE"))
                     (:todo ("TODO" "NEXT") :done ("DONE" "CANCELLED"))
                     (:todo ("Fred" "Sara" "NEXT" "WAIT") :done ("DONE" "FINISHED"))
                     (:todo ("TODO") :done ("NEXT"))
                     (:todo ("TODO") :done ("DONE"))
                     (:todo ("A" "C") :done ("B" "D")))))
    (should (equal (plist-get (techo-note-file-context "* a\n") :wontdo) '("CANCELLED")))
    (should (equal (plist-get (techo-note-file-context "* a\n" '("DROPPED")) :wontdo) '("DROPPED")))
    (let ((org-todo-keywords '((sequence "TODO" "NEXT" "|" "DONE" "CANCELLED"))))
      (should (equal (seq-take (techo-note-file-context "* a\n") 4)
                     '(:todo ("TODO" "NEXT") :done ("DONE" "CANCELLED")))))
    (should (equal hooks 0))))

(ert-deftest techo-note-test-headings-agree-with-org ()
  "Each heading of a Task file is read as Org's own parser reads it.
Its stars, keyword, title, `DEADLINE' and `SCHEDULED', by the file's
keywords as Org sets them, and each managed heading's subtree, from
its heading to `org-end-of-subtree'.  The title is what
`org-get-heading' gives without keyword, priority and tags: COMMENT
and a statistics cookie are title text."
  (dolist (text (list (techo-note-test-tasks
                       "Preamble.\n* Errands\n" techo-note-test-task "*** Child of the Task\n"
                       (techo-note-test-task-at 1 "A.\n** Unmanaged child\nx\n")
                       "* Inbox\n:PROPERTIES:\n:ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:END:\n"
                       "* TODO Task\t:work:\n* NEXT [#B] COMMENT Title [1/2]   :a:b:\n* TODO :work:\n"
                       "* TODOx y\n* DONE\tTab\n* CANCELLED Gone\n* WAITING Not a keyword here\n"
                       "*not a heading\n* \n"
                       (techo-note-test-planned
                        "DEADLINE: <2026-12-04 Fri 10:00-11:00 +1w -1d> SCHEDULED: <2026-12-01 Tue> CLOSED: [2026-12-01 Tue 10:00]\n")
                       "* TODO Q\n   SCHEDULED: <2026-12-01 Tue 9:05>   \n"
                       (techo-note-test-task-at 2 "" nil "DONE [#A] Last :x:"))
                      (concat "#+SEQ_TODO: NEXT WAIT | FINISHED\n#+TYP_TODO: Fred Sara | DONE\n"
                              "* WAIT a\n* Fred b\n* FINISHED c\n* DONE d\n* TODO e\n"
                              (techo-note-test-task-at 1 "" nil "Sara f"))
                      (concat "* TODO a\n* DONE b\n* NEXT c\n" (techo-note-test-task-at 2 ""))
                      (concat "#+todo: TODO(t) NEXT(n!) | DONE(d@/!) CANCELLED(c)\n"
                              "* NEXT a\n* CANCELLED b\n" (techo-note-test-task-at 1 "" nil "CANCELLED c"))
                      (concat "#+begin_src org\n#+TODO: FOO | BAR\n#+end_src\n* FOO x\n* TODO y\n")
                      (concat "#+STARTUP: odd\n#+TODO: TODO | DONE\n* TODO Top\n*** TODO Child\n"
                              "***** Grandchild\n" (techo-note-test-task-at 3 "***** Under\n"))
                      (concat "#+TODO: TODO NEXT\n* NEXT x\n* TODO y\n")))
    (let ((ours (let ((keywords (techo-note-file-context text)) (lines (techo-note--lines text)) (heads nil))
                  (while lines
                    (when (techo-note--heading-level (car lines))
                      (let* ((head (techo-note--heading (car lines) keywords))
                             (planning (and (cdr lines)
                                            (techo-note--match techo-note--planning-re
                                                               (techo-note--bare (cadr lines)) t)
                                            (techo-note--planning-parse (cadr lines)))))
                        (push (list (plist-get head :level) (plist-get head :keyword) (plist-get head :title)
                                    (nth 3 (techo-note--planning-item planning "DEADLINE"))
                                    (nth 3 (techo-note--planning-item planning "SCHEDULED")))
                              heads)))
                    (setq lines (cdr lines)))
                  (nreverse heads)))
          (org (with-temp-buffer
                 (insert text)
                 (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
                 (org-element-map (org-element-parse-buffer) 'headline
                   (lambda (headline)
                     (list (org-element-property :true-level headline)
                           (org-element-property :todo-keyword headline)
                           (save-excursion (goto-char (org-element-property :begin headline))
                                           (org-get-heading t t t nil))
                           (org-element-property :raw-value (org-element-property :deadline headline))
                           (org-element-property :raw-value (org-element-property :scheduled headline)))))))
          (bounds (with-temp-buffer
                    (insert text)
                    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
                    (delq nil (org-map-entries
                               (lambda ()
                                 (when (org-entry-get nil "TECHO_KIND")
                                   (list (1- (point))
                                         (save-excursion (org-end-of-subtree t t) (1- (point)))))))))))
      (should (equal (list text ours) (list text org)))
      (should (equal (list text (mapcar (lambda (node) (list (plist-get node :start) (plist-get node :end)))
                                        (techo-note-file-nodes text)))
                     (list text bounds))))))

(defconst techo-note-test-splice-lines
  ["Prose." "" "*bold*" "- item" "#+begin_src" "#+end_src" ":NOTES:" ":END:" "  indented"
   "#+begin_quote" "#+end_quote" ": fixed" "日本語の行" "[[id:019ae000-0000-7000-8000-000000000099]]"]
  "Lines the splice fuzz builds text from.")

(defun techo-note-test-splice-text (n)
  "Return up to N random lines from `techo-note-test-splice-lines'."
  (mapconcat (lambda (_) (concat (aref techo-note-test-splice-lines
                                       (random (length techo-note-test-splice-lines)))
                                 "\n"))
             (number-sequence 1 (random (1+ n))) ""))

(defun techo-note-test-splice-task (n level)
  "Return a random Task subtree at LEVEL stars, its ID ending in N."
  (concat (make-string level ?*) " " (seq-random-elt '("TODO " "NEXT " "DONE " "CANCELLED " ""))
          (seq-random-elt '("" "[#A] ")) "Task " (number-to-string n)
          (seq-random-elt '("" " :tag:" "   :a:b:")) "\n"
          (seq-random-elt '("" "DEADLINE: <2026-12-04 Fri +1w>\n"
                            "SCHEDULED: <2026-12-01 Tue 09:00> CLOSED: [2026-11-30 Mon 10:00]\n"
                            "CLOSED: [2026-11-30 Mon 10:00]\n"
                            ;; As Org writes them: CLOSED: first.
                            "CLOSED: [2026-11-30 Mon 10:00] SCHEDULED: <2026-12-01 Tue 09:00>\n"
                            "CLOSED: [2026-11-30 Mon 10:00] DEADLINE: <2026-12-04 Fri +1w>\n"))
          ":PROPERTIES:\n:ID: " (techo-note-test-id (format "a%x" n)) "\n:TECHO_KIND: task\n"
          ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"
          (if (zerop (random 3)) techo-note-test-logbook "")
          (if (zerop (random 4)) ":Journal:\n- Note taken on [2026-12-01 Tue 10:00] \\\\\n:END:\n" "")
          (techo-note-test-splice-text 3)
          (if (zerop (random 2))
              (concat (make-string (1+ level) ?*) " Sub " (number-to-string n) "\n"
                      (if (zerop (random 2)) techo-note-test-logbook "")
                      (techo-note-test-splice-text 2))
            "")
          (if (zerop (random 3)) "\n" "")))

(defun techo-note-test-splice-file ()
  "Return a random Task file: Tasks, plain headings and text between them.
A Task goes at the level of the plain heading before it or one under
it, else at most at the level of the Task before it; one in six goes
inside the Task before it.  A plain heading may have a drawer.  The
file's own lines that set how its nodes read, a TODO keyword line and
a LOG_INTO_DRAWER, may be at its top or after its first heading's
text, or absent."
  (let ((parts (list (techo-note-test-splice-text 2))) (n 0) (deepest 1)
        (settings (seq-filter #'identity
                              (list (seq-random-elt (list techo-note-test-keywords-line
                                                          "#+SEQ_TODO: TODO NEXT | DONE CANCELLED\n"
                                                          "#+todo: TODO WAIT | DONE CANCELLED\n" nil))
                                    (and (zerop (random 3)) "#+PROPERTY: LOG_INTO_DRAWER Journal\n"))))
        (late (zerop (random 3))))
    (unless late (setq parts (append parts settings)))
    (dotimes (k (+ 2 (random 5)))
      (if (and (> k 0) (zerop (random 3)))
          (let ((level (1+ (random 2))))
            (push (concat (make-string level ?*) " Plain heading\n"
                          (if (zerop (random 3)) ":PROPERTIES:\n:CUSTOM_ID: plain\n:END:\n" "")
                          (techo-note-test-splice-text 2))
                  parts)
            (setq deepest (+ level 1 (random 2))))
        (let ((level (if (zerop (random 6)) (1+ deepest) (1+ (random deepest)))))
          (setq n (1+ n) deepest level)
          (push (techo-note-test-splice-task n level) parts)))
      (when (and late (= k 0))
        (setq parts (append (reverse settings) parts))))
    (let ((text (apply #'concat (nreverse parts))))
      (if (zerop (random 4)) (string-remove-suffix "\n" text) text))))

(defun techo-note-test-splice-value (value)
  "Return VALUE, a Task's, with some of its fields changed at random."
  (let ((value (copy-sequence value)))
    (when (zerop (random 2))
      (setq value (plist-put value :title (seq-random-elt '("Renamed" "  Spaced  " "日本語の題" ""
                                                            "DONE looks like a keyword" "With :tag:"
                                                            "[#B] a cookie")))))
    (when (zerop (random 2))
      (setq value (plist-put value :body
                             (concat (if (zerop (random 2)) (plist-get value :body) "")
                                     (mapconcat (lambda (_)
                                                  (concat (seq-random-elt
                                                           (if (zerop (random 3))
                                                               '("* New" "** Deeper" "*** Deepest" "* Sub 1")
                                                             (append techo-note-test-splice-lines
                                                                     '("#+TODO: A | B" "#+title: x"
                                                                       "CLOCK: [2026-12-01 Tue 10:00]"
                                                                       "DEADLINE: <2026-12-01 Tue>"
                                                                       "#+PROPERTY: LOG_INTO_DRAWER Other"
                                                                       ":Journal:\n:END:")
                                                                     nil)))
                                                          "\n"))
                                                (number-sequence 1 (random 5)) "")))))
    (when (zerop (random 2))
      (setq value (plist-put value :props
                             (append (list (cons 'status (seq-random-elt '("TODO" "DONE" "WONTDO"))))
                                     (let ((deadline (seq-random-elt '(nil "2026-12-05" "2026-12-05T08:30"
                                                                       "2026-12-05T23:30:15Z"))))
                                       (and deadline (list (cons 'deadline deadline))))
                                     (let ((scheduled (seq-random-elt '(nil "2026-12-02" "2026-12-02T09:00"))))
                                       (and scheduled (list (cons 'scheduled scheduled))))))))
    (when (zerop (random 4))
      (setq value (plist-put value :tags (seq-random-elt '([] ["a"] ["日本" "b"])))))
    (when (zerop (random 4))
      ;; A value at the top level has no parent at all, as a projection gives it.
      (setq value (if (zerop (random 2))
                      (plist-put value :parent (techo-note-test-id "9"))
                    (cl-loop for (key field) on value by #'cddr
                             unless (eq key :parent) append (list key field)))))
    value))

(ert-deftest techo-note-test-the-splice-law ()
  "A write into one Task leaves every byte outside its subtree as it was.
On random Task files, any value written into any Task: the text before
and after its subtree is unchanged, the file's Tasks are the same, in
the same order, every other Task's subtree and value are as they were,
and the written Task projects back to the value (law 1) with its
local-only text unchanged (law 3).  Org's parser reads the written
subtree as one."
  (random "techo-note-splice")
  (let ((written 0) (bad nil))
    (dotimes (_ 150)
      (let* ((file (techo-note-test-splice-file))
             (nodes (techo-note-file-nodes file))
             (keywords (techo-note-file-context file))
             (before (mapcar (lambda (node) (techo-note-heading-project file (plist-get node :start)
                                                                        (plist-get node :end) keywords))
                             nodes))
             (i (random (length nodes)))
             (node (nth i nodes))
             (start (plist-get node :start)) (end (plist-get node :end))
             (value (and (plist-get (nth i before) :value)
                         (techo-note-test-splice-value (plist-get (nth i before) :value))))
             (result (and value (techo-note-heading-inject file start end value nil 3600 keywords))))
        (when (plist-get result :text)
          (setq written (1+ written)))
        (when (and (plist-get result :text)
                   (or (plist-get (techo-note-splice file start end (plist-get result :text)
                                                     (plist-get result :hash))
                                  :text)
                       (not (push (list 'splice-refused file value) bad))))
          (let* ((spliced (techo-note-splice file start end (plist-get result :text)
                                             (plist-get result :hash)))
                 (new (plist-get spliced :text))
                 (new-end (plist-get spliced :end))
                 (shift (- new-end end))
                 (after (techo-note-file-nodes new)))
            (unless (and new (equal (substring new 0 start) (substring file 0 start))
                         (equal (substring new new-end) (substring file end)))
              (push (list 'bytes-outside file value) bad))
            (unless (equal (mapcar (lambda (n) (plist-get n :id)) after)
                           (mapcar (lambda (n) (plist-get n :id)) nodes))
              (push (list 'nodes file value) bad))
            (cl-loop for old in nodes for now in after for j from 0 for was in before
                     do (if (= j i)
                            (unless (and (= (plist-get now :start) start) (= (plist-get now :end) new-end)
                                         (equal (techo-note-heading-project new start new-end)
                                                (list :value (techo-note-normal value)))
                                         ;; A file's last line gets its newline.
                                         (equal (mapcar #'car (techo-note-test-task-local new i))
                                                (mapcar (lambda (run) (techo-note--normal-body (car run)))
                                                        (techo-note-test-task-local file i))))
                              (push (list 'written-node file value) bad))
                          (let ((moved (if (> (plist-get old :start) start) shift 0))
                                (now-read (techo-note-heading-project new (plist-get now :start)
                                                                      (plist-get now :end))))
                            ;; A Task holding the written one was refused before and
                            ;; after; its detail may name the inner heading's title.
                            (unless (and (= (plist-get now :start) (+ (plist-get old :start) moved))
                                         (if (plist-get was :value)
                                             (equal now-read was)
                                           (eq (plist-get now-read :refused) (plist-get was :refused))))
                              (push (list 'other-node j file value) bad)))))
            (with-temp-buffer
              (insert new)
              (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
              (goto-char (1+ start))
              (unless (and (org-at-heading-p)
                           (= (save-excursion (org-end-of-subtree t t) (1- (point))) new-end))
                (push (list 'org-subtree file value) bad)))))))
    (should (equal bad nil))
    ;; Not a fuzz of refusals.
    (should (> written 50))))

(ert-deftest techo-note-test-a-body-that-would-change-the-file-s-keywords ()
  "An incoming body whose keyword line would change the file's keywords is refused.
Every other Task's keyword would read otherwise, and its status with
it: `unrepresentable', the detail `:keywords'.  Such a line in a block
is no keyword, and is written."
  (let ((text (techo-note-test-tasks (techo-note-test-task-at 1 "Prose.\n")
                                     (techo-note-test-task-at 1 "" nil "DONE Other"))))
    (should (equal (techo-note-heading-inject
                    text (plist-get (techo-note-test-node text) :start) (plist-get (techo-note-test-node text) :end)
                    (techo-note-test-change (techo-note-test-projected text) :body "#+TODO: OPEN | SHUT\n"))
                   '(:refused unrepresentable :detail :keywords)))
    (should (stringp (techo-note-test-edited text :body "#+begin_src org\n#+TODO: OPEN | SHUT\n#+end_src\n")))
    (should (stringp (techo-note-test-edited text :body (concat techo-note-test-keywords-line "Prose.\n"))))))

(ert-deftest techo-note-test-bounds-that-are-no-subtree-are-refused ()
  "Bounds that are not one heading's whole subtree are `not-a-subtree'.
Stale bounds, off by a character, cut into a sibling or stop short of
the subtree's end: projected, written into or spliced, nothing is."
  (let* ((text (techo-note-test-tasks (techo-note-test-task-at 1 "Prose.\n** Sub\nx\n")
                                      (techo-note-test-task-at 1 "" nil "DONE Other")))
         (node (techo-note-test-node text))
         (start (plist-get node :start)) (end (plist-get node :end))
         (value (techo-note-test-projected text))
         (subtree (plist-get (techo-note-heading-inject text start end value) :text)))
    (should (equal subtree (substring text start end)))
    (dolist (bounds (list (cons (1+ start) end) (cons start (1- end)) (cons start (1+ end))
                          (cons start (- end 2)) (cons (1- start) end)))
      (should (equal (list bounds (plist-get (techo-note-heading-project text (car bounds) (cdr bounds)) :refused)
                           (plist-get (techo-note-heading-inject text (car bounds) (cdr bounds) value) :refused)
                           (plist-get (techo-note-splice text (car bounds) (cdr bounds) subtree) :refused))
                     (list bounds 'not-a-subtree 'not-a-subtree 'not-a-subtree))))
    ;; A subtree that would end mid-line, or take a sibling's level.
    (should (equal (mapcar (lambda (new) (plist-get (techo-note-splice text start end new) :refused))
                           (list (string-remove-suffix "\n" subtree) (concat subtree "* Sibling\n")
                                 (substring subtree 1)))
                   '(not-a-subtree not-a-subtree not-a-subtree)))))

(ert-deftest techo-note-test-an-id-twice-in-a-file-is-reported ()
  "An ID held by two headings of one file marks both, and chooses neither."
  (let ((text (techo-note-test-tasks (techo-note-test-task-at 1 "First.\n")
                                     (techo-note-test-task-at 1 "Yanked copy.\n")
                                     (string-replace (techo-note-test-id "c") (techo-note-test-id "d")
                                                     (techo-note-test-task-at 1 "" nil "TODO Other")))))
    (should (equal (mapcar (lambda (node) (list (plist-get node :id) (plist-get node :twice)))
                           (techo-note-file-nodes text))
                   (list (list (techo-note-test-id "c") t) (list (techo-note-test-id "c") t)
                         (list (techo-note-test-id "d") nil))))))

(ert-deftest techo-note-test-what-a-heading-cannot-be ()
  "The heading form's refusals, as the contract names them.
A Note, a Project or a Journal is a file, never a heading, and a Task
never a file (`kind-misplaced').  An Org ID that is no v7 UUID is
`id-not-v7' (A1), one with none `no-id', listed all the same.  An
enrolled Org ID (TECHO_ID) is outside the slice; a link to the heading
itself is `links-invalid' (slice M3d3).  A Contact is read since slice
M3d7, its props :keep with no block.
A heading whose drawer Org does not read is no managed heading."
  (let ((with (lambda (drawer &optional heading)
                (techo-note-test-tasks (or heading "* TODO T") "\n:PROPERTIES:\n" drawer ":END:\nx\n"))))
    (should (equal (mapcar (lambda (text) (techo-note-test-rule (techo-note-test-projected text)))
                           (list (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: note\n"))
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: memo\n"))
                                 (funcall with ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:TECHO_KIND: task\n")
                                 (funcall with ":TECHO_KIND: task\n")
                                 (funcall with (concat ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:TECHO_ID: "
                                                       (techo-note-test-id "1") "\n:TECHO_KIND: task\n"))
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: task\n"
                                                       ":TECHO_MENTIONS: [\"" (techo-note-test-id "1") "\"]\n"))
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: contact\n")
                                          "* Maya")
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: task\n"
                                                       ":TECHO_KIND: task\n"))
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: task\n"
                                                       ":TECHO_TAGS: [1]\n"))
                                 (funcall with (concat ":ID: " (techo-note-test-id "1") "\n:TECHO_KIND: task\n"
                                                       ":TECHO_PARENT: winter\n"))))
                   '(kind-misplaced kind-unknown id-not-v7 no-id outside-slice links-invalid none
                                    property-invalid tags-invalid parent-invalid)))
    (should (equal (techo-note-test-rule (techo-note-test-projected
                                          (techo-note-test-tasks (techo-note-test-task-at 1 "#+title: In a task\n"))))
                   'body-has-title))
    (should (equal (plist-get (techo-note-test-node (funcall with ":TECHO_KIND: task\n")) :id) nil))
    (should (equal (techo-note-file-nodes (techo-note-test-tasks "* TODO T\n:PROPERTIES:\n:TECHO_KIND: task\n"
                                                                 "prose\n:END:\n"))
                   nil))
    (should (equal (plist-get (techo-note-project (concat ":PROPERTIES:\n:ID: " (techo-note-test-id "1")
                                                          "\n:TECHO_KIND: task\n:END:\n"))
                              :refused)
                   'kind-misplaced))))

(ert-deftest techo-note-test-a-task-makes-the-round-trip ()
  "A value written into a Task projects back to it, normalised (law 1).
A change of each field: title, each status, each form of a When,
tags, a parent, a body with headings; and a value of the server's
whose props hold no status, which is TODO."
  (let* ((text (techo-note-test-tasks "* Errands\n" techo-note-test-task))
         (value (techo-note-test-projected text)))
    (dolist (change (list (list :title "Buy oat milk")
                          (list :props '((status . "TODO")))
                          (list :props '((status . "WONTDO") (scheduled . "2026-12-02")))
                          (list :props '((status . "DONE") (deadline . "2026-12-05T23:30:15Z")
                                         (scheduled . "2026-12-02T07:45")))
                          (list :props '((deadline . "2026-12-05")))
                          (list :props '((status . "DONE") (closed . 1795515226123) (effort . 30)))
                          (list :tags ["errands" "日本"])
                          (list :parent (techo-note-test-id "9"))
                          (list :body "Rewritten.\n* Shop list\n- [X] milk\n** Aisle 3\n")
                          (list :title "  Spaced  " :body "No final newline")))
      (let ((wanted (apply #'techo-note-test-change value change)))
        (should (equal (list change (techo-note-test-projected (techo-note-test-injected text wanted nil 0)))
                       (list change (techo-note-normal wanted))))))
    (should (equal (alist-get 'status (plist-get (techo-note-normal (techo-note-test-change value :props nil))
                                                 :props))
                   "TODO"))))

(ert-deftest techo-note-test-closed-from-the-closed-line ()
  "A finished Task's `closed' is its `CLOSED:' time in this device's zone (A5).
In milliseconds since 1970, UTC.  The zone is the caller's, its rule
for that date: summer time in July, not in November.  With no
`CLOSED:' line there is none, nor for one before 1970, nor for one
the contract cannot read."
  (let* ((at (lambda (planning zone)
               (let* ((text (techo-note-test-tasks (techo-note-test-planned planning)))
                      (node (techo-note-test-node text)))
                 (techo-note-heading-closed text (plist-get node :start) (plist-get node :end) zone))))
         (utc (lambda (&rest time) (* 1000 (time-convert (encode-time (append (list 0) time '(nil nil t)))
                                                         'integer)))))
    (should (equal (mapcar (lambda (zone) (funcall at "CLOSED: [2026-11-30 Mon 10:00]\n" zone))
                           (list 0 t 19800 -18000 "CET-1CEST,M3.5.0,M10.5.0/3"))
                   (list (funcall utc 0 10 30 11 2026) (funcall utc 0 10 30 11 2026)
                         (funcall utc 30 4 30 11 2026) (funcall utc 0 15 30 11 2026)
                         (funcall utc 0 9 30 11 2026))))
    (should (equal (funcall at "CLOSED: [2026-07-01 Wed 10:00]\n" "CET-1CEST,M3.5.0,M10.5.0/3")
                   (funcall utc 0 8 1 7 2026)))
    (should (equal (funcall at "DEADLINE: <2026-12-04 Fri> CLOSED: [2026-11-30 Mon]\n" 3600)
                   (funcall utc 0 23 29 11 2026)))
    (should (equal (mapcar (lambda (planning) (funcall at planning 0))
                           '("" "DEADLINE: <2026-12-04 Fri>\n" "CLOSED: [1969-12-31 Wed 23:59]\n"
                             "closed: [2026-11-30 Mon 10:00]\n" "CLOSED: [2026-02-30 Mon 10:00]\n"))
                   '(nil nil nil nil nil)))
    (should (equal (funcall at "CLOSED: [1969-12-31 Wed 23:00]\n" -7200) 3600000))))

(ert-deftest techo-note-test-a-heading-is-enrolled ()
  "A heading's enrolment adds its drawer after its planning line.
ID, TECHO_KIND, TECHO_TAGS and TECHO_CONTENT_TYPE, as a file's
enrolment does; then it projects as a Task.  A drawer it has already
takes the keys it lacks, last, in its indentation, its tags and every
other line kept.  Nothing else in the file changes.  A managed heading
is refused, so is a drawer Org does not read, and so is a START at no
heading."
  (let* ((id (techo-note-test-id "aa"))
         (drawer (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n"
                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"))
         (before "* Plain\nNot a Task.\n")
         (after "* TODO Next\nIts prose.\n")
         (enrolled (lambda (text start) (plist-get (techo-note-heading-enrol-text text start id) :text))))
    (should (equal (techo-note-heading-enrol-text (concat before "** TODO Buy milk\nBody.\n" after)
                                                  (length before) id)
                   (list :text (concat before "** TODO Buy milk\n" drawer "Body.\n" after) :id id)))
    (should (equal (funcall enrolled
                            (concat before "* TODO Buy milk\nDEADLINE: <2026-12-01 Tue>\n:LOGBOOK:\n:END:\n" after)
                            (length before))
                   (concat before "* TODO Buy milk\nDEADLINE: <2026-12-01 Tue>\n" drawer ":LOGBOOK:\n:END:\n"
                           after)))
    (should (equal (funcall enrolled "* TODO Last" 0) (concat "* TODO Last\n" drawer)))
    (should (equal (funcall enrolled
                            "* TODO Send proofs\n  :PROPERTIES:\n  :CLIENT: Maya\n  :TECHO_TAGS: [\"press\"]\n  :END:\nUse stock.\n"
                            0)
                   (concat "* TODO Send proofs\n  :PROPERTIES:\n  :CLIENT: Maya\n  :TECHO_TAGS: [\"press\"]\n"
                           "  :ID: " id "\n  :TECHO_KIND: task\n  :TECHO_CONTENT_TYPE: text/org\n"
                           "  :END:\nUse stock.\n")))
    (let* ((text (techo-note-test-tasks before "* TODO Buy milk\nBody.\n" after))
           (new (funcall enrolled text (+ (length techo-note-test-keywords-line) (length before)))))
      (should (equal (techo-note-test-projected new)
                     (list :id id :kind "task" :title "Buy milk" :body "Body.\n" :content-type "text/org"
                           :tags [] :props '((status . "TODO"))))))
    (should (equal (mapcar (lambda (case) (plist-get (techo-note-heading-enrol-text (car case) (cdr case) id)
                                                     :refused))
                           (list (cons (techo-note-test-task-at 1 "") 0)
                                 (cons "* TODO T\n:PROPERTIES:\n:CLIENT: Maya\n* Next\n" 0)
                                 (cons "* TODO T\n:PROPERTIES:\n:CLIENT: Maya\nprose\n:END:\n" 0)
                                 (cons "Prose.\n* TODO T\n" 0) (cons "* TODO T\n" 1) (cons "* TODO T\n" 9)))
                   '(outside-slice drawer-invalid drawer-invalid not-a-subtree not-a-subtree
                                   not-a-subtree)))))

(ert-deftest techo-note-test-an-enrolled-org-id-is-refused ()
  "A heading with an Org ID that is no v7 UUID is not enrolled (A1).
`id-not-v7', and nothing is written: enrolling such an ID is M4b's.
One with a v7 ID keeps it, and enrolment says it is the node's ID.
Neither a heading inside a managed one nor one holding a managed one
is enrolled: one of the two could never sync (`nested-managed').  Nor
is one that would project refused, by the rule it would."
  (let ((id (techo-note-test-id "aa")) (own (techo-note-test-id "bb"))
        (managed (string-replace "* TODO Task" "** TODO Inner" (techo-note-test-task-at 1 "Inner prose.\n"))))
    (should (equal (techo-note-heading-enrol-text
                    "* TODO Mine\n:PROPERTIES:\n:ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:END:\nBody.\n" 0 id)
                   '(:refused id-not-v7 :detail "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11")))
    (let ((enrolled (techo-note-heading-enrol-text
                     (concat "* TODO Mine\n:PROPERTIES:\n:ID: " own "\n:END:\nBody.\n") 0 id)))
      (should (equal (plist-get enrolled :id) own))
      (should (string-search (concat ":ID: " own "\n:TECHO_KIND: task\n") (plist-get enrolled :text)))
      (should (equal (plist-get (techo-note-heading-project (plist-get enrolled :text) 0
                                                            (length (plist-get enrolled :text)))
                                :value)
                     (list :id own :kind "task" :title "Mine" :body "Body.\n" :content-type "text/org"
                           :tags [] :props '((status . "TODO"))))))
    (should (equal (mapcar (lambda (case) (plist-get (techo-note-heading-enrol-text (car case) (cdr case) id)
                                                     :refused))
                           (list (cons (concat "* TODO Outer\nOuter prose.\n" managed) 0)
                                 (cons (concat (techo-note-test-task-at 1 "Outer prose.\n") "** TODO Inner\nx\n")
                                       (length (techo-note-test-task-at 1 "Outer prose.\n")))
                                 (cons "* TODO T\ndeadline: <2026-12-01 Tue>\nBody.\n" 0)
                                 (cons (concat (make-string 15 ?*) " TODO Deep\n") 0)))
                   '(nested-managed nested-managed planning-unreadable heading-too-deep)))))

(ert-deftest techo-note-test-a-new-task-cannot-change-the-file-s-context ()
  "A new Task's body may hold no line that sets how its file's nodes read.
A TODO keyword line, in any case, or a #+PROPERTY: line for
LOG_INTO_DRAWER or CLOCK_INTO_DRAWER: put into a file with other
keywords, one would change another Task's title and status (slice
M3c2's review).  `unrepresentable', `:keywords' or `:drawers'.  Such a
line in a block is no keyword, and another property sets nothing.  A
new Task that is written, appended to a real file, leaves every other
Task there as it read."
  (let* ((file (concat "#+TODO: OPEN | SHUT CANCELLED\n"
                       (techo-note-test-task-at 1 "" nil "DONE Laundry")
                       (string-replace (techo-note-test-id "c") (techo-note-test-id "d")
                                       (techo-note-test-task-at 1 "Prose.\n" nil "SHUT Ironing"))))
         (context (techo-note-file-context file))
         (value (list :id (techo-note-test-id "e1") :kind "task" :title "New" :body ""
                      :content-type "text/org" :tags [] :props '((status . "TODO"))))
         (new (lambda (body) (techo-note-heading-new (techo-note-test-change value :body body) 1 context))))
    (should (equal (mapcar (lambda (body) (plist-get (funcall new body) :detail))
                           '("#+TODO: TODO | DONE\n" "Prose.\n#+seq_todo: A | B\n" "#+TYP_TODO: X Y\n"
                             "#+PROPERTY: LOG_INTO_DRAWER Journal\n" "#+property: clock_into_drawer+ Hours\n"))
                   '(:keywords :keywords :keywords :drawers :drawers)))
    (should (equal (plist-get (funcall new "#+TODO: TODO | DONE\n") :refused) 'unrepresentable))
    (dolist (body '("#+begin_src org\n#+TODO: TODO | DONE\n#+end_src\n" "#+PROPERTY: CATEGORY chores\n"
                    "Prose.\n* Sub\nMore.\n" ""))
      (let* ((text (plist-get (funcall new body) :text))
             (appended (concat file text))
             (nodes (techo-note-file-nodes appended)))
        (should (stringp text))
        (should (equal (list body (mapcar (lambda (node) (techo-note-heading-project
                                                           appended (plist-get node :start) (plist-get node :end)))
                                          (butlast nodes)))
                       (list body (mapcar (lambda (node) (techo-note-heading-project
                                                           file (plist-get node :start) (plist-get node :end)))
                                          (techo-note-file-nodes file)))))
        (should (equal (techo-note-heading-project appended (plist-get (car (last nodes)) :start) (length appended))
                       (list :value (techo-note-normal (techo-note-test-change value :body body)))))))))

(ert-deftest techo-note-test-a-carriage-return-is-no-title-text ()
  "A carriage return ending a heading line is no part of the Task's title.
As Org's parser reads it, and as the contract reads a title keyword:
the decode lets a file with some CR LF lines through.  Native tags
before it are title text, as Org's parser reads them.  A write keeps
the CR where it is: a new title, keyword or the value as it was."
  (let* ((text (techo-note-test-tasks (techo-note-test-task-at 1 "" nil "TODO Task\r")))
         (tagged (techo-note-test-tasks (techo-note-test-task-at 1 "" nil "TODO Task :tag:\r")))
         (org (lambda (text)
                (with-temp-buffer
                  (insert text)
                  (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
                  (org-element-map (org-element-parse-buffer) 'headline
                    (lambda (headline) (list (org-element-property :raw-value headline)
                                             (org-element-property :tags headline)))
                    nil t)))))
    (should (equal (plist-get (techo-note-test-projected text) :title) "Task"))
    (should (equal (funcall org text) '("Task" nil)))
    (should (equal (plist-get (techo-note-test-projected tagged) :title) "Task :tag:"))
    (should (equal (funcall org tagged) '("Task :tag:" nil)))
    (should (equal (techo-note-test-injected text (techo-note-test-projected text)) text))
    (should (equal (nth 1 (techo-note--lines (techo-note-test-edited text :title "Renamed")))
                   "* TODO Renamed\r\n"))
    (should (equal (nth 1 (techo-note--lines (techo-note-test-edited text :props '((status . "DONE")))))
                   "* DONE Task\r\n"))
    (should (equal (techo-note-test-edited text :title "Task\r") 'unrepresentable))))

(ert-deftest techo-note-test-a-when-of-no-form-is-refused ()
  "A `deadline' or `scheduled' that is none of a When's three forms is refused.
`when-invalid', naming it, in an inject and in a new Task; never an
error (slice M3c2's review)."
  (let* ((text (techo-note-test-tasks (techo-note-test-task-at 1 "")))
         (node (techo-note-test-node text))
         (value (techo-note-test-projected text))
         (context (techo-note-file-context text)))
    (dolist (props '(((status . "TODO") (deadline . "2026-12")) ((status . "TODO") (scheduled . "2026-12-01T25:00"))
                     ((status . "TODO") (deadline . 20261201)) ((status . "DONE") (scheduled . "2026-12-01 Tue"))))
      (let ((wanted (techo-note-test-change value :props props)))
        (should (equal (list props (techo-note-heading-inject text (plist-get node :start) (plist-get node :end)
                                                              wanted))
                       (list props (list :refused 'when-invalid
                                         :detail (or (alist-get 'deadline props) (alist-get 'scheduled props))))))
        (should (equal (plist-get (techo-note-heading-new (plist-put wanted :id (techo-note-test-id "e2")) 1 context)
                                  :refused)
                       'when-invalid))))))

(ert-deftest techo-note-test-a-file-s-drawer-settings-name-local-drawers ()
  "A file's own LOG_INTO_DRAWER and CLOCK_INTO_DRAWER name local drawers in it.
On its #+PROPERTY: lines, in any case, and in its file-level property
drawer, as Org reads them: Org logs and clocks into what they name, in
every Task, and in a Note too.  t is LOGBOOK, nil logs as notes, a
number counts clocks: none names a drawer of its own.  A heading's
property above the Task is not read: that drawer is the person's
text (slice M3c2)."
  (let* ((task (techo-note-test-task-at 2 "Prose.\n"))
         ;; HEAD first: Org sees no file-level drawer after a keyword line.
         (in (lambda (head) (concat head techo-note-test-keywords-line "* Plans\n" task)))
         (logged (lambda (head) (techo-note-test-org-logs (funcall in head) "** TODO Task" "a remark")))
         (clocked (lambda (head) (techo-note-test-org-clocks (funcall in head) "** TODO Task"))))
    (dolist (case (list (list (funcall logged "#+PROPERTY: LOG_INTO_DRAWER Journal\n") ":Journal:\n- Note")
                        (list (funcall logged "#+property: log_into_drawer Journal\n") ":Journal:\n- Note")
                        (list (funcall logged ":PROPERTIES:\n:LOG_INTO_DRAWER: Diary\n:END:\n") ":Diary:\n- Note")
                        (list (funcall logged "#+PROPERTY: LOG_INTO_DRAWER t\n") ":LOGBOOK:\n- Note")
                        (list (funcall logged "#+PROPERTY: LOG_INTO_DRAWER nil\n") "Task\n:PROPERTIES:")
                        (list (funcall clocked "#+PROPERTY: CLOCK_INTO_DRAWER Hours\n") ":Hours:\nCLOCK: [")
                        (list (funcall clocked "#+PROPERTY: CLOCK_INTO_DRAWER 2\n") ":END:\nCLOCK: [")))
      ;; Org itself put the note or the clock where the setting says.
      (should (string-search (nth 1 case) (car case)))
      (let ((node (seq-find (lambda (node) (equal (plist-get node :kind) "task"))
                            (techo-note-file-nodes (car case)))))
        (should (equal (list (nth 1 case)
                             (plist-get (plist-get (techo-note-heading-project
                                                    (car case) (plist-get node :start) (plist-get node :end))
                                                   :value)
                                        :body))
                       (list (nth 1 case) "Prose.\n")))))
    (should (equal (plist-get (techo-note-file-context
                               (concat ":PROPERTIES:\n:LOG_INTO_DRAWER: Diary\n:END:\n"
                                       "#+PROPERTY: LOG_INTO_DRAWER Jour\n#+PROPERTY: LOG_INTO_DRAWER+ nal\n"
                                       "#+PROPERTY: CLOCK_INTO_DRAWER Hours\n#+PROPERTY: CLOCK_INTO_DRAWER 3\n"
                                       "#+begin_src org\n#+PROPERTY: LOG_INTO_DRAWER Quoted\n#+end_src\n"))
                              :drawers)
                   '("JOUR NAL" "DIARY")))
    ;; A heading's own setting above the Task is not the file's.
    (let ((above (techo-note-test-org-logs
                  (concat techo-note-test-keywords-line "* Plans\n:PROPERTIES:\n:LOG_INTO_DRAWER: Above\n:END:\n" task)
                  "** TODO Task" "a remark")))
      (should (string-search ":Above:\n- Note" above))
      (should (string-prefix-p ":Above:\n" (plist-get (techo-note-test-projected above) :body))))
    ;; A Note's own #+PROPERTY: line, which slice M3c1 did not read.
    (let ((note (techo-note-test-org-logs
                 (techo-note-test-note "#+PROPERTY: LOG_INTO_DRAWER Journal\n* H\nProse.\n") "* H" "a remark")))
      (should (string-search "* H\n:Journal:\n- Note" note))
      (should (equal (techo-note-test-body note) "#+PROPERTY: LOG_INTO_DRAWER Journal\n* H\nProse.\n")))))

(ert-deftest techo-note-test-a-body-that-would-change-the-file-s-drawers ()
  "An incoming body that changes the drawers the file's settings name is refused.
Adding, removing or changing a #+PROPERTY: line for LOG_INTO_DRAWER or
CLOCK_INTO_DRAWER changes which drawers of every other Task are local
text: `unrepresentable', the detail `:drawers'.  A line that names
what the file names already, or another property, is written."
  (let* ((file (techo-note-test-tasks (techo-note-test-task-at 1 "#+PROPERTY: LOG_INTO_DRAWER Journal\nProse.\n")
                                      (string-replace (techo-note-test-id "c") (techo-note-test-id "d")
                                                      (techo-note-test-task-at 1 ":Journal:\nx\n:END:\n" nil
                                                                               "TODO Other"))))
         (other (techo-note-test-projected file 1)))
    (should (equal (plist-get other :body) ""))
    (should (equal (mapcar (lambda (body) (techo-note-test-rule (techo-note-test-edited file :body body)))
                           '("Prose.\n" "#+PROPERTY: LOG_INTO_DRAWER Notes\nProse.\n"
                             "#+PROPERTY: LOG_INTO_DRAWER Journal\n#+PROPERTY: CLOCK_INTO_DRAWER Hours\nProse.\n"
                             "#+PROPERTY: LOG_INTO_DRAWER Journal\nProse, edited.\n"
                             "#+PROPERTY: LOG_INTO_DRAWER Journal\n#+PROPERTY: CATEGORY chores\nProse.\n"
                             "#+PROPERTY: LOG_INTO_DRAWER Journal\n#+property: log_into_drawer Journal\nProse.\n"))
                   '(unrepresentable unrepresentable unrepresentable none none none)))
    (should (equal (techo-note-heading-inject
                    file (plist-get (techo-note-test-node file) :start) (plist-get (techo-note-test-node file) :end)
                    (techo-note-test-change (techo-note-test-projected file) :body "Prose.\n"))
                   '(:refused unrepresentable :detail :drawers)))))

(ert-deftest techo-note-test-a-splice-over-a-changed-subtree-is-refused ()
  "A splice over a subtree that changed since the inject read it is refused.
The person's edit there would be lost: `changed-underneath', by the
inject's hash of what it read, or by those bytes.  An edit elsewhere,
the bounds still a subtree, is kept, and the write goes in."
  (let* ((text (techo-note-test-tasks (techo-note-test-task-at 1 "Prose.\n")
                                      (techo-note-test-task-at 1 "Other.\n" nil "DONE Other")))
         (node (techo-note-test-node text))
         (start (plist-get node :start)) (end (plist-get node :end))
         (written (techo-note-heading-inject text start end
                                             (techo-note-test-change (techo-note-test-projected text)
                                                                     :body "Theirs.\n")))
         (subtree (plist-get written :text))
         (mine (string-replace "Prose.\n" "Mine.!\n" text))
         (elsewhere (string-replace "Other.\n" "Other, edited.\n" text)))
    (should (equal (plist-get written :hash) (techo-note-node-hash text start end)))
    (should (equal (plist-get (techo-note-splice text start end subtree (plist-get written :hash)) :text)
                   (concat (substring text 0 start) subtree (substring text end))))
    (should (equal (techo-note-splice mine start end subtree (plist-get written :hash))
                   '(:refused changed-underneath :detail nil)))
    (should (equal (plist-get (techo-note-splice mine start end subtree (techo-note-node-bytes text start end))
                              :refused)
                   'changed-underneath))
    (should (stringp (plist-get (techo-note-splice mine start end subtree) :text)))
    (should (equal (plist-get (techo-note-splice elsewhere start end subtree (plist-get written :hash)) :text)
                   (concat (substring elsewhere 0 start) subtree (substring elsewhere end))))))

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
  "Run BODY with `default-directory' a new temporary directory, then remove it.
The directory removed is the one made, whatever buffer is current when
BODY ends (slice M3d2)."
  (declare (indent 0) (debug t))
  `(let* ((techo-note-test--dir (file-name-as-directory (make-temp-file "techo-note-test" t)))
          (default-directory techo-note-test--dir))
     (unwind-protect (progn ,@body)
       (delete-directory techo-note-test--dir t))))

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

;;;; A Task forgotten, F9's keyword, a CLOSED: line (slice M3c4)

(ert-deftest techo-note-test-a-task-forgotten-keeps-its-id ()
  "A heading forgotten loses its TECHO_KIND line alone: its ID and the rest stay.
So it is plain Org again, holding the ID it had (decision C3).  A
heading that is not managed is refused, `not-managed'."
  (let* ((head "* TODO Milk\nDEADLINE: <2026-12-04 Fri>\n")
         (drawer (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-00000000000a\n"
                         ":TECHO_KIND: task\n:TECHO_TAGS: []\n:END:\n"))
         (text (concat "#+title: x\n" head drawer "Body.\n* Plain\n"))
         (new (techo-note-heading-forget-text text (length "#+title: x\n"))))
    (should (equal new (list :text (concat "#+title: x\n" head
                                           (string-replace ":TECHO_KIND: task\n" "" drawer)
                                           "Body.\n* Plain\n"))))
    (should-not (techo-note-file-nodes (plist-get new :text)))
    (should (eq (plist-get (techo-note-heading-forget-text text (string-search "* Plain" text))
                           :refused)
                'not-managed))))

(ert-deftest techo-note-test-cancelled-joins-a-file-s-keywords ()
  "F9's keyword goes after the bar of a file's first TODO keyword line.
A bar goes before the last word of a line with none, so that word
stays done.  A file with no such line gets one, after its lines that
start with # and its file-level drawer, from the default sequence.
Every keyword reads as it did, and the new one as done."
  (should (equal (techo-note-wontdo-text "#+TODO: TODO NEXT | DONE\n* a\n" "CANCELLED")
                 '(:text "#+TODO: TODO NEXT | DONE CANCELLED\n* a\n")))
  (should (equal (techo-note-wontdo-text "#+SEQ_TODO: TODO DONE\n* a\n" "CANCELLED")
                 '(:text "#+SEQ_TODO: TODO | DONE CANCELLED\n* a\n")))
  (should (equal (techo-note-wontdo-text "# -*- mode: org -*-\n#+title: T\n* a\n" "CANCELLED")
                 '(:text "# -*- mode: org -*-\n#+title: T\n#+TODO: TODO | DONE CANCELLED\n* a\n")))
  (should (equal (techo-note-wontdo-text ":PROPERTIES:\n:LOGGING: nil\n:END:\n* a\n" "CANCELLED")
                 '(:text ":PROPERTIES:\n:LOGGING: nil\n:END:\n#+TODO: TODO | DONE CANCELLED\n* a\n")))
  (let ((context (techo-note-file-context
                  (plist-get (techo-note-wontdo-text "#+TODO: TODO DONE\n" "CANCELLED") :text))))
    (should (equal (list (plist-get context :todo) (plist-get context :done))
                   '(("TODO") ("DONE" "CANCELLED"))))))

(ert-deftest techo-note-test-a-closed-line-is-told-apart ()
  "A Task's `CLOSED:' line is found however its timestamp reads.
One before 1970 gives no time, yet is a line, so a Task made finished
with it is sent with no `closed' (A5).  None for no line, or a
planning line with none."
  (let ((task (lambda (planning)
                (concat "* DONE Milk\n" planning ":PROPERTIES:\n:ID: x\n:TECHO_KIND: task\n:END:\n"))))
    (dolist (case '(("CLOSED: [1969-12-30 Tue 10:00]\n" t nil)
                    ("DEADLINE: <2026-12-04 Fri> CLOSED: [2026-11-30 Mon 10:00]\n" t t)
                    ("DEADLINE: <2026-12-04 Fri>\n" nil nil)
                    ("" nil nil)))
      (let ((text (funcall task (car case))))
        (should (equal (list (car case)
                             (techo-note-heading-closed-line-p text 0 (length text))
                             (and (techo-note-heading-closed text 0 (length text) t) t))
                       case))))))

(ert-deftest techo-note-test-a-heading-s-new-id-changes-only-the-id-value ()
  "A heading's new ID changes the ID's value and no other byte.
Org aligns property values, as `org-id-get-create' writes `:ID:       UUID':
the spacing stays."
  (let* ((old "019ae000-0000-7000-8000-00000000000a")
         (new "019ae000-0000-7000-8000-0000000000ff")
         (text (concat "#+title: Errands\n* TODO Milk\n:PROPERTIES:\n:ID:       " old
                       "\n:TECHO_KIND: task\n:END:\nTwo litres.\n")))
    (should (equal (plist-get (techo-note-heading-new-id text 17 new) :text)
                   (string-replace old new text)))))

;;;; Promotion, pure (slice M3c8a)

(defvar techo-note-test-promo-note-id "019ae000-0000-7000-8000-000000000001"
  "The probe's Note, `techo-probe-id'.")

(defvar techo-note-test-promo-id "019ae000-0000-7000-8000-000000000002"
  "The probe's Task, `techo-promo-id': the fresh ID a promotion is given.")

(defvar techo-note-test-promo-drawer
  (concat ":PROPERTIES:\n:ID: " techo-note-test-promo-note-id "\n:TECHO_KIND: note\n"
          ":TECHO_TAGS: [\"note-only\"]\n:END:\n")
  "The probe's Note's drawer, with Techo tags the Task must not borrow.")

(defvar techo-note-test-promo-prefix
  (concat techo-note-test-promo-drawer
          "#+title: Meeting\n\n* Work :ancestor:\n:PROPERTIES:\n:TECHO_TAGS: [\"ancestor-only\"]\n"
          ":END:\nOpening remarks, 日本語.\n")
  "The probe's Note up to its TODO, `techo-promo-prefix', Unicode added.")

(defvar techo-note-test-promo-subtree
  (concat "** TODO Send proofs :press:\nDEADLINE: <2026-12-01 Tue>\n:PROPERTIES:\n:CLIENT: Maya\n"
          ":TECHO_TAGS: [\"press-work\",\"日本\"]\n:END:\nUse crème stock.\n*** Samples\n- [ ] Blue sheet\n")
  "The probe's TODO, `techo-promo-subtree', at level 2 under a plain heading.
Native and Techo tags, a deadline, a custom property, Unicode and a
nested checklist.")

(defconst techo-note-test-promo-tail "** TODO Send proofs\nDifferent job, same title.\n"
  "A second TODO with the same title, which stays, `techo-promo-tail'.")

(defconst techo-note-test-promo-todos "#+title: TODOs\n* TODO Pay printer\nKeep this local.\n"
  "The probe's capture file, an unrelated TODO in it, `techo-promo-todos'.")

(defvar techo-note-test-promo-note
  (concat techo-note-test-promo-prefix techo-note-test-promo-subtree techo-note-test-promo-tail)
  "The probe's Note before the promotion.")

(defconst techo-note-test-promo-link
  (concat "[[id:" techo-note-test-promo-id "][Send proofs]]\n")
  "The line the probe's TODO leaves in its Note.")

(defvar techo-note-test-promo-task
  (concat "* TODO Send proofs :press:\nDEADLINE: <2026-12-01 Tue>\n:PROPERTIES:\n:CLIENT: Maya\n"
          ":TECHO_TAGS: [\"press-work\",\"日本\"]\n:ID: " techo-note-test-promo-id "\n"
          ":TECHO_KIND: task\n:TECHO_CONTENT_TYPE: text/org\n:END:\nUse crème stock.\n"
          "** Samples\n- [ ] Blue sheet\n")
  "The probe's TODO as a Task: at level 1, its drawer as enrolment writes it.")

(defconst techo-note-test-promo-value
  (list :id techo-note-test-promo-id :kind "task" :title "Send proofs"
        :body "Use crème stock.\n* Samples\n- [ ] Blue sheet\n" :content-type "text/org"
        :tags ["press-work" "日本"] :props '((status . "TODO") (deadline . "2026-12-01")))
  "What `techo-note-test-promo-task' projects to.")

(defvar techo-note-test-promo-own "019ae000-0000-7000-8000-0000000000ee"
  "A v7 ID of a TODO's own, which the fuzz's Notes may link to.")

(defvar techo-note-test-promo-config nil
  "The config the promotion specs' Note is read under: its pair, or nil.")

(defconst techo-note-test-promo-org-ids '("1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11" . "20261201T101500")
  "Two Org IDs that are no version 7: a Note's, and a TODO's in it.")

(defun techo-note-test-promo-as (form thunk)
  "Call THUNK, the promotion specs' texts being as FORM has them (slice M4b5).
`note': the Note has a pair, an Org ID beside its node's.  `todo': the
probe's TODO, and the one the random Notes name, has an Org ID, and the
Task the pair of it and the node's.  `both'."
  (let* ((note-org (and (memq form '(note both)) (car techo-note-test-promo-org-ids)))
         (todo-org (and (memq form '(todo both)) (cdr techo-note-test-promo-org-ids)))
         (note-id techo-note-test-promo-note-id)
         (techo-note-test-promo-config
          (and note-org (list :index (list (cons note-org note-id) (list note-id)))))
         ;; Some specs' TODOs have no Org ID in any form.
         (techo-note-test-task-config (and todo-org '(:any-pair t)))
         (techo-note-test-promo-own (or todo-org techo-note-test-promo-own))
         (paired (lambda (text)
                   (if note-org
                       (string-replace (concat ":ID: " note-id "\n")
                                       (concat ":ID: " note-org "\n:TECHO_ID: " note-id "\n") text)
                     text)))
         (techo-note-test-promo-drawer (funcall paired techo-note-test-promo-drawer))
         (techo-note-test-promo-prefix (funcall paired techo-note-test-promo-prefix))
         (techo-note-test-promo-subtree
          (if todo-org
              (string-replace ":END:\n" (concat ":ID: " todo-org "\n:END:\n")
                              techo-note-test-promo-subtree)
            techo-note-test-promo-subtree))
         (techo-note-test-promo-note (concat techo-note-test-promo-prefix techo-note-test-promo-subtree
                                             techo-note-test-promo-tail))
         (techo-note-test-promo-task
          (if todo-org
              (string-replace (concat ":ID: " techo-note-test-promo-id "\n")
                              (concat ":ID: " todo-org "\n:TECHO_ID: " techo-note-test-promo-id "\n")
                              techo-note-test-promo-task)
            techo-note-test-promo-task)))
    (funcall thunk)))

(defun techo-note-test-promo-cut (note start &optional capture)
  "Promote the TODO at START of NOTE into CAPTURE, the probe's by default."
  (techo-note-promote-cut note start (or capture techo-note-test-promo-todos)
                          techo-note-test-promo-id nil nil techo-note-test-promo-config))

(defun techo-note-test-promo-rule (cut)
  "Return the refusal CUT is as (RULE DETAIL), or `cut' when it cut."
  (if (plist-get cut :refused) (list (plist-get cut :refused) (plist-get cut :detail)) 'cut))

(defun techo-note-test-promo-probe ()
  "Return the probe's cut and its intent, (CUT . INTENT)."
  (let ((cut (techo-note-test-promo-cut techo-note-test-promo-note
                                        (length techo-note-test-promo-prefix))))
    (cons cut (techo-note-promote-intent cut "todos.org"))))

(defun techo-note-test-promo-step (intent note capture &optional started)
  "Return the step recovery of INTENT takes with NOTE and CAPTURE as they are.
STARTED non-nil: the write-start marker is set.  Asked twice, it says
the same."
  (let* ((intent (if started (plist-put (copy-sequence intent) :started t) intent))
         (step (techo-note-promote-recover intent note capture techo-note-test-promo-config)))
    (should (equal (techo-note-promote-recover intent note capture techo-note-test-promo-config)
                   step))
    step))

(defun techo-note-test-promo-org-links (text)
  "Return each link in TEXT, as Org has it: (TYPE PATH DESCRIPTION).
DESCRIPTION without the zero width spaces Org's link syntax may need."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (org-element-map (org-element-parse-buffer) 'link
      (lambda (link)
        (list (org-element-property :type link) (org-element-property :path link)
              (and (org-element-property :contents-begin link)
                   (string-replace (string #x200b) ""
                                   (buffer-substring-no-properties
                                    (org-element-property :contents-begin link)
                                    (org-element-property :contents-end link)))))))))

(defun techo-note-test-promo-org-heading (text id)
  "Return the heading line in TEXT under which Org has the property ID set to ID."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let ((at (org-find-property "ID" id)))
      (and at (progn (goto-char at)
                     (buffer-substring-no-properties (line-beginning-position)
                                                     (line-end-position)))))))

(ert-deftest techo-note-test-promotion-cuts-the-probe-s-todo ()
  "The probe's TODO leaves its Note for the capture file's end, at level 1.
The Note keeps a link where the heading line began, and every other
byte: the second TODO with the same title stays.  The capture file
keeps every byte, its unrelated TODO too, and a blank line goes before
the Task.  The Task keeps its keyword, native tags, deadline, custom
property, own Techo tags, Unicode and nested checklist, its body
heading one under it as before; its drawer is enrolment's, with the
ID it was given.  It reads in the capture file as in the Note, and
Org finds it from the link."
  (let* ((cut (techo-note-test-promo-cut techo-note-test-promo-note
                                         (length techo-note-test-promo-prefix)))
         (capture (plist-get cut :capture-after)))
    (should (equal (plist-get cut :note-after)
                   (concat techo-note-test-promo-prefix techo-note-test-promo-link
                           techo-note-test-promo-tail)))
    (should (equal (plist-get cut :task) techo-note-test-promo-task))
    (should (equal capture (concat techo-note-test-promo-todos "\n" techo-note-test-promo-task)))
    (should (equal (list (plist-get cut :task-id) (plist-get cut :note-id) (plist-get cut :title)
                         (plist-get cut :link) (plist-get cut :value)
                         (plist-get cut :task-start))
                   (list techo-note-test-promo-id techo-note-test-promo-note-id "Send proofs"
                         techo-note-test-promo-link techo-note-test-promo-value
                         (1+ (length techo-note-test-promo-todos)))))
    (should (equal (techo-note-test-projected capture) techo-note-test-promo-value))
    (should (equal (techo-note-test-promo-org-links (plist-get cut :note-after))
                   (list (list "id" techo-note-test-promo-id "Send proofs"))))
    ;; Org finds a pair by its Org ID alone.
    (should (equal (techo-note-test-promo-org-heading
                    capture (plist-get (techo-note-drawer-ids techo-note-test-promo-task t) :org-id))
                   "* TODO Send proofs :press:"))
    ;; The Note reads as it did, but for the subtree's lines, now the link's.
    (should (equal (plist-get (techo-note-project (plist-get cut :note-after)
                                                  techo-note-test-promo-config)
                              :value)
                   (list :id techo-note-test-promo-note-id :kind "note" :title "Meeting"
                         :body (concat "\n* Work :ancestor:\n:PROPERTIES:\n"
                                       ":TECHO_TAGS: [\"ancestor-only\"]\n:END:\n"
                                       "Opening remarks, 日本語.\n" techo-note-test-promo-link
                                       techo-note-test-promo-tail)
                         :content-type :keep :tags ["note-only"] :props nil)))))

(ert-deftest techo-note-test-promotion-from-level-three-keeps-relative-levels ()
  "A TODO at level 3, under plain headings, goes in at level 1.
Each of its body headings moves up as far, so it stays as deep under
the Task as it was under the TODO, and none escapes it.  Offsets are
characters: Unicode before the TODO."
  (let* ((prefix (concat techo-note-test-promo-drawer "* 日本の計画\n** Week\nIntro, 日本語.\n"))
         (subtree "*** TODO Send proofs\nBody.\n**** Step\n***** Detail\n- [ ] a\n**** Second\n")
         (cut (techo-note-test-promo-cut (concat prefix subtree "** Next week\n") (length prefix))))
    (should (equal (plist-get cut :task)
                   (concat "* TODO Send proofs\n:PROPERTIES:\n:ID: " techo-note-test-promo-id
                           "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n"
                           ":END:\nBody.\n** Step\n*** Detail\n- [ ] a\n** Second\n")))
    (should (equal (plist-get (plist-get cut :value) :body) "Body.\n* Step\n** Detail\n- [ ] a\n* Second\n"))
    (should (equal (plist-get cut :note-after)
                   (concat prefix "[[id:" techo-note-test-promo-id "][Send proofs]]\n** Next week\n")))
    (should (equal (mapcar (lambda (node) (list (plist-get node :id) (plist-get node :level)))
                           (techo-note-file-nodes (plist-get cut :capture-after)))
                   (list (list techo-note-test-promo-id 1))))))

(ert-deftest techo-note-test-promotion-borrows-no-tags ()
  "A TODO with no Techo tags of its own gets none.
Not the Note's, an ancestor's, or the capture file's drawer's: its
drawer's TECHO_TAGS is empty, as enrolment writes it.  Its native tags
stay on its heading line, local text as ever."
  (let* ((subtree (replace-regexp-in-string ":TECHO_TAGS: .*\n" "" techo-note-test-promo-subtree))
         (cut (techo-note-test-promo-cut
               (concat techo-note-test-promo-prefix subtree) (length techo-note-test-promo-prefix)
               (concat ":PROPERTIES:\n:TECHO_TAGS: [\"capture-only\"]\n:END:\n"
                       techo-note-test-promo-todos))))
    (should (equal (plist-get (plist-get cut :value) :tags) []))
    (should (string-search ":CLIENT: Maya\n:ID: " (plist-get cut :task)))
    (should (string-search "\n:TECHO_TAGS: []\n" (plist-get cut :task)))
    (should (string-prefix-p "* TODO Send proofs :press:\n" (plist-get cut :task)))
    (should (equal (techo-note-test-projected (plist-get cut :capture-after))
                   (plist-put (copy-sequence techo-note-test-promo-value) :tags [])))))

(ert-deftest techo-note-test-promotion-leaves-the-link-where-the-heading-was ()
  "The link takes the subtree's place, on a line of its own; the rest stays.
The subtree first in the Note's body, its only body, last with and
without a final newline, a heading line alone.  The blank lines that
end the subtree stay in the Note, after the link: they part it from
what follows as they parted the subtree.  The Task ends in a newline
and holds no blank line of theirs."
  (let ((top (concat techo-note-test-promo-drawer "#+title: Meeting\n"))
        (link (concat "[[id:" techo-note-test-promo-id "][Send proofs]]")))
    (dolist (case (list (list top "* TODO Send proofs\nBody.\n" "* Other\nText.\n"
                              (concat link "\n") "Body.\n")
                        (list top "* TODO Send proofs\nBody.\n" "" (concat link "\n") "Body.\n")
                        (list (concat top "* A\n") "** TODO Send proofs\nBody." "" link "Body.\n")
                        (list (concat top "* A\n") "** TODO Send proofs" "" link "")
                        (list (concat top "* A\n") "** TODO Send proofs\nBody.\n\n  \n" "* Other\n"
                              (concat link "\n\n  \n") "Body.\n")
                        (list (concat techo-note-test-promo-drawer "* A\n")
                              "** TODO Send proofs\nBody.\n\n" "** B\n" (concat link "\n\n") "Body.\n")))
      (pcase-let* ((`(,before ,subtree ,after ,left ,body) case)
                   (cut (techo-note-test-promo-cut (concat before subtree after) (length before))))
        (should (equal (list case (plist-get cut :note-after)) (list case (concat before left after))))
        (should (equal (list case (string-suffix-p (concat ":END:\n" body) (plist-get cut :task)))
                       (list case t)))
        (should (equal (list case (plist-get (plist-get cut :value) :body))
                       (list case body)))))))

(ert-deftest techo-note-test-promotion-carries-local-text-and-body-headings ()
  "Local-only text in the subtree goes with it, byte for byte, still local.
A LOGBOOK with a clock under the heading and a clock under a body
heading: the Task holds them where they were, its body does not; the
Note holds neither any more, and reads as before but for the link."
  (let* ((prefix (concat techo-note-test-promo-drawer "* Work\n"))
         (subtree (concat "** TODO Send proofs\n" techo-note-test-logbook "Body.\n*** Sub\n"
                          techo-note-test-clock "Sub prose.\n"))
         (cut (techo-note-test-promo-cut (concat prefix subtree) (length prefix))))
    (should (equal (plist-get cut :task)
                   (concat "* TODO Send proofs\n:PROPERTIES:\n:ID: " techo-note-test-promo-id
                           "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"
                           techo-note-test-logbook "Body.\n** Sub\n" techo-note-test-clock
                           "Sub prose.\n")))
    (should (equal (plist-get (plist-get cut :value) :body) "Body.\n* Sub\nSub prose.\n"))
    (should (equal (techo-note-test-projected (plist-get cut :capture-after)) (plist-get cut :value)))
    (should (equal (plist-get cut :note-after)
                   (concat prefix "[[id:" techo-note-test-promo-id "][Send proofs]]\n")))
    (should-not (techo-note-local-text-p (plist-get cut :note-after)))))

(ert-deftest techo-note-test-promotion-links-any-title ()
  "The link's description is the Task's title, as Org's link syntax takes it.
Brackets, a link of its own, a statistics cookie at its end: Org reads
one `id:' link to the Task, whose description is the title once its
zero width spaces are gone.  No keyword, priority cookie or native
tags in it; the Task's own title is as written."
  (dolist (title '("Fix [the] build" "Read [[https://orgmode.org][the manual]]" "Pack [1/3]"
                   "a]]b" "日本 [x]"))
    (let* ((prefix (concat techo-note-test-promo-drawer "* Work\n"))
           (cut (techo-note-test-promo-cut
                 (concat prefix "** TODO [#A] " title " :press:\nBody.\n") (length prefix))))
      (should (equal (list title (plist-get cut :title)
                           (techo-note-test-promo-org-links (plist-get cut :note-after)))
                     (list title title (list (list "id" techo-note-test-promo-id title)))))
      (should (equal (list title (plist-get (techo-note-test-projected (plist-get cut :capture-after))
                                            :title))
                     (list title title))))))

(ert-deftest techo-note-test-promotion-appends-to-any-capture-file ()
  "The Task goes at the capture file's end; every byte before it stays.
An empty file takes it alone.  A last line without a newline gets one.
A blank line goes before it, unless the file ends in one, or ends
inside a Task's subtree: there it would join that Task's body, so only
a missing newline is added, and that Task reads as it did."
  (let* ((task-file (concat "#+title: Errands\n" (techo-note-test-task-at 1 "Prose.\n")))
         (open (string-remove-suffix "\n" task-file))
         (under (concat "* Inbox\n" (techo-note-test-task-at 2 "Prose.\n"))))
    (dolist (case (list (cons "" "")
                        (cons techo-note-test-promo-todos (concat techo-note-test-promo-todos "\n"))
                        (cons (string-remove-suffix "\n" techo-note-test-promo-todos)
                              (concat techo-note-test-promo-todos "\n"))
                        (cons (concat techo-note-test-promo-todos "\n") (concat techo-note-test-promo-todos "\n"))
                        (cons (concat techo-note-test-promo-todos "  \n") (concat techo-note-test-promo-todos "  \n"))
                        (cons task-file task-file)
                        (cons open task-file)
                        (cons under under)))
      (let ((cut (techo-note-test-promo-cut techo-note-test-promo-note (length techo-note-test-promo-prefix)
                                            (car case))))
        (should (equal (list (car case) (plist-get cut :capture-after))
                       (list (car case) (concat (cdr case) techo-note-test-promo-task))))
        (should (equal (techo-note-test-projected (plist-get cut :capture-after)
                                                  (1- (length (techo-note-file-nodes (plist-get cut :capture-after)))))
                       techo-note-test-promo-value))))
    (dolist (file (list task-file open under))
      (let ((after (plist-get (techo-note-test-promo-cut techo-note-test-promo-note
                                                         (length techo-note-test-promo-prefix) file)
                              :capture-after)))
        (should (equal (list file (techo-note-test-projected after))
                       (list file (techo-note-test-projected file))))))))

(ert-deftest techo-note-test-promotion-reads-the-task-by-the-capture-file-s-keywords ()
  "The Task must read in the capture file as the TODO read in the Note.
The two files' keywords may differ: a TODO keyword both files hold is
taken.  One the capture file does not hold, or holds as done, would
read otherwise there, and is refused, `unrepresentable', the detail
`:capture'; never read again otherwise."
  (let ((note (lambda (keywords heading)
                (concat techo-note-test-promo-drawer keywords "* Work\n** " heading "\nBody.\n")))
        (start (lambda (keywords) (+ (length techo-note-test-promo-drawer) (length keywords) 7))))
    (dolist (case (list (list "#+TODO: TODO WAIT | DONE\n" "TODO Send" "#+TODO: TODO | DONE CANCELLED\n" 'cut)
                        (list "#+TODO: NEXT | DONE\n" "NEXT Send" "" '(unrepresentable :capture))
                        (list "" "TODO Send" "#+TODO: OPEN | TODO DONE\n" '(unrepresentable :capture))
                        (list "#+TODO: NEXT | DONE\n" "NEXT Send" "#+TODO: NEXT | DONE\n" 'cut)))
      (pcase-let ((`(,keywords ,heading ,capture ,rule) case))
        (should (equal (list case (techo-note-test-promo-rule
                                   (techo-note-test-promo-cut (funcall note keywords heading)
                                                              (funcall start keywords)
                                                              (concat capture "* TODO Pay printer\n"))))
                       (list case rule)))))))

(ert-deftest techo-note-test-promotion-reads-local-drawers-in-both-files ()
  "Text local in the Note and body in the capture file, or the reverse, is refused.
A drawer the capture file's LOG_INTO_DRAWER names, which the Note
lacks, would leave the server: the Note sends it, the Task would keep
it local, `unrepresentable', the detail `:local-in-task'.  One the
Note's names would be sent by the Task, the detail `:local-in-note'.
A subtree without such a drawer is taken."
  (let* ((journal ":Journal:\n- Note taken on [2026-12-01 Tue 10:00] \\\\\n  Called.\n:END:\n")
         (setting "#+PROPERTY: LOG_INTO_DRAWER Journal\n")
         (cut (lambda (in-note in-capture body)
                (let ((prefix (concat techo-note-test-promo-drawer in-note "* Work\n")))
                  (techo-note-test-promo-rule
                   (techo-note-test-promo-cut (concat prefix "** TODO Send proofs\n" body "Body.\n")
                                              (length prefix)
                                              (concat in-capture techo-note-test-promo-todos)))))))
    (should (equal (list (funcall cut "" setting journal) (funcall cut setting "" journal)
                         (funcall cut "" setting "") (funcall cut setting setting journal))
                   '((unrepresentable :local-in-task) (unrepresentable :local-in-note) cut cut)))))

(ert-deftest techo-note-test-promotion-counts-stars-in-odd-levels ()
  "Odd levels change nothing: stars are counted (C2).
A TODO of three stars with a body heading of five goes in with one and
three: two more, as before."
  (let* ((prefix (concat techo-note-test-promo-drawer "* Plans\n"))
         (cut (techo-note-test-promo-cut (concat prefix "*** TODO Send proofs\nBody.\n***** Sub\nx\n")
                                         (length prefix)
                                         (concat "#+STARTUP: odd\n" techo-note-test-promo-todos))))
    (should (string-suffix-p ":END:\nBody.\n*** Sub\nx\n" (plist-get cut :task)))
    (should (string-prefix-p "* TODO Send proofs\n" (plist-get cut :task)))
    (should (equal (plist-get (plist-get cut :value) :body) "Body.\n** Sub\nx\n"))))

(ert-deftest techo-note-test-promotion-refuses-what-cannot-be-a-task ()
  "C8: only a TODO in an enrolled Note, holding no Task, is promoted.
Each refusal names its reason, and nothing is cut: a heading done or
won't-do, one with no keyword, a Task already, one inside a Task, one
holding one, START at no heading line, a Project, a TODO with a parent
of its own (a promoted Task is top level), a TODO keyword line in it, a
TECHO_ID of its own, a capture file that is a Note, an ID the capture
file holds already."
  (let* ((top (concat techo-note-test-promo-drawer "* Work\n"))
         (keywords (concat techo-note-test-promo-drawer techo-note-test-keywords-line "* Work\n"))
         (project (string-replace "TECHO_KIND: note" "TECHO_KIND: project" top))
         (managed (lambda (heading)
                    (concat heading "\n:PROPERTIES:\n:ID: " (techo-note-test-id "9")
                            "\n:TECHO_KIND: task\n:END:\n")))
         (rule (lambda (note start &optional capture)
                 (techo-note-test-promo-rule (techo-note-test-promo-cut note start capture)))))
    (should (equal (list (funcall rule (concat top "** DONE Send\n") (length top))
                         (funcall rule (concat keywords "** CANCELLED Send\n") (length keywords))
                         (funcall rule (concat top "** Send\n") (length top))
                         (funcall rule (concat top (funcall managed "** TODO Send")) (length top))
                         (funcall rule (concat top (funcall managed "** TODO Outer") "*** TODO Send\n")
                                  (+ (length top) (length (funcall managed "** TODO Outer"))))
                         (funcall rule (concat top "** TODO Outer\n" (funcall managed "*** TODO Inner"))
                                  (length top))
                         (funcall rule (concat top "** TODO Send\n") (1+ (length top)))
                         (funcall rule (concat top "** TODO Send\n") (1- (length top)))
                         (funcall rule (concat project "** TODO Send\n") (length project))
                         (funcall rule (concat top "** TODO Send\n:PROPERTIES:\n:TECHO_PARENT: "
                                               (techo-note-test-id "8") "\n:END:\n")
                                  (length top))
                         (funcall rule (concat top "** TODO Send\n#+TODO: TODO | DONE SHUT\n") (length top))
                         (funcall rule (concat top "** TODO Send\n:PROPERTIES:\n"
                                               ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n"
                                               ":TECHO_ID: " (techo-note-test-id "8") "\n:END:\n")
                                  (length top))
                         (funcall rule (concat top "** TODO Send\n") (length top) top)
                         (funcall rule (concat top "** TODO Send\n") (length top)
                                  (concat "* TODO Other\n:PROPERTIES:\n:ID: " techo-note-test-promo-id
                                          "\n:TECHO_KIND: task\n:END:\n")))
                   (list '(not-todo "DONE") '(not-todo "WONTDO") '(no-keyword nil)
                         '(already-managed nil) '(nested-managed nil) '(nested-managed nil)
                         '(not-a-subtree nil) '(not-a-subtree nil) '(not-a-note "project")
                         '(outside-slice "TECHO_PARENT") '(unrepresentable :file-setting)
                         '(outside-slice "TECHO_ID") '(not-a-task-file nil)
                         (list 'id-taken techo-note-test-promo-id))))
    ;; One file under two names is the shell's to refuse; given one text
    ;; twice, the cut assumes nothing, and the Note is no Task file.
    (should (equal (funcall rule techo-note-test-promo-note (length techo-note-test-promo-prefix)
                            techo-note-test-promo-note)
                   '(not-a-task-file nil)))))

(ert-deftest techo-note-test-promotion-keeps-the-todo-s-own-id ()
  "A TODO with a v7 Org ID of its own keeps it: the Task is that node.
Enrolment's rule: links to it, in this Note or elsewhere, find the Task.
The ID it was given goes unused.  Its ID line is the person's text."
  (let* ((own (techo-note-test-id "bb"))
         (prefix (concat techo-note-test-promo-drawer "See [[id:" own "][it]].\n* Work\n"))
         (cut (techo-note-test-promo-cut
               (concat prefix "** TODO Send proofs\n:PROPERTIES:\n:ID: " own "\n:END:\nBody.\n")
               (length prefix))))
    (should (equal (list (plist-get cut :task-id) (plist-get (plist-get cut :value) :id))
                   (list own own)))
    (should (equal (plist-get cut :note-after)
                   (concat prefix "[[id:" own "][Send proofs]]\n")))
    (should (string-search (concat ":ID: " own "\n:TECHO_KIND: task\n") (plist-get cut :task)))))

;;;; The review's findings (M3c8a's review)

(ert-deftest techo-note-test-promotion-refuses-a-link-the-note-holds ()
  "A Note holding the line the link would be is not cut: `link-taken'.
The TODO has its own v7 ID and the Note links to it on a line of its
own, as `org-insert-link' leaves one.  Cut, the Note would hold the
link twice, and recovery could take an uncut Note, edited in its
subtree, for cut: the TODO in the Note and in the capture file both.
A link to it inside a line of prose is no such line: taken."
  (let* ((own (techo-note-test-id "bb"))
         (link (concat "[[id:" own "][Send proofs]]"))
         (todo (concat "** TODO Send proofs\n:PROPERTIES:\n:ID: " own "\n:END:\nBody.\n** Next\n"))
         (alone (concat techo-note-test-promo-drawer "#+title: Meeting\n" link "\n* Work\n"))
         (inline (concat techo-note-test-promo-drawer "#+title: Meeting\nSee " link ".\n* Work\n")))
    (should (equal (techo-note-test-promo-rule (techo-note-test-promo-cut (concat alone todo) (length alone)))
                   (list 'link-taken link)))
    (should (eq (techo-note-test-promo-rule (techo-note-test-promo-cut (concat inline todo) (length inline)))
                'cut))))

(ert-deftest techo-note-test-promotion-recovery-never-takes-an-uncut-note-for-cut ()
  "A link line and no whole subtree is cut only with the TODO's heading line gone.
After the Task save, the person pastes a link to the new Task into the
Note on a line of its own and edits the TODO: the link once, the
subtree at no heading, but its heading line still there.  Taken for
cut, the TODO would stay in the Note with the Task made too.  Review,
`source-diverged'.  The same with a line typed under the TODO."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (capture (plist-get cut :capture-after)))
    (dolist (note (list (concat (string-replace "Use crème stock.\n" "Use crème stock, not matte.\n"
                                                techo-note-test-promo-note)
                                techo-note-test-promo-link)
                        (concat (string-replace "- [ ] Blue sheet\n" "- [ ] Blue sheet\nMore.\n"
                                                techo-note-test-promo-note)
                                techo-note-test-promo-link)))
      (should (equal (techo-note-test-promo-step intent note capture t)
                     '(:step review :reason source-diverged :detail nil))))))

(ert-deftest techo-note-test-promotion-refuses-prose-a-task-would-keep-local ()
  "Lines local in the Task but body in the Note, or the reverse, are refused.
The TODO's own LOG_INTO_DRAWER or CLOCK_INTO_DRAWER names a drawer: in
the Note only the Note's own drawer and settings name local drawers,
so the drawer's prose is body and syncs; as a Task its own drawer names
it, and it would leave the server.  `unrepresentable', the detail
`:local-in-task'.  The same drawer named a count, or empty, is taken."
  (dolist (case '(("LOG_INTO_DRAWER" "Journal" (unrepresentable :local-in-task))
                  ("CLOCK_INTO_DRAWER" "Timesheet" (unrepresentable :local-in-task))
                  ("CLOCK_INTO_DRAWER" "2" cut)))
    (pcase-let* ((`(,key ,name ,rule) case)
                 (prefix (concat techo-note-test-promo-drawer "#+title: Meeting\n* Work\n"))
                 (note (concat prefix "** TODO Send proofs\n:PROPERTIES:\n:" key ": " name "\n:END:\n"
                               ":Journal:\nCalled Maya, she wants blue.\n:END:\n:Timesheet:\nMore.\n:END:\n"
                               "Body.\n")))
      (should (equal (list case (techo-note-test-promo-rule (techo-note-test-promo-cut note (length prefix))))
                     (list case rule))))))

(ert-deftest techo-note-test-promotion-a-blank-line-after-the-task-is-no-edit ()
  "A heading appended after the Task, a blank line before it: the Task is written.
`org-capture' with `:empty-lines' 1, or any writer that parts headings
by a blank line: the Task's subtree then ends in that blank line.  Its
subtree is compared without the blank lines that end it."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (capture (concat (plist-get cut :capture-after) "\n* TODO Call Maya\n")))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note capture t)
                   (list :step 'write-source :text (plist-get cut :note-after))))
    (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after) capture t)
                   '(:step finalise)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note
                                               (concat (plist-get cut :capture-after) "Edit.\n") t)
                   '(:step review :reason target-differs :detail nil)))))

(ert-deftest techo-note-test-promotion-refuses-a-link-something-above-would-take ()
  "The link must not join an element above it: `unrepresentable', `:link-joins'.
Org reads it in a paragraph with no affiliated keyword, in a section.
A bare `#+RESULTS:' above the TODO (a block run again replaces it, the
link too), `#+NAME:' or `#+CAPTION:', or a footnote definition it would
fall into, are refused.  A line of prose above it, a paragraph the link
continues, is taken: nothing there takes the link away."
  (dolist (case (list (cons "#+begin_src emacs-lisp\n(ignore)\n#+end_src\n\n#+RESULTS:\n" '(unrepresentable :link-joins))
                      (cons "#+NAME: proofs\n" '(unrepresentable :link-joins))
                      (cons "#+CAPTION: Proofs\n" '(unrepresentable :link-joins))
                      (cons "[fn:1] A footnote.\n" '(unrepresentable :link-joins))
                      (cons "Some prose.\n" 'cut)
                      (cons "Some prose.\n\n" 'cut)))
    (let ((prefix (concat techo-note-test-promo-drawer "* Work\n" (car case))))
      (should (equal (list (car case) (techo-note-test-promo-rule
                                       (techo-note-test-promo-cut (concat prefix "** TODO Send proofs\nBody.\n")
                                                                  (length prefix))))
                     (list (car case) (cdr case)))))))

(ert-deftest techo-note-test-promotion-refuses-file-wide-settings ()
  "A subtree holding a line Org reads file-wide is refused: `:file-setting'.
#+FILETAGS:, #+PROPERTY:, #+STARTUP:, #+CATEGORY:, #+SETUPFILE: or a
TODO keyword line would change how Org reads every Task in the capture
file, and the Note would lose it.  Org's own list of in-buffer settings
says which, `org-options-keywords'.  Such a line in a block is none."
  (dolist (line '("#+FILETAGS: :press:\n" "#+PROPERTY: LOGGING nil\n" "#+STARTUP: odd\n"
                  "#+CATEGORY: press\n" "#+SETUPFILE: ~/setup.org\n" "#+TODO: TODO | DONE SHUT\n"))
    (let ((prefix (concat techo-note-test-promo-drawer "* Work\n")))
      (should (equal (list line (techo-note-test-promo-rule
                                 (techo-note-test-promo-cut (concat prefix "** TODO Send proofs\n" line "Body.\n")
                                                            (length prefix))))
                     (list line '(unrepresentable :file-setting))))))
  (let ((prefix (concat techo-note-test-promo-drawer "* Work\n")))
    (should (eq (techo-note-test-promo-rule
                 (techo-note-test-promo-cut
                  (concat prefix "** TODO Send proofs\n#+begin_example\n#+FILETAGS: :press:\n#+end_example\n")
                  (length prefix)))
                'cut))))

(ert-deftest techo-note-test-promotion-says-what-becomes-local ()
  "The cut lists what of the subtree stops syncing by the promotion: `:made-local'.
In the Note the heading line, planning line and drawer are body, and
sync; in the Task native tags, the priority cookie, `CLOSED:', a
timestamp's repeater or warning and a time range's end, and its own
properties not Techo's are local.  Only those present, in that order."
  (let ((prefix (concat techo-note-test-promo-drawer "* Work\n")))
    (dolist (case '(("** TODO Send\n" nil)
                    ("** TODO Send :press:\n" (tags))
                    ("** TODO [#A] Send\n" (priority))
                    ("** TODO Send\nCLOSED: [2026-11-30 Mon 10:00]\n" (closed))
                    ("** TODO Send\nDEADLINE: <2026-12-01 Tue +1w>\n" (repeater))
                    ("** TODO Send\nSCHEDULED: <2026-12-01 Tue -2d>\n" (repeater))
                    ("** TODO Send\nSCHEDULED: <2026-12-01 Tue 09:00-10:00>\n" (range))
                    ("** TODO Send\n:PROPERTIES:\n:CLIENT: Maya\n:END:\n" (properties))
                    ("** TODO Send\n:PROPERTIES:\n:TECHO_TAGS: [\"a\"]\n:END:\n" nil)
                    ("** TODO [#A] Send :press:\nCLOSED: [2026-11-30 Mon 10:00] DEADLINE: <2026-12-01 Tue 09:00-10:00 +1w>\n:PROPERTIES:\n:CLIENT: Maya\n:END:\n"
                     (tags priority closed repeater range properties))))
      (let ((cut (techo-note-test-promo-cut (concat prefix (car case) "Body.\n") (length prefix))))
        (should (equal (list (car case) (plist-get cut :refused) (plist-get cut :made-local))
                       (list (car case) nil (cadr case))))))))

(ert-deftest techo-note-test-promotion-intent-holds-what-recovery-needs ()
  "The intent has what recovery needs, for the shell to store.
Both IDs, the capture file's name as given, the Note's hashes before and
after, the cut's place, subtree and link, whether that
subtree is the only one so in the Note, the Task as appended and its
value, and the write-start marker, not set.  The after-text is
rebuilt from the before-text by the place, subtree and link."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (note techo-note-test-promo-note))
    (should (equal intent
                   (list :note-id techo-note-test-promo-note-id :task-id techo-note-test-promo-id
                         :capture "todos.org"
                         :before (techo-note-node-hash note 0 (length note))
                         :after (techo-note-node-hash (plist-get cut :note-after) 0
                                                      (length (plist-get cut :note-after)))
                         :start (length techo-note-test-promo-prefix)
                         :subtree techo-note-test-promo-subtree :link techo-note-test-promo-link
                         :unique t :task techo-note-test-promo-task :value techo-note-test-promo-value
                         :started nil)))
    (should (equal (concat (substring note 0 (plist-get intent :start)) (plist-get intent :link)
                           (substring note (+ (plist-get intent :start)
                                              (length (plist-get intent :subtree)))))
                   (plist-get cut :note-after)))))

;;;; The interruption table, as decisions (task-promotion.md)

(ert-deftest techo-note-test-promotion-row-before-the-intent-commits ()
  "Both original files survive; a new invocation can promote the TODO.
What the pure part pins: the cut writes nothing, not even into the
strings it is given, and keeps nothing.  A new invocation, with the
fresh ID the shell makes for it, cuts the same Note and capture file
alike but for the ID, so a retry makes no second, different Task.  That
nothing reaches a file before the intent commits is M3c8b's, the
shell's."
  (let* ((note (copy-sequence techo-note-test-promo-note))
         (capture (copy-sequence techo-note-test-promo-todos))
         (start (length techo-note-test-promo-prefix))
         (cut (techo-note-test-promo-cut note start capture))
         (again (techo-note-promote-cut note start capture (techo-note-test-id "3") nil nil
                                        techo-note-test-promo-config)))
    (should (equal (list note capture) (list techo-note-test-promo-note techo-note-test-promo-todos)))
    (should (equal (techo-note-test-promo-cut note start capture) cut))
    (should (equal (mapcar (lambda (key) (string-replace (techo-note-test-id "3") techo-note-test-promo-id
                                                         (plist-get again key)))
                           '(:note-after :task :capture-after :link))
                   (mapcar (lambda (key) (plist-get cut key)) '(:note-after :task :capture-after :link))))))

(ert-deftest techo-note-test-promotion-row-after-the-intent-commits ()
  "Before either file save: resume with the recorded ID, complete both saves.
The Task is written first, the marker set before it; then the Note;
then the finalisation."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note techo-note-test-promo-todos)
                   (list :step 'write-target :text (plist-get cut :capture-after))))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note
                                               (plist-get cut :capture-after) t)
                   (list :step 'write-source :text (plist-get cut :note-after))))
    (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after)
                                               (plist-get cut :capture-after) t)
                   '(:step finalise)))))

(ert-deftest techo-note-test-promotion-row-after-the-marker-before-the-task-save ()
  "An absent target enters review: both files and the intent survive.
Once the marker is set, a missing Task could be the person's deletion."
  (pcase-let ((`(,_ . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note techo-note-test-promo-todos t)
                   '(:step review :reason target-missing :detail nil)))))

(ert-deftest techo-note-test-promotion-row-after-the-task-save-before-the-note-save ()
  "The Task is recognised by its ID, and only the source subtree replaced."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note
                                               (plist-get cut :capture-after) t)
                   (list :step 'write-source :text (plist-get cut :note-after))))))

(ert-deftest techo-note-test-promotion-row-after-the-note-save-before-finalisation ()
  "Both edits are recognised; the two sync operations are published."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after)
                                               (plist-get cut :capture-after) t)
                   '(:step finalise)))))

(ert-deftest techo-note-test-promotion-row-during-the-final-transaction ()
  "A partial publication rolls back; recovery publishes both operations.
The rolled-back store holds the intent, marker set, as it was before
the transaction: both files written, recovery finalises.  The pure
decision is the row \"after the Note save, before finalisation\"'s
twin, `techo-note-test-promotion-row-after-the-note-save-before-finalisation';
the rollback is the shell's (M3c8b)."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after)
                                               (plist-get cut :capture-after) t)
                   '(:step finalise)))))

(ert-deftest techo-note-test-promotion-row-after-the-final-commit ()
  "A rescan finds the work complete: nothing is written again.
The final commit retires the intent; should it be read once more, the
files it finds are finished, and recovery writes neither: it finalises,
which the store makes once.  The pure decision is the one
`techo-note-test-promotion-row-after-the-note-save-before-finalisation'
pins; that the intent is gone is the shell's (M3c8b)."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (dotimes (_ 2)
      (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after)
                                                 (plist-get cut :capture-after) t)
                     '(:step finalise))))))

(ert-deftest techo-note-test-promotion-row-a-second-restart-during-recovery ()
  "After the Task save, then again after the Note save: a second restart finalises."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (let ((step (techo-note-test-promo-step intent techo-note-test-promo-note
                                            (plist-get cut :capture-after) t)))
      (should (eq (plist-get step :step) 'write-source))
      (should (equal (techo-note-test-promo-step intent (plist-get step :text)
                                                 (plist-get cut :capture-after) t)
                     '(:step finalise))))))

(ert-deftest techo-note-test-promotion-row-an-edit-to-the-source-or-the-subtree ()
  "After the Task save, an edit to the promoted subtree pauses for review.
In the Note's subtree, or in the Task in the capture file: both files
and the intent stay.  Production differs from the probe for an edit
elsewhere in the Note, the probe's own: the next row's rule takes it."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (capture (plist-get cut :capture-after))
               (inside (string-replace "Use crème stock.\n" "Use crème stock.\nNew user edit.\n"
                                       techo-note-test-promo-note)))
    (should (equal (techo-note-test-promo-step intent inside capture t)
                   '(:step review :reason source-diverged :detail nil)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note
                                               (concat capture "New user edit.\n") t)
                   '(:step review :reason target-differs :detail nil)))
    (should (equal (techo-note-test-promo-step intent (concat techo-note-test-promo-note "New user edit.\n")
                                               capture t)
                   (list :step 'write-source
                         :text (concat (plist-get cut :note-after) "New user edit.\n"))))))

(ert-deftest techo-note-test-promotion-row-the-target-deleted-or-duplicated ()
  "After the Task save, a Task deleted or its ID twice: review, nothing written."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (capture (plist-get cut :capture-after)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note techo-note-test-promo-todos t)
                   '(:step review :reason target-missing :detail nil)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note
                                               (concat capture techo-note-test-promo-task) t)
                   '(:step review :reason target-twice :detail nil)))))

(ert-deftest techo-note-test-promotion-row-an-edit-to-a-sibling-heading ()
  "After the intent commit or the Task save, a sibling's edit is kept.
In the capture file, as the probe does: its unrelated TODO renamed.
In the Note, production's rule: the subtree is found whole, once, at
a heading, and only it is cut.  Either way recovery ends with one Task
and one link, the edit in place."
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (studio (string-replace "Pay printer" "Pay studio" techo-note-test-promo-todos))
               (note (string-replace "Different job" "Another job" techo-note-test-promo-note))
               (note-after (string-replace "Different job" "Another job" (plist-get cut :note-after))))
    (dolist (case (list (cons techo-note-test-promo-note studio) (cons note techo-note-test-promo-todos)
                        (cons note studio)))
      (pcase-let* ((`(,source . ,capture) case)
                   (target (concat capture "\n" techo-note-test-promo-task))
                   (left (if (eq source note) note-after (plist-get cut :note-after))))
        (should (equal (techo-note-test-promo-step intent source capture)
                       (list :step 'write-target :text target)))
        (should (equal (techo-note-test-promo-step intent source target t)
                       (list :step 'write-source :text left)))
        (should (equal (techo-note-test-promo-step intent left target t) '(:step finalise)))))))

(ert-deftest techo-note-test-promotion-a-sibling-task-edited-meanwhile ()
  "The hooks probe's sibling: another Task in the capture file, edited.
Recovery finds the promoted Task by its ID, leaves the capture file as
it is, and finishes the link (probe-promotion-hooks.el, \"Edit a
sibling\").  The capture file ends in that Task: no blank line joins it."
  (let* ((sibling (concat techo-note-test-promo-todos "* TODO Bind edition\n:PROPERTIES:\n:ID: "
                          (techo-note-test-id "3") "\n:TECHO_KIND: task\n:END:\nSmyth sewn.\n"))
         (cut (techo-note-test-promo-cut techo-note-test-promo-note (length techo-note-test-promo-prefix)
                                         sibling))
         (intent (techo-note-promote-intent cut "todos.org"))
         (edited (string-replace "Smyth sewn." "Smyth sewn, cloth." (plist-get cut :capture-after))))
    (should (equal (plist-get cut :capture-after) (concat sibling techo-note-test-promo-task)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note edited t)
                   (list :step 'write-source :text (plist-get cut :note-after))))))

;;;; Recovery's other cases

(ert-deftest techo-note-test-promotion-recovery-with-a-file-missing ()
  "A file missing: review, but for a capture file before the marker.
A missing Note pauses for review.  A missing capture file before the
marker takes the Task alone, a file to make; after the marker, review."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent nil (plist-get cut :capture-after) t)
                   '(:step review :reason source-missing :detail nil)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note nil)
                   (list :step 'write-target :text techo-note-test-promo-task)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note nil t)
                   '(:step review :reason target-missing :detail nil)))))

(ert-deftest techo-note-test-promotion-recovery-retires-an-untouched-intent ()
  "Nothing written, the Note as it was, and the Task can no longer go in: retire.
The capture file's keywords changed before the marker: the Task would
read otherwise there.  Nothing of the promotion is in either file; a
new invocation is refused for the same reason (L4).  With the Note
edited meanwhile, the intent stays for review."
  (pcase-let* ((`(,_ . ,intent) (techo-note-test-promo-probe))
               (capture (concat "#+TODO: OPEN | TODO DONE\n" techo-note-test-promo-todos)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note capture)
                   '(:step retire :reason unrepresentable :detail :capture)))
    (should (equal (techo-note-test-promo-rule
                    (techo-note-test-promo-cut techo-note-test-promo-note
                                               (length techo-note-test-promo-prefix) capture))
                   '(unrepresentable :capture)))
    (should (equal (techo-note-test-promo-step intent (concat techo-note-test-promo-note "Edit.\n") capture)
                   '(:step review :reason unrepresentable :detail :capture)))))

(ert-deftest techo-note-test-promotion-recovery-refuses-what-the-steps-never-leave ()
  "States the steps never leave pause for review.
A Task in the capture file with no marker set; the Note cut with no
Task written."
  (pcase-let ((`(,cut . ,intent) (techo-note-test-promo-probe)))
    (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note (plist-get cut :capture-after))
                   '(:step review :reason target-unmarked :detail nil)))
    (should (equal (techo-note-test-promo-step intent (plist-get cut :note-after) techo-note-test-promo-todos)
                   '(:step review :reason cut-before-target :detail nil)))))

(ert-deftest techo-note-test-promotion-recovery-after-the-note-was-edited ()
  "The Note edited after its cut: its link there once, no subtree, is cut.
Edited before its cut, around the subtree: the subtree found whole and
once is cut, the edit kept.  Two such subtrees, or one where the cut
found two, or the link and the subtree both: review.  A Note that no
longer reads as the same Note: review."
  (let* ((twin "** TODO Twin\n")
         (prefix (concat techo-note-test-promo-drawer "* Work\n"))
         (note (concat prefix twin "* Between\n" twin))
         (cut (techo-note-test-promo-cut note (length prefix)))
         (intent (techo-note-promote-intent cut "todos.org"))
         (capture (plist-get cut :capture-after)))
    (should-not (plist-get intent :unique))
    (should (equal (techo-note-test-promo-step intent note capture t)
                   (list :step 'write-source :text (plist-get cut :note-after))))
    (should (equal (techo-note-test-promo-step intent (concat note "Edit.\n") capture t)
                   '(:step review :reason source-diverged :detail nil))))
  (pcase-let* ((`(,cut . ,intent) (techo-note-test-promo-probe))
               (capture (plist-get cut :capture-after))
               (after (plist-get cut :note-after)))
    (should (equal (techo-note-test-promo-step intent (concat after "Edit.\n") capture t)
                   '(:step finalise)))
    (should (equal (techo-note-test-promo-step intent (concat after "Edit.\n" techo-note-test-promo-link)
                                               capture t)
                   '(:step review :reason source-diverged :detail nil)))
    (should (equal (techo-note-test-promo-step intent (concat after techo-note-test-promo-subtree) capture t)
                   '(:step review :reason source-diverged :detail nil)))
    (should (equal (techo-note-test-promo-step
                    intent (concat techo-note-test-promo-note "*** Doubled\n" techo-note-test-promo-subtree)
                    capture t)
                   '(:step review :reason source-diverged :detail nil)))
    (should (equal (techo-note-test-promo-step
                    intent (string-replace techo-note-test-promo-note-id (techo-note-test-id "77")
                                           (concat techo-note-test-promo-note "Edit.\n"))
                    capture t)
                   '(:step review :reason source-diverged :detail nil)))
    ;; Edited above the subtree so that the link, cut there, would join it.
    (should (equal (techo-note-test-promo-step
                    intent (concat (string-remove-suffix "\n" techo-note-test-promo-prefix) "\n#+RESULTS:\n"
                                   techo-note-test-promo-subtree techo-note-test-promo-tail)
                    capture t)
                   '(:step review :reason source-diverged :detail nil)))))

;;;; The laws, on random Notes and capture files

(defun techo-note-test-promo-heading (level)
  "Return a random heading's own lines at LEVEL stars, for a Note.
Its line, perhaps a planning line, a drawer and local text, then prose
and perhaps blank lines."
  (concat (make-string level ?*) " "
          (seq-random-elt '("TODO " "TODO " "TODO " "NEXT " "DONE " "CANCELLED " ""))
          (seq-random-elt '("" "[#A] "))
          (seq-random-elt '("Send proofs" "Twin" "日本の件" "Fix [the] build" "Pack [1/3]"
                            "Read [[https://orgmode.org][the manual]]" "a]]b" ""))
          (seq-random-elt '("" " :press:" "   :a:b:"))
          "\n"
          (seq-random-elt '("" "" "DEADLINE: <2026-12-01 Tue>\n" "SCHEDULED: <2026-12-02 Wed 09:00 +1w>\n"
                            "CLOSED: [2026-11-30 Mon 10:00] DEADLINE: <2026-12-04 Fri>\n"))
          (seq-random-elt (list "" "" ":PROPERTIES:\n:CLIENT: Maya\n:END:\n"
                                ":PROPERTIES:\n:TECHO_TAGS: [\"press\",\"日本\"]\n:END:\n"
                                (concat ":PROPERTIES:\n:ID: " techo-note-test-promo-own "\n:END:\n")
                                ":PROPERTIES:\n:LOG_INTO_DRAWER: Journal\n:END:\n"))
          (if (zerop (random 4)) techo-note-test-logbook "")
          (if (zerop (random 4)) ":Journal:\n- Note taken on [2026-12-01 Tue 10:00] \\\\\n  Called.\n:END:\n" "")
          (techo-note-test-splice-text 2)
          (seq-random-elt '("" "" "\n" "\n  \n"))))

(defun techo-note-test-promo-random-note ()
  "Return a random Note: its drawer, a title, perhaps its keywords, headings."
  (let ((parts (list (concat (string-remove-suffix ":TECHO_TAGS: [\"note-only\"]\n:END:\n"
                                                   techo-note-test-promo-drawer)
                             (seq-random-elt '("" ":TECHO_TAGS: [\"note-only\"]\n")) ":END:\n")
                     (seq-random-elt '("" "#+title: Meeting\n"))
                     (seq-random-elt (list "" "" techo-note-test-keywords-line
                                           "#+PROPERTY: LOG_INTO_DRAWER Journal\n"))
                     (seq-random-elt (list "" "" "" (concat "[[id:" techo-note-test-promo-own
                                                            "][Send proofs]]\n")))
                     (techo-note-test-splice-text 2)))
        (level 0))
    (dotimes (_ (1+ (random 6)))
      (setq level (1+ (random (min 4 (1+ level)))))
      (setq parts (append parts (list (techo-note-test-promo-heading level)))))
    (let ((text (apply #'concat parts)))
      (if (zerop (random 4)) (string-remove-suffix "\n" text) text))))

(defun techo-note-test-promo-random-capture ()
  "Return a random capture file: empty, or plain TODOs, Tasks and text."
  (if (zerop (random 6))
      ""
    (let ((parts (list (seq-random-elt '("" "#+title: TODOs\n"))
                       (seq-random-elt (list "" "" techo-note-test-keywords-line "#+TODO: OPEN | TODO DONE\n"))
                       (seq-random-elt '("" "" "#+PROPERTY: LOG_INTO_DRAWER Journal\n")))))
      (dotimes (k (random 4))
        (setq parts (append parts
                            (list (seq-random-elt
                                   (list "* TODO Pay printer\nKeep this local.\n" "Loose text.\n" "\n"
                                         (string-replace (techo-note-test-id "c") (techo-note-test-id (format "f%d" k))
                                                         (techo-note-test-task-at (1+ (random 2))
                                                                                  "Prose.\n"))))))))
      (let ((text (apply #'concat parts)))
        (if (zerop (random 4)) (string-remove-suffix "\n" text) text)))))

(defun techo-note-test-promo-headings (text)
  "Return the start of each heading line of TEXT."
  (let ((pos 0) (starts nil))
    (dolist (line (techo-note--lines text))
      (when (techo-note--heading-level line) (push pos starts))
      (setq pos (+ pos (length line))))
    (nreverse starts)))

(defun techo-note-test-promo-law-a (note cut)
  "Return nil when the Note after CUT is NOTE's reading but for the subtree.
Its title, tags, props and ID as they were; its body the same lines
but for the subtree's, which are now the link's line alone.  Else a
word for what is wrong."
  (let* ((was (plist-get (techo-note-project note techo-note-test-promo-config) :value))
         (now (plist-get (techo-note-project (plist-get cut :note-after) techo-note-test-promo-config)
                         :value))
         (old (techo-note--lines (plist-get was :body)))
         (new (techo-note--lines (plist-get now :body)))
         (link (techo-note--normal-body (plist-get cut :link)))
         (at (cl-position link new :test #'equal))
         (tail (and at (nthcdr (1+ at) new)))
         (middle (and at (seq-subseq old at (- (length old) (length tail)))))
         (lines (techo-note--lines (techo-note--normal-body (plist-get cut :subtree)))))
    (cond ((not (and was now)) 'refused)
          ((not (equal (plist-put (copy-sequence was) :body nil) (plist-put (copy-sequence now) :body nil)))
           'fields)
          ((not (and at (= (cl-count link new :test #'equal) 1))) 'no-link)
          ((not (and (equal (seq-take old at) (seq-take new at))
                     (equal (last old (length tail)) tail)))
           'outside)
          ;; The lines the link took are the subtree's, in order, from its heading.
          ((not (and middle (equal (car middle) (car lines))
                     (let ((rest lines) (in t))
                       (dolist (line middle in)
                         (let ((found (member line rest)))
                           (if found (setq rest (cdr found)) (setq in nil)))))))
           'middle))))

(defun techo-note-test-promo-law-b (note start capture cut)
  "Return nil when CUT's capture file is CAPTURE and the Task alone, read alike.
Every byte of CAPTURE first; its nodes as they were, read as they were,
then one node more, the Task, last; the Task reads as the TODO at
START of NOTE reads there, enrolled, but for the blank lines that end
it.  Else a word for what is wrong."
  (let* ((after (plist-get cut :capture-after)) (at (plist-get cut :task-start))
         (id (plist-get cut :task-id))
         (old (techo-note-file-nodes capture)) (new (techo-note-file-nodes after))
         (enrolled (plist-get (techo-note-heading-enrol-text note start id nil t) :text))
         (in-note (plist-get (techo-note-heading-project
                              enrolled start
                              (plist-get (seq-find (lambda (node) (= (plist-get node :start) start))
                                                   (techo-note-file-nodes enrolled))
                                         :end)
                              nil techo-note-test-task-config)
                             :value))
         (in-capture (plist-get (techo-note-heading-project after at (length after) nil
                                                            techo-note-test-task-config)
                                :value)))
    (cond ((not (string-prefix-p capture after)) 'bytes)
          ((not (equal (substring after at) (plist-get cut :task))) 'task)
          ((not (and (= (length new) (1+ (length old)))
                     (equal (mapcar (lambda (node) (list (plist-get node :id) (plist-get node :start))) old)
                            (mapcar (lambda (node) (list (plist-get node :id) (plist-get node :start)))
                                    (butlast new)))
                     (equal (list (plist-get (car (last new)) :id) (plist-get (car (last new)) :start)
                                  (plist-get (car (last new)) :end))
                            (list id at (length after)))))
           'nodes)
          ((not (cl-every (lambda (o n)
                            (equal (techo-note-heading-project capture (plist-get o :start) (plist-get o :end))
                                   (techo-note-heading-project after (plist-get n :start) (plist-get n :end))))
                          old (butlast new)))
           'others)
          ((not (and in-note in-capture
                     (equal (plist-put (copy-sequence in-note) :body nil)
                            (plist-put (copy-sequence in-capture) :body nil))
                     (string-prefix-p (plist-get in-capture :body) (plist-get in-note :body))
                     (string-match-p "\\`[ \t\n]*\\'" (substring (plist-get in-note :body)
                                                                (length (plist-get in-capture :body))))))
           'reading))))

(ert-deftest techo-note-test-promotion-bounds-agree-with-org ()
  "The subtree a promotion cuts ends where Org's does.
On random Notes, at any heading: where `org-end-of-subtree' goes, blank
lines and a last line with no newline included."
  (let ((bad nil))
    (dolist (case (techo-note-test-promo-cases "techo-note-promotion-bounds" 200))
      (let ((note (nth 0 case)) (start (nth 2 case)))
        (with-temp-buffer
          (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
          (insert note)
          (goto-char (1+ start))
          (unless (and (org-at-heading-p)
                       (= (save-excursion (org-end-of-subtree t t) (1- (point)))
                          (cdr (techo-note--subtree-ends note start))))
            (push (list note start) bad)))))
    (should (equal bad nil))))

(ert-deftest techo-note-test-promotion-laws ()
  "On random Notes and capture files, a cut keeps the four laws.
\(a) The Note after reads as before, but for the subtree's lines, now
the link's.  (b) The capture file after is every byte it was, then
one node more, reading as the TODO read in the Note.  (c) The same
inputs cut the same bytes.  (d) Recovery after each prefix of the
steps returns the next step, the same each time it is asked."
  (let ((counts nil) (bad nil))
    (dolist (case (techo-note-test-promo-cases "techo-note-promotion" 400))
      (let* ((note (nth 0 case)) (capture (nth 1 case)) (start (nth 2 case))
             (cut (techo-note-test-promo-cut note start capture))
             (branch (if (plist-get cut :refused)
                         (list (plist-get cut :refused) (plist-get cut :detail))
                       'cut)))
        (setf (alist-get branch counts nil nil #'equal) (1+ (alist-get branch counts 0 nil #'equal)))
        (unless (plist-get cut :refused)
          (let* ((intent (techo-note-promote-intent cut "todos.org"))
                 (marked (plist-put (copy-sequence intent) :started t))
                 (note-after (plist-get cut :note-after))
                 (capture-after (plist-get cut :capture-after))
                 (steps (lambda ()
                          (mapcar (lambda (now)
                                    (techo-note-promote-recover (nth 0 now) (nth 1 now) (nth 2 now)
                                                                techo-note-test-promo-config))
                                  (list (list intent note capture) (list marked note capture)
                                        (list marked note capture-after)
                                        (list marked note-after capture-after))))))
            (let ((law (techo-note-test-promo-law-a note cut)))
              (when law (push (list 'a law note start capture) bad)))
            (let ((law (techo-note-test-promo-law-b note start capture cut)))
              (when law (push (list 'b law note start capture) bad)))
            (unless (equal (techo-note-test-promo-cut note start capture) cut)
              (push (list 'c note start capture) bad))
            (unless (and (equal (funcall steps)
                                (list (list :step 'write-target :text capture-after)
                                      '(:step review :reason target-missing :detail nil)
                                      (list :step 'write-source :text note-after)
                                      '(:step finalise)))
                         (equal (funcall steps) (funcall steps)))
              (push (list 'd note start capture) bad))))))
    (message "Promotion laws, cases by branch: %S" counts)
    (should (equal bad nil))
    ;; Not a fuzz of refusals, nor of one refusal.
    (should (> (alist-get 'cut counts 0) 100))
    (dolist (branch '((not-todo "DONE") (not-todo "WONTDO") (no-keyword nil) (unrepresentable :capture)))
      (should (> (alist-get branch counts 0 nil #'equal) 5)))))

(defun techo-note-test-promo-one-task-p (capture cut)
  "Return non-nil when CAPTURE has CUT's Task once, as it was appended."
  (let ((tasks (seq-filter (lambda (node) (equal (plist-get node :id) (plist-get cut :task-id)))
                           (techo-note-file-nodes (or capture "")))))
    (and (= (length tasks) 1)
         (equal (substring capture (plist-get (car tasks) :start)
                           (car (techo-note--subtree-ends capture (plist-get (car tasks) :start))))
                (plist-get cut :task)))))

(defun techo-note-test-promo-spliced-p (source text cut)
  "Return non-nil when TEXT is SOURCE with one copy of CUT's subtree made its link."
  (let ((subtree (plist-get cut :subtree)) (pos 0) (found nil))
    (while (and source (not found) (setq pos (string-search subtree source pos)))
      (setq found (equal text (concat (substring source 0 pos) (plist-get cut :link)
                                      (substring source (+ pos (length subtree)))))
            pos (1+ pos)))
    found))

(defun techo-note-test-promo-copies (text cut)
  "Return how many times CUT's subtree is in TEXT."
  (let ((pos 0) (count 0))
    (while (and text (setq pos (string-search (plist-get cut :subtree) text pos)))
      (setq count (1+ count) pos (1+ pos)))
    count))

(defun techo-note-test-promo-edit (text draw)
  "Return TEXT with a line of the person's put in at a line's start, and the line.
\(NEW . LINE).  DRAW, a random number, chooses the line's start and
names the line.  Nil TEXT stays nil."
  (and text
       (let* ((line (format "Edit %d.\n" draw))
              (starts (cons 0 (let ((pos 0) (out nil))
                                (while (setq pos (string-search "\n" text pos))
                                  (setq pos (1+ pos))
                                  (push pos out))
                                out)))
              (at (nth (% draw (length starts)) starts)))
         (cons (concat (substring text 0 at) line (substring text at)) line))))

(defun techo-note-test-promo-cases (seed count)
  "Return COUNT random promotions from SEED, drawn before any is cut.
Each (NOTE CAPTURE START POINT CHANGE DRAW): a Note, a capture file,
a heading's start in the Note, and three draws for recovery's fuzz.
Drawn first, for the code under test draws too: a temporary buffer
whose name is taken gets a random suffix."
  (random seed)
  (cl-loop repeat count
           collect (let* ((note (techo-note-test-promo-random-note))
                          (capture (techo-note-test-promo-random-capture)))
                     (list note capture (seq-random-elt (techo-note-test-promo-headings note))
                           (random 4) (random 11) (random 100000)))))

(ert-deftest techo-note-test-promotion-recovery-keeps-every-edit ()
  "Recovery, from any point, with the person's edits anywhere, loses nothing.
On random promotions, from each point of the steps, a line put in the
Note or the capture file at random, a Task removed or doubled, a file
gone: the steps recovery takes, run till they stop, never write while a
Task is missing after the marker, never write over a line of the
person's, and end, when they finalise, with one Task and one link."
  (let ((counts nil) (bad nil) (ends nil))
    (dolist (case (techo-note-test-promo-cases "techo-note-promotion-recovery" 400))
      (let* ((note (nth 0 case)) (capture (nth 1 case)) (start (nth 2 case))
             (cut (techo-note-test-promo-cut note start capture)))
        (unless (plist-get cut :refused)
          (let* ((intent (techo-note-promote-intent cut "todos.org"))
                 (point (nth 3 case))
                 (source (if (< point 3) note (plist-get cut :note-after)))
                 (target (if (< point 2) capture (plist-get cut :capture-after)))
                 (started (> point 0))
                 (change (nth 4 case))
                 (kept nil))
            (pcase change
              ((or 0 1 2) (let ((edit (techo-note-test-promo-edit source (nth 5 case))))
                            (setq source (car edit) kept (list 'source (cdr edit)))))
              ((or 3 4) (let ((edit (techo-note-test-promo-edit target (nth 5 case))))
                          (setq target (car edit) kept (list 'target (cdr edit)))))
              (5 (when (> point 1) (setq target capture)))
              (6 (when (> point 1) (setq target (concat target (plist-get cut :task)))))
              (7 (setq source nil))
              (8 (setq target nil))
              ;; The link pasted into the Note on a line of its own.
              (9 (let ((edit (techo-note-test-promo-edit source (nth 5 case))))
                   (setq source (concat (substring (car edit) 0 (string-search (cdr edit) (car edit)))
                                        (plist-get cut :link)
                                        (if (string-suffix-p "\n" (plist-get cut :link)) "" "\n")
                                        (substring (car edit) (+ (string-search (cdr edit) (car edit))
                                                                 (length (cdr edit))))))))
              ;; A heading appended after the Task, a blank line between.
              (10 (when target (setq target (concat (techo-note--normal-body target) "\n* TODO Call Maya\n")))))
            (let ((steps 0) (step nil))
              (while (and (< steps 4)
                          (progn
                            (setq step (techo-note-promote-recover
                                        (if started (plist-put (copy-sequence intent) :started t) intent)
                                        source target techo-note-test-promo-config))
                            (dolist (key (list (list point (plist-get step :step) (plist-get step :reason))
                                               (list 'note (car (techo-note--promote-source-state
                                                           intent source techo-note-test-promo-config)))))
                              (setf (alist-get key counts nil nil #'equal)
                                    (1+ (alist-get key counts 0 nil #'equal))))
                            (memq (plist-get step :step) '(write-target write-source))))
                (setq steps (1+ steps))
                (pcase (plist-get step :step)
                  ('write-target
                   (unless (and (not started) (string-prefix-p (or target "") (plist-get step :text))
                                (string-suffix-p (plist-get cut :task) (plist-get step :text)))
                     (push (list 'write-target note start capture point change) bad))
                   (setq started t target (plist-get step :text)))
                  ('write-source
                   (unless (and started (techo-note-test-promo-one-task-p target cut)
                                (techo-note-test-promo-spliced-p source (plist-get step :text) cut))
                     (push (list 'write-source note start capture point change) bad))
                   (setq source (plist-get step :text)))))
              (push (plist-get step :step) ends)
              (when (and kept (not (string-search (cadr kept) (if (eq (car kept) 'source) (or source "")
                                                                (or target "")))))
                (push (list 'edit-lost note start capture point change) bad))
              (when (eq (plist-get step :step) 'finalise)
                (unless (and started (techo-note-test-promo-one-task-p target cut)
                             (= (cl-count (techo-note--bare (plist-get cut :link))
                                          (mapcar #'techo-note--bare (techo-note--lines source))
                                          :test #'equal)
                                1)
                             ;; The subtree left the Note: one copy fewer than it had,
                             ;; and its heading line too, edited or not.
                             (= (techo-note-test-promo-copies source cut)
                                (1- (techo-note-test-promo-copies note cut)))
                             (let* ((heading (techo-note--bare (car (techo-note--lines (plist-get cut :subtree)))))
                                    (count (lambda (text) (cl-count heading (mapcar #'techo-note--bare
                                                                                  (techo-note--lines text))
                                                                   :test #'equal))))
                               (<= (funcall count source) (1- (funcall count note)))))
                  (push (list 'finalised note start capture point change) bad))))))))
    (message "Promotion recovery, steps by point and reason: %S" counts)
    (message "Promotion recovery, ends: %S" (seq-uniq (mapcar (lambda (end) (cons end (cl-count end ends))) ends)))
    (should (equal bad nil))
    (dolist (end '(finalise review))
      (should (> (cl-count end ends) 20)))))

;;;; Promotion beside an Org ID (slice M4b5)

(ert-deftest techo-note-test-promotion-cases-hold-for-a-pair ()
  "Each promotion spec again, the Note with a pair, the TODO with an Org ID, both.
The specs above, run whole on the texts `techo-note-test-promo-as' makes:
the cut, the interruption table's rows, recovery's other cases, and the
laws on random texts, those with both alone.  Their TODOs with no
drawer of their own stay plain in each."
  (dolist (form '(note todo both))
    (dolist (test '(cuts-the-probe-s-todo from-level-three-keeps-relative-levels borrows-no-tags
                    leaves-the-link-where-the-heading-was carries-local-text-and-body-headings
                    links-any-title appends-to-any-capture-file
                    reads-the-task-by-the-capture-file-s-keywords reads-local-drawers-in-both-files
                    counts-stars-in-odd-levels refuses-what-cannot-be-a-task keeps-the-todo-s-own-id
                    refuses-a-link-the-note-holds recovery-never-takes-an-uncut-note-for-cut
                    refuses-prose-a-task-would-keep-local a-blank-line-after-the-task-is-no-edit
                    refuses-a-link-something-above-would-take refuses-file-wide-settings
                    says-what-becomes-local intent-holds-what-recovery-needs
                    row-before-the-intent-commits row-after-the-intent-commits
                    row-after-the-marker-before-the-task-save
                    row-after-the-task-save-before-the-note-save
                    row-after-the-note-save-before-finalisation row-during-the-final-transaction
                    row-after-the-final-commit row-a-second-restart-during-recovery
                    row-an-edit-to-the-source-or-the-subtree row-the-target-deleted-or-duplicated
                    row-an-edit-to-a-sibling-heading a-sibling-task-edited-meanwhile
                    recovery-with-a-file-missing recovery-retires-an-untouched-intent
                    recovery-refuses-what-the-steps-never-leave recovery-after-the-note-was-edited
                    laws recovery-keeps-every-edit))
      (when (or (eq form 'both) (not (memq test '(laws recovery-keeps-every-edit))))
        (ert-info ((format "%s, %s" form test))
          (techo-note-test-promo-as
           form (ert-test-body
                 (ert-get-test (intern (format "techo-note-test-promotion-%s" test))))))))))

(ert-deftest techo-note-test-promotion-of-a-todo-keeps-its-org-id ()
  "A TODO's Org ID that is no version 7 stays, the node's beside it (B5).
The TECHO_ID line goes right after the ID's, in that line's indentation; the
link names the node, never the Org ID, and so does the Task's value.  A
blank `ID' is filled, and a blank TECHO_ID beside an Org ID."
  (let ((top techo-note-test-promo-drawer) (n techo-note-test-promo-id)
        (org-id (cdr techo-note-test-promo-org-ids)))
    (dolist (case (list (list (concat "  :ID: " org-id "\n  :CLIENT: Maya\n")
                              (concat "  :ID: " org-id "\n  :TECHO_ID: " n "\n  :CLIENT: Maya\n"))
                        (list (concat ":ID: " org-id "\n:TECHO_ID:\n")
                              (concat ":ID: " org-id "\n:TECHO_ID: " n "\n"))
                        (list ":ID:\n" (concat ":ID: " n "\n"))))
      (let* ((cut (techo-note-test-promo-cut
                   (concat top "* TODO Send\n:PROPERTIES:\n" (car case) ":END:\nBody.\n") (length top))))
        (should (equal (list (car case) (plist-get cut :task))
                       (list (car case)
                             (concat "* TODO Send\n:PROPERTIES:\n" (cadr case)
                                     ":TECHO_KIND: task\n:TECHO_TAGS: []\n"
                                     ":TECHO_CONTENT_TYPE: text/org\n:END:\nBody.\n"))))
        (should (equal (list (plist-get cut :note-after) (plist-get cut :task-id)
                             (plist-get cut :value))
                       (list (concat top "[[id:" n "][Send]]\n") n
                             (list :id n :kind "task" :title "Send" :body "Body.\n"
                                   :content-type "text/org" :tags []
                                   :props '((status . "TODO"))))))))))

(ert-deftest techo-note-test-promotion-takes-no-org-id-that-stands-elsewhere ()
  "An ID the Task would have, standing on another line, is refused: `id-taken'.
The TODO's Org ID on a line of the Note, its own ID line or its node's,
in another heading, or in the TODO's own subtree again; on one of the
capture file, a Task's, a plain heading's, in another case.  And the
node's ID, the TODO's own, on a TECHO_ID line of the capture file, on
another ID line of the Note, or in the TODO's own subtree again."
  (let* ((org-id "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11") (n techo-note-test-promo-id)
         (own (techo-note-test-id "bb"))
         (drawer (lambda (&rest lines)
                   (concat ":PROPERTIES:\n" (string-join lines "\n") "\n:END:\n")))
         (line (concat ":ID: " org-id))
         (todo (concat "* TODO Send\n" (funcall drawer line) "Body.\n"))
         (top techo-note-test-promo-drawer)
         (rule (lambda (before after capture &optional text config)
                 (techo-note-test-promo-rule
                  (techo-note-promote-cut (concat before (or text todo) after) (length before)
                                          capture n nil nil config)))))
    (should (eq (funcall rule top "* Later\n" "* Other\n") 'cut))
    (dolist (case (list (list (concat top "* A\n" (funcall drawer line)) "" "")
                        (list top (concat "* B\n" (funcall drawer line)) "")
                        (list top (concat "** Under\n" (funcall drawer line)) "")
                        (list top "" (concat "* A\n" (funcall drawer line)))
                        (list top "" (concat "* A\n" (funcall drawer (upcase line))))
                        (list top "" (concat "* A\n" (funcall drawer line (concat ":TECHO_ID: " own)
                                                              ":TECHO_KIND: task")))))
      (should (equal (list case (apply rule case)) (list case (list 'id-taken org-id)))))
    ;; The Note's own Org ID.
    (should (equal (funcall rule (string-replace (concat ":ID: " techo-note-test-promo-note-id)
                                                 (concat line "\n:TECHO_ID: "
                                                         techo-note-test-promo-note-id)
                                                 top)
                            "" "" nil
                            (list :index (list (cons org-id techo-note-test-promo-note-id))))
                   (list 'id-taken org-id)))
    ;; The TODO's own version 7 ID, a pair's node here already.
    (should (equal (funcall rule top "" (concat "* A\n" (funcall drawer line (concat ":TECHO_ID: " own)))
                            (concat "* TODO Send\n" (funcall drawer (concat ":ID: " own))))
                   (list 'id-taken own)))
    ;; It on another line of the Note, or in the TODO's own subtree again.
    (let ((again (concat "* TODO Send\n" (funcall drawer (concat ":ID: " own)))))
      (should (eq (funcall rule top "* Later\n" "" again) 'cut))
      (should (equal (list (funcall rule top (concat "* B\n" (funcall drawer (concat ":ID: " own)))
                                    "" again)
                           (funcall rule (concat top "* A\n" (funcall drawer line (concat ":TECHO_ID: " own)))
                                    "" "" again)
                           (funcall rule top "" "" (concat again "** Under\n"
                                                           (funcall drawer (concat ":ID: " own)))))
                     (make-list 3 (list 'id-taken own)))))))

(ert-deftest techo-note-test-promotion-recovery-takes-no-org-id-put-in-meanwhile ()
  "The TODO's Org ID put in the capture file after the intent: nothing goes in.
The Note as it was: the intent is retired.  Edited: a review."
  (techo-note-test-promo-as
   'both
   (lambda ()
     (pcase-let* ((`(,_ . ,intent) (techo-note-test-promo-probe))
                  (org-id (cdr techo-note-test-promo-org-ids))
                  (capture (concat techo-note-test-promo-todos "* A copy\n:PROPERTIES:\n:ID: " org-id
                                   "\n:END:\n")))
       (should (equal (techo-note-test-promo-step intent techo-note-test-promo-note capture)
                      (list :step 'retire :reason 'id-taken :detail org-id)))
       (should (equal (techo-note-test-promo-step intent (concat techo-note-test-promo-note "Edit.\n")
                                                  capture)
                      (list :step 'review :reason 'id-taken :detail org-id)))))))

(ert-deftest techo-note-test-promotion-refuses-a-drawer-org-does-not-read ()
  "A TODO whose ID stands in a drawer Org does not read is not promoted.
The ID would stay in the Task's body, a new one above it."
  (let ((top techo-note-test-promo-drawer))
    (should (equal (techo-note-test-promo-rule
                    (techo-note-test-promo-cut
                     (concat top "* TODO Send\n\n:PROPERTIES:\n:ID: 20261201T101500\n:END:\n")
                     (length top)))
                   '(drawer-invalid drawer-not-first)))))

(ert-deftest techo-note-test-the-last-task-of-a-capture-file-is-read-under-its-pair ()
  "The Task before one put at the end is read, not refused, in both readings.
A check of two refusals checks nothing: no text tells the two apart, as
only a last newline differs, so its readings are looked at here.  At a
promotion, its recovery, an arrival and its recovery."
  (let* ((org-id "20261201T101500") (id (techo-note-test-id "c"))
         (config (list :index (list (cons org-id id) (list id))))
         (capture (concat "* TODO Bread\n:PROPERTIES:\n:ID: " org-id "\n:TECHO_ID: " id
                          "\n:TECHO_KIND: task\n:END:\nA loaf."))
         (cut (techo-note-promote-cut techo-note-test-promo-note (length techo-note-test-promo-prefix)
                                      capture techo-note-test-promo-id nil nil nil config))
         (intent (techo-note-promote-intent cut "todos.org"))
         (value (techo-note-test-arrival-value))
         (made (techo-note-arrival-target capture value nil nil config))
         (arrival (list :task (plist-get made :task) :value (plist-get made :value)))
         (reads nil)
         (keep (lambda (read) (push (or (plist-get read :refused) 'read) reads) read)))
    (advice-add 'techo-note-heading-project :filter-return keep)
    (unwind-protect
        (dolist (run (list (lambda () (techo-note-promote-cut
                                       techo-note-test-promo-note
                                       (length techo-note-test-promo-prefix)
                                       capture techo-note-test-promo-id nil nil nil config))
                           (lambda () (techo-note-promote-recover intent techo-note-test-promo-note
                                                                  capture nil config))
                           (lambda () (techo-note-arrival-target capture value nil nil config))
                           (lambda () (techo-note-arrival-recover arrival capture config))))
          (setq reads nil)
          (funcall run)
          (should (memq 'read reads))
          (should-not (remq 'read reads)))
      (advice-remove 'techo-note-heading-project keep))))

;;;; A Task made on another device (slice M3c8c)

(defconst techo-note-test-arrival-id "019ae000-0000-7000-8000-00000000000a"
  "The ID of the Task made elsewhere in these specs.")

(defun techo-note-test-arrival-value (&optional props body)
  "Return the Task made elsewhere as a value: Milk, PROPS, BODY."
  (list :id techo-note-test-arrival-id :kind "task" :title "Milk"
        :body (or body "Two litres.\n") :content-type "text/org" :tags []
        :props (or props '((status . "TODO")))))

(defconst techo-note-test-arrival-task
  (concat "* TODO Milk\n:PROPERTIES:\n:ID: 019ae000-0000-7000-8000-00000000000a\n"
          ":TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:END:\nTwo litres.\n")
  "The Task made elsewhere as it is appended.")

(ert-deftest techo-note-test-an-arrival-is-appended-as-a-new-heading ()
  "A Task made elsewhere goes at the capture file's end, at level 1.
It is a new heading.  A blank line parts it from text that is no
Task's; none from a Task that ends the file, nor from an empty file; a
last line with no newline gets one.  It reads back as itself there."
  (dolist (case `(("" "")
                  ("* Notes\nplain\n" "* Notes\nplain\n\n")
                  ("* Notes\nplain" "* Notes\nplain\n\n")
                  ("* Notes\n\n" "* Notes\n\n")
                  (,(concat "* TODO Bread\n:PROPERTIES:\n:ID: 019ae000-0000-7000-8000-00000000000b\n"
                            ":TECHO_KIND: task\n:END:\n")
                   ,(concat "* TODO Bread\n:PROPERTIES:\n:ID: 019ae000-0000-7000-8000-00000000000b\n"
                            ":TECHO_KIND: task\n:END:\n"))))
    (let ((made (techo-note-arrival-target (car case) (techo-note-test-arrival-value))))
      (should (equal (list (plist-get made :text) (plist-get made :start) (plist-get made :task))
                     (list (concat (cadr case) techo-note-test-arrival-task) (length (cadr case))
                           techo-note-test-arrival-task)))
      (should (equal (plist-get made :value)
                     (plist-get (techo-note-heading-project techo-note-test-arrival-task 0
                                                            (length techo-note-test-arrival-task)
                                                            (techo-note-file-context ""))
                                :value))))))

(ert-deftest techo-note-test-an-arrival-is-refused-where-it-cannot-go ()
  "A Task made elsewhere is refused, nothing appended, where it cannot go.
Its ID on any property line of the file; a file with a drawer of its
own; a WONTDO with no keyword for it; a body with a #+TODO: line or a
clock."
  (let ((id techo-note-test-arrival-id))
    (dolist (case `((,(concat "* Milk\n:PROPERTIES:\n:ID: " id "\n:END:\n") nil id-taken)
                    (,(concat "* Milk\n:PROPERTIES:\n:ID: " (upcase id) "\n:END:\n") nil id-taken)
                    (":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000001\n:TECHO_KIND: note\n\
:END:\n#+title: A note\n" nil not-a-task-file)
                    ("" ((status . "WONTDO")) no-wontdo-keyword)
                    ("" nil unrepresentable "#+TODO: NEXT | DONE\n")
                    ("" nil body-local-syntax "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n")))
      (pcase-let ((`(,capture ,props ,rule ,body) case))
        (should (equal (list capture (plist-get (techo-note-arrival-target
                                                 capture (techo-note-test-arrival-value props body))
                                                :refused))
                       (list capture rule)))))))

(ert-deftest techo-note-test-an-arrival-s-recovery-never-appends-twice ()
  "An arrival's recovery never appends a Task twice.
There as written, acknowledged, blank lines after it aside; absent with
no marker, appended; absent once the marker is set, dropped, never
appended again; there but edited, or twice, dropped; no file and no
marker, held; absent and no longer able to go in, retired."
  (let* ((intent (list :task techo-note-test-arrival-task
                       :value (plist-get (techo-note-arrival-target
                                          "" (techo-note-test-arrival-value))
                                         :value)
                       :started nil))
         (started (plist-put (copy-sequence intent) :started t))
         (written (concat "* Notes\n\n" techo-note-test-arrival-task)))
    (dolist (case `((,intent ,written (:step acknowledge))
                    (,started ,(concat written "\n\n* Later\n") (:step acknowledge))
                    (,intent "* Notes\n" (:step append :text ,(concat "* Notes\n\n"
                                                                      techo-note-test-arrival-task)))
                    (,started "* Notes\n" (:step drop :reason target-missing))
                    (,started ,(string-replace "Two" "Three" written)
                              (:step drop :reason target-differs))
                    (,started ,(concat written techo-note-test-arrival-task)
                              (:step drop :reason target-twice))
                    (,intent nil (:step hold))
                    (,intent ,(concat "* Milk\n:PROPERTIES:\n:ID: " techo-note-test-arrival-id
                                      "\n:END:\n")
                             (:step retire :reason id-taken
                                    :detail ,techo-note-test-arrival-id))))
      (pcase-let ((`(,intent ,capture ,step) case))
        (should (equal (list capture (techo-note-arrival-recover intent capture))
                       (list capture step)))))))

;;;; A body that is not Org (slice M3d1)

(defconst techo-note-test-markdown
  (concat ":PROPERTIES:\n:ID: " (techo-note-test-id "7") "\n:TECHO_KIND: note\n"
          ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/markdown\n:END:\n"
          "#+title: Shopping\n#+begin_src markdown\n,* apples\n- pears\n,#+end_src\n#+end_src\n")
  "A Note whose body is Markdown, a read-only source block: `techo-bc-markdown'.")

(defconst techo-note-test-plain-task
  (concat techo-note-test-keywords-line
          "* TODO Call\nDEADLINE: <2026-12-04 Fri>\n:PROPERTIES:\n:ID: " (techo-note-test-id "a1")
          "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/plain\n:END:\n"
          ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]\n:END:\n#+begin_src text\nplain text\n#+end_src\n")
  "A Task file whose one Task's body is plain text, after a LOGBOOK.
The prototype's `techo-body-markdown-task-keeps-its-commands'.")

(defconst techo-note-test-hostile-bodies
  '("* apples\n- pears" "a\r\nb\r\n" "a\rb\n" "ends in a CR\r" "x\n#+end_src\ny\n"
    "#+END_SRC\n  #+begin_src x\n" "* heading\n** deeper\n" "#+title: t\n#+TODO: A | B\n"
    ",* escaped\n,#+end_src\n" ",, two commas\n,,* and a star\n" "" "\n\n\n"
    "CLOCK: [2026-12-01 Tue 10:00]\n:LOGBOOK:\n:END:\n" ":PROPERTIES:\n:ID: x\n:END:\n")
  "Bodies of another client's, as hostile to a source block as can be.
No final newline, CR LF, a lone CR inside and at the end, a block's
end inside, in upper case and indented, headings, Org keywords, lines
escaped already, commas, an empty body, newlines alone, local syntax
and a drawer.")

(defun techo-note-test-org-src (text)
  "Return Org's own parse of TEXT: its src blocks' values and its headings."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let ((tree (org-element-parse-buffer)))
      (list (org-element-map tree 'src-block (lambda (b) (org-element-property :value b)))
            (org-element-map tree 'headline (lambda (h) (org-element-property :raw-value h)))))))

(ert-deftest techo-note-test-org-is-read-by-the-guide-rule ()
  "A type is Org when its part before any `;', trimmed, is text/org in any case.
The guide at 99b1b40, \"A link written in a body\", as the prototype
reads it (`techo-body-org-type-p')."
  (let ((types '("text/org" "Text/Org" "text/org; charset=utf-8" " text/org " "TEXT/ORG;x"
                 "text/orgx" "text/markdown; x=y" "application/org" "text/org-x; a")))
    (should (equal (mapcar #'techo-note-org-type-p types) '(t t t t t nil nil nil nil)))
    (should (equal (mapcar #'techo-note-org-type-p types) (mapcar #'techo-body-org-type-p types)))
    (should-not (techo-note-org-type-p nil))
    (should-not (techo-note-org-type-p :keep))))

(ert-deftest techo-note-test-an-org-variant-is-org-prose ()
  "An Org type with a parameter, or in another case, is Org prose, kept as written.
Read as Org: no block, its lines as they are; its type kept in the
value as the file holds it, and written into the file as the value
holds it.  Its body is not read-only."
  (let* ((type "Text/Org; charset=utf-8")
         (text (string-replace ":TECHO_CONTENT_TYPE: text/org\n"
                               (concat ":TECHO_CONTENT_TYPE: " type "\n") techo-note-test-text))
         (value (plist-put (copy-sequence techo-note-test-value) :content-type type))
         (written (plist-get (techo-note-inject techo-note-test-text value) :text)))
    (should (equal (techo-note-project text) (list :value value)))
    (should (equal written text))
    (should (equal (techo-note-project written) (list :value value)))
    (should (equal (techo-note-inject text (plist-put (copy-sequence value) :body "* plums\n"))
                   (list :text (string-replace "* apples\n- pears\n" "* plums\n" text))))
    (should-not (techo-note-save-refusal value (plist-put (copy-sequence value) :body "* plums\n")))
    (should (equal (techo-note-test-projected
                    (techo-note-test-tasks (string-replace "text/org" type
                                                           (techo-note-test-task-at 1 "** apples\n"))))
                   (list :id (techo-note-test-id "c") :kind "task" :title "Task" :body "* apples\n"
                         :content-type type :tags [] :props '((status . "TODO")))))))

(ert-deftest techo-note-test-markdown-is-a-read-only-source-block ()
  "A body that is not Org is one source block's, unescaped; Emacs never changes it.
The prototype's `techo-body-markdown-is-a-read-only-source-block': its
title and tags change as any node's; an edited body is refused at the
save, `read-only-body'; another client makes it Org, and it becomes an
ordinary body; written, it is the block the prototype writes."
  (let* ((value (plist-get (techo-note-project techo-note-test-markdown) :value))
         (fresh (concat ":PROPERTIES:\n:ID: " (techo-note-test-id "7") "\n:TECHO_KIND: note\n"
                        ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: Shopping\n"))
         (org (techo-note-test-change value :content-type "text/org" :body "* apples\n")))
    (should (equal (list (plist-get value :content-type) (plist-get value :body))
                   '("text/markdown" "* apples\n- pears\n#+end_src\n")))
    (should (equal (techo-note-test-pick value)
                   (techo-note-test-pick (plist-get (techo-body-project techo-note-test-markdown) :value))))
    (should-not (techo-note-save-refusal value (techo-note-test-change value :title "Groceries"
                                                                       :tags ["food"])))
    (should (equal (plist-get (techo-note-save-refusal value (techo-note-test-change value :body "* apples\n"))
                              :refused)
                   'read-only-body))
    (let ((written (plist-get (techo-note-inject techo-note-test-markdown org) :text)))
      (should (string-search ":TECHO_CONTENT_TYPE: text/org\n" written))
      (should (equal (techo-note-project written) (list :value org))))
    (should (equal (techo-note-inject fresh value) (list :text techo-note-test-markdown)))
    (should (equal (techo-note-inject fresh value) (techo-body-inject fresh value)))))

(ert-deftest techo-note-test-markdown-task-keeps-its-commands ()
  "A Task whose body is plain text: its status and dates go, its block is kept.
The prototype's `techo-body-markdown-task-keeps-its-commands': a status
change is no edit of its body; an incoming body and status are written
with the LOGBOOK kept where it was, the keyword changed alone."
  (let* ((value (techo-note-test-projected techo-note-test-plain-task))
         (done (techo-note-test-change value :props '((status . "DONE") (deadline . "2026-12-04"))))
         (remote (techo-note-test-change done :body "remote edit\n"))
         (written (techo-note-test-injected techo-note-test-plain-task remote)))
    (should (equal (list (plist-get value :content-type) (plist-get value :body))
                   '("text/plain" "plain text\n")))
    (should-not (techo-note-save-refusal value done))
    (should (equal written (string-replace "plain text\n" "remote edit\n"
                                           (string-replace "* TODO Call" "* DONE Call"
                                                           techo-note-test-plain-task))))
    (should (equal (techo-note-test-projected written) remote))
    (should (equal (techo-note-test-task-local written)
                   (techo-note-test-task-local techo-note-test-plain-task)))))

(ert-deftest techo-note-test-foreign-body-malformed ()
  "A body that is not Org must be exactly one source block, or it is refused.
The prototype's `techo-body-foreign-body-malformed', for a file and a heading."
  (let ((bodies '("#+begin_src text\nx\n#+end_src\n" "Prose.\n#+begin_src text\nx\n#+end_src\n"
                  "#+begin_src text\nx\n#+end_src\nAfter.\n" "#+begin_example\nx\n#+end_example\n"
                  "#+begin_src text\nx\n" ""))
        (want '(none foreign-body-malformed foreign-body-malformed foreign-body-malformed
                     foreign-body-malformed foreign-body-malformed)))
    (should (equal (mapcar (lambda (body)
                             (techo-note-test-rule
                              (plist-get (techo-note-project
                                          (concat (techo-note-test-drawer ":TECHO_TAGS: []"
                                                                          ":TECHO_CONTENT_TYPE: text/plain")
                                                  "#+title: N\n" body))
                                         :refused)))
                           bodies)
                   want))
    (should (equal (mapcar (lambda (body)
                             (techo-note-test-rule
                              (techo-note-test-projected
                               (techo-note-test-tasks
                                (string-replace "text/org" "text/plain" (techo-note-test-task-at 1 body))))))
                           bodies)
                   want))))

(ert-deftest techo-note-test-content-type-invalid ()
  "A content type outside the guide's rule is refused, `content-type-invalid'.
The prototype's `techo-body-content-type-invalid': no `/', a tab, 256
characters."
  (should (equal (mapcar (lambda (type)
                           (techo-note-test-rule
                            (plist-get (techo-note-project
                                        (concat (techo-note-test-drawer
                                                 ":TECHO_TAGS: []" (concat ":TECHO_CONTENT_TYPE: " type))
                                                "#+begin_src text\n#+end_src\n"))
                                       :refused)))
                         (list "text/org" "markdown" "text/x\tmd" (concat "text/" (make-string 251 ?x))
                               (concat "text/" (make-string 250 ?x))))
                 '(none content-type-invalid content-type-invalid content-type-invalid none))))

(ert-deftest techo-note-test-a-missing-content-type-keeps-the-agreed-one ()
  "A deleted TECHO_CONTENT_TYPE is the agreed type, never a conversion.
The prototype's `techo-body-missing-content-type-keeps-the-agreed-one':
read as Org, its block is read again under the agreed type at the
save, so a title change is no edit of the body, and an edited block
is; the next write restores the line.  An edited type is refused,
`content-type-changed', and so is a new node that is not Org; an Org
type written as another Org type is not (slice M3d2's review)."
  (let* ((base (plist-get (techo-note-project techo-note-test-markdown) :value))
         (deleted (string-replace ":TECHO_CONTENT_TYPE: text/markdown\n" "" techo-note-test-markdown))
         (local (plist-get (techo-note-project deleted) :value))
         (rule (lambda (base value) (plist-get (techo-note-save-refusal base value) :refused))))
    (should (eq (plist-get local :content-type) :keep))
    (should-not (funcall rule base local))
    (should-not (funcall rule base (techo-note-test-change local :title "Groceries")))
    (should (eq (funcall rule base (plist-get (techo-note-project (string-replace "- pears" "- plums" deleted))
                                              :value))
                'read-only-body))
    (should (eq (funcall rule base (techo-note-test-change local :body "no block\n")) 'read-only-body))
    (should (equal (techo-note-inject deleted base) (list :text techo-note-test-markdown)))
    (should (equal (mapcar (lambda (type)
                             (funcall rule base (plist-get (techo-note-project
                                                            (string-replace "text/markdown" type
                                                                            techo-note-test-markdown))
                                                           :value)))
                           '("text/org" "text/plain" "Text/Markdown"))
                   '(content-type-changed content-type-changed content-type-changed)))
    (should (equal (techo-note-save-refusal base (techo-note-test-change base :content-type "text/org"))
                   '(:refused content-type-changed :detail "text/org")))
    ;; A new node is Org: with no property, or an Org one, and never with another.
    (should (equal (mapcar (lambda (type) (funcall rule nil (techo-note-test-change base :content-type type)))
                           '(:keep "text/org" "Text/Org; charset=utf-8" "text/markdown"))
                   '(nil nil nil content-type-changed)))
    ;; An Org node's type written as another Org type is no edit of it (slice M3d2's
    ;; review, `techo-note-test-an-org-type-written-another-way-is-no-change').
    (should-not (funcall rule techo-note-test-value
                         (techo-note-test-change techo-note-test-value :content-type "Text/Org")))
    (should-not (funcall rule techo-note-test-value
                         (techo-note-test-change techo-note-test-value :body "* plums\n")))))

(ert-deftest techo-note-test-an-org-type-written-another-way-is-no-change ()
  "An Org type line written another Org way is no change (slice M3d2's review).
`text/org' to `Text/Org', and an Org variant's node written with the
bare `text/org' the guide asks for: both are Org by the guide's rule
\(`techo-note-org-type-p'), and a write of an Org body sends text/org
whatever the line says, so neither is refused.  A type that is not Org
still is."
  (let ((rule (lambda (base value) (plist-get (techo-note-save-refusal base value) :refused)))
        (variant (techo-note-test-change techo-note-test-value
                                         :content-type "Text/Org; charset=utf-8")))
    (should (equal (list (funcall rule techo-note-test-value
                                  (techo-note-test-change techo-note-test-value
                                                          :content-type "Text/Org"))
                         (funcall rule variant (techo-note-test-change variant
                                                                       :content-type "text/org"
                                                                       :body "* figs\n"))
                         (funcall rule techo-note-test-value
                                  (techo-note-test-change techo-note-test-value
                                                          :content-type "text/markdown")))
                   '(nil nil content-type-changed)))))

(ert-deftest techo-note-test-a-final-newline-is-no-edit-of-a-block ()
  "A body's final newline is no edit of a block, nor of the server's body.
The prototype's `techo-body-steps-compare-normal-forms': a source block
cannot show a body with no final newline, so the projection gives the
body normalised, as an Org body's, and the save compares normal forms."
  (let ((value (plist-get (techo-note-project techo-note-test-markdown) :value)))
    (should-not (techo-note-save-refusal (techo-note-test-change value :body "* apples\n- pears\n#+end_src")
                                         value))
    (should (equal (techo-note-inject techo-note-test-markdown
                                      (techo-note-test-change value :body "* apples\n- pears\n#+end_src"))
                   (list :text techo-note-test-markdown)))))

(ert-deftest techo-note-test-hostile-bodies-make-the-round-trip ()
  "Law 1 on another client's hostile bodies, in a Note file and a Task heading.
Each written into the block projects back to it, normalised; the text
written projects to a value which, written back, leaves it as it is;
Org's own parser reads the block's value as the body and no heading in
it; the agreed body is no edit of it.  Escaped, no line in it is read
as a heading or ends the block."
  (let ((note (plist-get (techo-note-project techo-note-test-markdown) :value))
        (task (techo-note-test-projected techo-note-test-plain-task)))
    (dolist (body techo-note-test-hostile-bodies)
      (let* ((value (techo-note-test-change note :body body))
             (text (plist-get (techo-note-inject techo-note-test-markdown value) :text))
             (back (plist-get (techo-note-project text) :value)))
        (should (equal (list body back) (list body (techo-note-normal value))))
        (should (equal (list body (techo-note-inject text back)) (list body (list :text text))))
        (should (equal (list body (techo-note-test-org-src text))
                       (list body (list (list (plist-get back :body)) nil))))
        (should-not (techo-note-save-refusal value back)))
      (let* ((value (techo-note-test-change task :body body))
             (text (techo-note-test-injected techo-note-test-plain-task value))
             (back (techo-note-test-projected text)))
        (should (equal (list body back) (list body (techo-note-normal value))))
        (should (equal (list body (techo-note-test-injected text back)) (list body text)))
        (should (equal (list body (techo-note-test-org-src text))
                       (list body (list (list (plist-get back :body)) '("Call")))))
        (should (equal (list body (techo-note-test-task-local text))
                       (list body (techo-note-test-task-local techo-note-test-plain-task))))))))

(ert-deftest techo-note-test-the-block-is-written-escaped ()
  "The block is written escaped as Org escapes one, its language by the type.
The language is the type's part before any `;', in lower case, from
the prototype's table, else `text'; a block's own first and last
lines are kept."
  (let ((value (plist-get (techo-note-project techo-note-test-markdown) :value)))
    (should (string-suffix-p "#+begin_src markdown\n,* a\n,,* b\n  ,#+end_src\n#+end_src\n"
                             (plist-get (techo-note-inject techo-note-test-markdown
                                                           (techo-note-test-change
                                                            value :body "* a\n,* b\n  #+end_src\n"))
                                        :text)))
    (should (equal (mapcar (lambda (type)
                             (let ((text (plist-get (techo-note-inject
                                                     techo-note-test-text
                                                     (techo-note-test-change
                                                      techo-note-test-value :content-type type :body "x\n"))
                                                    :text)))
                               (and text (string-match "^#\\+begin_src \\(.*\\)$" text) (match-string 1 text))))
                           '("text/markdown" "Text/Markdown; charset=utf-8" "application/json" "image/png"))
                   '("markdown" "markdown" "json" "text")))
    (let ((own (string-replace "#+begin_src markdown\n" "#+BEGIN_SRC markdown :eval no\n"
                               (string-replace "#+end_src\n#+end_src\n" "#+end_src\n#+END_SRC\n"
                                               techo-note-test-markdown))))
      (should (string-suffix-p "#+BEGIN_SRC markdown :eval no\nnew\n#+END_SRC\n"
                               (plist-get (techo-note-inject own (techo-note-test-change value :body "new\n"))
                                          :text))))))

(ert-deftest techo-note-test-local-text-stays-around-a-block ()
  "Local-only text around a block stays where it is, as around an Org body.
A LOGBOOK above the block keeps its place through a new body and a
change to Org; a clock after the block follows the block's end line,
and when that line goes, as the body becomes Org, the write is
refused, `local-anchor-lost', as for an Org body whose anchor goes."
  (let* ((above (string-replace "#+begin_src markdown\n" (concat techo-note-test-logbook "#+begin_src markdown\n")
                                techo-note-test-markdown))
         (below (concat techo-note-test-markdown techo-note-test-clock))
         (value (plist-get (techo-note-project techo-note-test-markdown) :value))
         (new (techo-note-test-change value :body "new\n"))
         (org (techo-note-test-change value :content-type "text/org" :body "* new\n")))
    (dolist (text (list above below))
      (should (equal (plist-get (techo-note-project text) :value) value))
      (let ((written (plist-get (techo-note-inject text new) :text)))
        (should (equal (techo-note-test-local written) (techo-note-test-local text)))
        (should (equal (plist-get (techo-note-project written) :value) new))))
    (should (equal (techo-note-test-local (plist-get (techo-note-inject above org) :text))
                   (techo-note-test-local above)))
    (should (eq (plist-get (techo-note-inject below org) :refused) 'local-anchor-lost))))

(ert-deftest techo-note-test-a-value-with-no-content-type-is-unrepresentable ()
  "A value with no content type is refused, `unrepresentable', as before M3d1.
A node the server gave no `content_type' (a restore, an agreement):
written as Org, its type line goes, and it reads back as none."
  (let ((value (techo-note-test-change techo-note-test-value :content-type nil))
        (tasks (techo-note-test-tasks (techo-note-test-task-at 1 "Body.\n"))))
    (should (equal (techo-note-inject techo-note-test-text value)
                   '(:refused unrepresentable :detail :changed)))
    (should (equal (techo-note-test-injected
                    tasks (techo-note-test-change (techo-note-test-projected tasks) :content-type nil))
                   'unrepresentable))))

(ert-deftest techo-note-test-what-a-block-cannot-show ()
  "A body or type that cannot read back as itself is refused, `unrepresentable'.
A NUL, as for an Org body; a type with spaces at an end, which a
property line cannot hold."
  (let ((value (plist-get (techo-note-project techo-note-test-markdown) :value)))
    (should (equal (techo-note-inject techo-note-test-markdown (techo-note-test-change value :body "a\0b\n"))
                   '(:refused unrepresentable :detail :nul)))
    (should (equal (techo-note-inject techo-note-test-markdown
                                      (techo-note-test-change value :content-type " text/markdown"))
                   '(:refused unrepresentable :detail :changed)))
    (should (equal (techo-note-inject techo-note-test-markdown
                                      (techo-note-test-change value :content-type "text/org "))
                   '(:refused unrepresentable :detail :changed)))))

;;;; Links, read (slice M3d3)

(defun techo-note-test-linked (&rest lines)
  "Return a Note with LINES in its drawer and a parent, and a body.
The Note of `techo-note-test-drawer', its parent node ...0005."
  (concat (apply #'techo-note-test-drawer
                 (append lines (list ":TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000005]]")))
          "#+title: Linked\nWords.\n"))

(defun techo-note-test-linked-value (&rest links)
  "Return what `techo-note-test-linked' projects to, with LINKS, a plist.
LINKS go after the props and before the parent, as the port puts them."
  (append (list :id "019ae000-0000-7000-8000-000000000002" :kind "note" :title "Linked"
                :body "Words.\n" :content-type :keep :tags :keep :props nil)
          links
          (list :parent "019ae000-0000-7000-8000-000000000005")))

(ert-deftest techo-note-test-the-link-properties-are-read-as-sets ()
  "TECHO_MENTIONS, TECHO_RELATED and TECHO_BLOCKS are each read as a set.
Node IDs, in lower case as Techo answers them, each once, sorted: an
ID in upper case names the node its lower case does (the guide,
\"Nodes\"), so the two are one member.  The sets go after the props and
before the parent, in the order mentions, related, blocks, whatever
the drawer's.  The prototype refuses an upper-case member."
  (let ((a "019ae000-0000-7000-8000-00000000000a") (b "019ae000-0000-7000-8000-00000000000b"))
    (dolist (property '("TECHO_MENTIONS" "TECHO_RELATED" "TECHO_BLOCKS"))
      (let ((key (intern (concat ":" (downcase (substring property 6))))))
        (should (equal (list property
                             (techo-note-project
                              (techo-note-test-linked
                               (format ":%s: [\"%s\",\"%s\",\"%s\"]" property b a (upcase b)))))
                       (list property (list :value (techo-note-test-linked-value key (list a b))))))))
    (should (equal (techo-note-project
                    (techo-note-test-linked (format ":TECHO_BLOCKS: [\"%s\"]" a)
                                            (format ":TECHO_RELATED: [\"%s\"]" b)
                                            (format ":TECHO_MENTIONS: [\"%s\"]" a)))
                   (list :value (techo-note-test-linked-value :mentions (list a) :related (list b)
                                                              :blocks (list a)))))
    (should (equal (plist-get (techo-body-project
                               (techo-note-test-linked (format ":TECHO_RELATED: [\"%s\"]" (upcase b))))
                              :refused)
                   'links-invalid))))

(ert-deftest techo-note-test-a-link-property-listing-none-is-no-set ()
  "A link property absent, empty or `[]' lists no node: the value has no set.
So a node that lists none has the value it had before slice M3d3,
field for field."
  (dolist (line '(nil ":TECHO_MENTIONS:" ":TECHO_RELATED: []" ":TECHO_BLOCKS:   []"))
    (should (equal (list line (techo-note-project (apply #'techo-note-test-linked
                                                         (and line (list line)))))
                   (list line (list :value (techo-note-test-linked-value)))))))

(ert-deftest techo-note-test-a-link-property-that-is-no-list-of-ids-is-refused ()
  "A link property that is no JSON array of node IDs is `links-invalid'.
The detail is the property's value as written: not JSON, no array, a
member that is no string, or a string that is no version 7 UUID in
either case.  The first property of mentions, related and blocks
that is refused is named."
  (dolist (value '("nope" "\"019ae000-0000-7000-8000-00000000000a\"" "[1]" "[null]" "null"
                   "{\"a\": \"019ae000-0000-7000-8000-00000000000a\"}" "[\"winter\"]"
                   "[\"019ae000-0000-6000-8000-00000000000a\"]"
                   "[\"019ae000-0000-7000-8000-00000000000a\""))
    (dolist (property '("TECHO_MENTIONS" "TECHO_RELATED" "TECHO_BLOCKS"))
      (should (equal (list property value
                           (techo-note-project (techo-note-test-linked
                                                (format ":%s: %s" property value))))
                     (list property value (list :refused 'links-invalid :detail value))))))
  (should (equal (techo-note-project (techo-note-test-linked ":TECHO_BLOCKS: nope"
                                                             ":TECHO_MENTIONS: [1]"))
                 '(:refused links-invalid :detail "[1]"))))

(ert-deftest techo-note-test-a-link-to-the-node-itself-is-refused ()
  "A link property naming the node itself is `links-invalid', in either case.
The guide: \"A node cannot link to itself\".  A Note's and a Task's alike."
  (let ((own "019ae000-0000-7000-8000-000000000002")
        (other "019ae000-0000-7000-8000-00000000000a"))
    (dolist (property '("TECHO_MENTIONS" "TECHO_RELATED" "TECHO_BLOCKS"))
      (dolist (member (list own (upcase own)))
        (let ((line (format ":%s: [\"%s\", \"%s\"]" property other member)))
          (should (equal (list line (techo-note-project (techo-note-test-linked line)))
                         (list line (list :refused 'links-invalid
                                          :detail (substring line (+ 3 (length property)))))))))
      (let ((task (techo-note-test-tasks
                   (techo-note-test-task-at 1 "x\n" (format ":%s: [\"%s\"]\n" property
                                                            (techo-note-test-id "c"))))))
        (should (equal (list property (techo-note-test-projected task))
                       (list property 'links-invalid)))))))

(ert-deftest techo-note-test-techo-mentions-is-the-contracts-own ()
  "TECHO_MENTIONS is a key the contract owns since slice M3d3.
Given twice, in any case, or continued with `+', it is
`property-invalid', as TECHO_RELATED is; before, it was a property of
the person's, kept as local text.  The prototype refuses the same."
  (dolist (lines '((":TECHO_MENTIONS: []" ":techo_mentions: []")
                   (":TECHO_MENTIONS: []" ":TECHO_MENTIONS+: []")))
    (let ((text (apply #'techo-note-test-linked lines)))
      (should (equal (list lines (plist-get (techo-note-project text) :refused)
                           (plist-get (techo-body-project text) :refused))
                     (list lines 'property-invalid 'property-invalid))))))

(ert-deftest techo-note-test-a-tasks-links-are-read-as-a-notes ()
  "A Task heading's link properties are read as a Note's, before its parent."
  (let ((task (techo-note-test-tasks
               (techo-note-test-task-at 1 "x\n" (concat ":TECHO_BLOCKS: [\"" (techo-note-test-id "e")
                                                         "\", \"" (techo-note-test-id "d") "\"]\n"
                                                         ":TECHO_PARENT: " (techo-note-test-id "5")
                                                         "\n")))))
    (should (equal (techo-note-test-projected task)
                   (list :id (techo-note-test-id "c") :kind "task" :title "Task" :body "x\n"
                         :content-type "text/org" :tags [] :props '((status . "TODO"))
                         :blocks (list (techo-note-test-id "d") (techo-note-test-id "e"))
                         :parent (techo-note-test-id "5"))))))

(ert-deftest techo-note-test-a-link-property-is-never-written ()
  "An injection never writes a link property: the line is the person's.
A value's sets, whatever they hold, write no line and change none, and
the text is not refused for reading back the sets it already holds:
a Note's line keeps its bytes, spacing and case included, and a
missing one stays missing.  A Task's alike.  The prototype writes the
sets a value carries (body-contract.md, \"Links and the parent\")."
  (let* ((a "019ae000-0000-7000-8000-00000000000a") (b "019ae000-0000-7000-8000-00000000000b")
         (line (format ":TECHO_RELATED:  [ \"%s\" ,\"%s\" ]" (upcase a) b))
         (with (techo-note-test-linked line))
         (without (techo-note-test-linked)))
    (dolist (sets (list nil (list :related (list b)) (list :mentions (list a) :blocks (list b))))
      (let ((value (append (list :id "019ae000-0000-7000-8000-000000000002" :kind "note"
                                 :title "Renamed" :body "Words.\n" :content-type :keep :tags :keep
                                 :props nil)
                           sets (list :parent "019ae000-0000-7000-8000-000000000005"))))
        (should (equal (list sets (techo-note-inject with value))
                       (list sets (list :text (string-replace "#+title: Linked" "#+title: Renamed"
                                                              with)))))
        (should (equal (list sets (techo-note-inject without value))
                       (list sets (list :text (string-replace "#+title: Linked" "#+title: Renamed"
                                                              without)))))))
    (let* ((task (techo-note-test-tasks
                  (techo-note-test-task-at 1 "x\n" (format ":TECHO_MENTIONS: [\"%s\"]\n" a))))
           (value (techo-note-test-projected task)))
      (should (equal (techo-note-test-injected
                      task (techo-note-test-change value :title "Renamed" :mentions (list b)))
                     (string-replace "* TODO Task" "* TODO Renamed" task)))
      ;; A new heading, as an arrival writes one, has no link line.
      (let ((new (plist-get (techo-note-heading-new (techo-note-test-change value :related (list b))
                                                    1 (techo-note-file-context task))
                            :text)))
        (should (equal (list (string-match-p "TECHO_\\(MENTIONS\\|RELATED\\|BLOCKS\\)" new)
                             (techo-note-test-projected (techo-note-test-tasks new)))
                       (list nil (techo-note--without-links value))))))))

;;;; A Contact (slice M3d7)

(defconst techo-note-test-contact-json
  (concat "{\"name\":{\"components\":[{\"kind\":\"given\",\"value\":\"Maya\"},"
          "{\"kind\":\"surname\",\"value\":\"Chen\"}]},"
          "\"emails\":{\"e1\":{\"address\":\"maya@example.com\",\"pref\":1}},\"x-future\":true}")
  "The prototype's Contact block's JSON, `x-future' a member no guide lists.")

(defun techo-note-test-contact (&optional json body drawer before)
  "Return a Contact heading, the prototype's `techo-bc-contact' by default.
JSON is its block's text, `techo-note-test-contact-json' when nil,
:none for no block; BODY its prose, \"Met at the fair.\\n\" by default;
DRAWER more lines for its property drawer; BEFORE text between the
drawer and the block, local text at its log position."
  (concat "* Maya Chen\n:PROPERTIES:\n:ID: " (techo-note-test-id "6") "\n:TECHO_KIND: contact\n"
          ":TECHO_TAGS: [\"friends\"]\n:TECHO_CONTENT_TYPE: text/org\n" (or drawer "") ":END:\n"
          (or before "")
          (if (eq json :none) "" (concat ":TECHO_CONTACT:\n" (or json techo-note-test-contact-json)
                                         "\n:END:\n"))
          (or body "Met at the fair.\n")))

(defconst techo-note-test-contact-props
  '((name (components . [((kind . "given") (value . "Maya")) ((kind . "surname") (value . "Chen"))]))
    (emails (e1 (address . "maya@example.com") (pref . 1)))
    (x-future . t))
  "What `techo-note-test-contact''s block holds, in its order.")

(defconst techo-note-test-contact-fixtures
  (list (techo-note-test-contact)
        ;; Nested objects and arrays, a member no guide lists holding one.
        (techo-note-test-contact
         (concat "{\"addresses\":{\"a1\":{\"components\":[{\"kind\":\"locality\",\"value\":\"Town\"}],"
                 "\"contexts\":{\"work\":true}}},\"x-later\":{\"deep\":[[1,2],{\"k\":null}],\"f\":false}}"))
        ;; Not ASCII, written raw and escaped.
        (techo-note-test-contact "{\"name\":{\"components\":[{\"kind\":\"given\",\"value\":\"Élise 日本\"}]},\"x\":\"\\u00e9\"}")
        ;; Odd spacing, on several lines.
        (techo-note-test-contact "  {  \"kind\" :\"org\" ,\n\t\"emails\": {\"e1\" : {\"address\":\"a@b.c\"}}  }  ")
        ;; An empty Contact, and a big whole number.
        (techo-note-test-contact "{}")
        (techo-note-test-contact "{\"x-big\":123456789012345678901234567890,\"x-f\":1.5}")
        ;; Local text before the block, and after it; prose with a drawer of the block's name.
        (techo-note-test-contact
         nil (concat ":LOGBOOK:\nCLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n:END:\n"
                     "Prose.\n:TECHO_CONTACT:\n{}\n:END:\n** Child\nMore.\n")
         nil ":LOGBOOK:\n- Note taken on [2026-12-01 Tue] \\\\\n  met\n:END:\n")
        ;; No block at all.
        (techo-note-test-contact :none "Prose only.\n")
        ;; A child heading's drawer of the block's name is body, with the
        ;; Contact's own block or without one (M3d7's review).
        (techo-note-test-contact :none "Prose.\n** Child\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\nmore\n")
        (techo-note-test-contact nil "Prose.\n** Child\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\nmore\n"))
  "Contact headings, each projecting to a value.")

(defun techo-note-test-contact-value (text)
  "Return what the Contact TEXT projects to, or the rule refusing it."
  (techo-note-test-projected text))

(ert-deftest techo-note-test-contact-projects-exactly ()
  "A Contact projects as the prototype's does: its block's every member.
The prototype's `techo-body-contact-projects-exactly'.  Its heading is
its title; its props what its block holds, `x-future' too, which no
guide lists; no keyword or planning line.  The port's value leaves out
what the prototype's carries for every node: the Org ID, a nil parent
and empty link sets."
  (let ((ours (techo-note-test-contact-value (techo-note-test-contact)))
        (theirs (plist-get (techo-body-project (techo-note-test-contact)) :value)))
    (should (equal ours (list :id (techo-note-test-id "6") :kind "contact" :title "Maya Chen"
                              :body "Met at the fair.\n" :content-type "text/org" :tags ["friends"]
                              :props techo-note-test-contact-props)))
    (should (equal (techo-note-test-pick ours) (techo-note-test-pick theirs)))))

(ert-deftest techo-note-test-contact-block ()
  "The block is the first TECHO_CONTACT drawer at the log position.
The prototype's `techo-body-contact-block'.  No block keeps the props,
:keep; a drawer of its name after the prose is prose, and so is one
at a child heading's log position; a block put in
reads as the fixture; a block on several lines reads the same; a block
that is no JSON object is `contact-invalid', `{}' is none, and a value
with none writes `{}'; a block put into a heading with a logged note
goes after the note, the note kept."
  (let* ((value (techo-note-test-contact-value (techo-note-test-contact)))
         (without (techo-note-test-contact :none)))
    (should (equal (plist-get (techo-note-test-contact-value without) :props) :keep))
    (let ((late (techo-note-test-contact-value (concat without ":TECHO_CONTACT:\n{}\n:END:\n"))))
      (should (equal (list (plist-get late :props) (plist-get late :body))
                     '(:keep "Met at the fair.\n:TECHO_CONTACT:\n{}\n:END:\n"))))
    ;; A child heading's own drawer of that name is body, not the block.
    (let ((child (techo-note-test-contact-value
                  (concat without "** Child\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\n"))))
      (should (equal (list (plist-get child :props) (plist-get child :body))
                     '(:keep "Met at the fair.\n* Child\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\n"))))
    (should (equal (techo-note-test-injected without value) (techo-note-test-contact)))
    (should (equal (techo-note-test-contact-value
                    (techo-note-test-contact (string-replace "},\"emails\"" "},\n  \"emails\""
                                                             techo-note-test-contact-json)))
                   value))
    (should (equal (mapcar (lambda (json)
                             (techo-note-test-rule
                              (techo-note-test-contact-value
                               (replace-regexp-in-string ":TECHO_CONTACT:\n.*\n:END:\n"
                                                         (concat ":TECHO_CONTACT:\n" json ":END:\n")
                                                         (techo-note-test-contact) t t))))
                           '("[]\n" "null\n" "{\n" "{}\n" ""))
                   '(contact-invalid contact-invalid contact-invalid none contact-invalid)))
    (let ((emptied (techo-note-test-injected (techo-note-test-contact)
                                             (techo-note-test-change value :props nil))))
      (should (equal emptied (techo-note-test-contact "{}")))
      (should (equal (plist-get (techo-note-test-contact-value emptied) :props) nil)))
    (let ((noted (concat "* Ada\n:PROPERTIES:\n:ID: " (techo-note-test-id "ac")
                         "\n:TECHO_KIND: contact\n:TECHO_TAGS: []\n"
                         ":END:\n:LOGBOOK:\n- Note taken on [2026-12-01 Tue] \\\\\n  met\n:END:\nProse.\n")))
      (should (equal (techo-note-test-injected
                      noted (techo-note-test-change (techo-note-test-contact-value noted)
                                                    :props '((kind . "org"))))
                     (string-replace ":END:\nProse." ":END:\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\nProse."
                                     noted))))))

(ert-deftest techo-note-test-contact-reads-as-the-prototype ()
  "Each Contact fixture's props are what the prototype reads in its block."
  (dolist (text techo-note-test-contact-fixtures)
    (should (equal (list text (plist-get (techo-note-test-contact-value text) :props))
                   (list text (plist-get (plist-get (techo-body-project text) :value) :props))))))

(ert-deftest techo-note-test-contact-round-trips-byte-for-byte ()
  "A Contact's text takes its own value back unchanged, every byte.
Law 1 on every Contact fixture: unknown members, nested objects, not
ASCII, odd spacing, `{}', a big number, local text around the block,
a later drawer of its name, no block.  So does its value with every
object's members in the reverse order: one JSON value, written only
when it differs, the Contact half of the prototype's
`techo-body-props-are-owned-members-in-any-order'."
  (dolist (text techo-note-test-contact-fixtures)
    (let* ((value (techo-note-test-contact-value text))
           (props (plist-get value :props)))
      (should (equal (list text (techo-note-test-injected text value)) (list text text)))
      (unless (eq props :keep)
        (should (equal (list text (techo-note-test-injected
                                   text (techo-note-test-change
                                         value :props (techo-note-test-reversed props))))
                       (list text text)))))))

(defun techo-note-test-reversed (json)
  "Return the JSON value JSON with every object's members in the reverse order.
Arrays keep their order."
  (cond ((vectorp json) (vconcat (mapcar #'techo-note-test-reversed json)))
        ((consp json) (reverse (mapcar (lambda (member)
                                         (cons (car member) (techo-note-test-reversed (cdr member))))
                                       json)))
        (t json)))

(ert-deftest techo-note-test-contact-written-value-projects-back ()
  "A Contact takes a changed value and reads back as it, its local text kept.
Law 2 on every Contact fixture: new props, every member the client
does not know among them kept as given, a new title and a new body;
the logged note and the clock stay where they were, each byte."
  (let ((props '((emails (e2 (address . "m@example.com") (contexts (work . t))))
                 (x-new . [1 :null :false "日本"]))))
    (dolist (text techo-note-test-contact-fixtures)
      (let* ((value (techo-note-test-change (techo-note-test-contact-value text)
                                            :title "Maya L. Chen" :props props :body "New prose.\n"))
             (written (techo-note-test-injected text value)))
        (should (equal (list text (techo-note-test-contact-value written)) (list text value)))
        (should (equal (list text (techo-note-test-task-local written))
                       (list text (techo-note-test-task-local text))))))))

(ert-deftest techo-note-test-contact-block-kept-through-a-body-edit ()
  "A new body leaves the block where it is, each byte, with or without local text.
The block is no body line: a write that makes the body anew keeps it
after the drawer, before the prose."
  (dolist (text (list (techo-note-test-contact (string-replace "\"pref\":1" "\"pref\": 1"
                                                               techo-note-test-contact-json))
                      (techo-note-test-contact nil nil nil ":LOGBOOK:\nCLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n:END:\n")))
    (should (equal (techo-note-test-edited text :body "Other.\n")
                   (string-replace "Met at the fair.\n" "Other.\n" text)))))

(ert-deftest techo-note-test-contact-malformed-block-is-kept ()
  "A block that is no JSON object, or one Emacs cannot hold exactly, is refused.
`contact-invalid', at the projection and at a write into it, so its
text stays as the person wrote it: a member named twice, which
`json-serialize' would write once; a number written otherwise than
Emacs writes it, `1e2', `1.50', `-0', or past a double's digits.  A
whole number of any size and `1.0' are held exactly."
  (dolist (json '("{\"a\":" "[1]" "{\"emails\":{\"e1\":{}},\"emails\":{}}" "{\"x\":{\"a\":1,\"a\":2}}"
                  "{\"pref\":1e2}" "{\"pref\":1.50}" "{\"pref\":-0}" "{\"x\":0.1000000000000000055511151231257827}"))
    (let ((text (techo-note-test-contact json)))
      (should (equal (list json (techo-note-test-rule (techo-note-test-contact-value text)))
                     (list json 'contact-invalid)))
      (should (equal (list json (techo-note-test-injected
                                 text (list :id (techo-note-test-id "6") :kind "contact" :title "Maya Chen"
                                            :body "" :content-type "text/org" :tags [] :props nil)))
                     (list json 'contact-invalid)))))
  (should (equal (mapcar (lambda (json)
                           (plist-get (techo-note-heading-project (techo-note-test-contact json) 0
                                                                  (length (techo-note-test-contact json)))
                                      :detail))
                         '("{\"a\":1,\"a\":2}" "{\"pref\":1e2}" "{\"a\":"))
                 '(:duplicate-member :number-form nil)))
  (dolist (json '("{\"x\":123456789012345678901234567890}" "{\"x\":1.0}" "{\"x\":-1}"))
    (let ((props (plist-get (techo-note-test-contact-value (techo-note-test-contact json)) :props)))
      (should (equal (decode-coding-string (json-serialize props) 'utf-8) json)))))

(ert-deftest techo-note-test-contact-big-or-deep-block ()
  "A block of a long string reads; one Emacs cannot write back is refused.
A string member of 200,000 characters is read and kept, each byte.  A
block nested deeper than `json-serialize' writes, 50 levels, is
`contact-invalid', the detail `:unreadable', at the projection and at
a write into it, its text kept; nothing signals (M3d7's review)."
  (let* ((nested (lambda (depth) (techo-note-test-contact
                                  (concat "{\"x-deep\":" (make-string depth ?\[) (make-string depth ?\]) "}"))))
         (long (techo-note-test-contact (concat "{\"x-photo\":\"" (make-string 200000 ?A) "\"}")))
         (value (techo-note-test-contact-value long)))
    (should (equal (length (alist-get 'x-photo (plist-get value :props))) 200000))
    (should (equal (techo-note-test-injected long (techo-note-test-change value :title "Maya L. Chen"))
                   (string-replace "* Maya Chen" "* Maya L. Chen" long)))
    (should (equal (plist-get (techo-note-test-contact-value (funcall nested 49)) :kind) "contact"))
    (dolist (depth '(50 600))
      (let ((text (funcall nested depth)))
        (should (equal (list depth (techo-note-heading-project text 0 (length text)))
                       (list depth '(:refused contact-invalid :detail :unreadable))))
        (should (equal (list depth (techo-note-test-injected
                                    text (techo-note-test-change value :props nil)))
                       (list depth 'contact-invalid)))))))

(ert-deftest techo-note-test-contact-keyword-and-planning ()
  "A Contact's heading may hold a keyword, local text; a planning line is refused.
As the prototype reads them: the keyword is no part of its title, and
a title Org would read as a keyword is `unrepresentable'; a planning
line is `planning-not-task'."
  (let* ((text (string-replace "* Maya Chen" "* TODO Maya Chen" (techo-note-test-contact)))
         (value (techo-note-test-contact-value text)))
    (should (equal (plist-get value :title) "Maya Chen"))
    (should (equal (techo-note-test-injected text (techo-note-test-change value :title "Maya L. Chen"))
                   (string-replace "* TODO Maya Chen" "* TODO Maya L. Chen" text)))
    (should (equal (list (techo-note-test-injected (techo-note-test-contact)
                                                   (techo-note-test-change
                                                    (techo-note-test-contact-value (techo-note-test-contact))
                                                    :title "TODO call"))
                         (plist-get (techo-body-inject (techo-note-test-contact)
                                                       (techo-note-test-change
                                                        (plist-get (techo-body-project (techo-note-test-contact))
                                                                   :value)
                                                        :title "TODO call"))
                                    :refused))
                   '(unrepresentable unrepresentable)))
    (should (equal (techo-note-test-contact-value
                    (string-replace "* Maya Chen\n" "* Maya Chen\nSCHEDULED: <2026-12-01 Tue>\n"
                                    (techo-note-test-contact)))
                   'planning-not-task))))

(ert-deftest techo-note-test-contact-block-beside-org-s-own-log ()
  "Org's own note and clock under a Contact go by its block, which still reads.
A note logged into a drawer, or not, and a clock, each by Org itself:
each is local text, and the Contact's value is as it was."
  (let* ((text (techo-note-test-contact))
         (value (techo-note-test-contact-value text)))
    (dolist (into '(t nil))
      (let* ((org-log-into-drawer into)
             (logged (techo-note-test-org-logs text "* Maya Chen" "a remark")))
        (should-not (equal logged text))
        (should (equal (list into (techo-note-test-contact-value logged)) (list into value)))
        (should (equal (list into (length (techo-note-test-task-local logged))) (list into 1)))))
    (let ((clocked (techo-note-test-org-clocks text "* Maya Chen")))
      (should (equal (techo-note-test-contact-value clocked) value))
      (should (techo-note-test-task-local clocked)))))

(ert-deftest techo-note-test-contact-problems ()
  "What today's guide refuses in a Contact's props, in the members changed.
The prototype's `techo-body-contact-problems', and the port gives what
it gives.  A member the agreed props hold with its members in another
order is unchanged, and not looked at; a map that is no object is the
server's to judge."
  (let ((base '((emails (e1 (address . "a@example.com"))) (x-future . t)))
        (props '((emails (e1 (address . "a@example.com")) (e2 (label . "work")))
                 (phones (p1 (number . "+1") (pref . 0)))
                 (name (components . []))
                 (titles (bad\ id (name . "Boss")))
                 (addresses (a1 (full . "1 Road\nTown")))
                 (links (l1 (uri . "https://x\n"))) (nickname . "Mo") (x-future . t))))
    (should (equal (techo-note-contact-problems base base) nil))
    (should (equal (techo-note-contact-problems props base)
                   '((emails missing) (phones pref) (name empty) (titles entry-id) (links control)
                     (nickname unknown-member))))
    (should (equal (techo-note-contact-problems props base) (techo-body-contact-problems props base)))
    (should (equal (techo-note-contact-problems
                    '((x-later (b . 2) (a . 1)) (emails (e1 (pref . 1) (address . "a@b.c"))))
                    '((x-later (a . 1) (b . 2)) (emails (e1 (address . "a@b.c") (pref . 1)))))
                   nil))
    (should (equal (techo-note-contact-problems '((emails . "x") (phones (p1 . "y"))) nil) nil))
    (should (equal (techo-note-contact-problems '((emails)) '((x . 1))) '((emails empty))))))

(ert-deftest techo-note-test-contact-save-refused-for-its-problems ()
  "A Contact save whose changed members the guide refuses is `contact-invalid'.
Its detail the problems; members the server sent are not judged, and
a missing block, :keep, sends no props to judge."
  (let* ((value (techo-note-test-contact-value (techo-note-test-contact)))
         (bad (techo-note-test-change value :props '((nickname . "Mo") (x-future . t)))))
    (should-not (techo-note-save-refusal value value))
    (should-not (techo-note-save-refusal (techo-note-test-change value :props '((x-future . t)))
                                         (techo-note-test-change value :props '((x-future . t)))))
    (should (equal (techo-note-save-refusal value bad)
                   '(:refused contact-invalid :detail ((nickname unknown-member)))))
    (should (equal (techo-note-save-refusal nil value)
                   '(:refused contact-invalid :detail ((x-future unknown-member)))))
    (should-not (techo-note-save-refusal value (techo-note-test-change value :props :keep)))))

(ert-deftest techo-note-test-contact-enrolled-and-made-with-an-empty-block ()
  "A heading enrolled as a Contact, or made new, has a block `{}', or its own.
Enrolled, the block goes after the drawer and the local text at the
log position; a heading holding a block there keeps it, each byte; a
planning line is refused.  A new Contact heading has no keyword, and
its block holds its props, `{}' for none."
  (let* ((id (techo-note-test-id "7"))
         (drawer (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: contact\n:TECHO_TAGS: []\n"
                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"))
         (logged ":LOGBOOK:\n- Note taken on [2026-12-01 Tue] \\\\\n  met\n:END:\n"))
    (should (equal (techo-note-heading-enrol-text "* Ada\nProse.\n" 0 id "contact")
                   (list :text (concat "* Ada\n" drawer ":TECHO_CONTACT:\n{}\n:END:\nProse.\n") :id id)))
    (should (equal (techo-note-heading-enrol-text (concat "* Ada\n" logged "Prose.\n") 0 id "contact")
                   (list :text (concat "* Ada\n" drawer logged ":TECHO_CONTACT:\n{}\n:END:\nProse.\n")
                         :id id)))
    (should (equal (techo-note-heading-enrol-text "* Ada\n:TECHO_CONTACT:\n{ \"kind\": \"org\" }\n:END:\n"
                                                  0 id "contact")
                   (list :text (concat "* Ada\n" drawer ":TECHO_CONTACT:\n{ \"kind\": \"org\" }\n:END:\n")
                         :id id)))
    (should (equal (plist-get (techo-note-heading-enrol-text "* Ada\nSCHEDULED: <2026-12-01 Tue>\n" 0 id
                                                             "contact")
                              :refused)
                   'planning-not-task))
    (should (equal (techo-note-heading-enrol-text "* TODO Call\nProse.\n" 0 id)
                   (list :text (concat "* TODO Call\n" (string-replace "contact" "task" drawer) "Prose.\n")
                         :id id)))
    (let ((value (list :id id :kind "contact" :title "Ada" :body "Prose.\n" :content-type "text/org"
                       :tags [])))
      (should (equal (techo-note-heading-new (append value '(:props nil)) 1 (techo-note-file-context ""))
                     (list :text (concat "* Ada\n" drawer ":TECHO_CONTACT:\n{}\n:END:\nProse.\n"))))
      (should (equal (techo-note-heading-new (append value '(:props ((kind . "org")))) 2
                                             (techo-note-file-context ""))
                     (list :text (concat "** Ada\n" drawer ":TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\nProse.\n")))))))

;;;; Re-key, pure (slice M3e1)

(defconst techo-note-test-rekey-old (techo-note-test-id "e1")
  "The ID of a node purged elsewhere, O, that a re-key keeps as its Org `ID'.")

(defconst techo-note-test-rekey-new (techo-note-test-id "f1")
  "The new node's ID, N, that a re-key adds as `TECHO_ID'.")

(defconst techo-note-test-rekey-other (techo-note-test-id "f2")
  "Another ID than N, N2, which no re-key of O names.")

(defconst techo-note-test-rekey-index
  (list :index (list (cons techo-note-test-rekey-old techo-note-test-rekey-new)
                     (cons (techo-note-test-id "e2") (techo-note-test-id "f9"))))
  "A projection's configuration naming O's re-key, and another node's.")

(defun techo-note-test-rekey-note (&rest lines)
  "Return a Note file, LINES in its drawer, then its kind."
  (concat ":PROPERTIES:\n" (mapconcat (lambda (line) (concat line "\n")) lines "")
          ":TECHO_KIND: note\n:END:\n#+title: T\nx\n"))

(defun techo-note-test-rekey-task (&rest lines)
  "Return a Task file of one Task, LINES in its drawer, then its kind."
  (techo-note-test-tasks "* TODO T\n:PROPERTIES:\n"
                         (mapconcat (lambda (line) (concat line "\n")) lines "")
                         ":TECHO_KIND: task\n:END:\nx\n"))

(defun techo-note-test-rekeyed (text &optional indent)
  "Return TEXT with `:TECHO_ID: N' after the line of O's ID, in INDENT."
  (let ((old techo-note-test-rekey-old))
    (string-replace (concat old "\n")
                    (concat old "\n" (or indent "") ":TECHO_ID: " techo-note-test-rekey-new "\n")
                    text)))

(defun techo-note-test-as-new (value)
  "Return VALUE, a projection's (:value V), with N for V's ID."
  (list :value (plist-put (copy-sequence (plist-get value :value)) :id techo-note-test-rekey-new)))

(ert-deftest techo-note-test-a-rekey-adds-one-techo-id-line ()
  "A re-key adds one line, `:TECHO_ID: N', after the drawer's `:ID: O' (D1).
Every other byte stays: the comment head, the ID line as Org aligned
it, the rest of the drawer, the title and the body, a last line with no
newline too.  A file node's and a heading's alike: a Task's, its
planning line and its indented drawer kept, the line in the ID line's
indentation, and a Contact's.  What it writes projects, under an index
naming the pair, to the node it held, N its ID."
  (let* ((old techo-note-test-rekey-old) (new techo-note-test-rekey-new)
         (note (concat "# -*- mode: org -*-\n:PROPERTIES:\n:ID:       " old
                       "\n:TECHO_KIND: note\n:TECHO_TAGS: [\"a\"]\n:CUSTOM:   kept\n:END:\n"
                       "#+title: Shopping\n* apples\n- pears"))
         (task (concat "** DONE [#A] Buy milk :errand:\n"
                       "DEADLINE: <2026-12-04 Fri +1w> CLOSED: [2026-11-30 Mon 10:00]\n"
                       "  :PROPERTIES:\n  :ID:       " old "\n  :TECHO_KIND: task\n"
                       "  :TECHO_TAGS: []\n  :END:\nBody prose.\n*** Shop list\n"))
         (context (techo-note-file-context (techo-note-test-tasks "* Errands\n" task)))
         (contact (concat "* Ada Lovelace\n:PROPERTIES:\n:ID: " old "\n:TECHO_KIND: contact\n"
                          ":TECHO_TAGS: []\n:END:\n:TECHO_CONTACT:\n{\"kind\":\"individual\"}\n"
                          ":END:\nMet at the fair.\n"))
         (contacts (techo-note-file-context contact)))
    (should (equal (techo-note-rekey-text note old new 'file)
                   (list :text (techo-note-test-rekeyed note))))
    (should (equal (techo-note-project (techo-note-test-rekeyed note) techo-note-test-rekey-index)
                   (techo-note-test-as-new (techo-note-project note))))
    (should (equal (techo-note-rekey-text task old new 'heading context)
                   (list :text (techo-note-test-rekeyed task "  "))))
    (let ((written (techo-note-test-rekeyed task "  ")))
      (should (equal (techo-note-heading-project written 0 (length written) context
                                                 techo-note-test-rekey-index)
                     (techo-note-test-as-new
                      (techo-note-heading-project task 0 (length task) context))))
      (should (equal (alist-get 'status (plist-get (plist-get (techo-note-heading-project
                                                               written 0 (length written) context
                                                               techo-note-test-rekey-index)
                                                              :value)
                                                   :props))
                     "DONE")))
    (should (equal (techo-note-rekey-text contact old new 'heading contacts)
                   (list :text (techo-note-test-rekeyed contact))))
    (should (equal (techo-note-heading-project (techo-note-test-rekeyed contact) 0
                                               (length (techo-note-test-rekeyed contact)) contacts
                                               techo-note-test-rekey-index)
                   (techo-note-test-as-new
                    (techo-note-heading-project contact 0 (length contact) contacts))))))

(ert-deftest techo-note-test-a-rekey-is-written-only-over-its-own-id ()
  "A re-key's write refuses a drawer it would not leave one node's (D1).
An ID other than O, `identity-mismatch', naming the ID it holds; a
TECHO_ID already, N's, another's or empty, `techo-id-present', naming
it: never a second line.  N no v7 UUID, or O itself; a text that does
not project, by its rule; one that would read otherwise, a link of O's
to N among them, `unrepresentable'.  Its shape is the caller's: a
`file' text that is a heading's is no file node, a `heading' text
that is a file's no subtree, any other shape `shape-unknown'.
Nothing written."
  (let ((old techo-note-test-rekey-old) (new techo-note-test-rekey-new)
        (other techo-note-test-rekey-other))
    (should (equal (techo-note-rekey-text (techo-note-test-rekey-note (concat ":ID: " other)) old new 'file)
                   (list :refused 'identity-mismatch :detail other)))
    ;; A drawer with no ID is no node's, whatever the intent names.
    (should (equal (techo-note-rekey-text (techo-note-test-rekey-note) nil new 'file)
                   (list :refused 'identity-mismatch :detail nil)))
    (dolist (held (list new other ""))
      (should (equal (techo-note-rekey-text
                      (techo-note-test-rekey-note (concat ":ID: " old)
                                                  (string-trim-right (concat ":TECHO_ID: " held)))
                      old new 'file)
                     (list :refused 'techo-id-present :detail held)))
      (let ((text (techo-note-test-rekey-task (concat ":ID: " old)
                                              (string-trim-right (concat ":TECHO_ID: " held)))))
        (should (equal (techo-note-rekey-text (substring text (length techo-note-test-keywords-line))
                                              old new 'heading (techo-note-file-context text))
                       (list :refused 'techo-id-present :detail held)))))
    (should (equal (techo-note-test-rule
                    (plist-get (techo-note-rekey-text (techo-note-test-rekey-note (concat ":ID: " old))
                                                      old "019AE000-0000-7000-8000-0000000000F1" 'file)
                               :refused))
                   'id-not-v7))
    (should (equal (plist-get (techo-note-rekey-text (techo-note-test-rekey-note (concat ":ID: " old))
                                                     old old 'file)
                              :refused)
                   'identity-mismatch))
    (should (equal (plist-get (techo-note-rekey-text
                               (techo-note-test-rekey-note (concat ":ID: " old) ":TECHO_TAGS: [1]")
                               old new 'file)
                              :refused)
                   'tags-invalid))
    (should (equal (plist-get (techo-note-rekey-text "#+title: Plain\n" old new 'file) :refused)
                   'not-managed))
    ;; O linking to N: written, N would link to itself.
    (should (equal (techo-note-rekey-text
                    (techo-note-test-rekey-note (concat ":ID: " old)
                                                (concat ":TECHO_RELATED: [\"" new "\"]"))
                    old new 'file)
                   '(:refused unrepresentable :detail :changed)))
    ;; The shape is the caller's, never guessed from the text.
    (let ((task (substring (techo-note-test-rekey-task (concat ":ID: " old))
                           (length techo-note-test-keywords-line))))
      (should (equal (list (plist-get (techo-note-rekey-text task old new 'file) :refused)
                           (plist-get (techo-note-rekey-text (techo-note-test-rekey-note (concat ":ID: " old))
                                                             old new 'heading)
                                      :refused)
                           (techo-note-rekey-text task old new nil)
                           (techo-note-rekey-text task old new 'task))
                     '(not-managed not-a-subtree (:refused shape-unknown :detail nil)
                                   (:refused shape-unknown :detail task)))))))

(ert-deftest techo-note-test-a-techo-id-projects-only-for-a-rekey-s-pair ()
  "A drawer's TECHO_ID is taken only for the pair a re-key index names (D1).
`ID' O and `TECHO_ID' N, under an index naming (O . N): the node N.
Any other pair is `outside-slice', as with no index: N under another
ID, another TECHO_ID under O, and the ID itself as its TECHO_ID, even
under an index naming (O . O).  A file node's and a heading's alike."
  (let* ((old techo-note-test-rekey-old) (new techo-note-test-rekey-new)
         (index techo-note-test-rekey-index)
         (heading (lambda (text config)
                    (let ((node (techo-note-test-node text)))
                      (techo-note-heading-project text (plist-get node :start) (plist-get node :end)
                                                  nil config))))
         (pairs (list (list old new)
                      ;; N under another ID, whose own re-key the index names.
                      (list (techo-note-test-id "e2") new)
                      ;; Another TECHO_ID under O.
                      (list old techo-note-test-rekey-other))))
    (should (equal (techo-note-project (techo-note-test-rekey-note (concat ":ID: " old)
                                                                   (concat ":TECHO_ID: " new))
                                       index)
                   (list :value (list :id new :kind "note" :title "T" :body "x\n" :content-type :keep
                                      :tags :keep :props nil))))
    (should (equal (plist-get (plist-get (funcall heading (techo-note-test-rekey-task
                                                           (concat ":ID: " old)
                                                           (concat ":TECHO_ID: " new))
                                                  index)
                                         :value)
                              :id)
                   new))
    (dolist (pair pairs)
      (let ((note (techo-note-test-rekey-note (concat ":ID: " (car pair))
                                              (concat ":TECHO_ID: " (cadr pair))))
            (task (techo-note-test-rekey-task (concat ":ID: " (car pair))
                                              (concat ":TECHO_ID: " (cadr pair)))))
        (should (equal (list pair (techo-note-project note) (funcall heading task nil))
                       (list pair '(:refused outside-slice :detail "TECHO_ID")
                             '(:refused outside-slice :detail "TECHO_ID"))))
        (unless (equal pair (list old new))
          (should (equal (list pair (techo-note-project note index) (funcall heading task index))
                         (list pair '(:refused outside-slice :detail "TECHO_ID")
                               '(:refused outside-slice :detail "TECHO_ID")))))))
    (should (equal (techo-note-project (techo-note-test-rekey-note (concat ":ID: " old)
                                                                   (concat ":TECHO_ID: " old))
                                       (list :index (list (cons old old))))
                   '(:refused outside-slice :detail "TECHO_ID")))))

(ert-deftest techo-note-test-a-rekey-recovers-by-what-the-drawer-shows ()
  "A re-key cut by a crash goes on by what the drawer shows (D1).
`TECHO_ID' N: acknowledged, whatever else changed.  None: the line
written, as the first write makes it.  Another N2: stopped, naming
N2, nothing written: never a second line, and N2 never taken for N.
No file, no heading holding O or two, an ID other than O: stopped.
A heading's drawer the contract refuses stops by its rule.  A file
node's and a heading's alike, by the intent's shape alone: a `file'
intent never writes into a heading, nor a `heading' one into a file
node, and one with no shape stops, written or not.  Asked again of
what it wrote, it acknowledges."
  (let* ((old techo-note-test-rekey-old) (new techo-note-test-rekey-new)
         (other techo-note-test-rekey-other)
         (file (list :old old :new new :shape 'file))
         (heading (list :old old :new new :shape 'heading))
         (note (techo-note-test-rekey-note (concat ":ID: " old)))
         (task (techo-note-test-rekey-task (concat ":ID: " old)))
         (two (concat task (substring task (length techo-note-test-keywords-line)))))
    (dolist (case (list (list file note) (list heading task)))
      (let* ((intent (car case)) (text (cadr case)) (written (techo-note-test-rekeyed text)))
        (should (equal (techo-note-rekey-recover intent text) (list :step 'write :text written)))
        (should (equal (techo-note-rekey-recover intent written) '(:step acknowledge)))
        (should (equal (techo-note-rekey-recover intent (concat written "Edited since.\n"))
                       '(:step acknowledge)))
        (should (equal (techo-note-rekey-recover
                        intent (string-replace (concat ":TECHO_ID: " new) (concat ":TECHO_ID: " other)
                                               written))
                       (list :step 'stop :reason 'techo-id-present :detail other)))
        (should (equal (techo-note-rekey-recover intent nil) '(:step stop :reason missing :detail nil)))))
    (should (equal (techo-note-rekey-recover file (techo-note-test-rekey-note (concat ":ID: " other)))
                   (list :step 'stop :reason 'identity-mismatch :detail other)))
    (should (equal (techo-note-rekey-recover heading (techo-note-test-rekey-task (concat ":ID: " other)))
                   (list :step 'stop :reason 'node-missing :detail old)))
    (should (equal (techo-note-rekey-recover heading two) (list :step 'stop :reason 'id-twice :detail old)))
    ;; Its ID twice in one drawer: that drawer's rule, not a heading missing.
    (should (equal (plist-get (techo-note-rekey-recover
                               heading (techo-note-test-rekey-task (concat ":ID: " old) (concat ":ID: " old)))
                              :reason)
                   'property-invalid))
    ;; The shape is the intent's.
    (should (equal (plist-get (techo-note-rekey-recover
                               file (substring task (length techo-note-test-keywords-line)))
                              :reason)
                   'not-managed))
    (should (equal (plist-get (techo-note-rekey-recover heading note) :reason) 'node-missing))
    (dolist (text (list note (techo-note-test-rekeyed note)))
      (should (equal (techo-note-rekey-recover (list :old old :new new) text)
                     '(:step stop :reason shape-unknown :detail nil))))))

;;;; The re-key index through every write (slice M3e2)

(ert-deftest techo-note-test-a-rekeyed-node-takes-writes-under-its-pair ()
  "A re-keyed node's text takes a write, a new ID and its spans under its index.
Its file holds `ID' O and `TECHO_ID' N.  Under an index naming (O . N)
a value of N's goes in, a Note's and a Task's alike, and reads back;
with no index its TECHO_ID is refused, as before.  A new ID is refused
either way: the node's ID is its TECHO_ID, which an `ID' line does not
change.  A body that is not Org is read-only only once its node reads."
  (let* ((config techo-note-test-rekey-index)
         (note (techo-note-test-rekeyed
                (techo-note-test-rekey-note (concat ":ID: " techo-note-test-rekey-old))))
         (task (techo-note-test-rekeyed
                (techo-note-test-rekey-task (concat ":ID: " techo-note-test-rekey-old))))
         (value (plist-put (copy-sequence (plist-get (techo-note-project note config) :value))
                           :body "y\n"))
         (node (techo-note-test-node task))
         (task-value (plist-put (copy-sequence
                                 (plist-get (techo-note-heading-project
                                             task (plist-get node :start) (plist-get node :end)
                                             nil config)
                                            :value))
                                :body "y\n")))
    (should (equal (plist-get value :id) techo-note-test-rekey-new))
    (should (equal (techo-note-inject note value nil config)
                   (list :text (string-replace "\nx\n" "\ny\n" note))))
    (should (eq (plist-get (techo-note-inject note value) :refused) 'outside-slice))
    (let ((written (techo-note-heading-inject task (plist-get node :start) (plist-get node :end)
                                              task-value nil nil nil config)))
      (should (equal (plist-get written :text)
                     (string-replace "\nx\n" "\ny\n" (substring task (plist-get node :start))))))
    (should (plist-get (techo-note-heading-inject task (plist-get node :start) (plist-get node :end)
                                                  task-value)
                       :refused))
    (should (plist-get (techo-note-new-id note (techo-note-test-id "f3") config) :refused))
    (should (plist-get (techo-note-heading-new-id task (plist-get node :start)
                                                  (techo-note-test-id "f3") config)
                       :refused))
    (let ((typed (techo-note-test-rekeyed
                  (concat ":PROPERTIES:\n:ID: " techo-note-test-rekey-old
                          "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/markdown\n:END:\n"
                          "#+title: T\n#+begin_src markdown\nx\n#+end_src\n"))))
      (should-not (techo-note-read-only-spans typed))
      (should (techo-note-read-only-spans typed nil config)))))

;;;; The pair: an Org ID kept beside the node's (slice M4b1)

(defconst techo-note-test-pair-new (techo-note-test-id "a1")
  "The node ID, N, that enrolment is given.")

(defconst techo-note-test-pair-org-ids
  (list "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11" "20261201T101010.123456"
        (upcase (techo-note-test-id "e1")))
  "Org IDs, O, that are no node's: a v4 UUID, a timestamp, a v7 in upper case.")

(defun techo-note-test-pair-enrol (text &optional kind)
  "Enrol TEXT, taking its Org ID: a heading when TEXT is one, else a file.
KIND as the enrolment takes it."
  (if (string-prefix-p "*" text)
      (techo-note-heading-enrol-text text 0 techo-note-test-pair-new kind t)
    (techo-note-file-enrol-text text techo-note-test-pair-new kind)))

(defun techo-note-test-pair-refused (text &optional kind)
  "Return (RULE DETAIL), why TEXT is not enrolled; its new text when it is.
KIND as `techo-note-test-pair-enrol' takes it."
  (let ((enrolled (techo-note-test-pair-enrol text kind)))
    (or (plist-get enrolled :text)
        (list (plist-get enrolled :refused) (plist-get enrolled :detail)))))

(ert-deftest techo-note-test-enrolment-keeps-an-org-id-beside-the-node-s ()
  "An Org ID that is no node ID stays, and TECHO_ID goes right after its line.
In that line's indentation, whatever the drawer's; the other lines the
contract needs go last, and every other byte stays, the spacing Org
aligned the ID with among them.  A file's and a heading's alike.  The
answer names both IDs, and the text projects to the node N beside O."
  (dolist (org-id techo-note-test-pair-org-ids)
    (let* ((n techo-note-test-pair-new)
           (drawer (concat ":PROPERTIES:\n   :ID:       " org-id "\n:CLIENT: Maya\n"))
           (paired (concat ":PROPERTIES:\n   :ID:       " org-id "\n   :TECHO_ID: " n
                           "\n:CLIENT: Maya\n"))
           (file (concat "# c\n" paired ":TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"
                         "#+title: T\nx\n"))
           (heading (concat "* TODO T\nDEADLINE: <2026-12-01 Tue>\n" paired
                            ":TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n"
                            ":END:\nx\n* Next\n")))
      (should (equal (techo-note-test-pair-enrol (concat "# c\n" drawer ":END:\n#+title: T\nx\n"))
                     (list :text file :id n :org-id org-id)))
      (should (equal (techo-note-test-pair-enrol (concat "* TODO T\nDEADLINE: <2026-12-01 Tue>\n"
                                                         drawer ":END:\nx\n* Next\n"))
                     (list :text heading :id n :org-id org-id)))
      (let ((read (techo-note-project file '(:any-pair t))))
        (should (equal (list (plist-get (plist-get read :value) :id) (plist-get read :org-id))
                       (list n org-id))))
      ;; Org reads both lines, too.
      (with-temp-buffer
        (delay-mode-hooks (org-mode))
        (insert file)
        (should (equal (list (org-entry-get 1 "ID") (org-entry-get 1 "TECHO_ID")) (list org-id n)))))))

(ert-deftest techo-note-test-enrolment-gives-one-id-where-one-will-do ()
  "With no Org ID, or a blank one, the ID line is N's; a v7 one is the node's.
A blank line is filled in its place, never left beside a TECHO_ID, and
a v7 ID in lower case gets no second line.  No Org ID is told of.  A
file with no drawer gets one after its comments, their last line
ended first."
  (let* ((n techo-note-test-pair-new) (own (techo-note-test-id "bb"))
         (file-end ":TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n:END:\n")
         (heading-end ":TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"))
    (dolist (shape (list (list "" file-end) (list "* TODO T\n" heading-end)))
      (let ((top (concat (car shape) ":PROPERTIES:\n")) (end (cadr shape)))
        (dolist (blank '(":ID:\n" ":ID:  \n"))
          (should (equal (techo-note-test-pair-enrol (concat top blank ":CLIENT: Maya\n:END:\nx\n"))
                         (list :text (concat top ":ID: " n "\n:CLIENT: Maya\n" end "x\n") :id n))))
        (should (equal (techo-note-test-pair-enrol (concat top ":CLIENT: Maya\n:END:\nx\n"))
                       (list :text (concat top ":CLIENT: Maya\n:ID: " n "\n" end "x\n") :id n)))
        (should (equal (techo-note-test-pair-enrol (concat top ":ID: " own "\n:END:\nx\n"))
                       (list :text (concat top ":ID: " own "\n" end "x\n") :id own)))
        (should (equal (techo-note-test-pair-enrol (concat (car shape) "x\n"))
                       (list :text (concat top ":ID: " n "\n" end "x\n") :id n)))))
    (should (equal (techo-note-test-pair-enrol "# c")
                   (list :text (concat "# c\n:PROPERTIES:\n:ID: " n "\n" file-end) :id n)))))

(ert-deftest techo-note-test-enrolment-takes-an-org-roam-file ()
  "A file's own drawer is taken, org-roam's properties in it kept as they are.
Every byte but the added lines stays: a last line with no newline, of
the body or of the drawer, gets none."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (roam ":ROAM_ALIASES: \"Vin nature\" 日本\n:ROAM_REFS: @cite https://example.org/a\n")
         (added ":TECHO_KIND: project\n:TECHO_CONTENT_TYPE: text/org\n"))
    (dolist (after '(":END:\n#+title: Wine\n#+filetags: :drink:\n\nSee [[id:x][it]]." ":END:" ":end:\n\n"))
      (should (equal (techo-note-test-pair-enrol
                      (concat ":PROPERTIES:\n:ID:       " o "\n" roam after) "project")
                     (list :text (concat ":PROPERTIES:\n:ID:       " o "\n:TECHO_ID: " n "\n" roam added
                                         after)
                           :id n :org-id o))))))

(ert-deftest techo-note-test-enrolment-keeps-a-pair-there-already ()
  "A TECHO_ID in the drawer is the node's: no second line, and never written over.
One forgotten, its TECHO_KIND gone, is managed again under it.  A blank
TECHO_ID line beside an Org ID is filled."
  (let ((n (techo-note-test-id "f2")) (given techo-note-test-pair-new)
        (o (car techo-note-test-pair-org-ids)))
    (dolist (shape '(("" . ":TECHO_KIND: note\n")
                     ("* TODO T\n" . ":TECHO_KIND: task\n:TECHO_TAGS: []\n")))
      (let ((top (concat (car shape) ":PROPERTIES:\n:ID: " o "\n:TECHO_ID:"))
            (end (concat (cdr shape) ":TECHO_CONTENT_TYPE: text/org\n:END:\nx\n")))
        (should (equal (techo-note-test-pair-enrol (concat top " " n "\n:END:\nx\n"))
                       (list :text (concat top " " n "\n" end) :id n :org-id o)))
        (should (equal (techo-note-test-pair-enrol (concat top "\n:END:\nx\n"))
                       (list :text (concat top " " given "\n" end) :id given :org-id o)))))))

(ert-deftest techo-note-test-enrolment-completes-a-managed-node-s-ids ()
  "A managed node with an Org ID and no TECHO_ID gains that line alone.
Not the tags, the content type or a Contact's block it lacks: each
absent says nothing, while an empty one would empty the server's.  One
whose IDs are whole, or that is of another kind, is managed already."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (pair (concat ":ID: " o "\n:TECHO_ID: " n "\n"))
         (text (lambda (top ids kind) (concat top ":PROPERTIES:\n" ids ":TECHO_KIND: " kind "\n:END:\nx\n"))))
    (dolist (case '(("" "note") ("* TODO T\n" "task") ("* Ada\n" "contact")))
      (let ((top (car case)) (kind (cadr case)))
        (should (equal (techo-note-test-pair-enrol (funcall text top (concat ":ID: " o "\n") kind) kind)
                       (list :text (funcall text top pair kind) :id n :org-id o)))
        (dolist (ids (list pair (concat ":ID: " n "\n")))
          (should (equal (techo-note-test-pair-refused (funcall text top ids kind) kind)
                         '(outside-slice managed))))))
    (should (equal (techo-note-test-pair-refused (funcall text "* T\n" (concat ":ID: " o "\n") "task")
                                                 "contact")
                   '(outside-slice managed)))))

(ert-deftest techo-note-test-enrolment-refuses-what-would-not-read-as-the-node ()
  "Nothing changes when the drawer, or the node with its lines in, does not read.
An ID or a TECHO_ID given twice, or continued; a drawer Org does not
read as one, or as the node's, a blank line or a keyword before it; a
TECHO_ID with no ID, the ID itself or no node ID; an N that is none;
and what the projection refuses, by its rule."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (id (concat ":ID: " o "\n"))
         (drawer (lambda (&rest lines) (concat ":PROPERTIES:\n" (apply #'concat lines) ":END:\nx\n"))))
    (dolist (top '("" "* TODO T\n"))
      (dolist (case (list (list (funcall drawer id id) '(property-invalid "ID"))
                          (list (funcall drawer ":ID:\n" id) '(property-invalid "ID"))
                          (list (funcall drawer id ":ID+: b\n") '(property-invalid "ID+"))
                          (list (funcall drawer id ":TECHO_ID: " n "\n:TECHO_ID: " n "\n")
                                '(property-invalid "TECHO_ID"))
                          (list (funcall drawer id "prose\n") '(drawer-invalid "prose"))
                          (list (concat ":PROPERTIES:\n" id) '(drawer-invalid nil))
                          (list (concat "\n" (funcall drawer id)) '(drawer-invalid drawer-not-first))
                          (list (concat "#+title: T\n \n" (funcall drawer id))
                                '(drawer-invalid drawer-not-first))
                          (list (funcall drawer ":TECHO_ID: " n "\n") '(no-id nil))
                          (list (funcall drawer ":ID:\n:TECHO_ID: " n "\n") '(outside-slice "TECHO_ID"))
                          (list (funcall drawer ":ID: " n "\n:TECHO_ID: " n "\n")
                                '(outside-slice "TECHO_ID"))
                          (list (funcall drawer id ":TECHO_ID: " o "b\n") (list 'id-not-v7 (concat o "b")))
                          (list (funcall drawer id ":TECHO_PARENT: x\n") '(parent-invalid "x"))))
        (should (equal (list top (car case) (techo-note-test-pair-refused (concat top (car case))))
                       (list top (car case) (cadr case))))))
    (should (equal (techo-note-test-pair-refused (concat (funcall drawer id) "#+title: a\n#+title: b\n"))
                   '(title-twice nil)))
    (should (equal (techo-note-test-pair-refused (concat "# c\n\n" (funcall drawer id)))
                   '(drawer-invalid drawer-not-first)))
    (should (equal (car (techo-note-test-pair-refused
                         (concat "* TODO T\n" (funcall drawer id) "*" (techo-note-test-task-at 1 ""))))
                   'nested-managed))
    (should (equal (list (techo-note-file-enrol-text (funcall drawer id) o)
                         (techo-note-heading-enrol-text (concat "* T\n" (funcall drawer id)) 0 o nil t))
                   (make-list 2 (list :refused 'id-not-v7 :detail o))))))

(ert-deftest techo-note-test-enrolment-refuses-a-drawer-below-its-place ()
  "A drawer with only what is no prose above it is not left in the body.
Org reads none of these as the node's: a planning line on two lines, a
log drawer or a clock before it, a CR at its line's end, a BOM before
it.  A new drawer above would hide the person's `ID'.  Each is refused,
`drawer-not-first'; put where Org reads it, the same drawer is taken.
One under prose, or in a deeper heading, is the body's."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (drawer (concat ":PROPERTIES:\n:ID: " o "\n:END:\n"))
         (crlf (lambda (text) (string-replace "\n" "\r\n" text)))
         (scheduled "SCHEDULED: <2026-12-01 Tue>\n") (deadline "DEADLINE: <2026-12-02 Wed>\n")
         (log ":LOGBOOK:\n- Note taken\n:END:\n")
         (clock "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"))
    (dolist (text (list (concat "* TODO T\n" scheduled deadline drawer "x\n")
                        (concat "* TODO T\n" log drawer)
                        (concat log drawer)
                        (concat "* TODO T\n" clock drawer)
                        (concat clock drawer)
                        (concat "* TODO T\n" scheduled log "\n# c\n" clock drawer)
                        (funcall crlf drawer)
                        (funcall crlf (concat "# c\n" drawer "x\n"))
                        (funcall crlf (concat "* TODO T\n" drawer "x\n"))
                        (funcall crlf (concat "* TODO T\n" scheduled drawer "x\n"))
                        (concat "\ufeff" drawer "x\n")
                        (concat "\ufeff# c\n" drawer "x\n")
                        (concat "\ufeff" (funcall crlf drawer))))
      (should (equal (list text (techo-note-test-pair-refused text))
                     (list text '(drawer-invalid drawer-not-first)))))
    (dolist (text (list (concat "* TODO T\n" scheduled drawer "x\n")
                        (concat "* TODO T\n" (string-trim-right scheduled) " " deadline drawer "x\n")
                        (concat "* TODO T\n" drawer log)
                        (concat drawer log)
                        (concat "* TODO T\n" drawer clock)
                        (concat drawer clock)
                        (concat "* TODO T\n" drawer "x\n")
                        (concat drawer "x\n")))
      (let ((enrolled (techo-note-test-pair-enrol text)))
        (should (equal (list text (plist-get enrolled :id) (plist-get enrolled :org-id)
                             (techo-note-id-count (or (plist-get enrolled :text) "") o))
                       (list text n o 1)))))
    (dolist (text (list (concat "x\n" drawer) (concat "* TODO T\nx\n" drawer)
                        (concat "\n* Inner\n" drawer) (concat "* TODO T\n\n** Inner\n" drawer)
                        (concat ":OPEN:\n* Inner\n" drawer)))
      (should (equal (list text (plist-get (techo-note-test-pair-enrol text) :id)) (list text n))))))

(ert-deftest techo-note-test-enrolment-refuses-a-blank-techo-id-it-cannot-fill ()
  "A blank TECHO_ID line counts as absent, and stays only where it is filled.
Beside a v7 ID, a blank one or none, the node's ID is the ID line's and
the blank line has nothing to hold; left there, the node would read as
having no ID.  So it is refused, the line named, managed or not."
  (let ((own (techo-note-test-id "bb")) (o (car techo-note-test-pair-org-ids)))
    (dolist (top '("" "* TODO T\n"))
      (dolist (kind (list "" (if (equal top "") ":TECHO_KIND: note\n" ":TECHO_KIND: task\n")))
        (dolist (id (list (concat ":ID: " own "\n") ":ID:\n" ""))
          (dolist (blank '(":TECHO_ID:\n" ":TECHO_ID:  \n"))
            (let ((text (concat top ":PROPERTIES:\n" id blank kind ":END:\nx\n")))
              (should (equal (list text (techo-note-test-pair-refused text))
                             (list text '(property-invalid "TECHO_ID")))))))
        ;; Beside any other Org ID it is filled.
        (should (equal (plist-get (techo-note-test-pair-enrol
                                   (concat top ":PROPERTIES:\n:ID: " o "\n:TECHO_ID:\n" kind
                                           ":END:\nx\n"))
                                  :id)
                       techo-note-test-pair-new))))))

(ert-deftest techo-note-test-enrolment-ends-a-heading-s-text-in-a-newline ()
  "A heading's text ending at its drawer's end gains a newline; a file's does not."
  (let ((drawer (concat ":PROPERTIES:\n:ID: " (car techo-note-test-pair-org-ids) "\n:END:")))
    (should (string-suffix-p "text/org\n:END:\n"
                             (plist-get (techo-note-test-pair-enrol (concat "* TODO T\n" drawer)) :text)))
    (should (string-suffix-p "text/org\n:END:"
                             (plist-get (techo-note-test-pair-enrol drawer) :text)))))

(ert-deftest techo-note-test-an-unknown-pair-reads-only-when-asked-for ()
  "A pair not known yet reads as N, O beside it, for a caller that asks.
`:any-pair' does, with no `:index': given one, what the store knows, an
unknown pair is refused as before, by an empty one too, and a known one
reads as before.  A node with one ID has no O.  A file's and a
heading's alike."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (refused '(:refused outside-slice :detail "TECHO_ID"))
         (read (lambda (config &rest ids)
                 (let ((task (apply #'techo-note-test-rekey-task ids)))
                   (list (techo-note-project (apply #'techo-note-test-rekey-note ids) config)
                         (techo-note-heading-project task (length techo-note-test-keywords-line)
                                                     (length task) nil config)))))
         (pair (list (concat ":ID: " o) (concat ":TECHO_ID: " n)))
         (known (apply read (list :index (list (cons o n))) pair)))
    (should (equal (mapcar (lambda (one) (plist-get (plist-get one :value) :id)) known) (list n n)))
    (should (equal (apply read '(:any-pair t) pair)
                   (mapcar (lambda (one) (append one (list :org-id o))) known)))
    (should (equal (apply read (list :any-pair t :index (list (cons o n))) pair) known))
    (dolist (config (list nil '(:any-pair nil) '(:any-pair t :index nil)
                          (cons :any-pair (cons t techo-note-test-rekey-index))))
      (should (equal (list config (apply read config pair)) (list config (list refused refused)))))
    (should (equal (funcall read '(:any-pair t) (concat ":ID: " n))
                   (funcall read nil (concat ":ID: " n))))))

(ert-deftest techo-note-test-a-pair-s-new-id-is-its-techo-id ()
  "A new ID for a node with a pair goes into its TECHO_ID line, never the ID's.
Every other byte stays.  Only for a caller taking a pair not known yet:
under an index, or none, it is refused as before; so is an ID that is
the Org ID itself."
  (let* ((n techo-note-test-pair-new) (new (techo-note-test-id "f3")) (o (techo-note-test-id "e1"))
         (pair (list (concat ":ID: " o) (concat ":TECHO_ID: " n)))
         (note (apply #'techo-note-test-rekey-note pair))
         (task (string-replace ":TECHO_ID: " ":TECHO_ID:   " (apply #'techo-note-test-rekey-task pair)))
         (at (length techo-note-test-keywords-line)))
    (should (equal (techo-note-new-id note new '(:any-pair t))
                   (list :text (string-replace n new note))))
    (should (equal (techo-note-heading-new-id task at new '(:any-pair t))
                   (list :text (string-replace n new task))))
    (dolist (case (list (list new nil) (list new (list :index (list (cons o n)))) (list o '(:any-pair t))))
      (should (equal (list (techo-note-new-id note (car case) (cadr case))
                           (techo-note-heading-new-id task at (car case) (cadr case)))
                     (make-list 2 '(:refused unrepresentable :detail :changed)))))))

(ert-deftest techo-note-test-what-is-not-asked-for-a-pair-refuses-one ()
  "An enrolment not asked for a pair refuses an Org ID; so does a config with none.
A heading's enrolment not asked for a pair, a file's old enrolment, and
a promotion out of a Note with a pair its config does not name."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (drawer (concat ":PROPERTIES:\n:ID: " o "\n:END:\n"))
         (pair (techo-note-test-rekey-note (concat ":ID: " o) (concat ":TECHO_ID: " n)))
         (rule (lambda (result) (list (plist-get result :refused) (plist-get result :detail)))))
    (should (equal (funcall rule (techo-note-heading-enrol-text (concat "* T\n" drawer) 0 n))
                   (list 'id-not-v7 o)))
    (should (equal (funcall rule (techo-note-heading-enrol-text "* T\n:PROPERTIES:\n:ID:\n:END:\n" 0 n))
                   '(id-not-v7 "")))
    (should (equal (funcall rule (techo-note-enrol-text drawer n)) '(outside-slice existing-drawer)))
    (should (equal (funcall rule (techo-note-promote-cut (concat pair "* TODO T\n") (length pair) "" n))
                   '(not-a-note outside-slice)))))

(ert-deftest techo-note-test-enrolment-refuses-a-drawer-hidden-by-another ()
  "A property drawer Org does not read, below another drawer, is refused too.
A second one below the node's own; one below a drawer with no end,
which reads as that drawer's lines; one below a stray `:END:', the
same.  Its `ID' would stay in the body (slice M4b2).  A log drawer or a
clock below the node's own is no such thing, and a node managed already
says so first."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (own ":PROPERTIES:\n:CLIENT: Maya\n:END:\n")
         (drawer (concat ":PROPERTIES:\n:ID: " o "\n:END:\n"))
         (log ":LOGBOOK:\n- Note taken\n:END:\n")
         (clock "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"))
    (dolist (top '("" "* TODO T\n"))
      (dolist (rest (list (concat own drawer "x\n") (concat own "\n#+title: T\n" drawer)
                          (concat own log drawer) (concat drawer clock own)
                          (concat ":PROPERTIES:\n:CLIENT: Maya\n" drawer)
                          (concat ":LOGBOOK:\n- Note taken\n" drawer)
                          (concat own ":LOGBOOK:\n" drawer)
                          (concat ":END:\n" drawer) (concat own ":END:\n\n" drawer)))
        (should (equal (list top rest (techo-note-test-pair-refused (concat top rest)))
                       (list top rest '(drawer-invalid drawer-not-first)))))
      (dolist (rest (list (concat drawer log "x\n") (concat drawer clock "x\n") (concat drawer log clock)
                          (concat drawer "x\n" own)))
        (should (equal (list top rest (plist-get (techo-note-test-pair-enrol (concat top rest)) :id))
                       (list top rest n))))
      (should (equal (techo-note-test-pair-refused
                      (concat top ":PROPERTIES:\n:ID: " n "\n:TECHO_KIND: "
                              (if (equal top "") "note" "task") "\n:END:\n" drawer))
                     '(outside-slice managed))))))

(ert-deftest techo-note-test-an-id-put-back-goes-beside-any-org-id ()
  "An ID put back is TECHO_ID whatever the Org ID is, a version 7 one too.
The pair a re-key made elsewhere has such an O: taken for the node's,
it would be another node (slice M4b2).  The node is there already, so
its TECHO_KIND comes back and nothing else: an empty tags line, a type
or a block would say it has none.  A TECHO_ID there is never written over."
  (let ((n techo-note-test-pair-new) (v7 (techo-note-test-id "bb")))
    (dolist (o (cons v7 techo-note-test-pair-org-ids))
      (dolist (case '(("" "note") ("* TODO T\n" "task") ("* Ada\n" "contact")))
        (let* ((top (concat (car case) ":PROPERTIES:\n:ID: " o "\n")) (kind (cadr case))
               (back (lambda (text)
                       (if (equal (car case) "") (techo-note-file-enrol-text text n kind 'back)
                         (techo-note-heading-enrol-text text 0 n kind 'back))))
               (want (list :text (concat top ":TECHO_ID: " n "\n:TECHO_KIND: " kind "\n:END:\nx\n")
                           :id n :org-id o)))
          (dolist (rest (list ":END:\nx\n" (concat ":TECHO_KIND: " kind "\n:END:\nx\n")
                              (concat ":TECHO_ID:\n:TECHO_KIND: " kind "\n:END:\nx\n")
                              (concat ":TECHO_ID: " n "\n:END:\nx\n")))
            (should (equal (list o kind rest (funcall back (concat top rest)))
                           (list o kind rest want))))
          (should (equal (plist-get (funcall back (concat top ":TECHO_ID: " (techo-note-test-id "f3")
                                                          "\n:END:\nx\n"))
                                    :id)
                         (techo-note-test-id "f3"))))))))

(ert-deftest techo-note-test-a-node-s-own-ids-are-read-as-they-stand ()
  "The IDs and the kind of a node's own drawer, blank ones as none.
A file's or a heading's; nil with no drawer, or one the contract
refuses (slice M4b2)."
  (let ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids)))
    (dolist (heading '(nil t))
      (let ((read (lambda (&rest lines)
                    (techo-note-drawer-ids (concat (if heading "* TODO T\nDEADLINE: <2026-12-01 Tue>\n" "# c\n")
                                                   ":PROPERTIES:\n" (apply #'concat lines) ":END:\nx\n")
                                           heading))))
        (should (equal (funcall read ":ID: " o "\n:TECHO_ID: " n "\n:TECHO_KIND: task\n")
                       (list :id n :org-id o :techo-id n :kind "task")))
        (should (equal (funcall read ":ID: " o "\n:TECHO_ID:\n") (list :id o :org-id o :techo-id nil :kind nil)))
        (should (equal (funcall read ":ID:\n") '(:id nil :org-id nil :techo-id nil :kind nil)))
        (should-not (funcall read ":ID: " o "\n:ID: " o "\n"))))
    (should-not (techo-note-drawer-ids "x\n"))
    (should-not (techo-note-drawer-ids "* T\nx\n" t))))

(ert-deftest techo-note-test-an-index-can-say-an-id-alone-is-no-node ()
  "An index entry (N) refuses N as the `ID' with no TECHO_ID beside it.
What the store knows of a pair is both lines: one that lost its Org ID
is not read, nor written into (slice M4b2).  An index of (O . N) alone, a
re-key's, reads it as before."
  (let* ((n techo-note-test-pair-new) (o (car techo-note-test-pair-org-ids))
         (index (list (cons o n) (list n)))
         (alone (techo-note-test-rekey-note (concat ":ID: " n)))
         (pair (techo-note-test-rekey-note (concat ":ID: " o) (concat ":TECHO_ID: " n)))
         (value (plist-get (techo-note-project alone) :value)))
    (should (equal (techo-note-project alone (list :index index)) '(:refused outside-slice :detail "ID")))
    (should (plist-get (techo-note-inject alone (plist-put (copy-sequence value) :title "New") nil
                                          (list :index index))
                       :refused))
    (should (equal (plist-get (techo-note-project alone (list :index (list (cons o n)))) :value) value))
    (should (equal (plist-get (techo-note-project pair (list :index index)) :value) value))))

;;;; Archive files, pure (slice M3e6)

(defconst techo-note-test-archive-lines
  (concat ":ARCHIVE_TIME: 2026-12-25 Fri 10:00\n:ARCHIVE_FILE: ~/t.org\n:ARCHIVE_OLPATH: Errands\n"
          ":ARCHIVE_CATEGORY: t\n:ARCHIVE_TODO: TODO\n:ARCHIVE_ITAGS: home\n"
          ":ARCHIVE_LTAGS: a\n:ARCHIVE_PRIORITY: B\n")
  "Every line `org-archive-subtree' may write into a heading's drawer.")

(defun techo-note-test-archived-text (heading &optional level lines)
  "Return an archive file, Org's header first, with HEADING's Task at LEVEL.
LEVEL is 1 unless given; LINES, `ARCHIVE_*' lines, go last in its drawer."
  (concat "#    -*- mode: org -*-\n\n\nArchived entries from file /t.org\n\n\n"
          (if (and level (> level 1)) (concat (make-string (1- level) ?*) " Old\n\n") "")
          (string-replace "\n:END:\n" (concat "\n" lines ":END:\n")
                          (techo-note-test-task-at (or level 1) "Body.\n* Sub\nx\n" nil heading))))

(defun techo-note-test-archive-read (text &optional context)
  "Return the value of TEXT's one Task under CONTEXT, or the rule refusing it."
  (let* ((node (techo-note-test-node text))
         (read (techo-note-heading-project text (plist-get node :start) (plist-get node :end)
                                           context)))
    (or (plist-get read :value) (plist-get read :refused))))

(ert-deftest techo-note-test-an-archived-task-reads-as-in-its-own-file ()
  "An archive file with no `#+TODO:' read under its source's context: one value.
A `CANCELLED' Task stays won't-do and its keyword is no title text; a
level change and the `ARCHIVE_*' lines change nothing.  Under the
archive file's own context the same bytes read otherwise."
  (let* ((source (concat "#+TODO: NEXT | FINISHED CANCELLED\n"
                         (techo-note-test-task-at 3 "Body.\n* Sub\nx\n" nil "CANCELLED Task")))
         (context (techo-note-file-context source))
         (value (techo-note-test-archive-read source)))
    (should (equal (plist-get value :title) "Task"))
    (should (equal (alist-get 'status (plist-get value :props)) "WONTDO"))
    (dolist (level '(1 2 5))
      (let ((archive (techo-note-test-archived-text "CANCELLED Task" level
                                                    techo-note-test-archive-lines)))
        (should (equal (techo-note-test-archive-read archive context) value))
        (should-not (equal (techo-note-test-archive-read archive) value))))))

(ert-deftest techo-note-test-archive-properties-are-local-text ()
  "The `ARCHIVE_*' properties are in no value, and an incoming write keeps them.
Org writes them into the archived heading's own drawer (A4): the value
is the same with them and without, and a write changes no byte of them."
  (let* ((context (techo-note-file-context techo-note-test-keywords-line))
         (bare (techo-note-test-archived-text "TODO Task"))
         (text (techo-note-test-archived-text "TODO Task" 1 techo-note-test-archive-lines))
         (value (techo-note-test-archive-read text context))
         (node (techo-note-test-node text)))
    (should (equal value (techo-note-test-archive-read bare context)))
    (should-not (string-search "ARCHIVE" (prin1-to-string value)))
    (let ((written (plist-get (techo-note-heading-inject
                               text (plist-get node :start) (plist-get node :end)
                               (techo-note-test-change value :title "Other" :body "New.\n"
                                                       :props '((status . "WONTDO")))
                               nil nil context)
                              :text)))
      (should (string-prefix-p "* CANCELLED Other\n" written))
      (should (string-search techo-note-test-archive-lines written))
      (should (string-suffix-p ":END:\nNew.\n" written)))))

(ert-deftest techo-note-test-org-s-own-archive-keeps-the-value ()
  "`org-archive-subtree' itself changes nothing of a Task's value.
Archived at the top level, under a heading and in a datetree, each read
under its source's context.  The file it goes to is the one
`techo-note-archive-files' names."
  (dolist (location '("%s_archive::" "%s_archive::* Old" "old/%s::datetree/"))
    (let* ((dir (file-name-as-directory (make-temp-file "techo-archive" t)))
           (file (concat dir "t.org"))
           (text (concat "#+TODO: TODO | DONE CANCELLED\n* Errands\n"
                         (techo-note-test-task-at 2 "Body.\n* Sub\nx\n" nil "CANCELLED Task")
                         "* Next\n"))
           (org-archive-location location) (org-archive-hook nil) (inhibit-message t))
      (unwind-protect
          (progn
            (make-directory (concat dir "old"))
            (write-region text nil file nil 'silent)
            (let ((buffer (find-file-noselect file)))
              (unwind-protect
                  (with-current-buffer buffer
                    (goto-char (point-min))
                    (search-forward "** CANCELLED")
                    (org-archive-subtree)
                    (set-buffer-modified-p nil))
                (kill-buffer buffer)))
            (let ((names (techo-note-archive-files text file location)))
              (should (equal (length names) 1))
              (should (equal (techo-note-test-archive-read
                              (with-temp-buffer (insert-file-contents (car names)) (buffer-string))
                              (techo-note-file-context text))
                             (techo-note-test-archive-read text)))))
        (dolist (buffer (buffer-list))
          (when (string-prefix-p dir (or (buffer-file-name buffer) ""))
            (with-current-buffer buffer (set-buffer-modified-p nil))
            (kill-buffer buffer)))
        (delete-directory dir t)))))

(ert-deftest techo-note-test-a-file-s-archive-files ()
  "The files Org archives a file's headings into, from its text and the setting.
The file's `#+ARCHIVE:' line, the first, stands for the setting; an
`ARCHIVE' property, a heading's or the file's, adds its own.  A
location in the file itself, by no name or its own, is none (decision
2); nor is one Org cannot read, or a line that is no setting."
  (let ((of (lambda (text &optional location)
              (techo-note-archive-files text "/d/t.org" (or location "%s_archive::")))))
    (should (equal (funcall of "* a\n") '("/d/t.org_archive")))
    (should (equal (funcall of "* a\n" "/x/all.org::* From %s") '("/x/all.org")))
    (should (equal (funcall of "* a\n" "../old/%s::datetree/") '("/old/t.org")))
    (should (equal (funcall of "#+archive: one.org::\n#+ARCHIVE: two.org::\n* a\n") '("/d/one.org")))
    (should (equal (funcall of "* a\n:PROPERTIES:\n:ARCHIVE: b.org::\n:END:\n* c\n:PROPERTIES:\n\
:archive: b.org::* C\n:END:\n#+PROPERTY: ARCHIVE p.org::\n")
                   '("/d/t.org_archive" "/d/b.org" "/d/p.org")))
    (dolist (location '("::* Old" " ::" "%s::* Old" "/d/t.org::" "no-place" "%d::" "50%::" ""))
      (should-not (funcall of "* a\n" location)))
    (should (equal (funcall of "#+begin_example\n#+ARCHIVE: one.org::\n#+end_example\n\
:ARCHIVE: two.org::\n")
                   '("/d/t.org_archive")))))

;;;; What Org's archive changes by itself (slice M3e7)

(defconst techo-note-test-archived-ids
  (mapcar (lambda (n) (format "019ae000-0000-7000-8000-0000000000e%d" n)) '(1 2 3 4))
  "The IDs of the Tasks `techo-note-test-archived-bodies' archives.")

(defconst techo-note-test-archived-text-bodies
  '("alpha\n\n* Sub                    :aa:bb:\ntext\n" "" "one\n* Two :a:\n" "last\n\n\n")
  "The bodies of those Tasks, as F holds them.")

(defun techo-note-test-archived-bodies (location)
  "Archive four Tasks of level 2 with Org to LOCATION; return their bodies there.
One after another, so each but the last is a heading Org added one
after.  `techo-note-test-archived-text-bodies' are theirs in F."
  (let* ((dir (file-name-as-directory (make-temp-file "techo-archive" t)))
         (file (concat dir "t.org")) (context '(:todo ("TODO") :done ("DONE")))
         (org-archive-location location) (org-archive-hook nil) (inhibit-message t))
    (unwind-protect
        (progn
          (write-region
           (concat "* Errands\n"
                   (cl-loop for id in techo-note-test-archived-ids
                            for body in techo-note-test-archived-text-bodies
                            concat (concat "** TODO T\n:PROPERTIES:\n:ID: " id
                                           "\n:TECHO_KIND: task\n:END:\n"
                                           (replace-regexp-in-string "^\\*" "***" body))))
           nil file nil 'silent)
          (with-current-buffer (find-file-noselect file)
            (dolist (id techo-note-test-archived-ids)
              (goto-char (point-min))
              (search-forward id)
              (org-back-to-heading t)
              (org-archive-subtree))
            (set-buffer-modified-p nil))
          (let ((text (with-temp-buffer
                        (insert-file-contents (car (techo-note-archive-files "" file location)))
                        (buffer-string))))
            (mapcar (lambda (node)
                      (plist-get (plist-get (techo-note-heading-project
                                             text (plist-get node :start) (plist-get node :end)
                                             context)
                                            :value)
                                 :body))
                    (techo-note-file-nodes text))))
      (dolist (buffer (buffer-list))
        (when (string-prefix-p dir (or (buffer-file-name buffer) ""))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory dir t))))

(ert-deftest techo-note-test-org-s-archive-edits-are-no-change ()
  "Bodies as `org-archive-subtree' leaves them are the bodies they were.
At the top level, under a heading, and in a datetree, each heading but
the last one that Org put another after.  Org did change some of them:
else this shows nothing."
  (let ((changed 0))
    (dolist (location '("%s_archive::" "%s_archive::* Old" "%s_archive::datetree/"))
      (let ((bodies (techo-note-test-archived-bodies location)))
        (should (= (length bodies) 4))
        (cl-loop for was in techo-note-test-archived-text-bodies
                 for now in bodies
                 unless (equal was now) do (cl-incf changed)
                 do (should (equal (list location now (techo-note-archive-same-body-p was now))
                                   (list location now t))))))
    (should (< 4 changed))))

(ert-deftest techo-note-test-a-person-s-edit-is-no-edit-of-org-s ()
  "Any other difference is the person's: a line, a space in it, a tag, a level.
A blank line inside the body too, and spaces in a line that is no
heading, or before a word that is no tag."
  (dolist (pair '(("a\n" "b\n") ("a\n" "a \n") ("a\n" "") ("a\nb\n" "a\n\nb\n")
                  ("* S  :a:\n" "* S  :b:\n") ("* S  :a:\n" "** S  :a:\n") ("* S :a:\n" "* S\n")
                  ("* S  T\n" "* S T\n") ("x  :a:\n" "x :a:\n") ("\na\n" "a\n")
                  ("* S :a:\n" "* S :a: \nx\n")))
    (should-not (techo-note-archive-same-body-p (car pair) (cadr pair)))
    (should-not (techo-note-archive-same-body-p (cadr pair) (car pair))))
  (dolist (pair '(("a" "a\n") ("" "\n") ("a\n" "a\n\n \n") ("* S :a:\n" "* S \t :a:\n\n")))
    (should (techo-note-archive-same-body-p (car pair) (cadr pair)))))

(ert-deftest techo-note-test-an-archive-setting-not-seen-is-named ()
  "What may name an archive file `techo-note-archive-files' does not read.
A setup file, an `:ARCHIVE+:' property, or `org-global-properties'."
  (should (equal (techo-note-archive-unseen "#+setupfile: s.org\n* a\n" nil) "#+SETUPFILE"))
  (should (equal (techo-note-archive-unseen "* a\n:PROPERTIES:\n:ARCHIVE+: b.org::\n:END:\n" nil)
                 ":ARCHIVE+:"))
  (should (equal (techo-note-archive-unseen "* a\n" '(("archive" . "b.org::")))
                 "org-global-properties"))
  (should-not (techo-note-archive-unseen "#+ARCHIVE: b.org::\n* SETUPFILE\n" '(("X" . "y")))))

(ert-deftest techo-note-test-a-keyword-of-the-archive-file-s-own-is-named ()
  "A keyword the archive file has and its source does not, read as title.
Named only while the heading reads otherwise under the two."
  (let ((source '(:todo ("TODO") :done ("DONE")))
        (own '(:todo ("TODO" "LATER") :done ("DONE"))))
    (cl-flet ((named (heading)
                (let* ((text (techo-note-test-archived-text heading))
                       (node (techo-note-test-node text)))
                  (techo-note-archive-keyword text (plist-get node :start) (plist-get node :end)
                                              source own))))
      (should (equal (named "LATER Task") "LATER"))
      (dolist (heading '("TODO Task" "TODO LATER Task" "NEXT Task" "Task LATER"))
        (should-not (named heading)))
      ;; A word both know is the title's own, whatever stands before it.
      (setq own '(:todo ("LATER") :done ("DONE")))
      (should-not (named "TODO DONE Task")))))

;;;; A heading that holds an ID and is not managed (slice M3e9)

(ert-deftest techo-note-test-a-forgotten-heading-is-managed-again-as-it-was ()
  "The TECHO_KIND line goes back where a forget took it from, byte for byte.
After the ID line, or the TECHO_ID line under it, in that line's
indentation; a heading managed already is as it is."
  (dolist (drawer '(":ID: %s\n" "  :ID: %s\n" ":ID: other\n:TECHO_ID: %s\n"))
    (let* ((id "019ae000-0000-7000-8000-00000000000a")
           (indent (if (string-prefix-p "  " drawer) "  " ""))
           (text (concat "#+title: x\n* TODO Milk\nDEADLINE: <2026-12-04 Fri>\n:PROPERTIES:\n"
                         (format drawer id) indent ":TECHO_KIND: task\n:TECHO_TAGS: [\"a\"]\n:END:\n"
                         "Two litres.\n** Sub\n* Plain\n"))
           (start (string-search "* TODO" text))
           (forgotten (plist-get (techo-note-heading-forget-text text start) :text)))
      (should-not (techo-note-file-nodes forgotten))
      (should (equal (techo-note-heading-manage-text forgotten start "task") (list :text text)))
      (should (equal (techo-note-heading-manage-text text start "task") (list :text text))))))

(ert-deftest techo-note-test-a-heading-managed-again-is-refused-beside-another ()
  "No ID, no heading, or a managed heading around it or in it: refused."
  (let ((task (lambda (stars id kind)
                (concat stars " T\n:PROPERTIES:\n:ID: " id "\n" (if kind ":TECHO_KIND: task\n" "")
                        ":END:\n"))))
    (should (equal (techo-note-heading-manage-text "* T\n:PROPERTIES:\n:X: 1\n:END:\n" 0 "task")
                   '(:refused no-id :detail nil)))
    (should (equal (techo-note-heading-manage-text "text\n* T\n" 0 "task")
                   '(:refused not-a-subtree :detail nil)))
    (should (equal (techo-note-heading-manage-text
                    (concat (funcall task "*" "a" nil) (funcall task "**" "b" t)) 0 "task")
                   '(:refused nested-managed :detail nil)))
    (let ((outer (funcall task "*" "a" t)))
      (should (equal (techo-note-heading-manage-text
                      (concat outer (funcall task "**" "b" nil)) (length outer) "task")
                     '(:refused nested-managed :detail nil))))))

(ert-deftest techo-note-test-headings-are-listed-by-the-id-their-drawer-holds ()
  "Each heading whose own drawer has an ID or a TECHO_ID, managed or not.
The node's ID is the TECHO_ID; an ID in a drawer Org does not read as
the heading's, or in its text, is none."
  (let ((text (concat ":PROPERTIES:\n:ID: file\n:END:\n* A\n:PROPERTIES:\n:id: a\n:END:\n** B\n"
                      ":PROPERTIES:\n:ID: b\n:TECHO_ID: n\n:ARCHIVE_FILE: ~/f.org\n:TECHO_KIND: task\n:END:\n"
                      "* C\ntext\n:PROPERTIES:\n:ID: c\n:END:\n* D\n:PROPERTIES:\n:ID: d\n")))
    (should (equal (mapcar (lambda (h) (list (plist-get h :id) (plist-get h :org-id)
                                             (plist-get h :kind) (plist-get h :archive-file)
                                             (substring text (plist-get h :start)
                                                        (+ 4 (plist-get h :start)))))
                           (techo-note-id-headings text))
                   '(("a" "a" nil nil "* A\n") ("n" "b" "task" "~/f.org" "** B"))))
    (should (equal (mapcar (lambda (h) (plist-get h :end)) (techo-note-id-headings text))
                   (list (string-search "* C\n" text) (string-search "* C\n" text))))
    ;; The one around a position: the innermost.
    (dolist (case '(("* A" "a") ("* B" "n") (":TECHO_KIND" "n") ("* C" nil) (":ID: file" nil)))
      (should (equal (list (car case)
                           (plist-get (techo-note-id-heading-at
                                       text (string-search (car case) text))
                                      :id))
                     case)))))

(ert-deftest techo-note-test-property-lines-naming-an-id-are-counted ()
  "Each `ID' or `TECHO_ID' line of the ID, in any case; no other mention."
  (should (= 3 (techo-note-id-count ":ID: a\n  :techo_id: A\n:ID: ab\n[[id:a]]\n:X_ID: a\n:id: a \n"
                                    "a")))
  (should (= 0 (techo-note-id-count "" "a"))))

;;;; The lines the metadata write puts in (M4a2)

(defun techo-note-test-lines-note (&optional tags type rest)
  "Return a Note's text: a comment, its drawer with TAGS and TYPE lines, REST."
  (concat "# a comment\n  :properties:\n  :id: 019ae000-0000-7000-8000-000000000001\n"
          "  :TECHO_KIND: note\n" (or tags "") "  :CUSTOM:   kept  as it is\n" (or type "")
          "  :END:\n" (or rest "#+title: Shopping\n:LOGBOOK:\n- a\n:END:\n* apples\n no end")))

(defun techo-note-test-lines-heading (&optional kind lines rest)
  "Return a heading of KIND, a Task by default: LINES in its drawer, REST."
  (concat "** " (if (equal kind "contact") "Maya\n" "TODO Milk\nDEADLINE: <2026-12-01 Tue>\n")
          ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000001\n:TECHO_KIND: "
          (or kind "task") "\n" (or lines "") ":X: y\n:END:\n" (or rest "")))

(ert-deftest techo-note-test-the-lines-a-node-holds-are-read-from-its-text ()
  "Its tags line, its type line and a Contact's block, each when it is there.
A line there with nothing in it is held; one in another drawer is not."
  (let ((tags "  :TECHO_TAGS: []\n") (type "  :techo_content_type:\n"))
    (should (equal (techo-note-held-lines (techo-note-test-lines-note) 'file) nil))
    (should (equal (techo-note-held-lines (techo-note-test-lines-note tags) 'file) '(:tags)))
    (should (equal (techo-note-held-lines (techo-note-test-lines-note nil type) 'file)
                   '(:content-type)))
    (should (equal (techo-note-held-lines
                    (techo-note-test-lines-note nil nil (concat "* a\n:PROPERTIES:\n" tags ":END:\n"))
                    'file)
                   nil)))
  (should (equal (techo-note-held-lines (techo-note-test-lines-heading nil ":TECHO_TAGS:\n") 'heading)
                 '(:tags)))
  (should (equal (techo-note-held-lines (techo-note-test-lines-heading "contact") 'heading) nil))
  (should (equal (techo-note-held-lines (techo-note-test-lines-heading
                                         "contact" nil ":LOGBOOK:\n- a\n:END:\n:TECHO_CONTACT:\n{}\n:END:\n")
                                        'heading)
                 '(:props)))
  (should (equal (techo-note-held-lines "no drawer\n" 'file) nil)))

(ert-deftest techo-note-test-a-metadata-write-changes-its-lines-alone ()
  "Each line asked for is put in or replaced; every other byte stays.
A line there keeps its place, its indentation and its key's spelling; a
new one goes last in the drawer.  No final newline is added."
  (let ((value '(:tags ["日本" "work"] :content-type "text/org")))
    (cl-flet ((written (text lines) (plist-get (techo-note-with-lines text 'file lines value) :text)))
      (should (equal (written (techo-note-test-lines-note "  :techo_tags:   [\"Work\", \"日本\"] \n") '(:tags))
                     (techo-note-test-lines-note "  :techo_tags: [\"日本\",\"work\"]\n")))
      (should (equal (written (techo-note-test-lines-note) '(:tags :content-type))
                     (techo-note-test-lines-note
                      nil "  :TECHO_TAGS: [\"日本\",\"work\"]\n  :TECHO_CONTENT_TYPE: text/org\n")))
      ;; Asked for one, the other missing stays missing.
      (should (equal (written (techo-note-test-lines-note) '(:content-type))
                     (techo-note-test-lines-note nil "  :TECHO_CONTENT_TYPE: text/org\n"))))
    (should (equal (techo-note-with-lines (techo-note-test-lines-heading) 'heading '(:tags) value)
                   (list :text (string-replace ":X: y\n" ":X: y\n:TECHO_TAGS: [\"日本\",\"work\"]\n"
                                               (techo-note-test-lines-heading)))))))

(ert-deftest techo-note-test-a-contact-s-block-goes-back-where-enrolment-puts-it ()
  "After the local text at the log position, before the body, every byte kept.
A heading that ends at its drawer with no newline gets one, for the
block to begin a line."
  (let ((block ":TECHO_CONTACT:\n{\"name\":\"Maya\"}\n:END:\n") (log ":LOGBOOK:\n- a\n:END:\n")
        (value '(:props ((name . "Maya")))))
    (cl-flet ((written (rest)
                (plist-get (techo-note-with-lines (techo-note-test-lines-heading "contact" nil rest)
                                                  'heading '(:props) value)
                           :text)))
      (should (equal (written "Prose, no end")
                     (techo-note-test-lines-heading "contact" nil (concat block "Prose, no end"))))
      (should (equal (written (concat log "Prose.\n"))
                     (techo-note-test-lines-heading "contact" nil (concat log block "Prose.\n"))))
      (let ((bare (string-trim-right (techo-note-test-lines-heading "contact"))))
        (should (equal (plist-get (techo-note-with-lines bare 'heading '(:props) value) :text)
                       (concat bare "\n" block)))))))

(ert-deftest techo-note-test-a-metadata-write-that-reads-otherwise-is-refused ()
  "Nothing is given back unless the lines asked for, and they alone, read as asked.
A type line over an Org body that is no block of that type, a block
already there, a text with no drawer."
  (cl-flet ((refused (text shape lines value)
              (let ((new (techo-note-with-lines text shape lines value)))
                (and (not (plist-get new :text)) (plist-get new :refused)))))
    (should (eq (refused (techo-note-test-lines-note) 'file '(:content-type)
                         '(:content-type "text/markdown"))
                'foreign-body-malformed))
    (should (eq (refused (techo-note-test-lines-note) 'file '(:tags) '(:tags ["a\nb" 3]))
                'tags-invalid))
    (should (eq (refused "plain\n" 'file '(:tags) '(:tags ["a"])) 'not-managed))
    ;; A fault in what puts the block back: the body would change with it.
    (cl-letf (((symbol-function 'techo-note--with-block)
               (lambda (text &rest _) (concat text ":TECHO_CONTACT:\n{}\n:END:\nmore\n"))))
      (should (eq (refused (techo-note-test-lines-heading "contact") 'heading '(:props) '(:props nil))
                  'unrepresentable))))
  ;; A block whose type line was taken out reads as that type again.
  (let ((block "#+title: S\n#+begin_src markdown\n,* a\n#+end_src\n"))
    (should (equal (techo-note-with-lines (techo-note-test-lines-note nil nil block) 'file
                                          '(:content-type) '(:content-type "text/markdown"))
                   (list :text (techo-note-test-lines-note
                                nil "  :TECHO_CONTENT_TYPE: text/markdown\n" block))))))

(ert-deftest techo-note-test-a-diff-holds-both-texts-byte-for-byte ()
  "The lines not new are the old text, those not old the new one; shared ones same.
A last line with no newline, an empty side, and an edit past the diff's
bound, whose common ends are still the same, among them."
  (let* ((many (lambda (word) (mapconcat (lambda (i) (format "%s %d\n" word i))
                                         (number-sequence 0 techo-note-anchor-max-distance) "")))
         (far (list (concat "head\n" (funcall many "a") "tail\n")
                    (concat "head\n" (funcall many "b") "tail\n"))))
    (pcase-dolist (`(,old ,new ,same)
                   `(("a\nb\nc\n" "a\nB\nc\n" ("a\n" "c\n"))
                     ("a\nb" "a\nb\n" ("a\n"))
                     ("" "a\n" nil) ("a\n" "" nil) ("" "" nil)
                     ("x\na\nb\n" "a\nb\nx\n" ("a\n" "b\n"))
                     (,@far ("head\n" "tail\n"))))
      (let ((lines (techo-note-diff old new)))
        (cl-flet ((side (but) (cl-loop for (which . line) in lines
                                       unless (eq which but) concat line)))
          (should (equal (list (side 'new) (side 'old)
                               (cl-loop for (which . line) in lines
                                        when (eq which 'same) collect line))
                         (list old new same))))))))

(ert-deftest techo-note-test-a-short-diff-keeps-lines-beside-a-change ()
  "Runs of the same are cut to the lines beside a change, the rest counted.
One line is never cut for a count."
  (let ((same (lambda (n) (make-list n '(same . "s\n")))) (change '((old . "a\n") (new . "b\n"))))
    (should (equal (techo-note-diff-short (append (funcall same 5) change (funcall same 6) change
                                                  (funcall same 3))
                                          2)
                   (append '((skip . 3)) (funcall same 2) change (funcall same 2) '((skip . 2))
                           (funcall same 2) change (funcall same 3))))
    (should (equal (techo-note-diff-short (funcall same 4) 2) '((skip . 4))))))

(provide 'techo-note-test)

;;; techo-note-test.el ends here
