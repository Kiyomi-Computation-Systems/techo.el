;;; techo-note.el --- A Techo Note as an Org file -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; One Note file, read into a node value and written back.  Slice 0k's
;; port of the parts of two prototypes it needs:
;;
;; - The Org contract, `.plans/body-contract.el' (design
;;   `.plans/body-contract.md'), for a file node only: a Note, and
;;   since slice M3b2 a Project or a Journal, which have no props:
;;   `techo-note-project' reads a Note's text into a value and
;;   `techo-note-inject' writes a value into a Note's text.  A refusal
;;   is (:refused RULE :detail DETAIL), RULE named as the contract
;;   names it.  What the slice cannot write back without the parts it
;;   left in the prototype is refused as `outside-slice': a title
;;   keyword after body text, links, an enrolled Org ID and a body
;;   that is not Org.  A parent is read and written since slice M3b3.
;;   Local-only text, a LOGBOOK, a clock, a logged note, and C2's
;;   other log drawer and clocktable, is in no value since slice
;;   M3c1, and stays in place through every write by its anchors
;;   (`techo-note--rebody').
;; - The local boundary, `.plans/local-boundary.el' (design
;;   `.plans/local-boundary.md'): the file's bytes read raw and decoded
;;   as strict UTF-8 (`techo-note-read'), and the worker's write
;;   (`techo-note-write'): a temporary file, fsync, a re-check of the
;;   target, rename, a directory sync, and no hook.  What blocks that
;;   write (`techo-note-blocked', slice M1c2).  A buffer visiting the
;;   file takes the text first, in a change group, then the file is
;;   written and the buffer marked saved from the write's receipt
;;   (`techo-note-replace-and-write', slice M2b1).
;;
;; Each function says which prototype function it came from.  One has
;; none: a newer auto-save file (`techo-note-newer-auto-save', product
;; choice J10, which the prototype did not build).

;;; Code:

(require 'cl-lib)
(require 'org)
;; `org-clock-into-drawer' is org-clock's: loaded here, the person's
;; value is set before a drawer's name is read (M3c1's second review).
(require 'org-clock)
(require 'org-element)
(require 'seq)
(require 'subr-x)
(require 'time-date)

;;;; The contract's lines

(defconst techo-note--heading-start-re "\\`\\*+ "
  "A heading line, as `org-outline-regexp' reads one.")

(defconst techo-note--properties-re "\\`[ \t]*:PROPERTIES:[ \t]*\\'"
  "The first line of a property drawer.")

(defconst techo-note--end-re "\\`[ \t]*:END:[ \t]*\\'"
  "The last line of a drawer.")

(defconst techo-note--title-re "\\`[ \t]*#\\+title:\\(.*\\)\\'"
  "A title keyword, matched without regard to case.")

(defconst techo-note--comment-re "\\`[ \t]*#\\(?: .*\\)?\\'"
  "A comment line.  Comments, and no blank line, may come before the drawer.")

(defconst techo-note--property-re
  "\\`\\([ \t]*\\):\\(\\S-+\\):\\(?:\\(\\)\\|[ \t]+\\(.*?\\)\\)[ \t]*\\'"
  "A property line, as `org-property-re' reads one.")

(defconst techo-note--v7-re
  "\\`[0-9a-f]\\{8\\}-[0-9a-f]\\{4\\}-7[0-9a-f]\\{3\\}-[89ab][0-9a-f]\\{3\\}-[0-9a-f]\\{12\\}\\'"
  "A version 7 UUID with the RFC 9562 variant, in lower case.")

(defconst techo-note--managed-keys
  '("ID" "TECHO_ID" "TECHO_KIND" "TECHO_TAGS" "TECHO_PARENT" "TECHO_RELATED"
    "TECHO_BLOCKS" "TECHO_AT" "TECHO_CONTENT_TYPE" "TECHO_DEADLINE"
    "TECHO_SCHEDULED")
  "Property keys the contract owns.  Any other key is local text.")

(defconst techo-note--inline-level 15
  "The heading level at which Org reads an inline task.")

(defconst techo-note--planning-re
  "\\`[ \t]*\\(?:CLOSED\\|DEADLINE\\|SCHEDULED\\):"
  "A planning line, as Org's parser finds one: in any case.")

(defconst techo-note--note-headings
  '("CLOSING NOTE %t" "State %-12s from %-12S %t" "Note taken on %t"
    "Rescheduled from %S on %t" "Not scheduled, was %S on %t"
    "New deadline from %S on %t" "Removed deadline, was %S on %t"
    "Refiled on %t")
  "The headings of the notes Org logs by default, `org-log-note-headings''s.
Org 9.7's, but for a clock-out note's, which has none.  A note under
one of them is local-only text whatever the person's own headings
are (C2, slice M3c1).")

(defun techo-note--refuse (rule &optional detail)
  "Stop with the named RULE, and DETAIL if any."
  (throw 'techo-note-refused (list :refused rule :detail detail)))

(defun techo-note--match (regexp string &optional fold)
  "Match REGEXP against STRING; ignore case only when FOLD."
  (let ((case-fold-search fold))
    (string-match regexp string)))

(defun techo-note--lines (text)
  "Split TEXT into lines, each with its newline; the last may lack one.
From `techo-body--lines'."
  (let ((start 0) (end (length text)) lines)
    (while (< start end)
      (let ((newline (string-search "\n" text start)))
        (push (substring text start (if newline (1+ newline) end)) lines)
        (setq start (if newline (1+ newline) end))))
    (nreverse lines)))

(defun techo-note--bare (line)
  "Return LINE without its newline."
  (string-remove-suffix "\n" line))

(defun techo-note--heading-level (line)
  "Return the level of LINE when it is a heading, else nil.
From `techo-body--heading-level'."
  (when (techo-note--match techo-note--heading-start-re (techo-note--bare line))
    (1- (match-end 0))))

(defun techo-note-v7-p (id)
  "Return non-nil when ID is a version 7 UUID as Techo takes one.
From `techo-body-v7-p'."
  (and (stringp id) (techo-note--match techo-note--v7-re id) t))

(defun techo-note--normal-body (body)
  "Return BODY ending in a newline, unless it is empty."
  (if (or (equal body "") (string-suffix-p "\n" body)) body (concat body "\n")))

(defun techo-note--normal-title (title)
  "Return TITLE without spaces or tabs at either end."
  (string-trim title "[ \t]+" "[ \t]+"))

(defun techo-note-normal (value)
  "Return the VALUE of a file node as the projection gives it back.
The title loses spaces and tabs at its ends and the body ends in a
newline.  From `techo-body-normal': a Note owns only the prop `at', a
Project and a Journal none (slice M3b2)."
  (let ((copy (copy-sequence value)))
    (plist-put copy :title (techo-note--normal-title (plist-get value :title)))
    (plist-put copy :body (techo-note--normal-body (plist-get value :body)))
    (when (plist-member value :props)
      (plist-put copy :props (and (not (member (plist-get value :kind) '("project" "journal")))
                                  (assq 'at (plist-get value :props))
                                  (list (assq 'at (plist-get value :props))))))
    copy))

(defun techo-note--when-p (when)
  "Return non-nil when WHEN is a When: a date, a local time or a moment.
From `techo-body-when-form'."
  (and
   (stringp when)
   (techo-note--match
    (concat
     "\\`\\([0-9]\\{4\\}\\)-\\([0-9]\\{2\\}\\)-\\([0-9]\\{2\\}\\)"
     "\\(?:T\\([0-9]\\{2\\}\\):\\([0-9]\\{2\\}\\)\\(?::\\([0-9]\\{2\\}\\)Z\\)?\\)?\\'")
    when)
   (let ((year (string-to-number (match-string 1 when)))
         (month (string-to-number (match-string 2 when)))
         (day (string-to-number (match-string 3 when)))
         (hour (match-string 4 when)) (minute (match-string 5 when))
         (second (match-string 6 when)))
     (and (<= 1 month 12) (<= 1 day (date-days-in-month year month))
          (or (null hour)
              (and (<= (string-to-number hour) 23)
                   (<= (string-to-number minute) 59)
                   (or (null second)
                       (<= (string-to-number second) 59))))))))

;;;; The drawer

(defun techo-note--drawer-end (lines)
  "Return the index of the drawer end in LINES, which start at a drawer.
From `techo-body--drawer-end'."
  (cl-loop for line in (cdr lines) for index from 1
           when (techo-note--match techo-note--end-re (techo-note--bare line) t)
           return index))

(defun techo-note--drawer-parse (lines)
  "Read LINES, a whole property drawer, into (:begin :entries :end).
Refuse a line Org would not take in a property drawer, and a key the
contract owns given twice or continued with +.  From
`techo-body--drawer-parse'."
  (let (entries)
    (dolist (line (butlast (cdr lines)))
      (let ((bare (techo-note--bare line)))
        (unless (techo-note--match techo-note--property-re bare)
          (techo-note--refuse 'drawer-invalid bare))
        (let* ((key (match-string 2
                                  bare))
               (base (upcase (string-remove-suffix "+"
                                                   key))))
          (when (and (member base techo-note--managed-keys)
                     (or (string-suffix-p "+" key)
                         (cl-find base entries
                                  :key (lambda (e) (plist-get e :key))
                                  :test #'equal)))
            (techo-note--refuse 'property-invalid key))
          (push (list :line line :key (upcase key) :spelled key
                      :indent (match-string 1 bare)
                      :value (or (match-string 4 bare) ""))
                entries))))
    (list :begin (car lines) :entries (nreverse entries)
          :end (car (last lines)))))

(defun techo-note--drawer-get (drawer key)
  "Return the value of property KEY in DRAWER, or nil when it is absent."
  (plist-get (cl-find key (plist-get drawer :entries)
                      :key (lambda (e) (plist-get e :key))
                      :test #'equal)
             :value))

(defun techo-note--drawer-set (drawer key value)
  "Return DRAWER with property KEY set to the string VALUE.
VALUE nil removes the property.  A line whose value is already VALUE is
kept as it is; a new property goes last.  From `techo-body--drawer-set'."
  (let* ((entries (plist-get drawer :entries))
         (entry (cl-find key entries :key (lambda (e) (plist-get e :key))
                         :test #'equal))
         ;; A new property takes the drawer's own indentation.
         (indent (progn (string-match "\\`[ \t]*" (plist-get drawer :begin))
                        (match-string 0 (plist-get drawer :begin))))
         (fresh (lambda (indent spelled)
                  (list :line (concat indent ":" spelled ":"
                                      (if (equal value "") ""
                                        (concat " " value)) "\n")
                        :key key :spelled spelled :indent indent
                        :value value))))
    (list :begin (plist-get drawer :begin)
          :entries (cond ((and entry (null value)) (remq entry entries))
                         ((null value) entries)
                         ((not entry)
                          (append entries (list (funcall fresh indent key))))
                         ((equal (plist-get entry :value) value) entries)
                         (t (mapcar (lambda (e)
                                      (if (eq e entry)
                                          (funcall fresh (plist-get e :indent)
                                                   (plist-get e :spelled))
                                        e))
                                    entries)))
          :end (plist-get drawer :end))))

(defun techo-note--drawer-render (drawer)
  "Return DRAWER as text."
  (concat (plist-get drawer :begin)
          (mapconcat (lambda (e) (plist-get e :line))
                     (plist-get drawer :entries) "")
          (plist-get drawer :end)))

;;;; What Org reads

(defun techo-note--local-drawers (drawer)
  "Return the names, in upper case, of the drawers Org logs or clocks into.
In a Note whose own property drawer is DRAWER.  LOGBOOK; the drawer
`org-log-into-drawer' names, when it names one, and the one DRAWER's
LOG_INTO_DRAWER property names, \"t\" being LOGBOOK and \"nil\" none,
as Org's function `org-log-into-drawer' reads it (C2, slice M3c1); the
drawer `org-clock-into-drawer' names, when a string, and the one
DRAWER's CLOCK_INTO_DRAWER names, \"t\" and \"nil\" being none of its
own and digits a count, as Org's function `org-clock-into-drawer'
reads it (M3c1's review).  Org clocks into the log drawer, or LOGBOOK,
for any other value.  The settings' default values, never a buffer's
own: what the projection reads is the same in every buffer.  No
property is inherited, nor read from below the Note's drawer: only the
node's own text names them.  Org finds a drawer by its name in any
case."
  (let ((log (default-value 'org-log-into-drawer))
        (clock (default-value 'org-clock-into-drawer))
        (own-log (techo-note--drawer-get drawer "LOG_INTO_DRAWER"))
        (own-clock (techo-note--drawer-get drawer "CLOCK_INTO_DRAWER"))
        (named (lambda (name) (and (stringp name) (string-match-p "[^ \t]" name) name))))
    (delete-dups
     (mapcar #'upcase
             (delq nil (list "LOGBOOK"
                             (funcall named log)
                             (and (not (member own-log '("t" "nil"))) (funcall named own-log))
                             (funcall named clock)
                             (and (not (member own-clock '("t" "nil")))
                                  (not (string-match-p "\\`[0-9]+\\'" (or own-clock "")))
                                  (funcall named own-clock))))))))

(defun techo-note--spaced-re (text)
  "Return a regexp for TEXT, any run of spaces in it matching any run of them."
  (replace-regexp-in-string " +" " +" (regexp-quote text) t t))

(defun techo-note--note-heading-re (heading)
  "Return a regexp for the start of a note's first line Org logs under HEADING.
HEADING is an `org-log-note-headings' format; the regexp matches after
the item's bullet.  Each escape matches what `org-store-log-note'
writes for it: a time stamp for %t, %d, %T and %D, a state or a date
quoted, or nothing, for %s and %S, and any text for %u and %U.  The
rest is itself, a run of spaces any run of them, as Org's
`org-skip-over-state-notes' reads a state note's."
  (let ((start 0) (parts nil))
    (while (string-match "%-?[0-9.]*\\([a-zA-Z]\\)" heading start)
      (let ((from (match-beginning 0)) (to (match-end 0))
            (escape (match-string 1 heading)))
        (push (techo-note--spaced-re (substring heading start from)) parts)
        (push (pcase escape
                ((or "t" "d") org-ts-regexp-inactive)
                ((or "T" "D") org-ts-regexp)
                ((or "s" "S") "\\(?:\"[^\"\n]*\"\\)?")
                ((or "u" "U") ".*?")
                (_ (regexp-quote (substring heading from to))))
              parts)
        (setq start to)))
    (push (techo-note--spaced-re (substring heading start)) parts)
    (apply #'concat (nreverse parts))))

(defun techo-note--note-re ()
  "Return the regexp the first line of a note Org logs matches.
A list item under one of Org's own headings, `techo-note--note-headings',
or the person's, the default value of `org-log-note-headings' (C2,
slice M3c1).  Any blanks after the bullet: Org writes two where
`org-list-two-spaces-after-bullet-regexp' says so.  A heading with no
text, a clock-out note's by default, starts no line of its own, so it
is none."
  (concat "\\`[ \t]*-[ \t]+\\(?:"
          (mapconcat #'techo-note--note-heading-re
                     (delete-dups
                      (seq-filter (lambda (heading)
                                    (and (stringp heading) (not (string-empty-p heading))))
                                  (append techo-note--note-headings
                                          (mapcar #'cdr-safe
                                                  (default-value 'org-log-note-headings)))))
                     "\\|")
          "\\)"))

(defun techo-note--org-read (text drawers)
  "Return a vector: what Org takes each line of TEXT, a Note file, for.
A line is nil, `local' or `title' (a title keyword).  Local text is a
clock, a drawer Org logs or clocks into, one of DRAWERS, upper case
\(`techo-note--local-drawers'), a clocktable dynamic block, or a logged
note at a heading's log position (`techo-note--note-re').  Refuse a
managed heading inside the Note.  From `techo-body--org-read', for a
file and no Contact block; C2's log drawers, clocktable and note
headings are slice M3c1's."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let
        ((tree (org-element-parse-buffer 'element))
         (roles (make-vector (max 1 (length (techo-note--lines text))) nil))
         (note-re (techo-note--note-re)))
      (cl-labels ((line (pos) (1- (line-number-at-pos pos)))
                  (last (element)
                    (save-excursion
                      (goto-char (org-element-property :end element))
                      (skip-chars-backward " \t\n")
                      (line (point))))
                  (mark (element role)
                    (cl-loop for i from
                             (line (org-element-property :begin element)) to
                             (last element)
                             do (aset roles i role)))
                  (name (element)
                    (upcase (or (org-element-property :drawer-name element)
                                ""))))
        (org-element-map tree '(clock drawer dynamic-block)
                         (lambda (element)
                           (when (pcase (org-element-type element)
                                   ('clock t)
                                   ('drawer (member (name element) drawers))
                                   ;; Org updates a block of its own name alone.
                                   (_ (equal (org-element-property :block-name element)
                                             "clocktable")))
                             (mark element 'local))))
        (org-element-map tree 'keyword
                         (lambda (element)
                           (when (equal (org-element-property :key element)
                                        "TITLE") (mark element 'title))))
        (org-element-map
         tree 'headline
         (lambda (headline)
           (let*
               ((section (car (org-element-contents headline)))
                (children (and (eq (org-element-type section)
                                   'section)
                               (org-element-contents section)))
                (open t))
             (dolist (child children)
               (when (eq (org-element-type child)
                         'property-drawer)
                 (org-element-map child 'node-property
                                  (lambda (property)
                                    (when
                                        (equal
                                         (upcase
                                          (org-element-property
                                           :key property))
                                         "TECHO_KIND")
                                      (techo-note--refuse
                                       'nested-managed
                                       (org-element-property
                                        :raw-value headline)))))))
             ;; The log position: after the planning line and the
             ;; property drawer, log drawers, clocks and logged notes.
             (dolist (child children)
               (when open
                 (pcase (org-element-type child)
                   ((or 'planning 'property-drawer 'clock) nil)
                   ('drawer (unless (member (name child) drawers)
                              (setq open nil)))
                   ('plain-list
                    (dolist (item (org-element-contents child))
                      (if (and open (techo-note--match
                                     note-re
                                     (buffer-substring-no-properties
                                      (org-element-property
                                       :begin item)
                                      (save-excursion
                                        (goto-char
                                         (org-element-property
                                          :begin item))
                                        (line-end-position)))))
                          (mark item 'local)
                        (setq open nil))))
                   (_ (setq open nil)))))))))
      roles)))

(defun techo-note--classify (text skip drawer)
  "Sort the lines of TEXT after its first SKIP lines into elements.
Each is (TYPE . LINE), TYPE being `body', `local' or `title' as Org
reads the whole TEXT, DRAWER the Note's own property drawer, which
may name its log and clock drawers (`techo-note--local-drawers').  From
`techo-body--classify', for a file."
  (let ((roles (techo-note--org-read text (techo-note--local-drawers drawer)))
        (index skip) out)
    (dolist (line (nthcdr skip (techo-note--lines text)))
      (when (and (techo-note--match techo-note--heading-start-re
                                    (techo-note--bare line))
                 (>= (1- (match-end 0)) techo-note--inline-level))
        (techo-note--refuse 'heading-too-deep (techo-note--bare line)))
      (push (cons (or (aref roles index) 'body) line) out)
      (setq index (1+ index)))
    (nreverse out)))

(defun techo-note--parse (text)
  "Parse TEXT, a Note file: its comment head, drawer and elements.
From `techo-body--parse-file' and `techo-body--kind'."
  (let ((lines (techo-note--lines text)) head)
    (while (and lines
                (techo-note--match techo-note--comment-re
                                   (techo-note--bare (car lines))))
      (push (car lines) head)
      (setq lines (cdr lines)))
    (unless (and lines
                 (techo-note--match techo-note--properties-re
                                    (techo-note--bare (car lines)) t))
      (techo-note--refuse 'not-managed))
    (let* ((end (or (techo-note--drawer-end lines)
                    (techo-note--refuse 'drawer-invalid)))
           (drawer (techo-note--drawer-parse (seq-take lines (1+ end))))
           (kind (techo-note--drawer-get drawer "TECHO_KIND")))
      ;; A Note, a Project or a Journal is a file; a Task or a Contact is
      ;; a heading in a shared file, never a file of its own (slice M3b2).
      (cond ((null kind) (techo-note--refuse 'not-managed))
            ((not (member kind '("note" "project" "journal" "task" "contact")))
             (techo-note--refuse 'kind-unknown kind))
            ((member kind
                     '("task" "contact")) (techo-note--refuse 'kind-misplaced
                     kind)))
      ;; `reverse', not `nreverse': the head is counted just below.
      (list :head (reverse head) :drawer drawer
            :elements (techo-note--classify text (+ (length head) end 1) drawer)))))

(defun techo-note--render (doc)
  "Return the Note DOC as text."
  (concat (apply #'concat (plist-get doc :head))
          (techo-note--drawer-render (plist-get doc :drawer))
          (mapconcat #'cdr (plist-get doc :elements) "")))

(defun techo-note--body-lines (elements)
  "Return the body lines among ELEMENTS, as they are in the file.
From `techo-body--body-lines'."
  (cl-loop for element in elements when (eq (car element) 'body) collect (cdr element)))

(defun techo-note--tags (value)
  "Read the TECHO_TAGS property VALUE: :keep when absent, [] when empty.
From `techo-body--tags' and `techo-org-tags-decode'."
  (cond ((null value) :keep)
        ((equal value "") [])
        (t (let ((tags (condition-case nil (json-parse-string value)
                         (json-error nil))))
             (if (and (vectorp tags) (cl-every #'stringp tags)
                      (<= (length tags) 50)
                      (cl-every (lambda (s) (<= (length s) 256)) tags))
                 tags
               (techo-note--refuse 'tags-invalid value))))))

(defun techo-note--content-type (value)
  "Read the content type property VALUE: :keep when absent or empty.
From `techo-body--content-type'."
  (cond ((or (null value) (equal value "")) :keep)
        ((and (techo-note--match "\\`[ -~]\\{1,255\\}\\'" value)
              (string-search "/" value)) value)
        (t (techo-note--refuse 'content-type-invalid value))))

(defun techo-note--source-block-p (lines)
  "Return non-nil when LINES are exactly one source block.
From `techo-body--block-length' and `techo-body--source-block'."
  (and lines
       (techo-note--match "\\`[ \t]*#\\+begin_src\\(?:[ \t].*\\)?\\'"
                          (techo-note--bare (car lines)) t)
       (cl-loop for line in (cdr lines) for count from 2
                for text = (techo-note--bare line)
                when (techo-note--match techo-note--heading-start-re text)
                return nil
                when (techo-note--match "\\`[ \t]*#\\+end_src[ \t]*\\'" text t)
                return (= count (length lines)))))

(defun techo-note--parent-id (value)
  "Return the node ID VALUE, a TECHO_PARENT line's, names; nil for none.
An `id:' link to a node ID, with a description or none, or a bare one:
the contract with no index.  The description is display only.  An ID
in upper case, or in both, names the node its lower case does (the
guide, \"Nodes\"), and is returned in lower case, as Techo answers
one (slice M3b3b); the prototype `techo-body--parent' refuses it."
  (let* ((raw (if (techo-note--match
                   "\\`\\[\\[id:\\([^]\n]+\\)\\]\\(?:\\[[^]\n]*\\]\\)?\\]\\'" value)
                  (match-string 1 value)
                value))
         ;; ASCII hex digits and hyphens only, so `downcase' changes
         ;; nothing but A to F.
         (id (if (techo-note--match "\\`[-0-9A-Fa-f]+\\'" raw) (downcase raw) raw)))
    (and (techo-note-v7-p id) id)))

(defun techo-note--parent-line (id title)
  "Return the TECHO_PARENT value naming node ID, with TITLE as its description.
`[[id:ID][TITLE]]'; `[[id:ID]]' when TITLE is nil, empty, or holds a
`]' or a line break, which an Org link's description cannot."
  (if (and title (not (equal title "")) (not (string-match-p "[]\n]" title)))
      (concat "[[id:" id "][" title "]]")
    (concat "[[id:" id "]]")))

(defun techo-note--links-p (value)
  "Return non-nil when VALUE is a JSON array of node IDs.
From `techo-body--json-ids'."
  (let ((ids (condition-case nil (json-parse-string value) (json-error nil))))
    (and (vectorp ids) (cl-every #'techo-note-v7-p ids))))

(defun techo-note--value (doc)
  "Return the value of the file node in DOC, or refuse.
A Note, a Project or a Journal, of the kind its drawer says.  From
`techo-body--value', for a file, checking in its order.  A Note's
props are its TECHO_AT; a Project and a Journal have none, so their
TECHO_AT is never read: a local property (slice M3b2).  Then the
slice's own limits: no `TECHO_ID', links, body that is not Org, or
title keyword after body text.  TECHO_PARENT is `:parent', last, the
node ID it names, when it names one (slice M3b3).  Local-only text is
in no value, and no limit since slice M3c1: it stays in the file
\(`techo-note--rebody')."
  (let* ((drawer (plist-get doc :drawer))
         (elements (plist-get doc :elements))
         (get (lambda (key) (techo-note--drawer-get drawer key)))
         (kind (funcall get "TECHO_KIND"))
         (org-id (or (funcall get "ID") (techo-note--refuse 'no-id)))
         (id (or (funcall get "TECHO_ID") org-id))
         (titles (cl-loop for e in elements when (eq (car e) 'title) collect
                          (cdr e)))
         (lines (techo-note--body-lines elements))
         (type (techo-note--content-type (funcall get "TECHO_CONTENT_TYPE")))
         (at (and (equal kind "note") (funcall get "TECHO_AT"))))
    (unless (techo-note-v7-p id) (techo-note--refuse 'id-not-v7 id))
    (when (cdr titles) (techo-note--refuse 'title-twice))
    (unless (or (member type '("text/org" :keep))
                (techo-note--source-block-p lines))
      (techo-note--refuse 'foreign-body-malformed))
    (let ((parent (funcall get "TECHO_PARENT")))
      (unless (or (null parent) (equal parent "") (techo-note--parent-id parent))
        (techo-note--refuse 'parent-invalid parent)))
    (let ((tags (techo-note--tags (funcall get "TECHO_TAGS")))
          (parent (funcall get "TECHO_PARENT")))
      (dolist (key '("TECHO_RELATED" "TECHO_BLOCKS"))
        (let ((links (funcall get key)))
          (unless (or (null links) (equal links "") (techo-note--links-p links))
            (techo-note--refuse 'links-invalid links))))
      (unless (or (null at) (equal at "") (techo-note--when-p at))
        (techo-note--refuse 'when-invalid at))
      ;; The slice's own limits, after every contract rule.
      (dolist (key '("TECHO_ID" "TECHO_RELATED" "TECHO_BLOCKS"))
        (unless (member (funcall get key) '(nil "" "[]"))
          (techo-note--refuse 'outside-slice key)))
      (unless (member type '("text/org" :keep))
        (techo-note--refuse 'outside-slice "TECHO_CONTENT_TYPE"))
      (when (and titles (not (eq (car (car elements)) 'title)))
        (techo-note--refuse 'outside-slice 'title-not-first))
      (append
       (list :id id :kind kind
             ;; Org trims a keyword's value of blanks, a CR included.
             :title (if titles
                        (progn (techo-note--match techo-note--title-re
                                                  (techo-note--bare (car titles))
                                                  t)
                               (string-trim (match-string 1
                                                          (techo-note--bare
                                                           (car titles)))
                                            "[ \t\r]+" "[ \t\r]+"))
                      "")
             :body (techo-note--normal-body (apply #'concat lines))
             :content-type type
             :tags tags
             :props (and at (not (equal at "")) (list (cons 'at at))))
       ;; A parent last, and only when there is one: a value at the top
       ;; level is as it was before slice M3b3.
       (and parent (not (equal parent ""))
            (list :parent (techo-note--parent-id parent)))))))

(defun techo-note-project (text)
  "Read TEXT, a file node's, into a value: a Note's, a Project's or a Journal's.
Return (:value VALUE), or (:refused RULE :detail DETAIL).  VALUE is a
plist of :id :kind :title :body :content-type :tags :props.  :kind is
the drawer's, \"note\", \"project\" or \"journal\"; a Task or a Contact
is a heading, never a file (`kind-misplaced').  :tags is :keep when
the file has no TECHO_TAGS, and :content-type :keep when it has no
TECHO_CONTENT_TYPE.  :props is a Note's TECHO_AT, and nil for a
Project or a Journal, which have none.  :parent, last, is the node ID
TECHO_PARENT names; a value at the top level has none (slice M3b3).
From `techo-body-project'."
  (catch 'techo-note-refused
    (list :value (techo-note--value (techo-note--parse text)))))

(defun techo-note-local-text-p (text)
  "Return non-nil when there is local-only text in TEXT, a file node's.
A LOGBOOK, a clock, a logged note, a drawer Org logs or clocks into,
or a clocktable, as the projection reads them (`techo-note--org-read');
nil for a text that is no file node.  Slice M3c1's review: a write
refused for reading back otherwise may have that text in its way."
  (eq (catch 'techo-note-refused
        (and (assq 'local (plist-get (techo-note--parse text) :elements)) 'local))
      'local))

;;;; Writing a value into the text

(defun techo-note--apply (doc value &optional parent-title)
  "Return DOC changed to hold the Note VALUE.
A parent other than DOC's is written as a link with PARENT-TITLE, the
parent's title, as its description (`techo-note--parent-line'); the
same parent keeps its line, whatever its description (slice M3b3).
Its `:expected' is each run of local text as `techo-note--rebody'
says, nil when DOC has none, or `:same' when the body did not change.
From `techo-body--apply', for a Note whose title, if any, comes first."
  (let* ((now (techo-note--value doc)) (drawer (plist-get doc :drawer))
         (elements (plist-get doc :elements)) (expected :same))
    (unless (and (equal (plist-get now :id) (plist-get value :id))
                 (equal (plist-get now :kind) (plist-get value :kind)))
      (techo-note--refuse 'identity-mismatch))
    ;; The title, first, as the prototype puts a title with no anchor.
    (unless (equal (plist-get now :title) (plist-get value :title))
      (let ((line (concat "#+title:" (if (equal (plist-get value :title) "") ""
                                       (concat " " (plist-get value :title)))
                          "\n"))
            (old (assq 'title elements)))
        (setq elements (if old
                           (progn (techo-note--match "\\`[ \t]*#\\+title:"
                                                     (cdr old) t)
                                  (cons (cons 'title
                                              (concat (match-string 0 (cdr old))
                                                      (substring line 8)))
                                        (cdr elements)))
                         (cons (cons 'title line) elements)))))
    ;; The properties the contract owns, in the prototype's order.
    (let ((tags (plist-get value :tags)))
      (unless (or (eq tags :keep) (equal tags (plist-get now :tags)))
        (setq drawer (techo-note--drawer-set drawer "TECHO_TAGS"
                                             (decode-coding-string
                                              (json-serialize tags) 'utf-8)))))
    (let ((parent (plist-get value :parent)))
      (unless (equal parent (plist-get now :parent))
        (setq drawer (techo-note--drawer-set drawer "TECHO_PARENT"
                                             (and parent
                                                  (techo-note--parent-line parent parent-title))))))
    (unless (equal (plist-get value :props) (plist-get now :props))
      (setq drawer
            (techo-note--drawer-set drawer "TECHO_AT"
                                    (alist-get 'at (plist-get value :props)))))
    (let ((type (plist-get value :content-type)))
      (unless (or (eq type :keep) (equal type (plist-get now :content-type)))
        (setq drawer
              (techo-note--drawer-set drawer "TECHO_CONTENT_TYPE" type))))
    ;; The body.  Local-only text stays where it is, each run after the
    ;; image of the line it followed (`techo-note--rebody'); with none,
    ;; the body is every line but the title.
    (let ((lines (techo-note--lines (plist-get value :body)))
          (title (assq 'title elements)))
      (unless (equal lines (techo-note--body-lines elements))
        (let* ((meta (concat (apply #'concat (plist-get doc :head))
                             (techo-note--drawer-render drawer)))
               (checked (techo-note--classify (concat meta
                                                      (apply #'concat lines))
                                              (length
                                               (techo-note--lines meta))
                                              drawer)))
          (when (assq 'local checked)
            (techo-note--refuse 'body-local-syntax (cdr (assq 'local checked))))
          (when (assq 'title checked)
            (techo-note--refuse 'body-has-title (cdr (assq 'title checked)))))
        (if (assq 'local elements)
            (let ((rebodied (techo-note--rebody elements lines)))
              (setq elements (car rebodied) expected (cdr rebodied)))
          (setq elements (append (and title (list title))
                                 (mapcar (lambda (line) (cons 'body line))
                                         lines))
                expected nil))))
    (thread-first doc (plist-put :drawer drawer)
                  (plist-put :elements elements)
                  (plist-put :expected expected))))

(defun techo-note-inject (text value &optional parent-title)
  "Write the Note VALUE into TEXT, the Note file's current text.
Return (:text NEW), or (:refused RULE :detail DETAIL).  NEW ends in a
newline and projects back to VALUE, normalised.  VALUE's parent, when
TEXT names another, goes in as `[[id:X][PARENT-TITLE]]', or `[[id:X]]'
with no PARENT-TITLE, as when X is not held here; a line naming the
same parent is kept as it is, for its description is display only
\(body-contract.md, \"The field table\", slice M3b3).

Local-only text in TEXT stays where it is (slice M3c1): each run
keeps the headings above it, byte for byte, or the write is refused,
`local-anchor-lost' (`techo-note--rebody'); anchors that need more
than `techo-note-merge-cells' cells refuse it as `unrepresentable',
the detail `:too-large'.  A body that holds local-only syntax itself
is refused, `body-local-syntax': written, it would leave the body.  A
TEXT whose last line has no newline is read as if it had one, so no
run of local text there joins the line put after it.  From
`techo-body-inject', for a Note."
  (catch 'techo-note-refused
    (cond ((string-search "\n" (plist-get value :title))
           (techo-note--refuse 'unrepresentable :title))
          ((or (string-search "\0" (plist-get value :title))
               (string-search "\0" (plist-get value :body)))
           (techo-note--refuse 'unrepresentable :nul)))
    (let* ((want (techo-note-normal value))
           (changed (techo-note--apply (techo-note--parse (techo-note--normal-body text))
                                       want parent-title))
           (new (techo-note--render changed))
           (back (catch 'techo-note-refused
                   (let ((doc (techo-note--parse new)))
                     (list :value (techo-note--value doc)
                           :runs (techo-note--runs (plist-get doc :elements)))))))
      (cond ((plist-get back :refused)
             (techo-note--refuse 'unrepresentable (plist-get back :refused)))
            ((cl-loop for (key field) on want by #'cddr
                      thereis
                      (not (or (eq field :keep)
                               (equal field
                                      (plist-get (plist-get back :value)
                                                 key)))))
             (techo-note--refuse 'unrepresentable :changed))
            ;; Each run where it was, under the images of its headings.
            ((not (or (eq (plist-get changed :expected) :same)
                      (equal (plist-get back :runs) (plist-get changed :expected))))
             (techo-note--refuse 'local-anchor-lost))
            (t (list :text (techo-note--normal-body new)))))))

(defun techo-note-enrol-text (text id &optional kind)
  "Return TEXT, a plain Org file, with a drawer for ID, of KIND.
KIND is \"note\", the default, \"project\" or \"journal\" (slice M3b2).
The drawer goes after the comment head, as `techo-body--fresh' makes
one, with the content type the contract always writes.  Refuse a text
that already starts with a drawer."
  (catch 'techo-note-refused
    (let ((lines (techo-note--lines text)) head)
      (while (and lines
                  (techo-note--match techo-note--comment-re
                                     (techo-note--bare (car lines))))
        (push (car lines) head)
        (setq lines (cdr lines)))
      (when (and lines
                 (techo-note--match techo-note--properties-re
                                    (techo-note--bare (car lines)) t))
        (techo-note--refuse 'outside-slice 'existing-drawer))
      (concat (apply #'concat (nreverse head))
              ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: " (or kind "note")
              "\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"
              (apply #'concat lines)))))

(defun techo-note-new-id (text id)
  "Return TEXT, a Note file's, with its drawer's ID made ID: (:text NEW).
Only the ID line changes: the comment head, every other line of the
drawer, the title and the body keep their bytes.  NEW projects to
TEXT's Note with ID for its ID and every other field as it was;
anything else, or a TEXT that is no Note, is (:refused RULE :detail
DETAIL).  Slice M3b1: a Note whose ID is another node's takes a new
one before it is forgotten (`techo-sync-forget')."
  (catch 'techo-note-refused
    (let* ((doc (techo-note--parse text))
           (new (techo-note--render
                 (plist-put (copy-sequence doc) :drawer
                            (techo-note--drawer-set (plist-get doc :drawer) "ID" id))))
           (was (plist-get (techo-note-project text) :value))
           (now (plist-get (techo-note-project new) :value)))
      (if (and was now (equal (plist-get now :id) id)
               (equal (plist-put (copy-sequence now) :id nil)
                      (plist-put (copy-sequence was) :id nil)))
          (list :text new)
        (techo-note--refuse 'unrepresentable :changed)))))

;;;; The line merge

(defconst techo-note-merge-cells 1000000
  "The most cells a line merge's table may hold, each side against the base.
A table has a row for each base line and a column for each line of a
side, once the lines common to both at the start and the end are
matched, plus one of each.  A merge that needs more is too large to
make (`techo-note-merge-body').  Measured on Emacs 30.2, a merge
needing two tables at the bound took 0.19 s byte-compiled, 1.4 s
interpreted, each table a vector of a million numbers.")

(defun techo-note--line-codes (vectors)
  "Return VECTORS of lines with each line replaced by a number.
Equal lines get the same number, so lines compare with `eq'."
  (let ((codes (make-hash-table :test #'equal)))
    (mapcar (lambda (lines)
              (cl-map 'vector (lambda (line)
                                (or (gethash line codes)
                                    (puthash line (hash-table-count codes) codes)))
                      lines))
            vectors)))

(defun techo-note--ends (a b)
  "Return (PREFIX . SUFFIX): how many elements A and B share at each end."
  (let ((n (length a)) (m (length b)) (pre 0) (suf 0))
    (while (and (< pre n) (< pre m) (eq (aref a pre) (aref b pre)))
      (setq pre (1+ pre)))
    (while (and (< suf (- n pre)) (< suf (- m pre))
                (eq (aref a (- n suf 1)) (aref b (- m suf 1))))
      (setq suf (1+ suf)))
    (cons pre suf)))

(defun techo-note--cells (a b)
  "Return the number of cells in the table that matches vectors A and B."
  (pcase-let ((`(,pre . ,suf) (techo-note--ends a b)))
    (* (1+ (- (length a) pre suf)) (1+ (- (length b) pre suf)))))

(defun techo-note--lcs (a b)
  "Match equal elements of A and B, vectors of numbers, keeping their order.
Return a vector holding, for each index of A, the index in B matched
to it, or nil.  Common ends are matched first; on a tie the matcher
skips A's element, so it prefers B's early lines for A's later ones.
From `techo-body--lcs', with the table in one vector."
  (pcase-let* ((n (length a)) (m (length b)) (map (make-vector n nil))
               (`(,pre . ,suf) (techo-note--ends a b))
               (rows (- n pre suf)) (cols (- m pre suf))
               (width (1+ cols))
               (table (make-vector (* (1+ rows) width) 0)))
    (dotimes (i pre) (aset map i i))
    (dotimes (k suf) (aset map (- n k 1) (- m k 1)))
    (cl-flet ((cell (i j) (aref table (+ (* i width) j))))
      (cl-loop for i from (1- rows) downto 0 do
               (cl-loop for j from (1- cols) downto 0 do
                        (aset table (+ (* i width) j)
                              (if (eq (aref a (+ pre i)) (aref b (+ pre j)))
                                  (1+ (cell (1+ i) (1+ j)))
                                (max (cell (1+ i) j) (cell i (1+ j)))))))
      (let ((i 0) (j 0))
        (while (and (< i rows) (< j cols))
          (cond ((eq (aref a (+ pre i)) (aref b (+ pre j)))
                 (aset map (+ pre i) (+ pre j))
                 (setq i (1+ i) j (1+ j)))
                ((>= (cell (1+ i) j) (cell i (1+ j))) (setq i (1+ i)))
                (t (setq j (1+ j)))))))
    map))

(defun techo-note-merge-body (base local remote)
  "Merge LOCAL and REMOTE, two edits of the body BASE, line by line.
Each is taken as it ends in a newline.  Return (:merged TEXT :hunks
HUNKS) when no two changes overlap; HUNKS lists each change taken as
\(SIDE START END), SIDE being `local', `remote' or `both' and START and
END the BASE lines it replaced.  Return (:conflict HUNKS) otherwise,
each hunk (conflict START END).  Two changes overlap unless a BASE
line that neither side changed lies between them.  Return (:too-large
CELLS) when matching a side's lines against BASE's needs more than
`techo-note-merge-cells' cells, CELLS the most either needs.  Pure.
From `techo-body-merge'."
  (pcase-let* ((lines (mapcar (lambda (body)
                                (vconcat (techo-note--lines (techo-note--normal-body body))))
                              (list base local remote)))
               (`(,o ,a ,b) (techo-note--line-codes lines))
               (cells (max (techo-note--cells o a) (techo-note--cells o b))))
    (if (> cells techo-note-merge-cells)
        (list :too-large cells)
      (let ((text (nth 0 lines)) (ma (techo-note--lcs o a)) (mb (techo-note--lcs o b))
            (n (length o)) (i 0) (ia 0) (ib 0) (done nil) out hunks conflicts)
        (while (not done)
          (let ((k (cl-loop for k from i below n when (and (aref ma k) (aref mb k)) return k)))
            (if (and k (= k i) (= (aref ma k) ia) (= (aref mb k) ib))
                (progn (push (aref text k) out)
                       (setq i (1+ i) ia (1+ ia) ib (1+ ib)))
              (let* ((oe (or k n)) (ae (if k (aref ma k) (length a)))
                     (be (if k (aref mb k) (length b)))
                     (op (append (seq-subseq o i oe) nil))
                     (ap (append (seq-subseq a ia ae) nil))
                     (bp (append (seq-subseq b ib be) nil)))
                (cond ((equal ap op)
                       (setq out (append (reverse (append (seq-subseq (nth 2 lines) ib be) nil))
                                         out))
                       (unless (equal bp op) (push (list 'remote i oe) hunks)))
                      ((equal bp op)
                       (setq out (append (reverse (append (seq-subseq (nth 1 lines) ia ae) nil))
                                         out))
                       (push (list 'local i oe) hunks))
                      ((equal ap bp)
                       (setq out (append (reverse (append (seq-subseq (nth 1 lines) ia ae) nil))
                                         out))
                       (push (list 'both i oe) hunks))
                      (t (push (list 'conflict i oe) conflicts)))
                (setq i oe ia ae ib be done (null k))))))
        (if conflicts
            (list :conflict (nreverse conflicts))
          (list :merged (apply #'concat (nreverse out)) :hunks (nreverse hunks)))))))

;;;; Local text and its anchors (slice M3c1)

(defun techo-note--chains (lines)
  "Return a vector: the heading chain of each gap 0 to N among N body LINES.
LINES is a vector.  A chain is the indices of the headings enclosing
the gap, outermost first.  From `techo-body--chains'."
  (let ((chains (make-vector (1+ (length lines)) nil)) (stack nil))
    (dotimes (index (length lines))
      (let ((level (techo-note--heading-level (aref lines index))))
        (when level
          (while (and stack (>= (caar stack) level)) (pop stack))
          (push (cons level index) stack)))
      (aset chains (1+ index) (reverse (mapcar #'cdr stack))))
    chains))

(defun techo-note--runs (elements)
  "Return the local-only text among ELEMENTS as a list of (TEXT . CHAIN).
Contiguous local lines make one TEXT; CHAIN is the indices, among the
body lines, of the headings enclosing it (`techo-note--chains').
From `techo-body--runs'."
  (let ((chains (techo-note--chains (vconcat (techo-note--body-lines elements))))
        (gap 0) (run nil) (out nil))
    (dolist (element elements)
      (if (eq (car element) 'local)
          (setq run (concat run (cdr element)))
        (when run
          (push (cons run (aref chains gap)) out)
          (setq run nil))
        (when (eq (car element) 'body) (setq gap (1+ gap)))))
    (when run (push (cons run (aref chains gap)) out))
    (nreverse out)))

(defun techo-note--meta-end (lines heading)
  "Return the index of the last line of HEADING's metadata in the vector LINES.
HEADING is a heading line's index: its planning line, then its property
drawer, as Org reads them, end there, or the heading itself does.
From `techo-body--meta-end'."
  (let ((at heading) (n (length lines)))
    (when (and (< (1+ at) n)
               (techo-note--match techo-note--planning-re
                                  (techo-note--bare (aref lines (1+ at))) t))
      (setq at (1+ at)))
    (when (and (< (1+ at) n)
               (techo-note--match techo-note--properties-re
                                  (techo-note--bare (aref lines (1+ at))) t))
      ;; Its first `:END:', every line before it a property line.
      (let ((end (cl-loop for i from (+ at 2) below n
                          for bare = (techo-note--bare (aref lines i))
                          when (techo-note--match techo-note--end-re bare t) return i
                          unless (techo-note--match techo-note--property-re bare) return nil)))
        (when end (setq at end))))
    at))

(defun techo-note--meta-of (lines)
  "Return a vector: for each index of the vector LINES, whose metadata it is.
The heading's index, or nil for a line that is no heading's metadata
\(`techo-note--meta-end').  From `techo-body--meta-of'."
  (let ((owners (make-vector (length lines) nil)))
    (dotimes (i (length lines))
      (when (techo-note--heading-level (aref lines i))
        (cl-loop for j from i to (techo-note--meta-end lines i) do (aset owners j i))))
    owners))

(defun techo-note--lcs-late (a b)
  "Match A and B, vectors of numbers, as `techo-note--lcs' does, from their ends.
Where duplicate lines leave a choice, this alignment takes the other
one.  From `techo-body--lcs-late'."
  (let ((reversed (techo-note--lcs (reverse a) (reverse b)))
        (n (length a)) (m (length b))
        (map (make-vector (length a) nil)))
    (dotimes (i n)
      (let ((j (aref reversed (- n i 1))))
        (when j (aset map i (- m j 1)))))
    map))

(defun techo-note--expected (run chains image)
  "Return the RUN (TEXT . GAP) as (TEXT . CHAIN) by the old CHAINS' IMAGE.
CHAIN is :lost when a heading that enclosed the run has no image.
From `techo-body--expected'."
  (let ((chain (mapcar image (aref chains (cdr run)))))
    (cons (car run) (if (memq nil chain) :lost chain))))

(defun techo-note--rebody (elements new)
  "Return (ELEMENTS . EXPECTED): ELEMENTS with their body lines made NEW.
A run of local text at a heading's log position goes after the image
of that heading, and after the new planning line and property drawer
that follow it there, so Org still reads them as the heading's; any
other run goes right after the image of the body line it followed; a
run before any body line, and the title, stay first.  A line's image
is its match in NEW under both `techo-note--lcs' and
`techo-note--lcs-late': with none, or two, its local text is refused,
`local-anchor-lost', never put elsewhere.  The two matches are bounded
as a merge's are: past `techo-note-merge-cells' cells the write is
refused, `unrepresentable', the detail `:too-large'.  EXPECTED lists
each old run as (TEXT . CHAIN), CHAIN the images of the headings that
enclosed it, or :lost: what `techo-note-inject' checks the written
text against.  From `techo-body--rebody'."
  (pcase-let* ((old (vconcat (techo-note--body-lines elements)))
               (lines (vconcat new))
               (`(,a ,b) (techo-note--line-codes (list old lines))))
    (when (> (techo-note--cells a b) techo-note-merge-cells)
      (techo-note--refuse 'unrepresentable :too-large))
    (let* ((early (techo-note--lcs a b)) (late (techo-note--lcs-late a b))
           (image (lambda (i)
                    (let ((j (aref early i))) (and j (eql j (aref late i)) j))))
           (owners (techo-note--meta-of old))
           (chains (techo-note--chains old))
           (gaps (make-vector (1+ (length lines)) nil))
           (gap 0) (run nil) (expected nil) (out nil))
      (dolist (element elements)
        (if (eq (car element) 'body)
            (setq gap (1+ gap))
          (let* ((before (and (> gap 0) (1- gap)))
                 (owner (and before (aref owners before)))
                 (anchor (and before (funcall image (or owner before))))
                 (to (cond ((null before) 0)
                           ((null anchor)
                            (if (eq (car element) 'local)
                                (techo-note--refuse 'local-anchor-lost (cdr element))
                              0))
                           ((and owner (eq (car element) 'local))
                            (1+ (techo-note--meta-end lines anchor)))
                           (t (1+ anchor)))))
            (push element (aref gaps to))))
        (if (eq (car element) 'local)
            (setq run (cons (concat (car run) (cdr element)) gap))
          (when run
            (push (techo-note--expected run chains image) expected)
            (setq run nil))))
      (when run (push (techo-note--expected run chains image) expected))
      (dotimes (j (1+ (length lines)))
        (setq out (append (aref gaps j) out))
        (when (< j (length lines)) (push (cons 'body (aref lines j)) out)))
      (cons (nreverse out) (nreverse expected)))))

;;;; The file's bytes

(define-error 'techo-note-error "Techo Note file")
(define-error 'techo-note-write-failed "A worker write failed"
              'techo-note-error)
(define-error 'techo-note-changed-underneath
              "The file changed after the worker read it"
              'techo-note-error)
(define-error 'techo-note-reentered "A worker write began inside another"
              'techo-note-error)
(define-error 'techo-note-not-synced
              "The file is replaced, but its directory sync failed"
              'techo-note-error)
(define-error 'techo-note-move-raced
              "The old name came to name another file during the move"
              'techo-note-error)
(define-error 'techo-note-link-refused
              "The file system gives no file a second name, as a create needs"
              'techo-note-error)
(define-error 'techo-note-buffer-refused
              "The buffer visiting the file would not take the change"
              'techo-note-error)

(defun techo-note-decode (bytes)
  "Return BYTES, a Note file's, as text: (:text TEXT), or a refusal.
A refusal is (:refused file-encoding :detail WHY): a BOM, bytes that
are not UTF-8, a NUL, CR LF line ends or bare CRs.  From
`techo-lb-decode'."
  (let ((text (decode-coding-string bytes 'utf-8-unix t)))
    (cond ((string-prefix-p (string #xfeff) text) (list :refused 'file-encoding
                                                        :detail 'bom))
          ((string-match-p (concat "[" (string #x3fff80) "-" (string #x3fffff)
                                   "]") text)
           (list :refused 'file-encoding :detail 'not-utf-8))
          ((string-search "\0" text) (list :refused 'file-encoding
                                           :detail 'nul))
          ((and (string-search "\n" text)
                (not (string-match-p "\\(?:\\`\\|[^\r]\\)\n" text)))
           (list :refused 'file-encoding :detail 'crlf))
          ((and (not (string-search "\n" text)) (string-search "\r" text))
           (list :refused 'file-encoding :detail 'cr))
          (t (list :text text)))))

(defun techo-note--attributes (file)
  "Return the attributes of the file FILE names, through a symbolic link.
From `techo-lb-attributes'."
  (let* ((non-essential t)
         (file (file-name-unquote file))
         (attributes (file-attributes file)))
    (if (stringp (file-attribute-type attributes))
        (file-attributes (file-truename file))
      attributes)))

(defun techo-note-same-version-p (a b)
  "Return non-nil when attributes A and B are one version of one file.
One inode and device, one size, one modification time.  From
`techo-lb-same-version-p'."
  (and a b
       (equal (file-attribute-file-identifier a)
              (file-attribute-file-identifier b))
       (eql (file-attribute-size a) (file-attribute-size b))
       (time-equal-p (file-attribute-modification-time a)
                     (file-attribute-modification-time b))))

(defun techo-note-read (file)
  "Return FILE's text by the contract's byte rules, and what a write needs.
\(:text TEXT :attributes ATTRIBUTES :hash HASH), or (:refused
file-encoding :detail WHY).  The bytes are read raw and decoded as
strict UTF-8, never by Emacs's coding detection; a coding cookie for
anything but UTF-8 refuses.  The attributes are taken before the bytes.
From `techo-lb-read-text'."
  (let* ((non-essential t)
         (attributes (techo-note--attributes file))
         (bytes (with-temp-buffer
                  (set-buffer-multibyte nil)
                  (insert-file-contents-literally file)
                  (buffer-string)))
         (decoded (techo-note-decode bytes)))
    (if (plist-get decoded :refused)
        decoded
      (let ((coding (with-temp-buffer
                      (insert (plist-get decoded :text))
                      (goto-char (point-min))
                      (let ((inhibit-message t) (message-log-max nil))
                        (car (find-auto-coding file (buffer-size)))))))
        (if (and coding
                 (not (and (memq (coding-system-type coding) '(utf-8 undecided))
                           (not (coding-system-get coding :bom))
                           (let ((eol (coding-system-eol-type coding)))
                             (or (vectorp eol) (eq eol 0))))))
            (list :refused 'file-encoding :detail 'coding-cookie)
          (list :text (plist-get decoded :text) :attributes attributes
                :hash (secure-hash 'sha256 bytes)))))))

(defun techo-note-blocked (file)
  "Return why the worker may not replace FILE, or nil.
Judged on FILE's truename, in this order: `file-hard-linked', another
name would keep the old text (J3); `file-owner', the rename would give
the file to this user; `file-unwritable', the person cannot write it
either (J7); `directory-unwritable', the rename makes a file in its
directory.  From `techo-in-blocked'."
  (let* ((non-essential t)
         (real (file-truename (file-name-unquote file)))
         (attributes (file-attributes real 'integer)))
    (cond ((null attributes) nil)
          ((> (file-attribute-link-number attributes) 1) 'file-hard-linked)
          ((not (eql (file-attribute-user-id attributes) (user-uid))) 'file-owner)
          ((not (file-writable-p real)) 'file-unwritable)
          ((not (file-writable-p (file-name-directory real)))
           'directory-unwritable))))

(defun techo-note-newer-auto-save (file)
  "Return FILE's auto-save file when it is newer than FILE, or nil.
Named as Emacs names it for a buffer visiting FILE, so
`auto-save-file-name-transforms' holds.  Such a file is unsaved work
a crash left (J10).  No prototype function: new in slice M1c2."
  (let* ((non-essential t)
         (file (expand-file-name file))
         (auto-save (with-temp-buffer
                      (let ((buffer-file-name file))
                        (make-auto-save-file-name)))))
    (and (file-newer-than-file-p auto-save file) auto-save)))

(defvar techo-note-sync-function #'techo-note--sync
  "The function that makes a list of files and directories durable.")

(defun techo-note--sync (paths)
  "Flush each of PATHS, files or directories, to stable storage.
Elisp can fsync only a file it writes; a directory goes through
coreutils' `sync'.  From `techo-lb--sync'."
  (let ((status (apply #'call-process "sync" nil nil nil paths)))
    (unless (eq status 0)
      (signal 'techo-note-write-failed (list 'sync paths status)))))

(defvar techo-note--writing nil
  "The file a worker write is replacing, while it does.")

(defun techo-note-write (file text &optional expected)
  "Replace FILE's contents with TEXT exactly, as UTF-8 with Unix line ends.
The text goes to a temporary dot file beside FILE's truename, written
with fsync on, then is renamed over it with FILE's mode bits, and the
directory is synced.  No hook runs, no lock file is made, no final
newline is added.  EXPECTED, when given, is the file's attributes when
it was read: another version just before the rename abandons the write
with `techo-note-changed-underneath'.  Return the receipt
\(:attributes ATTRIBUTES :hash HASH).  From `techo-lb-write-file'.
A directory sync that fails after the rename signals
`techo-note-not-synced' with (FILE RECEIPT PROBLEM): the file holds
TEXT, but its durability is not confirmed."
  (when techo-note--writing
    (signal 'techo-note-reentered (list techo-note--writing file)))
  (let* ((non-essential t)
         (techo-note--writing file)
         (real (file-truename (file-name-unquote file)))
         (dir (file-name-directory real))
         (attributes (file-attributes real))
         (temp nil))
    (when (and attributes (> (file-attribute-link-number attributes) 1))
      (signal 'techo-note-write-failed (list 'hard-linked file)))
    (unwind-protect
        (let (receipt)
          (setq temp (make-temp-file (expand-file-name ".techo-write-" dir)))
          (let ((coding-system-for-write 'utf-8-unix)
                (write-region-inhibit-fsync nil)
                (write-region-annotate-functions nil)
                (write-region-post-annotation-function nil)
                (create-lockfiles nil))
            (write-region text nil temp nil 'silent))
          (set-file-modes temp
                          (if attributes (file-modes real)
                            (logand #o666 (default-file-modes))))
          (setq receipt (list :attributes (file-attributes temp)
                              :hash (secure-hash 'sha256
                                                 (encode-coding-string
                                                  text
                                                  'utf-8-unix))))
          (when (and expected
                     (not (techo-note-same-version-p expected
                                                     (file-attributes real))))
            (signal 'techo-note-changed-underneath (list file)))
          (rename-file temp real t)
          (setq temp nil)
          (condition-case problem
              (funcall techo-note-sync-function (list dir))
            (error (signal 'techo-note-not-synced (list file receipt problem))))
          receipt)
      (when (and temp (file-exists-p temp))
        (delete-file temp)))))

(defun techo-note--one-file-p (a b)
  "Return non-nil when A and B name one file: one inode on one device."
  (let ((x (file-attributes a)) (y (file-attributes b)))
    (and x y (equal (file-attribute-file-identifier x) (file-attribute-file-identifier y)))))

(defun techo-note-move (from to)
  "Give the file FROM the name TO, never over a file there; sync the directory.
FROM and TO are truenames in one directory: a Note and its local
trash beside it (slice M2d1).  The file gets its new name first, as a
second hard link (`add-name-to-file'), which fails if anything is at
TO, a dangling link too, so a file another program makes there
meanwhile is never replaced; then FROM's name goes.  `rename-file'
refuses atomically only where the file system takes `renameat2' with
RENAME_NOREPLACE: where it does not (NFS, FUSE), Emacs 30 checks TO,
then renames, and a file made between the two is replaced.  The file
keeps its inode, its bytes and its mode.  Right before the old name
goes, both names must still be the one file (one inode on one
device): if another program put a file at FROM meanwhile, both names
stay and `techo-note-move-raced' is signalled, for the move's recovery
to hold.  A kill between the two steps leaves both names on the one
file, which the move's recovery finishes.  A file system with no hard
links refuses the move with a `file-error', and nothing changes.  A
move begun inside a worker's write signals `techo-note-reentered', as
a write inside a move does.  A directory sync that fails after the move signals
`techo-note-not-synced' with (FROM TO PROBLEM): the file has its new
name, but that is not confirmed durable.  No hook runs."
  (when techo-note--writing
    ;; A move begun inside a worker's write, or inside another move.
    (signal 'techo-note-reentered (list techo-note--writing from)))
  (let ((non-essential t) (techo-note--writing from))
    (add-name-to-file from to nil)
    ;; Never the name of a file another program put at FROM meanwhile.
    (unless (techo-note--one-file-p from to)
      (signal 'techo-note-move-raced (list from to)))
    (delete-file from)
    (condition-case problem
        (funcall techo-note-sync-function (list (file-name-directory to)))
      (error (signal 'techo-note-not-synced (list from to problem))))))

(defun techo-note-create (file text)
  "Make FILE hold TEXT exactly, as UTF-8 with Unix line ends, never over a file.
For a restore of a Note's file deleted here (slice M2d2).  The text goes
to a temporary dot file beside FILE, written with fsync on and with the
mode a new file gets; then that file gets FILE as a second name
\(`add-name-to-file'), which fails with `file-already-exists' if anything
is at FILE, a dangling link too, so a file another program makes there
meanwhile is never replaced; then the temporary name goes, and the
directory is synced.  A file system that refuses the second name for
any other cause signals `techo-note-link-refused' with (FILE PROBLEM),
and nothing is made.  `techo-note-write' renames over whatever is at
its target, through a link too.  No hook runs, no lock file is made.
Return the receipt (:attributes ATTRIBUTES :hash HASH).  A kill between
the second name and the temporary name's removal leaves a
`.techo-write-' name on the file, which the next session removes.  A
create begun inside a worker's write or move
signals `techo-note-reentered'.  A directory sync that fails after the
file is made signals `techo-note-not-synced' with (FILE RECEIPT
PROBLEM): FILE holds TEXT, but that is not confirmed durable."
  (when techo-note--writing
    ;; A create begun inside a worker's write or move, or another create.
    (signal 'techo-note-reentered (list techo-note--writing file)))
  (let* ((non-essential t)
         (techo-note--writing file)
         (path (expand-file-name (file-name-unquote file)))
         (temp nil))
    (unwind-protect
        (let ((receipt nil))
          (setq temp (make-temp-file (expand-file-name ".techo-write-"
                                                       (file-name-directory path))))
          (let ((coding-system-for-write 'utf-8-unix) (write-region-inhibit-fsync nil)
                (write-region-annotate-functions nil)
                (write-region-post-annotation-function nil) (create-lockfiles nil))
            (write-region text nil temp nil 'silent))
          (set-file-modes temp (logand #o666 (default-file-modes)))
          (setq receipt (list :attributes (file-attributes temp)
                              :hash (secure-hash 'sha256 (encode-coding-string text 'utf-8-unix))))
          ;; The one step that makes FILE: it never replaces what is there.
          ;; Any other refusal of a second name is the file system's.
          (condition-case problem
              (add-name-to-file temp path nil)
            (file-already-exists (signal (car problem) (cdr problem)))
            (file-error (signal 'techo-note-link-refused (list path problem))))
          (delete-file temp)
          (setq temp nil)
          (condition-case problem
              (funcall techo-note-sync-function (list (file-name-directory path)))
            (error (signal 'techo-note-not-synced (list path receipt problem))))
          receipt)
      (when (and temp (file-exists-p temp))
        (delete-file temp)))))

(defun techo-note-buffers (file)
  "Return every live buffer visiting FILE under any name.
By truename, through a symbolic link, or by inode, through a hard link.
The inode is the one the buffer's file name holds now, not the one the
buffer recorded: a buffer outlives a deleted file, whose number a new
file may get.  A remote buffer is never looked at.  After
`techo-lb-buffers'."
  (let* ((non-essential t)
         (truename (file-truename (file-name-unquote file)))
         (attributes (techo-note--attributes file))
         (identity (and attributes
                        (file-attribute-file-identifier attributes))))
    (cl-remove-if-not
     (lambda (buffer)
       (let ((name (buffer-file-name buffer)))
         (and name
              (not (file-remote-p name))
              (or (equal (file-truename (file-name-unquote name)) truename)
                  (and identity
                       (equal (file-attribute-file-identifier
                               (techo-note--attributes name))
                              identity))))))
     (buffer-list))))

(defconst techo-note-refresh-max-secs 0.5
  "The longest, in seconds, a buffer's refresh compares its text with the new.
`replace-region-contents''s MAX-SECS, for `techo-note-replace-and-write'.
Only the middle where the texts differ is compared
\(`techo-note--middle'), and within this limit only what differs in it
is replaced, so the view stays.  Measured (M2c3): one character changed
in a Note of 200 KB to 1 MB, ASCII or Japanese, takes under 0.02 s;
one line in ten changed stays within it in ASCII to 1 MB (0.9 s, the
limit's checks being uneven), but goes past it in Japanese from
200 KB.  Past it that middle is replaced outright: changing every line
of a large Note so takes about half a second, not minutes.")

(defun techo-note--view (buffer)
  "Return where the person is in BUFFER, the current buffer, as positions.
\(POINT MARK WINDOWS), WINDOWS each (WINDOW POINT START) for a window
showing BUFFER."
  (list (point) (mark t)
        (mapcar (lambda (window) (list window (window-point window) (window-start window)))
                (get-buffer-window-list buffer nil t))))

(defun techo-note--keep-view (view &optional old-end new-end)
  "Put back VIEW, as `techo-note--view' gave it, in the current buffer.
With OLD-END, the text up to OLD-END was just replaced outright by
text that ends at NEW-END: a position from OLD-END on moves with its
text, and any other stays, at the buffer's end where the text is now
shorter.  Without OLD-END, the text is as it was, and each position
goes back as it was."
  (cl-flet ((at (position)
              (if (and old-end position (>= position old-end))
                  (+ position (- new-end old-end))
                position)))
    (goto-char (at (nth 0 view)))
    (set-marker (mark-marker) (at (nth 1 view)))
    (dolist (window (nth 2 view))
      (set-window-point (nth 0 window) (at (nth 1 window)))
      (set-window-start (nth 0 window) (at (nth 2 window)) t))))

(defun techo-note--middle (old new)
  "Return (START OLD-END NEW-END): where the texts OLD and NEW differ.
START is the length of their common start, OLD-END and NEW-END where
the middle ends in each, before their common end, which never reaches
into the common start.  Characters, counted from 0.  The common end is
compared on the texts reversed: `compare-strings' runs in C."
  (let* ((head (compare-strings old nil nil new nil nil))
         (start (if (eq head t) (length old) (1- (abs head))))
         (room (- (min (length old) (length new)) start))
         (tail (compare-strings (reverse old) 0 room (reverse new) 0 room))
         (end (if (eq tail t) room (1- (abs tail)))))
    (list start (- (length old) end) (- (length new) end))))

(defun techo-note--replace (text view)
  "Make the current buffer, widened, hold TEXT; return non-nil if outright.
Only the middle where its text and TEXT differ (`techo-note--middle')
goes to `replace-region-contents', within `techo-note-refresh-max-secs':
the common start and end are never compared, so a small change of a
large Note stays within it.  Past it that middle is replaced outright,
and VIEW, as `techo-note--view' gave it, put back around it
\(`techo-note--keep-view').  Text the buffer holds already changes
nothing."
  (let* ((old (buffer-substring-no-properties (point-min) (point-max)))
         (middle (techo-note--middle old text))
         (start (+ (point-min) (nth 0 middle)))
         (old-end (+ (point-min) (nth 1 middle)))
         (new-end (+ (point-min) (nth 2 middle))))
    (and (not (and (= start old-end) (= start new-end)))
         (not (replace-region-contents
               start old-end (lambda () (substring text (nth 0 middle) (nth 2 middle)))
               techo-note-refresh-max-secs))
         (progn (techo-note--keep-view view old-end new-end) t))))

(defun techo-note-replace-and-write (buffer file text &optional expected before)
  "Write TEXT to FILE by the worker's write; BUFFER, visiting FILE, takes it first.
EXPECTED is passed to `techo-note-write', and BEFORE, when given, is
called just before the file is written.  BUFFER nil: only the write.
Return the write's receipt.

BUFFER is unmodified and holds the text FILE holds; the caller has
checked.  Its text changes first, in an open change group: only the
middle where it differs from TEXT, through `replace-region-contents'
\(`techo-note--replace'), so point, the mark, narrowing and folding
outside the changed text stay.  A middle it cannot compare within
`techo-note-refresh-max-secs' is replaced outright instead: point,
the mark and the point and start of each window showing BUFFER keep
their positions (`techo-note--keep-view'), but narrowing, Org's folds
and every other marker inside that middle are lost.  When the change
is then cancelled, those positions go back as they were.  The disk
then still matches the buffer,
so Emacs asks nothing, and no lock file is taken.  A buffer that will
not take the change (read-only text, an Org source block being edited
in its own buffer, a change hook that fails), or whose text is then not
TEXT, signals `techo-note-buffer-refused' with (FILE CAUSE): the change
is cancelled and nothing is written.  Only then is the file written.
A failure before the rename cancels the change too, and signals.  Once
the file holds TEXT the change is accepted, and BUFFER marked saved
from the receipt: the modification time and file number of the
worker's own file, taken before its rename, never a stat after, which
could be another program's file, so Emacs asks before the person's next
save goes over that (S1); its coding UTF-8 with Unix line ends, the
bytes written; its saved size its size, so auto-saving goes on.  The
change is no undo step: the undo list is emptied, so `undo' cannot put
the old text back as a local edit, nor undo the person's earlier, saved
edits (J1).  A directory sync that fails after the rename
\(`techo-note-not-synced') keeps the change, marks BUFFER saved from
the receipt the signal carries, and signals.  BEFORE, the change and
the write follow each other with nothing between them that reads
input, runs a timer or takes process output.  From
`techo-lb-replace-and-write'."
  (if (null buffer)
      (progn (when before (funcall before))
             (techo-note-write file text expected))
    (with-current-buffer buffer
      (let ((group (prepare-change-group)) (undo buffer-undo-list)
            ;; No undo data is truncated while the group is open.
            (undo-outer-limit nil) (undo-limit most-positive-fixnum)
            (undo-strong-limit most-positive-fixnum)
            (view (techo-note--view buffer)) (outright nil)
            (taken nil) (receipt nil) (unsynced nil))
        (unwind-protect
            (progn
              (activate-change-group group)
              (condition-case cause
                  (save-restriction
                    (widen)
                    (let ((create-lockfiles nil))
                      (setq outright (techo-note--replace text view)))
                    (unless (equal (buffer-substring-no-properties (point-min) (point-max))
                                   text)
                      (error "Its text after the change is not the text to write")))
                (error (signal 'techo-note-buffer-refused (list file cause))))
              (when before (funcall before))
              (setq receipt (condition-case problem
                                (techo-note-write file text expected)
                              (techo-note-not-synced
                               (setq unsynced problem)
                               (nth 2 problem))))
              (setq taken t))
          (if taken
              (accept-change-group group)
            (cancel-change-group group)
            ;; The text is back, but not where the person was in it.
            (when outright (techo-note--keep-view view))))
        (let ((attributes (plist-get receipt :attributes)))
          (set-visited-file-modtime (file-attribute-modification-time attributes))
          (setq buffer-file-number (file-attribute-file-identifier attributes)))
        (setq buffer-file-coding-system 'utf-8-unix)
        (setq buffer-saved-size (buffer-size))
        (set-buffer-modified-p nil)
        (unless (eq undo t) (setq buffer-undo-list nil))
        (when unsynced (signal (car unsynced) (cdr unsynced)))
        receipt))))

(provide 'techo-note)

;;; techo-note.el ends here
