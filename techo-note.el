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
;;   keyword after body text and an enrolled Org ID, but, since slice
;;   M3e1, the pair a re-key index names (`techo-note--rekeyed-p'),
;;   which a re-key writes (`techo-note-rekey-text') and its recovery
;;   finishes (`techo-note-rekey-recover').  The index is a config's
;;   `:index': the projections take it, and since slice M3e2 the
;;   writes, the new IDs and the read-only spans too, which the shell
;;   passes for a re-keyed node's file.  Since slice M4b1 an enrolment
;;   that asks for it takes a file's or a heading's own Org ID and adds
;;   `TECHO_ID' (`techo-note--drawer-identity'), and a projection under
;;   `:any-pair' reads the pair.  The shell enrols so since slice M4b2,
;;   and puts such a node's pair in its `:index'.  A parent is read
;;   and written since slice M3b3.  Since slice M3d3 the three link
;;   properties are read into the value as sets of node IDs
;;   (`techo-note--links'), and never written.  Since slice M3d1 a body
;;   that is not Org (`techo-note-org-type-p', the guide's reading
;;   rule) is one source block, escaped, and a save that edits it, or
;;   its content type, is refused (`techo-note-save-refusal').
;;   Local-only text, a LOGBOOK, a clock, a logged note, and C2's
;;   other log drawer and clocktable, is in no value since slice
;;   M3c1, and stays in place through every write by its anchors
;;   (`techo-note--rebody').  Since slice M3c2 a Task is a heading in
;;   a Task file, its node the heading's subtree: the file's managed
;;   headings (`techo-note-file-nodes'), read by the file's own TODO
;;   keywords and drawer settings (`techo-note-file-context'), each
;;   projected and written
;;   on its own (`techo-note-heading-project', `techo-note-heading-inject')
;;   and put back with every byte outside it kept (`techo-note-splice').
;;   Since slice M3d7 a Contact is a heading too, its props the JSON
;;   its `:TECHO_CONTACT:' block holds (`techo-note--contact').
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
(require 'org-src)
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
  '("ID" "TECHO_ID" "TECHO_KIND" "TECHO_TAGS" "TECHO_PARENT" "TECHO_MENTIONS"
    "TECHO_RELATED" "TECHO_BLOCKS" "TECHO_AT" "TECHO_CONTENT_TYPE" "TECHO_DEADLINE"
    "TECHO_SCHEDULED")
  "Property keys the contract owns.  Any other key is local text.
TECHO_MENTIONS since slice M3d3: before, it was the person's own.")

(defconst techo-note--link-properties
  '((:mentions . "TECHO_MENTIONS") (:related . "TECHO_RELATED") (:blocks . "TECHO_BLOCKS"))
  "The link properties, each (KEY . PROPERTY): KEY names its set in a value.
The person's lists of the nodes this one links to, by type
\(body-contract.md, \"Links and the parent\"): no content, so no
replace carries one, and the projection reads them while an injection
never writes them (A3, slice M3d3).")

(defconst techo-note--inline-level 15
  "The heading level at which Org reads an inline task.")

(defconst techo-note--planning-re
  "\\`[ \t]*\\(?:CLOSED\\|DEADLINE\\|SCHEDULED\\):"
  "A planning line, as Org's parser finds one: in any case.")

(defconst techo-note--context-line-re
  "^[ \t]*#\\+\\(?:TODO\\|SEQ_TODO\\|TYP_TODO\\|PROPERTY\\):"
  "A keyword line that may set how a file's every node reads, in any case.
Its TODO keywords, or a property every entry inherits.")

(defconst techo-note--timestamp-re
  (concat "\\`<\\([0-9]\\{4\\}\\)-\\([0-9]\\{2\\}\\)-\\([0-9]\\{2\\}\\)"
          "\\(?: +[^]+0-9>\r\n -]+\\)?"
          "\\(?: +\\([0-9]\\{1,2\\}\\):\\([0-9]\\{2\\}\\)\\(-[0-9]\\{1,2\\}:[0-9]\\{2\\}\\)?\\)?"
          "\\(\\(?: +[.+-]+[0-9]+[hdwmy]\\(?:/[0-9]+[hdwmy]\\)?\\)*\\)>\\'")
  "An active timestamp the contract reads: date, day, time, end, cookies.
From `techo-body--timestamp-re'.")

(defconst techo-note--day-names ["Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat"]
  "Day names written into a new timestamp.  Org reads any.")

(defcustom techo-wontdo-keywords '("CANCELLED")
  "The done keywords that show a Task as won't-do, Techo's WONTDO.
Any other done keyword shows DONE, and any other keyword, or none,
TODO (body-contract.md, \"Task status\").  The first of them that is a
done keyword of a Task's file is written for a Task marked won't-do on
another device."
  :type '(repeat string)
  :group 'techo)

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
  "Return the VALUE of a node as the projection gives it back.
The title loses spaces and tabs at its ends and the body ends in a
newline.  From `techo-body-normal': a Note owns only the prop `at', a
Project and a Journal none (slice M3b2).  A Task owns `status',
`deadline' and `scheduled', in that order (slice M3c2); with no
`status' it is TODO, as the guide's \"A Task\" makes one, for Techo
keeps no member that only repeats a default (\"Props, by kind\").  A
Contact's props are its block's, all of them, as they are, :keep too
\(slice M3d7, `techo-body--owned')."
  (let ((copy (copy-sequence value)) (props (plist-get value :props)))
    (plist-put copy :title (techo-note--normal-title (plist-get value :title)))
    (plist-put copy :body (techo-note--normal-body (plist-get value :body)))
    (when (plist-member value :props)
      (plist-put copy :props
                 (pcase (plist-get value :kind)
                   ((or "project" "journal") nil)
                   ("contact" props)
                   ("task" (cons (cons 'status (or (alist-get 'status props) "TODO"))
                                 (cl-loop for key in '(deadline scheduled)
                                          when (alist-get key props) collect (assq key props))))
                   (_ (and (assq 'at props) (list (assq 'at props)))))))
    copy))

(defun techo-note--when-form (when)
  "Return the form of the When WHEN: `date', `local' or `moment'.
Nil when WHEN is none of the three.  From `techo-body-when-form'."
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
                       (<= (string-to-number second) 59))))
          (cond ((null hour) 'date) ((null second) 'local) (t 'moment))))))

(defun techo-note--when-p (when)
  "Return non-nil when WHEN is a When: a date, a local time or a moment."
  (and (techo-note--when-form when) t))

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

(defun techo-note--drawer-names (log clock)
  "Return the drawers a LOG_INTO_DRAWER LOG and a CLOCK_INTO_DRAWER CLOCK name.
Each is a property's value, or nil.  As Org's functions
`org-log-into-drawer' and `org-clock-into-drawer' read them: \"t\" is
LOGBOOK, or the log drawer, and \"nil\" none, so neither names a drawer
of its own; a clock's digits are a count, no name.  Any other value,
not blank, is a drawer's name.  Unchanged in case."
  (let ((named (lambda (name) (and (stringp name) (string-match-p "[^ \t]" name) name))))
    (delq nil (list (and (not (member log '("t" "nil"))) (funcall named log))
                    (and (not (member clock '("t" "nil")))
                         (not (string-match-p "\\`[0-9]+\\'" (or clock "")))
                         (funcall named clock))))))

(defun techo-note--local-drawers (drawer &optional context)
  "Return the names, in upper case, of the drawers Org logs or clocks into.
In a node whose own property drawer is DRAWER, in a file whose context
is CONTEXT (`techo-note-file-context').  LOGBOOK; the drawer
`org-log-into-drawer' names, when it names one, and the one DRAWER's
LOG_INTO_DRAWER property names, \"t\" being LOGBOOK and \"nil\" none,
as Org's function `org-log-into-drawer' reads it (C2, slice M3c1); the
drawer `org-clock-into-drawer' names, when a string, and the one
DRAWER's CLOCK_INTO_DRAWER names, \"t\" and \"nil\" being none of its
own and digits a count, as Org's function `org-clock-into-drawer'
reads it (M3c1's review).  Org clocks into the log drawer, or LOGBOOK,
for any other value.  Then the drawers the file's own settings name,
CONTEXT's `:drawers': its #+PROPERTY: lines and its file-level
property drawer, which Org's every entry inherits (slice M3c2).  The
settings' default values, never a buffer's own: what the projection
reads is the same in every buffer.  A property on a heading above the
node is not read: only the node's own text and its file's name them.
Org finds a drawer by its name in any case."
  (let ((log (default-value 'org-log-into-drawer))
        (clock (default-value 'org-clock-into-drawer))
        (named (lambda (name) (and (stringp name) (string-match-p "[^ \t]" name) name))))
    (delete-dups
     (mapcar #'upcase
             (delq nil (append (list "LOGBOOK" (funcall named log) (funcall named clock))
                               (techo-note--drawer-names
                                (techo-note--drawer-get drawer "LOG_INTO_DRAWER")
                                (techo-note--drawer-get drawer "CLOCK_INTO_DRAWER"))
                               (plist-get context :drawers)))))))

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

(defun techo-note--org-read (text drawers &optional own contact)
  "Return a vector: what Org takes each line of TEXT, a node's, for.
A line is nil, `local', `title' (a title keyword) or `contact' (the
Contact block).  Local text is a
clock, a drawer Org logs or clocks into, one of DRAWERS, upper case
\(`techo-note--local-drawers'), a clocktable dynamic block, or a logged
note at a heading's log position (`techo-note--note-re').  Refuse a
managed heading inside the node.  OWN non-nil: TEXT is a heading's
subtree, its first line the node's own heading, whose drawer is the
node's (slice M3c2).  CONTACT non-nil too: the node is a Contact, and
the first drawer named TECHO_CONTACT, in any case, at its own
heading's log position is its block (slice M3d7); one later, or past
other text, is no block.  From `techo-body--org-read'; C2's log
drawers, clocktable and note headings are slice M3c1's."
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
                (open t)
                (block (and own contact (eql (org-element-property :begin headline) 1))))
             (dolist (child (and (not (and own (eql (org-element-property :begin headline) 1)))
                                 children))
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
             ;; property drawer, log drawers, clocks and logged notes,
             ;; and a Contact's block among them.
             (dolist (child children)
               (when open
                 (pcase (org-element-type child)
                   ((or 'planning 'property-drawer 'clock) nil)
                   ('drawer (cond ((member (name child) drawers) nil)
                                  ((and block (equal (name child) "TECHO_CONTACT"))
                                   (mark child 'contact)
                                   (setq block nil))
                                  (t (setq open nil))))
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

(defun techo-note--classify (text skip drawer &optional level context contact)
  "Sort the lines of TEXT after its first SKIP lines into elements.
Each is (TYPE . LINE), TYPE being `body', `local', `title' or `contact'
as Org reads the whole TEXT, DRAWER the node's own property drawer, which
may name its log and clock drawers, and CONTEXT its file's, whose
settings may too (`techo-note--local-drawers').  LEVEL is the stars of
the node's own heading when TEXT is its subtree (slice M3c2), nil for
a file: a heading with no more stars is `not-a-subtree'.  A heading as
deep as an inline task is `heading-too-deep'.  CONTACT non-nil: the
node is a Contact, its block's lines each a `contact' element, in
order (slice M3d7).  From `techo-body--classify', which makes the
block one element."
  (let ((roles (techo-note--org-read text (techo-note--local-drawers drawer context) level
                                     contact))
        (index skip) out)
    (dolist (line (nthcdr skip (techo-note--lines text)))
      (let ((stars (techo-note--heading-level line)))
        (cond ((null stars))
              ((<= stars (or level 0))
               (techo-note--refuse 'not-a-subtree (techo-note--bare line)))
              ((>= stars techo-note--inline-level)
               (techo-note--refuse 'heading-too-deep (techo-note--bare line)))))
      (push (cons (or (aref roles index) 'body) line) out)
      (setq index (1+ index)))
    (nreverse out)))

(defun techo-note--parse (text)
  "Parse TEXT, a Note file: its comment head, drawer and elements.
Its own #+PROPERTY: lines name local drawers too, as Org reads them
\(`techo-note-file-context', slice M3c2); `:context' holds them.  From
`techo-body--parse-file' and `techo-body--kind'."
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
      (let ((context (techo-note-file-context text)))
        (list :head (reverse head) :drawer drawer :context context
              :elements (techo-note--classify text (+ (length head) end 1) drawer nil
                                              context))))))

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

(defconst techo-note--source-languages
  '(("text/markdown" . "markdown") ("text/plain" . "text") ("text/html" . "html")
    ("application/json" . "json"))
  "The source block language shown for a content type that is not Org.
Keyed by the type's part before any `;', in lower case; any other type
is shown as `text'.  From `techo-body--source-languages'.")

(defun techo-note--bare-type (type)
  "Return the content TYPE's part before any `;', without spaces at its ends."
  (string-trim (substring type 0 (string-search ";" type)) " +" " +"))

(defun techo-note-org-type-p (type)
  "Return non-nil when the content TYPE, a string, is Org.
The guide's reading rule (\"A link written in a body\", at Techo
`99b1b40'): the type before any `;', without regard to case, so
`Text/Org; charset=utf-8' is Org.  Any other type is not, and nor is
anything that is no string.  Slice M3d1, from `techo-body-org-type-p'."
  (and (stringp type) (string-equal-ignore-case (techo-note--bare-type type) "text/org")))

(defun techo-note--org-body-p (type)
  "Return non-nil when a body under TYPE is Org prose.
TYPE is as `techo-note--content-type' reads it: :keep, no type in the
text, is Org there.  So is a value's TYPE that is no string, as a node
with no `content_type' gives: written as Org, as before slice M3d1, it
reads back as :keep, so the write is refused, `unrepresentable'."
  (or (not (stringp type)) (techo-note-org-type-p type)))

(defun techo-note--block-body (lines)
  "Return the body the source block LINES hold, unescaped.
LINES are exactly one block (`techo-note--source-block-p'): its lines
but the first and the last, unescaped as Org unescapes a source
block's (`org-unescape-code-in-string').  From
`techo-body--source-block'."
  (org-unescape-code-in-string (apply #'concat (butlast (cdr lines)))))

(defun techo-note--body-text-lines (value elements &optional level)
  "Return the lines VALUE's body is written as, over ELEMENTS' body.
An Org body's own lines, each heading LEVEL stars deeper when LEVEL.
Any other body is one source block, escaped as Org escapes one
\(`org-escape-code-in-string'), so that no line in it is read as a
heading or ends it: its first and last lines ELEMENTS' when their
body is one block already, else `#+begin_src LANG' and `#+end_src',
LANG by `techo-note--source-languages'.  From `techo-body--org-lines'."
  (let ((type (plist-get value :content-type)) (body (plist-get value :body)))
    (if (techo-note--org-body-p type)
        (mapcar (lambda (line) (if level (techo-note--absolute line level) line))
                (techo-note--lines body))
      (let* ((old (techo-note--body-lines elements))
             (reuse (techo-note--source-block-p old)))
        (append (list (if reuse (car old)
                        (format "#+begin_src %s\n"
                                (or (cdr (assoc (downcase (techo-note--bare-type type))
                                                techo-note--source-languages))
                                    "text"))))
                (techo-note--lines (org-escape-code-in-string body))
                (list (if reuse (car (last old)) "#+end_src\n")))))))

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

(defun techo-note-parent-written (value)
  "Return the ID in VALUE, a TECHO_PARENT line's, whatever its form.
X of `[[id:X]]' or `[[id:X][DESCRIPTION]]', and VALUE itself when it is
no such link: by the pattern of `techo-note--parent-id', but with X
as written, its case kept, and no check that it is a node ID.  For an
Org ID there, which that function refuses.  Nil for nil or \"\".  Pure;
slice M4c2."
  (unless (member value '(nil ""))
    (if (techo-note--match
         "\\`\\[\\[id:\\([^]\n]+\\)\\]\\(?:\\[[^]\n]*\\]\\)?\\]\\'" value)
        (match-string 1 value)
      value)))

(defun techo-note--parent-line (id title)
  "Return the TECHO_PARENT value naming node ID, with TITLE as its description.
`[[id:ID][TITLE]]'; `[[id:ID]]' when TITLE is nil, empty, or holds a
`]' or a line break, which an Org link's description cannot."
  (if (and title (not (equal title "")) (not (string-match-p "[]\n]" title)))
      (concat "[[id:" id "][" title "]]")
    (concat "[[id:" id "]]")))

(defun techo-note--link-set (value id)
  "Return the node IDs the link property VALUE lists, a sorted list, or refuse.
VALUE is the property as written, a JSON array of node IDs; absent,
empty or `[]' lists none, nil.  An ID in upper case, or in both, names
the node its lower case does (the guide, \"Nodes\": also as a link's
target), so each is read in lower case, as Techo answers one; each
once, sorted, for the order says nothing.  A member that is no
version 7 UUID in either case, or that is ID, the node's own (\"A node
cannot link to itself\"), is `links-invalid', the detail VALUE.  From
`techo-body--json-ids', which refuses an upper-case member; slice
M3d3."
  (unless (member value '(nil ""))
    (let* ((ids (condition-case nil (json-parse-string value) (json-error nil)))
           (strings (and (vectorp ids) (cl-every #'stringp ids)))
           (set (and strings
                     (sort (delete-dups
                            (mapcar (lambda (member)
                                      ;; ASCII hex digits and hyphens only, so
                                      ;; `downcase' changes nothing but A to F.
                                      (if (techo-note--match "\\`[-0-9A-Fa-f]+\\'" member)
                                          (downcase member)
                                        member))
                                    ids))
                           #'string<))))
      (unless (and strings (cl-every #'techo-note-v7-p set))
        (techo-note--refuse 'links-invalid value))
      (when (member id set)
        (techo-note--refuse 'links-invalid value))
      set)))

(defun techo-note--links (get id)
  "Return the link properties in a node's drawer, read by GET, as a plist.
Or refuse.  GET returns a property's value by its key; ID is the node's own.
\(:mentions IDS :related IDS :blocks IDS), in that order, each only when
it lists a node (`techo-note--link-set'): a node with none has none, so
its value is as it was before slice M3d3."
  (cl-loop for (key . property) in techo-note--link-properties
           for set = (techo-note--link-set (funcall get property) id)
           when set append (list key set)))

(defun techo-note--without-links (value)
  "Return VALUE with no link set in it, VALUE not changed.
An injection never writes a link property: the property is the
person's list (decision D4), so what a value carries of one is no
field to write or read back (A3, slice M3d3)."
  (let ((out nil))
    (cl-loop for (key field) on value by #'cddr
             unless (assq key techo-note--link-properties)
             do (setq out (nconc out (list key field))))
    out))

(defun techo-note--value (doc &optional index)
  "Return the value of the file node in DOC, or refuse.
A Note, a Project or a Journal, of the kind its drawer says.  From
`techo-body--value', for a file, checking in its order.  A Note's
props are its TECHO_AT; a Project and a Journal have none, so their
TECHO_AT is never read: a local property (slice M3b2).  Then the
slice's own limits: no `TECHO_ID' but the pair INDEX, a re-key index,
names (`techo-note--limits', slice M3e1), or title keyword after body text.
A body that is not Org is its one source block's, unescaped
\(`techo-note--block-body', slice M3d1).  The link sets, each when it
lists a node, come before the parent (`techo-note--links', slice
M3d3).  TECHO_PARENT is `:parent', last, the node ID it names, when it
names one (slice M3b3).  Local-only text is in no value, and no limit
since slice M3c1: it stays in the file \(`techo-note--rebody')."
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
    (unless (or (techo-note--org-body-p type)
                (techo-note--source-block-p lines))
      (techo-note--refuse 'foreign-body-malformed))
    (let* ((fields (techo-note--fields get id))
           (tags (nth 0 fields)) (parent (nth 1 fields)))
      (unless (or (null at) (equal at "") (techo-note--when-p at))
        (techo-note--refuse 'when-invalid at))
      ;; The slice's own limits, after every contract rule.
      (techo-note--limits get org-id index)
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
             :body (techo-note--normal-body (if (techo-note--org-body-p type)
                                                (apply #'concat lines)
                                              (techo-note--block-body lines)))
             :content-type type
             :tags tags
             :props (and at (not (equal at "")) (list (cons 'at at))))
       (nth 2 fields)
       (techo-note--parent-field parent)))))

(defun techo-note--fields (get id)
  "Return (TAGS PARENT LINKS) from a node's drawer, read by GET, or refuse.
GET returns a property's value by its key; ID is the node's own.  A
TECHO_PARENT naming no node ID is `parent-invalid', a TECHO_TAGS that
is no list of tags `tags-invalid', and a TECHO_MENTIONS, TECHO_RELATED
or TECHO_BLOCKS that is no list of node IDs, or that names the node
itself, `links-invalid', in that order.  TAGS is as `techo-note--tags'
reads it; PARENT is TECHO_PARENT as written, nil when absent; LINKS
the link sets as `techo-note--links' reads them.  A file node's and a
heading's alike (slice M3c2)."
  (let ((parent (funcall get "TECHO_PARENT")))
    (unless (or (null parent) (equal parent "") (techo-note--parent-id parent))
      (techo-note--refuse 'parent-invalid parent))
    (let ((tags (techo-note--tags (funcall get "TECHO_TAGS"))))
      (list tags parent (techo-note--links get id)))))

(defun techo-note--limits (get &optional org-id index)
  "Refuse what the slice cannot write back in a node's drawer, read by GET.
An enrolled Org ID (TECHO_ID) is `outside-slice', named in the detail,
unless INDEX names the drawer's pair, ORG-ID its `ID' (slice M3e1,
`techo-note--rekeyed-p'): with no INDEX every TECHO_ID is, as before.
INDEX `any' takes a pair not known yet (`techo-note--unknown-pair-p').
Checked after every contract rule.  A file node's and a heading's
alike (slice M3c2).  A content type that is not Org is in the slice
since M3d1: its body is one source block (`techo-note--block-body').
Links are since M3d3: read into the value (`techo-note--links'), which
the shell sends as link steps since M3d4.  An INDEX entry (N) says that
N alone is no node: its Org ID is gone from beside it (slice M4b2)."
  (let ((techo-id (funcall get "TECHO_ID"))
        (known (and (consp index) (assoc org-id index))))
    (when (and (member techo-id '(nil "")) known (null (cdr known)))
      (techo-note--refuse 'outside-slice "ID"))
    (unless (member techo-id '(nil "" "[]"))
      (unless (if (eq index 'any)
                  (techo-note--unknown-pair-p org-id techo-id)
                (techo-note--rekeyed-p org-id techo-id index))
        (techo-note--refuse 'outside-slice "TECHO_ID")))))

(defun techo-note--rekeyed-p (org-id techo-id index)
  "Return non-nil when INDEX names ORG-ID re-keyed as TECHO-ID.
INDEX is a re-key index, a list of (OLD . NEW): OLD a node purged
elsewhere, its text kept here under its Org `ID', and NEW the node it
was published as, its drawer's `TECHO_ID' (D1, slice M3e1).  Only the
pair: NEW under any other `ID', another TECHO_ID under OLD, or a
TECHO_ID that is the `ID' itself, is no re-key's.  Pure."
  (and org-id techo-id (not (equal org-id techo-id))
       (equal (cdr (assoc org-id index)) techo-id)))

(defun techo-note--unknown-pair-p (org-id techo-id)
  "Return non-nil when ORG-ID and TECHO-ID could be a node's pair.
An Org ID, not blank, beside another ID.  Whether TECHO-ID is a node's
the projection says first; whether the two belong together, only what
the store knows does.  Pure; slice M4b1."
  (not (member org-id (list nil "" techo-id))))

(defun techo-note--config-index (config)
  "Return the index CONFIG, a projection's, has a pair read by.
Its `:index', what the store knows, whenever it has one, an empty one
too; else `any' when its `:any-pair' is non-nil.  Pure; slice M4b1."
  (cond ((plist-member config :index) (plist-get config :index))
        ((plist-get config :any-pair) 'any)))

(defun techo-note--pair-org-id (drawer index)
  "Return (:org-id O) for DRAWER's pair read by INDEX `any', else nil.
O its `ID' beside a TECHO_ID; nil for a node with one ID, and by any
other INDEX, whose caller knows O.  Pure; slice M4b1."
  (and (eq index 'any)
       (not (member (techo-note--drawer-get drawer "TECHO_ID") '(nil "")))
       (list :org-id (techo-note--drawer-get drawer "ID"))))

(defun techo-note--parent-field (parent)
  "Return (:parent ID) for PARENT, a TECHO_PARENT value, or nil for none.
A parent goes last in a value, and only when there is one: a value at
the top level is as it was before slice M3b3."
  (and parent (not (equal parent ""))
       (list :parent (techo-note--parent-id parent))))

(defun techo-note-project (text &optional config)
  "Read TEXT, a file node's, into a value: a Note's, a Project's or a Journal's.
Return (:value VALUE), or (:refused RULE :detail DETAIL).  VALUE is a
plist of :id :kind :title :body :content-type :tags :props.  :kind is
the drawer's, \"note\", \"project\" or \"journal\"; a Task or a Contact
is a heading, never a file (`kind-misplaced').  :tags is :keep when
the file has no TECHO_TAGS, and :content-type :keep when it has no
TECHO_CONTENT_TYPE, else the type as written: a body that is not Org
is its one source block's, unescaped (slice M3d1).  :props is a Note's
TECHO_AT, and nil for a
Project or a Journal, which have none.  :mentions, :related and
:blocks, each when it lists a node, are the link sets the
TECHO_MENTIONS, TECHO_RELATED and TECHO_BLOCKS properties hold
\(`techo-note--links', slice M3d3).  :parent, last, is the node ID
TECHO_PARENT names; a value at the top level has none (slice M3b3).
CONFIG is a plist; its `:index', a re-key index of (OLD . NEW) pairs,
lets a drawer holding `ID' OLD and `TECHO_ID' NEW read as node NEW
\(`techo-note--rekeyed-p', slice M3e1); any other TECHO_ID, and every
one with no index, is `outside-slice', and so is an `ID' alone that the
index has as (ID), a pair that lost its Org ID (slice M4b2).  With
no `:index', a CONFIG whose `:any-pair' is non-nil takes a pair not
known yet, `TECHO_ID' N beside any other `ID' O, and the answer is
\(:value VALUE :org-id O), VALUE the node N's (slice M4b1): the caller
judges the pair.  From `techo-body-project'."
  (catch 'techo-note-refused
    (let ((doc (techo-note--parse text)) (index (techo-note--config-index config)))
      (append (list :value (techo-note--value doc index))
              (techo-note--pair-org-id (plist-get doc :drawer) index)))))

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

(defun techo-note--apply (doc value &optional parent-title index)
  "Return DOC changed to hold the Note VALUE.
A parent other than DOC's is written as a link with PARENT-TITLE, the
parent's title, as its description (`techo-note--parent-line'); the
same parent keeps its line, whatever its description (slice M3b3).
DOC is read under INDEX, a re-key index (`techo-note--rekeyed-p',
slice M3e2).  Its `:expected' is each run of local text as
`techo-note--rebody' says, nil when DOC has none, or `:same' when the
body did not change.  From `techo-body--apply', for a Note whose
title, if any, comes first."
  (let* ((now (techo-note--value doc index)) (drawer (plist-get doc :drawer))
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
    (setq drawer (techo-note--apply-drawer drawer now value parent-title))
    ;; The body.
    (let ((rebodied (techo-note--apply-body
                     elements (techo-note--body-text-lines value elements)
                     (concat (apply #'concat (plist-get doc :head))
                             (techo-note--drawer-render drawer))
                     drawer nil (plist-get doc :context))))
      (when rebodied
        (setq elements (car rebodied) expected (cdr rebodied))))
    (thread-first doc (plist-put :drawer drawer)
                  (plist-put :elements elements)
                  (plist-put :expected expected))))

(defun techo-note--apply-drawer (drawer now value &optional parent-title)
  "Return DRAWER with the properties the contract owns made VALUE's.
NOW is the value DRAWER's node holds.  TECHO_TAGS, TECHO_PARENT, a
Note's TECHO_AT and TECHO_CONTENT_TYPE, in the prototype's order; a
line whose value is VALUE's already is kept as it is.  A parent other
than NOW's is written as a link with PARENT-TITLE as its description
\(`techo-note--parent-line').  A file node's and a heading's alike
\(slice M3c2): a heading's TECHO_AT is local text."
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
  (when (equal (plist-get value :kind) "note")
    (unless (equal (plist-get value :props) (plist-get now :props))
      (setq drawer
            (techo-note--drawer-set drawer "TECHO_AT"
                                    (alist-get 'at (plist-get value :props))))))
  (let ((type (plist-get value :content-type)))
    (unless (or (eq type :keep) (equal type (plist-get now :content-type)))
      (setq drawer
            (techo-note--drawer-set drawer "TECHO_CONTENT_TYPE" type))))
  drawer)

(defun techo-note--apply-body (elements lines meta drawer &optional level context)
  "Return (ELEMENTS . EXPECTED): ELEMENTS with their body lines made LINES.
Nil when LINES are the body lines ELEMENTS hold already.  META is the
node's text above ELEMENTS as it will be written, DRAWER its property
drawer, LEVEL its heading's stars, nil for a file, and CONTEXT its
file's (`techo-note-file-context'): LINES are read under them as Org
would read them there.  A body Org would read as
local-only text is refused, `body-local-syntax', and one holding a
title keyword `body-has-title'.  Local-only text stays where it is,
each run after the image of the line it followed (`techo-note--rebody'),
EXPECTED each run as that says; with none, the body is every line but
the title and a Contact's block, which stay first, and EXPECTED nil.
A file node's and a heading's alike \(slice M3c2)."
  (unless (equal lines (techo-note--body-lines elements))
    (let ((checked (techo-note--classify (concat meta (apply #'concat lines))
                                         (length (techo-note--lines meta))
                                         drawer level context)))
      (when (assq 'local checked)
        (techo-note--refuse 'body-local-syntax (cdr (assq 'local checked))))
      (when (assq 'title checked)
        (techo-note--refuse 'body-has-title (cdr (assq 'title checked)))))
    (if (assq 'local elements)
        (techo-note--rebody elements lines)
      (cons (append (cl-remove-if-not (lambda (element) (memq (car element) '(title contact)))
                                      elements)
                    (mapcar (lambda (line) (cons 'body line)) lines))
            nil))))

(defun techo-note--read-back (want changed back)
  "Refuse a write whose text does not read back as WANT, or move local text.
CHANGED is the document written, its `:expected' the runs of local
text it should hold (`techo-note--rebody'), or `:same'.  BACK is what
the written text reads as: (:value VALUE :runs RUNS), or a refusal.
Any refusal, or a field of WANT that VALUE does not hold, but one WANT
leaves as `:keep', is `unrepresentable'; RUNS other than the expected
ones are `local-anchor-lost'.  A Contact's props are one JSON value,
held when equal in any member order (`techo-note--json-equal', slice
M3d7).  A file node's and a heading's alike \(slice M3c2)."
  (cond ((plist-get back :refused)
         (techo-note--refuse 'unrepresentable (plist-get back :refused)))
        ((cl-loop for (key field) on want by #'cddr
                  for got = (plist-get (plist-get back :value) key)
                  thereis
                  (not (or (eq field :keep)
                           (if (and (eq key :props) (equal (plist-get want :kind) "contact"))
                               (and (not (eq got :keep)) (techo-note--json-equal field got))
                             (equal field got)))))
         (techo-note--refuse 'unrepresentable :changed))
        ;; Each run where it was, under the images of its headings.
        ((not (or (eq (plist-get changed :expected) :same)
                  (equal (plist-get back :runs) (plist-get changed :expected))))
         (techo-note--refuse 'local-anchor-lost))))

(defun techo-note-inject (text value &optional parent-title config)
  "Write the Note VALUE into TEXT, the Note file's current text.
Return (:text NEW), or (:refused RULE :detail DETAIL).  NEW ends in a
newline and projects back to VALUE, normalised.  VALUE's parent, when
TEXT names another, goes in as `[[id:X][PARENT-TITLE]]', or `[[id:X]]'
with no PARENT-TITLE, as when X is not held here; a line naming the
same parent is kept as it is, for its description is display only
\(body-contract.md, \"The field table\", slice M3b3).

Local-only text in TEXT stays where it is (slice M3c1): each run
keeps the headings above it, byte for byte, or the write is refused,
`local-anchor-lost' (`techo-note--rebody').  Myers' diff matches the
anchors within an edit of `techo-note-anchor-max-distance' lines, the
line tables past it, within `techo-note-merge-cells' cells; past both,
the write is refused, `unrepresentable', the detail `:too-large'.  A
body that holds local-only syntax itself is refused,
`body-local-syntax': written, it would leave the body.  A TEXT whose
last line has no newline is read as if it had one, so no run of local
text there joins the line put after it.  A body that is not Org goes
in as one source block, escaped as Org escapes one, so that no line in
it is read as a heading or ends it (slice M3d1).  A link property is
never written: its line is the person's, kept as it is, and what
VALUE carries of one is not written or read back
\(`techo-note--without-links', slice M3d3).  CONFIG's `:index', a
re-key index, reads TEXT and the text written as `techo-note-project'
reads them (slice M3e2): a re-keyed node's file takes a write.  From
`techo-body-inject', for a Note, which writes the link properties a
value carries."
  (catch 'techo-note-refused
    (cond ((string-search "\n" (plist-get value :title))
           (techo-note--refuse 'unrepresentable :title))
          ((or (string-search "\0" (plist-get value :title))
               (string-search "\0" (plist-get value :body)))
           (techo-note--refuse 'unrepresentable :nul)))
    (let* ((want (techo-note--without-links (techo-note-normal value)))
           (index (plist-get config :index))
           (changed (techo-note--apply (techo-note--parse (techo-note--normal-body text))
                                       want parent-title index))
           (new (techo-note--render changed))
           (back (catch 'techo-note-refused
                   (let ((doc (techo-note--parse new)))
                     (list :value (techo-note--value doc index)
                           :runs (techo-note--runs (plist-get doc :elements)))))))
      (techo-note--read-back want changed back)
      (list :text (techo-note--normal-body new)))))

(defun techo-note-save-refusal (base value)
  "Return why a save of VALUE on BASE is refused before any step, or nil.
VALUE is a node's text projected (`techo-note-project',
`techo-note-heading-project'); BASE is its node as the server last
gave it, a record's `:base', nil for a node never sent.  BASE's
content type is the agreed one, Org with no BASE.  A refusal is
\(:refused RULE :detail DETAIL), and nothing of the save may go:
- `content-type-changed', DETAIL VALUE's type: a TECHO_CONTENT_TYPE
  other than the agreed one, as a string, on a node sent, unless both
  are Org (`techo-note-org-type-p'), which a write sends alike as
  text/org (slice M3d2's review); on a new one, a type that is not
  Org: Emacs makes no node of another type, and a type edited away
  from one that is not Org would send the block's text as the body;
- `read-only-body', DETAIL the agreed type: under an agreed type that
  is not Org, a body other than BASE's, both normalised, for the
  block is read-only (decision 7, D2);
- `contact-invalid', DETAIL the problems as
  `techo-note-contact-problems' lists them: a Contact's props, but
  :keep, holding what today's guide refuses in a member changed from
  BASE's props (slice M3d7, decision D7(i)).
A missing TECHO_CONTENT_TYPE, :keep, is the agreed type, and the body
read as Org is read again as the block it must be; one that is no
block is `read-only-body'.  From `techo-body-steps', its local
refusals but `identity-changed', which the shell checks
\(`techo-sync--kind-edited').  Pure; slice M3d1."
  (let* ((agreed (or (plist-get base :content-type) "text/org"))
         (type (plist-get value :content-type))
         (body (if (and (eq type :keep) (not (techo-note-org-type-p agreed)))
                   (let ((lines (techo-note--lines (plist-get value :body))))
                     (and (techo-note--source-block-p lines)
                          (techo-note--normal-body (techo-note--block-body lines))))
                 (techo-note--normal-body (plist-get value :body))))
         (props (plist-get value :props))
         (problems (and (equal (plist-get value :kind) "contact") (not (eq props :keep))
                        (techo-note-contact-problems props (plist-get base :props)))))
    (cond ((and (not (eq type :keep))
                (if base
                    (not (or (equal type agreed)
                             (and (techo-note-org-type-p type) (techo-note-org-type-p agreed))))
                  (not (techo-note-org-type-p type))))
           (list :refused 'content-type-changed :detail type))
          ((and base (not (techo-note-org-type-p agreed))
                (not (equal body (techo-note--normal-body (plist-get base :body)))))
           (list :refused 'read-only-body :detail agreed))
          (problems (list :refused 'contact-invalid :detail problems)))))

;;;; A body that is not Org, read-only in a buffer (slice M3d2)

(defun techo-note-typed (value type)
  "Return VALUE, a node's text projected, read under TYPE when its file names none.
VALUE's TECHO_CONTENT_TYPE missing (`:keep') and TYPE a type that is not
Org (`techo-note-org-type-p'): VALUE of TYPE, its body the one source
block it holds, unescaped, as `techo-note-save-refusal' reads it.  A
body that is no block, or any other VALUE, is as it was.  So a type
line taken out of a body that is not Org changes nothing the node
holds.  Pure; slice M3d2."
  (let ((lines (and (eq (plist-get value :content-type) :keep) (stringp type)
                    (not (techo-note-org-type-p type))
                    (techo-note--lines (plist-get value :body)))))
    (if (techo-note--source-block-p lines)
        (thread-first (copy-sequence value)
                      (plist-put :content-type type)
                      (plist-put :body (techo-note--normal-body (techo-note--block-body lines))))
      value)))

(defun techo-note--body-span (text elements &optional offset)
  "Return (START . END) of the body lines among ELEMENTS, in TEXT, or nil.
ELEMENTS are TEXT's last lines, as `techo-note--classify' sorts them;
START is where the first body line starts and END where the last
ends, character offsets from 0, OFFSET added.  Nil with no body."
  (let ((pos (- (length text) (apply #'+ (mapcar (lambda (e) (length (cdr e))) elements))))
        (start nil) (end nil))
    (dolist (element elements)
      (let ((next (+ pos (length (cdr element)))))
        (when (eq (car element) 'body)
          (unless start (setq start pos))
          (setq end next))
        (setq pos next)))
    (and start (cons (+ (or offset 0) start) (+ (or offset 0) end)))))

(defun techo-note--foreign-type-at (text)
  "Return the offsets in TEXT of the TECHO_CONTENT_TYPE lines naming no Org type.
Each line's start, in order: the nodes whose drawer may name a type that
is not Org (`techo-note-org-type-p').  Pure."
  (let ((case-fold-search t) (start 0) (found nil))
    (while (string-match "^[ \t]*:TECHO_CONTENT_TYPE:[ \t]*\\(.*?\\)[ \t]*$" text start)
      (unless (techo-note-org-type-p (match-string 1 text))
        (push (match-beginning 0) found))
      (setq start (match-end 0)))
    (nreverse found)))

(defun techo-note--span-of (thunk)
  "Return the span THUNK gives, or nil when it refuses or gives none."
  (let ((span (catch 'techo-note-refused (funcall thunk))))
    (and (consp span) (integerp (car span)) span)))

(defun techo-note-read-only-spans (text &optional tasks config)
  "Return the spans of TEXT kept read-only in a buffer: ((START . END) ...).
TEXT is a file node's whole text, or a Task file's when TASKS is
non-nil, each managed heading's subtree a node.  A span is one node's
body that is not Org, its one source block (decision 7, D2): from the
start of its `#+begin_src' line to the end of its `#+end_src' line,
newline and all, character offsets from 0, in order.  Only a node whose
drawer names a type that is not Org (`techo-note-org-type-p') and that
projects has one: a block broken, or a node refused, has none, and its
save is refused as the contract says.  A text with no such type line
costs one search.  CONFIG's `:index', a re-key index, reads each node
as `techo-note-project' reads it (slice M3e2).  Pure; slice M3d2."
  (let ((typed (techo-note--foreign-type-at text)) (index (plist-get config :index)))
    (when typed
      (if (not tasks)
          (let ((span (techo-note--span-of
                       (lambda ()
                         (let* ((doc (techo-note--parse text)) (value (techo-note--value doc index)))
                           (and (not (techo-note--org-body-p (plist-get value :content-type)))
                                (techo-note--body-span text (plist-get doc :elements))))))))
            (and span (list span)))
        (let ((context (techo-note-file-context text)))
          (delq nil
                (mapcar
                 (lambda (node)
                   (let ((start (plist-get node :start)) (end (plist-get node :end)))
                     (and (seq-some (lambda (at) (and (<= start at) (< at end))) typed)
                          (techo-note--span-of
                           (lambda ()
                             (let* ((subtree (substring text start end))
                                    (doc (techo-note--parse-heading subtree context))
                                    (value (techo-note--heading-value doc index)))
                               (and (not (techo-note--org-body-p (plist-get value :content-type)))
                                    (techo-note--body-span subtree (plist-get doc :elements)
                                                           start))))))))
                 (techo-note-file-nodes text))))))))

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

(defun techo-note--drawer-identity (drawer id &optional back)
  "Return (DRAWER . NODE-ID), DRAWER with enrolment's ID line, or refuse.
NODE-ID is the node's ID then; ID is the one offered.  One rule, a
file's and a heading's alike (decision 1, slice M4b1):
- a TECHO_ID there, not blank, is the node's: DRAWER is as it is;
- no `ID', or a blank one, which is filled: `ID' is ID;
- an `ID' that is a version 7 UUID in lower case is the node's;
- any other `ID' O is kept, and `TECHO_ID' ID goes right after its
  line, in that line's indentation, or into a blank one there.
A blank TECHO_ID counts as none.  Where it is not filled the node
would read as having no ID, so it is refused, `property-invalid', the
detail its key: the line is the person's to take out.
BACK non-nil: ID is the node's already, its TECHO_ID line lost, so the
line goes in beside any `ID' O but ID itself, a version 7 one too
\(slice M4b2).  Whether the drawer then reads is the projection's to say.  Pure."
  (let ((org-id (techo-note--drawer-get drawer "ID"))
        (techo-id (techo-note--drawer-get drawer "TECHO_ID"))
        (own nil))
    ;; The node's by itself: not when the node is known to be another.
    (setq own (and (techo-note-v7-p org-id) (or (not back) (equal org-id id))))
    (cond ((not (member techo-id '(nil ""))) (cons drawer techo-id))
          ((and techo-id (or (member org-id '(nil "")) own))
           (techo-note--refuse 'property-invalid "TECHO_ID"))
          ((member org-id '(nil "")) (cons (techo-note--drawer-set drawer "ID" id) id))
          (own (cons drawer org-id))
          (techo-id (cons (techo-note--drawer-set drawer "TECHO_ID" id) id))
          (t (cons (list :begin (plist-get drawer :begin)
                         :entries
                         (cl-loop for entry in (plist-get drawer :entries)
                                  for indent = (plist-get entry :indent)
                                  collect entry
                                  when (equal (plist-get entry :key) "ID")
                                  collect (list :line (concat indent ":TECHO_ID: " id "\n")
                                                :key "TECHO_ID" :spelled "TECHO_ID"
                                                :indent indent :value id))
                         :end (plist-get drawer :end))
                   id)))))

(defun techo-note--drawer-enrolled (drawer id properties &optional back)
  "Return (DRAWER . NODE-ID): DRAWER with each line enrolment gives, or refuse.
The ID's (`techo-note--drawer-identity', which takes ID), then each of
PROPERTIES, (KEY . VALUE) with TECHO_KIND first, that DRAWER lacks, at
its end.  A DRAWER with a TECHO_KIND is a managed node's: it gains the
ID's line alone, for a tags line it lacks says nothing, and an empty
one would empty the node's.  One that lacks no ID line, or is of
another kind, is `outside-slice', the detail `managed'.  BACK non-nil:
the node ID is made already, so for the same reason a DRAWER with no
TECHO_KIND gains that line and the ID's, no more (slice M4b2).  Pure;
slice M4b1."
  (let* ((kind (techo-note--drawer-get drawer "TECHO_KIND"))
         (identity (techo-note--drawer-identity drawer id back))
         (new (car identity)))
    (if kind
        (when (or (eq new drawer) (not (equal kind (cdar properties))))
          (techo-note--refuse 'outside-slice 'managed))
      (setq new (techo-note--drawer-completed new (if back (list (car properties)) properties))))
    (cons new (cdr identity))))

(defun techo-note--drawer-completed (drawer properties)
  "Return DRAWER with each of PROPERTIES, (KEY . VALUE), it lacks, at its end."
  (pcase-dolist (`(,key . ,value) properties)
    (unless (techo-note--drawer-get drawer key)
      (setq drawer (techo-note--drawer-set drawer key value))))
  drawer)

(defun techo-note--refuse-late-drawer (lines)
  "Refuse LINES when a property drawer is in them that Org does not read.
LINES start where a node's drawer goes, after a file's comment head or
a heading's planning line, and hold none there that is read; or right
after the node's own drawer (slice M4b2).  All
that is no prose is passed over, a byte order mark and a CR ending a
line too: blank, comment, keyword, planning and clock lines, and a
drawer that ends before any heading.  A `:PROPERTIES:' line next is
the person's: with a new drawer put above it, the node would have
their `ID' in its body.  So is one inside a drawer passed over, which
has no end of its own, or is a stray `:END:' (slice M4b2).
`drawer-invalid', the detail `drawer-not-first'.  Slice M4b1."
  (let ((rest (mapcar (lambda (line) (string-remove-suffix "\r" (techo-note--bare line))) lines))
        (going t))
    (when rest (setcar rest (string-remove-prefix "\ufeff" (car rest))))
    (while (and rest going)
      (let ((line (car rest)))
        (cond ((techo-note--match techo-note--properties-re line t)
               (techo-note--refuse 'drawer-invalid 'drawer-not-first))
              ((or (techo-note--match "\\`[ \t]*\\(?:#\\+\\S-+:.*\\|CLOCK:.*\\)?\\'" line t)
                   (techo-note--match techo-note--comment-re line)
                   (techo-note--match techo-note--planning-re line t))
               (setq rest (cdr rest)))
              ((techo-note--match "\\`[ \t]*:[-_[:alnum:]]+:[ \t]*\\'" line)
               (let ((end (techo-note--drawer-end rest)))
                 (if (or (null end) (seq-some #'techo-note--heading-level (seq-take rest end)))
                     (setq going nil)
                   (techo-note--refuse-inner-drawer (seq-take rest end))
                   (setq rest (nthcdr (1+ end) rest)))))
              (t (setq going nil)))))))

(defun techo-note--refuse-inner-drawer (lines)
  "Refuse LINES, a drawer's but its end, when a `:PROPERTIES:' line is in them.
Not the first: the drawer has no end of its own, and what ends it is a
property drawer's Org does not read.  Slice M4b2."
  (when (seq-some (lambda (line)
                    (techo-note--match techo-note--properties-re
                                       (string-remove-suffix "\r" (techo-note--bare line)) t))
                  (cdr lines))
    (techo-note--refuse 'drawer-invalid 'drawer-not-first)))

(defun techo-note-drawer-ids (text &optional heading)
  "Return the IDs in the own drawer of TEXT's node, as they stand, or nil.
\(:id ID :org-id O :techo-id N :kind KIND): O its `ID', N its TECHO_ID,
KIND its TECHO_KIND, each nil when absent or blank; ID the node's, N or
else O.  TEXT is a file node's whole text or, HEADING non-nil, a
heading's subtree.  Nil with no drawer, or one the contract refuses.
Nothing else of the node is judged.  Pure; slice M4b2."
  (let* ((found (catch 'techo-note-refused (techo-note--node-drawer text heading)))
         (drawer (plist-get found :drawer))
         (get (lambda (key) (let ((value (techo-note--drawer-get drawer key)))
                              (and (not (equal value "")) value))))
         (org-id (funcall get "ID")) (techo-id (funcall get "TECHO_ID")))
    (and drawer
         (list :id (or techo-id org-id) :org-id org-id :techo-id techo-id
               :kind (funcall get "TECHO_KIND")))))

(defun techo-note--enrolled-read (read id)
  "Return READ, an enrolled text's projection, when it is the node ID's.
Else refuse, by READ's own rule when it has one."
  (cond ((plist-get read :refused) (throw 'techo-note-refused read))
        ((equal (plist-get (plist-get read :value) :id) id) read)
        (t (techo-note--refuse 'unrepresentable :changed))))

(defun techo-note-file-enrol-text (text id &optional kind back)
  "Enrol TEXT, an Org file's: (:text NEW :id NODE-ID :org-id O), or a refusal.
KIND is \"note\", the default, \"project\" or \"journal\".  TEXT's own
property drawer is taken, org-roam's properties in it kept: it gains
the ID's line (`techo-note--drawer-identity', which takes ID, a new
version 7 one) and, when it lacks them, its TECHO_KIND and
TECHO_CONTENT_TYPE (`techo-note--drawer-enrolled').  A TEXT with none
gets one after its comment head.  Every other byte stays, but that a
comment ending TEXT gets a newline.  `:org-id' is there only for a
pair, O its `ID' beside the TECHO_ID NODE-ID.  BACK non-nil: ID is a
node's TEXT has lost the TECHO_ID line of, which goes back whatever O
is, with the TECHO_KIND line alone (slice M4b2).  A caller takes the
`:id' given, never the ID it passed.

NEW projects to the node NODE-ID, a pair not known yet taken
\(`techo-note-project').  Else nothing is given but (:refused RULE
:detail DETAIL): a drawer Org does not read, `drawer-invalid'; one with
`ID' twice, `property-invalid'; a node managed already, its IDs whole,
`outside-slice' (`managed'); or the rule the projection refuses it by.
Pure; slice M4b1."
  (catch 'techo-note-refused
    (let* ((lines (techo-note--lines text))
           (skip (cl-loop for line in lines
                          while (techo-note--match techo-note--comment-re (techo-note--bare line))
                          count t))
           (head (apply #'concat (seq-take lines skip))) (rest (nthcdr skip lines))
           (own (and rest (techo-note--match techo-note--properties-re
                                             (techo-note--bare (car rest)) t)))
           (drawer (if own
                       (plist-get (techo-note--node-drawer text nil) :drawer)
                     (list :begin ":PROPERTIES:\n" :entries nil :end ":END:\n")))
           (enrolled (techo-note--drawer-enrolled
                      drawer id (list (cons "TECHO_KIND" (or kind "note"))
                                      (cons "TECHO_CONTENT_TYPE" "text/org"))
                      back)))
      (when own (techo-note--refuse-inner-drawer (techo-note--lines (techo-note--drawer-render drawer))))
      (let* ((after (substring text (+ (length head)
                                       (if own (length (techo-note--drawer-render drawer)) 0))))
             (new (progn (techo-note--refuse-late-drawer (techo-note--lines after))
                         (concat (techo-note--normal-body head)
                                 (techo-note--drawer-render (car enrolled)) after)))
             (read (techo-note--enrolled-read (techo-note-project new '(:any-pair t))
                                              (cdr enrolled))))
        (append (list :text new :id (cdr enrolled))
                (and (plist-get read :org-id) (list :org-id (plist-get read :org-id))))))))

(defun techo-note--id-key (keys)
  "Return the property holding the node's ID among KEYS, ((KEY . VALUE) ...).
\"TECHO_ID\" when KEYS have one that is not blank, a pair's, else \"ID\"."
  (if (member (cdr (assoc "TECHO_ID" keys)) '(nil "")) "ID" "TECHO_ID"))

(defun techo-note-new-id (text id &optional config)
  "Return TEXT, a Note file's, with its node's ID made ID: (:text NEW).
Only the ID line changes, or a pair's TECHO_ID line, never its `ID'
line (slice M4b1): the comment head, every other line of the drawer,
the title and the body keep their bytes.  NEW projects to
TEXT's Note with ID for its ID and every other field as it was;
anything else, or a TEXT that is no Note, is (:refused RULE :detail
DETAIL).  Both are read under CONFIG, as `techo-note-project' takes it
\(slice M3e2): a pair takes a new ID only under `:any-pair', for no
`:index' names the pair it would make, so the shell, which passes
one, is refused a re-keyed node's.  Slice M3b1: a Note
whose ID is another node's takes a new one before it is forgotten
\(`techo-sync-forget')."
  (catch 'techo-note-refused
    (let* ((doc (techo-note--parse text))
           (key (techo-note--id-key (mapcar (lambda (entry)
                                              (cons (plist-get entry :key) (plist-get entry :value)))
                                            (plist-get (plist-get doc :drawer) :entries))))
           (new (techo-note--render
                 (plist-put (copy-sequence doc) :drawer
                            (techo-note--drawer-set (plist-get doc :drawer) key id))))
           (was (plist-get (techo-note-project text config) :value))
           (now (plist-get (techo-note-project new config) :value)))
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
make (`techo-note-merge-body').  The anchors of local text take the
tables too, within this bound, for an edit past
`techo-note-anchor-max-distance' (`techo-note--rebody').  Measured on
Emacs 30.2, a merge needing two tables at the bound took 0.19 s
byte-compiled, 1.4 s interpreted, each table a vector of a million
numbers.")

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
one.  From `techo-body--lcs-late'.  With `techo-note--lcs', it
matches the anchors for an edit past `techo-note-anchor-max-distance',
within `techo-note-merge-cells' cells (`techo-note--rebody');
`techo-note--diff-late' takes the same alignment within that distance."
  (let ((reversed (techo-note--lcs (reverse a) (reverse b)))
        (n (length a)) (m (length b))
        (map (make-vector (length a) nil)))
    (dotimes (i n)
      (let ((j (aref reversed (- n i 1))))
        (when j (aset map i (- m j 1)))))
    map))

;; The anchors' first match, by Myers' diff; the line tables only when
;; it gives up (slices M3c8d, M3c8e).  "An O(ND) Difference Algorithm
;; and Its Variations", E. Myers, 1986: the furthest-reaching path on
;; each diagonal, for D = 0, 1, 2, ...
;; Every level is kept, so the match can ask, of any point, how far it
;; is from the start, and follow the alignment `techo-note--lcs' takes
;; step by step, never building its table.

(defconst techo-note-anchor-max-distance 1000
  "The longest edit the anchors' first match follows, in lines.
An edit's length is the lines it removes and the lines it adds.  That
match is Myers' diff (`techo-note--diff', `techo-note--rebody') of the
old body's lines against the new body's, once the lines common to both
at the start and the end are matched: its work grows with the edit's
length D, about D * D / 2 steps and as many numbers kept, a match each
way, plus a step for each pair of equal lines followed along a
diagonal, so a small edit costs little however long the body.  Past
this length it gives up, and the line tables match instead, within
`techo-note-merge-cells' cells, so no write they took is refused; past
both, the write is refused.  Such a write costs the match given up,
then the tables.  Measured on Emacs 30.2, byte-compiled, the two
matches at this bound: 500 distinct lines all replaced, 0.11 s; 10,000
lines alternating two, 500 of them replaced, 0.28 s, for runs of equal
lines are long there.  The whole write (slice M3c8e): 999 lines, the
first and the last changed, 7 ms, where the tables would take 0.16 s;
999 distinct lines all replaced, 0.25 s, the match given up 0.07 s and
the tables most of the rest; one line against 3,001, 0.05 s, where
Myers' diff with no bound took 0.74 s.")

(defun techo-note--reach (a b limit)
  "Return how far each edit distance reaches into A and B, vectors of numbers.
A point (X, Y) of the edit graph is A's first X elements against B's
first Y, on the diagonal K = X - Y; its distance is the fewest elements
to remove from the one and add to make the other.  Return (D . LEVELS),
D the distance of (length A, length B), LEVELS a vector whose element E,
for E up to D, is a vector holding at (K + E) / 2, for each diagonal K
from -E to E by 2, the largest X on K within E, or -1 when no point
on K is: the furthest-reaching paths of Myers' algorithm, each kept
within the two vectors.  A point on K is within E just when its X is
at most that, for E of K's parity (`techo-note--within').  Return nil,
having stopped there, as soon as D is found past LIMIT.  Pure."
  (let* ((n (length a)) (m (length b)) (goal (- n m))
         (levels nil) (d 0) (found nil))
    (while (and (not found) (<= d limit))
      (let ((level (make-vector (1+ d) -1)) (prev (car levels)))
        (dotimes (slot (1+ d))
          (let ((k (- (* 2 slot) d)) (x -1))
            (when (and (>= k (- m)) (<= k n))
              (if (= d 0)
                  (setq x 0)
                ;; From K + 1, a line of B added: (X, Y) to (X, Y + 1).
                (when (and (< k d) (> m 0) (>= (aref prev slot) 0))
                  (setq x (min (aref prev slot) (+ m k))))
                ;; From K - 1, a line of A removed: (X, Y) to (X + 1, Y).
                (when (and (> k (- d)) (> n 0) (>= (aref prev (1- slot)) 0))
                  (setq x (max x (min (1+ (aref prev (1- slot))) n)))))
              (when (>= x 0)
                (let ((y (- x k)))
                  (while (and (< x n) (< y m) (eq (aref a x) (aref b y)))
                    (setq x (1+ x) y (1+ y))))
                (when (and (= k goal) (= x n)) (setq found t))))
            (aset level slot x)))
        (push level levels)
        (unless found (setq d (1+ d)))))
    (and found (cons d (vconcat (nreverse levels))))))

(defun techo-note--within (levels x y e)
  "Return non-nil when the point (X, Y) is within E of the start, by LEVELS.
LEVELS is `techo-note--reach''s, with an element for E.  A point's
distance has its diagonal's parity, so E of the other parity is
taken as E - 1.  Pure."
  (let* ((k (- x y)) (d (if (cl-oddp (- e k)) (1- e) e)))
    (and (>= d (abs k)) (<= x (aref (aref levels d) (/ (+ k d) 2))))))

(defun techo-note--diff (a b limit)
  "Match A and B, vectors of numbers, as `techo-note--lcs' does, by Myers' diff.
Return the same vector: for each index of A, the index in B matched to
it, or nil.  Common ends are matched first; then, from the start, a
pair of equal elements is matched, else A's element is skipped when
the rest can still be matched as fully, else B's: the alignment
`techo-note--lcs' takes, each step asked of the distances to the end,
Myers' levels of the two vectors reversed (`techo-note--reach').
Return nil when the edit between them is longer than LIMIT, in lines
removed and added, having looked no further.  Pure."
  (pcase-let* ((total (length a)) (map (make-vector total nil))
               (`(,pre . ,suf) (techo-note--ends a b))
               (n (- total pre suf)) (m (- (length b) pre suf))
               (reach (techo-note--reach (reverse (seq-subseq a pre (+ pre n)))
                                         (reverse (seq-subseq b pre (+ pre m)))
                                         limit)))
    (when reach
      (dotimes (i pre) (aset map i i))
      (dotimes (k suf) (aset map (- total k 1) (- (length b) k 1)))
      (let ((levels (cdr reach)) (e (car reach)) (x 0) (y 0))
        ;; E is the distance from (X, Y) to the end.
        (while (and (< x n) (< y m))
          (cond ((eq (aref a (+ pre x)) (aref b (+ pre y)))
                 (aset map (+ pre x) (+ pre y))
                 (setq x (1+ x) y (1+ y)))
                ((techo-note--within levels (- n x 1) (- m y) (1- e))
                 (setq x (1+ x) e (1- e)))
                (t (setq y (1+ y) e (1- e))))))
      map)))

(defun techo-note-diff (old new)
  "Return the lines of the texts OLD and NEW as (WHICH . LINE), in order.
WHICH is `same', a line of both, `old', of OLD alone, or `new', of NEW
alone; LINE keeps its newline, which a last line may lack.  The lines
not `new' are OLD, byte for byte, and those not `old' are NEW.  Matched
by Myers' diff; past `techo-note-anchor-max-distance' lines removed and
added, only the lines common to both ends are, all between them
replaced.  Pure (slice M4c1)."
  (pcase-let* ((a (vconcat (techo-note--lines old))) (b (vconcat (techo-note--lines new)))
               (`(,x ,y) (techo-note--line-codes (list a b)))
               (`(,pre . ,suf) (techo-note--ends x y))
               (n (length a)) (m (length b)) (j 0) (lines nil)
               (map (techo-note--diff x y techo-note-anchor-max-distance)))
    (dotimes (i n)
      (let ((to (cond (map (aref map i))
                      ((< i pre) i)
                      ((>= i (- n suf)) (+ i (- m n))))))
        (if (null to) (push (cons 'old (aref a i)) lines)
          (while (< j to)
            (push (cons 'new (aref b j)) lines)
            (setq j (1+ j)))
          (push (cons 'same (aref a i)) lines)
          (setq j (1+ to)))))
    (while (< j m)
      (push (cons 'new (aref b j)) lines)
      (setq j (1+ j)))
    (nreverse lines)))

(defun techo-note-diff-short (lines context)
  "Return LINES, `techo-note-diff''s, with each long run of `same' lines cut.
CONTEXT lines are kept beside each change, and (skip . COUNT) stands
for the COUNT cut between.  Pure (slice M4c1)."
  (let ((out nil) (rest lines) (first t))
    (while rest
      (if (not (eq (caar rest) 'same))
          (push (pop rest) out)
        (let ((run nil))
          (while (eq (caar rest) 'same) (push (pop rest) run))
          (setq run (nreverse run))
          (let* ((head (if first 0 context)) (tail (if rest context 0))
                 (cut (- (length run) head tail)))
            (if (<= cut 1) (dolist (line run) (push line out))
              (dolist (line (seq-take run head)) (push line out))
              (push (cons 'skip cut) out)
              (dolist (line (seq-drop run (- (length run) tail))) (push line out))))))
      (setq first nil))
    (nreverse out)))

(defun techo-note--diff-late (a b limit)
  "Match A and B as `techo-note--diff' does, from their ends.
The alignment `techo-note--lcs-late' takes, or nil past LIMIT.  Pure."
  (let ((reversed (techo-note--diff (reverse a) (reverse b) limit))
        (n (length a)) (m (length b)))
    (when reversed
      (let ((map (make-vector n nil)))
        (dotimes (i n)
          (let ((j (aref reversed (- n i 1))))
            (when j (aset map i (- m j 1)))))
        map))))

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
run before any body line, the title and a Contact's block stay first.
A line's image
is its match in NEW under both alignments, `techo-note--lcs' and
`techo-note--lcs-late': with none, or two, its local text is
refused, `local-anchor-lost', never put elsewhere.  Myers' diff makes
the two matches, `techo-note--diff' and `techo-note--diff-late', the
same alignments, up to an edit of `techo-note-anchor-max-distance'
lines removed and added; past that, the line tables do, within
`techo-note-merge-cells' cells (slices M3c8d, M3c8e).  Past both
bounds the write is refused, `unrepresentable', the detail
`:too-large'.  EXPECTED lists each old run as
\(TEXT . CHAIN), CHAIN the images of the headings that enclosed it, or
:lost: what `techo-note-inject' checks the written text against.  From
`techo-body--rebody'."
  (pcase-let* ((old (vconcat (techo-note--body-lines elements)))
               (lines (vconcat new))
               (`(,a ,b) (techo-note--line-codes (list old lines))))
    (let* ((myers (techo-note--diff a b techo-note-anchor-max-distance))
           (early (cond (myers)
                        ((<= (techo-note--cells a b) techo-note-merge-cells)
                         (techo-note--lcs a b))
                        (t (techo-note--refuse 'unrepresentable :too-large))))
           (late (if myers
                     (techo-note--diff-late a b techo-note-anchor-max-distance)
                   (techo-note--lcs-late a b)))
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
                 (to (cond ((or (null before) (eq (car element) 'contact)) 0)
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

;;;; A Task: a heading in a Task file (slice M3c2)

;; A Task is a heading in a Task file, and its node the heading's
;; subtree (body-contract.md, "A node in Org").  Its heading line is
;; read by the file's own TODO keywords, its planning line gives its
;; dates, and its body is the rest of the subtree with every heading
;; made relative.  Local-only text is read and kept as a Note's is
;; (slice M3c1), the heading's own drawer naming its log and clock
;; drawers.  Pure, as the file node's functions are: Org's parser runs
;; in a temporary buffer with no mode hook.

(defconst techo-note--heading-kinds '("task" "contact")
  "The kinds a managed heading holds; any other is a file's.")

(defun techo-note--keyword-sets (values wontdo)
  "Return the TODO keywords of a file whose keyword lines say VALUES.
VALUES lists (KEY . VALUE) in the file's order, KEY \"TODO\",
\"SEQ_TODO\" or \"TYP_TODO\".  As `org-set-regexps-and-options' reads
them: the TYP_TODO lines first, then the others, each line a sequence
of words; a \"|\" goes before the sequence's done keywords, and with
none its last word is done; a fast-access key in parentheses is no
part of a keyword.  With no line, the default value of
`org-todo-keywords'.  `org-todo-setup-filter-hook' is not run.
Return (:todo NOT-DONE :done DONE :wontdo WONTDO), each in Org's order
with a keyword named twice once, DONE only those that are keywords of
the file."
  (let* ((of (lambda (key) (cl-loop for (k . v) in values when (equal k key) collect v)))
         (sequences
          (or (append (mapcar (lambda (value) (cons 'type (split-string value)))
                              (funcall of "TYP_TODO"))
                      (mapcar (lambda (value) (cons 'sequence (split-string value)))
                              (append (funcall of "TODO") (funcall of "SEQ_TODO"))))
              (let ((default (default-value 'org-todo-keywords)))
                (if (not (stringp (car default)))
                    default
                  (list (cons (default-value 'org-todo-interpretation) default))))))
         (all nil) (done nil))
    (dolist (sequence sequences)
      (let* ((words (cdr sequence)) (bar (member "|" words))
             (names (mapcar (lambda (word)
                              (string-match "^\\(.*?\\)\\(?:(\\([^!@/]\\)?.*?)\\)?$" word)
                              (match-string 1 word))
                            (remove "|" words))))
        (setq all (append all names)
              done (append done (if bar (org-remove-keyword-keys (cdr bar)) (last names))))))
    (unless done (setq done (last all)))
    (list :todo (seq-uniq (cl-remove-if (lambda (keyword) (member keyword done)) all))
          :done (seq-uniq (cl-remove-if-not (lambda (keyword) (member keyword all)) done))
          :wontdo wontdo)))

(defun techo-note--context-lines (text)
  "Return the keyword lines of TEXT that set how its nodes read, in order.
A list of (KEY . VALUE): KEY \"TODO\", \"SEQ_TODO\", \"TYP_TODO\" or
\"PROPERTY\", wherever Org reads such a keyword, not inside a block;
VALUE as Org's parser gives it.  Org's parser looks only at a line that
may be one (`techo-note--context-line-re'), in a temporary buffer whose
mode hooks do not run: a text with none costs one regexp search."
  (let ((lines nil))
    (when (let ((case-fold-search t)) (string-match-p techo-note--context-line-re text))
      (with-temp-buffer
        (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
        (insert text)
        (goto-char (point-min))
        (let ((case-fold-search t) (org-element-use-cache nil))
          (while (re-search-forward techo-note--context-line-re nil t)
            (let ((element (org-element-at-point)))
              (when (eq (org-element-type element) 'keyword)
                (push (cons (org-element-property :key element)
                            (org-element-property :value element))
                      lines)))))))
    (nreverse lines)))

(defun techo-note--file-properties (lines)
  "Return the properties a file's #+PROPERTY: LINES give it, an alist.
LINES are as `techo-note--context-lines' gives them.  As
`org-set-regexps-and-options' reads them: a key, blanks, then its
value; a key named again takes the later value, and KEY+ adds to it
after a space (`org--update-property-plist').  Keys in any case."
  (let ((properties nil))
    (pcase-dolist (`(,key . ,value) lines)
      (when (and (equal key "PROPERTY") (string-match "\\(\\S-+\\)[ \t]+\\(.*\\)" value))
        (let* ((name (match-string 1 value)) (new (match-string 2 value))
               (adding (string-suffix-p "+" name))
               (name (if adding (substring name 0 -1) name))
               (old (assoc-string name properties t)))
          (setq properties
                (cons (cons name (if (and adding old) (concat (cdr old) " " new) new))
                      (remq old properties))))))
    properties))

(defun techo-note--file-drawer-properties (text)
  "Return the properties of TEXT's file-level property drawer, an alist.
The drawer Org reads at the start of a file, after comment lines only,
as a Note's (`techo-note--parse'); nil when there is none, or Org would
not read it as one.  Keys in upper case."
  (let ((lines (techo-note--lines text)))
    (while (and lines (techo-note--match techo-note--comment-re (techo-note--bare (car lines))))
      (setq lines (cdr lines)))
    (when (and lines (techo-note--match techo-note--properties-re (techo-note--bare (car lines)) t))
      (let ((drawer (catch 'techo-note-refused
                      (let ((end (techo-note--drawer-end lines)))
                        (and end (techo-note--drawer-parse (seq-take lines (1+ end))))))))
        (and (not (plist-get drawer :refused))
             (mapcar (lambda (entry) (cons (plist-get entry :key) (plist-get entry :value)))
                     (plist-get drawer :entries)))))))

(defun techo-note-file-context (text &optional wontdo)
  "Return how the nodes of TEXT, an Org file, are read: its context.
\(:todo NOT-DONE :done DONE :wontdo WONTDO :drawers DRAWERS).

The TODO keywords are the file's own, from its #+TODO:, #+SEQ_TODO:
and #+TYP_TODO: lines wherever Org reads such a keyword, not inside a
block, else the default value of `org-todo-keywords'
\(`techo-note--keyword-sets').  WONTDO is the done keywords that show a
Task as won't-do, by default the default value of
`techo-wontdo-keywords'.

DRAWERS names, in upper case, the drawers the file's own settings
have Org log or clock into, local text in its every node: the
LOG_INTO_DRAWER and CLOCK_INTO_DRAWER its #+PROPERTY: lines give
\(`techo-note--file-properties') and its file-level property drawer
holds, which every entry inherits, read as `techo-note--drawer-names'
reads them (slice M3c2).  A heading's own property is not the file's.

A #+SETUPFILE: is not followed, nor are file-local variables or
`org-global-properties' read.  Org's parser looks only at a line that
may set any of this (`techo-note--context-lines').  Pure."
  (let* ((lines (techo-note--context-lines text))
         (properties (techo-note--file-properties lines))
         (drawer (techo-note--file-drawer-properties text))
         (get (lambda (alist key) (cdr (assoc-string key alist t)))))
    (append (techo-note--keyword-sets (cl-remove "PROPERTY" lines :key #'car :test #'equal)
                                      (or wontdo (default-value 'techo-wontdo-keywords)))
            (list :drawers
                  (seq-uniq
                   (mapcar #'upcase
                           (append (techo-note--drawer-names
                                    (funcall get properties "LOG_INTO_DRAWER")
                                    (funcall get properties "CLOCK_INTO_DRAWER"))
                                   (techo-note--drawer-names
                                    (funcall get drawer "LOG_INTO_DRAWER")
                                    (funcall get drawer "CLOCK_INTO_DRAWER")))))))))

;;;; The heading line, the planning line and dates

(defun techo-note--heading-regexp (context)
  "Return Org's complex heading regexp for the keywords of CONTEXT, a file's.
`org-complex-heading-regexp' with the file's TODO keywords, for one
line: stars, keyword, priority cookie, title, native tags.  From
`techo-body--heading-regexp'."
  (concat "\\`\\(\\*+\\)\\(?: +\\("
          (regexp-opt (append (plist-get context :todo) (plist-get context :done)))
          "\\)\\)?\\(?: +\\(\\[#.\\]\\)\\)?\\(?: +\\(.*?\\)\\)??"
          "\\(?:[ \t]+\\(:[[:alnum:]_@#%:]+:\\)\\)?[ \t]*\\'"))

(defun techo-note--title-end (bare)
  "Return where the title of the heading line BARE, just matched, ends.
The end of the regexp's title, before any carriage return that ends
it: the line's CR is no title text, as Org's parser reads it and as
the contract reads a title keyword."
  (let ((end (match-end 4)))
    (while (and (> end (match-beginning 4)) (eq (aref bare (1- end)) ?\r))
      (setq end (1- end)))
    end))

(defun techo-note--heading (line context)
  "Read the heading LINE, by the keywords of CONTEXT, a file's, into a plist.
\(:line LINE :level STARS :keyword KEYWORD :priority COOKIE :title
TITLE :tags TAGS), each part as written, nil when absent but the
title, \"\" then.  Keywords in their case only, as Org reads them.  A
carriage return ending the line is no part of the title; native tags
before it are title text, as Org's parser reads them (slice M3c2's
review).  From `techo-body--heading'."
  (let ((bare (techo-note--bare line)))
    (techo-note--match (techo-note--heading-regexp context) bare)
    (list :line line :level (length (match-string 1 bare))
          :keyword (match-string 2 bare) :priority (match-string 3 bare)
          :title (if (match-beginning 4)
                     (substring bare (match-beginning 4) (techo-note--title-end bare))
                   "")
          :tags (match-string 5 bare))))

(defun techo-note--heading-set (head field new context)
  "Return the heading HEAD with FIELD, `keyword' or `title', made NEW.
Only that part of the line changes: a keyword goes after the stars, a
title after the keyword and priority cookie, before native tags and
any carriage return ending the line, which stay.  CONTEXT is the
file's.  From `techo-body--heading-set'."
  (let* ((line (plist-get head :line)) (bare (techo-note--bare line))
         (group (if (eq field 'keyword) 2 4)))
    (techo-note--match (techo-note--heading-regexp context) bare)
    (let ((edited
           (cond ((match-beginning group)
                  (concat (substring bare 0 (match-beginning group)) new
                          (substring bare (if (eq field 'title)
                                              (techo-note--title-end bare)
                                            (match-end group)))))
                 ((equal new "") bare)
                 (t (let ((at (or (and (eq field 'title) (or (match-end 3) (match-end 2)))
                                  (match-end 1))))
                      ;; A title goes before the tags; with none, the
                      ;; line's trailing blanks go.
                      (concat (substring bare 0 at) " " new
                              (if (or (eq field 'keyword) (match-beginning 5))
                                  (substring bare at)
                                "")))))))
      (techo-note--heading (concat edited (substring line (length bare))) context))))

(defun techo-note--planning-parse (line)
  "Read the planning LINE as (:indent :items :trail :eol), or refuse.
Each item is (SEPARATOR KEY SPACE TIMESTAMP), as written.  A key in
lower or mixed case, which Org's parser reads as none, a key given
twice, and anything else on the line are `planning-unreadable'.  From
`techo-body--planning-parse'."
  (let* ((bare (techo-note--bare line))
         (indent (progn (string-match "\\`[ \t]*" bare) (match-string 0 bare)))
         (pos (length indent)) (items nil) (trail nil)
         (case-fold-search t))
    (while (not trail)
      (if (and (string-match (concat "\\([ \t]*\\)\\(CLOSED\\|DEADLINE\\|SCHEDULED\\):"
                                     "\\([ \t]*\\)\\(<[^>\n]*>\\|\\[[^]\n]*\\]\\)")
                             bare pos)
               (= (match-beginning 0) pos))
          (let ((key (match-string 2 bare)))
            (when (or (not (equal key (upcase key))) (assoc key (mapcar #'cdr items)))
              (techo-note--refuse 'planning-unreadable bare))
            (push (list (match-string 1 bare) key (match-string 3 bare) (match-string 4 bare))
                  items)
            (setq pos (match-end 0)))
        (if (string-match "\\`[ \t]*\\'" (substring bare pos))
            (setq trail (substring bare pos))
          (techo-note--refuse 'planning-unreadable bare))))
    (list :indent indent :items (nreverse items) :trail trail
          :eol (substring line (length bare)))))

(defun techo-note--planning-render (planning)
  "Return the planning line PLANNING as text.
From `techo-body--planning-render'."
  (concat (plist-get planning :indent)
          (mapconcat (lambda (item)
                       (concat (nth 0 item) (nth 1 item) ":" (nth 2 item) (nth 3 item)))
                     (plist-get planning :items) "")
          (plist-get planning :trail) (plist-get planning :eol)))

(defun techo-note--planning-item (planning key)
  "Return PLANNING's item for KEY, or nil."
  (cl-find key (plist-get planning :items) :key #'cadr :test #'equal))

(defun techo-note--timestamp-parse (timestamp)
  "Read the active TIMESTAMP as (WHEN END COOKIES), or nil.
WHEN is a date or local time When; END is a time range's end, and
COOKIES its repeater and warning, each kept as Org wrote them.  An
impossible date or an hour past 23 is nil.  From
`techo-body--timestamp-parse'."
  (when (techo-note--match techo-note--timestamp-re timestamp)
    (let ((year (string-to-number (match-string 1 timestamp)))
          (month (string-to-number (match-string 2 timestamp)))
          (day (string-to-number (match-string 3 timestamp)))
          (hour (match-string 4 timestamp)) (minute (match-string 5 timestamp))
          (end (or (match-string 6 timestamp) "")) (cookies (match-string 7 timestamp)))
      (when (and (<= 1 month 12) (<= 1 day (date-days-in-month year month))
                 (or (null hour)
                     (and (<= (string-to-number hour) 23) (<= (string-to-number minute) 59))))
        (list (if hour
                  (format "%04d-%02d-%02dT%02d:%s" year month day (string-to-number hour) minute)
                (format "%04d-%02d-%02d" year month day))
              end cookies)))))

(defun techo-note--timestamp-render (when end cookies)
  "Return the active timestamp for the date or local WHEN.
END follows the time when WHEN has one; COOKIES follow both.  The day
name is English, as Org writes it.  From `techo-body--timestamp-render'."
  (let ((year (string-to-number (substring when 0 4)))
        (month (string-to-number (substring when 5 7)))
        (day (string-to-number (substring when 8 10))))
    (concat "<" (substring when 0 10) " "
            (aref techo-note--day-names
                  (decoded-time-weekday
                   (decode-time (encode-time (list 0 0 12 day month year nil nil t)) t)))
            (if (> (length when) 10) (concat " " (substring when 11 16) end) "")
            cookies ">")))

(defun techo-note--offset (seconds)
  "Return SECONDS east of UTC as an offset like +0100."
  (format "%s%02d%02d" (if (< seconds 0) "-" "+")
          (/ (abs seconds) 3600) (/ (% (abs seconds) 3600) 60)))

(defun techo-note--moment-local (moment zone)
  "Return (LOCAL . OFFSET): the moment When MOMENT shown in ZONE.
LOCAL is a local time When, to the minute; OFFSET is like +0100.  ZONE
is as `decode-time' takes it: nil this device's zone, t UTC, an offset
in seconds or a time zone rule.  From `techo-body--moment-local'."
  (let* ((time (encode-time (list (string-to-number (substring moment 17 19))
                                  (string-to-number (substring moment 14 16))
                                  (string-to-number (substring moment 11 13))
                                  (string-to-number (substring moment 8 10))
                                  (string-to-number (substring moment 5 7))
                                  (string-to-number (substring moment 0 4))
                                  nil nil t)))
         (local (decode-time time zone)))
    (cons (format "%04d-%02d-%02dT%02d:%02d" (decoded-time-year local)
                  (decoded-time-month local) (decoded-time-day local)
                  (decoded-time-hour local) (decoded-time-minute local))
          (techo-note--offset (decoded-time-zone local)))))

(defun techo-note--moment-property (value)
  "Read a moment property VALUE, \"MOMENT OFFSET\", as (MOMENT . SECONDS).
Anything else is `when-invalid'.  From `techo-body--moment-property'."
  (let ((parts (and value
                    (techo-note--match
                     "\\`\\(\\S-+\\) \\([+-]\\)\\([0-9]\\{2\\}\\)\\([0-5][0-9]\\)\\'" value)
                    (mapcar (lambda (n) (match-string n value)) '(1 2 3 4)))))
    (if (and parts (eq (techo-note--when-form (car parts)) 'moment))
        (cons (car parts)
              (* (if (equal (nth 1 parts) "-") -1 1)
                 (+ (* 3600 (string-to-number (nth 2 parts)))
                    (* 60 (string-to-number (nth 3 parts))))))
      (techo-note--refuse 'when-invalid value))))

;;;; Reading a Task

(defun techo-note--relative (line level)
  "Return LINE with LEVEL stars taken off when it is a heading."
  (if (techo-note--heading-level line) (substring line level) line))

(defun techo-note--absolute (line level)
  "Return LINE with LEVEL stars put on when it is a heading."
  (if (techo-note--heading-level line) (concat (make-string level ?*) line) line))

(defun techo-note--parse-heading (text context)
  "Parse TEXT, a managed heading's subtree, by its file's CONTEXT.
Return (:heading HEAD :planning PLANNING :drawer DRAWER :kind KIND
:level STARS :context CONTEXT :elements ELEMENTS), or refuse.  The
heading line (`techo-note--heading'), then a planning line, then the
property drawer a managed heading must have, then the elements as
`techo-note--classify' sorts them, relative to the heading's stars,
the local drawers being those the heading's own drawer and the
file's CONTEXT name.
Org's odd levels change nothing: stars are counted, not levels (C2).
A heading as deep as an inline task is `heading-too-deep'.  A Note, a
Project or a Journal is a file, never a heading (`kind-misplaced').  A
Contact's block is its own elements (slice M3d7; before, a Contact
was `outside-slice').  From `techo-body--parse-heading'."
  (let* ((parts (techo-note--heading-parts text context))
         (kind (plist-get parts :kind)))
    (append (list :heading (plist-get parts :heading) :planning (plist-get parts :planning)
                  :drawer (plist-get parts :drawer) :kind kind :level (plist-get parts :level)
                  :context context)
            (list :elements (techo-note--classify text (plist-get parts :skip)
                                                  (plist-get parts :drawer) (plist-get parts :level)
                                                  context (equal kind "contact"))))))

(defun techo-note--heading-parts (text context)
  "Read the lines of TEXT, a managed heading's subtree, above its elements.
Return (:heading HEAD :planning PLANNING :drawer DRAWER :kind KIND
:level STARS :skip LINES), LINES how many lines they are, or refuse,
as `techo-note--parse-heading' does before it sorts the elements: by
CONTEXT, its file's, the heading line, a planning line, which only a
Task may have (`planning-not-task'), then the property drawer and its
kind.  Pure; split from `techo-note--parse-heading' in slice M3d7."
  (let* ((lines (techo-note--lines text))
         (head (techo-note--heading (car lines) context))
         (level (plist-get head :level))
         (rest (cdr lines)) (planning nil))
    (when (>= level techo-note--inline-level)
      (techo-note--refuse 'heading-too-deep (techo-note--bare (car lines))))
    (when (and rest (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t))
      (setq planning (techo-note--planning-parse (car rest)) rest (cdr rest)))
    (unless (and rest (techo-note--match techo-note--properties-re
                                         (techo-note--bare (car rest)) t))
      (techo-note--refuse 'not-managed))
    (let* ((end (or (techo-note--drawer-end rest) (techo-note--refuse 'drawer-invalid)))
           (drawer (techo-note--drawer-parse (seq-take rest (1+ end))))
           (kind (techo-note--drawer-get drawer "TECHO_KIND")))
      (cond ((null kind) (techo-note--refuse 'not-managed))
            ((not (member kind '("note" "project" "journal" "task" "contact")))
             (techo-note--refuse 'kind-unknown kind))
            ((not (member kind techo-note--heading-kinds))
             (techo-note--refuse 'kind-misplaced kind)))
      (when (and planning (not (equal kind "task")))
        (techo-note--refuse 'planning-not-task))
      (list :heading head :planning planning :drawer drawer :kind kind :level level
            :skip (+ 2 end (if planning 1 0))))))

(defun techo-note--heading-meta (doc)
  "Return the text of the heading DOC above its elements.
Its heading line, its planning line, and its property drawer."
  (concat (plist-get (plist-get doc :heading) :line)
          (if (plist-get doc :planning)
              (techo-note--planning-render (plist-get doc :planning))
            "")
          (techo-note--drawer-render (plist-get doc :drawer))))

(defun techo-note--status (keyword context)
  "Return the Task status of the heading KEYWORD, by a file's CONTEXT.
A done keyword of CONTEXT's in its WONTDO set is WONTDO, another done
keyword DONE, and any other keyword, or none, TODO (decision 5)."
  (cond ((not (member keyword (plist-get context :done))) "TODO")
        ((member keyword (plist-get context :wontdo)) "WONTDO")
        (t "DONE")))

(defun techo-note--when-at (doc key)
  "Return the When the heading DOC's planning line gives KEY, or nil.
KEY is \"DEADLINE\" or \"SCHEDULED\".  A timestamp the contract cannot
read is `planning-unreadable'.  While the TECHO_KEY property's moment
shows as that timestamp at its offset, the When is the moment (F3).
From `techo-body--when-at'."
  (let* ((item (techo-note--planning-item (plist-get doc :planning) key))
         (parsed (and item (or (techo-note--timestamp-parse (nth 3 item))
                               (techo-note--refuse 'planning-unreadable (nth 3 item)))))
         (moment (techo-note--drawer-get (plist-get doc :drawer) (concat "TECHO_" key))))
    (when parsed
      (or (and moment
               (let ((stored (techo-note--moment-property moment)))
                 (and (equal (car (techo-note--moment-local (car stored) (cdr stored)))
                             (car parsed))
                      (car stored))))
          (car parsed)))))

(defun techo-note--heading-value (doc &optional index)
  "Return the value of the Task in the heading DOC, or refuse.
As a file node's (`techo-note--value'), in the prototype's order: the
ID, a title keyword in the subtree (`body-has-title', where it would
be the file's title), the drawer's fields; then the slice's limits, a
TECHO_ID taken for the pair INDEX names alone (slice M3e1).
Its title is the heading's, without keyword, priority cookie or
native tags, which are local text (F1); its body the rest of the
subtree with every heading made relative, or, when it is not Org, its
one source block's, unescaped (slice M3d1).  Its props are `status'
from the keyword, then `deadline' and `scheduled' from the planning
line, each when it has one.  `CLOSED:' is local text (decision 6).
A Contact's props are its block's, :keep with none, its keyword local
text as a Task's priority cookie is (`techo-note--contact', slice
M3d7).  From `techo-body--value', for a heading."
  (let* ((drawer (plist-get doc :drawer))
         (elements (plist-get doc :elements))
         (get (lambda (key) (techo-note--drawer-get drawer key)))
         (head (plist-get doc :heading))
         (org-id (or (funcall get "ID") (techo-note--refuse 'no-id)))
         (id (or (funcall get "TECHO_ID") org-id))
         (lines (mapcar (lambda (line) (techo-note--relative line (plist-get doc :level)))
                        (techo-note--body-lines elements)))
         (type (techo-note--content-type (funcall get "TECHO_CONTENT_TYPE"))))
    (unless (techo-note-v7-p id) (techo-note--refuse 'id-not-v7 id))
    (when (assq 'title elements)
      (techo-note--refuse 'body-has-title (cdr (assq 'title elements))))
    (unless (or (techo-note--org-body-p type)
                (techo-note--source-block-p lines))
      (techo-note--refuse 'foreign-body-malformed))
    (let* ((fields (techo-note--fields get id))
           (contact (equal (plist-get doc :kind) "contact"))
           (deadline (and (not contact) (techo-note--when-at doc "DEADLINE")))
           (scheduled (and (not contact) (techo-note--when-at doc "SCHEDULED")))
           (props (if contact
                      (techo-note--contact elements)
                    (append (list (cons 'status (techo-note--status
                                                 (plist-get head :keyword)
                                                 (plist-get doc :context))))
                            (and deadline (list (cons 'deadline deadline)))
                            (and scheduled (list (cons 'scheduled scheduled)))))))
      (techo-note--limits get org-id index)
      (append
       (list :id id :kind (plist-get doc :kind)
             :title (techo-note--normal-title (plist-get head :title))
             :body (techo-note--normal-body (if (techo-note--org-body-p type)
                                                (apply #'concat lines)
                                              (techo-note--block-body lines)))
             :content-type type
             :tags (nth 0 fields)
             :props props)
       (nth 2 fields)
       (techo-note--parent-field (nth 1 fields))))))

(defun techo-note--subtree-level (text start end)
  "Return the stars of the heading at START when START to END is its subtree.
In TEXT: START begins a heading line, every other heading before END
has more stars, and END is TEXT's end or begins a heading with no
more.  Nil otherwise."
  (let ((line (lambda (at) (substring text at (or (string-search "\n" text at) (length text))))))
    (when-let* ((level (and (<= 0 start) (< start end) (<= end (length text))
                            (or (= start 0) (eq (aref text (1- start)) ?\n))
                            (techo-note--heading-level (funcall line start)))))
      (and (let ((pos start) (inside t))
             (while (and inside (setq pos (string-search "\n*" text pos)) (< (1+ pos) end))
               (let ((stars (techo-note--heading-level (funcall line (1+ pos)))))
                 (when (and stars (<= stars level)) (setq inside nil)))
               (setq pos (1+ pos)))
             inside)
           (or (= end (length text))
               (and (eq (aref text (1- end)) ?\n)
                    (let ((stars (techo-note--heading-level (funcall line end))))
                      (and stars (<= stars level)))))
           level))))

(defun techo-note-heading-project (text start end &optional context config)
  "Read the Task heading from START to END of TEXT, a Task file's, into a value.
Return (:value VALUE), or (:refused RULE :detail DETAIL).  START and
END are the heading's subtree, as `techo-note-file-nodes' gives them;
any other bounds are `not-a-subtree'.  CONTEXT is the file's
\(`techo-note-file-context'), read from TEXT when nil.  VALUE is a
plist of :id :kind :title :body :content-type :tags :props, as a file
node's, and :parent last when TECHO_PARENT names one.  :kind is
\"task\"; :props is ((status . STATUS)), then (deadline . WHEN) and
\(scheduled . WHEN) when the planning line has them; the link sets as
a file node's (slice M3d3).  Nothing local is in it: the keyword, the
priority cookie, native tags, `CLOSED:', a timestamp's repeater,
warning and range end, other properties, and local-only text.  A
Contact's heading reads alike, :kind \"contact\": its :props every
member its `:TECHO_CONTACT:' block holds, an alist, nil for `{}', or
:keep with no block, and a block Emacs cannot hold exactly as JSON is
`contact-invalid' (`techo-note--contact', slice M3d7).  CONFIG's
`:index' is a re-key index, as `techo-note-project' takes it (slice
M3e1); its `:any-pair' takes a pair not known yet, `:org-id' in the
answer, as there (slice M4b1).  From `techo-body-project', for a
heading."
  (catch 'techo-note-refused
    (unless (techo-note--subtree-level text start end)
      (techo-note--refuse 'not-a-subtree))
    (let* ((index (techo-note--config-index config))
           (doc (techo-note--parse-heading (substring text start end)
                                           (or context (techo-note-file-context text)))))
      (append (list :value (techo-note--heading-value doc index))
              (techo-note--pair-org-id (plist-get doc :drawer) index)))))

(defun techo-note-heading-local-text-p (text start end &optional context)
  "Return non-nil when there is local-only text in the Task START to END of TEXT.
As `techo-note-local-text-p' reads a file node's, for a heading's
subtree read by its file's CONTEXT, read from TEXT when nil; nil for
bounds that are no subtree, or a heading that is no Task or Contact.  Local text
elsewhere in TEXT, in a sibling or between Tasks, is not this one's."
  (eq (catch 'techo-note-refused
        (and (techo-note--subtree-level text start end)
             (assq 'local (plist-get (techo-note--parse-heading
                                      (substring text start end)
                                      (or context (techo-note-file-context text)))
                                     :elements))
             'local))
      'local))

;;;; A Contact: a heading whose block holds its props (slice M3d7)

;; A Contact is a heading, as a Task is (decision D7(a)): its title the
;; full name, its tags, parent and links in its drawer, and its props,
;; the JSContact members, all of them, in a drawer at its log position,
;; `:TECHO_CONTACT:', as JSON (body-contract.md, "Contacts").  Its
;; props are one JSON value: compared with members in any order
;; (`techo-note--json-equal'), so the block's text is written only when
;; the value differs.  A block Emacs cannot hold exactly as a value is
;; refused, so no value read from one loses what it says.

(defconst techo-note--contact-members
  '((kind) (name) (organizations . map) (titles . map) (emails . map) (phones . map)
    (addresses . map) (anniversaries . map) (links . map) (onlineServices . map) (speakToAs))
  "The Contact members the guide lists; a map member holds entries by ID.
From `techo-body--contact-members'.")

(defconst techo-note--contact-required
  '((titles name) (emails address) (phones number) (anniversaries kind date) (links uri))
  "The member each entry of a map must hold, by the guide.
From `techo-body--contact-required'.")

(defconst techo-note--control-re (concat "[\0-\37\177" (string #x2028 #x2029) "]")
  "A control character, or a line or paragraph separator.")

(defconst techo-note--control-but-newline-re
  (concat "[\0-\t\v-\37\177" (string #x2028 #x2029) "]")
  "A control character but a newline, or a line or paragraph separator.")

(defun techo-note--json-equal (a b)
  "Return non-nil when the JSON values A and B are equal, members in any order.
Values as `json-parse-string' reads them into alists: an object's
members in any order, each once, an array's in order.  From
`techo-body--json-equal', which does not look for B's members in A."
  (cond ((and (vectorp a) (vectorp b))
         (and (= (length a) (length b)) (cl-every #'techo-note--json-equal a b)))
        ((and (listp a) (listp b))
         (let ((within (lambda (x y)
                         (cl-every (lambda (member)
                                     (let ((other (assq (car member) y)))
                                       (and other (techo-note--json-equal (cdr member)
                                                                          (cdr other)))))
                                   x))))
           (and (= (length a) (length b)) (funcall within a b) (funcall within b a))))
        (t (equal a b))))

(defun techo-note--json-duplicate-p (value)
  "Return non-nil when an object in the JSON VALUE names a member twice."
  (cond ((vectorp value) (cl-some #'techo-note--json-duplicate-p value))
        ((consp value)
         (or (/= (length value) (length (delete-dups (mapcar #'car value))))
             (cl-some (lambda (member) (techo-note--json-duplicate-p (cdr member))) value)))))

(defun techo-note--json-numbers-exact-p (json)
  "Return non-nil when each number in the JSON text is as Emacs writes it.
So `json-serialize' writes back what JSON says: `1', `1.5' and
`123456789012345678901234567890' are, and `1e2', `1.50', `-0' and a
number of more digits than a double holds are not."
  (let ((start 0) (exact t))
    (while (and exact
                ;; A string's characters unrolled, so that no long one
                ;; overflows the matcher's stack.
                (string-match "\"[^\"\\\\]*\\(?:\\\\.[^\"\\\\]*\\)*\"\\|-?[0-9][-+.eE0-9]*" json start))
      (let ((token (match-string 0 json)))
        (setq start (match-end 0))
        (unless (eq (aref token 0) ?\")
          (setq exact (equal (concat "[" token "]")
                             (json-serialize (json-parse-string (concat "[" token "]"))))))))
    exact))

(defun techo-note--contact-read (json)
  "Read JSON, a Contact block's text, into its props: an alist, nil for `{}'.
As `techo-http-json' reads a body, null as :null and false as :false.
Anything but one JSON object is `contact-invalid'; so is one Emacs
cannot hold exactly, so that what it writes back would say otherwise:
one `json-serialize' cannot write, nested past its depth, or any
other error looking, the detail `:unreadable' (M3d7's review: a block
past it signalled); a member named twice, the detail
`:duplicate-member', of which `json-serialize' writes one; a number
written otherwise than it writes it, the detail `:number-form'
\(`techo-note--json-numbers-exact-p').  An error only: a quit stops
the read.  From `techo-body--contact'."
  (let* ((props (condition-case nil
                    (json-parse-string json :object-type 'alist :null-object :null
                                       :false-object :false)
                  (json-error :invalid)))
         (problem (and (listp props)
                       (condition-case nil
                           (progn
                             ;; Written first: past its depth it stops, so
                             ;; the walks below go no deeper than it does.
                             (cond ((not (json-serialize props)))
                                   ((techo-note--json-duplicate-p props) :duplicate-member)
                                   ((not (techo-note--json-numbers-exact-p json)) :number-form)))
                         (error :unreadable)))))
    (cond ((not (listp props)) (techo-note--refuse 'contact-invalid))
          (problem (techo-note--refuse 'contact-invalid problem))
          (t props))))

(defun techo-note--contact-lines (elements)
  "Return the Contact block's lines among ELEMENTS, or nil when it has none."
  (cl-loop for element in elements when (eq (car element) 'contact) collect (cdr element)))

(defun techo-note--contact (elements)
  "Return the props of the Contact block among ELEMENTS, or :keep with none.
Its lines but the drawer's first and last, read as one JSON object
\(`techo-note--contact-read').  No block keeps the props as they are, as
no TECHO_TAGS keeps the tags.  From `techo-body--contact'."
  (let ((lines (techo-note--contact-lines elements)))
    (if lines
        (techo-note--contact-read (apply #'concat (butlast (cdr lines))))
      :keep)))

(defun techo-note--contact-block (props)
  "Return the Contact block for PROPS as elements: three lines.
`:TECHO_CONTACT:', PROPS as `json-serialize' writes them on one line,
and `:END:'."
  (list (cons 'contact ":TECHO_CONTACT:\n")
        (cons 'contact (concat (decode-coding-string (json-serialize props) 'utf-8) "\n"))
        (cons 'contact ":END:\n")))

(defun techo-note--contact-apply (elements props now)
  "Return ELEMENTS, a Contact's, with its block holding PROPS.
NOW is the props the block holds (`techo-note--contact').  PROPS :keep,
or equal to NOW in any member order (`techo-note--json-equal'), keep
ELEMENTS as they are, the block's every byte; other PROPS replace the
block in place, or, with none, go in after the local text at the log
position, before the body.  From `techo-body--apply'."
  (cond ((or (eq props :keep) (and (not (eq now :keep)) (techo-note--json-equal props now)))
         elements)
        ((techo-note--contact-lines elements)
         (let ((block (techo-note--contact-block props)) (out nil) (done nil))
           (dolist (element elements)
             (cond ((not (eq (car element) 'contact)) (push element out))
                   ((not done) (setq out (append (reverse block) out) done t))))
           (nreverse out)))
        (t (let ((top (cl-loop for element in elements while (eq (car element) 'local)
                               collect element)))
             (append top (techo-note--contact-block props) (nthcdr (length top) elements))))))

(defconst techo-note--contact-empty-refused t
  "Non-nil when an empty list or map in a Contact's block is refused, `empty'.
As the prototype has it (`techo-body--json-problem') and the guide
says (\"Nothing is ever empty\", a 400).  An empty string is refused
either way.")

(defun techo-note--json-problem (value key)
  "Return what the guide refuses in the JSON VALUE under KEY, or nil.
Nothing may be empty, and no string may hold a control character or a
line or paragraph separator, but a newline in an address's `full'.
An empty list or map is refused while `techo-note--contact-empty-refused'
is.  From `techo-body--json-problem'."
  (cond ((stringp value)
         (cond ((techo-note--match "\\`[ \t\n]*\\'" value) 'empty)
               ((techo-note--match (if (eq key 'full) techo-note--control-but-newline-re
                                     techo-note--control-re)
                                   value)
                'control)))
        ((vectorp value)
         (if (= (length value) 0) (and techo-note--contact-empty-refused 'empty)
           (cl-loop for x across value thereis (techo-note--json-problem x key))))
        ((null value) (and techo-note--contact-empty-refused 'empty))
        ((consp value)
         (cl-loop for (k . v) in value thereis (techo-note--json-problem v k)))))

(defun techo-note-contact-problems (props base)
  "List what today's guide refuses in the Contact PROPS, as (MEMBER WHY).
Only members whose value differs from the agreed BASE, both alists as
`techo-note--contact' reads them, are checked: what the server sent,
it took.  A member BASE lacks differs; one BASE holds differs when its
value is another JSON value (`techo-note--json-equal').  WHY is
`unknown-member', a member the guide does not list; `empty' or
`control' (`techo-note--json-problem'); and in a map's
entries `entry-id', an ID that is not 1 to 255 letters, digits, `-'
and `_', `missing', an entry without the member it must hold, and
`pref', one that is no whole number from 1 to 100.  A map, or an
entry, that is no object is not looked into: the server judges it.
In PROPS's order.  Pure; from `techo-body-contact-problems', slice
M3d7."
  (let (problems)
    (pcase-dolist (`(,key . ,value) props)
      (unless (let ((agreed (assq key base)))
                (and agreed (techo-note--json-equal value (cdr agreed))))
        (let ((spec (assq key techo-note--contact-members))
              (problem (techo-note--json-problem value key)))
          (cond ((null spec) (push (list key 'unknown-member) problems))
                (problem (push (list key problem) problems))
                ((and (eq (cdr spec) 'map) (consp value))
                 (pcase-dolist (`(,entry . ,fields) value)
                   (unless (techo-note--match "\\`[A-Za-z0-9_-]\\{1,255\\}\\'" (symbol-name entry))
                     (push (list key 'entry-id) problems))
                   (when (listp fields)
                     (dolist (needed (cdr (assq key techo-note--contact-required)))
                       (unless (assq needed fields) (push (list key 'missing) problems)))
                     (let ((pref (alist-get 'pref fields)))
                       (when (and pref (not (and (integerp pref) (<= 1 pref 100))))
                         (push (list key 'pref) problems))))))))))
    (nreverse problems)))

;;;; Writing a value into a Task

(defun techo-note--first-keyword (status context)
  "Return the first keyword of a file's CONTEXT showing STATUS, or refuse.
The first not-done keyword for TODO, the first done keyword not in the
WONTDO set for DONE, the first of the WONTDO set that is a done
keyword for WONTDO; with none, `no-todo-keyword', `no-done-keyword' or
`no-wontdo-keyword'.  A status that is none of the three is
`unrepresentable'.  From `techo-body--first-keyword'."
  (let ((done (plist-get context :done)) (wontdo (plist-get context :wontdo)))
    (pcase status
      ("TODO" (or (car (plist-get context :todo)) (techo-note--refuse 'no-todo-keyword)))
      ("DONE" (or (cl-find-if-not (lambda (keyword) (member keyword wontdo)) done)
                  (techo-note--refuse 'no-done-keyword)))
      ("WONTDO" (or (cl-find-if (lambda (keyword) (member keyword done)) wontdo)
                    (techo-note--refuse 'no-wontdo-keyword)))
      (_ (techo-note--refuse 'unrepresentable :status)))))

(defun techo-note--keyword-for (status keyword context)
  "Return the keyword for STATUS: KEYWORD itself when showing STATUS already.
So NEXT stays for TODO, and a heading with no keyword stays without
one.  Otherwise the first that shows it (`techo-note--first-keyword').
CONTEXT is the file's.  From `techo-body--keyword-for'."
  (if (equal (techo-note--status keyword context) status)
      keyword
    (techo-note--first-keyword status context)))

(defun techo-note--set-when (doc key when zone)
  "Return the heading DOC with its planning line's KEY showing the When WHEN.
WHEN nil removes that timestamp, and the line when none is left.  A
timestamp whose When is WHEN already is kept as written; another is
replaced, keeping its repeater and warning, and its range end while it
has a time; a new one goes at the end of the line, or on a new line
right after the heading.  A moment is shown as the local time in ZONE
\(`techo-note--moment-local') and kept whole in the TECHO_KEY property;
a stale one goes.  `CLOSED:' is never touched.  From
`techo-body--set-when'."
  (let ((now (techo-note--when-at doc key))
        (property (concat "TECHO_" key)))
    (cond
     ((and (equal now when)
           (or (eq (techo-note--when-form when) 'moment)
               (null (techo-note--drawer-get (plist-get doc :drawer) property))))
      doc)
     ;; The planning line shows WHEN already; its moment property is stale.
     ((equal now when)
      (plist-put doc :drawer (techo-note--drawer-set (plist-get doc :drawer) property nil)))
     (t
      (let* ((planning (or (plist-get doc :planning)
                           (list :indent "" :items nil :trail "" :eol "\n")))
             (item (techo-note--planning-item planning key))
             (old (and item (techo-note--timestamp-parse (nth 3 item))))
             (moment (and when (eq (techo-note--when-form when) 'moment)
                          (techo-note--moment-local when zone)))
             (stamp (and when (techo-note--timestamp-render
                               (if moment (car moment) when)
                               (or (nth 1 old) "") (or (nth 2 old) ""))))
             (items (plist-get planning :items)))
        (setq items (cond ((null when) (remq item items))
                          (item (mapcar (lambda (i)
                                          (if (eq i item) (list (nth 0 i) (nth 1 i) (nth 2 i) stamp) i))
                                        items))
                          (t (append items (list (list (if items " " "") key " " stamp))))))
        (when (and items (not (equal (caar items) "")))
          (setq items (cons (cons "" (cdar items)) (cdr items))))
        (thread-first doc
                      (plist-put :planning (and items (plist-put (copy-sequence planning)
                                                                 :items items)))
                      (plist-put :drawer (techo-note--drawer-set
                                          (plist-get doc :drawer) property
                                          (and moment (concat when " " (cdr moment)))))))))))

(defun techo-note--heading-apply (doc value zone &optional parent-title index)
  "Return the heading DOC changed to hold the Task VALUE.
Only what VALUE changes: the title's span of the heading line, the
keyword only when it does not show VALUE's status already, the
planning line's timestamps one by one and their moments shown in
ZONE, the properties the contract owns (`techo-note--apply-drawer',
PARENT-TITLE a new parent's description), and the body with its
headings made absolute (`techo-note--apply-body').  A `deadline' or
`scheduled' that is no When is `when-invalid'.  An incoming status
never adds, changes or removes `CLOSED:' (decision 6).  A Contact has
no keyword or planning line to write: its props go into its block
\(`techo-note--contact-apply', slice M3d7).  Its `:expected' is as
`techo-note--apply''s, and INDEX too (slice M3e2).  From
`techo-body--apply', for a Task and a Contact."
  (let* ((context (plist-get doc :context))
         (now (techo-note--heading-value doc index))
         (props (plist-get value :props))
         (task (equal (plist-get value :kind) "task"))
         (level (plist-get doc :level))
         (expected :same))
    (unless (and (equal (plist-get now :id) (plist-get value :id))
                 (equal (plist-get now :kind) (plist-get value :kind)))
      (techo-note--refuse 'identity-mismatch))
    ;; The guide's three forms only: no timestamp shows another.
    (when task
      (dolist (key '(deadline scheduled))
        (let ((when (alist-get key props)))
          (unless (or (null when) (techo-note--when-form when))
            (techo-note--refuse 'when-invalid when)))))
    (unless (equal (plist-get now :title) (plist-get value :title))
      (setq doc (plist-put doc :heading (techo-note--heading-set
                                         (plist-get doc :heading) 'title
                                         (plist-get value :title) context))))
    (when task
      (let* ((head (plist-get doc :heading))
             (keyword (techo-note--keyword-for (alist-get 'status props)
                                               (plist-get head :keyword) context)))
        (unless (equal keyword (plist-get head :keyword))
          (setq doc (plist-put doc :heading (techo-note--heading-set head 'keyword keyword context)))))
      (setq doc (techo-note--set-when doc "DEADLINE" (alist-get 'deadline props) zone))
      (setq doc (techo-note--set-when doc "SCHEDULED" (alist-get 'scheduled props) zone)))
    (setq doc (plist-put doc :drawer (techo-note--apply-drawer (plist-get doc :drawer)
                                                               now value parent-title)))
    (unless task
      (setq doc (plist-put doc :elements (techo-note--contact-apply (plist-get doc :elements)
                                                                    props (plist-get now :props)))))
    (let ((rebodied (techo-note--apply-body
                     (plist-get doc :elements)
                     (techo-note--body-text-lines value (plist-get doc :elements) level)
                     (techo-note--heading-meta doc) (plist-get doc :drawer) level context)))
      (when rebodied
        (setq doc (plist-put doc :elements (car rebodied)) expected (cdr rebodied))))
    (plist-put doc :expected expected)))

(defun techo-note--context-kept (text start end subtree)
  "Refuse SUBTREE, to replace START to END of TEXT, for a change of context.
A #+TODO:, #+SEQ_TODO:, #+TYP_TODO: or #+PROPERTY: line in a body is
the whole file's (`techo-note-file-context'): one that came in, went
or changed could change what every other heading's keyword reads as,
and so its status, or which of its drawers are local text.  With
SUBTREE in place, the file's TODO keywords must be as they are now, or
the write is `unrepresentable', the detail `:keywords', and so must
the drawers its settings name, or the detail is `:drawers'."
  (when (let ((case-fold-search t))
          (or (string-match-p techo-note--context-line-re subtree)
              (string-match-p techo-note--context-line-re (substring text start end))))
    (let ((was (techo-note-file-context text))
          (now (techo-note-file-context
                (concat (substring text 0 start) subtree (substring text end)))))
      (unless (and (equal (plist-get was :todo) (plist-get now :todo))
                   (equal (plist-get was :done) (plist-get now :done)))
        (techo-note--refuse 'unrepresentable :keywords))
      (unless (equal (plist-get was :drawers) (plist-get now :drawers))
        (techo-note--refuse 'unrepresentable :drawers)))))

(defun techo-note-heading-inject (text start end value &optional parent-title zone context
                                       config)
  "Write the Task VALUE into the heading from START to END of TEXT, a Task file.
Return (:text SUBTREE :hash HASH), SUBTREE the heading's new subtree,
ending in a newline, and HASH the SHA-256 of the bytes it replaces
\(`techo-note-node-hash'), for `techo-note-splice' to put SUBTREE in
only over them; or (:refused RULE :detail DETAIL).  START and END are
as `techo-note-heading-project' takes them, and CONTEXT the file's,
read from TEXT when nil.  Only what VALUE changes is written
\(`techo-note--heading-apply'): the keyword only when the present one
does not show VALUE's status, which `no-todo-keyword',
`no-done-keyword' or `no-wontdo-keyword' refuse when no keyword shows
it; the planning timestamps one by one, with their repeaters,
warnings and range ends kept, and a moment shown in ZONE, this
device's when nil, beside its TECHO_DEADLINE or TECHO_SCHEDULED, a
When of no form `when-invalid'; the title's span, the priority cookie,
native tags and a carriage return ending the line kept; a new parent
as `[[id:X][PARENT-TITLE]]'; the body with its headings put under the
heading, never beside it, and its local-only text kept in place by its
anchors, as a Note's (`techo-note-inject').  `CLOSED:' is never added,
changed or removed.  SUBTREE projects back to VALUE, normalised, or it
is refused, `unrepresentable'; so is one that changes the file's
context (`techo-note--context-kept').  A link property is never
written, as in a Note (`techo-note--without-links', slice M3d3).  A
Contact VALUE's props go into its block only when they are another
JSON value than it holds, in any member order; :keep leaves it as it
is (`techo-note--contact-apply', slice M3d7).  CONFIG's `:index' reads
the subtree and the one written as `techo-note-inject' reads a Note
\(slice M3e2).  From `techo-body-inject', for a heading."
  (catch 'techo-note-refused
    (cond ((string-search "\n" (plist-get value :title))
           (techo-note--refuse 'unrepresentable :title))
          ((or (string-search "\0" (plist-get value :title))
               (string-search "\0" (plist-get value :body)))
           (techo-note--refuse 'unrepresentable :nul)))
    (unless (techo-note--subtree-level text start end)
      (techo-note--refuse 'not-a-subtree))
    (let* ((context (or context (techo-note-file-context text)))
           (index (plist-get config :index))
           (want (techo-note--without-links (techo-note-normal value)))
           (changed (techo-note--heading-apply
                     (techo-note--parse-heading
                      (techo-note--normal-body (substring text start end)) context)
                     want zone parent-title index))
           (new (techo-note--normal-body (concat (techo-note--heading-meta changed)
                                                 (mapconcat #'cdr (plist-get changed :elements) ""))))
           (back (catch 'techo-note-refused
                   (let ((doc (techo-note--parse-heading new context)))
                     (list :value (techo-note--heading-value doc index)
                           :runs (techo-note--runs (plist-get doc :elements)))))))
      (techo-note--read-back want changed back)
      (techo-note--context-kept text start end new)
      (list :text new :hash (techo-note-node-hash text start end)))))

(defun techo-note--context-line-p (line)
  "Return non-nil for LINE, (KEY . VALUE), a setting of how its file's nodes read.
A TODO keyword line, or a #+PROPERTY: line for LOG_INTO_DRAWER or
CLOCK_INTO_DRAWER, in any case, with a + or none."
  (or (not (equal (car line) "PROPERTY"))
      (let ((case-fold-search t))
        (string-match-p "\\`\\(?:LOG\\|CLOCK\\)_INTO_DRAWER\\+?\\(?:[ \t]\\|\\'\\)" (cdr line)))))

(defun techo-note-heading-new (value level context &optional parent-title zone)
  "Return the text of a new Task heading at LEVEL stars holding VALUE.
\(:text SUBTREE), or (:refused RULE :detail DETAIL).  Its keyword is
the first keyword of CONTEXT, a file's, that shows VALUE's status, so
a TODO Task shows as `* TODO'; its drawer holds its ID and kind, then
what `techo-note-heading-inject' writes, PARENT-TITLE and ZONE as that
takes them.  The heading goes into a file it is not in yet, so a body
holding a line that would set how the file's other nodes read, as Org
reads one (`techo-note--context-lines'), is refused, `unrepresentable':
a TODO keyword line, the detail `:keywords', or a #+PROPERTY: line for
LOG_INTO_DRAWER or CLOCK_INTO_DRAWER, the detail `:drawers'.  A
Contact's heading has no keyword, and its block holds VALUE's props,
`{}' for none (slice M3d7).  From `techo-body--fresh'."
  (catch 'techo-note-refused
    (let* ((fresh (concat (make-string level ?*)
                          (if (equal (plist-get value :kind) "contact")
                              ""
                            (concat " " (techo-note--first-keyword
                                         (or (alist-get 'status (plist-get value :props)) "TODO")
                                         context)))
                          " \n:PROPERTIES:\n:ID: " (plist-get value :id)
                          "\n:TECHO_KIND: " (plist-get value :kind) "\n:END:\n"))
           (new (techo-note-heading-inject fresh 0 (length fresh)
                                           (if (and (equal (plist-get value :kind) "contact")
                                                    (memq (plist-get value :props) '(nil :keep)))
                                               (plist-put (copy-sequence value) :props nil)
                                             value)
                                           parent-title zone context))
           (line (and (plist-get new :text)
                      (seq-find #'techo-note--context-line-p
                                (techo-note--context-lines (plist-get new :text))))))
      (when line
        (techo-note--refuse 'unrepresentable
                            (if (equal (car line) "PROPERTY") :drawers :keywords)))
      (if (plist-get new :text) (list :text (plist-get new :text)) new))))

;;;; A Task file's headings

(defun techo-note--managed (lines)
  "Return (KIND . ID) of the heading LINES start with, when it is managed.
Managed is a property drawer, as Org reads one, that holds
TECHO_KIND: right after the heading, or after its planning line, a
`:PROPERTIES:' line, property lines, then `:END:', in any case.  ID is
TECHO_ID, else ID, as written, or nil when it has neither.  Nil for
any other heading.  From `techo-body--heading-id'."
  (let ((rest (cdr lines)) (keys nil) (closed nil))
    (when (and rest (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t))
      (setq rest (cdr rest)))
    (when (and rest (techo-note--match techo-note--properties-re (techo-note--bare (car rest)) t))
      (setq rest (cdr rest))
      (while (and rest (not closed))
        (let ((bare (techo-note--bare (car rest))))
          (cond ((techo-note--match techo-note--end-re bare t) (setq closed 'end))
                ((techo-note--match techo-note--property-re bare)
                 (push (cons (upcase (match-string 2 bare)) (or (match-string 4 bare) "")) keys))
                (t (setq closed 'broken))))
        (setq rest (cdr rest)))
      (setq keys (nreverse keys))
      (and (eq closed 'end) (assoc "TECHO_KIND" keys)
           (cons (cdr (assoc "TECHO_KIND" keys))
                 (cdr (or (assoc "TECHO_ID" keys) (assoc "ID" keys))))))))

(defun techo-note-file-nodes (text)
  "List the managed headings of TEXT, a Task file's, in order.
Each is (:id ID :kind KIND :level STARS :start START :end END :twice
TWICE).  A heading is managed when its own property drawer, as Org
reads it, has TECHO_KIND (`techo-note--managed'); ID is TECHO_ID, else
ID, nil when it has neither, which its projection refuses.  KIND is as
written.  STARS counts the heading's stars, whatever Org's odd levels.
START and END are character offsets in TEXT of the heading's subtree:
from the start of its heading line up to the start of the next heading
with as many stars or fewer, or TEXT's end.  So the subtree takes the
blank lines and text before that heading, as Org's does, two adjacent
Tasks share no character and leave none between them, and the text
before the first heading and under unmanaged headings that hold no
Task is no node's.  A managed heading inside another is listed with
it: the outer one's projection refuses it, `nested-managed' (F5).
TWICE is non-nil when another heading in TEXT has the same ID, a
yanked copy: both are listed, and neither is chosen.  Pure."
  (let ((pos 0) (rest (techo-note--lines text)) (heads nil) (ids (make-hash-table :test #'equal)))
    (while rest
      (let ((level (techo-note--heading-level (car rest))))
        (when level (push (list level pos rest) heads)))
      (setq pos (+ pos (length (car rest))) rest (cdr rest)))
    (setq heads (nreverse heads))
    (let ((nodes (cl-loop for tail on heads
                          for (level start lines) = (car tail)
                          for managed = (techo-note--managed lines)
                          when managed
                          collect (list :id (cdr managed) :kind (car managed) :level level
                                        :start start
                                        :end (or (cl-loop for (other at) in (cdr tail)
                                                          when (<= other level) return at)
                                                 (length text))))))
      (dolist (node nodes)
        (when (plist-get node :id)
          (puthash (plist-get node :id) (1+ (gethash (plist-get node :id) ids 0)) ids)))
      (mapcar (lambda (node)
                (append node (list :twice (> (gethash (plist-get node :id) ids 0) 1))))
              nodes))))

(defun techo-note-splice (text start end subtree &optional expected)
  "Return TEXT with the subtree from START to END made SUBTREE.
\(:text NEW :start START :end NEW-END), NEW-END where SUBTREE ends in
NEW, or (:refused RULE :detail nil).  Every character outside the
subtree is kept: NEW is TEXT's first START characters, SUBTREE, then
TEXT from END on.  START to END must be a heading's whole subtree in
TEXT, and START to NEW-END one in NEW at the same stars, so the heading
after it, a sibling's, is untouched and no line of SUBTREE escapes it:
else `not-a-subtree'.  EXPECTED, when given, is what the subtree held
when SUBTREE was made from it: its bytes, as `techo-note-node-bytes'
gives them, or their SHA-256, as `techo-note-node-hash' and
`techo-note-heading-inject' give it.  A subtree that holds anything
else now changed since, and would lose that change: it is refused,
`changed-underneath'.  The node's own bytes are then
`techo-note-node-bytes' of NEW, START and NEW-END."
  (catch 'techo-note-refused
    (let ((level (or (techo-note--subtree-level text start end)
                     (techo-note--refuse 'not-a-subtree)))
          (new (concat (substring text 0 start) subtree (substring text end)))
          (new-end (+ start (length subtree))))
      (unless (or (null expected)
                  (equal expected (if (string-match-p "\\`[0-9a-f]\\{64\\}\\'" expected)
                                      (techo-note-node-hash text start end)
                                    (techo-note-node-bytes text start end))))
        (techo-note--refuse 'changed-underneath))
      (unless (eql (techo-note--subtree-level new start new-end) level)
        (techo-note--refuse 'not-a-subtree))
      (list :text new :start start :end new-end))))

(defun techo-note-node-bytes (text start end)
  "Return the bytes of the node from START to END of TEXT: UTF-8, Unix lines.
As the file holds them, for a hash of the node alone."
  (encode-coding-string (substring text start end) 'utf-8-unix t))

(defun techo-note-node-hash (text start end)
  "Return the SHA-256 of the node from START to END of TEXT, in hex.
Of its bytes, as `techo-note-node-bytes' gives them."
  (secure-hash 'sha256 (techo-note-node-bytes text start end)))

(defun techo-note-heading-enrol-text (text start id &optional kind pair)
  "Enrol the heading at START of TEXT: (:text NEW :id NODE-ID), or a refusal.
NEW is TEXT with a drawer for the heading, of KIND, \"task\" the
default; NODE-ID the heading's ID in it: the v7 `ID' it holds already,
or else ID, the caller's (`techo-sync-uuid').  The drawer goes right
after the heading line, or after its planning line: `:PROPERTIES:',
`:ID:', `:TECHO_KIND:' KIND, `:TECHO_TAGS:' `[]' and
`:TECHO_CONTENT_TYPE:' `text/org', `:END:'.  A heading with a
property drawer already gets each key it lacks at that drawer's end,
in its indentation; its own tags, content type and every other line
are kept.  Nothing else in TEXT changes, but a newline put after the
heading's last line when TEXT ends there.  Nothing is written, and the
rule refusing it is returned, for what could never sync: START at no
heading, `not-a-subtree'; a heading managed already, `outside-slice',
the detail `managed'; a drawer Org does not read as one,
`drawer-invalid'; a heading inside a managed one, or holding one,
`nested-managed' (F5); and any rule the heading, so enrolled, would
project by (`techo-note-heading-project'): among them an Org ID that is
no v7 UUID, `id-not-v7' (A1), and, for a Contact, a planning line,
`planning-not-task'.  A Contact gets a block
`{}' after the drawer and the local text at its log position, unless
it has a block there already, which is kept (slice M3d7).

PAIR non-nil: an Org ID is taken as `techo-note-file-enrol-text' takes
a file's, a blank one filled and a pair kept, `:org-id' in the answer
for a pair (`techo-note--drawer-enrolled', slice M4b1).  A managed
heading that lacks only that line gains it, and nothing else, no
block either.  PAIR `back': ID is the node's already, its TECHO_ID line
lost, and goes back as that function's BACK puts one (slice M4b2).
With PAIR nil an Org ID is refused.  After `techo-note-enrol-text'."
  (catch 'techo-note-refused
    (let ((lines (and (<= 0 start) (< start (length text))
                      (or (= start 0) (eq (aref text (1- start)) ?\n))
                      (techo-note--lines (substring text start)))))
      (unless (and lines (techo-note--heading-level (car lines)))
        (techo-note--refuse 'not-a-subtree))
      (let ((meta (list (techo-note--normal-body (car lines)))) (rest (cdr lines))
            (old nil))
        (when (and rest (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t))
          (push (techo-note--normal-body (car rest)) meta)
          (setq rest (cdr rest)))
        (when (and rest (techo-note--match techo-note--properties-re
                                           (techo-note--bare (car rest)) t))
          (let ((end (techo-note--drawer-end rest)))
            ;; Under PAIR the parse below refuses a line, naming it.
            (unless (and end (or pair
                                 (cl-every (lambda (line)
                                             (techo-note--match techo-note--property-re
                                                                (techo-note--bare line)))
                                           (seq-subseq rest 1 end))))
              (techo-note--refuse 'drawer-invalid))
            (setq old (mapcar #'techo-note--normal-body (seq-take rest (1+ end)))
                  rest (nthcdr (1+ end) rest))))
        (let* ((drawer (if old (techo-note--drawer-parse old)
                         (list :begin ":PROPERTIES:\n" :entries nil :end ":END:\n")))
               (managed (techo-note--drawer-get drawer "TECHO_KIND"))
               (properties (list (cons "TECHO_KIND" (or kind "task")) (cons "TECHO_TAGS" "[]")
                                 (cons "TECHO_CONTENT_TYPE" "text/org")))
               (enrolled (cond (pair (techo-note--drawer-enrolled drawer id properties
                                                                  (eq pair 'back)))
                               (managed (techo-note--refuse 'outside-slice 'managed))
                               (t (cons (techo-note--drawer-completed
                                         drawer (cons (cons "ID" id) properties))
                                        (or (techo-note--drawer-get drawer "ID") id))))))
          (when pair
            (techo-note--refuse-inner-drawer old)
            (techo-note--refuse-late-drawer rest))
          (let* ((new (concat (substring text 0 start) (apply #'concat (reverse meta))
                              (techo-note--drawer-render (car enrolled)) (apply #'concat rest)))
                 (new (if (and (equal kind "contact") (not managed) (not (eq pair 'back)))
                          (techo-note--contact-enrolled new start)
                        new))
                 (nodes (techo-note-file-nodes new))
                 (node (seq-find (lambda (node) (= (plist-get node :start) start)) nodes))
                 (read (techo-note-heading-project new start (plist-get node :end) nil
                                                   (and pair '(:any-pair t)))))
            ;; Another managed heading around it, or in it: one of the two
            ;; could never sync.
            (when (seq-some (lambda (other)
                              (and (not (eq other node))
                                   (or (< (plist-get other :start) start (plist-get other :end))
                                       (< start (plist-get other :start) (plist-get node :end)))))
                            nodes)
              (techo-note--refuse 'nested-managed))
            (techo-note--enrolled-read read (cdr enrolled))
            (append (list :text new :id (cdr enrolled))
                    (and (plist-get read :org-id)
                         (list :org-id (plist-get read :org-id))))))))))

(defun techo-note--contact-enrolled (text start)
  "Return TEXT with the Contact heading at START given a block `{}'.
The heading's subtree, a managed one, gets it as an injection puts one
in (`techo-note--contact-apply'); one with a block already, or that
does not parse, is TEXT as it is, for its projection to judge."
  (let* ((node (seq-find (lambda (node) (= (plist-get node :start) start))
                         (techo-note-file-nodes text)))
         (end (plist-get node :end))
         (new (and node
                   (catch 'techo-note-refused
                     (let ((doc (techo-note--parse-heading (substring text start end)
                                                           (techo-note-file-context text))))
                       (and (not (techo-note--contact-lines (plist-get doc :elements)))
                            (concat (substring text 0 start) (techo-note--heading-meta doc)
                                    (mapconcat #'cdr (techo-note--contact-apply
                                                      (plist-get doc :elements) nil :keep)
                                               "")
                                    (substring text end))))))))
    (if (stringp new) new text)))

(defun techo-note-heading-closed (text start end zone)
  "Return the `closed' of the Task from START to END of TEXT, in milliseconds.
From its heading's `CLOSED:' timestamp, read as a time in ZONE, as
`encode-time' takes it: nil this device's zone, t UTC, an offset in
seconds or a time zone rule.  Milliseconds since 1970 in UTC, the form
the guide's \"A Task\" gives `closed'.  Nil with no `CLOSED:' line, one
the contract cannot read, or one before 1970, and for bounds that are
no heading's subtree.  The heading's status is not looked at: a TODO
heading with a `CLOSED:' line left from before gets its time too, and
the shell sends it only with a Task made already finished (A5); with
none, Techo takes the time the Task is made.  Pure."
  (let* ((lines (and (techo-note--subtree-level text start end)
                     (techo-note--lines (substring text start end))))
         (planning (and (cadr lines)
                        (techo-note--match techo-note--planning-re (techo-note--bare (cadr lines)) t)
                        (catch 'techo-note-refused (techo-note--planning-parse (cadr lines)))))
         (stamp (and (not (plist-get planning :refused))
                     (nth 3 (techo-note--planning-item planning "CLOSED"))))
         (when (and stamp (string-match "\\`[[<]\\(.*\\)[]>]\\'" stamp)
                    (car (techo-note--timestamp-parse (concat "<" (match-string 1 stamp) ">"))))))
    (when when
      (let* ((year (string-to-number (substring when 0 4)))
             (month (string-to-number (substring when 5 7)))
             (day (string-to-number (substring when 8 10)))
             (hour (if (> (length when) 10) (string-to-number (substring when 11 13)) 0))
             (minute (if (> (length when) 10) (string-to-number (substring when 14 16)) 0))
             (seconds (time-convert (encode-time (list 0 minute hour day month year nil -1 zone))
                                    'integer)))
        (and (>= seconds 0) (* 1000 seconds))))))

(defun techo-note-heading-closed-line-p (text start end)
  "Return non-nil when the Task from START to END of TEXT has a `CLOSED:' line.
Its planning line names CLOSED, however its timestamp reads: one
`techo-note-heading-closed' gives no time for, unreadable or before
1970, is still a line, and a Task made finished with it is sent with
no `closed' (A5).  Nil for bounds that are no heading's subtree.
Pure."
  (let ((lines (and (techo-note--subtree-level text start end)
                    (techo-note--lines (substring text start end)))))
    (and (cadr lines)
         (techo-note--match techo-note--planning-re (techo-note--bare (cadr lines)) t)
         (techo-note--match "\\(?:\\`\\|[ \t]\\)CLOSED:" (techo-note--bare (cadr lines)) t)
         t)))

(defun techo-note-heading-forget-text (text start)
  "Return TEXT with the heading at START made plain Org: (:text NEW).
Only the TECHO_KIND line of its property drawer goes; its ID, every
other line of the drawer and of TEXT stay, so the heading holds the ID
it had, and is no longer managed (decision C3: a Task forgotten or
cancelled).  Or (:refused RULE :detail nil): START at no managed
heading, `not-managed'; a heading still managed without that line, two
TECHO_KIND lines, `unrepresentable'.  Pure."
  (catch 'techo-note-refused
    (let* ((lines (and (<= 0 start) (< start (length text))
                       (or (= start 0) (eq (aref text (1- start)) ?\n))
                       (techo-note--lines (substring text start))))
           (pos (+ start (length (car lines))))
           (rest (cdr lines)))
      (unless (and lines (techo-note--heading-level (car lines)) (techo-note--managed lines))
        (techo-note--refuse 'not-managed))
      (when (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t)
        (setq pos (+ pos (length (car rest))) rest (cdr rest)))
      ;; Past `:PROPERTIES:' to the TECHO_KIND line, which a managed
      ;; heading's drawer has before its `:END:'.
      (setq pos (+ pos (length (car rest))) rest (cdr rest))
      (while (not (and (techo-note--match techo-note--property-re (techo-note--bare (car rest)))
                       (equal (upcase (match-string 2 (techo-note--bare (car rest)))) "TECHO_KIND")))
        (setq pos (+ pos (length (car rest))) rest (cdr rest)))
      (let ((new (concat (substring text 0 pos) (substring text (+ pos (length (car rest)))))))
        (when (techo-note--managed (techo-note--lines (substring new start)))
          (techo-note--refuse 'unrepresentable))
        (list :text new)))))

;; A heading that holds an ID and is not managed (slice M3e9): a Task
;; forgotten here keeps its ID and loses its TECHO_KIND line
;; (`techo-note-heading-forget-text'); an attach puts the line back.

(defun techo-note-id-headings (text)
  "List the headings of TEXT with an ID in their own drawer, managed or not.
In order, each (:id ID :org-id ORG-ID :kind KIND :archive-file FILE
:start START :end END): ID the node's, the drawer's TECHO_ID, else its
ORG-ID, which is its `ID' line's; KIND its TECHO_KIND, nil when it is
not managed; FILE its ARCHIVE_FILE, where Org's archive says it came
from; START and END its subtree, as `techo-note-file-nodes' gives them.
A drawer Org does not read as the heading's own holds none.  Pure."
  (let ((pos 0) (rest (techo-note--lines text)) (heads nil))
    (while rest
      (let ((level (techo-note--heading-level (car rest))))
        (when level (push (list level pos (techo-note--heading-keys rest)) heads)))
      (setq pos (+ pos (length (car rest))) rest (cdr rest)))
    (cl-loop for ((level start keys) . after) on (nreverse heads)
             for get = (lambda (key) (let ((value (cdr (assoc key keys))))
                                       (and (not (equal value "")) value)))
             for org-id = (funcall get "ID")
             for id = (or (funcall get "TECHO_ID") org-id)
             when id
             collect (list :id id :org-id org-id :kind (funcall get "TECHO_KIND")
                           :archive-file (funcall get "ARCHIVE_FILE") :start start
                           :end (or (cl-loop for (other at) in after
                                             when (<= other level) return at)
                                    (length text))))))

(defun techo-note--heading-keys (lines)
  "Return the properties of the heading LINES start with: ((KEY . VALUE) ...).
Those of its own drawer, as `techo-note--managed' finds it, each KEY in
upper case; nil when it has none Org reads as one."
  (let ((rest (cdr lines)))
    (when (and rest (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t))
      (setq rest (cdr rest)))
    (let ((end (and rest
                    (techo-note--match techo-note--properties-re (techo-note--bare (car rest)) t)
                    (techo-note--drawer-end rest)))
          (keys nil))
      (and end
           (cl-loop for line in (seq-subseq rest 1 end)
                    for bare = (techo-note--bare line)
                    always (techo-note--match techo-note--property-re bare)
                    do (push (cons (upcase (match-string 2 bare)) (or (match-string 4 bare) ""))
                             keys))
           (nreverse keys)))))

(defun techo-note-id-heading-at (text at)
  "Return the innermost heading of TEXT with an ID around offset AT; or nil.
As `techo-note-id-headings' lists it; AT TEXT's end is in the last
subtree.  Pure."
  (car (last (seq-filter (lambda (heading)
                           (and (<= (plist-get heading :start) at)
                                (or (< at (plist-get heading :end))
                                    (= at (plist-get heading :end) (length text)))))
                         (techo-note-id-headings text)))))

(defun techo-note-id-count (text id)
  "Return how many property lines of TEXT, `ID' or `TECHO_ID', name ID.
In any case, wherever they stand, as an ID is looked for in the
enrolled files.  Pure."
  (let ((case-fold-search t) (start 0) (count 0)
        (re (concat "^[ \t]*:\\(?:TECHO_\\)?ID:[ \t]+" (regexp-quote id) "[ \t\r]*$")))
    (while (string-match re text start)
      (setq count (1+ count) start (match-end 0)))
    count))

(defun techo-note-heading-manage-text (text start kind)
  "Return TEXT with the heading at START managed as a KIND: (:text NEW).
The inverse of `techo-note-heading-forget-text': a TECHO_KIND line, and
nothing else, goes into its drawer, after its ID line, or the TECHO_ID
line under that, in the line's indentation; so a heading forgotten here
is again byte for byte what it was.  One managed already is as it is.
Or (:refused RULE :detail nil): START at no heading, `not-a-subtree'; a
heading with no ID, `no-id'; one in a managed heading, or holding one,
`nested-managed'.  Pure."
  (catch 'techo-note-refused
    (unless (and (<= 0 start) (< start (length text))
                 (or (= start 0) (eq (aref text (1- start)) ?\n))
                 (techo-note--heading-level (car (techo-note--lines (substring text start)))))
      (techo-note--refuse 'not-a-subtree))
    (let ((heading (or (seq-find (lambda (heading) (= (plist-get heading :start) start))
                                 (techo-note-id-headings text))
                       (techo-note--refuse 'no-id))))
      (when (seq-some (lambda (node)
                        (and (/= (plist-get node :start) start)
                             (< (plist-get node :start) (plist-get heading :end))
                             (< start (plist-get node :end))))
                      (techo-note-file-nodes text))
        (techo-note--refuse 'nested-managed))
      (if (plist-get heading :kind)
          (list :text text)
        (let ((pos start) (after nil) (indent "") (done nil))
          (cl-loop for line in (techo-note--lines (substring text start))
                   for bare = (techo-note--bare line)
                   until done
                   do (setq pos (+ pos (length line)))
                   (cond ((techo-note--match techo-note--end-re bare t) (setq done t))
                         ((and (techo-note--match techo-note--property-re bare)
                               (member (upcase (match-string 2 bare)) '("ID" "TECHO_ID")))
                          (setq indent (match-string 1 bare) after pos))))
          (list :text (concat (substring text 0 after) indent ":TECHO_KIND: " kind "\n"
                              (substring text after))))))))

(defun techo-note-heading-new-id (text start id &optional config)
  "Return TEXT with the managed heading at START holding ID: (:text NEW).
Only the value of the `ID' line of its property drawer changes, or of
a pair's TECHO_ID line, never its `ID' line (slice M4b1), the spacing
Org aligned it with kept: the heading, its planning line, every other
line of the drawer, the subtree and the rest of TEXT keep their
bytes.  NEW's heading projects to the Task
TEXT's did, with ID for its ID; anything else is refused,
`unrepresentable' (`:changed'), as is START at no managed heading,
`not-managed'.  Both are read under CONFIG, as `techo-note-new-id'
reads them (slice M3e2).  The heading form of `techo-note-new-id': a
Task whose ID is another node's takes a new one before it is forgotten
\(slice M3c4's review).  Pure."
  (catch 'techo-note-refused
    (let* ((lines (and (<= 0 start) (< start (length text))
                       (or (= start 0) (eq (aref text (1- start)) ?\n))
                       (techo-note--lines (substring text start))))
           (pos (+ start (length (car lines))))
           (rest (cdr lines)) (key (techo-note--id-key (techo-note--heading-keys lines))))
      (unless (and lines (techo-note--heading-level (car lines)) (techo-note--managed lines))
        (techo-note--refuse 'not-managed))
      (when (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t)
        (setq pos (+ pos (length (car rest))) rest (cdr rest)))
      ;; Past `:PROPERTIES:' to the ID line: only its value's bytes change,
      ;; the spacing Org aligned it with kept.
      (setq pos (+ pos (length (car rest))) rest (cdr rest))
      (while (and rest (not (and (techo-note--match techo-note--property-re
                                                    (techo-note--bare (car rest)))
                                 (equal (upcase (match-string 2 (techo-note--bare (car rest))))
                                        key)
                                 (match-beginning 4))))
        (when (techo-note--match techo-note--end-re (techo-note--bare (car rest)) t)
          (techo-note--refuse 'unrepresentable :changed))
        (setq pos (+ pos (length (car rest))) rest (cdr rest)))
      (unless rest (techo-note--refuse 'unrepresentable :changed))
      (let* ((from (+ pos (match-beginning 4))) (to (+ pos (match-end 4)))
             (new (concat (substring text 0 from) id (substring text to)))
             (node-of (lambda (text)
                        (seq-find (lambda (node) (= (plist-get node :start) start))
                                  (techo-note-file-nodes text))))
             (was (plist-get (techo-note-heading-project
                              text start (plist-get (funcall node-of text) :end) nil config)
                             :value))
             (now (plist-get (techo-note-heading-project
                              new start (plist-get (funcall node-of new) :end) nil config)
                             :value)))
        (if (and was now (equal (plist-get now :id) id)
                 (equal (plist-put (copy-sequence now) :id nil)
                        (plist-put (copy-sequence was) :id nil)))
            (list :text new)
          (techo-note--refuse 'unrepresentable :changed))))))

;;;; Archive files, pure (slice M3e6)

;; `org-archive-subtree' moves a heading into one of its file's archive
;; files (body-contract.md, "Delete and archive").  Which files those are
;; is read here from the file's text, as Org reads them.  A heading in one
;; is projected as any other, by `techo-note-heading-project' and
;; `techo-note-heading-inject', with the CONTEXT of the file it came from,
;; never the archive file's own: that file mostly has no #+TODO: line.
;; What Org writes there, the `ARCHIVE_*' properties, is no key of
;; `techo-note--managed-keys', so local text as any other property is, and
;; stars are counted from the heading, so its new level changes nothing.

(defconst techo-note--archive-line-re
  "^[ \t]*\\(?:#\\+\\(?:ARCHIVE\\|PROPERTY\\)\\|:ARCHIVE\\):"
  "A line that may say where Org archives a file's headings, in any case.")

(defun techo-note--archive-file (location file)
  "Return the absolute name of the file LOCATION archives FILE's headings in.
LOCATION is as `org-archive-location' is, \"FILE::HEADING\", its `%s'
FILE's name with no directory, a relative name FILE's directory's.  Nil
for a location in FILE itself, by no name or by its own, and for one
Org cannot read.  Pure: names are compared as written, no link followed."
  (when (string-match "::" location)
    (let* ((name (condition-case nil
                     (format (substring location 0 (match-beginning 0))
                             (file-name-nondirectory file))
                   (error nil)))
           (full (and name (string-match-p "[^ \t\r\n]" name)
                      (expand-file-name name (file-name-directory file)))))
      (and full (not (equal full file)) full))))

(defun techo-note-archive-files (text file location)
  "Return the files Org archives the headings of TEXT, FILE's text, into.
Absolute names, each once, the file's own setting's first.  That is
its first `#+ARCHIVE:' line, else LOCATION, the value of
`org-archive-location' outside the file; then each `ARCHIVE' property
of a drawer, as `org-all-archive-files' lists them, and the file's
`#+PROPERTY: ARCHIVE', which `org-archive-subtree' follows and that
list leaves out.  FILE is the name TEXT's buffer visits, which `%s'
stands for.  FILE itself is never one, so a location inside it
archives nothing (D7).  Whether a file is there is not asked, and no
link is followed: the caller's.  Pure, as `techo-note-file-context'
is: Org's parser looks only at a line that may set a location."
  (let ((file (expand-file-name file)) (own nil) (lines nil) (places nil)
        (case-fold-search t))
    (when (string-match-p techo-note--archive-line-re text)
      (with-temp-buffer
        (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
        (insert text)
        (goto-char (point-min))
        (let ((case-fold-search t) (org-element-use-cache nil))
          (while (re-search-forward techo-note--archive-line-re nil t)
            (let* ((element (org-element-at-point))
                   (key (upcase (or (org-element-property :key element) "")))
                   (value (or (org-element-property :value element) "")))
              (pcase (cons (org-element-type element) key)
                ('(keyword . "ARCHIVE") (unless own (setq own value)))
                ('(keyword . "PROPERTY") (push (cons key value) lines))
                ('(node-property . "ARCHIVE") (push value places))))))))
    (let ((property (cdr (assoc-string "ARCHIVE" (techo-note--file-properties (nreverse lines))
                                       t))))
      (seq-uniq (delq nil (mapcar (lambda (place) (techo-note--archive-file place file))
                                  (append (list (or own location)) (nreverse places)
                                          (and property (list property)))))))))

(defconst techo-note--archive-unseen-re
  "^[ \t]*\\(?:#\\+\\(SETUPFILE\\):\\|:\\(ARCHIVE\\+\\):\\)"
  "A line that may set an archive location `techo-note-archive-files' misses.")

(defun techo-note-archive-unseen (text global)
  "Return the setting of TEXT that may name an archive file not seen, or nil.
`techo-note-archive-files' reads TEXT alone: not the file a
`#+SETUPFILE:' line names, nor an `:ARCHIVE+:' property, nor the
ARCHIVE of GLOBAL, the value of `org-global-properties'.  As the person
writes it: \"#+SETUPFILE\", \":ARCHIVE+:\" or \"org-global-properties\",
the first of them there.  A heading not found while there is one may be
in a file nobody looked in (slice M3e7).  Pure."
  (let ((case-fold-search t))
    (cond ((string-match techo-note--archive-unseen-re text)
           (if (match-beginning 1) "#+SETUPFILE" ":ARCHIVE+:"))
          ((assoc-string "ARCHIVE" global t) "org-global-properties"))))

(defun techo-note--archive-plain (body)
  "Return BODY without what Org's archive may change in it by itself.
The blank lines at its end are gone, with its last newline, and the run
of spaces and tabs before a heading's tags is one space.  Pure."
  (let ((lines (nreverse (techo-note--lines body))))
    (while (and lines (string-match-p "\\`[ \t]*\n?\\'" (car lines))) (pop lines))
    (string-remove-suffix
     "\n"
     (mapconcat (lambda (line)
                  (if (string-match "\\`\\*+ .*?[^ \t\n]\\([ \t]+\\):[[:alnum:]_@#%:]+:[ \t]*\n?\\'" line)
                      (replace-match " " t t line 1)
                    line))
                (nreverse lines) ""))))

(defun techo-note-archive-same-body-p (a b)
  "Return non-nil when only Org's archive would make the bodies A and B differ.
By `org-archive-subtree', headings the person did not touch gain or
lose blank lines at their end, an empty body becoming one blank line, and a
new level realigns the tags of the headings in a body.  So A and B are
one but for the blank lines at
their ends and the run of spaces and tabs before a heading's tags.
For a node in an archive file alone (slice M3e7).  Pure."
  (or (equal a b)
      (equal (techo-note--archive-plain a) (techo-note--archive-plain b))))

(defun techo-note-archive-keyword (text start end context own &optional config)
  "Return the keyword from START to END of TEXT that its source does not know.
TEXT is an archive file's, START and END a managed heading's subtree
there; CONTEXT is the source's, which it is read by, OWN TEXT's own.
Org gives the archive buffer OWN's keywords: one of them that CONTEXT
does not have, set there, reads as the title's first word.  Return
that word; nil when the heading reads alike under both.  CONFIG is the
projection's (`techo-note-heading-project'): a pair reads under it
alone (slice M4b2).  Pure; slice M3e7."
  (let* ((title (lambda (context)
                  (plist-get (plist-get (techo-note-heading-project text start end context config)
                                        :value)
                             :title)))
         (here (funcall title context))
         (there (and here (funcall title own)))
         (word (and there (not (equal here there)) (car (split-string here "[ \t]+" t))))
         (known (lambda (context) (append (plist-get context :todo) (plist-get context :done)))))
    (and word (member word (funcall known own)) (not (member word (funcall known context))) word)))

;;;; Re-key: a node purged elsewhere published as a new one (slice M3e1)

(defun techo-note--node-drawer (text heading)
  "Return the drawer of TEXT's node and its place: (:start START :drawer DRAWER).
Or refuse.  TEXT is a heading's subtree when HEADING is non-nil, its
first line the heading, else `not-a-subtree'; else a file node's whole
text.  The drawer a heading has after its heading line and any
planning line, a file node after its comment head; none,
`not-managed', and one Org would not read, `drawer-invalid'.  START is
the offset in TEXT of its `:PROPERTIES:' line; DRAWER as
`techo-note--drawer-parse' reads it, which refuses a managed key given
twice.  Pure."
  (let* ((lines (techo-note--lines text))
         (skip (cond ((not heading)
                      (cl-loop for line in lines
                               while (techo-note--match techo-note--comment-re (techo-note--bare line))
                               count t))
                     ((not (and lines (techo-note--heading-level (car lines))))
                      (techo-note--refuse 'not-a-subtree))
                     ((and (cdr lines) (techo-note--match techo-note--planning-re
                                                          (techo-note--bare (cadr lines)) t))
                      2)
                     (t 1)))
         (rest (nthcdr skip lines)))
    (unless (and rest (techo-note--match techo-note--properties-re (techo-note--bare (car rest)) t))
      (techo-note--refuse 'not-managed))
    (let ((end (or (techo-note--drawer-end rest) (techo-note--refuse 'drawer-invalid))))
      (list :start (apply #'+ (mapcar #'length (seq-take lines skip)))
            :drawer (techo-note--drawer-parse (seq-take rest (1+ end)))))))

(defun techo-note-held-lines (text shape &optional context)
  "Return which of the metadata write's lines TEXT's node has, as value keys.
A list of `:tags', its TECHO_TAGS line, `:content-type', its
TECHO_CONTENT_TYPE line, and `:props', a Contact's block, each when it
is there, whatever it holds.  SHAPE says what TEXT is, `file' or
`heading', and CONTEXT is its file's, as `techo-note-rekey-text' takes
them.  Nil for a text with no drawer the contract reads.  Pure; slice
M4a2."
  (let ((held nil))
    (catch 'techo-note-refused
      (let ((drawer (plist-get (techo-note--node-drawer text (eq shape 'heading)) :drawer)))
        (when (techo-note--drawer-get drawer "TECHO_TAGS") (push :tags held))
        (when (techo-note--drawer-get drawer "TECHO_CONTENT_TYPE") (push :content-type held))
        (when (and (eq shape 'heading) (equal (techo-note--drawer-get drawer "TECHO_KIND") "contact")
                   (techo-note--contact-lines
                    (plist-get (techo-note--parse-heading
                                text (or context (techo-note-file-context text)))
                               :elements)))
          (push :props held))))
    (nreverse held)))

(defun techo-note--with-block (text props context)
  "Return TEXT, a Contact's subtree with no block, with one holding PROPS.
Where enrolment puts it (`techo-note--contact-apply'), every byte of
TEXT kept; a line it must follow with no newline gets one.  CONTEXT is
its file's.  Refuse a text that has a block, `contact-invalid'."
  (let* ((doc (techo-note--parse-heading text context))
         (elements (plist-get doc :elements)))
    (when (techo-note--contact-lines elements) (techo-note--refuse 'contact-invalid))
    (let* ((skip (plist-get (techo-note--heading-parts text context) :skip))
           (at (+ (apply #'+ (mapcar #'length (seq-take (techo-note--lines text) skip)))
                  (cl-loop for (kind . line) in elements while (eq kind 'local) sum (length line))))
           (above (substring text 0 at)))
      (concat above (if (string-suffix-p "\n" above) "" "\n")
              (mapconcat #'cdr (techo-note--contact-block props) "") (substring text at)))))

(defun techo-note-with-lines (text shape lines value &optional context config)
  "Return TEXT with LINES of its node made VALUE's, nothing else: (:text NEW).
LINES are keys of `techo-note-held-lines': `:tags' and `:content-type'
put VALUE's in the drawer, a line there replaced in its place, a new
one last; `:props' puts a Contact's block back.  SHAPE, `file' or
`heading', and CONTEXT say what TEXT is, as `techo-note-rekey-text'
takes them; CONFIG is its projection's.  Every other byte of TEXT
stays.  Else nothing is given, and (:refused RULE :detail DETAIL) says
why: a text that does not read as a node, or NEW reading otherwise
than TEXT in anything but LINES, or in them than VALUE,
`unrepresentable' (`:changed').  Pure; slice M4a2."
  (catch 'techo-note-refused
    (let* ((heading (eq shape 'heading))
           (context (and heading (or context (techo-note-file-context text))))
           (found (techo-note--node-drawer text heading))
           (start (plist-get found :start)) (old (plist-get found :drawer)) (drawer old)
           (type (plist-get value :content-type))
           (project (lambda (text)
                      (let ((read (if heading
                                      (techo-note-heading-project text 0 (length text) context config)
                                    (techo-note-project text config))))
                        (when (plist-get read :refused) (throw 'techo-note-refused read))
                        (plist-get read :value)))))
      (when (memq :tags lines)
        (setq drawer (techo-note--drawer-set
                      drawer "TECHO_TAGS"
                      (decode-coding-string (json-serialize (plist-get value :tags)) 'utf-8))))
      (when (memq :content-type lines)
        (setq drawer (techo-note--drawer-set drawer "TECHO_CONTENT_TYPE" type)))
      (let* ((new (concat (substring text 0 start) (techo-note--drawer-render drawer)
                          (substring text (+ start (length (techo-note--drawer-render old))))))
             (new (if (memq :props lines)
                      (techo-note--with-block new (plist-get value :props) context)
                    new))
             (want (copy-sequence (funcall project text)))
             (now (funcall project new)))
        ;; A block whose type line went reads as Org till it is back.
        (when (memq :content-type lines) (setq want (techo-note-typed want type)))
        (dolist (key lines) (setq want (plist-put want key (plist-get value key))))
        (if (and (techo-note--json-equal (plist-get want :props) (plist-get now :props))
                 (equal (plist-put want :props nil) (plist-put (copy-sequence now) :props nil)))
            (list :text new)
          (techo-note--refuse 'unrepresentable :changed))))))

(defun techo-note-parent-value (text shape)
  "Return the TECHO_PARENT value of TEXT's node as it is written, or nil.
TEXT is a file node's whole text, SHAPE `file', or one heading's whole
subtree, SHAPE `heading'.  The value is the string after the key, \"\"
for an empty line, whether or not it names a node ID: it is read from
the node's own drawer (`techo-note--node-drawer'), not by a projection,
which refuses one that names none.  Nil when there is no such line, and
for a drawer the contract does not read.  Never signals or throws.
Pure; slice M4c2."
  (let ((value (catch 'techo-note-refused
                 (techo-note--drawer-get
                  (plist-get (techo-note--node-drawer text (eq shape 'heading)) :drawer)
                  "TECHO_PARENT"))))
    ;; A refusal is thrown as a plist: no line's value.
    (and (stringp value) value)))

(defun techo-note-with-parent (text shape parent &optional title context config)
  "Return TEXT with its node filed under PARENT, nothing else changed: (:text NEW).
TEXT and SHAPE are as `techo-note-parent-value' takes them; CONTEXT, a
heading's file's, and CONFIG, its projection's, as
`techo-note-with-lines' does.  PARENT is a node ID in lower case, or nil
for the top level; TITLE is its title, or nil.

- The line names PARENT already (`techo-note--parent-id': its case and
  its description do not count), or PARENT is nil and there is no line
  or an empty one: NEW is TEXT, byte for byte.
- PARENT nil else: the TECHO_PARENT line is taken out, no empty one left.
- Else the line's value is made `techo-note--parent-line' of PARENT and
  TITLE, in its place, its key's case and its indentation kept; with no
  line there, a new one goes last in the drawer.

What the line held before need not read as a parent: an Org ID there,
`parent-invalid', is replaced, or taken out, as any other value is.
Every other byte of TEXT stays.

NEW is given only when it is checked.  TEXT with its TECHO_PARENT line
taken out must project to a value (`techo-note-project', or
`techo-note-heading-project' for a heading), and NEW to that same value
but for `:parent', which must be PARENT.  Else nothing is given but
\(:refused RULE :detail DETAIL): the drawer's rule or the projection's,
given back as it is, or `unrepresentable' (`:changed') for a difference.
Pure; slice M4c2."
  (catch 'techo-note-refused
    (let* ((heading (eq shape 'heading))
           (context (and heading (or context (techo-note-file-context text))))
           (found (techo-note--node-drawer text heading))
           (start (plist-get found :start)) (drawer (plist-get found :drawer))
           (old (techo-note--drawer-get drawer "TECHO_PARENT"))
           (render (lambda (changed)
                     (concat (substring text 0 start) (techo-note--drawer-render changed)
                             (substring text (+ start (length (techo-note--drawer-render
                                                              drawer)))))))
           (project (lambda (text)
                      (let ((read (if heading
                                      (techo-note-heading-project text 0 (length text) context config)
                                    (techo-note-project text config))))
                        (when (plist-get read :refused) (throw 'techo-note-refused read))
                        (plist-get read :value))))
           (bare (funcall render (techo-note--drawer-set drawer "TECHO_PARENT" nil)))
           (want (copy-sequence (funcall project bare))))
      (if (if parent
              (and old (equal (techo-note--parent-id old) parent))
            (member old '(nil "")))
          (list :text text)
        (let* ((new (if parent
                        (funcall render (techo-note--drawer-set
                                         drawer "TECHO_PARENT"
                                         (techo-note--parent-line parent title)))
                      bare))
               (now (funcall project new)))
          (when parent (setq want (plist-put want :parent parent)))
          (if (and (techo-note--json-equal (plist-get want :props) (plist-get now :props))
                   (equal (plist-put (copy-sequence want) :props nil)
                          (plist-put (copy-sequence now) :props nil)))
              (list :text new)
            (techo-note--refuse 'unrepresentable :changed)))))))

(defun techo-note--names-id-p (subtree id)
  "Return non-nil when the drawer of SUBTREE, a heading's, has an `ID' line of ID.
Its lines read one by one, as `techo-note--managed' reads them, not
parsed: a drawer the contract refuses, its ID given twice among them,
still names the node it is.  Pure."
  (let ((rest (cdr (techo-note--lines subtree))))
    (when (and rest (techo-note--match techo-note--planning-re (techo-note--bare (car rest)) t))
      (setq rest (cdr rest)))
    (and rest (techo-note--match techo-note--properties-re (techo-note--bare (car rest)) t)
         (cl-loop for line in (cdr rest)
                  for bare = (techo-note--bare line)
                  until (techo-note--match techo-note--end-re bare t)
                  thereis (and (techo-note--match techo-note--property-re bare)
                               (equal (upcase (match-string 2 bare)) "ID")
                               (equal (match-string 4 bare) id))))))

(defun techo-note-rekey-text (text old new shape &optional context)
  "Return TEXT with its node re-keyed from OLD to NEW: (:text WRITTEN).
SHAPE says what TEXT is: `file', a file node's whole text, or
`heading', a Task's or a Contact's subtree, its first line the
heading, read by CONTEXT, its file's (`techo-note-file-context'), from
the subtree when nil.  Its drawer keeps `ID' OLD and gains one line,
`:TECHO_ID: NEW', right after the ID line, in that line's indentation
\(D1, H3): every other byte of TEXT stays, its last line's ending too.
WRITTEN, read under a re-key index naming (OLD . NEW)
\(`techo-note-project', `techo-note-heading-project'), is TEXT's node
with NEW for its ID and every other field as it was.  Else nothing is
written, and (:refused RULE :detail DETAIL) says why: SHAPE neither,
`shape-unknown'; NEW no v7 UUID, `id-not-v7'; the drawer's `ID' not
OLD, or NEW OLD itself, `identity-mismatch', DETAIL the ID it holds; a
`TECHO_ID' there already, NEW's or another's, `techo-id-present',
DETAIL its value, so the person is told which ID stands (the
projection below refuses any TECHO_ID too, and a second line makes
the drawer no drawer); TEXT not read as OLD's node, by the rule its
projection refuses it, a `heading' TEXT that is no subtree,
`not-a-subtree', and a `file' one that is a heading's, `not-managed',
among them; WRITTEN reading otherwise, `unrepresentable' (`:changed'):
a link of OLD's to NEW, which would be a link to itself, among them.
The re-key's form of `techo-note-new-id'.  Pure."
  (catch 'techo-note-refused
    (unless (memq shape '(file heading)) (techo-note--refuse 'shape-unknown shape))
    (unless (techo-note-v7-p new) (techo-note--refuse 'id-not-v7 new))
    (let* ((subtree-p (eq shape 'heading))
           (found (techo-note--node-drawer text subtree-p))
           (drawer (plist-get found :drawer))
           (entries (plist-get drawer :entries))
           (id (techo-note--drawer-get drawer "ID"))
           (techo-id (techo-note--drawer-get drawer "TECHO_ID")))
      (unless (and id (equal id old) (not (equal new old)))
        (techo-note--refuse 'identity-mismatch id))
      (when techo-id (techo-note--refuse 'techo-id-present techo-id))
      (let* ((upto (1+ (cl-position "ID" entries :key (lambda (e) (plist-get e :key)) :test #'equal)))
             (at (+ (plist-get found :start) (length (plist-get drawer :begin))
                    (apply #'+ (mapcar (lambda (e) (length (plist-get e :line)))
                                       (seq-take entries upto)))))
             (line (concat (plist-get (nth (1- upto) entries) :indent) ":TECHO_ID: " new "\n"))
             (written (concat (substring text 0 at) line (substring text at)))
             (project (lambda (text config)
                        (if subtree-p
                            (techo-note-heading-project text 0 (length text) context config)
                          (techo-note-project text config))))
             (was (funcall project text nil))
             (now (plist-get (funcall project written (list :index (list (cons old new)))) :value)))
        (when (plist-get was :refused) (throw 'techo-note-refused was))
        (if (and now (equal (plist-get now :id) new)
                 (equal (plist-put (copy-sequence now) :id nil)
                        (plist-put (copy-sequence (plist-get was :value)) :id nil)))
            (list :text written)
          (techo-note--refuse 'unrepresentable :changed))))))

(defun techo-note-rekey-recover (intent text)
  "Return what the re-key INTENT does next, judged by the drawer in TEXT.
INTENT holds :old and :new, the IDs O and N, and :shape, passed to the
write as it is (`techo-note-rekey-text'): `file', TEXT the file node's
whole text, or `heading', TEXT its Task file's, the node the managed
heading with a drawer line `ID' O (`techo-note--names-id-p'), whatever
else the drawer holds.  A `file' intent never writes into a heading,
nor a `heading' one into a file node.  TEXT nil: no file is at its
name.  Return:

- (:step acknowledge): the drawer holds `ID' O and `TECHO_ID' N: the
  write landed, whatever else TEXT holds now;
- (:step write :text WRITTEN): it holds `ID' O and no `TECHO_ID':
  WRITTEN is TEXT with the one line `techo-note-rekey-text' adds, a
  heading's put back by `techo-note-splice', as the first write makes it;
- (:step stop :reason RULE :detail DETAIL), nothing written: a shape
  neither, `shape-unknown', DETAIL the shape; no file, `missing'; no
  heading holding O, `node-missing', or two, `id-twice', DETAIL O; a
  drawer the contract refuses, by its rule, `property-invalid' for an
  ID given twice among them; another `TECHO_ID' N2, `techo-id-present',
  DETAIL N2, never written over and never taken for N; any other rule
  the write is refused by, an ID other than O among them,
  `identity-mismatch'.

Asked again of the same text, it says the same: a write's WRITTEN is
acknowledged.  Pure; the local half of the re-key (D1), as M2d1's
move recovery is decided by the names on disk."
  (let* ((old (plist-get intent :old)) (new (plist-get intent :new))
         (shape (plist-get intent :shape))
         (in-a-heading (eq shape 'heading))
         (nodes (and text in-a-heading
                     (seq-filter (lambda (node)
                                   (techo-note--names-id-p (substring text (plist-get node :start)
                                                                      (plist-get node :end))
                                                           old))
                                 (techo-note-file-nodes text))))
         (start (if in-a-heading (plist-get (car nodes) :start) 0))
         (end (if in-a-heading (plist-get (car nodes) :end) (length (or text ""))))
         (subtree (and text (or nodes (not in-a-heading)) (substring text start end)))
         (drawer (and subtree (catch 'techo-note-refused
                                (plist-get (techo-note--node-drawer subtree in-a-heading) :drawer))))
         (stop (lambda (rule &optional detail) (list :step 'stop :reason rule :detail detail))))
    (cond ((not (memq shape '(file heading))) (funcall stop 'shape-unknown shape))
          ((null text) (funcall stop 'missing))
          ((and in-a-heading (null nodes)) (funcall stop 'node-missing old))
          ((cdr nodes) (funcall stop 'id-twice old))
          ((plist-get drawer :refused) (funcall stop (plist-get drawer :refused) (plist-get drawer :detail)))
          ((and (equal (techo-note--drawer-get drawer "ID") old)
                (equal (techo-note--drawer-get drawer "TECHO_ID") new))
           '(:step acknowledge))
          (t (let* ((written (techo-note-rekey-text subtree old new shape
                                                    (and in-a-heading (techo-note-file-context text))))
                    (put (if (or (plist-get written :refused) (not in-a-heading)) written
                           (techo-note-splice text start end (plist-get written :text)))))
               (if (plist-get put :refused)
                   (funcall stop (plist-get put :refused) (plist-get put :detail))
                 (list :step 'write :text (plist-get put :text))))))))

(defun techo-note--first-sequence ()
  "Return the words of the first sequence of `org-todo-keywords', by default.
Its default value's, as `techo-note--keyword-sets' reads it, the old
form, a list of words, too."
  (let ((default (default-value 'org-todo-keywords)))
    (if (stringp (car default)) default (cdr (car default)))))

(defun techo-note-wontdo-text (text keyword)
  "Return TEXT, an Org file's, with KEYWORD one of its done keywords: (:text NEW).
For a Task marked won't-do on another device to have a keyword that
shows it (F9, decision C7).  The file's first TODO keyword line,
#+TODO:, #+SEQ_TODO: or #+TYP_TODO:, takes KEYWORD after its bar, a bar
going in before its last word when it has none, so that word stays a
done keyword; nothing else on it changes.  A file with no such line
gets a #+TODO: line of the first sequence of the default value of
`org-todo-keywords' and KEYWORD after its bar, after the lines at its
top that start with #, and its file-level property drawer.  NEW reads
KEYWORD as a done keyword, and every other keyword as TEXT does
\(`techo-note-file-context'), or it is refused, `unrepresentable'.
Pure."
  (catch 'techo-note-refused
    (let* ((was (techo-note-file-context text))
           (case-fold-search t)
           (line (string-match "^[ \t]*#\\+\\(?:SEQ_\\|TYP_\\)?TODO:[ \t]*\\(.*?\\)[ \t]*$" text))
           (new
            (if line
                (let* ((from (match-beginning 1)) (to (match-end 1))
                       (words (substring text from to))
                       (last (and (not (string-match-p "\\(?:\\`\\|[ \t]\\)|\\(?:[ \t]\\|\\'\\)" words))
                                  (string-match "[^ \t]+\\'" words))))
                  (concat (substring text 0 from)
                          (if last (concat (substring words 0 last) "| " (substring words last))
                            words)
                          (if (equal words "") "" " ") keyword (substring text to)))
              (let* ((lines (techo-note--lines text))
                     (at 0) (head t)
                     (sequence (techo-note--first-sequence))
                     (words (if (member "|" sequence) sequence
                              (append (butlast sequence) (list "|") (last sequence)))))
                (while (and head lines)
                  (cond ((techo-note--match "\\`[ \t]*#" (techo-note--bare (car lines)))
                         (setq at (+ at (length (car lines))) lines (cdr lines)))
                        ((techo-note--match techo-note--properties-re (techo-note--bare (car lines)) t)
                         (let ((end (techo-note--drawer-end lines)))
                           (when end
                             (setq at (+ at (apply #'+ (mapcar #'length (seq-take lines (1+ end)))))
                                   lines (nthcdr (1+ end) lines)))
                           (setq head nil)))
                        (t (setq head nil))))
                (concat (substring text 0 at)
                        (if (and (> at 0) (not (eq (aref text (1- at)) ?\n))) "\n" "")
                        "#+TODO: " (mapconcat #'identity words " ") " " keyword "\n"
                        (substring text at)))))
           (now (techo-note-file-context new)))
      (unless (and (member keyword (plist-get now :done))
                   (equal (plist-get now :todo) (plist-get was :todo))
                   (equal (remove keyword (plist-get now :done)) (plist-get was :done)))
        (techo-note--refuse 'unrepresentable :keywords))
      (list :text new))))

;;;; Promotion, pure (slice M3c8a)

;; Promotion moves a TODO subtree out of a Note into the capture file, a
;; Task file, and leaves an `id:' link to the new Task where it was
;; (task-promotion.md; decision C8).  Here are the text and the
;; decisions alone: the cut, the intent's content, and what recovery
;; does next.  Files, the store and the command are the shell's
;; (M3c8b).  The subtree is found by its heading line and bounds,
;; never by its title, which another heading's body may hold.

(defun techo-note--subtree-ends (text start)
  "Return (CONTENT-END . END) for the heading whose line begins at START of TEXT.
END is where its subtree ends, as `techo-note-file-nodes' bounds a
managed heading's: at the next heading with as many stars or fewer, or
TEXT's end.  CONTENT-END is the end of the subtree's last line that
holds more than spaces and tabs, its newline included; the blank lines
from there to END part the subtree from what follows.  Nil when START
begins no heading line."
  (when-let* ((level (and (<= 0 start) (< start (length text))
                          (or (= start 0) (eq (aref text (1- start)) ?\n))
                          (techo-note--heading-level
                           (substring text start (or (string-search "\n" text start)
                                                     (length text)))))))
    (let ((pos start) (content nil) (end nil))
      (while (and (not end) (< pos (length text)))
        (let* ((newline (string-search "\n" text pos))
               (next (if newline (1+ newline) (length text)))
               (line (substring text pos next))
               (stars (and content (techo-note--heading-level line))))
          (if (and stars (<= stars level))
              (setq end pos)
            (unless (techo-note--match "\\`[ \t]*\n?\\'" line)
              (setq content next))
            (setq pos next))))
      (cons content (or end (length text))))))

(defun techo-note--promote-candidates (text subtree)
  "Return each start in TEXT of a heading line whose subtree is SUBTREE.
SUBTREE and then blank lines only, as `techo-note--subtree-ends' bounds
the subtree: a copy with a line more or less is none."
  (let ((pos 0) (found nil))
    (while (setq pos (string-search subtree text pos))
      (when (eql (car (techo-note--subtree-ends text pos)) (+ pos (length subtree)))
        (push pos found))
      (setq pos (1+ pos)))
    (nreverse found)))

(defun techo-note--link-problem (text start link id)
  "Return why LINK, the line at START of TEXT, is not ID's link alone, or nil.
Nil when Org reads it as one `id:' link to ID, the whole line, in a
paragraph with no affiliated keyword whose parent is a section: no
element above it takes it.  The paragraph may begin above the line, a
line of prose the link continues: nothing there takes the link away.
Else `:link', Org reads no such link there, or `:link-joins': it is
an element's above, its results, its name or caption, or inside a
footnote definition or another container (M3c8a's review)."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let* ((from (1+ start))
           (object (org-element-map (org-element-parse-buffer) 'link
                     (lambda (object) (and (= (org-element-property :begin object) from) object))
                     nil t))
           (paragraph (and object (org-element-property :parent object))))
      (cond ((not (and object (equal (org-element-property :type object) "id")
                       (equal (org-element-property :path object) id)
                       (= (org-element-property :end object)
                          (+ from (length (techo-note--bare link))))))
             :link)
            ((not (and (eq (org-element-type paragraph) 'paragraph)
                       (eql (org-element-property :begin paragraph)
                            (org-element-property :post-affiliated paragraph))
                       (eq (org-element-type (org-element-property :parent paragraph)) 'section)))
             :link-joins)))))

(defun techo-note--element-index (doc text start)
  "Return the index among DOC's elements of the line at START of TEXT.
DOC is TEXT parsed as a file node (`techo-note--parse'): its head
comments and drawer come before its elements."
  (- (cl-count ?\n text :end start)
     (length (plist-get doc :head)) 2 (length (plist-get (plist-get doc :drawer) :entries))))

(defun techo-note--promote-law (note start subtree link after id &optional index)
  "Refuse AFTER unless it is NOTE read with SUBTREE at START made LINK alone.
NOTE's head comments and drawer are AFTER's, and its lines, as Org reads
each, but that the subtree's lines are now the link's line, which is
body: no text outside the subtree is read otherwise, and none of the
subtree's stays.  AFTER reads as a Note, under INDEX, its pair's
\(`techo-note--config-index').  Else `unrepresentable', the detail
`:note'.  And Org reads LINK as ID's link, standing alone, as
`techo-note--link-problem' says, or the detail is what that gives."
  (let* ((before (techo-note--parse note))
         (now (catch 'techo-note-refused (techo-note--parse after)))
         (at (techo-note--element-index before note start))
         (elements (plist-get before :elements)))
    (unless (and (not (plist-get now :refused))
                 (equal (plist-get now :head) (plist-get before :head))
                 (equal (plist-get now :drawer) (plist-get before :drawer))
                 (equal (plist-get now :elements)
                        (append (seq-take elements at) (list (cons 'body link))
                                (nthcdr (+ at (length (techo-note--lines subtree))) elements)))
                 (not (plist-get (catch 'techo-note-refused (list :value (techo-note--value now index)))
                                 :refused)))
      (techo-note--refuse 'unrepresentable :note))
    (let ((problem (techo-note--link-problem after start link id)))
      (when problem (techo-note--refuse 'unrepresentable problem)))))

(defun techo-note--file-settings (text)
  "Return the keys, upcased, of TEXT's in-buffer settings for its whole file.
A keyword line, as Org's parser reads one, not in a block, whose key is
one of Org's own in-buffer settings, `org-options-keywords': it sets
how Org reads the whole file it is in (M3c8a's review)."
  (when (string-match-p "^[ \t]*#\\+" text)
    (let ((keys (mapcar (lambda (key) (upcase (string-remove-suffix ":" key))) org-options-keywords)))
      (with-temp-buffer
        (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
        (insert text)
        (delete-dups
         (org-element-map (org-element-parse-buffer 'element) 'keyword
           (lambda (keyword)
             (car (member (upcase (org-element-property :key keyword)) keys)))))))))

(defun techo-note--made-local (doc)
  "Return what of the heading DOC stops syncing once it is a Task, in order.
In a Note a heading's line, planning line and drawer are body; in a
Task some of each is local text (F1): `tags', its native tags;
`priority', its cookie; `closed', a `CLOSED:'; `repeater', a repeater
or warning cookie, and `range', a time range's end, on DEADLINE or
SCHEDULED; `properties', a property the contract does not own.  Only
those DOC has (`techo-note--parse-heading')."
  (let* ((head (plist-get doc :heading)) (planning (plist-get doc :planning))
         (stamps (cl-loop for item in (plist-get planning :items)
                          unless (equal (nth 1 item) "CLOSED")
                          collect (techo-note--timestamp-parse (nth 3 item)))))
    (append (and (plist-get head :tags) '(tags))
            (and (plist-get head :priority) '(priority))
            (and (techo-note--planning-item planning "CLOSED") '(closed))
            (and (seq-some (lambda (stamp) (not (equal (nth 2 stamp) ""))) stamps) '(repeater))
            (and (seq-some (lambda (stamp) (not (equal (nth 1 stamp) ""))) stamps) '(range))
            (and (seq-some (lambda (entry) (not (member (plist-get entry :key) techo-note--managed-keys)))
                           (plist-get (plist-get doc :drawer) :entries))
                 '(properties)))))

(defun techo-note--promote-source (note start task-id context &optional config)
  "Cut the TODO whose heading line begins at START of NOTE, a Note's text.
CONTEXT is NOTE's (`techo-note-file-context'), CONFIG what it is read
under, its pair's index (`techo-note-project').  Return a plist:
:note-id, the Note's ID; :task-id, the Task's, TASK-ID unless the
heading holds a v7 ID of its own; :title and :value, what the Task
projects to as NOTE reads it; :start, START; :subtree, the subtree's
text that the link replaces, its blank lines at the end not in it;
:link, the link's line; :note-after, NOTE with that subtree made the
link; :unique, non-nil when that subtree is the only one so in NOTE
\(`techo-note--promote-candidates'); :task, the Task's text.  Or
refuse, as `techo-note-promote-cut' says."
  (let* ((ends (or (techo-note--subtree-ends note start) (techo-note--refuse 'not-a-subtree)))
         (content-end (car ends)) (end (cdr ends))
         (subtree (substring note start content-end))
         (head (techo-note--heading (car (techo-note--lines subtree)) context))
         (level (plist-get head :level)))
    (when (techo-note--managed (techo-note--lines (substring note start end)))
      (techo-note--refuse 'already-managed))
    (when (seq-some (lambda (node) (or (< (plist-get node :start) start (plist-get node :end))
                                       (< start (plist-get node :start) end)))
                    (techo-note-file-nodes note))
      (techo-note--refuse 'nested-managed))
    (unless (plist-get head :keyword) (techo-note--refuse 'no-keyword))
    (let ((status (techo-note--status (plist-get head :keyword) context)))
      (unless (equal status "TODO") (techo-note--refuse 'not-todo status)))
    (let ((note-value (techo-note-project note config)))
      (unless (equal (plist-get (plist-get note-value :value) :kind) "note")
        (techo-note--refuse 'not-a-note (or (plist-get note-value :refused)
                                            (plist-get (plist-get note-value :value) :kind))))
      ;; A pair is a node's made already: its Task is no new one (slice M4b5).
      (when (plist-get (techo-note-drawer-ids (substring note start end) t) :techo-id)
        (techo-note--refuse 'outside-slice "TECHO_ID"))
      ;; Enrolled where it stands, its blank lines at the end left out:
      ;; what it reads as in the Note, and its drawer as enrolment writes it,
      ;; an Org ID kept beside the node's (slice M4b5).
      (let* ((enrolled (techo-note-heading-enrol-text
                        (concat (substring note 0 content-end) (substring note end)) start task-id
                        nil t))
             (text (or (plist-get enrolled :text)
                       (techo-note--refuse (plist-get enrolled :refused) (plist-get enrolled :detail))))
             (id (plist-get enrolled :id))
             (node-end (plist-get (seq-find (lambda (node) (= (plist-get node :start) start))
                                            (techo-note-file-nodes text))
                                  :end))
             (read (techo-note-heading-project text start node-end context '(:any-pair t)))
             (value (or (plist-get read :value)
                        (techo-note--refuse (plist-get read :refused) (plist-get read :detail))))
             (lines (techo-note--lines (substring text start node-end)))
             (shift (1- level))
             (task (techo-note--normal-body
                    (apply #'concat (substring (car lines) shift)
                           (mapcar (lambda (line) (techo-note--relative line shift)) (cdr lines)))))
             (link (concat (org-link-make-string (concat "id:" id) (plist-get value :title))
                           (if (string-suffix-p "\n" subtree) "\n" "")))
             (after (concat (substring note 0 start) link (substring note content-end)))
             ;; Which of the subtree's lines after its heading, planning line and
             ;; drawer are local text as the Note reads them, the Note's body.
             (doc (techo-note--parse note))
             (subtree-lines (techo-note--lines subtree))
             (at (+ (techo-note--element-index doc note start)
                    (1+ (techo-note--meta-end (vconcat subtree-lines) 0)))))
        ;; A promoted Task is top level (C8).
        (when (plist-get value :parent) (techo-note--refuse 'outside-slice "TECHO_PARENT"))
        ;; Each ID of the Task stands once in the Note, on the TODO's own line.
        (dolist (one (delq nil (list (plist-get enrolled :org-id) id)))
          (when (< 1 (techo-note-id-count text one)) (techo-note--refuse 'id-taken one)))
        ;; The link once in the Note, or recovery could take it for cut.
        (when (member (techo-note--bare link) (mapcar #'techo-note--bare (techo-note--lines note)))
          (techo-note--refuse 'link-taken (techo-note--bare link)))
        (techo-note--promote-law note start subtree link after id (techo-note--config-index config))
        (list :note-id (plist-get (plist-get note-value :value) :id) :task-id id
              :title (plist-get value :title) :value value :start start :subtree subtree
              :link link :note-after after
              :unique (= (length (techo-note--promote-candidates note subtree)) 1)
              :task task
              :note-local (mapcar (lambda (element) (eq (car element) 'local))
                                  (seq-subseq (plist-get doc :elements) at
                                              (+ (techo-note--element-index doc note start)
                                                 (length subtree-lines))))
              :made-local (techo-note--made-local
                           (techo-note--parse-heading (substring text start node-end) context)))))))

(defun techo-note--promote-target (capture task value &optional context local config)
  "Put TASK at the end of CAPTURE, a Task file's text: (:text NEW :start AT).
CAPTURE nil is an empty file.  NEW is CAPTURE, a newline ending its last
line when it has none, a blank line when it ends in none and its end is
no Task's (there it would join that Task's body), then TASK, from AT.
CONTEXT is CAPTURE's (`techo-note-file-context').  LOCAL, when given,
says for each of TASK's lines after its heading, planning line and
drawer whether it was local text in the Note.  CONFIG names the pairs of
CAPTURE's nodes, as `techo-note-heading-project' takes them (slice
M4b5).  Refused: a CAPTURE that is a file node, `not-a-task-file'; one
holding an ID of TASK's, VALUE's or its Org ID, `id-taken';
a TASK holding a line Org reads file-wide (`techo-note--file-settings'),
`unrepresentable' (`:file-setting'); TASK not one whole node at the end
of NEW, `unrepresentable' (`:not-one-node'); a line LOCAL calls body
that is local text in NEW's Task, `unrepresentable' (`:local-in-task':
it would stop syncing), or the reverse (`:local-in-note': it would be
sent); TASK reading there as anything but VALUE, `unrepresentable'
\(`:capture'); a Task of CAPTURE that ended at its end reading
otherwise now, `unrepresentable' (`:sibling'); a Contact refused there
by the rule it is refused by in CAPTURE reads alike."
  (let* ((capture (or capture ""))
         (context (or context (techo-note-file-context capture)))
         (id (plist-get value :id))
         (nodes (techo-note-file-nodes capture))
         (open (seq-filter (lambda (node) (= (plist-get node :end) (length capture))) nodes))
         (ended (techo-note--normal-body capture))
         (gap (if (or (equal ended "") open
                      (techo-note--match "\\(?:\\`\\|\n\\)[ \t]*\n\\'" ended))
                  ""
                "\n"))
         (at (+ (length ended) (length gap)))
         (new (concat ended gap task)))
    (when (assoc "TECHO_KIND" (techo-note--file-drawer-properties capture))
      (techo-note--refuse 'not-a-task-file))
    (when (or (seq-find (lambda (node) (equal (plist-get node :id) id)) nodes)
              (< 0 (techo-note-id-count capture id)))
      (techo-note--refuse 'id-taken id))
    (let ((org-id (plist-get (techo-note-drawer-ids task t) :org-id)))
      (when (and org-id (< 0 (techo-note-id-count capture org-id)))
        (techo-note--refuse 'id-taken org-id)))
    (when (techo-note--file-settings task)
      (techo-note--refuse 'unrepresentable :file-setting))
    (let* ((after (techo-note-file-nodes new)) (node (car (last after))))
      (unless (and (= (length after) (1+ (length nodes)))
                   (equal (list (plist-get node :id) (plist-get node :start) (plist-get node :end))
                          (list id at (length new))))
        (techo-note--refuse 'unrepresentable :not-one-node))
      (when local
        (let ((now (mapcar (lambda (element) (eq (car element) 'local))
                           (plist-get (techo-note--parse-heading (substring new at) context) :elements))))
          (unless (equal now local)
            (techo-note--refuse 'unrepresentable
                                (if (cl-loop for was in local for is in now thereis (and is (not was)))
                                    :local-in-task
                                  :local-in-note)))))
      (unless (equal (plist-get (techo-note-heading-project new at (length new) context '(:any-pair t))
                                :value)
                     value)
        (techo-note--refuse 'unrepresentable :capture))
      (dolist (node open)
        (let ((now (techo-note-heading-project new (plist-get node :start) at context config))
              (was (techo-note-heading-project capture (plist-get node :start) (plist-get node :end)
                                               context config)))
          ;; A Contact refused by one rule in both reads no otherwise: a
          ;; title line's detail may differ by the newline NEW put after
          ;; it (M3d7's review).  A Task's refusals are compared whole.
          (unless (or (equal now was)
                      (and (equal (plist-get node :kind) "contact") (plist-get was :refused)
                           (eq (plist-get now :refused) (plist-get was :refused))))
            (techo-note--refuse 'unrepresentable :sibling)))))
    (list :text new :start at)))

(defun techo-note-promote-cut (note start capture task-id &optional note-context capture-context
                                    note-config capture-config)
  "Promote the TODO whose heading line begins at START of NOTE into CAPTURE.
NOTE is an enrolled Note's text; CAPTURE the capture file's, a Task
file's, \"\" when it has none; TASK-ID a fresh v7 UUID; NOTE-CONTEXT and
CAPTURE-CONTEXT the files' (`techo-note-file-context'), read from their
texts when nil; NOTE-CONFIG and CAPTURE-CONFIG what the nodes of each
are read under, their pairs' index (`techo-note-project').  START is a
character offset, as every offset here.  Return a plist:

- :note-after, NOTE with the subtree made one line, :link,
  `[[id:ID][TITLE]]' as Org's link syntax takes TITLE, where the
  heading line began, with a newline when the subtree had one.  The
  subtree is the heading's whole Org subtree, as `techo-note-file-nodes'
  bounds one, but for the blank lines that end it, which stay after the
  link.  Every other byte of NOTE stays.
- :task, the subtree at level 1, each of its headings moved up as far,
  enrolled as `techo-note-heading-enrol-text' enrols a heading: a drawer
  after its planning line with its `ID', `TECHO_KIND' task, its own
  `TECHO_TAGS' or [] and `TECHO_CONTENT_TYPE'; an Org ID that is no v7
  UUID stays, with `TECHO_ID' TASK-ID beside it (slice M4b5); ending in
  a newline.  Its keyword, priority, native tags, planning line, other
  properties and local-only text stay as they were, but for the stars.
  No `TECHO_PARENT': it is top level (C8).
- :capture-after, CAPTURE with :task at its end, from :task-start
  \(`techo-note--promote-target').
- :task-id, TASK-ID, or the heading's own v7 `ID' when it has one, as
  enrolment keeps it; :note-id, the Note's; :title and :value, what the
  Task projects to, in NOTE and in CAPTURE alike.
- :start, START; :subtree, the text :link replaced; :unique, non-nil
  when NOTE holds that subtree once; :before and :after, NOTE's and
  :note-after's hashes (`techo-note-node-hash').
- :made-local, what of the subtree stops syncing by the promotion, for
  the person to be told (`techo-note--made-local'): of `tags',
  `priority', `closed', `repeater', `range' and `properties', those it
  has.  :note-local, for each line of the Task after its drawer,
  whether the Note read it as local text.

Or (:refused RULE :detail DETAIL), nothing cut: START at no heading
line, `not-a-subtree'; a heading managed already, `already-managed';
inside a managed heading or holding one, `nested-managed'; one with no
TODO keyword, `no-keyword', or with a done one, `not-todo' (DETAIL
\"DONE\" or \"WONTDO\"); NOTE no Note, `not-a-note' (DETAIL its kind,
or the rule refusing it); a TODO with a `TECHO_PARENT' or a `TECHO_ID',
`outside-slice'; an ID of the Task's, its Org ID too, on another line of
NOTE or on one of CAPTURE, `id-taken'; a line in NOTE that is the
link's line already, `link-taken' (DETAIL that line); any rule enrolling
the heading refuses it by; the link not read as itself where it would
go, `unrepresentable' (DETAIL `:link', or `:link-joins' when an element
above would take it, `techo-note--link-problem'); and what
`techo-note--promote-target' refuses: a line Org reads file-wide,
`:file-setting'; a line local text in one file and body in the other,
`:local-in-task' or `:local-in-note'; the Task reading otherwise in
CAPTURE, `:capture': never read again otherwise.  Pure."
  (catch 'techo-note-refused
    (let* ((source (techo-note--promote-source note start task-id
                                               (or note-context (techo-note-file-context note))
                                               note-config))
           (target (techo-note--promote-target capture (plist-get source :task)
                                               (plist-get source :value) capture-context
                                               (plist-get source :note-local) capture-config))
           (after (plist-get source :note-after)))
      (append source
              (list :capture-after (plist-get target :text) :task-start (plist-get target :start)
                    :before (techo-note-node-hash note 0 (length note))
                    :after (techo-note-node-hash after 0 (length after)))))))

(defun techo-note-promote-intent (cut capture-file)
  "Return the intent to store for CUT, a promotion into CAPTURE-FILE.
CUT is what `techo-note-promote-cut' gave; CAPTURE-FILE the capture
file's name as given.  A plist: :note-id and :task-id; :capture,
CAPTURE-FILE; :before and :after, the Note's hashes; :start, :subtree
and :link, the cut, from which the after-text is rebuilt out of the
before-text, and the subtree found again in a Note edited elsewhere;
:unique, whether the Note held that subtree once; :task, the Task's
text as appended, and :value, what it projects to; :started, the
write-start marker, nil: the shell sets it before the capture file's
first write."
  (list :note-id (plist-get cut :note-id) :task-id (plist-get cut :task-id)
        :capture capture-file
        :before (plist-get cut :before) :after (plist-get cut :after)
        :start (plist-get cut :start) :subtree (plist-get cut :subtree)
        :link (plist-get cut :link) :unique (plist-get cut :unique)
        :task (plist-get cut :task) :value (plist-get cut :value)
        :started nil))

(defun techo-note--promote-source-state (intent note &optional config)
  "Return how far INTENT's promotion has gone in NOTE, the Note's text or nil.
NOTE is read under CONFIG, its pair's index (`techo-note-project').
\(before TEXT): not cut, TEXT to write; (edited TEXT): not cut, the Note
edited elsewhere than in the subtree; (cut): cut; (review RULE).  NOTE
as it was before is cut where it was.  NOTE as it was after is cut.
Any other NOTE that reads as the same Note: cut when it holds the link's
line once, the subtree nowhere, and no line that is the subtree's
heading line, edited or not; not cut, edited elsewhere, when it holds
the subtree whole, once, at a heading, the link nowhere, the cut found
it once too, and cut there it keeps the law the cut keeps
\(`techo-note--promote-law'): everything outside it is elsewhere, and
only it becomes the link.  Anything else is `source-diverged': never
written."
  (let* ((subtree (plist-get intent :subtree)) (link (plist-get intent :link))
         (hash (and note (techo-note-node-hash note 0 (length note))))
         (cut (lambda (at) (concat (substring note 0 at) link (substring note (+ at (length subtree)))))))
    (cond
     ((null note) '(review source-missing))
     ((equal hash (plist-get intent :before))
      (let ((text (funcall cut (plist-get intent :start))))
        (if (equal (techo-note-node-hash text 0 (length text)) (plist-get intent :after))
            (list 'before text)
          '(review source-diverged))))
     ((equal hash (plist-get intent :after)) '(cut))
     ((not (equal (plist-get (plist-get (techo-note-project note config) :value) :id)
                  (plist-get intent :note-id)))
      '(review source-diverged))
     (t
      (let* ((at (techo-note--promote-candidates note subtree))
             (lines (mapcar #'techo-note--bare (techo-note--lines note)))
             (links (cl-count (techo-note--bare link) lines :test #'equal))
             (heading (techo-note--bare (car (techo-note--lines subtree)))))
        (cond ((and (null at) (= links 1) (not (member heading lines))) '(cut))
              ((and at (null (cdr at)) (zerop links) (plist-get intent :unique)
                    (not (plist-get (catch 'techo-note-refused
                                      (techo-note--promote-law note (car at) subtree link
                                                               (funcall cut (car at))
                                                               (plist-get intent :task-id)
                                                               (techo-note--config-index config)))
                                    :refused)))
               (list 'edited (funcall cut (car at))))
              (t '(review source-diverged))))))))

(defun techo-note-promote-recover (intent note capture &optional note-config capture-config)
  "Return what recovery of the promotion INTENT does next.
INTENT is as `techo-note-promote-intent' made it, :started set once the
shell set the write-start marker; NOTE and CAPTURE are the Note's and
the capture file's texts now, nil for a file that is missing, read
under NOTE-CONFIG and CAPTURE-CONFIG as the cut read them.  The
Task is found by its own ID among CAPTURE's managed headings: one whose
subtree, but for the blank lines that end it, is INTENT's Task is
written, even with other headings changed or added after it.
The Note is judged as `techo-note--promote-source-state' says.  Return:

- (:step write-target :text TEXT): neither file written, the marker not
  set; set it, then make TEXT, CAPTURE with the Task at its end
  \(`techo-note--promote-target'), the capture file's.  A missing
  capture file is made, never written over;
- (:step write-source :text TEXT): the Task written; make TEXT, the
  Note with the subtree made the link, the Note's;
- (:step finalise): both written: publish both;
- (:step retire :reason RULE :detail DETAIL): nothing written, the
  marker not set, the Note as it was, and the Task no longer goes into
  CAPTURE as it would read in the Note: the intent goes (L4), and a new
  invocation is refused as well;
- (:step review :reason RULE :detail DETAIL), nothing written: the Task
  twice, `target-twice', or other than written, `target-differs'; there
  but the marker not set, `target-unmarked'; missing once the marker is
  set, `target-missing': the person may have deleted it; the Note
  missing, `source-missing', or neither as it was before nor after,
  `source-diverged'; cut with no Task written, `cut-before-target'; the
  Task refused, the Note edited meanwhile, by the rule refusing it.

Asked again of the same texts, it says the same.  Pure."
  (let* ((id (plist-get intent :task-id))
         (started (plist-get intent :started))
         (found (seq-filter (lambda (node) (equal (plist-get node :id) id))
                            (techo-note-file-nodes (or capture ""))))
         (target (cond ((null found) 'absent)
                       ((cdr found) 'target-twice)
                       ;; Blank lines after it, another writer's, are no edit of it.
                       ((equal (substring capture (plist-get (car found) :start)
                                          (car (techo-note--subtree-ends capture (plist-get (car found) :start))))
                               (plist-get intent :task))
                        'written)
                       (t 'target-differs)))
         (source (techo-note--promote-source-state intent note note-config))
         (review (lambda (rule &optional detail) (list :step 'review :reason rule :detail detail))))
    (cond
     ((memq target '(target-twice target-differs)) (funcall review target))
     ((and (eq target 'written) (not started)) (funcall review 'target-unmarked))
     ((eq (car source) 'review) (funcall review (cadr source)))
     ((eq target 'absent)
      (cond (started (funcall review 'target-missing))
            ((eq (car source) 'cut) (funcall review 'cut-before-target))
            (t (let ((appended (catch 'techo-note-refused
                                 (techo-note--promote-target capture (plist-get intent :task)
                                                             (plist-get intent :value) nil nil
                                                             capture-config))))
                 (cond ((not (plist-get appended :refused))
                        (list :step 'write-target :text (plist-get appended :text)))
                       ((eq (car source) 'before)
                        (list :step 'retire :reason (plist-get appended :refused)
                              :detail (plist-get appended :detail)))
                       (t (funcall review (plist-get appended :refused)
                                   (plist-get appended :detail))))))))
     ((eq (car source) 'cut) (list :step 'finalise))
     (t (list :step 'write-source :text (cadr source))))))

(defun techo-note-promote-found (intent note capture)
  "Return where the promotion INTENT's text is in NOTE and CAPTURE, byte for byte.
NOTE and CAPTURE are the two files' texts, nil for one missing.
\(:todo N :link N :tasks N :written N): :todo, how many of NOTE's
headings have INTENT's subtree, exactly
\(`techo-note--promote-candidates'): a heading line alone, or a
subtree edited since, is none; :link, NOTE's lines that are the link's
line, spaces at their ends aside; :tasks, CAPTURE's managed headings of
the Task's ID; :written, how many of those are INTENT's Task as
written, blank lines at their ends aside, as
`techo-note-promote-recover' finds one.  Pure."
  (let* ((subtree (plist-get intent :subtree))
         (link (techo-note--bare (plist-get intent :link)))
         (id (plist-get intent :task-id))
         (found (seq-filter (lambda (node) (equal (plist-get node :id) id))
                            (techo-note-file-nodes (or capture "")))))
    (list :todo (if note (length (techo-note--promote-candidates note subtree)) 0)
          :link (if note (cl-count link (mapcar #'techo-note--bare (techo-note--lines note))
                                   :test #'equal)
                  0)
          :tasks (length found)
          :written (cl-count-if (lambda (node)
                                  (equal (substring capture (plist-get node :start)
                                                    (car (techo-note--subtree-ends
                                                          capture (plist-get node :start))))
                                         (plist-get intent :task)))
                                found))))

;;;; A Task made on another device (slice M3c8c)

(defun techo-note-arrival-target (capture value &optional parent-title zone config)
  "Append the Task VALUE, made on another device, to CAPTURE, a Task file's text.
Return (:text NEW :start AT :task SUBTREE :value TASK).  SUBTREE is a
new Task heading at level 1, as `techo-note-heading-new' writes VALUE
under CAPTURE's context, PARENT-TITLE and ZONE as that takes them: its
keyword the status, its planning line the dates, its drawer its ID,
kind, tags, content type and parent.  NEW is CAPTURE with SUBTREE at
its end, from AT, as a promotion puts a Task there
\(`techo-note--promote-target'); TASK what SUBTREE projects to there.
CAPTURE nil is an empty file; CONFIG names its nodes' pairs, as
`techo-note--promote-target' takes it.  Or (:refused RULE :detail
DETAIL), as those refuse it: a status no keyword of CAPTURE shows, a
body holding local syntax or a line that sets how the file's nodes
read, a title Org cannot hold; a CAPTURE with a drawer of its own,
`not-a-task-file'; one with VALUE's ID on any property line,
`id-taken'; SUBTREE not one Task reading as itself at CAPTURE's end,
`unrepresentable' (`:file-setting', `:not-one-node', `:capture'); the
Task that ended CAPTURE reading otherwise with it after (`:sibling').
A Contact VALUE, made elsewhere, goes to the end of a Contact file's
text alike, as `techo-note-heading-new' writes one: no keyword, no
planning line, its block holding its props (slice M3d8b).  Pure."
  (catch 'techo-note-refused
    (let* ((capture (or capture ""))
           (context (techo-note-file-context capture))
           (new (techo-note-heading-new value 1 context parent-title zone)))
      (when (plist-get new :refused) (throw 'techo-note-refused new))
      (let* ((task (plist-get new :text))
             (read (techo-note-heading-project task 0 (length task) context)))
        (when (plist-get read :refused) (throw 'techo-note-refused read))
        (let ((target (techo-note--promote-target capture task (plist-get read :value) context
                                                  nil config)))
          (list :text (plist-get target :text) :start (plist-get target :start)
                :task task :value (plist-get read :value)))))))

(defun techo-note-arrival-recover (intent capture &optional config)
  "Return what recovery of the arrival INTENT does next, CAPTURE its file's text.
INTENT holds :task, the Task's subtree as it is appended, :value, what
it projects to, its ID among it, and :started, the write-start marker,
set just before the capture file's write.  CAPTURE nil: no file is at
its name; CONFIG names its nodes' pairs.  The Task is found by its ID
among CAPTURE's managed headings, as a promotion's is
\(`techo-note-promote-recover'): one whose subtree, but for the blank
lines that end it, is INTENT's :task is written, whatever else in
CAPTURE changed.  Return:

- (:step acknowledge): there, once, as written;
- (:step append :text NEW): absent, the marker not set: NEW is CAPTURE
  with it at its end (`techo-note--promote-target');
- (:step hold): absent, the marker not set, and no file at the name:
  never made by an append;
- (:step retire :reason RULE :detail DETAIL): absent, the marker not
  set, and it no longer goes in as it reads, by the append's refusal:
  nothing was written;
- (:step drop :reason RULE): `target-missing', absent once the marker
  is set: it may be the person's deletion, and it is never appended
  again; `target-twice' or `target-differs', there but not as written.

Asked again of the same texts, it says the same.  Pure."
  (let* ((value (plist-get intent :value))
         (found (seq-filter (lambda (node) (equal (plist-get node :id) (plist-get value :id)))
                            (techo-note-file-nodes (or capture "")))))
    (cond
     ((cdr found) '(:step drop :reason target-twice))
     ;; Blank lines after it, another writer's, are no edit of it.
     (found (if (equal (substring capture (plist-get (car found) :start)
                                  (car (techo-note--subtree-ends capture
                                                                 (plist-get (car found) :start))))
                       (plist-get intent :task))
                '(:step acknowledge)
              '(:step drop :reason target-differs)))
     ((plist-get intent :started) '(:step drop :reason target-missing))
     ((null capture) '(:step hold))
     (t (let ((appended (catch 'techo-note-refused
                          (techo-note--promote-target capture (plist-get intent :task) value nil nil
                                                      config))))
          (if (plist-get appended :refused)
              (list :step 'retire :reason (plist-get appended :refused)
                    :detail (plist-get appended :detail))
            (list :step 'append :text (plist-get appended :text))))))))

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

(defconst techo-note-read-only-words
  "Techo: a body that is not Org is read-only here, kept as the server has it"
  "The `read-only' value of a body that is not Org in a buffer; an edit is told it.
Techo's own writes into the buffer yield to this read-only, and to no
other (`techo-note--own-inhibit').  Slice M3d2.")

(defun techo-note--unprotect (start end &optional object)
  "Take Techo's read-only off START to END of OBJECT, a string or this buffer.
Only where Techo put it, `techo-note-read-only': its `read-only', the
`rear-nonsticky' that ends it, and the mark itself."
  (let ((at start))
    (while (and at (< at end)
                (setq at (text-property-not-all at end 'techo-note-read-only nil object)))
      (let ((stop (or (next-single-property-change at 'techo-note-read-only object end) end)))
        (remove-list-of-text-properties at stop '(read-only rear-nonsticky techo-note-read-only)
                                        object)
        (setq at stop)))))

(defun techo-note--filter-substring (filter start end delete)
  "Return FILTER's text of START to END, DELETE its, with no read-only of Techo's.
Around `filter-buffer-substring-function' in a buffer Techo protects
\(`techo-note-protect'): text copied or killed out of it, a subtree
refiled, pasted or yanked elsewhere, carries no read-only of Techo's,
which would block an edit there that Techo knows nothing of."
  (let ((text (funcall filter start end delete)))
    (when (stringp text) (techo-note--unprotect 0 (length text) text))
    text))

(defun techo-note-protect (spans)
  "Make SPANS of the current buffer read-only, and no other text of Techo's.
SPANS are character offsets in the buffer's whole text, as
`techo-note-read-only-spans' gives them.  Each takes `read-only'
`techo-note-read-only-words', so typing in it is refused saying so,
and `delete-trailing-whitespace' passes it over
\(`region-modifiable-p'); its last character passes nothing on to text
typed after it (`rear-nonsticky'), and its first is not front-sticky,
so Org's own insertions before it, a LOGBOOK or a logged note, still
go.  No modification is made, and no undo entry.  Text copied or
killed out of the buffer leaves Techo's read-only behind
\(`techo-note--filter-substring').  Slice M3d2."
  (with-silent-modifications
    (save-restriction
      (widen)
      (techo-note--unprotect (point-min) (point-max))
      (dolist (span spans)
        (let ((start (+ (point-min) (car span))) (end (+ (point-min) (cdr span))))
          (when (and (< start end) (<= end (point-max)))
            (add-text-properties start end (list 'read-only techo-note-read-only-words
                                                 'techo-note-read-only t))
            (put-text-property (1- end) end 'rear-nonsticky
                               '(read-only techo-note-read-only)))))))
  (if spans
      (add-function :around (local 'filter-buffer-substring-function)
                    #'techo-note--filter-substring)
    (remove-function (local 'filter-buffer-substring-function) #'techo-note--filter-substring)))

(defun techo-note--own-inhibit ()
  "Return `inhibit-read-only' as Techo's own write into this buffer binds it.
The read-only Techo keeps on a body that is not Org yields to it
\(`techo-note-read-only-words'), as a list naming that value; other
read-only text does not, nor a read-only buffer.  Slice M3d2."
  (cond ((eq inhibit-read-only t) t)
        (buffer-read-only inhibit-read-only)
        (t (cons techo-note-read-only-words (and (listp inhibit-read-only) inhibit-read-only)))))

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
input, runs a timer or takes process output.  The read-only Techo
keeps on a body that is not Org yields to the change, and no other
read-only does (`techo-note--own-inhibit', slice M3d2).  From
`techo-lb-replace-and-write'."
  (if (null buffer)
      (progn (when before (funcall before))
             (techo-note-write file text expected))
    (with-current-buffer buffer
      (let ((inhibit-read-only (techo-note--own-inhibit))
            (group (prepare-change-group)) (undo buffer-undo-list)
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
