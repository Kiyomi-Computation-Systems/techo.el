;;; body-contract.el --- Org text to a Techo node value and back -*- lexical-binding: t; -*-

;;; Commentary:

;; The prototype of slice 0e's Org contract, .plans/body-contract.md.
;;
;; A managed node is a file (Note, Project, Journal) or a heading in a
;; shared file (Task, Contact).  `techo-body-project' reads a node's Org
;; text into a node value; `techo-body-inject' writes a node value into
;; the node's current Org text and keeps local-only text in place.
;; `techo-body-merge' is the three-way line merge of two edits of a
;; projected body.  `techo-body-steps' says which queue steps a save
;; asks for.  `techo-body-links' reads a body's `id:' links, which are
;; backlinks only.  `techo-body-decode' and `techo-body-encode' are the
;; byte rules for a managed file.
;;
;; Everything here is pure: no file, buffer-visiting or network I/O.
;; Org's own parser runs in a temporary buffer, so that what is local
;; text, a title or a link is what Org reads.  A refusal is a plist
;; (:refused RULE :detail DETAIL); RULE names the rule in the contract.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'org)
(require 'org-element)
(require 'org-src)
(require 'subr-x)
(require 'time-date)

(load (expand-file-name "org-tags.el" (file-name-directory (or load-file-name buffer-file-name)))
      nil t)
(declare-function techo-org-tags-decode "org-tags" (text))
(declare-function techo-org-tags-encode "org-tags" (tags))

(defconst techo-body-default-config
  '(:todo ("TODO") :done ("DONE" "CANCELLED") :wontdo ("CANCELLED")
    :zone 0 :inline-level 15 :level 1 :index nil)
  "What the contract reads from Org's configuration and the index.
:todo and :done are a file's not-done and done keywords, in order.
:wontdo is the configured set of done keywords that mean WONTDO.
:zone is the ZONE `decode-time' takes, to show a moment.
:inline-level is the heading level at which Org reads an inline task.
:level is the heading level of a new Task or Contact.
:index is an alist from an enrolled node's Org ID to its node ID.")

(defconst techo-body--heading-start-re "\\`\\*+ "
  "A heading line, as `org-outline-regexp' reads one.")

(defconst techo-body--planning-re "\\`[ \t]*\\(?:CLOSED\\|DEADLINE\\|SCHEDULED\\):"
  "A planning line, as Org's parser finds one: in any case.")

(defconst techo-body--properties-re "\\`[ \t]*:PROPERTIES:[ \t]*\\'"
  "The first line of a property drawer.")

(defconst techo-body--end-re "\\`[ \t]*:END:[ \t]*\\'"
  "The last line of a drawer.")

(defconst techo-body--note-re
  (concat "\\`[ \t]*- \\(?:State +\\(?:\"[^\"\n]*\" +\\)?from \\|Note taken on \\[\\|CLOSING NOTE \\["
          "\\|Rescheduled from \"\\|Not scheduled, was \"\\|New deadline from \""
          "\\|Removed deadline, was \"\\|Refiled on \\[\\)")
  "The first line of a note Org logs, by the default `org-log-note-headings'.")

(defconst techo-body--title-re "\\`[ \t]*#\\+title:\\(.*\\)\\'"
  "A title keyword, matched without regard to case.")

(defconst techo-body--comment-re "\\`[ \t]*#\\(?: .*\\)?\\'"
  "A comment line.  Comments, and no blank line, may come before a file's drawer.")

(defconst techo-body--property-re
  "\\`\\([ \t]*\\):\\(\\S-+\\):\\(?:\\(\\)\\|[ \t]+\\(.*?\\)\\)[ \t]*\\'"
  "A property line, as `org-property-re' reads one.")

(defconst techo-body--v7-re
  "\\`[0-9a-f]\\{8\\}-[0-9a-f]\\{4\\}-7[0-9a-f]\\{3\\}-[89ab][0-9a-f]\\{3\\}-[0-9a-f]\\{12\\}\\'"
  "A version 7 UUID with the RFC 9562 variant, in lower case.")

(defconst techo-body--managed-keys
  '("ID" "TECHO_ID" "TECHO_KIND" "TECHO_TAGS" "TECHO_PARENT" "TECHO_MENTIONS"
    "TECHO_RELATED" "TECHO_BLOCKS" "TECHO_AT" "TECHO_CONTENT_TYPE" "TECHO_DEADLINE"
    "TECHO_SCHEDULED")
  "Property keys the contract owns.  Any other key is local text.")

(defconst techo-body--owned-props
  '(("note" at) ("task" status deadline scheduled) ("project") ("journal"))
  "The props members the contract owns for each kind but a Contact, in order.
A Contact's props are all in its block.  Any other member is the store's.")

(defconst techo-body--day-names ["Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat"]
  "Day names written into a new timestamp.  Org reads any.")

(defconst techo-body--source-languages
  '(("text/markdown" . "markdown") ("text/plain" . "text") ("text/html" . "html")
    ("application/json" . "json"))
  "The source block language shown for a content type that is not Org.
Keyed by the type's part before any `;', in lower case; any other
type is shown as `text'.")

(defun techo-body--bare-type (type)
  "Return the content TYPE's part before any `;', without spaces at its ends."
  (string-trim (substring type 0 (string-search ";" type)) " +" " +"))

(defun techo-body-org-type-p (type)
  "Return non-nil when the content TYPE, a string, is Org.
The guide's reading rule (\"A link written in a body\", at Techo
`99b1b40'): the type before any `;', without regard to case, so
`Text/Org; charset=utf-8' is Org.  Any other type is not."
  (and (stringp type) (string-equal-ignore-case (techo-body--bare-type type) "text/org")))

(defun techo-body--org-body-p (type)
  "Return non-nil when a body read under TYPE is Org: :keep, no type, is."
  (or (eq type :keep) (techo-body-org-type-p type)))

;;; Small helpers

(defun techo-body--conf (config key)
  "Return KEY from CONFIG, or from `techo-body-default-config'."
  (if (plist-member config key)
      (plist-get config key)
    (plist-get techo-body-default-config key)))

(defun techo-body--refuse (rule &optional detail)
  "Stop with the named RULE, and DETAIL if any."
  (throw 'techo-body-refused (list :refused rule :detail detail)))

(defun techo-body--match (regexp string &optional fold start)
  "Match REGEXP against STRING from START; ignore case only when FOLD."
  (let ((case-fold-search fold))
    (string-match regexp string start)))

(defun techo-body--lines (text)
  "Split TEXT into lines, each with its newline; the last may lack one."
  (let ((start 0) (end (length text)) lines)
    (while (< start end)
      (let ((newline (string-search "\n" text start)))
        (push (substring text start (if newline (1+ newline) end)) lines)
        (setq start (if newline (1+ newline) end))))
    (nreverse lines)))

(defun techo-body--bare (line)
  "Return LINE without its newline."
  (string-remove-suffix "\n" line))

(defun techo-body--heading-level (line)
  "Return the level of LINE when it is a heading, else nil."
  (when (techo-body--match techo-body--heading-start-re (techo-body--bare line))
    (1- (match-end 0))))

(defun techo-body-v7-p (id)
  "Return non-nil when ID is a version 7 UUID as Techo takes one."
  (and (stringp id) (techo-body--match techo-body--v7-re id) t))

(defun techo-body--normal-body (body)
  "Return BODY ending in a newline, unless it is empty."
  (if (or (equal body "") (string-suffix-p "\n" body)) body (concat body "\n")))

(defun techo-body--normal-title (title)
  "Return TITLE without spaces or tabs at either end."
  (string-trim title "[ \t]+" "[ \t]+"))

(defun techo-body--owned (kind props)
  "Return PROPS cut to the members the contract owns for KIND, in its order.
A Contact's props, and :keep, are returned as they are."
  (if (or (eq props :keep) (equal kind "contact"))
      props
    (cl-loop for key in (cdr (assoc kind techo-body--owned-props))
             when (assq key props) collect (assq key props))))

(defun techo-body--json-equal (a b)
  "Return non-nil when the JSON values A and B are equal, members in any order."
  (cond ((and (vectorp a) (vectorp b))
         (and (= (length a) (length b)) (cl-every #'techo-body--json-equal a b)))
        ((and (listp a) (listp b) (cl-every #'consp a) (cl-every #'consp b))
         (and (= (length a) (length b))
              (cl-every (lambda (member)
                          (let ((other (assq (car member) b)))
                            (and other (techo-body--json-equal (cdr member) (cdr other)))))
                        a)))
        (t (equal a b))))

(defun techo-body--props-equal (kind a b)
  "Return non-nil when the props A and B of a KIND node mean the same."
  (if (equal kind "contact")
      (techo-body--json-equal a b)
    (equal (techo-body--owned kind a) (techo-body--owned kind b))))

(defun techo-body-normal (value)
  "Return the node VALUE as the projection gives it back.
The title loses spaces and tabs at its ends; the body ends in a newline;
props keep only the members the contract owns, in its order."
  (let ((copy (copy-sequence value)))
    (plist-put copy :title (techo-body--normal-title (plist-get value :title)))
    (plist-put copy :body (techo-body--normal-body (plist-get value :body)))
    (when (plist-member value :props)
      (plist-put copy :props (techo-body--owned (plist-get value :kind) (plist-get value :props))))
    copy))

;;; Dates

(defun techo-body--real-date-p (year month day)
  "Return non-nil when YEAR, MONTH and DAY name a day of the calendar."
  (and (<= 1 month 12) (<= 1 day (date-days-in-month year month))))

(defun techo-body-when-form (when)
  "Return the form of the When string WHEN: date, local or moment.
Return nil when WHEN is none of the three."
  (and (stringp when)
       (techo-body--match
        (concat "\\`\\([0-9]\\{4\\}\\)-\\([0-9]\\{2\\}\\)-\\([0-9]\\{2\\}\\)"
                "\\(?:T\\([0-9]\\{2\\}\\):\\([0-9]\\{2\\}\\)\\(?::\\([0-9]\\{2\\}\\)Z\\)?\\)?\\'")
        when)
       (let ((hour (match-string 4 when)) (minute (match-string 5 when))
             (second (match-string 6 when)))
         (and (techo-body--real-date-p (string-to-number (match-string 1 when))
                                       (string-to-number (match-string 2 when))
                                       (string-to-number (match-string 3 when)))
              (or (null hour)
                  (and (<= (string-to-number hour) 23) (<= (string-to-number minute) 59)
                       (or (null second) (<= (string-to-number second) 59))))
              (cond ((null hour) 'date) ((null second) 'local) (t 'moment))))))

(defun techo-body--day-name (year month day)
  "Return the English day name of YEAR, MONTH and DAY."
  (aref techo-body--day-names
        (decoded-time-weekday (decode-time (encode-time (list 0 0 12 day month year nil nil t)) t))))

(defconst techo-body--timestamp-re
  (concat "\\`<\\([0-9]\\{4\\}\\)-\\([0-9]\\{2\\}\\)-\\([0-9]\\{2\\}\\)"
          "\\(?: +[^]+0-9>\r\n -]+\\)?"
          "\\(?: +\\([0-9]\\{1,2\\}\\):\\([0-9]\\{2\\}\\)\\(-[0-9]\\{1,2\\}:[0-9]\\{2\\}\\)?\\)?"
          "\\(\\(?: +[.+-]+[0-9]+[hdwmy]\\(?:/[0-9]+[hdwmy]\\)?\\)*\\)>\\'")
  "An active timestamp the contract reads: date, day, time, end, cookies.")

(defun techo-body--timestamp-parse (timestamp)
  "Read the active TIMESTAMP as (WHEN END COOKIES), or nil.
WHEN is a date or local time When; END is a time range's end, and
COOKIES its repeater and warning, each kept as Org wrote them."
  (when (techo-body--match techo-body--timestamp-re timestamp)
    (let ((year (string-to-number (match-string 1 timestamp)))
          (month (string-to-number (match-string 2 timestamp)))
          (day (string-to-number (match-string 3 timestamp)))
          (hour (match-string 4 timestamp)) (minute (match-string 5 timestamp))
          (end (or (match-string 6 timestamp) "")) (cookies (match-string 7 timestamp)))
      (when (and (techo-body--real-date-p year month day)
                 (or (null hour)
                     (and (<= (string-to-number hour) 23) (<= (string-to-number minute) 59))))
        (list (if hour
                  (format "%04d-%02d-%02dT%02d:%s" year month day (string-to-number hour) minute)
                (format "%04d-%02d-%02d" year month day))
              end cookies)))))

(defun techo-body--timestamp-render (when end cookies)
  "Return the active timestamp for the date or local WHEN.
END follows the time when WHEN has one; COOKIES follow both."
  (let ((year (string-to-number (substring when 0 4)))
        (month (string-to-number (substring when 5 7)))
        (day (string-to-number (substring when 8 10))))
    (concat "<" (substring when 0 10) " " (techo-body--day-name year month day)
            (if (> (length when) 10) (concat " " (substring when 11 16) end) "")
            cookies ">")))

(defun techo-body--offset (seconds)
  "Return SECONDS east of UTC as an offset like +0100."
  (format "%s%02d%02d" (if (< seconds 0) "-" "+")
          (/ (abs seconds) 3600) (/ (% (abs seconds) 3600) 60)))

(defun techo-body--moment-local (moment zone)
  "Return (LOCAL . OFFSET): the moment When MOMENT shown in ZONE.
LOCAL is a local time When, to the minute; OFFSET is like +0100."
  (let* ((time (encode-time (list (string-to-number (substring moment 17 19))
                                  (string-to-number (substring moment 14 16))
                                  (string-to-number (substring moment 11 13))
                                  (string-to-number (substring moment 8 10))
                                  (string-to-number (substring moment 5 7))
                                  (string-to-number (substring moment 0 4))
                                  nil nil t)))
         (local (decode-time time zone)))
    (cons (format "%04d-%02d-%02dT%02d:%02d" (decoded-time-year local) (decoded-time-month local)
                  (decoded-time-day local) (decoded-time-hour local) (decoded-time-minute local))
          (techo-body--offset (decoded-time-zone local)))))

(defun techo-body--moment-property (value)
  "Read a moment property VALUE, \"MOMENT OFFSET\", as (MOMENT . SECONDS)."
  (let ((parts (and value
                    (techo-body--match
                     "\\`\\(\\S-+\\) \\([+-]\\)\\([0-9]\\{2\\}\\)\\([0-5][0-9]\\)\\'" value)
                    (mapcar (lambda (n) (match-string n value)) '(1 2 3 4)))))
    (if (and parts (eq (techo-body-when-form (car parts)) 'moment))
        (cons (car parts)
              (* (if (equal (nth 1 parts) "-") -1 1)
                 (+ (* 3600 (string-to-number (nth 2 parts)))
                    (* 60 (string-to-number (nth 3 parts))))))
      (techo-body--refuse 'when-invalid value))))

;;; The heading line

(defun techo-body--heading-regexp (config)
  "Return Org's complex heading regexp for CONFIG's keywords."
  (concat "\\`\\(\\*+\\)\\(?: +\\("
          (regexp-opt (append (techo-body--conf config :todo) (techo-body--conf config :done)))
          "\\)\\)?\\(?: +\\(\\[#.\\]\\)\\)?\\(?: +\\(.*?\\)\\)??"
          "\\(?:[ \t]+\\(:[[:alnum:]_@#%:]+:\\)\\)?[ \t]*\\'"))

(defun techo-body--heading (line config)
  "Read the heading LINE into a plist, by CONFIG's keywords."
  (let ((bare (techo-body--bare line)))
    (techo-body--match (techo-body--heading-regexp config) bare)
    (list :line line :level (length (match-string 1 bare)) :keyword (match-string 2 bare)
          :priority (match-string 3 bare) :title (or (match-string 4 bare) "")
          :tags (match-string 5 bare))))

(defun techo-body--heading-set (head field new config)
  "Return the heading HEAD with FIELD, keyword or title, set to NEW.
Only that part of the line changes.  CONFIG gives the keywords."
  (let* ((line (plist-get head :line)) (bare (techo-body--bare line))
         (group (if (eq field 'keyword) 2 4)))
    (techo-body--match (techo-body--heading-regexp config) bare)
    (let ((edited
           (cond ((match-beginning group)
                  (concat (substring bare 0 (match-beginning group)) new
                          (substring bare (match-end group))))
                 ((equal new "") bare)
                 (t (let ((at (or (and (eq field 'title) (or (match-end 3) (match-end 2)))
                                  (match-end 1))))
                      ;; A title goes before the tags; with none, the
                      ;; line's trailing blanks go.
                      (concat (substring bare 0 at) " " new
                              (if (or (eq field 'keyword) (match-beginning 5))
                                  (substring bare at)
                                "")))))))
      (techo-body--heading (concat edited (substring line (length bare))) config))))

;;; Planning lines

(defun techo-body--planning-parse (line)
  "Read the planning LINE as (:indent :items :trail :eol), or refuse.
Each item is (SEPARATOR KEY SPACE TIMESTAMP), as written.  A key Org's
parser does not read, in lower or mixed case, is refused, and so is a
key given twice."
  (let* ((bare (techo-body--bare line))
         (indent (progn (techo-body--match "\\`[ \t]*" bare) (match-string 0 bare)))
         (pos (length indent)) items trail)
    (while (not trail)
      (if (and (techo-body--match
                "\\([ \t]*\\)\\(CLOSED\\|DEADLINE\\|SCHEDULED\\):\\([ \t]*\\)\\(<[^>\n]*>\\|\\[[^]\n]*\\]\\)"
                bare t pos)
               (= (match-beginning 0) pos))
          (let ((key (match-string 2 bare)))
            (when (or (not (equal key (upcase key))) (assoc key (mapcar #'cdr items)))
              (techo-body--refuse 'planning-unreadable bare))
            (push (list (match-string 1 bare) key (match-string 3 bare) (match-string 4 bare)) items)
            (setq pos (match-end 0)))
        (if (techo-body--match "\\`[ \t]*\\'" (substring bare pos))
            (setq trail (substring bare pos))
          (techo-body--refuse 'planning-unreadable bare))))
    (list :indent indent :items (nreverse items) :trail trail
          :eol (substring line (length bare)))))

(defun techo-body--planning-render (planning)
  "Return the planning line PLANNING as text.
A planning line with no item left is no line: it is nil, never rendered."
  (concat (plist-get planning :indent)
          (mapconcat (pcase-lambda (`(,sep ,key ,space ,stamp)) (concat sep key ":" space stamp))
                     (plist-get planning :items) "")
          (plist-get planning :trail) (plist-get planning :eol)))

(defun techo-body--planning-item (planning key)
  "Return PLANNING's item for KEY, or nil."
  (cl-find key (plist-get planning :items) :key #'cadr :test #'equal))

;;; Drawers

(defun techo-body--drawer-end (lines)
  "Return the index of the drawer end in LINES, which start at a drawer.
Return nil when there is none.  Each caller checks that every line
between is a property line, which no heading is."
  (cl-loop for line in (cdr lines) for index from 1
           when (techo-body--match techo-body--end-re (techo-body--bare line) t) return index))

(defun techo-body--drawer-parse (lines)
  "Read LINES, a whole property drawer, into (:begin :entries :end).
Refuse a line Org would not take in a property drawer, and a key the
contract owns given twice or continued with +."
  (let (entries)
    (dolist (line (butlast (cdr lines)))
      (let ((bare (techo-body--bare line)))
        (unless (techo-body--match techo-body--property-re bare)
          (techo-body--refuse 'drawer-invalid bare))
        (let* ((key (match-string 2 bare)) (base (upcase (string-remove-suffix "+" key))))
          (when (and (member base techo-body--managed-keys)
                     (or (string-suffix-p "+" key)
                         (cl-find base entries :key (lambda (e) (plist-get e :key)) :test #'equal)))
            (techo-body--refuse 'property-invalid key))
          (push (list :line line :key (upcase key) :spelled key :indent (match-string 1 bare)
                      :value (or (match-string 4 bare) ""))
                entries))))
    (list :begin (car lines) :entries (nreverse entries) :end (car (last lines)))))

(defun techo-body--drawer-get (drawer key)
  "Return the value of property KEY in DRAWER, or nil when it is absent."
  (plist-get (cl-find key (plist-get drawer :entries) :key (lambda (e) (plist-get e :key))
                      :test #'equal)
             :value))

(defun techo-body--drawer-set (drawer key value)
  "Return DRAWER with property KEY set to the string VALUE.
VALUE nil removes the property.  A line whose value is already VALUE
is kept as it is; a new property goes last."
  (let* ((entries (plist-get drawer :entries))
         (entry (cl-find key entries :key (lambda (e) (plist-get e :key)) :test #'equal))
         (line (lambda (indent spelled)
                 (concat indent ":" spelled ":" (if (equal value "") "" (concat " " value)) "\n")))
         (fresh (lambda (indent spelled)
                  (list :line (funcall line indent spelled) :key key :spelled spelled
                        :indent indent :value value))))
    (list :begin (plist-get drawer :begin)
          :entries (cond ((and entry (null value)) (remq entry entries))
                         ((null value) entries)
                         ((not entry)
                          (append entries
                                  (list (funcall fresh (progn (techo-body--match "\\`[ \t]*"
                                                                                 (plist-get drawer :begin))
                                                              (match-string 0 (plist-get drawer :begin)))
                                                 key))))
                         ((equal (plist-get entry :value) value) entries)
                         (t (mapcar (lambda (e)
                                      (if (eq e entry)
                                          (funcall fresh (plist-get e :indent) (plist-get e :spelled))
                                        e))
                                    entries)))
          :end (plist-get drawer :end))))

(defun techo-body--drawer-render (drawer)
  "Return DRAWER as text."
  (concat (plist-get drawer :begin)
          (mapconcat (lambda (e) (plist-get e :line)) (plist-get drawer :entries) "")
          (plist-get drawer :end)))

;;; What Org reads under a node's metadata

(defun techo-body--block-length (lines)
  "Return how many of LINES a source block at their first line spans.
Return nil when none starts there, or it has no end before the next
heading."
  (when (techo-body--match "\\`[ \t]*#\\+begin_src\\(?:[ \t].*\\)?\\'" (techo-body--bare (car lines)) t)
    (cl-loop for line in (cdr lines) for count from 2
             for text = (techo-body--bare line)
             when (techo-body--match techo-body--heading-start-re text) return nil
             when (techo-body--match "\\`[ \t]*#\\+end_src[ \t]*\\'" text t) return count)))

(defun techo-body--org-read (text shape contact)
  "Return a vector: for each line of TEXT, what Org's own parser takes it for.
A line is nil, prose, or `local' (a clock, a LOGBOOK drawer, or a
logged note at a heading's log position), `title' (a title keyword) or
`contact' (the Contact block).  SHAPE is the node's shape; CONTACT
non-nil lets the node's own log position hold the Contact block.
Refuse a managed heading inside the node, as Org reads its drawer."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let ((tree (org-element-parse-buffer 'element))
          (roles (make-vector (max 1 (length (techo-body--lines text))) nil)))
      (cl-labels ((line (pos) (1- (line-number-at-pos pos)))
                  (last (element)
                    (save-excursion (goto-char (org-element-property :end element))
                                    (skip-chars-backward " \t\n")
                                    (line (point))))
                  (mark (element role)
                    (cl-loop for i from (line (org-element-property :begin element)) to (last element)
                             do (aset roles i role)))
                  (name (element) (upcase (or (org-element-property :drawer-name element) ""))))
        (org-element-map tree '(clock drawer)
          (lambda (element)
            (when (or (eq (org-element-type element) 'clock) (equal (name element) "LOGBOOK"))
              (mark element 'local))))
        (org-element-map tree 'keyword
          (lambda (element)
            (when (equal (org-element-property :key element) "TITLE") (mark element 'title))))
        (org-element-map tree 'headline
          (lambda (headline)
            (let* ((own (and (eq shape 'heading) (= (line (org-element-property :begin headline)) 0)))
                   (section (car (org-element-contents headline)))
                   (children (and (eq (org-element-type section) 'section)
                                  (org-element-contents section)))
                   (open t) (block (and own contact)))
              (unless own
                (dolist (child children)
                  (when (eq (org-element-type child) 'property-drawer)
                    (org-element-map child 'node-property
                      (lambda (property)
                        (when (equal (upcase (org-element-property :key property)) "TECHO_KIND")
                          (techo-body--refuse 'nested-managed
                                              (org-element-property :raw-value headline))))))))
              ;; The log position: after the planning line and the
              ;; property drawer, LOGBOOK drawers, clocks and logged notes.
              (dolist (child children)
                (when open
                  (pcase (org-element-type child)
                    ((or 'planning 'property-drawer 'clock) nil)
                    ('drawer (cond ((equal (name child) "LOGBOOK") nil)
                                   ((and block (equal (name child) "TECHO_CONTACT"))
                                    (mark child 'contact)
                                    (setq block nil))
                                   (t (setq open nil))))
                    ('plain-list
                     (dolist (item (org-element-contents child))
                       (if (and open (techo-body--match
                                      techo-body--note-re
                                      (buffer-substring-no-properties
                                       (org-element-property :begin item)
                                       (save-excursion (goto-char (org-element-property :begin item))
                                                       (line-end-position)))))
                           (mark item 'local)
                         (setq open nil))))
                    (_ (setq open nil)))))))))
      roles)))

(defun techo-body--classify (text skip level shape contact config)
  "Sort the lines of TEXT after its first SKIP lines into elements.
Each is (TYPE . LINE), TYPE being body, local or title as Org reads the
whole TEXT; the Contact block is one (contact . LINES).  LEVEL is the
node's heading level, 0 for a file; SHAPE and CONTACT are as for
`techo-body--org-read'.  CONFIG gives the inline task level."
  (let ((roles (techo-body--org-read text shape contact))
        (inline (techo-body--conf config :inline-level))
        (index skip) out)
    (dolist (line (nthcdr skip (techo-body--lines text)))
      (let ((stars (techo-body--heading-level line)))
        (cond ((null stars))
              ((<= stars level) (techo-body--refuse 'not-a-subtree (techo-body--bare line)))
              ((>= stars inline) (techo-body--refuse 'heading-too-deep (techo-body--bare line)))))
      (let ((role (aref roles index)))
        (if (and (eq role 'contact) (eq (car-safe (car out)) 'contact))
            (setcdr (car out) (append (cdar out) (list line)))
          (push (if (eq role 'contact) (list 'contact line) (cons (or role 'body) line)) out)))
      (setq index (1+ index)))
    (nreverse out)))

(defun techo-body--body-lines (elements)
  "Return the body lines among ELEMENTS, as they are in the file."
  (cl-loop for element in elements when (eq (car element) 'body) collect (cdr element)))

(defun techo-body--relative (line level)
  "Return LINE with LEVEL stars taken off when it is a heading."
  (if (techo-body--heading-level line) (substring line level) line))

(defun techo-body--absolute (line level)
  "Return LINE with LEVEL stars put on when it is a heading."
  (if (techo-body--heading-level line) (concat (make-string level ?*) line) line))

;;; Parsing a node

(defun techo-body--kind (drawer shape)
  "Return the kind in DRAWER, or refuse one that SHAPE cannot hold."
  (let ((kind (techo-body--drawer-get drawer "TECHO_KIND")))
    (cond ((null kind) (techo-body--refuse 'not-managed))
          ((not (member kind '("note" "project" "journal" "task" "contact")))
           (techo-body--refuse 'kind-unknown kind))
          ((not (member kind (if (eq shape 'file) '("note" "project" "journal") '("task" "contact"))))
           (techo-body--refuse 'kind-misplaced kind))
          (t kind))))

(defun techo-body--parse-heading (text lines config)
  "Parse TEXT, a managed heading's subtree split into LINES, by CONFIG."
  (let* ((head (techo-body--heading (car lines) config))
         (rest (cdr lines)) planning)
    (when (and rest (techo-body--match techo-body--planning-re (techo-body--bare (car rest)) t))
      (setq planning (techo-body--planning-parse (car rest)) rest (cdr rest)))
    (unless (and rest (techo-body--match techo-body--properties-re (techo-body--bare (car rest)) t))
      (techo-body--refuse 'not-managed))
    (let* ((end (or (techo-body--drawer-end rest) (techo-body--refuse 'drawer-invalid)))
           (drawer (techo-body--drawer-parse (seq-take rest (1+ end))))
           (kind (techo-body--kind drawer 'heading)))
      (when (and planning (not (equal kind "task")))
        (techo-body--refuse 'planning-not-task))
      (list :shape 'heading :kind kind :level (plist-get head :level) :heading head
            :planning planning :drawer drawer
            :elements (techo-body--classify text (+ 2 end (if planning 1 0)) (plist-get head :level)
                                            'heading (equal kind "contact") config)))))

(defun techo-body--parse-file (text lines config)
  "Parse TEXT, a managed file split into LINES, by CONFIG."
  (let (head)
    (while (and lines (techo-body--match techo-body--comment-re (techo-body--bare (car lines))))
      (push (car lines) head)
      (setq lines (cdr lines)))
    (unless (and lines (techo-body--match techo-body--properties-re (techo-body--bare (car lines)) t))
      (techo-body--refuse 'not-managed))
    (let* ((end (or (techo-body--drawer-end lines) (techo-body--refuse 'drawer-invalid)))
           (drawer (techo-body--drawer-parse (seq-take lines (1+ end)))))
      (list :shape 'file :kind (techo-body--kind drawer 'file) :level 0 :head (reverse head)   ; not `nreverse': counted below
            :drawer drawer
            :elements (techo-body--classify text (+ (length head) end 1) 0 'file nil config)))))

(defun techo-body--parse (text config)
  "Parse the node TEXT, a file or a heading's subtree, by CONFIG."
  (let ((lines (techo-body--lines text)))
    (if (and lines (techo-body--heading-level (car lines)))
        (techo-body--parse-heading text lines config)
      (techo-body--parse-file text lines config))))

(defun techo-body--meta (doc)
  "Return the text of DOC above its elements: its head or heading, and drawer."
  (concat (if (eq (plist-get doc :shape) 'file)
              (apply #'concat (plist-get doc :head))
            (concat (plist-get (plist-get doc :heading) :line)
                    (if (plist-get doc :planning)
                        (techo-body--planning-render (plist-get doc :planning))
                      "")))
          (techo-body--drawer-render (plist-get doc :drawer))))

(defun techo-body--render (doc)
  "Return the node DOC as text."
  (concat (techo-body--meta doc)
          (mapconcat (lambda (element)
                       (if (eq (car element) 'contact) (apply #'concat (cdr element)) (cdr element)))
                     (plist-get doc :elements) "")))

;;; Reading values out of a parsed node

(defun techo-body--json-ids (value self)
  "Read the link property VALUE, a JSON array of node IDs, as a vector.
A node cannot link to itself: SELF, the node's own ID, is refused."
  (if (or (null value) (equal value ""))
      []
    (let ((ids (condition-case nil (json-parse-string value) (json-error nil))))
      (if (and (vectorp ids) (cl-every #'techo-body-v7-p ids) (not (seq-contains-p ids self)))
          ids
        (techo-body--refuse 'links-invalid value)))))

(defun techo-body--parent (value config)
  "Read the parent property VALUE: an `id:' link or a bare ID.
The ID is a node ID, or an Org ID that CONFIG's index maps to one."
  (let* ((raw (cond ((or (null value) (equal value "")) nil)
                    ((techo-body--match "\\`\\[\\[id:\\([^]\n]+\\)\\]\\(?:\\[[^]\n]*\\]\\)?\\]\\'" value)
                     (match-string 1 value))
                    (t value)))
         (mapped (cdr (assoc raw (techo-body--conf config :index)))))
    (cond ((null raw) nil)
          ((techo-body-v7-p raw) raw)
          ((techo-body-v7-p mapped) mapped)
          (t (techo-body--refuse 'parent-invalid value)))))

(defun techo-body--tags (value)
  "Read the TECHO_TAGS property VALUE: :keep when absent, [] when empty."
  (cond ((null value) :keep)
        ((equal value "") [])
        (t (let ((read (techo-org-tags-decode value)))
             (if (eq (plist-get read :status) 'present)
                 (plist-get read :tags)
               (techo-body--refuse 'tags-invalid value))))))

(defun techo-body--content-type (value)
  "Read the content type property VALUE: :keep when absent or empty."
  (cond ((or (null value) (equal value "")) :keep)
        ((and (techo-body--match "\\`[ -~]\\{1,255\\}\\'" value) (string-search "/" value)) value)
        (t (techo-body--refuse 'content-type-invalid value))))

(defun techo-body--status (keyword config)
  "Return the Task status Org's KEYWORD maps to, by CONFIG."
  (cond ((not (member keyword (techo-body--conf config :done))) "TODO")
        ((member keyword (techo-body--conf config :wontdo)) "WONTDO")
        (t "DONE")))

(defun techo-body--when-at (doc key)
  "Return the When in DOC's planning line for KEY, with its moment."
  (let* ((item (techo-body--planning-item (plist-get doc :planning) key))
         (parsed (and item (or (techo-body--timestamp-parse (nth 3 item))
                               (techo-body--refuse 'planning-unreadable (nth 3 item)))))
         (moment (techo-body--drawer-get (plist-get doc :drawer) (concat "TECHO_" key))))
    (when parsed
      (or (and moment
               (let ((stored (techo-body--moment-property moment)))
                 (and (equal (car (techo-body--moment-local (car stored) (cdr stored))) (car parsed))
                      (car stored))))
          (car parsed)))))

(defun techo-body--source-block (lines)
  "Return the body in the source block LINES, which must be exactly one block."
  (if (and lines (eql (techo-body--block-length lines) (length lines)))
      (org-unescape-code-in-string (apply #'concat (butlast (cdr lines))))
    (techo-body--refuse 'foreign-body-malformed)))

(defun techo-body--contact (elements)
  "Read the Contact block among ELEMENTS: :keep when it is absent."
  (let ((block (cdr (assq 'contact elements))))
    (if (not block)
        :keep
      (let ((props (condition-case nil
                       (json-parse-string (apply #'concat (butlast (cdr block)))
                                          :object-type 'alist :null-object :null
                                          :false-object :false)
                     (json-error :invalid))))
        (if (listp props) props (techo-body--refuse 'contact-invalid))))))

(defun techo-body--value (doc config)
  "Return the node value in DOC, by CONFIG, or refuse."
  (let* ((drawer (plist-get doc :drawer)) (kind (plist-get doc :kind))
         (elements (plist-get doc :elements))
         (org-id (or (techo-body--drawer-get drawer "ID") (techo-body--refuse 'no-id)))
         (techo-id (techo-body--drawer-get drawer "TECHO_ID"))
         (id (or techo-id org-id))
         (titles (cl-loop for e in elements when (eq (car e) 'title) collect (cdr e)))
         (lines (mapcar (lambda (line) (techo-body--relative line (plist-get doc :level)))
                        (techo-body--body-lines elements)))
         (type (techo-body--content-type (techo-body--drawer-get drawer "TECHO_CONTENT_TYPE"))))
    (unless (techo-body-v7-p id) (techo-body--refuse 'id-not-v7 id))
    (when (and titles (eq (plist-get doc :shape) 'heading)) (techo-body--refuse 'body-has-title))
    (when (cdr titles) (techo-body--refuse 'title-twice))
    (list :id id :org-id org-id :kind kind
          :title (if (eq (plist-get doc :shape) 'heading)
                     (techo-body--normal-title (plist-get (plist-get doc :heading) :title))
                   ;; Org trims a keyword's value of blanks, a CR included.
                   (if titles
                       (progn (techo-body--match techo-body--title-re (techo-body--bare (car titles)) t)
                              (string-trim (match-string 1 (techo-body--bare (car titles)))
                                           "[ \t\r]+" "[ \t\r]+"))
                     ""))
          :body (techo-body--normal-body
                 (if (techo-body--org-body-p type) (apply #'concat lines) (techo-body--source-block lines)))
          :content-type type
          :parent (techo-body--parent (techo-body--drawer-get drawer "TECHO_PARENT") config)
          :tags (techo-body--tags (techo-body--drawer-get drawer "TECHO_TAGS"))
          :mentions (techo-body--json-ids (techo-body--drawer-get drawer "TECHO_MENTIONS") id)
          :related (techo-body--json-ids (techo-body--drawer-get drawer "TECHO_RELATED") id)
          :blocks (techo-body--json-ids (techo-body--drawer-get drawer "TECHO_BLOCKS") id)
          :props (pcase kind
                   ("note" (let ((at (techo-body--drawer-get drawer "TECHO_AT")))
                             (cond ((or (null at) (equal at "")) nil)
                                   ((techo-body-when-form at) (list (cons 'at at)))
                                   (t (techo-body--refuse 'when-invalid at)))))
                   ("task" (let ((deadline (techo-body--when-at doc "DEADLINE"))
                                 (scheduled (techo-body--when-at doc "SCHEDULED")))
                             (append (list (cons 'status (techo-body--status
                                                          (plist-get (plist-get doc :heading) :keyword)
                                                          config)))
                                     (and deadline (list (cons 'deadline deadline)))
                                     (and scheduled (list (cons 'scheduled scheduled))))))
                   ("contact" (techo-body--contact elements))
                   (_ nil)))))

;;; Local text and its anchors

(defun techo-body--chains (lines)
  "Return, for each gap 0 to N among the N body LINES, its heading chain.
A chain is the indices of the headings enclosing the gap, outermost first."
  (let ((chains (make-vector (1+ (length lines)) nil)) (stack nil) (index 0))
    (dolist (line lines)
      (let ((level (techo-body--heading-level line)))
        (when level
          (while (and stack (>= (caar stack) level)) (pop stack))
          (push (cons level index) stack)))
      (setq index (1+ index))
      (aset chains index (reverse (mapcar #'cdr stack))))
    chains))

(defun techo-body--meta-end (lines heading)
  "Return the index of the last line of HEADING's metadata in the vector LINES.
That is its planning line, then its property drawer, as Org reads them."
  (let ((at heading) (n (length lines)))
    (when (and (< (1+ at) n)
               (techo-body--match techo-body--planning-re (techo-body--bare (aref lines (1+ at))) t))
      (setq at (1+ at)))
    (when (and (< (1+ at) n)
               (techo-body--match techo-body--properties-re (techo-body--bare (aref lines (1+ at))) t))
      (let ((end (techo-body--drawer-end (append (seq-subseq lines (1+ at)) nil))))
        (when (and end (cl-every (lambda (line) (techo-body--match techo-body--property-re
                                                                    (techo-body--bare line)))
                                 (seq-subseq lines (+ at 2) (+ at 1 end))))
          (setq at (+ at 1 end)))))
    at))

(defun techo-body--meta-of (lines)
  "Return, for each index of the vector LINES, the heading whose metadata it is.
The value is the heading's index, or nil for a line that is no metadata."
  (let ((owners (make-vector (length lines) nil)))
    (dotimes (i (length lines))
      (when (techo-body--heading-level (aref lines i))
        (cl-loop for j from i to (techo-body--meta-end lines i) do (aset owners j i))))
    owners))

(defun techo-body--runs (doc)
  "Return DOC's local-only text as a list of (TEXT . CHAIN).
Contiguous local lines make one TEXT; CHAIN is the indices, among the
body lines, of the headings enclosing it."
  (let ((chains (techo-body--chains (techo-body--body-lines (plist-get doc :elements))))
        (gap 0) current out)
    (dolist (element (plist-get doc :elements))
      (if (eq (car element) 'local)
          (setq current (concat current (cdr element)))
        (when current (push (cons current (aref chains gap)) out) (setq current nil))
        (when (eq (car element) 'body) (setq gap (1+ gap)))))
    (when current (push (cons current (aref chains gap)) out))
    (nreverse out)))

(defun techo-body--residue (doc)
  "Return what is in DOC but not in its node value: local-only text.
Each run of local text is (TEXT . HEADINGS), the body's headings that
enclose it, outermost first."
  (let ((head (plist-get doc :heading))
        (lines (vconcat (mapcar (lambda (line)
                                  (techo-body--bare (techo-body--relative line (plist-get doc :level))))
                                (techo-body--body-lines (plist-get doc :elements))))))
    (list :keyword (plist-get head :keyword) :priority (plist-get head :priority)
          :native-tags (plist-get head :tags)
          :closed (nth 3 (techo-body--planning-item (plist-get doc :planning) "CLOSED"))
          :file-head (apply #'concat (plist-get doc :head))
          :properties (cl-loop for e in (plist-get (plist-get doc :drawer) :entries)
                               unless (member (plist-get e :key) techo-body--managed-keys)
                               collect (plist-get e :line))
          :local (mapcar (lambda (run) (cons (car run) (mapcar (lambda (i) (aref lines i)) (cdr run))))
                         (techo-body--runs doc)))))

(defun techo-body-project (text &optional config)
  "Read the node TEXT, a managed file or heading subtree, into a value.
Return (:value VALUE :residue RESIDUE), or (:refused RULE :detail
DETAIL).  VALUE is a plist of :id :org-id :kind :title :body
:content-type :parent :tags :mentions :related :blocks :props.
RESIDUE is the local-only text, which no value carries.  CONFIG is
like `techo-body-default-config'."
  (catch 'techo-body-refused
    (let ((doc (techo-body--parse text config)))
      (list :value (techo-body--value doc config) :residue (techo-body--residue doc)))))

;;; Writing a value into a node's text

(defun techo-body--first-keyword (status config)
  "Return the first keyword that stands for STATUS, by CONFIG, or refuse."
  (let ((done (techo-body--conf config :done)) (wontdo (techo-body--conf config :wontdo)))
    (pcase status
      ("TODO" (or (car (techo-body--conf config :todo)) (techo-body--refuse 'no-todo-keyword)))
      ("DONE" (or (cl-find-if-not (lambda (k) (member k wontdo)) done)
                  (techo-body--refuse 'no-done-keyword)))
      (_ (or (cl-find-if (lambda (k) (member k done)) wontdo)
             (techo-body--refuse 'no-wontdo-keyword))))))

(defun techo-body--keyword-for (status keyword config)
  "Return the keyword for STATUS: KEYWORD itself when it maps to STATUS.
CONFIG gives the keywords."
  (if (equal (techo-body--status keyword config) status)
      keyword
    (techo-body--first-keyword status config)))

(defun techo-body--set-when (doc key when config)
  "Return DOC with its planning line's KEY showing the When WHEN.
WHEN nil removes it.  A moment is shown in CONFIG's zone, and kept
whole in the TECHO_KEY property."
  (cond
   ((and (equal (techo-body--when-at doc key) when)
         (or (eq (techo-body-when-form when) 'moment)
             (null (techo-body--drawer-get (plist-get doc :drawer) (concat "TECHO_" key)))))
    doc)
   ;; The planning line shows WHEN already; its moment property is stale.
   ((equal (techo-body--when-at doc key) when)
    (plist-put doc :drawer (techo-body--drawer-set (plist-get doc :drawer) (concat "TECHO_" key) nil)))
   (t
    (let* ((planning (or (plist-get doc :planning)
                         (list :indent "" :items nil :trail "" :eol "\n")))
           (item (techo-body--planning-item planning key))
           (old (and item (techo-body--timestamp-parse (nth 3 item))))
           (moment (and when (eq (techo-body-when-form when) 'moment)
                        (techo-body--moment-local when (techo-body--conf config :zone))))
           (local (if moment (car moment) when))
           (stamp (and when (techo-body--timestamp-render
                             local (or (nth 1 old) "") (or (nth 2 old) ""))))
           (items (plist-get planning :items)))
      (setq items (cond ((null when) (remq item items))
                        (item (mapcar (lambda (i) (if (eq i item) (list (car i) (cadr i) (nth 2 i) stamp) i))
                                      items))
                        (t (append items (list (list (if items " " "") key " " stamp))))))
      (when (and items (not (equal (caar items) "")))
        (setq items (cons (cons "" (cdar items)) (cdr items))))
      (thread-first doc
                    (plist-put :planning (and items (plist-put (copy-sequence planning) :items items)))
                    (plist-put :drawer (techo-body--drawer-set
                                        (plist-get doc :drawer) (concat "TECHO_" key)
                                        (and moment (concat when " " (cdr moment))))))))))

(defun techo-body--json (vector)
  "Return VECTOR as JSON text for a multibyte buffer."
  (decode-coding-string (json-serialize vector) 'utf-8))

(defun techo-body--org-lines (value level doc)
  "Return VALUE's body as lines of DOC's Org text at heading LEVEL.
An Org body's headings go LEVEL deeper; any other body goes in a source
block, escaped as Org escapes one, reusing DOC's block lines."
  (let ((type (plist-get value :content-type)) (body (plist-get value :body)))
    (if (techo-body--org-body-p type)
        (mapcar (lambda (line) (techo-body--absolute line level)) (techo-body--lines body))
      (let* ((old (techo-body--body-lines (plist-get doc :elements)))
             (reuse (and old (equal (techo-body--block-length old) (length old)))))
        (append (list (if reuse (car old)
                        (format "#+begin_src %s\n"
                                (or (cdr (assoc (downcase (techo-body--bare-type type))
                                                techo-body--source-languages))
                                    "text"))))
                (techo-body--lines (org-escape-code-in-string body))
                (list (if reuse (car (last old)) "#+end_src\n")))))))

(defun techo-body--lcs (a b)
  "Match equal elements of vectors A and B, keeping their order.
Return a vector holding, for each index of A, the index in B matched
to it, or nil.  Common ends are matched first; on a tie the matcher
skips A's element, so it prefers B's early lines for A's later ones."
  (let* ((n (length a)) (m (length b)) (map (make-vector n nil)) (pre 0) (suf 0))
    (while (and (< pre n) (< pre m) (equal (aref a pre) (aref b pre)))
      (aset map pre pre)
      (setq pre (1+ pre)))
    (while (and (< suf (- n pre)) (< suf (- m pre))
                (equal (aref a (- n suf 1)) (aref b (- m suf 1))))
      (aset map (- n suf 1) (- m suf 1))
      (setq suf (1+ suf)))
    (let* ((rows (- n pre suf)) (cols (- m pre suf))
           (table (make-vector (1+ rows) nil)))
      (dotimes (i (1+ rows)) (aset table i (make-vector (1+ cols) 0)))
      (cl-loop for i from (1- rows) downto 0 do
               (cl-loop for j from (1- cols) downto 0 do
                        (aset (aref table i) j
                              (if (equal (aref a (+ pre i)) (aref b (+ pre j)))
                                  (1+ (aref (aref table (1+ i)) (1+ j)))
                                (max (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j)))))))
      (let ((i 0) (j 0))
        (while (and (< i rows) (< j cols))
          (cond ((equal (aref a (+ pre i)) (aref b (+ pre j)))
                 (aset map (+ pre i) (+ pre j))
                 (setq i (1+ i) j (1+ j)))
                ((>= (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j))) (setq i (1+ i)))
                (t (setq j (1+ j)))))))
    map))

(defun techo-body--lcs-late (a b)
  "Match A and B as `techo-body--lcs' does, from their ends.
Where duplicate lines leave a choice, this alignment takes the other one."
  (let ((reversed (techo-body--lcs (vconcat (reverse a)) (vconcat (reverse b))))
        (n (length a)) (m (length b)))
    (vconcat (cl-loop for i below n
                      collect (let ((j (aref reversed (- n i 1)))) (and j (- m j 1)))))))

(defun techo-body--expected (run chains image)
  "Return the RUN (TEXT . GAP) as (TEXT . CHAIN) by the old CHAINS' IMAGE.
CHAIN is :lost when a heading that enclosed the run has no image."
  (let ((chain (mapcar image (aref chains (cdr run)))))
    (cons (car run) (if (memq nil chain) :lost chain))))

(defun techo-body--rebody (elements new)
  "Return (ELEMENTS . EXPECTED): ELEMENTS with their body lines replaced by NEW.
A run of local text at a heading's log position goes after that
heading's image and its new planning line and property drawer; any
other run goes right after the image of the body line it followed.  An
image is a line's match under both `techo-body--lcs' and
`techo-body--lcs-late'; with none, or two, local text refuses
`local-anchor-lost' and a title goes to the top.  EXPECTED lists each
old run as (TEXT . CHAIN), CHAIN the images of the headings that
enclosed it, or :lost."
  (let* ((old (vconcat (techo-body--body-lines elements)))
         (lines (vconcat new))
         (early (techo-body--lcs old lines)) (late (techo-body--lcs-late old lines))
         (image (lambda (i) (and (aref early i) (eql (aref early i) (aref late i)) (aref early i))))
         (owners (techo-body--meta-of old))
         (chains (techo-body--chains (append old nil)))
         (gaps (make-vector (1+ (length lines)) nil))
         (gap 0) current expected out)
    (dolist (element elements)
      (if (eq (car element) 'body)
          (setq gap (1+ gap))
        (let* ((before (and (> gap 0) (1- gap)))
               (owner (and before (aref owners before)))
               (anchor (and before (funcall image (or owner before))))
               (to (cond ((or (null before) (eq (car element) 'contact)) 0)
                         ((null anchor)
                          (if (eq (car element) 'local)
                              (techo-body--refuse 'local-anchor-lost (cdr element))
                            0))
                         ((and owner (eq (car element) 'local))
                          (1+ (techo-body--meta-end lines anchor)))
                         (t (1+ anchor)))))
          (aset gaps to (cons element (aref gaps to)))))
      (if (eq (car element) 'local)
          (setq current (cons (concat (car current) (cdr element)) gap))
        (when current
          (push (techo-body--expected current chains image) expected)
          (setq current nil))))
    (when current (push (techo-body--expected current chains image) expected))
    (dotimes (j (1+ (length lines)))
      (setq out (append (aref gaps j) out))
      (when (< j (length lines)) (push (cons 'body (aref lines j)) out)))
    (cons (nreverse out) (nreverse expected))))

(defun techo-body--check-body (lines doc config)
  "Refuse the incoming body LINES when DOC's text cannot hold them as body.
CONFIG gives the inline task level."
  (let* ((meta (techo-body--meta doc))
         (elements (techo-body--classify (concat meta (apply #'concat lines))
                                         (length (techo-body--lines meta)) (plist-get doc :level)
                                         (plist-get doc :shape) nil config)))
    (when (assq 'local elements) (techo-body--refuse 'body-local-syntax (cdr (assq 'local elements))))
    (when (assq 'title elements) (techo-body--refuse 'body-has-title (cdr (assq 'title elements))))))

(defun techo-body--fresh (value config)
  "Return the minimal text of a new node for VALUE, by CONFIG.
A new Task's heading has the first keyword that shows its status."
  (let* ((kind (plist-get value :kind)) (id (plist-get value :id))
         (org-id (or (plist-get value :org-id) id)))
    (concat (pcase kind
              ("task" (concat (make-string (techo-body--conf config :level) ?*) " "
                              (techo-body--first-keyword
                               (or (alist-get 'status (plist-get value :props)) "TODO") config)
                              " \n"))
              ("contact" (concat (make-string (techo-body--conf config :level) ?*) " \n"))
              (_ ""))
            ":PROPERTIES:\n:ID: " org-id "\n"
            (if (equal org-id id) "" (concat ":TECHO_ID: " id "\n"))
            ":TECHO_KIND: " kind "\n:END:\n")))

(defun techo-body--apply (doc value config)
  "Return DOC changed to hold the node VALUE, by CONFIG.
Its :expected holds each run of local text as `techo-body--rebody' says,
or :same when the body did not change."
  (let* ((kind (plist-get value :kind)) (level (plist-get doc :level))
         (now (techo-body--value doc config)) (drawer (plist-get doc :drawer))
         (elements (plist-get doc :elements)) (props (plist-get value :props)) (expected :same))
    (unless (and (equal (plist-get now :id) (plist-get value :id))
                 (equal (plist-get now :org-id) (or (plist-get value :org-id) (plist-get value :id)))
                 (equal (plist-get now :kind) kind))
      (techo-body--refuse 'identity-mismatch))
    ;; The title.
    (unless (equal (plist-get now :title) (plist-get value :title))
      (if (eq (plist-get doc :shape) 'heading)
          (setq doc (plist-put doc :heading (techo-body--heading-set (plist-get doc :heading) 'title
                                                                     (plist-get value :title) config)))
        (let ((line (concat "#+title:" (if (equal (plist-get value :title) "") ""
                                         (concat " " (plist-get value :title)))
                            "\n"))
              (old (cl-find 'title elements :key #'car)))
          (setq elements (if old
                             (mapcar (lambda (e)
                                       (if (eq e old)
                                           (progn (techo-body--match "\\`[ \t]*#\\+title:"
                                                                     (cdr e) t)
                                                  (cons 'title (concat (match-string 0 (cdr e))
                                                                       (substring line 8))))
                                         e))
                                     elements)
                           (cons (cons 'title line) elements))))))
    ;; A Task's keyword and planning line.
    (when (equal kind "task")
      (let* ((head (plist-get doc :heading))
             (keyword (techo-body--keyword-for (alist-get 'status props)
                                               (plist-get head :keyword) config)))
        (unless (equal keyword (plist-get head :keyword))
          (setq doc (plist-put doc :heading (techo-body--heading-set head 'keyword keyword config)))))
      (setq doc (techo-body--set-when doc "DEADLINE" (alist-get 'deadline props) config))
      (setq doc (techo-body--set-when doc "SCHEDULED" (alist-get 'scheduled props) config))
      (setq drawer (plist-get doc :drawer)))
    ;; The properties the contract owns.
    (let ((tags (plist-get value :tags)))
      (unless (or (eq tags :keep) (equal tags (plist-get now :tags)))
        (setq drawer (techo-body--drawer-set drawer "TECHO_TAGS" (techo-org-tags-encode tags)))))
    (unless (equal (plist-get value :parent) (plist-get now :parent))
      (setq drawer (techo-body--drawer-set drawer "TECHO_PARENT"
                                           (and (plist-get value :parent)
                                                (format "[[id:%s]]" (plist-get value :parent))))))
    ;; A link property is the person's list: a value that does not carry
    ;; it, or carries :keep, leaves its line as it is.
    (dolist (key '(:mentions :related :blocks))
      (unless (or (not (plist-member value key)) (eq (plist-get value key) :keep)
                  (equal (plist-get value key) (plist-get now key)))
        (setq drawer (techo-body--drawer-set
                      drawer (concat "TECHO_" (upcase (substring (symbol-name key) 1)))
                      (and (> (length (plist-get value key)) 0) (techo-body--json (plist-get value key)))))))
    (when (equal kind "note")
      (unless (equal props (plist-get now :props))
        (setq drawer (techo-body--drawer-set drawer "TECHO_AT" (alist-get 'at props)))))
    (let ((type (plist-get value :content-type)))
      (unless (or (eq type :keep) (equal type (plist-get now :content-type)))
        (setq drawer (techo-body--drawer-set drawer "TECHO_CONTENT_TYPE" type))))
    ;; A Contact's block.
    (when (and (equal kind "contact") (not (eq props :keep))
               (not (and (listp (plist-get now :props))
                         (techo-body--json-equal props (plist-get now :props)))))
      (let ((block (cons 'contact (list ":TECHO_CONTACT:\n"
                                        (concat (decode-coding-string (json-serialize props) 'utf-8) "\n")
                                        ":END:\n"))))
        (setq elements (if (assq 'contact elements)
                           (mapcar (lambda (e) (if (eq (car e) 'contact) block e)) elements)
                         (let ((top (cl-loop for e in elements while (eq (car e) 'local) collect e)))
                           (append top (list block) (nthcdr (length top) elements)))))))
    ;; The body.
    (let ((lines (techo-body--org-lines value level doc)))
      (unless (equal lines (techo-body--body-lines elements))
        (techo-body--check-body lines doc config)
        (let ((rebodied (techo-body--rebody elements lines)))
          (setq elements (car rebodied) expected (cdr rebodied)))))
    (thread-first doc (plist-put :drawer drawer) (plist-put :elements elements)
                  (plist-put :expected expected))))

(defun techo-body--same (got want)
  "Return the first field where the value GOT differs from WANT, or nil.
A field WANT leaves as :keep is not compared; props are compared as
the members the contract owns, in any order."
  (cl-loop for (key field) on want by #'cddr
           unless (or (eq field :keep)
                      (if (eq key :props)
                          (techo-body--props-equal (plist-get want :kind) field (plist-get got key))
                        (equal field (plist-get got key)))
                      (and (eq key :org-id) (null field)
                           (equal (plist-get got key) (plist-get want :id))))
           return key))

(defun techo-body-inject (text value &optional config)
  "Write the node VALUE into TEXT, the node's current Org text.
TEXT nil makes a new node.  Return (:text NEW), or (:refused RULE
:detail DETAIL).  Local-only text in TEXT stays where it is: each run
keeps the heading chain it had, or the write is refused.  NEW ends in a
newline.  CONFIG is like `techo-body-default-config'."
  (catch 'techo-body-refused
    (cond ((string-search "\n" (plist-get value :title))
           (techo-body--refuse 'unrepresentable :title))
          ((or (string-search "\0" (plist-get value :title)) (string-search "\0" (plist-get value :body)))
           (techo-body--refuse 'unrepresentable :nul)))
    (let* ((want (techo-body-normal value))
           (doc (techo-body--parse (or text (techo-body--fresh want config)) config))
           (changed (techo-body--apply doc want config))
           (new (techo-body--render changed))
           (after (catch 'techo-body-refused
                    (let ((written (techo-body--parse new config)))
                      (list :doc written :value (techo-body--value written config))))))
      (cond ((plist-get after :refused)
             (techo-body--refuse 'unrepresentable (plist-get after :refused)))
            ((techo-body--same (plist-get after :value) want)
             (techo-body--refuse 'unrepresentable
                                 (techo-body--same (plist-get after :value) want)))
            ((not (or (eq (plist-get changed :expected) :same)
                      (equal (techo-body--runs (plist-get after :doc)) (plist-get changed :expected))))
             (techo-body--refuse 'local-anchor-lost))
            (t (list :text (techo-body--normal-body new)))))))

;;; Shared files

(defun techo-body--heading-id (lines)
  "Return the node ID of the managed heading starting LINES, or nil.
Its property drawer counts only when Org reads it as one."
  (let ((rest (cdr lines)))
    (when (and rest (techo-body--match techo-body--planning-re (techo-body--bare (car rest)) t))
      (setq rest (cdr rest)))
    (when (and rest (techo-body--match techo-body--properties-re (techo-body--bare (car rest)) t))
      (let ((end (techo-body--drawer-end rest)) keys)
        (when (and end (cl-every (lambda (line) (techo-body--match techo-body--property-re
                                                                    (techo-body--bare line)))
                                 (seq-subseq rest 1 end)))
          (dolist (line (seq-subseq rest 1 end))
            (techo-body--match techo-body--property-re (techo-body--bare line))
            (push (cons (upcase (match-string 2 (techo-body--bare line)))
                        (or (match-string 4 (techo-body--bare line)) ""))
                  keys))
          (and (assoc "TECHO_KIND" keys)
               (or (cdr (assoc "TECHO_ID" keys)) (cdr (assoc "ID" keys)))))))))

(defun techo-body-file-nodes (text)
  "List the managed headings in the shared file TEXT, in order.
Each is (:id ID :level LEVEL :start START :end END), START and END
being the character offsets of its subtree in TEXT."
  (let ((pos 0) (rest (techo-body--lines text)) heads)
    (while rest
      (let ((level (techo-body--heading-level (car rest))))
        (when level (push (list level pos rest) heads)))
      (setq pos (+ pos (length (car rest))) rest (cdr rest)))
    (setq heads (nreverse heads))
    (cl-loop for tail on heads
             for (level start rest) = (car tail)
             for id = (techo-body--heading-id rest)
             when id
             collect (list :id id :level level :start start
                           :end (or (cl-loop for (other at) in (cdr tail)
                                             when (<= other level) return at)
                                    (length text))))))

;;; Links in a body

(defun techo-body-links (value)
  "Return the targets of the `id:' links in VALUE's body, in order.
They are backlinks only: a link in a body makes no link on the server.
Only an Org body has links.  Org's own parser finds them with the body
under a heading and its drawer, as it is in a node: a link in a source
block or a comment is none, and one in a drawer the body starts with is
one."
  (when (techo-body--org-body-p (plist-get value :content-type))
    (with-temp-buffer
      (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
      (insert "* Node\n:PROPERTIES:\n:END:\n" (plist-get value :body))
      (let (targets)
        (org-element-map (org-element-parse-buffer) 'link
          (lambda (link)
            (when (equal (org-element-property :type link) "id")
              (push (org-element-property :path link) targets))))
        (delete-dups (nreverse targets))))))

;;; The steps a save asks for

(defun techo-body--set-difference (a b)
  "Return the members of vector A not in vector B, in A's order, each once."
  (delete-dups (cl-loop for x across a unless (seq-contains-p b x) collect x)))

(defun techo-body--agreed-type (base)
  "Return the content type BASE agreed: Org for no base, or one not known."
  (let ((type (and base (plist-get base :content-type))))
    (if (or (null type) (eq type :keep)) "text/org" type)))

(defun techo-body--local-body (local base)
  "Return LOCAL's body as it is under BASE's agreed content type.
When LOCAL's content type is :keep and the agreed one is not Org, it is
the source block's body, or nil when the text holds no one block."
  (if (and (eq (plist-get local :content-type) :keep)
           (not (techo-body-org-type-p (techo-body--agreed-type base))))
      (let ((body (catch 'techo-body-refused
                    (techo-body--source-block (techo-body--lines (plist-get local :body))))))
        (and (stringp body) (techo-body--normal-body body)))
    (techo-body--normal-body (plist-get local :body))))

(defun techo-body--content-changed-p (base local)
  "Return non-nil when LOCAL's content differs from BASE's.
The body counts only for an Org body; props count as the members the
contract owns, but a Task's status, which a command changes."
  (let ((owned (lambda (v) (assq-delete-all 'status (copy-alist (plist-get v :props))))))
    (or (not (equal (techo-body--normal-title (plist-get local :title))
                    (techo-body--normal-title (plist-get base :title))))
        (and (techo-body-org-type-p (techo-body--agreed-type base))
             (not (equal (techo-body--normal-body (plist-get local :body))
                         (techo-body--normal-body (plist-get base :body)))))
        (not (or (eq (plist-get local :tags) :keep)
                 (equal (plist-get local :tags) (plist-get base :tags))))
        (not (or (eq (plist-get local :props) :keep)
                 (techo-body--props-equal (plist-get local :kind)
                                          (funcall owned local) (funcall owned base)))))))

(defun techo-body-steps (base local)
  "Return the queue entries that a save from BASE to LOCAL asks for.
BASE is the agreed node value, nil for a node never sent, but for its
:mentions, :related and :blocks: those are the sets of the last save
whose steps were taken, never the server's (a save refused locally
does not become the base).  LOCAL is the projection of the saved text.
Entries are, in order: (create), (replace), (move PARENT), a Task
command (done), (wontdo) or (reopen), then (link TYPE ID) and (unlink
TYPE ID) for each member added to or removed from the mentions,
related and blocks properties, once each.  A body's `id:' links make
no step.  A local refusal blocks the node and asks
for nothing else: (refused identity-changed) for an edited ID or kind,
\(refused content-type-changed), or (refused read-only-body) for an
edited body that is not Org.  Which types are Org is the guide's
reading rule (`techo-body-org-type-p'); an edited type is any other
string than the agreed one."
  (let* ((agreed (techo-body--agreed-type base))
         (type (if (eq (plist-get local :content-type) :keep) agreed (plist-get local :content-type)))
         (org (techo-body-org-type-p type))
         (status (lambda (v) (and (equal (plist-get v :kind) "task")
                                  (alist-get 'status (plist-get v :props)))))
         steps)
    (cond ((and base (not (and (equal (plist-get local :id) (plist-get base :id))
                               (equal (plist-get local :org-id) (plist-get base :org-id))
                               (equal (plist-get local :kind) (plist-get base :kind)))))
           (push '(refused identity-changed) steps))
          ;; Its type edited, or a new node's not Org: it would be converted.
          ((if base (not (equal type agreed)) (not org)) (push '(refused content-type-changed) steps))
          ((null base) (push '(create) steps))
          ((and (not org)
                (not (equal (techo-body--local-body local base)
                            (techo-body--normal-body (plist-get base :body)))))
           (push '(refused read-only-body) steps))
          ((techo-body--content-changed-p base local) (push '(replace) steps)))
    (unless (eq (caar steps) 'refused)
      (when (and base (not (equal (plist-get local :parent) (plist-get base :parent))))
        (push (list 'move (plist-get local :parent)) steps))
      (when (and base (funcall status local) (not (equal (funcall status local) (funcall status base))))
        (push (list (pcase (funcall status local) ("DONE" 'done) ("WONTDO" 'wontdo) (_ 'reopen))) steps))
      (dolist (kind '(mentions related blocks))
        (let ((key (intern (format ":%s" kind))))
          (dolist (id (techo-body--set-difference (plist-get local key) (if base (plist-get base key) [])))
            (push (list 'link kind id) steps))
          (when base
            (dolist (id (techo-body--set-difference (plist-get base key) (plist-get local key)))
              (push (list 'unlink kind id) steps))))))
    (nreverse steps)))

;;; The three-way merge

(defun techo-body-merge (base local remote)
  "Merge LOCAL and REMOTE, two edits of the body BASE, line by line.
Return (:merged TEXT :hunks HUNKS) when no two changes overlap; HUNKS
lists each change taken as (SIDE START END), SIDE being local, remote
or both and START and END the BASE lines it replaced.  Return
\(:conflict HUNKS) otherwise, each hunk (conflict START END).  Two
changes overlap unless a BASE line that neither side changed lies
between them."
  (let* ((o (vconcat (techo-body--lines (techo-body--normal-body base))))
         (a (vconcat (techo-body--lines (techo-body--normal-body local))))
         (b (vconcat (techo-body--lines (techo-body--normal-body remote))))
         (ma (techo-body--lcs o a)) (mb (techo-body--lcs o b))
         (n (length o)) (i 0) (ia 0) (ib 0) (done nil) out hunks conflicts)
    (while (not done)
      (let ((k (cl-loop for k from i below n when (and (aref ma k) (aref mb k)) return k)))
        (if (and k (= k i) (= (aref ma k) ia) (= (aref mb k) ib))
            (progn (push (aref o k) out)
                   (setq i (1+ i) ia (1+ ia) ib (1+ ib)))
          (let* ((oe (or k n)) (ae (if k (aref ma k) (length a))) (be (if k (aref mb k) (length b)))
                 (op (append (seq-subseq o i oe) nil))
                 (ap (append (seq-subseq a ia ae) nil))
                 (bp (append (seq-subseq b ib be) nil)))
            (cond ((equal ap op)
                   (setq out (append (reverse bp) out))
                   (unless (equal bp op) (push (list 'remote i oe) hunks)))
                  ((equal bp op)
                   (setq out (append (reverse ap) out))
                   (push (list 'local i oe) hunks))
                  ((equal ap bp)
                   (setq out (append (reverse ap) out))
                   (push (list 'both i oe) hunks))
                  (t (push (list 'conflict i oe) conflicts)))
            (setq i oe ia ae ib be done (null k))))))
    (if conflicts
        (list :conflict (nreverse conflicts))
      (list :merged (apply #'concat (nreverse out)) :hunks (nreverse hunks)))))

;;; A Contact's props, against today's guide

(defconst techo-body--contact-members
  '((kind) (name) (organizations . map) (titles . map) (emails . map) (phones . map)
    (addresses . map) (anniversaries . map) (links . map) (onlineServices . map) (speakToAs))
  "The Contact members the guide lists; a map member holds entries by ID.")

(defconst techo-body--contact-required
  '((titles name) (emails address) (phones number) (anniversaries kind date) (links uri))
  "The member each entry of a map must hold, by the guide.")

(defconst techo-body--control-re (concat "[\0-\37\177" (string #x2028 #x2029) "]")
  "A control character, or a line or paragraph separator.")

(defconst techo-body--control-but-newline-re (concat "[\0-\t\v-\37\177" (string #x2028 #x2029) "]")
  "A control character but a newline, or a line or paragraph separator.")

(defun techo-body--json-problem (value key)
  "Return what the guide refuses in the JSON VALUE under KEY, or nil.
Nothing may be empty, and no string may hold a control character or a
line or paragraph separator, but a newline in an address's `full'."
  (cond ((stringp value)
         (cond ((techo-body--match "\\`[ \t\n]*\\'" value) 'empty)
               ((techo-body--match (if (eq key 'full) techo-body--control-but-newline-re
                                     techo-body--control-re)
                                   value)
                'control)))
        ((vectorp value)
         (if (= (length value) 0) 'empty
           (cl-loop for x across value thereis (techo-body--json-problem x key))))
        ((null value) 'empty)
        ((consp value)
         (cl-loop for (k . v) in value thereis (techo-body--json-problem v k)))))

(defun techo-body-contact-problems (props base)
  "List what today's guide refuses in the Contact PROPS, as (MEMBER WHY).
Only members whose value differs from the agreed BASE are checked: what
the server sent, it took."
  (let (problems)
    (pcase-dolist (`(,key . ,value) props)
      (unless (equal value (alist-get key base))
        (let ((spec (assq key techo-body--contact-members))
              (problem (techo-body--json-problem value key)))
          (cond ((null spec) (push (list key 'unknown-member) problems))
                (problem (push (list key problem) problems))
                ((eq (cdr spec) 'map)
                 (pcase-dolist (`(,entry . ,fields) value)
                   (unless (techo-body--match "\\`[A-Za-z0-9_-]\\{1,255\\}\\'" (symbol-name entry))
                     (push (list key 'entry-id) problems))
                   (dolist (needed (cdr (assq key techo-body--contact-required)))
                     (unless (assq needed fields) (push (list key 'missing) problems)))
                   (let ((pref (alist-get 'pref fields)))
                     (when (and pref (not (and (integerp pref) (<= 1 pref 100))))
                       (push (list key 'pref) problems)))))))))
    (nreverse problems)))

;;; Local pre-checks

(defun techo-body-precheck (value)
  "List what the server is known to refuse in the node VALUE.
These are note-upload.md's local pre-checks that a value can show."
  (let ((title (plist-get value :title)) (body (plist-get value :body)))
    (delq nil (list (unless (techo-body-v7-p (plist-get value :id)) 'id-not-v7)
                    (when (or (string-search "\0" title) (string-search "\0" body)) 'nul)
                    (when (> (length title) 1000) 'title-too-long)
                    (when (> (string-bytes (encode-coding-string body 'utf-8)) 1048576)
                      'body-too-large)))))

;;; Bytes

(defun techo-body-decode (bytes)
  "Decode BYTES, a managed file read as a unibyte string, into its text.
Return (:text TEXT), or (:refused file-encoding :detail WHY) when Emacs
would not read the file as UTF-8 text with Unix line ends."
  (let ((text (decode-coding-string bytes 'utf-8-unix t)))
    (cond ((string-prefix-p (string #xfeff) text) (list :refused 'file-encoding :detail 'bom))
          ((cl-some (lambda (c) (>= c #x3fff80)) text)
           (list :refused 'file-encoding :detail 'not-utf-8))
          ((string-search "\0" text) (list :refused 'file-encoding :detail 'nul))
          ((and (string-search "\n" text)
                (not (techo-body--match "\\(?:\\`\\|[^\r]\\)\n" text)))
           (list :refused 'file-encoding :detail 'crlf))
          ((and (not (string-search "\n" text)) (string-search "\r" text))
           (list :refused 'file-encoding :detail 'cr))
          (t (list :text text)))))

(defun techo-body-encode (text)
  "Return TEXT as a managed file's bytes: UTF-8, Unix line ends, a final newline."
  (encode-coding-string (techo-body--normal-body text) 'utf-8-unix t))

(provide 'techo-body-contract)
;;; body-contract.el ends here
