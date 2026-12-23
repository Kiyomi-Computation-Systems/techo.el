"""Mutants of the Org contract prototype, each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('body-contract.el', 'check-body-contract.el', 'org-tags.el')
F = 'body-contract.el'

# Logic mutants of body-contract.el, by the rule each breaks. Written with
# the contract open, by the author of the specifications; none names a
# test it expects to fail. The BLIND rows are the twelve a reviewer wrote
# without reading the tests (2026-12-01), adapted where this round rewrote
# the code they mutated.
MUTANTS = (
    ('file-head-counted-after-it-is-reversed', ':level 0 :head (reverse head)', ':level 0 :head (nreverse head)'),
    # What Org's parser reads: local text, titles, the Contact block.
    ('star-alone-is-a-heading', r'techo-body--heading-start-re "\\`\\*+ "', r'techo-body--heading-start-re "\\`\\*+"'),
    ('planning-case-sensitive', '(techo-body--bare (car rest)) t))\n      (setq planning',
     '(techo-body--bare (car rest)) nil))\n      (setq planning'),
    ('clocks-not-local', "(when (or (eq (org-element-type element) 'clock) (equal (name element) \"LOGBOOK\"))",
     '(when (equal (name element) "LOGBOOK")'),
    ('logbooks-not-local', "(when (or (eq (org-element-type element) 'clock) (equal (name element) \"LOGBOOK\"))",
     "(when (eq (org-element-type element) 'clock)"),
    ('drawer-name-case-sensitive', '(name (element) (upcase (or (org-element-property :drawer-name element) "")))',
     '(name (element) (or (org-element-property :drawer-name element) ""))'),
    ('element-takes-its-blank-lines', r'(skip-chars-backward " \t\n")', r'(skip-chars-backward "")'),
    ('notes-never-local', "(mark item 'local)", 'nil'),
    ('note-is-its-first-line', "(mark item 'local)", "(aset roles (line (org-element-property :begin item)) 'local)"),
    ('log-position-outlives-prose', '(_ (setq open nil))', '(_ nil)'),
    ('notes-after-a-non-note-item', "(mark item 'local)\n                         (setq open nil))))",
     "(mark item 'local)\n                         nil)))"),
    ('log-position-outlives-a-drawer', '                                   (t (setq open nil))))',
     '                                   (t nil)))'),
    ('log-position-never-closes', '(dolist (child children)\n                (when open', '(dolist (child children)\n                (when t'),
    ('nested-managed-allowed', "(techo-body--refuse 'nested-managed", "(ignore 'nested-managed"),
    ('own-heading-read-as-nested', "(own (and (eq shape 'heading) (= (line (org-element-property :begin headline)) 0)))",
     '(own nil)'),
    ('titles-not-read', '(when (equal (org-element-property :key element) "TITLE") (mark element \'title))', 'nil'),
    ('contact-lines-not-joined', "(if (and (eq role 'contact) (eq (car-safe (car out)) 'contact))", '(if nil'),
    ('state-note-needs-a-keyword', r'State +\\(?:\"[^\"\n]*\" +\\)?from ', r'State \"'),
    # BLIND B9: the other default note headings are notes.
    ('B9-only-state-note-and-closing-headings-are-notes',
     '"\\\\|Rescheduled from \\"\\\\|Not scheduled, was \\"\\\\|New deadline from \\""\n'
     '          "\\\\|Removed deadline, was \\"\\\\|Refiled on \\\\[\\\\)")',
     '"\\\\)")'),
    ('own-level-heading-allowed', "((<= stars level) (techo-body--refuse 'not-a-subtree",
     "((< stars level) (techo-body--refuse 'not-a-subtree"),
    ('inline-task-level-allowed', "((>= stars inline) (techo-body--refuse 'heading-too-deep",
     "((> stars inline) (techo-body--refuse 'heading-too-deep"),
    ('drawer-end-case-sensitive', 'when (techo-body--match techo-body--end-re (techo-body--bare line) t) return index',
     'when (techo-body--match techo-body--end-re (techo-body--bare line) nil) return index'),
    ('blank-line-before-file-drawer', r'(defconst techo-body--comment-re "\\`[ \t]*#\\(?: .*\\)?\\' + "'\"",
     r'(defconst techo-body--comment-re "\\`[ \t]*\\(?:#\\(?: .*\\)?\\)?\\' + "'\""),
    ('drawer-takes-any-line',
     "(unless (techo-body--match techo-body--property-re bare)\n          (techo-body--refuse 'drawer-invalid bare))",
     '(unless (techo-body--match techo-body--property-re bare)\n'
     '          (techo-body--match techo-body--property-re (setq bare ":LINE: x")))'),
    ('managed-key-twice-allowed', "(cl-find base entries :key (lambda (e) (plist-get e :key)) :test #'equal)", 'nil'),
    ('continued-key-allowed', '(or (string-suffix-p "+" key)', '(or nil'),
    ('property-key-case-sensitive', '(push (list :line line :key (upcase key)', '(push (list :line line :key key'),
    ('done-keywords-not-parsed', '(regexp-opt (append (techo-body--conf config :todo) (techo-body--conf config :done)))',
     '(regexp-opt (techo-body--conf config :todo))'),
    ('native-tags-in-title', r'"\\(?:[ \t]+\\(:[[:alnum:]_@#%:]+:\\)\\)?[ \t]*\\' + "'\"))", r'"\\(\\)?[ \t]*\\' + "'\"))"),
    # BLIND B10.
    ('B10-tab-before-native-tags-not-tags', r'\\(?:[ \t]+\\(:[[:alnum:]_@#%:]+:\\)\\)', r'\\(?: +\\(:[[:alnum:]_@#%:]+:\\)\\)'),
    ('kind-anywhere',
     '((not (member kind (if (eq shape \'file) \'("note" "project" "journal") \'("task" "contact"))))', '(nil'),
    ('planning-on-contact-allowed', '(when (and planning (not (equal kind "task")))', '(when nil'),
    ('title-in-task-body-allowed',
     "(when (and titles (eq (plist-get doc :shape) 'heading)) (techo-body--refuse 'body-has-title))", 'nil'),
    ('title-twice-allowed', "(when (cdr titles) (techo-body--refuse 'title-twice))", 'nil'),
    # Identity.
    ('techo-id-ignored', '(id (or techo-id org-id))', '(id org-id)'),
    ('org-id-is-node-id', ':id id :org-id org-id :kind kind', ':id id :org-id id :kind kind'),
    ('v7-any-version', r'-7[0-9a-f]\\{3\\}-[89ab]', r'-[0-9a-f]\\{4\\}-[89ab]'),
    ('v7-any-variant', r'-7[0-9a-f]\\{3\\}-[89ab][0-9a-f]', r'-7[0-9a-f]\\{3\\}-[0-9a-f][0-9a-f]'),
    ('v7-any-case', '(and (stringp id) (techo-body--match techo-body--v7-re id) t)',
     '(and (stringp id) (techo-body--match techo-body--v7-re id t) t)'),
    ('v7-unchecked', "(unless (techo-body-v7-p id) (techo-body--refuse 'id-not-v7 id))", 'nil'),
    ('fresh-node-loses-techo-id', '(if (equal org-id id) "" (concat ":TECHO_ID: " id "\\n"))', '""'),
    ('identity-unchecked', '(unless (and (equal (plist-get now :id) (plist-get value :id))', '(unless (and t'),
    ('identity-edit-not-refused', "(push '(refused identity-changed) steps)", 'nil'),
    # Values and normal forms.
    ('title-not-trimmed', r'(string-trim title "[ \t]+" "[ \t]+")', 'title'),
    ('title-keyword-keeps-cr', r'"[ \t\r]+" "[ \t\r]+"', r'"[ \t]+" "[ \t]+"'),
    ('body-final-newline-not-added',
     '(if (or (equal body "") (string-suffix-p "\\n" body)) body (concat body "\\n"))', 'body'),
    ('heading-levels-absolute', '(lines (mapcar (lambda (line) (techo-body--relative line (plist-get doc :level)))',
     '(lines (mapcar (lambda (line) (techo-body--relative line 0))'),
    ('missing-tags-mean-none', '((null value) :keep)', '((null value) [])'),
    ('empty-tags-invalid', '((equal value "") [])', "((equal value \"\") (techo-body--refuse 'tags-invalid value))"),
    ('bad-tags-mean-none', "(techo-body--refuse 'tags-invalid value))))))", '[])))))'),
    ('link-ids-any-string', "(cl-every #'techo-body-v7-p ids)", "(cl-every #'stringp ids)"),
    ('self-link-allowed', '(not (seq-contains-p ids self))', 't'),
    ('parent-is-the-whole-link', '(match-string 1 value))\n                    (t value)))', 'value)\n                    (t value)))'),
    ('parent-any-token', '((techo-body-v7-p raw) raw)', '(raw raw)'),
    ('parent-index-ignored', '((techo-body-v7-p mapped) mapped)', '(nil mapped)'),
    ('parent-index-unchecked', '((techo-body-v7-p mapped) mapped)', '(mapped mapped)'),
    ('content-type-needs-no-slash', '(string-search "/" value)) value)', 't) value)'),
    ('content-type-256', r'"\\`[ -~]\\{1,255\\}\\' + "'\"", r'"\\`[ -~]\\{1,256\\}\\' + "'\""),
    ('missing-content-type-is-org', '((or (null value) (equal value "")) :keep)', '((or (null value) (equal value "")) "text/org")'),
    ('unknown-agreed-type-not-org', '(if (or (null type) (eq type :keep)) "text/org" type)', '(if (null type) "text/org" type)'),
    ('kept-type-reads-the-block-as-org',
     '(if (and (eq (plist-get local :content-type) :keep)\n           (not (techo-body-org-type-p (techo-body--agreed-type base))))',
     '(if nil'),
    ('content-type-change-sent',
     "((if base (not (equal type agreed)) (not org)) (push '(refused content-type-changed) steps))",
     '((if base (not (equal type agreed)) (not org)) nil)'),
    # M3d1: which types are Org is the guide's reading rule, not the string text/org.
    ('org-type-compared-exactly',
     '(and (stringp type) (string-equal-ignore-case (techo-body--bare-type type) "text/org")))',
     '(equal type "text/org"))'),
    ('wontdo-keywords-mean-done', '((member keyword (techo-body--conf config :wontdo)) "WONTDO")', '(nil "WONTDO")'),
    ('unknown-keyword-means-done', '((not (member keyword (techo-body--conf config :done))) "TODO")', '((null keyword) "TODO")'),
    ('at-not-validated', "((techo-body-when-form at) (list (cons 'at at)))", "(t (list (cons 'at at)))"),
    ('contact-absent-means-empty', '(if (not block)\n        :keep', '(if (not block)\n        nil'),
    ('contact-not-an-object-accepted', "(if (listp props) props (techo-body--refuse 'contact-invalid))", 'props'),
    ('contact-props-as-hash-table', ":object-type 'alist :null-object :null", ":object-type 'hash-table :null-object :null"),
    ('foreign-body-loose', '(if (and lines (eql (techo-body--block-length lines) (length lines)))',
     '(if (and lines (techo-body--block-length lines))'),
    ('foreign-body-not-unescaped', "(org-unescape-code-in-string (apply #'concat (butlast (cdr lines))))",
     "(apply #'concat (butlast (cdr lines)))"),
    ('props-compared-in-order', '(equal (techo-body--owned kind a) (techo-body--owned kind b))))', '(equal a b)))'),
    ('unknown-props-kept',
     '(plist-put copy :props (techo-body--owned (plist-get value :kind) (plist-get value :props))))',
     '(plist-put copy :props (plist-get value :props)))'),
    ('json-members-in-order', "((and (listp a) (listp b) (cl-every #'consp a) (cl-every #'consp b))", '((and nil a)'),
    # Dates.
    ('moment-property-ignored', '(or (and moment\n', '(or (and nil\n'),
    ('moment-trusted-unchecked',
     '(and (equal (car (techo-body--moment-local (car stored) (cdr stored))) (car parsed))\n                      (car stored))',
     '(car stored)'),
    ('impossible-dates-read', '(when (and (techo-body--real-date-p year month day)', '(when (and t'),
    ('month-has-31-days', '(<= 1 day (date-days-in-month year month))', '(<= 1 day 31)'),
    ('hour-24-read', '(and (<= (string-to-number hour) 23) (<= (string-to-number minute) 59))))\n        (list',
     '(and (<= (string-to-number hour) 24) (<= (string-to-number minute) 59))))\n        (list'),
    ('second-60-read', '(or (null second) (<= (string-to-number second) 59))', '(or (null second) (<= (string-to-number second) 60))'),
    ('hour-not-padded', '(format "%04d-%02d-%02dT%02d:%s" year month day (string-to-number hour) minute)',
     '(format "%04d-%02d-%02dT%s:%s" year month day hour minute)'),
    ('day-names-shifted', '["Sun" "Mon" "Tue" "Wed" "Thu" "Fri" "Sat"]', '["Mon" "Tue" "Wed" "Thu" "Fri" "Sat" "Sun"]'),
    ('planning-junk-ignored', "(techo-body--refuse 'planning-unreadable bare))))\n    (list :indent",
     "(setq trail (substring bare pos)))))\n    (list :indent"),
    # BLIND B8, adapted: the key's case and a key given twice are separate checks now.
    ('B8-planning-key-any-case', "(when (or (not (equal key (upcase key))) (assoc key (mapcar #'cdr items)))",
     "(when (assoc key (mapcar #'cdr items))"),
    ('planning-key-twice-allowed', "(when (or (not (equal key (upcase key))) (assoc key (mapcar #'cdr items)))",
     '(when (not (equal key (upcase key)))'),
    # BLIND B3, B4.
    ('B3-offset-minutes-dropped', '(/ (abs seconds) 3600) (/ (% (abs seconds) 3600) 60)))', '(/ (abs seconds) 3600) 0))'),
    ('B4-moment-offset-sign-ignored', '(* (if (equal (nth 1 parts) "-") -1 1)', '(* 1'),
    # Writing a value back.
    ('incoming-headings-not-demoted', '(mapcar (lambda (line) (techo-body--absolute line level)) (techo-body--lines body))',
     '(techo-body--lines body)'),
    ('keyword-always-replaced', '(if (equal (techo-body--status keyword config) status)\n      keyword', '(if nil\n      keyword'),
    ('wontdo-shown-as-first-done', '(_ (or (cl-find-if (lambda (k) (member k done)) wontdo)', '(_ (or (car done)'),
    ('done-shown-as-first-done', '(or (cl-find-if-not (lambda (k) (member k wontdo)) done)', '(or (car done)'),
    ('new-task-has-no-keyword',
     "(techo-body--first-keyword\n                               (or (alist-get 'status (plist-get value :props)) \"TODO\") config)",
     '""'),
    ('repeater-dropped', '(or (nth 2 old) "")))', '""))'),
    ('range-end-on-a-date', '(if (> (length when) 10) (concat " " (substring when 11 16) end) "")',
     '(concat (if (> (length when) 10) (concat " " (substring when 11 16)) "") end)'),
    ('moment-not-kept', '(and moment (concat when " " (cdr moment)))', 'nil'),
    ('moment-shown-in-utc', '(techo-body--moment-local when (techo-body--conf config :zone))', '(techo-body--moment-local when t)'),
    ('stale-moment-kept',
     '(plist-put doc :drawer (techo-body--drawer-set (plist-get doc :drawer) (concat "TECHO_" key) nil)))', 'doc)'),
    ('planning-separator-kept', '(when (and items (not (equal (caar items) "")))', '(when nil'),
    ('empty-planning-line-kept', '(plist-put :planning (and items (plist-put', '(plist-put :planning (progn items (plist-put'),
    ('planning-trail-dropped', '(plist-get planning :trail) (plist-get planning :eol)))', '(plist-get planning :eol)))'),
    ('tags-line-always-rewritten', '(unless (or (eq tags :keep) (equal tags (plist-get now :tags)))', '(unless (eq tags :keep)'),
    ('parent-line-always-rewritten', '(unless (equal (plist-get value :parent) (plist-get now :parent))', '(unless nil'),
    # M3d0: a link property is the person's list; a value that does not carry it never writes it.
    ('link-property-written-from-a-value-without-it',
     '(unless (or (not (plist-member value key)) (eq (plist-get value key) :keep)\n'
     '                  (equal (plist-get value key) (plist-get now key)))',
     '(unless (equal (plist-get value key) (plist-get now key))'),
    ('empty-link-set-written', '(and (> (length (plist-get value key)) 0) (techo-body--json (plist-get value key)))',
     '(techo-body--json (plist-get value key))'),
    ('content-type-not-restored', '(unless (or (eq type :keep) (equal type (plist-get now :content-type)))', '(unless t'),
    ('contact-block-before-notes', '(append top (list block) (nthcdr (length top) elements))', '(cons block elements)'),
    ('contact-block-rewritten-for-order',
     '(not (and (listp (plist-get now :props))\n                         (techo-body--json-equal props (plist-get now :props)))))',
     '(not (equal props (plist-get now :props))))'),
    ('new-property-unindented', r'(list (funcall fresh (progn (techo-body--match "\\`[ \t]*"',
     r'(list (funcall fresh (progn (techo-body--match "\\`"'),
    ('title-keyword-respelled', "(cons 'title (concat (match-string 0 (cdr e))", "(cons 'title (concat \"#+title:\""),
    ('new-title-goes-last', "(cons (cons 'title line) elements)", "(append elements (list (cons 'title line)))"),
    ('heading-title-drops-tags', "(if (or (eq field 'keyword) (match-beginning 5))", "(if (eq field 'keyword)"),
    ('incoming-body-unchecked', '(techo-body--check-body lines doc config)', 'nil'),
    ('local-syntax-in-body-allowed', "(when (assq 'local elements) (techo-body--refuse 'body-local-syntax",
     "(when nil (techo-body--refuse 'body-local-syntax"),
    ('title-newline-not-refused', '((string-search "\\n" (plist-get value :title))', '(nil'),
    ('nul-written', '((or (string-search "\\0" (plist-get value :title)) (string-search "\\0" (plist-get value :body)))', '(nil'),
    ('self-check-skipped', '((techo-body--same (plist-get after :value) want)', '(nil'),
    # Local text keeps its heading.
    ('lost-anchor-goes-to-top', "(techo-body--refuse 'local-anchor-lost (cdr element))", '0'),
    ('local-text-before-its-anchor', '(t (1+ anchor)))))', '(t anchor))))'),
    ('one-alignment-only', '(and (aref early i) (eql (aref early i) (aref late i)) (aref early i))', '(aref early i)'),
    ('log-run-after-the-heading-line', "((and owner (eq (car element) 'local))", "((and nil (eq (car element) 'local))"),
    ('meta-takes-no-planning-line', '(setq at (1+ at)))', 'nil)'),
    ('meta-takes-no-drawer', '(setq at (+ at 1 end)))))', 'nil)))'),
    ('chain-check-skipped', '((not (or (eq (plist-get changed :expected) :same)', '((not (or t'),
    ('lost-chain-accepted', '(if (memq nil chain) :lost chain)', '(delq nil chain)'),
    ('sibling-headings-nest', '(while (and stack (>= (caar stack) level)) (pop stack))',
     '(while (and stack (> (caar stack) level)) (pop stack))'),
    # The matcher and the merge.
    ('lcs-shorter-branch', '((>= (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j))) (setq i (1+ i)))',
     '((< (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j))) (setq i (1+ i)))'),
    ('B1-lcs-tie-prefers-new-side', '((>= (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j))) (setq i (1+ i)))',
     '((> (aref (aref table (1+ i)) j) (aref (aref table i) (1+ j))) (setq i (1+ i)))'),
    ('lcs-matches-uncounted', '(1+ (aref (aref table (1+ i)) (1+ j)))', '(aref (aref table (1+ i)) (1+ j))'),
    ('merge-local-wins-overlap', "(t (push (list 'conflict i oe) conflicts))",
     "(t (setq out (append (reverse ap) out)) (push (list 'local i oe) hunks))"),
    ('merge-same-change-conflicts', '((equal ap bp)', '(nil'),
    ('merge-takes-local-for-remote', '(setq out (append (reverse bp) out))', '(setq out (append (reverse ap) out))'),
    ('merge-stable-on-one-side', 'when (and (aref ma k) (aref mb k)) return k', 'when (aref ma k) return k'),
    ('merge-remote-hunk-unrecorded', "(unless (equal bp op) (push (list 'remote i oe) hunks))", 'nil'),
    ('B2-merge-drops-remote-insertion-before-stable-line', '(if (and k (= k i) (= (aref ma k) ia) (= (aref mb k) ib))',
     '(if (and k (= k i) (= (aref ma k) ia))'),
    # The steps a save asks for.
    ('wontdo-sent-as-reopen', '("WONTDO" \'wontdo)', '("WONTDO" \'reopen)'),
    ('status-sent-as-content', "(let ((owned (lambda (v) (assq-delete-all 'status (copy-alist (plist-get v :props))))))",
     "(let ((owned (lambda (v) (copy-alist (plist-get v :props)))))"),
    ('move-not-sent', "(push (list 'move (plist-get local :parent)) steps)", 'nil'),
    ('unlink-not-sent', "(push (list 'unlink kind id) steps)", 'nil'),
    ('read-only-body-sent', "(push '(refused read-only-body) steps))", "(push '(replace) steps))"),
    ('kept-tags-sent', '(not (or (eq (plist-get local :tags) :keep)', '(not (or nil'),
    ('removed-mentions-ignored',
     '(dolist (id (techo-body--set-difference (plist-get base key) (plist-get local key)))',
     "(dolist (id (and (not (eq kind 'mentions))\n"
     '                             (techo-body--set-difference (plist-get base key) (plist-get local key))))'),
    # M3d0: a body's `id:` links make no link (the guide, "A link written in a body").
    ('body-links-make-mentions', "      (dolist (kind '(mentions related blocks))",
     "      (let ((was (and base org (techo-body-links base))) (now (and org (techo-body-links local))))\n"
     "        (dolist (id (cl-set-difference now was :test #'equal)) (push (list 'link 'mentions id) steps))\n"
     "        (dolist (id (cl-set-difference was now :test #'equal)) (push (list 'unlink 'mentions id) steps)))\n"
     "      (dolist (kind '(mentions related blocks))"),
    # A body's links, for backlinks.
    ('any-link-is-a-backlink', '(when (equal (org-element-property :type link) "id")', '(when t'),
    ('foreign-body-has-backlinks', '(when (techo-body--org-body-p (plist-get value :content-type))\n    (with-temp-buffer',
     '(progn\n    (with-temp-buffer'),
    ('backlinks-out-of-context', '(insert "* Node\\n:PROPERTIES:\\n:END:\\n" (plist-get value :body))',
     '(insert (plist-get value :body))'),
    # BLIND B5, B6.
    ('B5-steps-title-not-normalised',
     '(or (not (equal (techo-body--normal-title (plist-get local :title))\n'
     '                    (techo-body--normal-title (plist-get base :title))))',
     '(or (not (equal (plist-get local :title) (plist-get base :title)))'),
    ('B6-steps-foreign-base-body-not-normalised',
     '(not (equal (techo-body--local-body local base)\n                            (techo-body--normal-body (plist-get base :body)))))',
     '(not (equal (techo-body--local-body local base)\n                            (plist-get base :body))))'),
    # Contact checks, pre-checks, bytes, shared files.
    ('contact-base-members-checked', '(unless (equal value (alist-get key base))', '(progn'),
    ('contact-required-unchecked', "(unless (assq needed fields) (push (list key 'missing) problems))", 'nil'),
    ('contact-pref-zero', '(<= 1 pref 100)', '(<= 0 pref 100)'),
    ('contact-entry-id-any', r'"\\`[A-Za-z0-9_-]\\{1,255\\}\\' + "'\" (symbol-name entry)", r'"\\`.+\\' + "'\" (symbol-name entry)"),
    ('contact-newline-in-full-refused', "(if (eq key 'full) techo-body--control-but-newline-re", '(if nil techo-body--control-but-newline-re'),
    # BLIND B7.
    ('B7-contact-blank-string-not-empty', r'((techo-body--match "\\`[ \t\n]*\\' + "'\" value) 'empty)",
     "((equal value \"\") 'empty)"),
    ('title-1001-ok', '(> (length title) 1000)', '(> (length title) 1001)'),
    ('body-counted-in-characters', "(> (string-bytes (encode-coding-string body 'utf-8)) 1048576)", '(> (length body) 1048576)'),
    ('bom-accepted', "((string-prefix-p (string #xfeff) text) (list :refused 'file-encoding :detail 'bom))",
     "(nil (list :refused 'file-encoding :detail 'bom))"),
    ('raw-bytes-accepted', '(cl-some (lambda (c) (>= c #x3fff80)) text)', 'nil'),
    ('nul-file-accepted', "((string-search \"\\0\" text) (list :refused 'file-encoding :detail 'nul))",
     "(nil (list :refused 'file-encoding :detail 'nul))"),
    ('cr-only-file-accepted', '((and (not (string-search "\\n" text)) (string-search "\\r" text))',
     '((and nil (string-search "\\r" text))'),
    ('any-crlf-refused', r'(not (techo-body--match "\\(?:\\`\\|[^\r]\\)\n" text))', r'(techo-body--match "\r\n" text)'),
    ('encode-without-final-newline', "(encode-coding-string (techo-body--normal-body text) 'utf-8-unix t)",
     "(encode-coding-string text 'utf-8-unix t)"),
    ('subtree-ends-at-deeper-heading', 'when (<= other level) return at', 'when (< other level) return at'),
    ('unmanaged-headings-listed', '(and (assoc "TECHO_KIND" keys)', '(and t'),
)

# A survivor is listed with the proof that no input tells it from the
# original, or the slice that will kill it. The blind set's B11 (an export
# block's lines parsed) and B12 (a note going on past blank lines) mutated
# line rules this round removed: what is a block, and where an item ends,
# are now Org's parser's, so they have no site; the specifications that
# held them are kept (export, comment and verse blocks; a note past a
# blank line).
SURVIVORS = {}

SUITE = Suite(
    title='Org contract mutation evidence',
    intro=('Mutants of the Org contract prototype, [body-contract.el](body-contract.el), each run\n'
           'against the whole ERT suite in [check-body-contract.el](check-body-contract.el).'),
    files=FILES,
    checks=(Check('check-body-contract.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-body-contract.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-body-', timeout=300),),
    mutants=tuple(Mutant(name, F, old, new) for name, old, new in MUTANTS),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
