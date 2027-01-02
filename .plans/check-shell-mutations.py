"""Mutants of slice 0k's shell, each against the shell's whole ERT suite.

The suite is the eight ERT files of the shell: the tag core (M4a1), its lists
held to the server's record; the Note file's projection
and the worker's write (held to the Org contract's prototype), the
transports (url.el against a loopback server written in the spec, curl as a
fake program), the shell through a fake transport, (M1d3a, M1d3b, M1d3c)
the sync's, the create's and the upload's facts and values held to every step
of the models' named traces of them (test/traces/sync.json, create.json and
upload.json, copied with them), and (M2a1b) the feed's pure functions held to
the incoming core's named specs for pages, heads and purges
(test/traces/feed.json). No Techo server:
the end-to-end run is `make check-e2e`, and its own breakages are
check-e2e-breakages.py. Mutants were written against the code, one guard
or one value each, before the run showed which spec each fails.
"""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
NOTE, HTTP, SYNC, STORE, MACHINE = 'techo-note.el', 'techo-http.el', 'techo-sync.el', 'techo-store.el', 'techo-machine.el'
TAGS = 'techo-tags.el'
TESTS = ('test/techo-tags-test.el', 'test/techo-note-test.el', 'test/techo-http-test.el', 'test/techo-sync-test.el',
         'test/techo-sync-trace-test.el', 'test/techo-create-trace-test.el', 'test/techo-upload-trace-test.el',
         'test/techo-feed-trace-test.el')
FILES = (('techo-machine.el', 'techo-pieces.el', 'techo-queue.el', STORE, HTTP, NOTE, TAGS, 'techo-tree.el', SYNC) + TESTS
         + ('.plans/body-contract.el', '.plans/org-tags.el', '.plans/tag-normalization-results.json',
            '.plans/request-traces/restore-clients.json', '.plans/request-traces/own.json', 'test/traces/sync.json', 'test/traces/create.json',
            'test/traces/upload.json', 'test/traces/feed.json'))
ERT = 'shell-ert'

ENROL_EVENT = '    ;; In an event, so under the lock, and before the buffer changes: a\n    ;; lock lost leaves the buffer as it was.\n    (techo-sync--event\n     (lambda ()\n       (unless (techo-sync--enrolled-p (file-truename file))\n         (techo-store-set-field techo-sync--store :enrolled\n                                (cons (file-truename file)\n                                      (techo-sync-field :enrolled))))))\n'
ENROL_INSERT = '    ;; A drawer taken gains lines in two places (slice M4b2).\n    (unless (equal new text) (techo-sync--change-buffer text new))\n'

MUTANTS = (
    # The Note file: the Org contract's port, the bytes and the worker's write.
    (NOTE, 'note-at-dropped', "(list (cons 'at at))", 'nil'),
    (NOTE, 'note-title-not-trimmed', r'"[ \t\r]+" "[ \t\r]+"))', r'"[\r]+" "[\r]+"))'),
    # M3b3: re-pointed; TECHO_PARENT is read since, and left the slice's limits.  M3d3: re-pointed;
    # the links left them too, so TECHO_ID is the one limit of the drawer.
    (NOTE, 'note-techo-id-in-slice', """    (unless (member techo-id '(nil "" "[]"))""", """    (unless t"""),
    (NOTE, 'note-title-twice-unchecked', "(when (cdr titles) (techo-note--refuse 'title-twice))",
     "(when nil (techo-note--refuse 'title-twice))"),
    (NOTE, 'note-tags-never-written', '(unless (or (eq tags :keep) (equal tags (plist-get now :tags)))',
     '(unless (or t (eq tags :keep) (equal tags (plist-get now :tags)))'),
    (NOTE, 'note-new-title-last', "(cons (cons 'title line) elements)", "(append elements (list (cons 'title line)))"),
    (NOTE, 'note-body-clock-unchecked', "(when (assq 'local checked)", '(when nil'),
    # M3b2: re-pointed; the drawer's kind is enrolment's argument now.
    (NOTE, 'note-enrol-no-content-type', r'"\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"', r'"\n:END:\n"'),
    (NOTE, 'note-crlf-accepted', "(list :refused 'file-encoding :detail 'crlf))", '(list :text text))'),
    (NOTE, 'note-coding-cookie-ignored', "(list :refused 'file-encoding :detail 'coding-cookie)",
     '(list :text (plist-get decoded :text))'),
    (NOTE, 'note-decoded-as-latin-1', "(decode-coding-string bytes 'utf-8-unix t)",
     "(decode-coding-string bytes 'latin-1-unix t)"),
    (NOTE, 'note-mode-not-kept',
     '(set-file-modes temp\n                          (if attributes (file-modes real)\n'
     '                            (logand #o666 (default-file-modes))))',
     '(set-file-modes temp (logand #o666 (default-file-modes)))'),
    (NOTE, 'note-changed-underneath-unchecked', '(when (and expected\n', '(when (and nil expected\n'),
    (NOTE, 'note-no-directory-sync', '              (funcall techo-note-sync-function (list dir))\n',
     '              nil\n'),
    (NOTE, 'note-failed-sync-is-a-failed-write',
     "(error (signal 'techo-note-not-synced (list file receipt problem))))",
     "(error (signal (car problem) (cdr problem))))"),
    (NOTE, 'note-buffers-by-name',
     "(or (equal (file-truename (file-name-unquote name)) truename)\n"
     "                  (and identity\n"
     "                       (equal (file-attribute-file-identifier\n"
     "                               (techo-note--attributes name))\n"
     "                              identity))))))",
     '(equal name file))))'),
    # A buffer's recorded file number outlives its file; the match is on the file its name holds now.
    (NOTE, 'note-buffers-by-the-recorded-number',
     "                       (equal (file-attribute-file-identifier\n"
     "                               (techo-note--attributes name))\n"
     "                              identity)",
     "                       (equal (buffer-local-value 'buffer-file-number buffer)\n"
     "                              identity)"),
    # M1d4: survivors of the third blind set, kept with their blind names.
    (NOTE, 'note-sync-failure-ignored', '(unless (eq status 0)', '(unless (integerp status)'),
    (NOTE, 'note-inject-roundtrip-unchecked', '(not (or (eq field :keep)', '(not (or t (eq field :keep)'),
    (NOTE, 'note-head-counted-after-it-is-reversed', '      (list :head (reverse head) :drawer drawer',
     '      (list :head (nreverse head) :drawer drawer'),
    (NOTE, 'note-enrol-comments-reversed', "(concat (apply #'concat (nreverse head))",
     "(concat (apply #'concat head)"),
    # M3c1: local-only text kept in place by its anchors.  A body that holds local syntax
    # itself is refused by the guard `note-body-clock-unchecked' mutates.
    (NOTE, 'local-run-dropped', '            (push element (aref gaps to))))',
     "            (unless (eq (car element) 'local) (push element (aref gaps to)))))"),
    (NOTE, 'local-run-duplicated', '            (push element (aref gaps to))))',
     "            (push element (aref gaps to))\n"
     "            (when (eq (car element) 'local) (push element (aref gaps to)))))"),
    (NOTE, 'local-run-before-its-anchor', '                           (t (1+ anchor)))))',
     '                           (t anchor))))'),
    # M3c8d: the two alignments are Myers' diff's; this one stands for the agreement of both.
    (NOTE, 'local-anchors-early-match-only', '(let ((j (aref early i))) (and j (eql j (aref late i)) j))',
     '(aref early i)'),
    # M3c8d: the match stops as soon as the edit passes its bound, and the write is refused.
    (NOTE, 'anchor-match-past-its-bound', '(while (and (not found) (<= d limit))', '(while (not found)'),
    (NOTE, 'local-heading-chain-unchecked',
     '(equal (plist-get back :runs) (plist-get changed :expected))', 't'),
    # M3d1: a body that is not Org is one source block, never changed by Emacs.
    (NOTE, 'block-content-not-unescaped',
     "(org-unescape-code-in-string (apply #'concat (butlast (cdr lines)))))",
     "(apply #'concat (butlast (cdr lines))))"),
    (NOTE, 'block-written-unescaped', '(techo-note--lines (org-escape-code-in-string body))',
     '(techo-note--lines body)'),
    (NOTE, 'read-only-body-not-raised', "(list :refused 'read-only-body :detail agreed)", 'nil'),
    (NOTE, 'content-type-change-not-raised', "(list :refused 'content-type-changed :detail type)", 'nil'),
    # The guide's reading rule: a type with a parameter or in another case is Org, never a block.
    (NOTE, 'org-type-compared-exactly',
     '(and (stringp type) (string-equal-ignore-case (techo-note--bare-type type) "text/org")))',
     '(equal type "text/org"))'),
    # M3c2: a Task, a heading in a Task file, written into its own subtree alone.
    (NOTE, 'heading-splice-touches-a-sibling',
     '(new (concat (substring text 0 start) subtree (substring text end)))',
     '(new (concat (substring text 0 start) subtree\n'
     '                         (substring text (if (< end (length text)) (1+ end) end))))'),
    (NOTE, 'heading-splice-unchecked',
     "      (unless (eql (techo-note--subtree-level new start new-end) level)\n"
     "        (techo-note--refuse 'not-a-subtree))\n",
     ''),
    (NOTE, 'heading-bounds-unchecked',
     "      (techo-note--refuse 'not-a-subtree))\n"
     "    (let* ((context (or context (techo-note-file-context text)))\n",
     "      nil)\n"
     "    (let* ((context (or context (techo-note-file-context text)))\n"),
    (NOTE, 'heading-keyword-showing-the-status-rewritten',
     '(if (equal (techo-note--status keyword context) status)', '(if nil'),
    (NOTE, 'heading-repeater-dropped', '(or (nth 2 old) "")', '""'),
    (NOTE, 'heading-status-rewrites-closed',
     "(setq doc (plist-put doc :heading (techo-note--heading-set head 'keyword keyword context)))",
     "(setq doc (plist-put (plist-put doc :heading (techo-note--heading-set head 'keyword keyword context))\n"
     "                             :planning\n"
     "                             (let* ((planning (plist-get doc :planning))\n"
     "                                    (items (cl-remove \"CLOSED\" (plist-get planning :items)\n"
     "                                                      :key #'cadr :test #'equal)))\n"
     "                               (and planning items (plist-put (copy-sequence planning) :items items)))))"),
    (NOTE, 'heading-levels-off-by-one', '(concat (make-string level ?*) line)',
     '(concat (make-string (1- level) ?*) line)'),
    (NOTE, 'heading-moment-property-dropped', '(and moment (concat when " " (cdr moment)))', 'nil'),
    # M3c4: re-pointed; F9's keyword line refuses as a context change does.
    (NOTE, 'heading-keywords-change-unchecked', "(equal (plist-get was :done) (plist-get now :done)))\n        (techo-note--refuse 'unrepresentable :keywords))", '(equal (plist-get was :done) (plist-get now :done)))\n        nil)'),
    (NOTE, 'heading-closed-read-in-utc',
     '(encode-time (list 0 minute hour day month year nil -1 zone))',
     '(encode-time (list 0 minute hour day month year nil -1 t))'),
    # M3c2's review: a new Task's body setting its file's context, the file's own drawer
    # settings, a write over a subtree changed since it was read, a CR ending a heading.
    (NOTE, 'heading-new-context-unchecked',
     "      (when line\n        (techo-note--refuse 'unrepresentable\n",
     "      (when nil\n        (techo-note--refuse 'unrepresentable\n"),
    (NOTE, 'heading-drawers-change-unchecked', "(techo-note--refuse 'unrepresentable :drawers)", 'nil'),
    (NOTE, 'local-file-drawers-unread', '(plist-get context :drawers)))))))', 'nil))))))'),
    (NOTE, 'heading-splice-expected-unchecked', "(techo-note--refuse 'changed-underneath)", 'nil'),
    (NOTE, 'heading-title-cr-dropped',
     "(substring bare (if (eq field 'title)\n"
     "                                              (techo-note--title-end bare)\n"
     "                                            (match-end group)))",
     '(substring bare (match-end group))'),
    # M3c8a: promotion, pure: the cut, and recovery's decision.
    # M3c8a's review: re-pointed; more bindings follow it.
    (NOTE, 'promote-lines-left-in-the-note',
     '(after (concat (substring note 0 start) link (substring note content-end)))\n',
     '(after (concat (substring note 0 start) link (substring note (+ start (length (car lines))))))\n'),
    (NOTE, 'promote-body-heading-escapes',
     '(mapcar (lambda (line) (techo-note--relative line shift)) (cdr lines))',
     '(mapcar (lambda (line) (techo-note--relative line (1+ shift))) (cdr lines))'),
    (NOTE, 'promote-capture-context-unchecked', "(techo-note--refuse 'unrepresentable :capture))", 'nil)'),
    (NOTE, 'promote-blank-line-into-a-task', '(gap (if (or (equal ended "") open', '(gap (if (or (equal ended "") nil'),
    (NOTE, 'promote-link-not-escaped', '(org-link-make-string (concat "id:" id) (plist-get value :title))',
     '(concat "[[id:" id "][" (plist-get value :title) "]]")'),
    (NOTE, 'promote-target-missing-written', "(cond (started (funcall review 'target-missing))",
     "(cond (nil (funcall review 'target-missing))"),
    (NOTE, 'promote-diverged-source-written', "(t '(review source-diverged))))))))",
     "(t (list 'edited (funcall cut (plist-get intent :start))))))))))"),
    (NOTE, 'promote-twin-taken', '(zerop links) (plist-get intent :unique)', '(zerop links) t'),
    (NOTE, 'promote-id-twice-taken', "((cdr found) 'target-twice)", "(nil 'target-twice)"),
    # M3c8a's review: re-pointed; the Task is compared without the blank lines that end it.
    (NOTE, 'promote-differing-target-taken',
     '((equal (substring capture (plist-get (car found) :start)\n'
     '                                          (car (techo-note--subtree-ends capture (plist-get (car found) :start))))\n'
     '                               (plist-get intent :task))',
     '(t'),
    (NOTE, 'promote-unmarked-target-taken', "((and (eq target 'written) (not started)) (funcall review",
     "(nil (funcall review"),
    (NOTE, 'promote-link-without-the-task', "     ((eq target 'absent)\n", '     (nil\n'),
    # M3c8a's review: an uncut Note taken for cut, prose leaving the server, a link an
    # element above takes, a file-wide setting carried, a Note edited elsewhere.
    (NOTE, 'promote-link-counted-not-once', "((and (null at) (= links 1) (not (member heading lines)))",
     "((and (null at) t (not (member heading lines)))"),
    (NOTE, 'promote-heading-line-unchecked', "((and (null at) (= links 1) (not (member heading lines)))",
     "((and (null at) (= links 1) t)"),
    (NOTE, 'promote-link-taken-unchecked', "(techo-note--refuse 'link-taken (techo-note--bare link)))", 'nil)'),
    (NOTE, 'promote-local-lines-unchecked', '(unless (equal now local)', '(unless t'),
    (NOTE, 'promote-link-joins-unchecked', "((not (and (eq (org-element-type paragraph) 'paragraph)",
     "((not (or t (eq (org-element-type paragraph) 'paragraph)"),
    (NOTE, 'promote-file-settings-unchecked', '(when (techo-note--file-settings task)', '(when nil'),
    (NOTE, 'promote-note-id-unchecked',
     "((not (equal (plist-get (plist-get (techo-note-project note config) :value) :id)",
     "((and nil (equal (plist-get (plist-get (techo-note-project note config) :value) :id)"),
    (NOTE, 'promote-edited-law-unchecked',
     "(not (plist-get (catch 'techo-note-refused\n"
     "                                      (techo-note--promote-law note (car at)",
     "(or t (plist-get (catch 'techo-note-refused\n"
     "                                      (techo-note--promote-law note (car at)"),
    # M3c1's review: a write's answer agrees the latest save's bytes only when that save
    # projects to exactly what was sent; one holding a prose edit besides stays unagreed.
    # M3c5: re-pointed; the latest save is compared with a Task's status, its closed aside.
    (SYNC, 'agreement-moved-over-an-unsent-edit',
     '  (if (and (cdr sender) (plist-get record :hash)\n           (techo-sync--same-save-p (plist-get record :save) (car sender)))',
     '  (if (and (cdr sender) (plist-get record :hash))'),
    # The transports.
    (HTTP, 'http-header-case-kept', 'collect (cons (downcase (match-string 1 line))',
     'collect (cons (match-string 1 line)'),
    (HTTP, 'http-crlf-only-headers', r'(string-match "\r?\n\r?\n" bytes start)',
     r'(string-match "\r\n\r\n" bytes start)'),
    (HTTP, 'http-invalid-json-is-nil', '(json-error :invalid)))))', '(json-error nil)))))'),
    (HTTP, 'http-no-content-type', """(append headers '(("Content-Type" . "application/json")))""", 'headers'),
    (HTTP, 'url-first-header-dropped', '(url-request-extra-headers (plist-get sendable :headers))',
     '(url-request-extra-headers (cdr (plist-get sendable :headers)))'),
    (HTTP, 'http-no-expect-header', r'"header = \"Expect:\"\n"', '""'),
    (HTTP, 'http-vertical-tab-raw', r'("\n" "\\n") (_ "\\v")))', r'("\n" "\\n") (_ "\v")))'),
    (HTTP, 'http-request-changed', '(funcall techo-http-transport request callback))',
     '(funcall techo-http-transport (plist-put (copy-sequence request) :url "x") callback))'),
    (HTTP, 'http-interim-not-skipped', '((and (<= 100 status 199) (/= status 101)) (setq start body))',
     '(nil (setq start body))'),
    (HTTP, 'http-header-check-dropped',
     "          ((cl-some (lambda (h) (not (and (techo-http--ascii-p (car h))",
     "          ((cl-some (lambda (h) (and nil (and (techo-http--ascii-p (car h))"),
    (HTTP, 'http-url-debug-ignored', '     ((bound-and-true-p url-debug)\n',
     '     ((and nil (bound-and-true-p url-debug))\n'),
    (HTTP, 'url-no-timeout', '(setq timer (run-at-time techo-http-timeout nil',
     '(setq timer (run-at-time (* 1000 techo-http-timeout) nil'),
    (HTTP, 'http-curl-reads-curlrc', '(list techo-http-curl-program "-q" "--silent"',
     '(list techo-http-curl-program "--silent"'),
    (HTTP, 'http-curl-stderr-kept', '(techo-http--curl-said\n', '(identity\n'),
    # A base path (behind a proxy): no redirect is followed, by either transport. Followed, it sends
    # the body again, a login's password or a Note's text, to any host. url.el reads its limit in the
    # request's buffer when the answer comes, or, for an answer taken while a large body is still being
    # written on a reused connection, from the binding around `url-retrieve'. And curl never globs the
    # URL: {a,b} in it is a request for each, every one with the key and the body.
    (HTTP, 'url-redirect-followed',
     '            (when (buffer-live-p buffer)\n'
     '              (with-current-buffer buffer (setq-local url-max-redirections 0)))\n', ''),
    (HTTP, 'url-redirect-followed-mid-body',
     '                (url-request-noninteractive t)\n'
     '                ;; For an answer taken while the request is still being\n'
     '                ;; written, on a connection url.el reuses.\n'
     '                (url-max-redirections 0))\n',
     '                (url-request-noninteractive t))\n'),
    (HTTP, 'curl-globs-the-url', '"--include"\n        "--globoff" "--config" "-"))',
     '"--include"\n        "--config" "-"))'),
    (HTTP, 'curl-follows-redirects', '"--globoff" "--config" "-"))', '"--globoff" "--location" "--config" "-"))'),
    # M1d4: survivors of the third blind set: curl's own lines quoting the body or the bare key.
    (HTTP, 'http-redact-skips-body', '(dolist (secret (cons (plist-get request :body)', '(dolist (secret (cons nil'),
    (HTTP, 'http-redact-bare-key-kept', '(dolist (word (split-string (or (cdr (assoc "Authorization"',
     '(dolist (word (split-string (or (cdr (assoc "authorization"'),
    # The shell: answers, facts, effects.
    (SYNC, 'sync-412-is-a-refusal', "'restored\n                      'precondition-failed))",
     "'restored\n                      'refused))"),
    (SYNC, 'sync-refused-send-is-lost', "    (cond ((eq (plist-get answer :error) 'refused) nil)\n",
     '    (cond\n'),
    (SYNC, 'sync-echo-always', '(and rid (equal (techo-http-header answer "techo-request-id") rid)))',
     '(and rid t))'),
    (SYNC, 'sync-live-ignores-the-token', "       (eql (plist-get context :token) (plist-get record :live))))",
     '       t))'),
    (SYNC, 'sync-resume-keeps-the-count', "(eq event 'resume))\n                                0",
     'nil)\n                                0'),
    # M1d3a's review: two changes on keys the models reach and no named trace does.
    (SYNC, 'sync-stall-keeps-its-first-reason',
     """          ('set-sync-stalled (put :stalled (if (eq event 'dispatch) "unanswered"
                                             "401")))""",
     """          ('set-sync-stalled (put :stalled (or (plist-get sync :stalled)
                                               (if (eq event 'dispatch) "unanswered"
                                                 "401"))))"""),
    (SYNC, 'sync-the-mark-due-on-is-old',
     "          ((member mark (plist-get sync :left)) '(mark-old))",
     "          ((member mark (cons (plist-get sync :suspect) (plist-get sync :left))) '(mark-old))"),
    # M1d2: a create that waits or stopped at its budget is resumed with the count it had.
    (SYNC, 'resume-keeps-a-waiting-creates-count',
     "                       (plist-put record :sends 0)\n", '                       record\n'),
    (SYNC, 'sync-attempt-without-hash', '                      :hash (plist-get old :hash)\n',
     '                      :hash nil\n'),
    (SYNC, 'sync-base-from-any-answer',
     "    (cond ((and (memq event '(created applied))\n                (or (memq 'own facts) (memq 'given-up facts)))",
     "    (cond ((memq event '(created applied))"),
    (SYNC, 'holds-ignores-title', '(equal (plist-get save :title) (plist-get sent :title))', 't'),
    (SYNC, 'sync-pending-against-the-base',
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :agreed)))",
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :base)))"),
    (SYNC, 'sync-v7-says-4', '(logior (if milliseconds #x70 #x40)', '(logior (if milliseconds #x40 #x40)'),
    (SYNC, 'sync-cursor-bound-off-by-one', '(1+ techo-sync-cursor-bound))))\n           "its cursor',
     'techo-sync-cursor-bound)))\n           "its cursor'),
    (SYNC, 'sync-held-strictly', '(>= (plist-get base :revision) (plist-get node :revision))',
     '(> (plist-get base :revision) (plist-get node :revision))'),
    # M3b4a: re-pointed; a move of the Note's own is a local edit too.
    (SYNC, 'pending-not-checked', '            (not (techo-sync-pending-p record))\n            (not (techo-sync--move-pending-p',
     '            t\n            (not (techo-sync--move-pending-p'),
    (SYNC, 'sync-in-flight-ignored',
     '            (null (plist-get record :in-flight)) (null (plist-get record :given-up))',
     '            (null (plist-get record :given-up))'),
    (SYNC, 'sync-an-effect-unhandled', 'clear-head write-base-mark', 'write-base-mark'),
    # M1r2: a mark fact the shell does not list as computed (it never holds: the shell reads no mark).
    (SYNC, 'sync-a-mark-fact-uncomputed', 'held-open held-never asked mark-new mark-old',
     'held-open held-never asked mark-old'),
    (SYNC, 'sync-create-without-if-none-match', '`(("If-None-Match" . "*") ("Techo-Request-Id"',
     '`(("Techo-Request-Id"'),
    (SYNC, 'sync-echo-not-logged', '                           :echo (and (techo-sync--echo-p\n',
     '                           :echo (and nil (techo-sync--echo-p\n'),
    (SYNC, 'sync-if-match-off-by-one', '(format "\\"%d\\"" (plist-get attempt :if-match))',
     '(format "\\"%d\\"" (1+ (plist-get attempt :if-match)))'),
    # M3a1: re-pointed into the one request builder, which a create's body comes from too.  M3d2:
    # re-pointed; the body and type are `techo-sync--request-content''s.
    (SYNC, 'sync-put-without-body',
     "                   `((title . ,(plist-get value :title)) (body . ,(car sent))\n",
     "                   `((title . ,(plist-get value :title))\n"),
    (SYNC, 'sync-refusal-not-given-up', "          ((and (memq event '(refused too-large)) (memq 'live facts))\n           ;; A refusal at rest settles",
     "          ((and (memq event '(refused-never too-large)) (memq 'live facts))\n           ;; A refusal at rest settles"),
    (SYNC, 'sync-stop-changes-the-state', "      (setq record (plist-put record :stopped why))",
     "      (setq record (plist-put (plist-put record :state 'stopped) :stopped why))"),
    (SYNC, 'sync-partial-save-kept', '        (if stop (techo-sync--stop id stop)\n',
     '        (if stop (progn (techo-sync--put-record id record)\n'
     '                        (techo-sync--stop id stop))\n'),
    (SYNC, 'sync-only-the-first-change', '        (dolist (event events)', '        (dolist (event (list (car events)))'),
    (SYNC, 'sync-415-is-a-fault', "               (404 'not-found)\n               ((or 500 503 504) 'fault))))))",
     "               (404 'not-found)\n               ((or 415 500 503 504) 'fault))))))"),
    (SYNC, 'sync-no-answer-is-a-fault', "(if (eq machine 'create) 'restart 'recover))",
     "(if (eq machine 'create) 'fault 'recover))"),
    (SYNC, 'sync-no-backoff', '                                     (plist-put record :retry-at\n',
     '                                     (plist-put record :no-retry-at\n'),
    (SYNC, 'sync-budget-spent-late',
     '         (budget (and attempt (>= sends techo-sync-attempt-budget)))\n         (given-up',
     '         (budget (and attempt (> sends techo-sync-attempt-budget)))\n         (given-up'),
    (SYNC, 'sync-stall-reason-ignored', "('stalled (cond ((eq (plist-get record :result) 'unauthorized)",
     "('stalled (cond (nil"),
    (SYNC, 'sync-tags-never-acknowledged', '         (cons raw (plist-get node :tags)))))', '         nil)))'),
    (SYNC, 'sync-save-clears-live',
     '          (techo-sync--put-settled id record)\n          ;; Its link changes, in this same event',
     '          (techo-sync--put-settled id (plist-put record :live nil))\n          ;; Its link changes, in this same event'),
    (SYNC, 'sync-stopped-answer-dropped',
     '          (techo-sync--commit id taken)\n          (techo-sync--log \'step "%s: an answer to a stopped Note settled: %s"',
     '          (techo-sync--log \'step "%s: an answer to a stopped Note settled: %s"'),
    (SYNC, 'sync-answer-keeps-in-flight', "  (let* ((record (plist-put (techo-sync-record id) :in-flight nil))",
     '  (let* ((record (techo-sync-record id))'),
    (SYNC, 'sync-malformed-answer-taken', "           (not (natnump (alist-get 'revision (techo-sync--json answer)))))",
     '           nil)'),
    (SYNC, 'sync-resume-keeps-the-stop', '                   (plist-put :stopped nil)\n',
     '                   (plist-put :stopped (plist-get record :stopped))\n'),
    (SYNC, 'sync-copy-replaces-the-record', '                (techo-sync--own-file-holds-p same-id))',
     '                nil)'),
    (SYNC, 'sync-move-is-a-new-note', "          ((and same-id (not (equal (plist-get same-id :file) truename)))\n           ;; The Note's file moved",
     "          ((and nil same-id (not (equal (plist-get same-id :file) truename)))\n           ;; The Note's file moved"),
    # The feed.
    (SYNC, 'sync-never-reads-the-node', "          (t (cons 'apply (let ((snapshot (plist-get node :snapshot)))",
     "          (t (cons 'apply (let ((snapshot (plist-get node :revision)))"),
    # M2b2: re-pointed past the take's exception, the same guard.
    (SYNC, 'sync-race-not-redecided',
     "     ((and (not took)\n           (or (techo-sync-local-edit-p record)\n"
     "               (not (eql (plist-get record :generation)\n"
     "                         (plist-get techo-sync--feed :generation)))))",
     '     (nil'),
    # M3c6's review: re-pointed; the acknowledgement names the projection VALUE.
    (SYNC, 'sync-agreed-is-the-server-value',
     # M3e7: re-pointed; an archived body reads as the version just written.
     "  (let* ((value (plist-get (techo-sync--node-project\n"
     "                            ;; With its intent: an archived body reads as the\n"
     "                            ;; version just written (slice M3e7).\n"
     "                            (plist-put (copy-sequence record) :intent intent) text)\n"
     "                           :value))\n         (node (plist-get intent :node))\n",
     '  (let* ((value (techo-sync--node-value (plist-get intent :node)))\n         (node (plist-get intent :node))\n'),
    # M2b1: re-pointed from any open buffer to the check that one can take the server's version.
    (SYNC, 'sync-open-buffer-unchecked', '          ((techo-sync--open-buffer-problem file))\n',
     '          ((and nil (techo-sync--open-buffer-problem file)))\n'),
    # M3c5's third review: re-pointed; the file is judged on one read.
    (SYNC, 'sync-disk-hash-unchecked',
     '          ((and (not took)\n                (not (equal (plist-get (funcall disk) :hash)',
     '          ((and nil (not took)\n                (not (equal (plist-get (funcall disk) :hash)'),
    # M3c5: re-pointed; a Task is judged by its own subtree, no longer held first.
    (SYNC, 'sync-gone-file-unnamed', '    (cond ((not (file-exists-p file))\n           ;; A local trash is not enrolled', '    (cond ((and nil (not (file-exists-p file)))\n           ;; A local trash is not enrolled'),
    (SYNC, 'sync-feed-error-swallowed', "     (error (techo-sync--feed-stop\n             (format \"an error while applying the feed: %s\"",
     "     (error (ignore\n             (format \"an error while applying the feed: %s\""),
    # Since M1c1 the record's first write before the file's is the intent's commit, so the base moves there.
    (SYNC, 'base-before-write',
     # M4c1: re-pointed; the record committed holds the text a take replaces.
     '(plist-put (copy-sequence copied)\n                                                          :intent intent))',
     '(plist-put (plist-put (copy-sequence copied) :base node)\n'
     '                                                          :intent intent))'),
    (SYNC, 'sync-unsynced-write-told-as-failed', "                (techo-note-not-synced\n",
     "                (techo-note-never-signalled\n"),
    (SYNC, 'sync-poll-wipes-the-page', '  (if (plist-get techo-sync--feed :page)\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))',
     '  (if nil\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))'),
    (SYNC, 'sync-410-unnamed', '((eql status 410)', '((eql status 4100)'),
    (SYNC, 'sync-caught-up-by-count', "        (>= (alist-get 'seq (aref items (1- (length items))))\n"
     "            (alist-get 'seq (alist-get 'latest page))))))",
     '        (< (length items) techo-sync-page-limit))))'),
    (SYNC, 'sync-cursor-not-moved',
     '    (unless (equal (car position) (techo-sync-field :cursor))\n'
     '      (techo-store-set-field techo-sync--store :cursor (car position)))\n'
     '    (unless (equal (cdr position) (techo-sync-field :seq))\n'
     '      (techo-store-set-field techo-sync--store :seq (cdr position)))\n', ''),
    # Login, enrolment, the session.
    (SYNC, 'sync-key-under-the-account', '(techo-sync--key-save (car address) (cdr address) key-id key)',
     '(techo-sync--key-save (car address) (cdr address) account key)'),
    (SYNC, 'sync-forgets-every-cached-secret', '    (auth-source-forget (list :host host :port port))',
     '    (auth-source-forget-all-cached)'),
    (SYNC, 'sync-stored-key-ignored',
     '         (stored (and user\n'
     '                      (techo-sync--key-read (car address) (cdr address) user)))',
     '         (stored nil)'),
    (SYNC, 'sync-refused-key-is-lost', "     ((and stored (not (eq account 'refused)))", '     (stored'),
    (SYNC, 'sync-wrong-password-lost', """(401 (if (equal code "invalid_credentials") 'credentials 'lost))""", "(401 'lost)"),
    # M3b3: re-pointed; enrolment may send at once (the owner's decision O1).
    (SYNC, 'sync-enrol-without-hook', "    (add-hook 'after-save-hook #'techo-sync--after-save)\n    (if (or (buffer-modified-p)",
     "    (ignore 'after-save-hook)\n    (if (or (buffer-modified-p)"),
    # M3a4: re-pointed into `techo-sync--forget-2'.
    # M3c4: re-pointed; a Task's forget keeps its file enrolled.
    (SYNC, 'sync-forget-keeps-the-hook', '    (unless (techo-sync-field :enrolled)\n      (remove-hook', '    (unless t\n      (remove-hook'),
    (SYNC, 'sync-enrol-refusal-ignored', '    (when (plist-get projected :refused)\n      (user-error "Techo: this file is not a Note',
     '    (when nil\n      (user-error "Techo: this file is not a Note'),
    (SYNC, 'sync-hook-calls-truename', '(techo-sync--take-save buffer-file-name (expand-file-name buffer-file-truename))',
     '(techo-sync--take-save buffer-file-name (file-truename buffer-file-name))'),
    (SYNC, 'sync-hook-looks-at-remote',
     '  (when (and buffer-file-name buffer-file-truename\n             (not (file-remote-p buffer-file-name))\n',
     '  (when (and buffer-file-name buffer-file-truename\n             t\n'),
    (SYNC, 'sync-logs-unbounded', '  (if (> (length list) techo-sync-log-size)', '  (if nil'),
    (SYNC, 'sync-log-follows-the-quoting-style', "  (let ((text (apply #'format format-string args)))",
     "  (let ((text (apply #'format-message format-string args)))"),
    (SYNC, 'sync-resume-not-autoloaded', ';;;###autoload\n(defun techo-sync-resume', '(defun techo-sync-resume'),
    # M1r3: the restore mark, read and sent; the sync; the hold and rule 5.
    (HTTP, 'mark-read-in-any-case', '(case-fold-search nil))\n    (and (stringp mark)',
     '(case-fold-search t))\n    (and (stringp mark)'),
    # The M1r3 review's fix round: true stops after a restore, and a held Note's own stop kept.
    (SYNC, 'sync-landed-said-unanswered', "                      ((eq (plist-get record :stage) 'fetching)\n",
     "                      ((eq (plist-get record :stage) 'never)\n"),
    (SYNC, 'sync-budget-spent-said-unanswered', '                      ((or (null answer)\n', '                      ((and nil (null answer)\n'),
    (SYNC, 'sync-why-says-nil', '(said (if (and answer (not (memql status \'(200 201)))) (format "%s %s: " status code)',
     '(said (if t (format "%s %s: " status code)'),
    (SYNC, 'sync-resume-replaces-a-held-stop',
     "      (when (and (plist-get record :stopped) (techo-sync--mark-read-p record))\n        (setq own",
     "      (when nil\n        (setq own"),
    (SYNC, 'sync-resume-clears-a-stop-it-cannot-carry-on',
     "     ((not (or (eq (plist-get record :state) 'stalled)\n",
     "     ((and nil (or (eq (plist-get record :state) 'stalled)\n"),
    # The M1r3 review's mutants (its mutate.py), each then given a spec.
    (SYNC, 'review-asitwas-no-tags', "'(:revision :kind :title :body :content-type :state :parent\n                             :tags :props)",
     "'(:revision :kind :title :body :content-type :state :parent\n                             :props)"),
    (SYNC, 'review-asitwas-rev-title-body', "'(:revision :kind :title :body :content-type :state :parent\n                             :tags :props)",
     "'(:revision :title :body)"),
    # M3b4a: re-pointed; a Note's move takes the restore too.
    # Its site moved in M3e2: a node re-keyed or kept here takes no restore.
    (SYNC, 'review-fanout-first-only',
     "                          (techo-store-ids techo-sync--store)))\n    (condition-case problem\n        (progn\n          (techo-sync--step id 'restore-learned)",
     "                          (seq-take (techo-store-ids techo-sync--store) 1)))\n    (condition-case problem\n        (progn\n          (techo-sync--step id 'restore-learned)"),
    (SYNC, 'review-asking-own-first', '  (or (plist-get (techo-sync--pending (plist-get record :given-up)) :rid)\n      (if',
     '  (or nil\n      (if'),
    (SYNC, 'review-restore-no-given-up-reset', '(mapcar (lambda (g) (plist-put (copy-sequence g) :landed nil)) given-up))',
     'given-up)'),
    (SYNC, 'review-create-unmarked-never', "(or (eq (plist-get record :machine) 'create)\n           (equal",
     '(or nil\n           (equal'),
    # The closure over each event's facts (M1r3's fix round): `pending' is a state of `idle' alone; a fact
    # the shell computes for an event no model computes it for stops the step.
    (SYNC, 'sync-pending-in-every-state',
     "(when (and (eq (plist-get record :state) 'idle) (techo-sync-pending-p record))",
     '(when (techo-sync-pending-p record)'),
    (SYNC, 'sync-stray-facts-unchecked', '(stray (and (listp known)', '(stray (and nil (listp known)'),
    (SYNC, 'sync-echo-read-on-a-401', "(and (not (eq event 'unauthorized)) (techo-sync--echo-p answer rid)))",
     '(techo-sync--echo-p answer rid))'),
    (SYNC, 'sync-syncing-on-a-save', "(memq event '(dispatch recover resume retry)))",
     "(memq event '(save dispatch recover resume retry)))"),
    (HTTP, 'mark-every-412-restored', '(equal (alist-get \'code json) "restored")', 't'),
    (HTTP, 'mark-never-sent', '  (if mark\n      (plist-put', '  (if nil\n      (plist-put'),
    (SYNC, 'mark-put-without-base-mark', '     (plist-get record :base-mark))))', '     nil)))'),
    (SYNC, 'mark-create-without-synced',
     "('create (techo-sync-create-request\n                              record (plist-get (techo-store-sync techo-sync--store)\n"
     "                                                :synced)))",
     "('create (techo-sync-create-request record nil))"),
    (SYNC, 'mark-restored-not-named', "(412 (if (techo-http-restored-p answer) 'restored", "(412 (if nil 'restored"),
    (SYNC, 'mark-synced-from-the-answer', "('write-synced-mark (put :synced mark))",
     "('write-synced-mark (put :synced (or (plist-get sync :suspect) mark)))"),
    (SYNC, 'mark-notes-send-while-stalled', '      (if (plist-get sync :suspect)\n          (unless',
     '      (if (and (plist-get sync :suspect) (not (plist-get sync :stalled)))\n          (unless'),
    (SYNC, 'mark-syncing-answer-taken', "'(syncing mark-old mark-new)", "'(mark-old mark-new)"),
    (SYNC, 'mark-old-answer-taken', "'(syncing mark-old mark-new)", "'(syncing mark-new)"),
    (SYNC, 'mark-new-answer-taken', "'(syncing mark-old mark-new)", "'(syncing mark-old)"),
    (SYNC, 'mark-old-is-new', "          ((member mark (plist-get sync :left)) '(mark-old))\n", ''),
    (SYNC, 'mark-unmarked-restored-ignored', "(and (eq event 'restored) (null (techo-http-mark answer))",
     "(and nil (eq event 'restored) (null (techo-http-mark answer))"),
    (SYNC, 'mark-left-keeps-the-read', '(or (null m) (eq m :unshown) (equal m mark))', '(or (null m) (eq m :unshown))'),
    (SYNC, 'mark-old-round-decides', "((not (eql round (plist-get sync :round))) '(other-round))", "(nil '(other-round))"),
    (SYNC, 'mark-sync-budget-late', "  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)",
     "  (and (> (or (plist-get sync :sends) 0) techo-sync-attempt-budget)"),
    (SYNC, 'mark-sync-401-unseen', "((eql (plist-get answer :status) 401) '(unauthorized))",
     "((eql (plist-get answer :status) 4010) '(unauthorized))"),
    (SYNC, 'mark-restore-not-learned', '             (techo-sync--restore-learned)\n', '             (ignore)\n'),
    (SYNC, 'mark-as-it-was-by-revision',
     "'(:revision :kind :title :body :content-type :state :parent\n                             :tags :props)",
     "'(:revision)"),
    (SYNC, 'mark-base-mark-unwritten', "('write-base-mark (put :base-mark synced))", "('write-base-mark nil)"),
    (SYNC, 'mark-hold-unset', "('set-held (put :held t))", "('set-held nil)"),
    (SYNC, 'mark-base-never-stale', "      (unless (equal (plist-get record :base-mark) (plist-get sync :synced))\n",
     '      (unless t\n'),
    (SYNC, 'mark-given-up-kept-at-the-hold', "(and (eq event 'restored) (memq 'base-mark-stale facts))",
     "(and nil (eq event 'restored) (memq 'base-mark-stale facts))"),
    (SYNC, 'mark-stall-stage-unchanged', "  (cond ((eq event 'restore-learned) 'checking)\n", '  (cond\n'),
    (SYNC, 'mark-owed-sent-while-stopped', '(unless (or techo-sync--out (plist-get record :stopped)',
     '(unless (or techo-sync--out'),
    (SYNC, 'mark-feed-takes-a-new-mark', "((or (plist-get sync :suspect) (memq 'mark-new facts))",
     '((plist-get sync :suspect)'),
    (SYNC, 'mark-feed-takes-an-old-mark', "    (cond ((memq 'mark-old facts)\n           (techo-sync--feed-stop",
     "    (cond ((memq 'mark-older facts)\n           (techo-sync--feed-stop"),
    (SYNC, 'mark-handoff-base-unmarked', '            ;; The base was read under the mark synced to (rule 1).\n            :base-mark (plist-get (techo-store-sync techo-sync--store) :synced)\n',
     '            ;; The base was read under the mark synced to (rule 1).\n            :base-mark nil\n'),
    (SYNC, 'mark-dropped-answer-resent-at-once', '      (techo-sync--later id (techo-sync--backoff-delay',
     '      (ignore id (techo-sync--backoff-delay'),
    (SYNC, 'mark-sync-read-again-at-once', '                                              :retry-at (+ (float-time) delay)))',
     '                                              :retry-at nil))'),
    (SYNC, 'mark-sync-resume-ignored', "    (when (plist-get (techo-store-sync techo-sync--store) :stalled)\n      (techo-sync--sync-take 'resume nil)",
     "    (when nil\n      (techo-sync--sync-take 'resume nil)"),
    # M1r4: a hold met by anything but its own answers stays held and reads its node again. The shell's
    # own part (an upload's read with nothing out goes again as `recover'; a budget found spent after an
    # answer was taken says so), and the regenerated rows the hold's specs stand on.
    # M2b5: re-pointed to the looking clause, now every upload's (a hold's read and the give-up rule's lookup alike).
    (SYNC, 'hold-read-not-due-again', "         ('(upload . looking) 'recover)\n         ('(upload . fetching)",
     "         ('(upload . looking) nil)\n         ('(upload . fetching)"),
    (SYNC, 'hold-budget-said-unanswered', '                           (not (or (plist-get answer :error)\n',
     '                           (and nil (or (plist-get answer :error)\n'),
    (MACHINE, 'hold-timeout-row-sends-nothing',
     '     (checking recover ((not syncing) base-mark-stale held (not held-open)\n'
     '                        (not given-up-open) frozen (not budget-spent)) checking\n'
     '               (clear-result set-may-have-landed write-request-count send-get))\n',
     '     (checking recover ((not syncing) base-mark-stale held (not held-open)\n'
     '                        (not given-up-open) frozen (not budget-spent)) checking\n'
     '               (clear-result set-may-have-landed write-request-count))\n'),
    (MACHINE, 'hold-create-timeout-row-removed',
     '     (checking restart (held frozen) checking (set-may-have-landed))\n', ''),
    (MACHINE, 'hold-fault-row-removed',
     '     (checking fault ((not syncing) base-mark-stale held (not held-open) live\n'
     '                      (not own-write) (not given-up-landed) (not given-up-open)\n'
     '                      (not budget-spent)) checking\n'
     '               (clear-result write-request-count send-get))\n', ''),
    (MACHINE, 'hold-save-row-ends-the-hold',
     '     (checking save (base-mark-stale held (not refused-differs)) checking\n'
     '               (write-generation write-text))\n',
     '     (checking save (base-mark-stale held (not refused-differs)) checking\n'
     '               (clear-held write-generation write-text))\n'),
    (MACHINE, 'hold-second-restore-row-removed',
     '     (checking restore-learned (base-mark-stale frozen (not budget-spent))\n'
     '               checking\n'
     '               (clear-head clear-outcome clear-result set-held write-given-up\n'
     '                write-request-count send-get))\n', ''),
    # M1a3: a Note whose turn on the wire sends nothing leaves it to the next Note due, then to the feed's
    # page, in the same pump.
    (SYNC, 'pump-one-turn', '    (while (and (not techo-sync--out)\n',
     '    (while (and (null taken) (not techo-sync--out)\n'),
    (SYNC, 'pump-page-waits-behind-a-turn', '    (when (and (not techo-sync--out)\n',
     '    (when (and (null taken) (not techo-sync--out)\n'),
    # M1a4: an event the client raises itself with no row makes the Note wait, visibly, sending nothing;
    # each pump tries it again on new facts only; a resume clears the wait. An answer with no row stops.
    (SYNC, 'wait-every-no-row-stops',
     '     ((and (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     '     ((and nil (plist-get taken :no-row) (memq event techo-sync--client-events))\n'),
    (SYNC, 'wait-on-an-answer-too', '(memq event techo-sync--client-events))\n      (techo-sync--wait',
     't)\n      (techo-sync--wait'),
    # M2b3 round 2: re-pointed past the no-row branch, which since ends the same way.
    (SYNC, 'wait-stray-fact-stops', 'nothing was changed" why)\n              :no-row why :facts facts)))',
     'nothing was changed" why)\n              :facts facts)))'),
    (SYNC, 'wait-kept-after-its-step', '      (when (plist-get record :waiting)\n',
     '      (when nil\n'),
    (SYNC, 'wait-ends-only-at-its-own-event', '      (when (plist-get record :waiting)\n',
     '      (when (eq event (plist-get (plist-get record :waiting) :event))\n'),
    (SYNC, 'wait-said-every-time', "(techo-sync--log (if again 'step 'wait)", "(techo-sync--log (if nil 'step 'wait)"),
    (SYNC, 'wait-never-said', "(techo-sync--log (if again 'step 'wait)", "(techo-sync--log (if t 'step 'wait)"),
    (SYNC, 'wait-unmarked', '     (plist-put record :waiting\n', '     (plist-put record :not-waiting\n'),
    (SYNC, 'wait-context-keeps-the-sync', 'unless (eq key :sync) append (list key value)',
     'unless nil append (list key value)'),
    # M3a4: re-pointed past the queue's hold on a send.
    (SYNC, 'wait-tried-on-the-same-facts', '         (not (equal (techo-sync-facts record (plist-get waiting :event)',
     '         (or t (equal (techo-sync-facts record (plist-get waiting :event)'),
    (SYNC, 'wait-never-tried-again', '    (and waiting (techo-sync--may-step-p record)\n         ;; A send held',
     '    (and nil waiting (techo-sync--may-step-p record)\n         ;; A send held'),
    (SYNC, 'wait-due-as-before', '  (and (techo-sync--may-step-p record) (not (plist-get record :waiting))\n',
     '  (and (techo-sync--may-step-p record)\n'),
    (SYNC, 'wait-takes-no-turn-after-a-try',
     '            (when (techo-sync--tried-again (techo-sync-record id))\n'
     '              (techo-sync--try-again id))\n'
     '            (unless techo-sync--out\n'
     '              (techo-sync--turn id)))',
     '            (if (techo-sync--tried-again (techo-sync-record id))\n'
     '                (techo-sync--try-again id)\n'
     '              (techo-sync--turn id)))'),
    (SYNC, 'wait-owe-sends-at-once', '(plist-get record :stopped) (plist-get record :waiting)\n                (null techo-sync--key)',
     '(plist-get record :stopped)\n                (null techo-sync--key)'),
    (SYNC, 'wait-owed-sent-by-the-pump', '       (not (plist-get record :stopped)) (not (plist-get record :waiting))))',
     '       (not (plist-get record :stopped))))'),
    (SYNC, 'wait-kept-by-a-resume', '                   (plist-put :waiting nil)))\n    (when stalled',
     '                   (plist-put :waiting (plist-get record :waiting))))\n    (when stalled'),
    # M1d3b2: combinations where the Note waited (or stopped), each a named run of the create model now:
    # the rows the shell takes for a create's 503 and for its lost answer, each removed.
    (MACHINE, 'create-refused-503-row-removed',
     '     (creating fault ((not syncing) (not held) (not asked-held) (not no-node)\n'
     '                      live (not own-write) (not may-have-landed)\n'
     '                      (not may-have-applied) (not given-up-open)) creating\n'
     '               (clear-may-have-landed))\n', ''),
    (MACHINE, 'create-lost-answer-row-removed',
     '     (creating restart ((not held) frozen) creating (set-may-have-landed))\n', ''),
    # M1b1: the login's checks. Plain http: off this machine (I9); the store is one account's; a fresh key
    # not kept is revoked or named (I5); the key goes to no other address (I6).
    (SYNC, 'plain-http-login-goes', "  (cond (problem (techo-sync--log 'user \"Not logged in: %s.\" problem)",
     "  (cond (nil (techo-sync--log 'user \"Not logged in: %s.\" problem)"),
    (SYNC, 'loopback-by-prefix', '\\\\.[0-9]\\\\{1,3\\\\}\\\\\'" host))', '\\\\.[0-9]\\\\{1,3\\\\}" host))'),
    (SYNC, 'plain-http-leave-covers-any-scheme', '          ((equal scheme "https") nil)\n          ((not (equal scheme "http"))',
     '          ((or allow-plain (equal scheme "https")) nil)\n          ((not (equal scheme "http"))'),
    (SYNC, 'fresh-key-of-another-account-kept',
     "              ((techo-sync--other-account-p account)\n               (techo-sync--settle-key key key-id name) 'other-account)\n", ''),
    (SYNC, 'fresh-key-of-another-account-not-revoked',
     "               (techo-sync--settle-key key key-id name) 'other-account)", "               'other-account)"),
    (SYNC, 'stored-key-of-another-account-used',
     "     ((and stored (stringp account) (techo-sync--other-account-p account))",
     "     ((and stored (stringp account) nil)"),
    (SYNC, 'a-new-store-is-somebodys', "    (and own (not (equal own account)))))", "    (not (equal own account))))"),
    (SYNC, 'unstored-key-not-revoked', '      (let ((revoked (techo-sync--settle-key key key-id name)))',
     '      (let ((revoked nil))'),
    (SYNC, 'unowned-key-not-revoked', "               (techo-sync--settle-key key key-id name) 'account)", "               'account)"),
    (SYNC, 'unrevoked-key-not-named', '         (revoked (eql (plist-get answer :status) 200)))',
     '         (revoked (and answer t)))'),
    (SYNC, 'revoke-with-the-session-key', '                       "revoke" key)))\n         (revoked',
     '                       "revoke")))\n         (revoked'),
    (SYNC, 'key-sent-to-a-new-address',
     "  (and (equal techo-sync--key-server techo-sync-server) techo-sync--key))", "  techo-sync--key)"),
    (SYNC, 'address-change-unnoticed',
     "  (techo-sync--address-changed)\n  (when (and techo-sync--key (not techo-sync--out) (not techo-sync--hold))",
     "  (when (and techo-sync--key (not techo-sync--out) (not techo-sync--hold))"),
    (SYNC, 'sign-in-not-bound-to-its-address', "  (setq techo-sync--key key techo-sync--key-server techo-sync-server)",
     "  (setq techo-sync--key key)"),
    # M1b2: the key's life. A 401 ends the key for good (I12); the next key revokes what was left;
    # logout (I4); the keys listed and revoked; rotation (I7).
    (SYNC, 'a-401-keeps-the-key',
     "      (when (and session (eql (plist-get answer :status) 401))\n        (techo-sync--key-refused))\n", ''),
    (SYNC, 'refused-key-stays-in-the-store', "    (techo-sync--event #'techo-sync--key-dead)\n", ''),
    (SYNC, 'dead-key-not-left-for-revoking', "    (when user (techo-sync--leave-for-revoking user))\n", ''),
    (SYNC, 'dead-stored-key-sent-again',
     "         (not (member (car stored) (techo-sync-field :dead)))\n", ''),
    (SYNC, 'login-while-signed-in', "        ((techo-sync--session-key)\n         (techo-sync--log 'user \"Already logged in.\")",
     "        (nil\n         (techo-sync--log 'user \"Already logged in.\")"),
    (SYNC, 'owed-request-past-the-hold', "                (null techo-sync--key) techo-sync--hold", "                (null techo-sync--key)"),
    (SYNC, 'command-sends-with-no-key',
     "          ((not (or key (techo-sync--session-key))) '(:error signed-out))\n", ''),
    (SYNC, 'busy-rotation-tries-the-old-secret', "               ((eq (plist-get answer :error) 'busy) 'busy)\n", ''),
    (SYNC, 'login-reads-any-key',
     "(techo-sync--key-read (car address) (cdr address) user))))\n    ;; Decision I12",
     "(techo-sync--key-read (car address) (cdr address)))))\n    ;; Decision I12"),
    (SYNC, 'refused-stored-key-not-left', "     (techo-sync--leave-for-revoking (car stored))\n", ''),
    (SYNC, 'left-keys-not-revoked', "      (techo-sync--revoke-left key)\n", ''),
    (SYNC, 'unanswered-revoke-forgotten', "(when (or (memq status '(200 404))", "(when (or status"),
    (SYNC, 'unknown-key-stays-left', "(when (or (memq status '(200 404))", "(when (or (memq status '(200))"),
    (SYNC, 'own-key-revoked-by-a-login',
     "    (and (not (equal id (techo-sync-field :key-id)))\n         (techo-sync-account-id-p id)", "    (and (techo-sync-account-id-p id)"),
    (SYNC, 'replaced-key-not-left', "       (when (and old (not (equal old user)))", "       (when nil"),
    (SYNC, 'login-does-not-resume', "  (techo-sync--event #'techo-sync--resume-refused)\n", ''),
    (SYNC, 'login-resumes-only-notes',
     "  (when (equal (plist-get (techo-store-sync techo-sync--store) :stalled) \"401\")\n"
     "    (techo-sync--sync-take 'resume nil))\n", ''),
    (SYNC, 'logout-keeps-the-key-in-memory',
     "      ;; First, so that nothing more is sent with it.\n"
     "      (setq techo-sync--key nil techo-sync--key-server nil)\n",
     "      ;; First, so that nothing more is sent with it.\n"),
    (SYNC, 'logout-does-not-revoke',
     "             (revoked (and id (techo-sync-account-id-p id)", "             (revoked (and nil id (techo-sync-account-id-p id)"),
    (SYNC, 'unrevoked-logout-key-forgotten',
     "           (techo-sync--key-dead)\n           (when revoked", "           (techo-sync--key-dead)\n           (when t"),
    (SYNC, 'logout-leaves-the-key-in-the-store',
     "           (techo-sync--key-dead)\n           (when revoked", "           (when revoked"),
    (SYNC, 'logout-says-the-entry-is-gone',
     "             (left (and user (techo-sync--key-drop user))))", "             (left nil))"),
    (SYNC, 'logout-always-says-an-entry-stays', '         (if left (format "  The key is still', '         (if user (format "  The key is still'),
    (SYNC, 'pump-not-held',
     "  (when (and techo-sync--key (not techo-sync--out) (not techo-sync--hold))",
     "  (when (and techo-sync--key (not techo-sync--out))"),
    (SYNC, 'keys-first-page-only', "                more (and (stringp after) (< pages 100))", "                more nil"),
    (SYNC, 'keys-page-not-advanced', '(and after `(("after" ,after)))', 'nil'),
    (SYNC, 'own-key-revoked-by-its-id', "        ((equal key-id (techo-sync-field :key-id))\n         (techo-sync--log 'user \"That is this",
     "        (nil\n         (techo-sync--log 'user \"That is this"),
    (SYNC, 'revoke-takes-any-text', "        ((not (techo-sync-account-id-p key-id))\n         (techo-sync--log 'user \"That is no key ID.\") nil)\n", ''),
    (SYNC, 'any-revoke-answer-believed', "           (techo-sync--pump)\n           (eql status 200)))))",
     "           (techo-sync--pump)\n           (and status t)))))"),
    (SYNC, 'new-secret-not-held', "  (setq techo-sync--key secret)\n", ''),
    (SYNC, 'new-secret-over-the-old-entry', "        (new (techo-sync--next-user user)))", "        (new user))"),
    (SYNC, 'next-user-repeats', '            (1+ (max 1 (string-to-number (or (cadr parts) "1")))))))',
     '            (max 1 (string-to-number (or (cadr parts) "1"))))))'),
    (SYNC, 'rotated-user-not-recorded',
     "       (lambda () (techo-store-set-field techo-sync--store :key-user new)))", "       (lambda () nil))"),
    (SYNC, 'lost-rotation-not-tried', "               (t (techo-sync--try-old-secret))))", "               (t 'unknown)))"),
    (SYNC, 'refused-rotation-tries-the-old-secret', "               ((memq status '(400 403 404 409)) 'refused)\n", ''),
    # M1b3: the data directory and the login's wait.
    (SYNC, 'login-wait-not-checked', '      (if (techo-sync--login-wait address)\n',
     '      (if nil\n'),
    (SYNC, 'login-wait-not-kept', '        (when seconds (techo-sync--login-wait-keep address seconds))))\n',
     '        (ignore seconds)))\n'),
    (SYNC, 'login-wait-file-not-read', '                          (techo-sync-login-waits (buffer-string) now))',
     '                          (ignore now))'),
    (SYNC, 'login-wait-file-not-written', '              (rename-file temp file t))))',
     '              (ignore temp))))'),
    (SYNC, 'login-wait-any-address', '(concat (downcase (car address)) ":" (cdr address)))',
     '(progn (ignore address) "any"))'),
    (SYNC, 'login-wait-passed-still-waits', '                       (< now (cdr entry) (+ now techo-sync-login-wait-most 1)))',
     '                       (< (cdr entry) (+ now techo-sync-login-wait-most 1)))'),
    (SYNC, 'login-wait-far-off-kept', '                       (< now (cdr entry) (+ now techo-sync-login-wait-most 1)))',
     '                       (< now (cdr entry)))'),
    (SYNC, 'login-wait-loose-form', '                        (and (consp entry) (stringp (car entry))\n                             (integerp (cdr entry))))',
     '                        (consp entry))'),
    (SYNC, 'login-wait-improper-list', '    (and (proper-list-p form)\n         (seq-every-p',
     '    (and (listp form)\n         (seq-every-p'),
    (SYNC, 'login-wait-not-in-memory', '    (setq techo-sync--login-waits waits)\n',
     ''),
    (SYNC, 'login-wait-survives-reset', '(setq techo-sync--login-waits nil techo-sync-log nil',
     '(setq techo-sync-log nil'),
    (SYNC, 'login-wait-drops-other-servers', '                      (seq-remove (lambda (entry) (equal (car entry) name))\n                                  (techo-sync--login-waits-now))))',
     '                      nil))'),
    (SYNC, 'login-wait-shorter-wins', '              ((> (cdr entry) (cdr have)) (setcdr have (cdr entry))))))))',
     '              ((< (cdr entry) (cdr have)) (setcdr have (cdr entry))))))))'),
    (SYNC, 'data-dir-public', '              (with-file-modes #o700 (make-directory dir t)))',
     '              (with-file-modes #o755 (make-directory dir t)))'),
    (SYNC, 'login-wait-refused-dir-used', '       (not (techo-sync-data-dir-refusal techo-data-directory))\n',
     ''),
    (SYNC, 'login-wait-write-error-escapes', '      (error (techo-sync--log \'user "The login\'s wait is kept for this session \\\nonly: %s." (error-message-string err))))))',
     '      (error (signal (car err) (cdr err))))))'),
    (SYNC, 'login-wait-unkept-not-said', '            (when techo-data-directory\n              (techo-sync--log \'user "The login\'s wait is kept for this session \\\nonly: `techo-data-directory\' is %s."\n                               (techo-sync--data-dir-words\n                                (techo-sync--data-dir-why techo-data-directory))))',
     '            nil'),
    (SYNC, 'login-wait-not-told', "          (progn (techo-sync--log-login-wait address) 'waiting)",
     "          'waiting"),
    (SYNC, 'login-wait-seconds-not-told', "                ((and (eq outcome 'rate-limited) (techo-sync--login-wait address))\n                 (techo-sync--log-login-wait address))\n",
     ''),
    (SYNC, 'retry-after-zero-waits', '         (and (> seconds 0) (min seconds techo-sync-login-wait-most)))))',
     '         (min seconds techo-sync-login-wait-most))))'),
    (SYNC, 'retry-after-not-capped', '         (and (> seconds 0) (min seconds techo-sync-login-wait-most)))))',
     '         (and (> seconds 0) seconds))))'),
    (SYNC, 'retry-after-any-text', '       (string-match-p "\\\\`[0-9]+\\\\\'" value)\n',
     ''),
    # M4b7: the three below re-pointed into `techo-sync--marker-above' and `techo-sync--data-dir-why'.
    (SYNC, 'data-dir-remote-allowed', "  (if (file-remote-p data)\n      '(remote)\n",
     "  (if (ignore data)\n      '(remote)\n"),
    (SYNC, 'data-dir-marker-above-missed', "        (setq dir (and up (not (equal up dir)) up))))\n    found))\n\n(defun techo-sync--data-dir-why",
     "        (ignore up) (setq dir nil)))\n    found))\n\n(defun techo-sync--data-dir-why"),
    (SYNC, 'data-dir-dropbox-missed', '    (".dropbox" . techo-sync--dropbox-marker-p)\n', ''),
    (SYNC, 'old-secret-401-still-signed-in',
     "    (cond ((null techo-sync--key) 'signed-out)\n          ((eql status 200) 'unchanged)",
     "    (cond ((eql status 200) 'unchanged)"),
    (SYNC, 'old-secret-any-answer-works', "          ((eql status 200) 'unchanged)\n", "          (status 'unchanged)\n"),
    # M1b3b: the scope on disk. DATA/account read strictly and bound once; a first login makes the scope
    # after the account answers; before it, nothing opens and the person is told; a refused directory or
    # account file opens nothing.
    (SYNC, 'account-text-newline-unchecked', '(and (stringp text) (string-suffix-p "\\n" text)', '(and (stringp text)'),
    (SYNC, 'account-text-any-id', '(let ((id (substring text 0 -1)))\n         (and (techo-sync-account-id-p id) id))))',
     '(let ((id (substring text 0 -1)))\n         id)))'),
    (SYNC, 'scope-path-unchecked', '  (unless (techo-sync-account-id-p account)\n    (error "Techo: not an account ID: %S" account))\n',
     ''),
    (SYNC, 'account-unreadable-escapes', "      (file-error 'account-invalid))))", "      (wrong-number-of-arguments 'account-invalid))))"),
    (SYNC, 'account-read-as-invalid', "            (if id (list 'account id) 'account-invalid)))",
     "            (if nil (list 'account id) 'account-invalid)))"),
    (SYNC, 'bind-overwrites', "(progn (add-name-to-file temp file) 'bound)", "(progn (add-name-to-file temp file t) 'bound)"),
    (SYNC, 'bind-temp-left', '(when (and temp (file-exists-p temp)) (delete-file temp)))', '(ignore temp))'),
    (SYNC, 'bind-error-escapes', "      (error 'bind-failed))))", "      (wrong-number-of-arguments 'bind-failed))))"),
    (SYNC, 'bind-same-account-refused', "(if (equal named account) 'bound 'other-account)", "(if nil 'bound 'other-account)"),
    (SYNC, 'first-scope-not-bound', '(setq outcome (pcase (techo-sync--bind-account account)',
     "(setq outcome (pcase (progn (ignore account) 'bound)"),
    (STORE, 'scope-directory-public', '  (with-file-modes #o700 (make-directory dir t))\n  (techo-store--lock-take',
     '  (with-file-modes #o755 (make-directory dir t))\n  (techo-store--lock-take'),
    (SYNC, 'first-login-reads-a-stored-key', '         (stored (and user\n', '         (stored (and t\n'),
    (SYNC, 'first-scope-left-open', '      (when outcome (techo-sync--close)))', '      (when nil (techo-sync--close)))'),
    (SYNC, 'first-scope-key-not-settled', "               (techo-sync--settle-key key key-id name) refused)", "               refused)"),
    (SYNC, 'unstored-first-scope-left-open', '      (when (and first techo-sync--store) (techo-sync--close))\n', ''),
    (SYNC, 'first-scope-error-escapes', "          (error (techo-sync--log 'user \"The account's store could not be opened: %s.\"",
     "          (wrong-number-of-arguments (techo-sync--log 'user \"The account's store could not be opened: %s.\""),
    (SYNC, 'no-scope-opens-in-memory', '      (if (null techo-data-directory)',
     "      (if (or (null techo-data-directory) (eq (techo-sync--read-account) 'no-scope))"),
    (SYNC, 'not-open-not-said', "     (unless (eq (cadr why) 'lock-lost)", '     (unless t'),
    (SYNC, 'enrol-changes-the-buffer-first', ENROL_EVENT + ENROL_INSERT, ENROL_INSERT + ENROL_EVENT),
    (SYNC, 'push-opens-nothing', '(lambda () (techo-sync--open) (techo-sync--pump))', '(lambda () (techo-sync--pump))'),
    # Since M1c1 the poll's recovery needs the store it opens, so it goes with the open.
    # M2d1: re-pointed past the owed moves, which need it too.
    (SYNC, 'poll-opens-nothing',
     '  (techo-sync--open)\n  (techo-sync--recover-intents)\n  (techo-sync--said-sweep)\n',
     ''),
    (SYNC, 'data-dir-unchecked-at-open', "          (when refusal\n            (signal 'techo-sync-not-open (cons 'data-dir refusal)))",
     "          (when nil\n            (signal 'techo-sync-not-open (cons 'data-dir refusal)))"),
    (SYNC, 'account-file-not-named', '(format "Nothing opens: %s holds no account ID." (cadr why))',
     '"Nothing opens: the account file holds no account ID."'),
    # The M1b3b review's fix round: a key read only by the user the store names; a new key left for
    # revoking till it signs in; a scope that does not open says why; the scope's own account; no store,
    # no hook; quits held off during a save; the other-account sentence true.
    (SYNC, 'login-reads-a-key-the-store-does-not-name', '         (stored (and user\n', '         (stored (and scope\n'),
    (SYNC, 'new-key-not-left-for-revoking', '                (techo-sync--leave-new-key key-id)\n', ''),
    (SYNC, 'signed-in-key-left-for-revoking',
     '     (when (member user (techo-sync-field :revoke))\n'
     '       (techo-store-set-field techo-sync--store :revoke\n'
     '                              (remove user (techo-sync-field :revoke))))\n', ''),
    (SYNC, 'settled-key-left-for-revoking', '    (when (and revoked techo-sync--store)\n',
     '    (when (and nil techo-sync--store)\n'),
    (SYNC, 'login-not-open-unsaid',
     '(or (alist-get outcome techo-sync--login-messages)\n'
     '                                        ;; A reason no store opened.\n'
     '                                        (techo-sync--not-open-message (list outcome)))',
     '(alist-get outcome techo-sync--login-messages)'),
    (SYNC, 'login-lock-lost-told-twice',
     "                ;; Told when it was found (`techo-sync--lock-lost').\n                ((eq outcome 'lock-lost))\n", ''),
    (SYNC, 'scope-account-ignored', '(or techo-sync--scope (techo-sync-field :account))', '(techo-sync-field :account)'),
    (SYNC, 'save-hook-without-a-store', '             (not (file-remote-p buffer-file-name))\n             techo-sync--store)',
     '             (not (file-remote-p buffer-file-name))\n             t)'),
    (SYNC, 'quit-not-held-off', '  (let ((inhibit-quit t) (taken nil))', '  (let ((inhibit-quit nil) (taken nil))'),
    (SYNC, 'other-account-said-unsent', "another account's: none of this \\\naccount's work was sent with it.",
     "another account's; nothing was \\\nsent."),
    # The M1b3b second fix round: a new key the store cannot record is settled, dropped and marked, with
    # one plain sentence and no signal; settle-key copes with no store or one that cannot record; a
    # read-only buffer enrols nothing.
    (SYNC, 'record-failure-escapes', "            (error (techo-sync--log 'step \"The new key was not recorded: %s\"",
     "            (wrong-number-of-arguments (techo-sync--log 'step \"The new key was not recorded: %s\""),
    (SYNC, 'lost-lock-at-record-taken-as-a-store-fault',
     "            (techo-sync-not-open (cadr problem))\n            (error (techo-sync--log 'step \"The new key was not recorded",
     "            (error (techo-sync--log 'step \"The new key was not recorded"),
    (SYNC, 'failed-key-not-dropped', '        (when (and saved (techo-sync--key-drop key-id) (not revoked))',
     '        (when (and saved nil (not revoked))'),
    (SYNC, 'unrevoked-failed-key-not-marked', '          (techo-sync--mark-dead key-id)))', '          (ignore key-id)))'),
    (SYNC, 'settle-signals-on-a-store-that-cannot-record', '        (error nil)))\n    (if revoked',
     '        (wrong-number-of-arguments nil)))\n    (if revoked'),
    (SYNC, 'settle-reads-a-closed-store', '    (when (and revoked techo-sync--store)\n', '    (when revoked\n'),
    (SYNC, 'settle-removes-whatever-the-answer', '    (when (and revoked techo-sync--store)\n', '    (when techo-sync--store\n'),
    (SYNC, 'enrol-read-only-unchecked', '    (unless (equal new text) (barf-if-buffer-read-only))\n', ''),
    # M1c1: the worker's write intended in a commit before it, acknowledged only after its sync, and decided at
    # the open and at each poll; the restart leaves an intended file to that recovery; leftover temporaries.
    (SYNC, 'intent-not-committed',
     '                       (techo-sync--put-record id\n'
     '                                               (plist-put (copy-sequence copied)\n'
     '                                                          :intent intent))))',
     '                       nil))'),
    (SYNC, 'intent-before-and-after-swapped',
     "(list :before (plist-get read :hash)\n                           :after (techo-sync--node-hash record text)",
     "(list :after (plist-get read :hash)\n                           :before (techo-sync--node-hash record text)"),
    (SYNC, 'intent-without-its-mark',
     "                           :mark (or took (plist-get (techo-store-sync techo-sync--store)\n"
     "                                                     :synced))))\n             ;; The text the file held at a take",
     "                           :mark nil))\n             ;; The text the file held at a take"),
    (SYNC, 'recovery-labels-the-base-with-the-mark-now',
     '                   (plist-put :base-mark (plist-get intent :mark))',
     '                   (plist-put :base-mark\n'
     '                              (plist-get (techo-store-sync techo-sync--store) :synced))'),
    # M3c5's second review: re-pointed; a Task's acknowledgement takes the context it was written under.
    # M3c6's review: re-pointed; a write keeping the keyword agrees no bytes.
    (SYNC, 'acknowledgement-keeps-the-intent',
     '                               (plist-put :agreed-hash (and (not kept) hash))\n                               (plist-put :intent nil)\n',
     '                               (plist-put :agreed-hash (and (not kept) hash))\n'),
    (SYNC, 'unsynced-write-agreed',
     'the next poll tries again" (file-name-nondirectory file)))\n                   nil)',
     'the next poll tries again" (file-name-nondirectory file)))\n                   (nth 2 problem))'),
    (SYNC, 'recovery-not-at-open',
     '        (progn (techo-sync--restarted)\n               (techo-sync--recover-intents)\n',
     '        (progn (techo-sync--restarted)\n'),
    # M2d1: re-pointed past the owed moves.
    (SYNC, 'recovery-not-at-poll',
     '  (techo-sync--open)\n  (techo-sync--recover-intents)\n  (techo-sync--said-sweep)\n',
     '  (techo-sync--open)\n  (techo-sync--said-sweep)\n'),
    (SYNC, 'recovery-retires-nothing', '     ((equal hash (plist-get intent :before))\n',
     '     ((and nil (equal hash (plist-get intent :before)))\n'),
    (SYNC, 'recovery-acknowledges-nothing', '     ((equal hash (plist-get intent :after))\n',
     '     ((and nil (equal hash (plist-get intent :after)))\n'),
    # M2b3: re-pointed into `techo-sync--synced-again', where the recovery's sync moved.
    (SYNC, 'recovery-acknowledges-a-failed-sync',
     'name what (error-message-string problem)))\n           nil)))',
     'name what (error-message-string problem)))\n           t)))'),
    (SYNC, 'recovery-syncs-the-directory-alone', '(list real (file-name-directory real))',
     '(list (file-name-directory real))'),
    (SYNC, 'recovery-syncs-beside-the-link', "(let ((real (file-truename file)))\n        (funcall",
     "(let ((real file))\n        (funcall"),
    (SYNC, 'leftovers-beside-the-link',
     '(if (file-remote-p file) file (file-truename file))', 'file'),
    # M2b4: re-pointed past the words of what the intent writes, the same check.
    (SYNC, 'recovery-without-the-lock',
     '         (what (techo-sync--intent-what intent)))\n    (techo-sync--check-lock)\n',
     '         (what (techo-sync--intent-what intent)))\n'),
    # M2b4: both re-pointed to the words that name what the intent writes.
    (SYNC, 'recovery-takes-a-lost-lock-as-a-failure',
     "          (techo-sync-not-open (signal (car problem) (cdr problem)))\n"
     "          (error (techo-sync--say-once\n                  (cons 'intent id) 'user",
     "          (error (techo-sync--say-once\n                  (cons 'intent id) 'user"),
    (SYNC, 'recovery-stops-at-a-failure',
     "          (error (techo-sync--say-once\n                  (cons 'intent id) 'user",
     "          (wrong-number-of-arguments (techo-sync--say-once\n                  (cons 'intent id) 'user"),
    (SYNC, 'recovery-drops-silently',
     "      (techo-sync--log 'user \"%s changed after Techo began to write %s into it: that \\\n"
     "write is dropped%s\" name what\n",
     '      (ignore name what\n'),
    (SYNC, 'recovery-keeps-a-changed-intent',
     "      (techo-sync--put-record id (plist-put record :intent nil))\n"
     "      (techo-sync--log 'user \"%s changed after",
     "      (techo-sync--log 'user \"%s changed after"),
    # M5 G5: re-pointed; its recovery is its check.
    (SYNC, 'restart-names-an-intended-file',
     '         (when (or (plist-get record :intent) (plist-get record :promotion))\n',
     '         (when (plist-get record :promotion)\n'),
    # M2b4: re-pointed to the clause that now names what the intent writes.
    (SYNC, 'intent-told-as-a-change',
     "          ((techo-sync--open-buffer-problem file))\n          ((plist-get record :intent) (techo-sync--intent-words record))",
     "          ((techo-sync--open-buffer-problem file))\n          ((and nil (plist-get record :intent)) (techo-sync--intent-words record))"),
    # M5 G5: the leftovers go in the sweep of an open; these re-pointed.
    (SYNC, 'leftovers-not-removed',
     '          (techo-sync--remove-leftovers file (plist-get opening :dirs))\n', ''),
    (SYNC, 'leftovers-of-any-type',
     '(when (string-prefix-p "-" (file-attribute-modes (file-attributes file)))', '(when t'),
    (SYNC, 'leftovers-through-a-link',
     '(when (string-prefix-p "-" (file-attribute-modes (file-attributes file)))', '(when (file-regular-p file)'),
    (SYNC, 'leftovers-in-a-remote-directory', '    (unless (or (gethash dir searched) (file-remote-p dir))\n',
     '    (unless (gethash dir searched)\n'),
    (SYNC, 'leftover-failure-escapes',
     "          (error (techo-sync--log 'step \"%s, left by a write cut short, was not \\\n",
     "          (wrong-number-of-arguments (techo-sync--log 'step \"%s, left by a write cut short, was not \\\n"),
    (SYNC, 'leftover-unreadable-directory-escapes',
     "                      (error (techo-sync--log 'step \"%s was not searched for \\\n",
     "                      (wrong-number-of-arguments (techo-sync--log 'step \"%s was not searched for \\\n"),
    # M1c2: a cause that blocks the worker's write (a hard link, another owner, a read-only file or directory, in
    # that order, on the truename) stops the feed before the read and again before the intent; it is kept on the
    # record, only when it changes and under the lock, till the check passes or a write is acknowledged, and
    # named at the open. A newer auto-save file defers the write and keeps nothing (J10).
    (NOTE, 'blocked-hard-link-unchecked', "((> (file-attribute-link-number attributes) 1) 'file-hard-linked)",
     "(nil 'file-hard-linked)"),
    (NOTE, 'blocked-owner-unchecked', "((not (eql (file-attribute-user-id attributes) (user-uid))) 'file-owner)",
     "(nil 'file-owner)"),
    (NOTE, 'blocked-read-only-file-unchecked', "((not (file-writable-p real)) 'file-unwritable)",
     "(nil 'file-unwritable)"),
    (NOTE, 'blocked-read-only-directory-unchecked',
     "((not (file-writable-p (file-name-directory real)))\n           'directory-unwritable)",
     "(nil\n           'directory-unwritable)"),
    (NOTE, 'blocked-owner-before-the-link',
     "          ((> (file-attribute-link-number attributes) 1) 'file-hard-linked)\n"
     "          ((not (eql (file-attribute-user-id attributes) (user-uid))) 'file-owner)\n",
     "          ((not (eql (file-attribute-user-id attributes) (user-uid))) 'file-owner)\n"
     "          ((> (file-attribute-link-number attributes) 1) 'file-hard-linked)\n"),
    (NOTE, 'blocked-judged-on-the-link',
     "(real (file-truename (file-name-unquote file)))\n         (attributes (file-attributes real 'integer))",
     "(real (expand-file-name (file-name-unquote file)))\n         (attributes (file-attributes real 'integer))"),
    (NOTE, 'auto-save-of-any-age', '(and (file-newer-than-file-p auto-save file) auto-save)',
     '(and (file-exists-p auto-save) auto-save)'),
    (NOTE, 'auto-save-beside-the-file',
     '(let ((buffer-file-name file))\n                        (make-auto-save-file-name))',
     '(concat (file-name-directory file) "#" (file-name-nondirectory file) "#")'),
    # M3b3b round 2: re-pointed; the file is judged with the node to write.
    (SYNC, 'blocked-unchecked-before-the-read',
     '(problem (or (techo-sync--file-problem record nil node)\n                      (techo-sync--write-problem id record))))',
     '(problem (techo-sync--file-problem record nil node)))'),
    # M3b3b round 2: re-pointed; the file is judged with the node to write.
    # M3c5's third review: re-pointed; the write is judged on the read it is made from.
    (SYNC, 'blocked-unchecked-before-the-intent',
     '(problem (or (techo-sync--file-problem record took node read)\n                      (techo-sync--write-problem id record)))\n',
     '(problem (techo-sync--file-problem record took node read))\n'),
    (SYNC, 'blocked-not-kept',
     '      (techo-sync--put-record id\n'
     '                              (plist-put (copy-sequence record) :blocked reason)))',
     '      (ignore id))'),
    (SYNC, 'blocked-written-every-time', '    (unless (eq reason (plist-get record :blocked))\n', '    (unless nil\n'),
    (SYNC, 'blocked-never-dropped', '    (unless (eq reason (plist-get record :blocked))\n',
     '    (unless (or (null reason) (eq reason (plist-get record :blocked)))\n'),
    (SYNC, 'blocked-kept-without-the-lock',
     '    (unless (eq reason (plist-get record :blocked))\n      (techo-sync--check-lock)\n',
     '    (unless (eq reason (plist-get record :blocked))\n'),
    (SYNC, 'blocked-dropped-without-the-lock',
     '    (unless (eq reason (plist-get record :blocked))\n      (techo-sync--check-lock)\n',
     '    (unless (eq reason (plist-get record :blocked))\n      (when reason (techo-sync--check-lock))\n'),
    (SYNC, 'acknowledgement-keeps-the-block', '                   (plist-put :blocked nil)\n                               ;; A restored',
     '                   ;; A restored'),
    (SYNC, 'blocked-not-named-at-the-open',
     "         (when (plist-get record :blocked)\n           (techo-sync--log 'user",
     "         (when nil\n           (techo-sync--log 'user"),
    (SYNC, 'blocked-words-without-the-reason', '(format "%s %s [%s]: %s, then poll again"',
     '(format "%s %s%.0s: %s, then poll again"'),
    # M3c8b's review: re-pointed; the block and the auto-save are judged in one function, which
    # every worker's write asks, a promotion's too.
    (SYNC, 'auto-save-unchecked', '  (let ((auto-save (techo-note-newer-auto-save file)))\n    (cond (reason',
     '  (let ((auto-save nil))\n    (cond (reason'),
    (SYNC, 'auto-save-told-before-the-block',
     '    (cond (reason (techo-sync--blocked-words file reason))\n          (auto-save',
     '    (cond ((and (not auto-save) reason) (techo-sync--blocked-words file reason))\n          (auto-save'),
    (SYNC, 'auto-save-kept-as-a-block', '         (reason (techo-note-blocked file)))\n    (unless',
     "         (reason (or (techo-note-blocked file)\n"
     "                     (and (techo-note-newer-auto-save file) 'file-auto-saved))))\n    (unless"),
    # M1d2: a create being sent stalls at the models' budget, every request of the frozen create counted;
    # the stall names that count; the backoff between resends doubles with it. The shell's cap is gone.
    (SYNC, 'create-budget-spent-late', "(when (>= sends techo-sync-attempt-budget) (add 'budget-spent)))",
     "(when (> sends techo-sync-attempt-budget) (add 'budget-spent)))"),
    (SYNC, 'create-being-sent-never-spent', "(when (>= sends techo-sync-attempt-budget) (add 'budget-spent)))",
     "(when (and (>= sends techo-sync-attempt-budget)\n"
     "                      (not (eq (plist-get record :state) 'creating)))\n"
     "             (add 'budget-spent)))"),
    (SYNC, 'create-stall-said-as-a-spent-budget', "                            (eq (plist-get record :stage) 'creating)\n",
     "                            (eq (plist-get record :stage) 'never)\n"),
    (SYNC, 'create-stall-unanswered-after-answered-reads', "                            (plist-get record :may-have-landed))\n",
     "                            t)\n"),
    (SYNC, 'create-stall-count-off-by-one', 'resume to try again" (or (plist-get record :sends) 0)))',
     'resume to try again" (1- (or (plist-get record :sends) 0))))'),
    (SYNC, 'create-backoff-uncounted',
     '(techo-sync--backoff-delay\n                         (or (plist-get record :sends) 1))))',
     '(techo-sync--backoff-delay 1)))'),
    # M1d4: a survivor of the third blind set: the request log is bounded as the log is.
    (SYNC, 'sync-requests-log-unbounded', '              (techo-sync--bounded\n               (cons (list :label label',
     '              (identity\n               (cons (list :label label'),
    # M1d3a: the sync's facts and values, held to every step of the models' named traces
    # (test/techo-sync-trace-test.el); one per fact family and value helper, written for that file.
    (SYNC, 'trace-first-mark-not-new', "          ((not (equal mark (plist-get sync :synced))) '(mark-new)))))",
     "          ((and (plist-get sync :synced) (not (equal mark (plist-get sync :synced)))) '(mark-new)))))"),
    (SYNC, 'trace-first-mark-by-the-marks-left', "((null (plist-get sync :synced)) '(mark-first))",
     "((null (plist-get sync :left)) '(mark-first))"),
    (SYNC, 'trace-sync-budget-counts-rounds', "  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)",
     "  (and (>= (or (plist-get sync :round) 0) techo-sync-attempt-budget)"),
    (SYNC, 'trace-sync-round-not-counted', "('write-sync-round (put :round (1+ (or (plist-get sync :round) 0))))",
     "('write-sync-round (put :round 1))"),
    (SYNC, 'trace-left-forgets-the-old-marks',
     "                     (append (list (plist-get sync :suspect) (plist-get sync :synced))\n"
     "                             (plist-get sync :left))))",
     "                     (append (list (plist-get sync :suspect) (plist-get sync :synced))\n"
     "                             nil)))"),
    (SYNC, 'trace-unanswered-stall-read-as-due', "        ((plist-get sync :stalled) 'stalled)",
     "        ((equal (plist-get sync :stalled) \"401\") 'stalled)\n        ((plist-get sync :stalled) 'due)"),
    # M1d3b: the create's facts and values, held to every step of the models' named traces
    # (test/techo-create-trace-test.el); one per fact family and value helper, written for that file.
    (SYNC, 'trace-create-held-forgotten', "      (when (plist-get record :held) (add 'held))\n      (pcase event\n        ('save",
     "      (pcase event\n        ('save"),
    (SYNC, 'trace-create-refused-differs-never', "('save (when (and (plist-get record :refused)",
     "('save (when (and nil (plist-get record :refused)"),
    (SYNC, 'trace-create-stage-fact-from-the-state', """('resume (add (intern (format "stage-%s" (plist-get record :stage)))))""",
     """('resume (add (intern (format "stage-%s" (plist-get record :state)))))"""),
    (SYNC, 'trace-create-budget-left-one-late', "(when (< sends (1- techo-sync-attempt-budget)) (add 'budget-left))",
     "(when (< sends techo-sync-attempt-budget) (add 'budget-left))"),
    (SYNC, 'trace-503-may-have-applied', "    (or (memq status '(500 504))",
     "    (or (memq status '(500 503 504))"),
    (SYNC, 'trace-create-mark-none-without-a-restore',
     "(when (and (eq event 'restored) (null mark)) (push 'mark-none facts))", "(when (null mark) (push 'mark-none facts))"),
    (SYNC, 'trace-create-no-node-for-any-head', "(when (eq (plist-get record :head) 'none) (add 'no-node))",
     "(when (plist-get record :head) (add 'no-node))"),
    (SYNC, 'trace-create-own-without-a-frozen-create', "(when (and frozen rid (equal sent rid)) (add 'own))",
     "(when (and rid (equal sent rid)) (add 'own))"),
    (SYNC, 'trace-create-other-open-always',
     "(when (cl-find-if (lambda (g) (not (equal (plist-get g :rid)\n"
     "                                                      (plist-get (car open) :rid))))\n                              open)",
     "(when open"),
    (SYNC, 'trace-create-count-kept-at-a-quiet-step',
     '                      0)))\n      ;; The answers that came without the echo',
     '                      (or (plist-get old :sends) 0))))\n      ;; The answers that came without the echo'),
    (SYNC, 'trace-create-ids-forgotten',
     "(put :ids (append (plist-get old :ids)\n                             (list (techo-sync--need context :rid-new)))))",
     "(put :ids (list (techo-sync--need context :rid-new))))"),
    (SYNC, 'trace-create-frozen-from-the-context', "('set-frozen (put :frozen (plist-get old :save))",
     "('set-frozen (put :frozen (plist-get context :value))"),
    (SYNC, 'trace-create-final-412-outcome-unnamed',
     "((and (eq event 'precondition-failed) (memq 'live facts))\n           (cons sent 'never))",
     "((and (eq event 'precondition-failed) (memq 'live facts))\n           (cons sent nil))"),
    (SYNC, 'trace-create-tag-ack-stored-as-raw',
     "                                      (plist-get (techo-sync--answer-node event json)\n"
     "                                                 :tags))))",
     "                                      (plist-get (techo-sync--sent old)\n"
     "                                                 :tags))))"),
    (SYNC, 'trace-create-stall-stage-always-creating', "((eq (plist-get record :machine) 'create) state)",
     "((eq (plist-get record :machine) 'create) 'creating)"),
    (SYNC, 'trace-create-404-head-unwritten', "    ('not-found 'none)", "    ('not-found nil)"),
    # M1d3b2: a named step finds a landed ID on a purged node now (a held lookup's hit).
    (SYNC, 'trace-create-purged-landing-head-none', "    ('found (or (techo-sync--answer-node 'found json) 'gone))",
     "    ('found (or (techo-sync--answer-node 'found json) 'none))"),
    (SYNC, 'trace-create-refusal-code-is-the-status',
     "                (or (alist-get 'code json)\n                    (plist-get (plist-get context :answer) :status))))",
     "                (or nil\n                    (plist-get (plist-get context :answer) :status))))"),
    # M3d2's review: re-pointed; the replay's body is what its request put on the wire.
    (SYNC, 'trace-create-replay-base-without-the-body',
     "(thread-first (techo-sync--node (alist-get 'node json))\n                           (plist-put :body (car sent))\n",
     "(thread-first (techo-sync--node (alist-get 'node json))\n"),
    (SYNC, 'trace-create-unmarked-for-a-marked-412', "(and (eq event 'restored) (null (techo-http-mark answer))\n       (or",
     "(and (eq event 'restored)\n       (or"),
    # M1d3b's review: a head with the outcome known reads as Decide; the set-aside judgement, taken out of the
    # answer's handler; a node as the shell keeps it, built from the answer.
    (SYNC, 'trace-create-decide-never-reached',
     "            (when (and frozen outcome)\n              (add 'outcome-known)",
     "            (when (and frozen nil)\n              (add 'outcome-known)"),
    (SYNC, 'trace-create-set-aside-by-the-sync-alone',
     "  (cl-intersection '(syncing mark-old mark-new)\n                   (techo-sync--note-mark-facts sync answer event)))",
     "  (plist-get sync :suspect))"),
    # M1d3c: the held lookup's outcome, as the create writes it (the upload's steps that write it write the
    # base first, which the shell cannot, so only the create's replay compares it).
    (SYNC, 'trace-create-held-unknown-outcome-unnamed',
     "           ;; Rule 5: the held request's own lookup, under the new mark.\n           (cons sent 'never))",
     "           ;; Rule 5: the held request's own lookup, under the new mark.\n           (cons sent nil))"),
    (SYNC, 'trace-create-node-without-its-state', "(list :id (get 'id) :kind (get 'kind) :state (get 'state)",
     "(list :id (get 'id) :kind (get 'kind) :state nil"),
    # M1d3c: the upload's facts and values, held to every step of the models' named traces
    # (test/techo-upload-trace-test.el); one per fact family and value helper, written for that file.
    # The upload's facts: those every event reads.
    (SYNC, 'trace-upload-held-forgotten',
     "      (when (plist-get record :held) (add 'held))\n      (when (and (plist-get sync :suspect)\n",
     "      (when (and (plist-get sync :suspect)\n"),
    # A save; a send falling due; a timeout; a resume; a restore learnt.
    # M3a1: re-pointed past the TECHO_AT a `save' now writes too; judged on the old save, as before.
    (SYNC, 'trace-upload-refused-differs-on-the-old-save',
     "(after (plist-put (copy-sequence save) key (plist-get new key)))\n"
     "                (after (if (eq event 'save) (plist-put after :props (plist-get new :props))\n"
     "                         after)))",
     '(after save))'),
    (SYNC, 'trace-upload-ack-kept-never', "(when (and (eq event 'save-tags) (plist-get record :tag-ack)",
     "(when (and nil (eq event 'save-tags) (plist-get record :tag-ack)"),
    (SYNC, 'trace-upload-recover-frozen-never', "        ('recover\n         (when attempt (add 'frozen))",
     "        ('recover\n         (when nil (add 'frozen))"),
    (SYNC, 'trace-upload-recover-settle-dropped', "         (cond ((eq (plist-get record :state) 'looking)\n                (dolist (fact (techo-sync--settle-facts",
     "         (cond ((and nil (eq (plist-get record :state) 'looking))\n                (dolist (fact (techo-sync--settle-facts"),
    (SYNC, 'trace-upload-recover-budget-ignored', "               (budget (add 'budget-spent))))\n        ('canonical-write",
     "               (nil (add 'budget-spent))))\n        ('canonical-write"),
    (SYNC, 'trace-upload-resume-settles-on-the-old-count',
     '                          record (plist-get record :given-up) (plist-get record :head) 0\n',
     '                          record (plist-get record :given-up) (plist-get record :head) nil\n'),
    (SYNC, 'trace-upload-restore-budget-ignored',
     "         (when attempt (add 'frozen))\n         (when budget (add 'budget-spent)))\n        ('apply",
     "         (when attempt (add 'frozen)))\n        ('apply"),
    # An answer's facts.
    (SYNC, 'trace-upload-live-in-any-state',
     "      (when (and attempt (techo-sync--live-p record context)\n"
     "                 (memq (plist-get record :state)\n"
     "                       '(waiting checking fetching looking)))",
     '      (when (and attempt (techo-sync--live-p record context))'),
    (SYNC, 'trace-upload-200-to-a-put-unnamed', "                          ((eq kind 'put) 'applied)))",
     "                          ((eq kind 'create) 'applied)))"),
    (SYNC, 'trace-upload-unmarked-for-a-stale-base',
     '           (equal (plist-get record :base-mark) (plist-get sync :synced)))))', '           t)))'),
    (SYNC, 'trace-upload-own-write-of-any-outcome',
     "      (when (and outcome attempt (equal (car outcome) (plist-get attempt :rid)))\n        (add 'own-write))",
     "      (when outcome\n        (add 'own-write))"),
    (SYNC, 'trace-upload-acknowledged-by-the-frozen-request', "                 (sender (if own (plist-get attempt :value)\n",
     "                 (sender (if t (plist-get attempt :value)\n"),
    (SYNC, 'trace-upload-replay-version-at-any-revision',
     "                            (and node (eql (plist-get node :revision) r)\n",
     "                            (and node\n"),
    (SYNC, 'trace-upload-purged-never', "            (if (null node)\n                (add 'purged)", "            (if nil\n                (add 'purged)"),
    (SYNC, 'trace-upload-own-by-any-id', '(own (and attempt (equal sent (plist-get attempt :rid))))', '(own attempt)'),
    (SYNC, 'trace-upload-no-news-strictly-below', '(when (or (and base r (<= r (plist-get base :revision)))',
     '(when (or (and base r (< r (plist-get base :revision)))'),
    (SYNC, 'trace-upload-at-revision-always', "(when (eql (plist-get node :revision) r) (add 'at-revision))", "(add 'at-revision)"),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'trace-upload-refusal-cleared-by-its-id-alone',
     '                                 (or (equal (plist-get refused :rid) sent)\n                                     (techo-sync--at-base-p save node ack\n                                                            (plist-get record :props-ack))))',
     '                                 (equal (plist-get refused :rid) sent))'),
    (SYNC, 'trace-upload-at-rest-refusal-stands-never', '                  (when (and kept version\n',
     '                  (when (and nil kept version\n'),
    # M3b4a: re-pointed; a replace's parent is not judged.
    (SYNC, 'trace-upload-holds-attempt-always',
     "        (when (and attempt (techo-sync--holds save (plist-get attempt :value) t))\n          (add 'holds-attempt))",
     "        (when attempt\n          (add 'holds-attempt))"),
    # The give-up rule's settle.
    (SYNC, 'trace-upload-settle-budget-ignored',
     "      (when (and attempt (>= sends techo-sync-attempt-budget)) (add 'budget-spent))\n      (cond ((cl-some",
     "      (cond ((cl-some"),
    (SYNC, 'trace-upload-settle-unknown-is-landed', "      (cond ((cl-some (lambda (g) (natnump (plist-get g :landed))) given-up)",
     "      (cond ((cl-some (lambda (g) (plist-get g :landed)) given-up)"),
    (SYNC, 'trace-upload-settle-held-open-never', "            ((and held (null outcome)) (add 'held-open))",
     "            ((and nil held (null outcome)) (add 'held-open))"),
    (SYNC, 'trace-upload-held-never-of-any-outcome', "                          (equal outcome (cons (plist-get attempt :rid) 'never)))",
     '                          outcome)'),
    # The reads' facts: the head, a fault, a lookup.
    (SYNC, 'trace-upload-head-acknowledgment-unread',
     "      (when (and (memq event '(head revision)) attempt\n                 (techo-sync--holds-tags-otherwise",
     "      (when (and nil (memq event '(head revision)) attempt\n                 (techo-sync--holds-tags-otherwise"),
    (SYNC, 'trace-upload-fault-while-looking-unsettled',
     "       ((and (eq event 'fault) (eq state 'looking))\n        (settle given-up (plist-get record :head)))",
     "       ((and nil (eq event 'fault) (eq state 'looking))\n        (settle given-up (plist-get record :head)))"),
    (SYNC, 'trace-upload-asked-held-with-an-id-to-ask', '             (null (techo-sync--pending given-up)))\n        ;; Rule 5',
     '             t)\n        ;; Rule 5'),
    (SYNC, 'trace-upload-lookup-budget-ignored',
     "                  (when budget (add 'budget-spent)))\n"
     "              (settle (techo-sync--given-up-asked given-up asked)",
     "                  nil)\n"
     "              (settle (techo-sync--given-up-asked given-up asked)"),
    (SYNC, 'trace-upload-not-so-far-id-kept',
     "  (cl-remove (plist-get asked :rid) given-up\n"
     "             :key (lambda (g) (plist-get g :rid)) :test #'equal))",
     '  given-up)'),
    # The upload's values.
    (SYNC, 'trace-upload-freeze-if-match-unread',
     '                      :if-match (plist-get (plist-get old :base) :revision)\n',
     '                      :if-match nil\n'),
    (SYNC, 'trace-upload-freeze-mark-is-the-synced',
     '                      :mark (plist-get old :base-mark)\n', '                      :mark synced\n'),
    (SYNC, 'trace-upload-freeze-forgets-the-node-as-it-was',
     '                        :was (plist-get old :base)))))\n', '                        :was nil))))\n'),
    (SYNC, 'trace-upload-generation-not-counted', "('write-generation (put :generation (1+ (or (plist-get old :generation) 0))))",
     "('write-generation (put :generation 1))"),
    (SYNC, 'trace-upload-title-saved-as-the-body', "('write-title (setq record (techo-sync--save-field record context :title)))",
     "('write-title (setq record (techo-sync--save-field record context :body)))"),
    (SYNC, 'trace-upload-rule-5-base-unread',
     "         (memq 'as-it-was facts) (memq 'live facts)\n         (plist-get record :head))))",
     "         (memq 'as-it-was facts) (memq 'live facts)\n         nil)))"),
    (SYNC, 'trace-upload-found-at-revision-1', "           (cons sent (if create 1 (alist-get 'revision json))))",
     "           (cons sent (if t 1 (alist-get 'revision json))))"),
    # M3b3: re-pointed; a create's given-up ID keeps its parent too.
    (SYNC, 'trace-upload-given-up-without-its-if-match',
     '                                     :if-match (plist-get (plist-get record :attempt)\n                                                          :if-match)\n',
     '                                     :if-match nil\n'),
    (SYNC, 'trace-upload-found-keeps-the-given-up', "          ((and (eq event 'found) (memq 'live facts)) nil)",
     "          ((and (eq event 'found) (memq 'live facts)) given-up)"),
    (SYNC, 'trace-upload-kept-forgets-the-earlier',
     '           (put :kept (append (plist-get old :kept)\n                              (list (plist-get old :attempt)))))',
     '           (put :kept (list (plist-get old :attempt))))'),
    (SYNC, 'trace-upload-refused-without-its-id', '                               :rid (plist-get context :rid-sent))))',
     '                               :rid nil)))'),
    (SYNC, 'trace-upload-stall-stage-of-a-lookup', "               (t 'looking)))\n        (t state)))", "               (t state)))\n        (t state)))"),
    (SYNC, 'trace-upload-stall-stage-of-a-rule-1-read', "         (cond ((memq 'as-it-was facts) 'waiting)",
     "         (cond ((memq 'as-it-was facts) 'checking)"),
    (SYNC, 'trace-upload-hold-never-released', "('clear-held (put :held nil))", "('clear-held nil)"),
    (SYNC, 'trace-upload-attempt-never-cleared', "('clear-attempt (put :attempt nil))", "('clear-attempt nil)"),
    (SYNC, 'trace-upload-head-never-cleared', "('clear-head (put :head nil))", "('clear-head nil)"),
    (SYNC, 'trace-upload-landing-never-in-doubt', "('set-may-have-landed (put :may-have-landed t))", "('set-may-have-landed nil)"),
    # M1d3c's review: a judgement the decide exception once excused, a value the landing exception once excused,
    # three guards held by direct specs now, and the drop of a given-up request's record with its ID.
    (SYNC, 'trace-upload-own-replay-past-r-outcome-unwritten',
     "    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))\n           (cons sent (alist-get 'revision json)))",
     "    (cond ((and (memq event '(created applied replayed)) (memq 'own facts)\n"
     "                (or (not (eq event 'replayed)) (memq 'at-revision facts)))\n           (cons sent (alist-get 'revision json)))"),
    (SYNC, 'trace-upload-replay-past-r-budget-ignored',
     "                  (when budget (add 'budget-spent))))\n               ((and given (eq (plist-get record :state) 'looking))",
     "                  nil))\n               ((and given (eq (plist-get record :state) 'looking))"),
    (SYNC, 'trace-upload-stall-stage-after-a-412', "        ((memq event '(precondition-failed revision)) 'checking)",
     "        ((memq event '(precondition-failed revision)) 'waiting)"),
    (SYNC, 'kept-outlives-its-id', "      (when (plist-get record :kept)\n        (let ((rids", "      (when nil\n        (let ((rids"),
    # M1d6: a save that only reorders the tags keeps the acknowledgment held, as the models' `save_tags' does.
    (SYNC, 'reorder-drops-the-acknowledgment', "                  (put :tag-ack (plist-get old :tag-ack)))",
     "                  (put :tag-ack nil))"),
    # Only with `ack-kept': no row writes `set-tag-ack' on a tag save without it, so only a pure spec meets this.
    (SYNC, 'reorder-keeps-the-acknowledgment-without-ack-kept',
     "(cond ((and (eq event 'save-tags) (memq 'ack-kept facts))", "(cond ((eq event 'save-tags)"),
    # The regenerated rows a reorder with an acknowledgment held stands on while a request is out, while
    # Refused, and in a hold: each removed, or its behaviour changed.
    (MACHINE, 'reorder-while-a-put-is-out-row-drops-the-acknowledgment',
     '     (waiting save-tags ((not held) (not refused-differs) ack-kept) waiting\n'
     '              (set-tag-ack write-generation write-tags))\n',
     '     (waiting save-tags ((not held) (not refused-differs) ack-kept) waiting\n'
     '              (clear-tag-ack write-generation write-tags))\n'),
    (MACHINE, 'reorder-while-held-reading-the-node-row-removed',
     '     (checking save-tags (base-mark-stale held (not refused-differs) ack-kept)\n'
     '               checking\n'
     '               (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-while-held-looking-row-drops-the-acknowledgment',
     '     (looking save-tags (base-mark-stale held (not refused-differs) ack-kept)\n'
     '              looking\n'
     '              (set-tag-ack write-generation write-tags))\n',
     '     (looking save-tags (base-mark-stale held (not refused-differs) ack-kept)\n'
     '              looking\n'
     '              (clear-tag-ack write-generation write-tags))\n'),
    (MACHINE, 'reorder-while-refused-row-leaves-refused',
     '     (refused save-tags ((not base-mark-stale) (not held) (not refused-differs)\n'
     '                         ack-kept) refused\n',
     '     (refused save-tags ((not base-mark-stale) (not held) (not refused-differs)\n'
     '                         ack-kept) idle\n'),
    # The row a reorder at rest stands on, after the create's hand-off or with the base read before the mark
    # synced to (a restore learnt): removed, or its acknowledgment dropped.
    (MACHINE, 'reorder-at-rest-row-removed',
     '     (idle save-tags ((not held) (not refused-differs) ack-kept) idle\n'
     '           (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-at-rest-row-drops-the-acknowledgment',
     '     (idle save-tags ((not held) (not refused-differs) ack-kept) idle\n'
     '           (set-tag-ack write-generation write-tags))\n',
     '     (idle save-tags ((not held) (not refused-differs) ack-kept) idle\n'
     '           (clear-tag-ack write-generation write-tags))\n'),
    # M2a1a: a Note that cannot take a change holds only itself. Its record keeps the highest revision known to
    # wait and why (`:behind'), under the lock, committed only when it changes and before the page's cursor; the
    # person is told when the words change; the feed goes on. Each poll judges a Note behind again, reads the ready
    # ones once before the page (a kept poll's after its page), and passes over one no longer behind. A base that
    # reaches the revision settles it: a step's, an acknowledgement's; the hand-off carries it. A node null or a
    # read's 404 marks the Note gone, under the lock, and a gone Note is neither tried nor given its items; link
    # items are passed over (an op the guide does not list stopped the whole feed until M2a1b).
    (SYNC, 'behind-not-kept',
     '        (techo-sync--put-record id (plist-put record :behind behind)))',
     '        (ignore id))'),
    # M3a4: re-pointed past `techo-sync--untrashed', which tells as it does.
    (SYNC, 'behind-stops-the-feed',
     "      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)\n                       \"%s is behind",
     "      (techo-sync--feed-stop why)\n      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)\n                       \"%s is behind"),
    (SYNC, 'behind-item-stops-the-feed', "              ('behind (techo-sync--fall-behind\n",
     "              ('behind (setq done t) (techo-sync--feed-stop (cdr action)) (ignore\n"),
    # M2d1: re-pointed past the change of state alone, judged first.
    # M3b3b round 2: re-pointed; the Note behind keeps the parent the node is under.
    (SYNC, 'behind-before-the-read-ends-the-page',
     '          (problem (techo-sync--fall-behind id (plist-get node :revision) problem nil node)\n                   nil)',
     '          (problem (techo-sync--fall-behind id (plist-get node :revision) problem nil node)\n                   t)'),
    # M3c8c: re-pointed; a Task made elsewhere is read, and goes on, as a Note is.
    (SYNC, 'behind-read-does-not-go-on', '""))))))\n        (techo-sync--feed-go-on)))))',
     '""))))))\n        nil))))'),
    # M3b3b round 2: re-pointed into the `let*' that also keeps the parent shown.
    (SYNC, 'behind-revision-not-the-highest',
     '(newest (max (or revision 0) (or (plist-get behind :revision) 0) (or tried 0)))',
     '(newest (or revision (plist-get behind :revision) tried))'),
    (SYNC, 'behind-failed-read-forgets-its-revision', '             id revision\n', '             id nil\n'),
    (SYNC, 'behind-kept-without-the-lock',
     '      (unless (equal behind old)\n        (unless techo-sync--in-event (techo-sync--check-lock))\n',
     '      (unless (equal behind old)\n'),
    (SYNC, 'behind-written-every-time', '      (unless (equal behind old)\n', '      (progn\n'),
    (SYNC, 'behind-told-every-time', "(if (equal why (plist-get old :why)) 'step 'user)\n                       \"%s is behind",
     "'user\n                       \"%s is behind"),
    # M2d1: re-pointed past the record found by the name before a trash.
    (SYNC, 'behind-words-not-said', '(let ((record (and techo-sync--store (techo-sync--node-at file))))',
     '(let ((record (and nil (techo-sync--node-at file))))'),
    (SYNC, 'catch-up-never-judged', '  (techo-sync--judge-behind)\n  (techo-sync--pump))', '  (techo-sync--pump))'),
    # M3e5: re-pointed; a folder's child held from its re-check alone is not behind.
    (SYNC, 'catch-up-not-judged-first', '                  (cond ((not why) (push id ready))\n',
     '                  (cond (t (push id ready))\n'),
    (SYNC, 'catch-up-never-read', '    (cond (id (techo-sync--read-node id', '    (cond (nil (techo-sync--read-node id'),
    # The review's mE: only a forgotten Note passed over, not one caught up since the judge.
    (SYNC, 'catch-up-reads-a-note-no-longer-behind', '        (when (and (not asked) (techo-sync-catch-up-p record))\n          (let ((hold',
     '        (when (and (not asked) record)\n          (let ((hold'),
    # M3c8c: re-pointed; the Tasks made elsewhere to read are kept beside.
    (SYNC, 'catch-up-dropped-by-a-kept-poll', '                :catch-up (plist-get techo-sync--feed :catch-up)\n',
     '                :catch-up nil\n'),
    (SYNC, 'catch-up-read-without-its-generation',
     '          (setq techo-sync--feed (plist-put techo-sync--feed :generation generation))',
     '          (ignore generation)'),
    (SYNC, 'behind-never-settled',
     '    (when (and behind (plist-get behind :revision) (>= revision (plist-get behind :revision)))',
     '    (when (and nil behind (plist-get behind :revision) (>= revision (plist-get behind :revision)))'),
    (SYNC, 'behind-settled-only-past-the-revision',
     '    (when (and behind (plist-get behind :revision) (>= revision (plist-get behind :revision)))',
     '    (when (and behind (plist-get behind :revision) (> revision (plist-get behind :revision)))'),
    # M3c6's review: re-pointed; the acknowledgement names the node.
    (SYNC, 'behind-not-settled-by-an-acknowledgement',
     '                               (plist-put :base node)\n'
     '                               (techo-sync-behind-settled)\n',
     '                               (plist-put :base node)\n'),
    (SYNC, 'behind-not-settled-by-a-step', '    (list (techo-sync-behind-settled record) (nreverse sends))))',
     '    (list record (nreverse sends))))'),
    # M3c4: re-pointed; both hand-offs carry the keys of one constant.
    # M3c8c: re-pointed; a write intent is carried too.
    (SYNC, 'behind-not-carried-at-the-hand-off', "  '(:intent :behind :gone :shape :context :conflict",
     "  '(:intent :gone :shape :context :conflict"),
    (SYNC, 'gone-not-kept', '      (techo-sync--put-record id (plist-put record :gone why))',
     '      (ignore id)'),
    (SYNC, 'gone-kept-without-the-lock',
     '    (when record\n      (techo-sync--check-lock)\n      (when (plist-get record :settle)',
     '    (when record\n      (when (plist-get record :settle)'),
    (SYNC, 'gone-still-tried', '  (and (plist-get record :behind) (not (plist-get record :gone))))',
     '  (plist-get record :behind))'),
    (SYNC, 'gone-given-its-items', "          ((plist-get record :gone)\n           (if node",
     "          ((and nil (plist-get record :gone))\n           (if node"),
    (SYNC, 'deleted-node-stops-the-feed',
     '          ((null node)\n           (cons \'gone (format "its node was deleted on the server (%s)" op)))',
     '          ((null node)\n           (cons \'stop (format "its node was deleted on the server (%s)" op)))'),
    # M3c8c: re-pointed; a Task made elsewhere read 404 never arrives.
    (SYNC, 'read-404-not-gone', '         ((eql status 404)\n          (techo-sync--gone id',
     '         ((eql status 4040)\n          (techo-sync--gone id'),
    (SYNC, 'link-not-passed-over', "          ((member op '(\"link\" \"unlink\"))\n", "          ((member op '(\"unlink\"))\n"),
    (SYNC, 'unlink-not-passed-over', "          ((member op '(\"link\" \"unlink\"))\n", "          ((member op '(\"link\"))\n"),
    # M2a1b: the feed's pure functions held to the incoming core's named specs (test/techo-feed-trace-test.el).
    # An op the guide does not list is "this node changed"; a node that contradicts its item or itself, or an
    # empty page below its latest, refuses the page; a node that shows no snapshot is read; the position kept
    # is a pure function of the page.
    (SYNC, 'feed-unknown-op-passed-over', "    (cond ((null record) '(skip . \"not enrolled\"))\n",
     "    (cond ((null record) '(skip . \"not enrolled\"))\n"
     "          ((not (member op '(\"create\" \"update\" \"restore\" \"archive\" \"unarchive\" \"trash\" \"untrash\"\n"
     "                             \"move\" \"tags\" \"done\" \"wontdo\" \"reopen\" \"link\" \"unlink\" \"purge\")))\n"
     "           '(skip . \"an op the guide does not list\"))\n"),
    (SYNC, 'feed-unknown-op-held-back', "    (cond ((null record) '(skip . \"not enrolled\"))\n",
     "    (cond ((null record) '(skip . \"not enrolled\"))\n"
     "          ((not (member op '(\"create\" \"update\" \"restore\" \"archive\" \"unarchive\" \"trash\" \"untrash\"\n"
     "                             \"move\" \"tags\" \"done\" \"wontdo\" \"reopen\" \"link\" \"unlink\" \"purge\")))\n"
     "           '(behind . \"an op the guide does not list\"))\n"),
    (SYNC, 'feed-held-by-the-item-revision',
     "((and base (>= (plist-get base :revision) (plist-get node :revision)))",
     "((and base (>= (plist-get base :revision) (alist-get 'revision item)))"),
    (SYNC, 'feed-null-node-judged-after-link',
     "          ((null node)\n           (cons 'gone (format \"its node was deleted on the server (%s)\" op)))\n"
     "          ((member op '(\"link\" \"unlink\"))\n           '(skip . \"a link changed, kept with the server's links\"))\n",
     "          ((member op '(\"link\" \"unlink\"))\n           '(skip . \"a link changed, kept with the server's links\"))\n"
     "          ((null node)\n           (cons 'gone (format \"its node was deleted on the server (%s)\" op)))\n"),
    (SYNC, 'feed-no-snapshot-not-read', '(or (null snapshot)', '(and snapshot'),
    (SYNC, 'feed-snapshot-unchecked', '((and snapshot (not (and (natnump snapshot)', '((and nil (not (and (natnump snapshot)'),
    (SYNC, 'feed-node-older-than-its-item-taken', '((and (natnump made) (natnump revision) (> made revision))',
     '((and nil (natnump made) (natnump revision) (> made revision))'),
    (SYNC, 'feed-empty-page-below-latest-taken', '((and seq (zerop (length items)) (> latest seq))',
     '((and nil seq (zerop (length items)) (> latest seq))'),
    (SYNC, 'feed-empty-page-at-an-unknown-seq-refused', '((and seq (zerop (length items)) (> latest seq))',
     '((and (zerop (length items)) (> latest (or seq 0)))'),
    (SYNC, 'feed-empty-page-takes-its-cursor', "(cons (or cursor (alist-get 'cursor page)) seq)",
     "(cons (alist-get 'cursor page) seq)"),
    (SYNC, 'feed-kept-seq-not-the-last', "(cons (alist-get 'cursor page) (alist-get 'seq (aref items (1- (length items)))))",
     "(cons (alist-get 'cursor page) (alist-get 'seq (aref items 0)))"),
    # The M2a1b review: the page's cursor written even from an empty page; an item with no node object read as
    # a node deleted; a Note gone told of its purge again, which would end the shell's difference by design.
    (SYNC, 'feed-done-writes-the-pages-cursor',
     '    (unless (equal (car position) (techo-sync-field :cursor))\n'
     '      (techo-store-set-field techo-sync--store :cursor (car position)))\n',
     "    (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor page))\n"),
    (SYNC, 'feed-item-without-a-node-taken', "(eq (alist-get 'node item) :null)))",
     "(eq (alist-get 'node item) :null) t))"),
    (SYNC, 'feed-gone-note-told-again', "             '(skip . \"gone on the server\")))",
     "             '(gone . \"gone on the server\")))"),
    # M2a1a, round two (the review): a gone Note comes back when an item shows its node alive, under the lock; a
    # cause only a read shows keeps that read's revision (`:tried'), and the poll reads it no more till a newer
    # one waits; an error judging one Note, or a file it cannot read, holds only that Note; a read the server
    # did not answer (none, 401, 429, 5xx) pauses the feed, the Note not behind and the cursor not kept; the
    # Note's own hold is judged again just before a catch-up read and after any read; a Note forgotten while
    # its read is out is passed over. The review's mA, mB, mC (mE is catch-up-reads-a-note-no-longer-behind).
    (SYNC, 'gone-never-lifted', "           (if node '(back . \"its node is on the server again\")",
     "           (if nil '(back . \"its node is on the server again\")"),
    (SYNC, 'gone-lift-not-kept', '    (techo-sync--put-record id (plist-put record :gone nil))',
     '    (ignore id record)'),
    (SYNC, 'gone-lifted-without-the-lock',
     '    (techo-sync--check-lock)\n    (techo-sync--put-record id (plist-put record :gone nil))',
     '    (techo-sync--put-record id (plist-put record :gone nil))'),
    # M3b3b round 2: re-pointed; the parent shown follows it.
    (SYNC, 'tried-not-kept', '            (and tried (list :tried tried))\n', '            nil\n'),
    # M2c1 round 2: re-pointed into the judge's test, which now leaves a held write to its recovery.
    # M4a2b: re-pointed; a node with a given-up ID to ask about is judged too.
    (SYNC, 'tried-ignored-by-the-judge', '  (and (or (techo-sync-catch-up-p record)',
     '  (and (or (techo-sync-behind-p record)'),
    (SYNC, 'judge-error-stops-the-feed',
     '              (error (techo-sync--fall-behind\n                      id nil (format "it could not be judged: %s"',
     '              (wrong-number-of-arguments (techo-sync--fall-behind\n                      id nil (format "it could not be judged: %s"'),
    (SYNC, 'unreadable-file-unchecked', '          ((not (file-readable-p file))\n',
     '          ((and nil (not (file-readable-p file)))\n'),
    (SYNC, 'read-5xx-falls-behind', "  (or (null status) (memql status '(401 429)) (>= status 500)))",
     "  (or (null status) (memql status '(401 429))))"),
    (SYNC, 'read-401-falls-behind', "(memql status '(401 429))", "(memql status '(429))"),
    (SYNC, 'read-429-falls-behind', "(memql status '(401 429))", "(memql status '(401))"),
    (SYNC, 'read-without-an-answer-falls-behind', '  (or (null status) (memql', '  (or nil (memql'),
    # M2c3: re-pointed, the pause now through `techo-sync--feed-paused'.
    (SYNC, 'read-pause-commits-the-cursor',
     '    (techo-sync--feed-paused\n     (format "the read of %s got no answer',
     '    (techo-sync--feed-go-on)\n    (techo-sync--log \'user "%s"\n     (format "the read of %s got no answer'),
    # M3e7: these two and `judge-keeps-a-settled-conflict' re-pointed; the settle takes an archived heading's text.
    (SYNC, 'late-hold-unchecked-before-the-read',
     '          (let ((hold (techo-sync--read-hold (techo-sync--archive-hold-ended record))))',
     '          (let ((hold nil))'),
    (SYNC, 'late-hold-keeps-a-settled-conflict',
     '          (let ((hold (techo-sync--read-hold (techo-sync--archive-hold-ended record))))',
     '          (let ((hold (techo-sync--read-hold record)))'),
    # M3b3b round 2: re-pointed; the Note behind keeps the parent the node is under.
    (SYNC, 'late-hold-unchecked-at-the-write',
     '     (hold (techo-sync--fall-behind id (plist-get node :revision) hold nil node))\n',
     '     ((and nil hold) (techo-sync--fall-behind id (plist-get node :revision) hold nil node))\n'),
    (SYNC, 'forgotten-read-stops-the-feed',
     '         ((null record)\n          (techo-sync--log \'step "%s, read for the feed, is no longer synced" id))\n', ''),
    # M2d1: re-pointed past the trashed hold the judge asks first.
    (SYNC, 'judge-ignores-the-notes-hold', '                                  (techo-sync-note-hold record)\n',
     '                                  nil\n'),
    (SYNC, 'judge-keeps-a-settled-conflict', '                (let* ((record (techo-sync--archive-hold-ended record))\n',
     '                (let* ((record record)\n'),
    # M2d1: re-pointed to the state test the write now asks (`techo-sync-state-takeable-p').
    # M3b3b round 2: re-pointed; the Note behind keeps the parent the node is under.
    # M3c7: re-pointed; the review `status' is opened before it.
    (SYNC, 'catch-up-writes-an-archived-note',
     '     (third (techo-sync--status-review-opened id node settle))\n'
     '     ((not (techo-sync-state-takeable-p base node))',
     '     (third (techo-sync--status-review-opened id node settle))\n'
     '     ((not (or t (techo-sync-state-takeable-p base node)))'),
    # M2a1a, round three (the second review): a catch-up read the server did not answer leaves the Note as it
    # was and asks the page, the rest of the catch-up dropped (a 401 still pauses); a conflict settled outside
    # an event checks the lock; a catch-up read goes only to a Note still to be read; and three guards the
    # review found unheld: no store open goes up out of the judge, a Note back is taken as not gone, and a
    # Note falls behind at its item's node's revision.
    # M3c8c: re-pointed; a Task made elsewhere is read as a Note is.
    (SYNC, 'catch-up-unanswered-pauses',
     '          (if (or (eql status 401) (plist-get techo-sync--feed :page))\n'
     '              (techo-sync--feed-pause id record answer)',
     '          (if t\n              (techo-sync--feed-pause id record answer)'),
    (SYNC, 'catch-up-unanswered-keeps-the-rest', '    (setq techo-sync--feed (plist-put techo-sync--feed :catch-up nil))\n',
     ''),
    # M3c8c: re-pointed; a Task made elsewhere is read as a Note is.
    (SYNC, 'catch-up-401-not-a-pause',
     '(or (eql status 401) (plist-get techo-sync--feed :page))\n'
     '              (techo-sync--feed-pause id record answer)',
     '(plist-get techo-sync--feed :page)\n              (techo-sync--feed-pause id record answer)'),
    (SYNC, 'conflict-settled-without-the-lock',
     '          (unless techo-sync--in-event (techo-sync--check-lock))\n'
     '          (techo-sync--put-record (plist-get record :id)',
     '          (techo-sync--put-record (plist-get record :id)'),
    (SYNC, 'catch-up-reads-a-note-a-read-just-tried', '        (when (and (not asked) (techo-sync-catch-up-p record))\n          (let ((hold',
     '        (when (and (not asked) (techo-sync-behind-p record))\n          (let ((hold'),
    (SYNC, 'judge-swallows-not-open',
     '              (techo-sync-not-open (signal (car problem) (cdr problem)))\n'
     '              (error (techo-sync--fall-behind\n',
     '              (error (techo-sync--fall-behind\n'),
    (SYNC, 'back-taken-as-gone', '                            item (plist-put (copy-sequence record) :gone nil))))',
     '                            item record)))'),
    # M3b3b round 2: re-pointed; the item's node goes with it.
    (SYNC, 'behind-at-the-items-revision',
     "                        id (alist-get 'revision (alist-get 'node item)) (cdr action) nil\n",
     "                        id (alist-get 'revision item) (cdr action) nil\n"),
    # M2a2: starting again after a 410 or a restore. One commit drops the cursor and its seq and marks each upload
    # record at rest to settle (`:settle'), its `:behind' gone; a record with a write out, and a create, are its
    # machine's. With no cursor the feed asks `latest' (through the mark), keeps its cursor with no seq, reads
    # each Note to settle, then asks the page; a 410 to the cursor `latest' just gave, the mark unchanged, stops
    # the feed. A Note's read settles it by a pure decision: confirmed under the new mark, applied, taken, or in
    # review, which holds it on the feed, from dispatch and from a resume. A write held after a taken read keeps
    # it to settle, judged as a Note behind; the recovery of a write never settles it.
    (SYNC, 'start-again-410-stops',
     '           (techo-sync--event\n            (lambda ()\n              (techo-sync--start-again\n',
     '           (techo-sync--feed-stop "410")\n           (ignore\n            (lambda ()\n'
     '              (techo-sync--start-again\n'),
    (SYNC, 'start-again-cursor-kept',
     '  (techo-store-set-field techo-sync--store :cursor nil)\n  (techo-store-set-field techo-sync--store :seq nil)\n',
     '  (techo-store-set-field techo-sync--store :seq nil)\n'),
    (SYNC, 'start-again-behind-kept',
     '                                (and (not settle)\n                                     (append (list :revision nil',
     '                                (if settle behind\n                                     (append (list :revision nil'),
    (SYNC, 'start-again-gone-unsettled', '       (plist-get record :base)\n       (null (plist-get record :attempt))))',
     '       (plist-get record :base) (not (plist-get record :gone))\n       (null (plist-get record :attempt))))'),
    (SYNC, 'start-again-attempt-settled', '       (plist-get record :base)\n       (null (plist-get record :attempt))))',
     '       (plist-get record :base)\n       t))'),
    (SYNC, 'restore-learned-no-start-again',
     '             (techo-sync--start-again "the server was restored from a backup" t)))',
     '             (ignore "the server was restored from a backup")))'),
    (SYNC, 'latest-after-reads', '    (while (and (null id) (techo-sync-field :cursor)\n', '    (while (and (null id)\n'),
    (SYNC, 'latest-unmarked',
     '  (when (techo-sync--feed-marked-p answer)\n    (let ((position (techo-sync-latest-position answer)))',
     '  (when t\n    (let ((position (techo-sync-latest-position answer)))'),
    (SYNC, 'settle-revision-only', "          ((techo-sync--as-it-was-p base node) '(confirmed))",
     "          ((eql held now) '(confirmed))"),
    (SYNC, 'settle-confirm-keeps-old-mark', '                                            (plist-put :base-mark mark)))))',
     '                                            (plist-put :base-mark (plist-get record :base-mark))))))'),
    (SYNC, 'settle-edit-taken', "          ((techo-sync-local-edit-p record)\n           (cons 'review",
     "          ((and nil (techo-sync-local-edit-p record))\n           (cons 'review"),
    (SYNC, 'settle-item-held',
     "          ((plist-get record :settle)\n           (if node '(behind . \"read again since the feed started again\")",
     "          ((and nil (plist-get record :settle))\n           (if node '(behind . \"read again since the feed started again\")"),
    (SYNC, 'review-dispatches', '       (not (plist-get record :review)) (not (plist-get record :settle))\n',
     '       (not (plist-get record :settle))\n'),
    # M2b2: re-pointed to the review's branch, which since clears a stop or a wait and keeps the review.
    (SYNC, 'review-resume-clears',
     "     ((plist-get record :review)\n      ;; Its stop or wait goes, so a resolve can take it; the review stays.\n"
     "      (when (or (plist-get record :stopped) (plist-get record :waiting))\n",
     "     ((plist-get record :review)\n      (techo-sync--carry-on (plist-put record :review nil))\n"
     "      (when nil\n"),
    (SYNC, 'recovery-clears-settle', '         intent (plist-get read :text) hash)\n',
     '         intent (plist-get read :text) hash t)\n'),
    (SYNC, 'restart-loop-unguarded', '          ((and (eql status 410) (plist-get techo-sync--feed :fresh)\n',
     '          ((and nil (eql status 410) (plist-get techo-sync--feed :fresh)\n'),
    # Beyond the plan's list: the settle's own holds and ends.
    (SYNC, 'settle-held-read-again', "(plist-put (techo-sync--settled after) :settle 'read)",
     '(plist-put (techo-sync--settled after) :settle t)'),
    (SYNC, 'settle-apply-held-kept', "                 (if (eq kind 'apply) (techo-sync--settled after)",
     '                 (if nil (techo-sync--settled after)'),
    (SYNC, 'settle-read-held-by-its-file', '                       (why (if (or (plist-get record :settle) (techo-sync--number-read-p',
     '                       (why (if (or nil (techo-sync--number-read-p'),
    (SYNC, 'settle-404-kept',
     '      (when (plist-get record :settle) (setq record (plist-put record :settle nil)))\n'
     '      (when (plist-get record :untrashed)',
     '      (when (plist-get record :untrashed)'),
    # M2a2, round two (the review): a Note to settle is not read while a write into its file is not
    # acknowledged, and a write recovered under a mark no longer synced is read again (F1); the loop guard
    # outlives its stop and the poll (F2); no write goes from a base in doubt before its read, and a Note
    # read once is read again (F3); a Note to settle is read despite a local edit, a read that confirms it
    # lifts its gone mark, and a `latest' with no cursor ends the feed's turn (F4); a read showing no mark
    # settles nothing (F5).
    (SYNC, 'settle-read-while-intent',
     '          (and (plist-get record :intent)\n               (format "a write of the server\'s version',
     '          (and nil (plist-get record :intent)\n               (format "a write of the server\'s version'),
    (SYNC, 'recovery-old-mark-unsettled',
     '         id (if (equal (plist-get intent :mark)\n'
     '                       (plist-get (techo-store-sync techo-sync--store) :synced))\n',
     '         id (if t\n'),
    (SYNC, 'restart-guard-dropped-by-a-poll',
     '(setq techo-sync--feed (list :wanted t :fresh (plist-get techo-sync--feed :fresh))))',
     '(setq techo-sync--feed (list :wanted t)))'),
    (SYNC, 'restart-guard-dropped-at-its-stop',
     '             (setq techo-sync--feed (plist-put techo-sync--feed :fresh fresh))))', '             nil))'),
    (SYNC, 'settle-dispatches', '       (not (plist-get record :review)) (not (plist-get record :settle))\n',
     '       (not (plist-get record :review))\n'),
    (SYNC, 'settle-read-once-only', '  (if (or (plist-get record :settle) (techo-sync--number-read-p',
     "  (if (or (eq (plist-get record :settle) t) (techo-sync--number-read-p"),
    (SYNC, 'settle-not-read-at-a-poll', '    (or (and (plist-get record :settle) t)\n', '    (or (and nil (plist-get record :settle) t)\n'),
    (SYNC, 'settle-read-held-as-any', '  (if (or (plist-get record :settle) (techo-sync--number-read-p',
     '  (if (or nil (techo-sync--number-read-p'),
    # M2b4: re-pointed into the loop that now keeps an undone merge's review.
    (SYNC, 'settled-keeps-gone', "    (dolist (key '(:settle :gone :review))\n", "    (dolist (key '(:settle :review))\n"),
    # M2c3: re-pointed, the pause now through `techo-sync--feed-paused'.
    (SYNC, 'latest-no-cursor-still-wanted',
     '          (techo-sync--feed-paused\n           (format "the feed\'s start got no cursor',
     '          (techo-sync--log \'user "%s"\n           (format "the feed\'s start got no cursor'),
    (SYNC, 'settle-unmarked-confirmed', '    (cond ((null mark)\n', '    (cond ((and nil (null mark))\n'),
    (SYNC, 'review-not-held-on-the-feed', '        ((plist-get record :review)\n         (format "the Note is in review: %s"',
     '        ((and nil (plist-get record :review))\n         (format "the Note is in review: %s"'),
    # The store (M1a: SQLite). Its own rules are check-store-mutations.py's; these three keep what the
    # shell puts, the sync record it starts from, and the order of its Notes.
    # M5 G2: re-pointed; the put sets the at-rest mark and the file too.
    (STORE, 'store-record-not-replaced',
     'DO UPDATE SET record = excluded.record, \\\nrest = excluded.rest, file = excluded.file"', 'DO NOTHING"'),
    (STORE, 'store-fresh-sync-shared', '(copy-sequence techo-store-fresh-sync)', 'techo-store-fresh-sync'),
    (STORE, 'store-ids-unsorted', '"SELECT id FROM records ORDER BY id"', '"SELECT id FROM records"'),
    # Rule 7's removal: an answer to a write that is not Techo's word is a fault (a 401 aside), as is a
    # lookup's 404 not `unknown_request'; such a write may have applied.  A client that holds no mark
    # has a sync due, and its first create waits for the sync's own read.  A given-up ID left `unknown'
    # by an earlier build is asked again; one `unknown_request' answers is dropped.
    (SYNC, 'answer-not-techos-taken',
     "          ((not (techo-sync--echo-p answer rid)) (and (not (eql status 413)) 'fault))\n", ''),
    (SYNC, 'answer-not-techos-401-a-fault', "          ((eql status 401) 'unauthorized)\n", ''),
    (SYNC, 'lookup-plain-404-taken-as-gone', "(404 (if (equal code \"unknown_request\") 'not-so-far 'fault))",
     "(404 (if (equal code \"unknown_request\") 'not-so-far 'not-found))"),
    (SYNC, 'answer-not-techos-not-in-doubt',
     "        (and (eq event 'fault) (memq kind '(create put)) status\n             (not (eql status 503))))))",
     '        nil)))'),
    (SYNC, 'answer-not-techos-read-in-doubt', "(and (eq event 'fault) (memq kind '(create put)) status",
     "(and (eq event 'fault) status"),
    (STORE, 'fresh-sync-not-due', "'(:synced nil :left nil :suspect :unshown :sends 0 :round 1 :stalled nil)",
     "'(:synced nil :left nil :suspect nil :sends 0 :round 0 :stalled nil)"),
    (SYNC, 'create-dispatch-while-syncing', "(when (and (eq event 'dispatch) (plist-get sync :suspect)) (add 'syncing))",
     "(when nil (add 'syncing))"),
    (SYNC, 'given-up-unknown-taken-as-settled', '  (not (natnump (plist-get given :landed))))',
     '  (null (plist-get given :landed)))'),
    (SYNC, 'unknown-request-head-forgotten', "    ('not-so-far (plist-get record :head))\n", ''),
    # The review round: no write goes without a mark, checked by the shell before it is owed; a 413 with
    # no echo stops the Note, neither Techo's refusal nor in doubt; a stall whose budget went on answers
    # without the echo says so, from a count kept outside the machine's facts.
    (SYNC, 'unmarked-put-sent', "    ('put (and (null (plist-get record :base-mark))",
     "    ('put (and nil (null (plist-get record :base-mark))"),
    (SYNC, 'unmarked-create-sent', "    ('create (and (null (plist-get (techo-store-sync techo-sync--store) :synced))",
     "    ('create (and nil (null (plist-get (techo-store-sync techo-sync--store) :synced))"),
    (SYNC, 'unmarked-write-owed-anyway', '          (unmarked (techo-sync--stop id unmarked))\n', ''),
    (SYNC, 'unechoed-413-a-fault', "((not (techo-sync--echo-p answer rid)) (and (not (eql status 413)) 'fault))",
     "((not (techo-sync--echo-p answer rid)) 'fault)"),
    (SYNC, 'unechoed-413-stops-unnamed',
     "     ((and (null event) (memq kind '(create put)) (eql (plist-get answer :status) 413))",
     "     ((and nil (null event) (memq kind '(create put)) (eql (plist-get answer :status) 413))"),
    (SYNC, 'unechoed-not-counted', '    (when (techo-sync--unechoed-p event answer kind)\n',
     '    (when nil\n'),
    (SYNC, 'unechoed-counts-5xx', "(not (memq (plist-get answer :status) '(nil 500 503 504)))",
     "(not (memq (plist-get answer :status) '(nil)))"),
    (SYNC, 'unechoed-count-kept', "      (when (and (plist-get record :unechoed) (memq 'write-request-count effects)",
     "      (when (and nil (plist-get record :unechoed) (memq 'write-request-count effects)"),
    # M2b5 round 2: re-pointed to the clause's first test, now guarded for the reads after a 412.
    (SYNC, 'unechoed-said-as-no-answer', '                      ((and (plist-get record :unechoed)\n',
     '                      ((and nil (plist-get record :unechoed)\n'),
    # M2b1: an open, unmodified buffer takes the server's version.  The check, pure: no buffer, or exactly
    # one unmodified, still naming the file, writable and holding the file's text.
    (SYNC, 'buffer-none-judged', '    (cond ((null buffers) nil)\n', '    (cond\n'),
    (SYNC, 'buffer-modified-unchecked', '((cl-some (lambda (buffer) (plist-get buffer :modified)) buffers)',
     '((cl-some (lambda (buffer) (and nil (plist-get buffer :modified))) buffers)'),
    (SYNC, 'buffer-renamed-unchecked', '(not (equal (plist-get buffer :file) file))', 'nil'),
    (SYNC, 'buffer-two-taken', '          ((cdr buffers)\n', '          ((and nil (cdr buffers))\n'),
    (SYNC, 'buffer-read-only-unchecked', '          ((plist-get (car buffers) :read-only)\n',
     '          ((and nil (plist-get (car buffers) :read-only))\n'),
    (SYNC, 'buffer-stale-unchecked', '          ((not (equal (plist-get (car buffers) :text) text))\n',
     '          ((and nil (not (equal (plist-get (car buffers) :text) text)))\n'),
    (SYNC, 'buffer-text-by-identity', '((not (equal (plist-get (car buffers) :text) text))',
     '((not (eq (plist-get (car buffers) :text) text))'),
    # Round 2: a unibyte buffer, and a command under way, hold the Note too.
    (SYNC, 'buffer-unibyte-unchecked', '((not (plist-get (car buffers) :multibyte))',
     '((and nil (plist-get (car buffers) :multibyte))'),
    (SYNC, 'buffer-busy-unchecked', '          (busy "Emacs is in the middle', '          (nil "Emacs is in the middle'),
    (SYNC, 'buffer-busy-command-ignored', '(or this-command (> (length (this-command-keys-vector)) 0))',
     '(> (length (this-command-keys-vector)) 0)'),
    # The shell: the buffer judged again just before its change; a refusal holds the Note.
    (SYNC, 'refresh-skipped', '                     record file (car buffers) text read',
     '                     record file nil text read'),
    (SYNC, 'refresh-not-judged-again', '             (why (techo-sync--judge-buffers file buffers (plist-get read :text)',
     '             (why (and nil buffers (plist-get read :text)'),
    (SYNC, 'refresh-refusal-not-held', '                  (techo-note-buffer-refused\n                   (techo-sync--fall-behind',
     '                  (techo-note-buffer-refused\n                   (ignore'),
    # The buffer's change (techo-note.el), in the prototype's order: the buffer takes the text in an open
    # change group, checked, then the file is written, then the change is accepted and the buffer marked
    # saved from the receipt; a refusal or a write that fails before its rename cancels it.
    (NOTE, 'refresh-accepted-before-the-write', '              (when before (funcall before))\n',
     '              (setq taken t)\n              (when before (funcall before))\n'),
    (NOTE, 'refresh-refusal-not-cancelled', '          (if taken\n              (accept-change-group group)',
     '          (if t\n              (accept-change-group group)'),
    (NOTE, 'refresh-equality-unchecked', '(unless (equal (buffer-substring-no-properties (point-min) (point-max))',
     '(unless (or t (buffer-substring-no-properties (point-min) (point-max))'),
    (NOTE, 'refresh-skipped-on-failed-sync',
     '                              (techo-note-not-synced\n                               (setq unsynced problem)\n'
     '                               (nth 2 problem))))', '                              (techo-note-never-signalled nil)))'),
    # M2c3: these two re-pointed past the time limit, each answering t, a change kept: no view put back.
    (NOTE, 'refresh-by-erase-insert', '(setq outright (techo-note--replace text view))',
     '(setq outright (progn (erase-buffer) (insert text) nil))'),
    # M2c1 round 2: a rewrite from the first character that differs to the end.
    (NOTE, 'refresh-from-the-first-difference', '(setq outright (techo-note--replace text view))',
     '(setq outright (let ((at (compare-strings text nil nil (buffer-string) nil nil))) (unless (eq at t) '
     '(save-excursion (goto-char (abs at)) (delete-region (point) (point-max)) '
     '(insert (substring text (1- (abs at)))))) nil))'),
    (NOTE, 'refresh-keeps-undo', '(unless (eq undo t) (setq buffer-undo-list nil))', '(ignore undo)'),
    (NOTE, 'refresh-modtime-unset',
     '          (set-visited-file-modtime (file-attribute-modification-time attributes))\n', ''),
    (NOTE, 'refresh-modtime-from-a-stat', '(set-visited-file-modtime (file-attribute-modification-time attributes))',
     '(set-visited-file-modtime)'),
    (NOTE, 'refresh-number-unset', '(setq buffer-file-number (file-attribute-file-identifier attributes))',
     '(ignore attributes)'),
    (NOTE, 'refresh-coding-kept', "        (setq buffer-file-coding-system 'utf-8-unix)\n", ''),
    (NOTE, 'refresh-saved-size-kept', '        (setq buffer-saved-size (buffer-size))\n', ''),
    (NOTE, 'refresh-left-modified', '        (set-buffer-modified-p nil)\n        (unless (eq undo t)',
     '        (unless (eq undo t)'),
    # M2c1: the guards of the lookup and the write that no mutant broke: the remote skip (TRAMP asked only
    # whether a name is remote), the lookup's unquote (a quoted buffer of a file gone), the unquote that
    # judges a quoted buffer the file's own; and recovery's judgement of every buffer on the file before it
    # takes a write.
    (NOTE, 'note-buffers-look-at-remote', '              (not (file-remote-p name))\n', '              t\n'),
    (NOTE, 'note-buffers-quoted-name-missed', '(or (equal (file-truename (file-name-unquote name)) truename)',
     '(or (equal (file-truename name) truename)'),
    (NOTE, 'note-buffers-by-number-only',
     '(or (equal (file-truename (file-name-unquote name)) truename)\n                  (and identity',
     '(or nil\n                  (and identity'),
    # M2c1 round 2: re-pointed past the buffer's name, now first in its facts.
    (SYNC, 'buffer-quoted-name-read-as-another', ':file (file-truename (file-name-unquote buffer-file-name))',
     ':file (file-truename buffer-file-name)'),
    # M2c3: re-pointed, the view now bound beside it.
    (NOTE, 'refresh-takes-a-lock-file', '(let ((create-lockfiles nil))\n                      (setq outright',
     '(let ((create-lockfiles t))\n                      (setq outright'),
    (NOTE, 'note-write-reentry-unguarded', "  (when techo-note--writing\n    (signal 'techo-note-reentered",
     "  (when nil\n    (signal 'techo-note-reentered"),
    # The buffer saved as the person's save is, before the worker's write: the prototype's first live write.
    (NOTE, 'refresh-saves-the-buffer',
     '(setq receipt (condition-case problem\n                                (techo-note-write file text expected)',
     '(setq receipt (condition-case problem\n'
     '                                (progn (basic-save-buffer) (techo-note-write file text expected))'),
    (SYNC, 'recovery-buffers-unchecked',
     '(setq held (techo-sync--recovery-buffers-problem file (plist-get read :text))))', '(setq held nil))'),
    (SYNC, 'recovery-first-buffer-only', "(mapcar #'techo-sync--buffer-facts (techo-note-buffers file))",
     "(mapcar #'techo-sync--buffer-facts (seq-take (techo-note-buffers file) 1))"),
    # M2c1 round 2: re-pointed to the buffer the words now name.
    (SYNC, 'recovery-edited-buffer-acknowledged',
     '(edited (seq-find (lambda (facts) (plist-get facts :modified)) buffers))', '(edited nil)'),
    (SYNC, 'recovery-stale-buffer-acknowledged',
     '(other (seq-find (lambda (facts) (not (equal (plist-get facts :text) text))) buffers))',
     '(other nil)'),
    (SYNC, 'recovery-literal-buffer-told-to-revert', '          ((not (plist-get other :multibyte))\n',
     '          (nil\n'),
    (SYNC, 'recovery-other-coding-told-to-revert', '          ((plist-get other :other-coding)\n',
     '          ((and nil (plist-get other :other-coding))\n'),
    (SYNC, 'buffer-facts-coding-unread', ':other-coding (and buffer-file-coding-system',
     ':other-coding (and nil buffer-file-coding-system'),
    (SYNC, 'recovery-text-by-identity', '(not (equal (plist-get facts :text) text))',
     '(not (eq (plist-get facts :text) text))'),
    # What holds only a write back (two buffers, another name, a command under way) does not hold recovery.
    # M2c1 round 2: re-pointed past the auto-save check that now follows it.
    (SYNC, 'recovery-judged-as-the-write', '(techo-sync-recovery-buffer-problem\n       (file-truename file)',
     '(techo-sync-buffer-problem\n       (file-truename file)'),
    # M2c1 round 2: the hold only for the bytes written; an auto-save file newer than the file holds it (J10);
    # its words kept on the intent and said by the judge, techo-sync-behind, resume and undo, the judge
    # leaving it to them; the drop that would take another program's bytes as the write.
    # M3c5's review: re-pointed; a Task's context holds its intent first, as the buffers do.
    (SYNC, 'recovery-holds-any-bytes',
     '((and (equal hash (plist-get intent :after))\n           (setq held (techo-sync--recovery-buffers-problem',
     '((and (setq held (techo-sync--recovery-buffers-problem'),
    (SYNC, 'recovery-auto-save-unchecked',
     '(let ((auto-save (techo-note-newer-auto-save file)))\n        (and auto-save (techo-sync--auto-save-words',
     '(let ((auto-save nil))\n        (and auto-save (techo-sync--auto-save-words'),
    (SYNC, 'recovery-hold-words-not-kept',
     '(plist-put record :intent (plist-put (copy-sequence intent) :held words))', 'record'),
    (SYNC, 'behind-hides-the-hold',
     '    (cond ((plist-get (plist-get record :intent) :held) (techo-sync--intent-words record))\n',
     '    (cond\n'),
    (SYNC, 'undo-hides-the-hold',
     "          ;; An undo's write not acknowledged: its recovery decides it first.\n"
     '          ((plist-get record :intent) (techo-sync--intent-words record))\n', ''),
    (SYNC, 'resume-hides-the-hold', '(setq held (and (plist-get (plist-get record :intent) :held)',
     '(setq held (and nil (plist-get (plist-get record :intent) :held)'),
    (SYNC, 'judge-behind-judges-a-held-write',
     '(techo-sync--rest-asks-p record synced))\n       (not (plist-get (plist-get record :intent) :held))))',
     '(techo-sync--rest-asks-p record synced))))'),
    (SYNC, 'recovery-takes-other-bytes',
     "      (techo-sync--put-record id (plist-put record :intent nil))\n"
     "      (techo-sync--log 'user \"%s changed after Techo began to write %s into it: that \\\n"
     "write is dropped%s\" name what\n",
     "      (techo-sync--acknowledge id record intent (plist-get read :text) hash)\n"
     "      (techo-sync--log 'user \"%s changed after Techo began to write %s into it: that \\\n"
     "write is dropped%s\" name what\n"),
    # M2b2: one command for every review.  A review keeps the node its read showed and that answer's mark; keep
    # mine rests the Note on them, its agreement what the node means for the file, so the file's text goes, in
    # one commit with its dispatch; take theirs writes the node through the feed's write and its
    # acknowledgement ends the review, under the review's mark; a refusal changes nothing.
    # M3b4b: re-pointed; the settle's review words say a move since its base.
    (SYNC, 'review-keeps-no-node',
     "name held holds moved ways)\n                       :node node :mark mark)))\n"
     "          ((and disk",
     "name held holds moved ways)\n                       :mark mark)))\n"
     "          ((and disk"),
    (SYNC, 'review-keeps-no-mark',
     "name held holds moved ways)\n                       :node node :mark mark)))\n"
     "          (t (cons 'taken",
     "name held holds moved ways)\n                       :node node)))\n"
     "          (t (cons 'taken"),
    (SYNC, 'resolve-keeps-the-old-base', '                  (plist-put :base (plist-get review :node))\n', ''),
    (SYNC, 'resolve-keeps-the-old-mark', '                  (plist-put :base-mark (plist-get review :mark))\n', ''),
    (SYNC, 'resolve-agrees-the-file', '(plist-put :agreed (plist-get agreed :value))',
     '(plist-put :agreed (plist-get (techo-note-project text) :value))'),
    (SYNC, 'resolve-agrees-the-old-base', '                  (plist-put :agreed (plist-get agreed :value))\n', ''),
    (SYNC, 'resolve-save-not-the-file',
     '                  (plist-put :save (plist-get (techo-sync--node-project record text) :value))\n', ''),
    (SYNC, 'resolve-leaves-the-review',
     "(dolist (key '(:review :attempt :given-up", "(dolist (key '(:attempt :given-up"),
    (SYNC, 'resolve-unsaved-edits-unchecked', '          ((and modified (not theirs))\n',
     '          ((and nil modified (not theirs))\n'),
    (SYNC, 'resolve-request-out-unchecked',
     '          ((or (plist-get record :in-flight) (plist-get record :owed))\n',
     '          ((and nil (or (plist-get record :in-flight) (plist-get record :owed)))\n'),
    # M3c4: re-pointed; a Task is refused first.
    # M3c5: re-pointed; a Task's review is resolved as a Note's.
    (SYNC, 'resolve-not-in-review', '    (cond ((null review)\n           (format "%s is not in review', '    (cond ((and nil (null review))\n           (format "%s is not in review'),
    (SYNC, 'resolve-outside-an-event', '  (let ((said (techo-sync--event\n               (lambda ()',
     '  (let ((said (funcall\n               (lambda ()'),
    # M3b4b: re-pointed; a review `parent' is resolved on its own path first.
    (SYNC, 'take-sends', '          (theirs (techo-sync--take-theirs file))\n', ''),
    (SYNC, 'take-keeps-the-review',
     '                                    (review (techo-sync--without-key\n'
     '                                             (techo-sync--review-ended taken) :old-copy))\n', ''),
    (SYNC, 'take-busy-by-its-own-command', '(techo-sync--busy-p own)', '(techo-sync--busy-p)'),
    (SYNC, 'take-intent-marked-synced', ':mark (or took (plist-get (techo-store-sync techo-sync--store)',
     ':mark (or nil (plist-get (techo-store-sync techo-sync--store)'),
    (SYNC, 'take-held-by-its-edit', '     ((and (not took)\n           (or (techo-sync-local-edit-p record)',
     '     ((and t\n           (or (techo-sync-local-edit-p record)'),
    (SYNC, 'take-held-by-the-disk',
     '          ((and (not took)\n                (not (equal (plist-get (funcall disk) :hash)',
     '          ((and t\n                (not (equal (plist-get (funcall disk) :hash)'),
    # M2b4: re-pointed into the loop that now keeps an undone merge's review.
    (SYNC, 'confirmation-keeps-the-review', "    (dolist (key '(:settle :gone :review))\n",
     "    (dolist (key '(:settle :gone))\n"),
    # M2b2, round two (the review): a revision waiting past the review's node still waits after a resolve, in
    # fresh words, and one the node holds no longer; keeping the file keeps the Note to settle and ends a wait;
    # it refuses a TECHO_AT or content type it would never send; a resume clears a review's stop; a take is held
    # under any command but the resolve itself.
    (SYNC, 'resolve-drops-settle', '                  (plist-put :base (plist-get review :node))\n',
     '                  (plist-put :settle nil)\n                  (plist-put :base (plist-get review :node))\n'),
    # M3c5's second review: re-pointed; a Task resolved takes its file's context.
    (SYNC, 'resolve-drops-a-newer-revision',
     '                  (techo-sync--with-context text)\n                  (techo-sync-behind-settled))))',
     '                  (techo-sync--with-context text)\n                  (plist-put :behind nil))))'),
    (SYNC, 'resolve-keeps-a-revision-it-holds',
     '                  (techo-sync--with-context text)\n                  (techo-sync-behind-settled))))',
     '                  (techo-sync--with-context text))))'),
    (SYNC, 'resolve-keeps-a-wait', ':refusal-code :head :result\n                           :waiting :untrashed))',
     ':refusal-code :head :result\n                           :untrashed))'),
    # M3a4: a resolve, a person's act, releases an edit held since the untrash.
    (SYNC, 'resolve-keeps-the-untrash-hold', ':refusal-code :head :result\n                           :waiting :untrashed))',
     ':refusal-code :head :result\n                           :waiting))'),
    (SYNC, 'review-ended-keeps-the-why', '    (when (plist-get record :behind)\n      (setq record (plist-put record :behind\n',
     '    (when nil\n      (setq record (plist-put record :behind\n'),
    (SYNC, 'review-resume-keeps-the-stop', '      (when (or (plist-get record :stopped) (plist-get record :waiting))\n',
     '      (when (and nil (or (plist-get record :stopped) (plist-get record :waiting)))\n'),
    # M3d2's review: re-pointed; a keep's write of a block asks the same.
    (SYNC, 'take-busy-under-any-command', "(own (and took (techo-sync--resolving-p)))",
     '(own (and took t))'),
    # M2b3: Decide and the line merge after a final 412.  The merge's cell bound; Decide's facts, each
    # branch; the head read after a 412, a stale head a fault; nothing agreed the server did not take
    # (risk 1); the merge's request new, `If-Match' the head; the review a resolve can take; the apply,
    # its holds, its intent and undo record in one commit, its recovery.
    (NOTE, 'merge-cells-unbounded', '    (if (> cells techo-note-merge-cells)',
     '    (if nil'),
    (NOTE, 'merge-cells-at-the-bound-refused', '(if (> cells techo-note-merge-cells)',
     '(if (>= cells techo-note-merge-cells)'),
    (NOTE, 'merge-cells-of-one-side', '(cells (max (techo-note--cells o a) (techo-note--cells o b))))',
     '(cells (techo-note--cells o a)))'),
    (NOTE, 'merge-conflicts-taken', '        (if conflicts\n',
     '        (if nil\n'),
    (NOTE, 'merge-remote-side-taken-from-local', '(setq out (append (reverse (append (seq-subseq (nth 2 lines) ib be) nil))',
     '(setq out (append (reverse (append (seq-subseq (nth 1 lines) ib be) nil))'),
    (NOTE, 'merge-body-not-normalized', '(vconcat (techo-note--lines (techo-note--normal-body body))))',
     '(vconcat (techo-note--lines body)))'),
    (SYNC, 'decide-no-fault', '  (if (not (techo-sync-head-past-p (or expected (plist-get base :revision)) head))',
     '  (if nil'),
    (SYNC, 'decide-head-at-the-revision-is-past', '    (and (natnump revision) (> revision expected))))',
     '    (and (natnump revision) (>= revision expected))))'),
    # M3a4: Decide takes another state as it is.  M3b3b: re-pointed; a move is taken too
    # (`decide-parent-unchecked', which held a move stopped, is retired with that rule).
    (SYNC, 'decide-state-handed-off', "       ((null parent) '(:fact life-changed))\n",
     "       ((or (null parent) (not (equal (plist-get head :state) (plist-get base :state))))\n"
     "        '(:fact life-changed))\n"),
    (SYNC, 'decide-too-large-merged', '       ((plist-get body :too-large)\n',
     '       ((and nil (plist-get body :too-large))\n'),
    (SYNC, 'decide-prose-conflict-merged', '       ((plist-get body :conflict)\n',
     '       ((and nil (plist-get body :conflict))\n'),
    # M4a1: tags merge by name (techo-tags.el); what no merge by name settles is a person's.
    (SYNC, 'decide-tags-review-merged', "       ((plist-member tags :review)\n", "       ((and nil (plist-member tags :review))\n"),
    (SYNC, 'decide-tags-acknowledgment-ignored', '(techo-tags-merge base local remote ack nil forms)', '(techo-tags-merge base local remote nil nil forms)'),
    (SYNC, 'decide-tags-edit-taken-for-a-spelling', '           (equal (techo-tags-stored a nil) (techo-tags-stored b nil)))))',
     '           t)))'),
    # M4a1's review: an unproven word is never folded, and a respelling alone is the agreed copy.
    (SYNC, 'tags-unproven-word-folded-as-no-edit', '           (equal (techo-tags-stored a nil) (techo-tags-stored b nil)))))',
     "           (equal (mapcar #'downcase (techo-tags-stored a nil)) (mapcar #'downcase (techo-tags-stored b nil))))))"),
    # M4a2: re-pointed; judged wherever a node comes to rest (`techo-sync--put-settled').
    (SYNC, 'tag-edit-taken-as-agreed',
     '             (techo-sync--at-rest-p record))\n        (thread-first (copy-sequence record)\n',
     '             t)\n        (thread-first (copy-sequence record)\n'),
    (SYNC, 'respelling-agreed-with-another-change',
     '             (techo-sync--same-save-p save (plist-put (copy-sequence agreed) :tags tags))\n', ''),
    # M4a2: the metadata write, which writes into the person's file and sends nothing.
    # Each guard on the file alone.  An unsaved buffer is seen by two, the first and the last.
    (SYNC, 'metadata-file-not-judged',
     '(problem (or (techo-sync--file-problem record t nil read)\n                        (and (not (equal (plist-get read :hash) (plist-get record :hash)))',
     '(problem (or (and (not (equal (plist-get read :hash) (plist-get record :hash)))'),
    (SYNC, 'metadata-over-a-newer-auto-save',
     '                             "its file changed since its last save")\n                        (techo-sync--write-problem id record)))\n           ;; As it is now: the judgement of what blocks',
     '                             "its file changed since its last save")))\n           ;; As it is now: the judgement of what blocks'),
    (SYNC, 'metadata-buffers-not-judged',
     '      (if (setq why (or why (techo-sync--judge-buffers file buffers text (techo-sync--busy-p))))\n          (techo-sync--log \'step "%s: its metadata lines wait',
     '      (if (setq why why)\n          (techo-sync--log \'step "%s: its metadata lines wait'),
    (SYNC, 'metadata-inside-a-command',
     '      (if (setq why (or why (techo-sync--judge-buffers file buffers text (techo-sync--busy-p))))\n',
     '      (if (setq why (or why (techo-sync--judge-buffers file buffers text nil)))\n'),
    (SYNC, 'metadata-over-newer-bytes',
     '                        (and (not (equal (plist-get read :hash) (plist-get record :hash)))\n                             "its file changed since its last save")\n',
     ''),
    (SYNC, 'metadata-changes-lines-not-owed',
     "record text (mapcar #'car owed) (techo-sync--lines-value record))",
     "record text '(:tags :content-type) (techo-sync--lines-value record))"),
    (SYNC, 'metadata-clears-the-acknowledgment-first',
     '(plist-put (copy-sequence record) :intent intent))))\n                  ;; Not written, or not synced',
     '(plist-put (plist-put (copy-sequence record) :tag-ack nil) :intent intent))))\n                  ;; Not written, or not synced'),
    (SYNC, 'metadata-committed-before-the-write',
     '                     (lambda ()\n                       (techo-sync--put-record id\n                                               (plist-put (copy-sequence record) :intent intent))))\n                  ;; Not written, or not synced',
     '                     (lambda () (techo-sync--lines-written id intent after (plist-get intent :after))))\n                  ;; Not written, or not synced'),
    (SYNC, 'metadata-saved-in-doubt-is-sent',
     '       (not (plist-get (plist-get record :intent) :lines))\n',
     ''),
    (SYNC, 'metadata-write-read-as-an-edit',
     '                         (plist-put :agreed value) (plist-put :agreed-hash hash)\n                         (plist-put :blocked nil)',
     '                         (plist-put :agreed-hash hash)\n                         (plist-put :blocked nil)'),
    (SYNC, 'metadata-rewrites-an-order',
     '                            (not (techo-sync--same-raw mine stored))\n',
     '                            (not (equal mine stored))\n'),
    (SYNC, 'metadata-adds-a-line-never-there',
     '((and (memq :tags out) (not (seq-empty-p stored)))',
     '((and (eq mine :keep) (not (seq-empty-p stored)))'),
    # `techo-sync--may-step-p' beside it is a backstop, reached alone by no record known.
    (SYNC, 'metadata-while-an-edit-is-pending',
     '         (techo-sync--at-rest-p record) (techo-sync--may-step-p record)\n         (not (cl-some',
     '         (techo-sync--may-step-p record)\n         (not (cl-some'),
    (SYNC, 'metadata-line-owed-without-proof',
     '(or (memq key was) (memq key before))',
     '(or (memq key was) (plist-get record :save))'),
    (SYNC, 'metadata-write-recovered-as-the-feed-s',
     '     ((and (plist-get intent :lines) (equal hash (plist-get intent :after)))',
     '     ((and nil (plist-get intent :lines) (equal hash (plist-get intent :after)))'),
    (SYNC, 'metadata-under-a-lifecycle-wish',
     "'(:gone :purged :trash :life :waiting :unmanage)",
     "'(:gone :purged :trash :waiting :unmanage)"),
    (SYNC, 'metadata-under-a-command-unsent',
     '         (not (techo-sync--status-wanted record))\n         owed)))',
     '         owed)))'),
    (SYNC, 'metadata-ends-a-merge-s-undo',
     '(plist-put (copy-sequence merge) :merged value)\n                                             merge)',
     'merge\n                                             merge)'),
    (SYNC, 'line-taken-out-sent-as-an-edit',
     '              (or (and (eq (plist-get save :tags) :keep)\n                       (or (null',
     '              (or (and nil\n                       (or (null'),
    # The mark's one exception: without it the Note is held for good.
    (SYNC, 'line-taken-out-no-edit-while-given-up',
     '                       (or (null (plist-get record :given-up))\n                           (eq (plist-get agreed :tags) :keep)))\n',
     '                       t)\n'),
    (SYNC, 'acknowledgment-holds-the-next-version',
     '            (not (techo-sync-pending-p record))\n            (not (techo-sync--move-pending-p record)))))',
     '            (null (plist-get record :tag-ack))\n            (not (techo-sync-pending-p record))\n            (not (techo-sync--move-pending-p record)))))'),
    # M4a2b: the give-up rule from rest.  An ID dropped too soon, and a late copy of the
    # refused write comes back as another device's edit.
    (SYNC, 'rest-asked-at-the-if-match',
     '         (> (or (cdr marked) 0) (techo-sync--expected record))\n',
     '         (>= (or (cdr marked) 0) (techo-sync--expected record))\n'),
    (SYNC, 'rest-missing-if-match-as-zero',
     '         (cl-every (lambda (given) (natnump (plist-get given :if-match))) given-up))))',
     '         t)))'),
    (SYNC, 'rest-any-404-is-final',
     '           (never (and (eql status 404) (equal (alist-get \'code json) "unknown_request")))\n           (landed',
     '           (never (eql status 404))\n           (landed'),
    (SYNC, 'rest-unmarked-answer-taken',
     '       ((or (not (or never landed))\n            (not (equal (techo-http-mark answer) (plist-get record :base-mark))))\n',
     '       ((not (or never landed))\n'),
    (SYNC, 'rest-base-mark-not-checked',
     '         synced (equal (plist-get record :base-mark) synced)\n', '         synced\n'),
    # The review: a revision shown before a restore says nothing of the restored node.
    (SYNC, 'rest-revision-of-another-mark-counts',
     '         (equal (car marked) synced))))', '         t)))'),
    (SYNC, 'rest-asks-over-an-edit-pending',
     '  (and (techo-sync--rest-past-p record synced)\n       (not (techo-sync-pending-p record))))',
     '  (and (techo-sync--rest-past-p record synced)))'),
    # `:attempt' and `:in-flight' are backstops: none rests in `idle' while the feed holds the wire.
    (SYNC, 'rest-asks-about-a-node-chosen',
     '         (not (techo-sync--chosen-p record))\n         (cl-every (lambda (given)',
     '         (cl-every (lambda (given)'),
    (SYNC, 'rest-asks-with-a-move-owed',
     "'(:attempt :in-flight :owed :settle :review :gone :intent)", "'(:attempt :in-flight :settle :review :gone :intent)"),
    (SYNC, 'rest-answer-taken-over-a-write-not-decided',
     "'(:attempt :in-flight :owed :settle :review :gone :intent)", "'(:attempt :in-flight :owed :settle :review :gone)"),
    (SYNC, 'rest-another-request-s-change-is-ours',
     '    (and (equal (alist-get \'request json) rid) (equal (alist-get \'id json) id)\n',
     '    (and (equal (alist-get \'id json) id)\n'),
    # The review: one ID's odd answer would hold every other node's version back, each poll.
    (SYNC, 'rest-one-id-s-answer-ends-the-catch-up',
     '  (if (not (techo-sync-read-unanswered-p (plist-get answer :status)))\n      (techo-sync--rest-passed id)\n',
     '  (if nil\n      (techo-sync--rest-passed id)\n'),
    # And so the node is read before its last ID is settled: the hold is the IDs left.
    (SYNC, 'rest-every-id-dropped-on-the-first-unknown',
     '                  (plist-put :given-up (others :given-up))\n                  (plist-put :kept (others :kept)))))',
     '                  (plist-put :given-up nil)\n                  (plist-put :kept nil))))'),
    (SYNC, 'rest-landing-taken-as-unknown',
     '       ((and landed (> landed (plist-get (plist-get record :base) :revision)))\n',
     '       ((and nil landed (> landed (plist-get (plist-get record :base) :revision)))\n'),
    (SYNC, 'rest-answer-taken-past-its-rest',
     '       ((not (and (techo-sync--rest-past-p record (plist-get (techo-store-sync techo-sync--store)\n'
     '                                                             :synced))\n',
     '       ((not (and record\n'),
    # M4a2c: what waits, across a start again.  The parent the old history showed kept: a move to it is not
    # sent, with no word.  The number kept: an edit goes to a node in the trash.  A number not known taken as
    # none: a command goes past a version that waits.
    (SYNC, 'start-again-parent-kept',
     '                                     (append (list :revision nil :why (plist-get behind :why))\n',
     '                                     (append (plist-put (copy-sequence behind) :revision nil)\n'),
    (SYNC, 'start-again-number-kept',
     '                                     (append (list :revision nil :why (plist-get behind :why))\n',
     '                                     (append (list :revision (plist-get behind :revision) :why (plist-get behind :why))\n'),
    # An untrash the restore took back kept: the edit held goes to the node in the trash.
    (SYNC, 'start-again-untrash-kept-past-a-restore',
     '      (when (and restored (plist-get record :untrashed))\n',
     '      (when (and nil restored (plist-get record :untrashed))\n'),
    (SYNC, 'command-sent-past-a-version-with-no-number',
     '  (or (techo-sync--unnumbered-p record)\n      (> (or', '  (or nil\n      (> (or'),
    (NOTE, 'metadata-write-not-judged',
     '                 (equal (plist-put want :props nil) (plist-put (copy-sequence now) :props nil)))\n            (list :text new)',
     '                 t)\n            (list :text new)'),
    (NOTE, 'metadata-write-ends-the-text-at-the-drawer',
     '                          (substring text (+ start (length (techo-note--drawer-render old))))))',
     '                          ""))'),
    (TAGS, 'tags-removed-remotely-come-back', '(append (seq-difference words removed) added)', '(append words added)'),
    (TAGS, 'tags-local-addition-dropped', '(append (seq-difference words removed) added)',
     '(append (seq-intersection words (seq-intersection base remote)) added)'),
    (TAGS, 'tags-remote-addition-dropped', '(append (seq-difference words removed) added)', '(append (seq-difference words removed) nil)'),
    (TAGS, 'tags-unproven-word-merged-past-a-removal', '      (if (and unproven removed)\n', '      (if (and nil unproven removed)\n'),
    (TAGS, 'tags-over-fifty-sent', '          (if (> (length tags) techo-tags-most)\n', '          (if (and nil (> (length tags) techo-tags-most))\n'),
    (TAGS, 'tags-over-fifty-cut', "              (list :review 'too-many (length tags))\n", '              (list :tags (seq-take tags techo-tags-most))\n'),
    (TAGS, 'tags-no-line-sent-as-an-empty-list', '((eq local :keep) (list :tags :keep))', '((eq local :keep) (list :tags []))'),
    (TAGS, 'tags-unknown-base-merged', "((null base) (list :review 'no-base))", "((and nil base) (list :review 'no-base))"),
    (TAGS, 'tags-acknowledgment-proves-any-set', "  (if (and ack (equal (techo-tags--set (append tags nil))\n                      (techo-tags--set (append (car ack) nil))))\n",
     '  (if ack\n'),
    (SYNC, 'decide-title-on-both-sides-taken', "       ((null title) '(:fact merge-conflict :reason title))\n",
     ''),
    (SYNC, 'decide-tags-after-the-title', "       ((plist-member tags :review)\n        (list :fact 'merge-conflict :reason 'tags :tags (cdr tags)))\n       ((null title) '(:fact merge-conflict :reason title))\n",
     "       ((null title) '(:fact merge-conflict :reason title))\n       ((plist-member tags :review)\n        (list :fact 'merge-conflict :reason 'tags :tags (cdr tags)))\n"),
    (SYNC, 'decide-same-change-conflicts', '        ((or (equal remote base) (equal local remote)) (list local))))',
     '        ((equal remote base) (list local))))'),
    (SYNC, 'decide-never-kept', '       ((and (equal (plist-get body :merged) (plist-get save :body))',
     '       ((and nil (equal (plist-get body :merged) (plist-get save :body))'),
    # M3a4: a head at or below the revision sent stops at once (the owner's decision 9).
    (SYNC, 'head-not-past-decided', '         (natnump expected)\n         (not (techo-sync-head-past-p expected node))',
     '         nil\n         (not (techo-sync-head-past-p expected node))'),
    # M3e8a: re-pointed; a 404 not Techo's is a fault there too.
    (SYNC, 'head-with-no-revision-decided',
     '             (or (and node (natnump (plist-get (plist-get record :attempt) :if-match))\n'
     '                      (not (natnump (plist-get node :revision))))\n',
     '             (or nil\n'),
    (SYNC, 'head-read-not-sent', "    ('send-get 'get)",
     "    ('send-get nil)"),
    (SYNC, 'head-read-lost-not-due', "         ('(upload . checking) 'recover)",
     "         ('(upload . checking) nil)"),
    (SYNC, 'checking-stops', '    (upload idle waiting refused checking fetching looking merging review))',
     '    (upload idle waiting refused fetching looking merging review))'),
    (SYNC, 'merging-stops', '    (upload idle waiting refused checking fetching looking merging review))',
     '    (upload idle waiting refused checking fetching looking review))'),
    (SYNC, 'review-stops', '    (upload idle waiting refused checking fetching looking merging review))',
     '    (upload idle waiting refused checking fetching looking merging))'),
    (SYNC, 'kept-refusal-ignored', "                '(refusal-stands))))",
     '                nil)))'),
    (SYNC, 'apply-refusal-ignored', '             (when (techo-sync--apply-refusal-stands-p record decision)\n',
     '             (when nil\n'),
    (SYNC, 'apply-refused-request-not-merged', '                             (plist-put (copy-sequence refused) :value\n                                        (techo-sync--need context :value))',
     '                             refused'),
    (SYNC, 'kept-agrees-what-was-sent',
     '                   :agreed (techo-sync--agreed-on head text (plist-get record :tag-ack)\n'
     '                                                  record))))',
     '                   :agreed (cons (techo-sync--sent record) (techo-sync--sent-hash record)))))'),
    (SYNC, 'apply-agrees-the-merge', '             (list :base head :agreed (techo-sync--agreed-on head text nil record))))',
     '             (list :base head :agreed (cons (plist-get context :value) nil))))'),
    # M3b3: re-pointed; a file agrees as it is only of the node's kind and under its parent.
    (SYNC, 'agreed-on-the-file-as-it-is', '    (cond (as-it-is (cons value (techo-sync--node-hash record text)))',
     '    (cond (value (cons value (techo-sync--node-hash record text)))'),
    # M3b4b: re-pointed; the content is judged first, the parent after it.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'agreed-at-the-head-injected',
     '         (content (and value (techo-sync--at-base-p value node ack\n',
     '         (content (and nil value (techo-sync--at-base-p value node ack\n'),
    (SYNC, 'apply-rests-on-the-old-base', '             (list :base head :agreed (techo-sync--agreed-on head text nil record))))',
     '             (list :base (plist-get record :base) :agreed (techo-sync--agreed-on head text nil record))))'),
    (SYNC, 'merge-sent-with-the-refused-id', '                      :rid (techo-sync--need context :rid-new)\n',
     '                      :rid (or (car (plist-get old :outcome)) (techo-sync--need context :rid-new))\n'),
    (SYNC, 'review-not-kept', "        ((and (eq (plist-get record :state) 'review) (not (eq before 'review))\n              (or (plist-get decision :reason)",
     "        ((and nil (eq (plist-get record :state) 'review) (not (eq before 'review))\n              (or (plist-get decision :reason)"),
    (SYNC, 'review-keeps-no-mark-after-a-412', '                         :node head :mark mark)))',
     '                         :node head)))'),
    # M2b4: re-pointed to the kind's first clause, which `undone' follows.
    (SYNC, 'review-reason-dropped', "         (list :kind (cond ((plist-get review :reason))\n",
     "         (list :kind (cond (nil)\n"),
    (SYNC, 'review-result-is-the-event', "    (cond ((and (memq 'merge-conflict facts)\n                (if (plist-get decision",
     "    (cond ((and nil (memq 'merge-conflict facts)\n                (if (plist-get decision"),
    (SYNC, 'review-untold', '  (when (and (plist-get after :review) (not (plist-get before :review)))\n',
     '  (when nil\n'),
    (SYNC, 'review-ended-keeps-the-request', "(dolist (key '(:review :attempt :given-up",
     "(dolist (key '(:review :given-up"),
    (SYNC, 'apply-never-due', '    (unless techo-sync--in-event (techo-sync--apply-due))\n',
     ''),
    (SYNC, 'apply-from-the-last-save', '      (let* ((merging (plist-put (copy-sequence record) :save local))',
     '      (let* ((merging (copy-sequence record))'),
    # M3c5's review: re-pointed; the merge's file problem is judged with the head it writes.
    (SYNC, 'apply-write-unblocked', '                       (or (techo-sync--file-problem record t (plist-get record :head) read)\n                           (techo-sync--write-problem id record))))',
     '                       (techo-sync--file-problem record t (plist-get record :head) read)))'),
    (SYNC, 'apply-file-unchecked', '         (why (or problem (techo-sync--merge-problem record read local))))',
     '         (why problem))'),
    (SYNC, 'apply-busy-ignored', '         (why (techo-sync--judge-buffers file buffers (plist-get read :text)\n                                         (techo-sync--busy-p))))',
     '         (why (techo-sync--judge-buffers file buffers (plist-get read :text)\n                                         nil)))'),
    (SYNC, 'apply-conflict-written', "          ('merge-conflict (techo-sync--apply-step id merging decision (plist-get read :hash)))\n",
     ''),
    (SYNC, 'apply-unholdable-written', '          ((guard (plist-get injected :refused))\n',
     '          ((guard (and nil (plist-get injected :refused)))\n'),
    (SYNC, 'apply-held-told-each-time', '    (if (equal why (plist-get record :apply-held))',
     '    (if nil'),
    (SYNC, 'apply-intent-not-committed', '                    (techo-sync--put-record id\n                                            (plist-put (techo-sync-record id) :intent intent))))',
     '                    nil))'),
    (SYNC, 'apply-taken-outside-an-event', '  (techo-sync--event\n   (lambda ()\n     (let* ((record (techo-sync--lines-noted (techo-sync-record id) text))\n            (value (plist-get (techo-sync--node-project record text) :value))',
     '  (funcall\n   (lambda ()\n     (let* ((record (techo-sync--lines-noted (techo-sync-record id) text))\n            (value (plist-get (techo-sync--node-project record text) :value))'),
    # M2b4: re-pointed into the record that now reaches back past an earlier merge.
    (SYNC, 'apply-undo-not-kept', '                  (plist-put :apply-held nil)\n                  (plist-put :merge (list',
     '                  (plist-put :apply-held nil)\n                  (plist-put :merge-not (list'),
    (SYNC, 'apply-recovered-as-a-feed-write', '     ((and (plist-get intent :apply) (equal hash (plist-get intent :after)))\n',
     '     ((and nil (equal hash (plist-get intent :after)))\n'),
    (SYNC, 'merging-save-waits-for-a-poll', "            (run-at-time 0 nil #'techo-sync--pump-timer))",
     '            nil)'),
    # M2b3 round 2 (the review): a 412's review ends at a restore and is not resolved from before one;
    # a merge from before a missed restore stops; the head's props; an odd head read; words.
    (SYNC, 'review-kept-through-a-restore', "        ((and (eq before 'review) (not (eq (plist-get record :state) 'review))",
     "        ((and nil (eq before 'review) (not (eq (plist-get record :state) 'review))"),
    (SYNC, 'review-412-resolved-under-another-mark', '                    (and synced (not (equal (plist-get review :mark) synced)))))',
     '                    nil))'),
    (SYNC, 'review-412-resolved-while-held', '                (or (plist-get record :held)\n',
     '                (or nil\n'),
    # M2b4: re-pointed to the test that now lets an undone merge's review keep its mark too, and narrowed to
    # `restored', so it and `undone-review-refused-under-another-mark' each hold one kind to the mark.
    (SYNC, 'review-restored-refused-under-another-mark', "'(restored undone)))", "'(undone)))"),
    # M2d2 round 2: re-pointed past the argument that says the file was deleted.
    # M4c1: both re-pointed; a keep is judged against what a view showed, and a take reads its file once.
    (SYNC, 'resolve-keeps-without-the-synced-mark', '                                      record read nil (techo-sync--modified-p file)\n                                      (plist-get (techo-store-sync techo-sync--store) :synced)\n',
     '                                      record read nil (techo-sync--modified-p file) nil\n'),
    (SYNC, 'resolve-takes-without-the-synced-mark', '                   record read t nil\n                   (plist-get (techo-store-sync techo-sync--store) :synced)\n',
     '                   record read t nil nil\n'),
    (SYNC, 'merge-under-a-missed-restore', '     ((not (equal (plist-get record :base-mark) synced))\n      ;; Rule 2',
     '     ((and nil (not (equal (plist-get record :base-mark) synced)))\n      ;; Rule 2'),
    # M3a1: re-pointed to the TECHO_AT Decide merges as one value.
    # M3c5: re-pointed; a Task's props merge too.
    # M3c6's review: re-pointed; the status rebases from the base.
    # M3c7: re-pointed; the status rebased is Decide's, given.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'merge-keeps-the-saves-props',
     '                                      (plist-put :props\n                                                 (if contact (car props)\n                                                   (techo-sync--merged-props\n                                                    save head base (car at) (car deadline)\n                                                    (car scheduled) (car status))))',
     '                                      (plist-put :props (plist-get save :props))'),
    (SYNC, 'kept-ignores-the-props', '             (equal (car at) (techo-sync--at save))\n', ''),
    (SYNC, 'merge-another-id-taken', '          ((not (equal (plist-get local :id) (plist-get record :id)))',
     '          ((and nil (not (equal (plist-get local :id) (plist-get record :id))))'),
    (SYNC, 'head-revision-not-a-number-decided', '    (and (natnump revision) (> revision expected))))',
     '    (> revision expected)))'),
    (SYNC, 'head-lacking-merged', '     ((techo-sync--head-lacks record event answer)\n      (techo-sync--stop id',
     '     ((and nil (techo-sync--head-lacks record event answer))\n      (techo-sync--stop id'),
    (SYNC, 'head-lacking-title-unchecked', '         (not (and (stringp (plist-get node :body)) (stringp (plist-get node :title))))',
     '         (not (stringp (plist-get node :body)))'),
    (SYNC, 'head-read-spent-words-of-the-table', '        (list :stop (or (techo-sync--unanswered record event facts)',
     '        (list :stop (or nil'),
    (SYNC, 'merge-hold-shows-the-signal', '               (techo-note-changed-underneath\n                (techo-sync--apply-held\n',
     '               (techo-note-not-a-signal\n                (techo-sync--apply-held\n'),
    # M2b4: undo a merge.  Each refusal of `techo-sync-undo-problem'; the undo writes the file's text from
    # before the merge; its intent commits with the review, so nothing is sent till the person resolves; the
    # acknowledgement drops the undo record; the review rests on the base, not the merged head; a save that
    # changes the body drops the undo record; recovery of an undo cut short; the undo's own command is no
    # command to wait for; an undone merge's review survives a confirmation and keeps an older mark.
    # M3c4: re-pointed; a Task is refused first.
    # M3c5: re-pointed; a Task's merge is undone as a Note's.
    (SYNC, 'undo-no-merge-unchecked', '    (cond ((null merge) (format "%s has no merge to undo" name))', '    (cond ((and nil (null merge)) (format "%s has no merge to undo" name))'),
    (SYNC, 'undo-stopped-unchecked', '          (hold (format "%s\'s merge cannot be undone now: %s" name hold))',
     '          ((and nil hold) (format "%s\'s merge cannot be undone now: %s" name hold))'),
    (SYNC, 'undo-review-unchecked', '          ((plist-get record :review)\n           (format "%s is in review: resolve it first',
     '          ((and nil (plist-get record :review))\n           (format "%s is in review: resolve it first'),
    (SYNC, 'undo-settle-unchecked', '          ((plist-get record :settle)\n           (format "%s is to be read again since',
     '          ((and nil (plist-get record :settle))\n           (format "%s is to be read again since'),
    (SYNC, 'undo-request-out-unchecked', "          ((or (plist-get record :in-flight) (plist-get record :owed)\n               (not (eq (plist-get record :state) 'idle)))\n",
     "          ((and nil (or (plist-get record :in-flight) (plist-get record :owed)\n               (not (eq (plist-get record :state) 'idle))))\n"),
    (SYNC, 'undo-unsaved-edits-unchecked', '          (modified (format "%s has unsaved edits in a buffer: revert them',
     '          ((and nil modified) (format "%s has unsaved edits in a buffer: revert them'),
    # M3c5's review: re-pointed; a Task's closed is aside when the file is compared with the merge.
    (SYNC, 'undo-changed-file-unchecked', '          ((not (techo-sync--same-save-p value (plist-get merge :merged)))\n',
     '          ((and nil (not (techo-sync--same-save-p value (plist-get merge :merged))))\n'),
    # M3a1: re-pointed; the undo writes the file's projection before the merge, TECHO_AT too.
    # M3b3b: re-pointed; the undone value keeps a parent the merge took.
    (SYNC, 'undo-writes-the-merge', '        (copy-sequence local)\n',
     '        (copy-sequence (plist-get merge :merged))\n'),
    (SYNC, 'undo-not-reviewed', '                                     (plist-put :review (techo-sync-undone-review now))\n',
     ''),
    (SYNC, 'undo-keeps-the-undo-record', '                   (plist-put :hash hash)\n                   (plist-put :merge nil)\n',
     '                   (plist-put :hash hash)\n'),
    (SYNC, 'undo-review-on-the-remote', '          :node base :mark (plist-get record :base-mark))))',
     '          :node (plist-get (plist-get record :merge) :remote) :mark (plist-get record :base-mark))))'),
    (SYNC, 'undo-busy-by-its-own-command', "(eq this-command 'techo-sync-undo-merge)",
     'nil'),
    (SYNC, 'save-keeps-the-undo-record', '                     (plist-put record :merge nil)\n',
     '                     record\n'),
    (SYNC, 'undo-recovery-keeps-the-review', '                                             (plist-put record :review nil)\n',
     '                                             record\n'),
    (SYNC, 'undo-recovered-as-a-feed-write', '     ((and (plist-get intent :undo) (equal hash (plist-get intent :after)))\n',
     '     ((and nil (plist-get intent :undo) (equal hash (plist-get intent :after)))\n'),
    (SYNC, 'undo-changed-recovery-keeps-the-undo', '     ((plist-get intent :undo)\n      ;; Neither the merge',
     '     ((and nil (plist-get intent :undo))\n      ;; Neither the merge'),
    # M3e9: re-pointed; an attach's review stays too.
    (SYNC, 'settled-lifts-an-undone-review', '    (if (or (plist-get review :undone) (plist-get review :attached))\n        (plist-put record :review',
     '    (if nil\n        (plist-put record :review'),
    (SYNC, 'undone-review-refused-under-another-mark', "'(restored undone)))",
     "'(restored)))"),
    # M2b4 round 2 (the review): a resolve waits for an undo's acknowledgement; a gone Note is neither undone
    # nor taken; one test for a file holding the merge; an undo after two merges reaches the text saved; the
    # merge's TECHO_AT kept; a blocked undo; an undo's words.
    (SYNC, 'resolve-intent-unchecked', '          ((plist-get record :intent) (techo-sync--intent-words record))\n          ((and theirs',
     '          ((and nil (plist-get record :intent)) (techo-sync--intent-words record))\n          ((and theirs'),
    (SYNC, 'take-gone-unchecked', '          ((and theirs (plist-get record :gone))',
     '          ((and nil theirs (plist-get record :gone))'),
    (SYNC, 'undo-gone-unchecked', '          ((plist-get record :gone)\n           (format "%s is gone on the server, so its merge',
     '          ((and nil (plist-get record :gone))\n           (format "%s is gone on the server, so its merge'),
    # M3c5's review: re-pointed; a Task's closed is aside when saves are compared.
    (SYNC, 'save-drops-the-undo-on-the-body-only', '(and merged (not (techo-sync--same-save-p value merged)))',
     '(and merged (not (equal (plist-get value :body) (plist-get merged :body))))'),
    (SYNC, 'merge-undo-not-chained',
     '(chained (and earlier (techo-sync--same-save-p (plist-get intent :local)\n'
     '                                                        (plist-get earlier :merged)))))',
     '(chained nil))'),
    # M3a1: what this once killed is the rule now; the old rule, the merge's TECHO_AT kept, is the mutant.
    # M3b3b: re-pointed; the undone value keeps a parent the merge took.
    (SYNC, 'undo-keeps-the-merges-techo-at', '        (copy-sequence local)\n',
     '        (plist-put (copy-sequence local) :props\n                   (plist-get (plist-get merge :merged) :props))\n'),
    # M3c5's review: re-pointed; the undo's file problem is judged with the value it writes.
    (SYNC, 'undo-write-unblocked', '                    (or (techo-sync--file-problem record t\n'
     '                                                  (plist-get (plist-get record :merge) :merged)\n'
     '                                                  read)\n'
     '                        (techo-sync--write-problem id record)))))',
     '                    (techo-sync--file-problem record t\n'
     '                                              (plist-get (plist-get record :merge) :merged)\n'
     '                                              read))))'),
    (SYNC, 'undo-hold-says-poll-again', '"then poll again" "then run M-x techo-sync-undo-merge again"',
     '"then poll again" "then poll again"'),
    (SYNC, 'undo-changed-review-keeps-its-words', '(techo-sync--undone-words record t)',
     '(techo-sync--undone-words record)'),
    # M2b5: the give-up rule after a 412, and a hold not as it was.  An upload's lookup is sent, carried on from and due
    # again outside a hold; after the lookups the head read before them is decided, from a revision past every
    # request's, the file's text read for it; a hold is reviewed, `restored', never merged, and a restore
    # learnt ends that review; the shell's own stops; a lookup unanswered, and a given-up write found landed,
    # each in words of their own.
    (SYNC, 'lookup-not-sent', "    ('send-lookup 'lookup)",
     "    ('send-lookup nil)"),
    (SYNC, 'looking-stops', '    (upload idle waiting refused checking fetching looking merging review))',
     '    (upload idle waiting refused checking fetching merging review))'),
    (SYNC, 'lookup-lost-not-due', "         ('(upload . looking) 'recover)\n         ('(upload . fetching)",
     "         ('(upload . looking) (and (techo-sync--mark-read-p record) 'recover))\n         ('(upload . fetching)"),
    (SYNC, 'lookup-never-decides', "                    ((or 'apply 'found 'not-so-far 'fault 'recover 'resume)",
     "                    ((or 'apply 'found 'fault 'recover 'resume)"),
    (SYNC, 'held-request-merged', "             (if (plist-get record :held)\n                 '(:fact merge-conflict :restored t)",
     "             (if nil\n                 '(:fact merge-conflict :restored t)"),
    (SYNC, 'expected-ignores-given-up', "         (mapcar (lambda (g) (or (plist-get g :if-match) 0)) (plist-get record :given-up))))",
     "         nil))"),
    (SYNC, 'head-not-past-decides-nothing', "    ('fault '(head-not-past))",
     "    ('fault nil)"),
    (SYNC, 'shell-stops-ignored', '         (beyond (seq-some (lambda (fact) (assq fact techo-sync--shell-stops)) facts))',
     '         (beyond nil)'),
    (SYNC, 'held-review-not-kept', '              (or (plist-get decision :reason) (plist-get decision :restored)))',
     '              (plist-get decision :reason))'),
    (SYNC, 'held-review-outlives-a-restore', "        ((and (eq before 'review) (not (eq (plist-get record :state) 'review)))",
     "        ((and (eq before 'review) (not (eq (plist-get record :state) 'review))\n"
     "              (plist-get (plist-get record :review) :reason))"),
    (SYNC, 'held-review-result-unsaid', "(if (plist-get decision :restored) 'restored (plist-get decision :reason))",
     "(plist-get decision :reason)"),
    (SYNC, 'lookup-text-unread', "(and (memq event '(head not-so-far))",
     "(and (eq event 'head)"),
    (SYNC, 'lookup-unanswered-words-of-the-table', "         ('looking (techo-sync--unlooked record (memq 'budget-spent facts))))))",
     "         ('looking nil))))"),
    (SYNC, 'lookup-stall-words-generic', "                      ((and (eq (plist-get record :stage) 'looking) (not (plist-get record :held)))",
     "                      ((and nil (eq (plist-get record :stage) 'looking) (not (plist-get record :held)))"),
    (SYNC, 'given-up-landing-said-as-own', "    (and outcome attempt (not (equal (car outcome) (plist-get attempt :rid))))))",
     "    nil))"),
    # M2b5 round 2: a restore learnt while looking outside a hold is taken as in `checking'; a save in a held
    # request's review is kept, an acknowledgment of its tags with it; a lookup's stall says how many are left
    # when answered; a PUT's missing echoes are not a read's cause; one resume reads again after a stop past
    # the budget; Decide's merge only once no given-up ID is left to ask; a held lookup's fault keeps the
    # table's words; a held review says a change of life.
    (SYNC, 'looking-restore-not-taken-as-checking', "    (if (and (eq event 'restore-learned) (eq state 'looking)",
     "    (if (and nil (eq event 'restore-learned) (eq state 'looking)"),
    (SYNC, 'held-review-save-stops', '     ((and events (techo-sync--held-review-p record))',
     '     ((and nil events (techo-sync--held-review-p record))'),
    (SYNC, 'held-review-save-keeps-any-ack', '                             (and ack (techo-sync--same-raw (plist-get value :tags)',
     '                             (and ack (or t (plist-get value :tags)'),
    (SYNC, 'lookup-stall-left-unsaid', "  (if (memq (plist-get record :result) '(found not-so-far))",
     "  (if nil"),
    (SYNC, 'unechoed-said-at-a-read-stall', "                            (not (memq (plist-get record :stage) '(checking looking))))",
     "                            t)"),
    (SYNC, 'read-stop-resumed-on-the-spent-budget', "                                (memq (plist-get record :state) '(checking looking))))",
     "                                nil))"),
    (SYNC, 'decision-made-while-ids-pending',
     "(<= (seq-count #'techo-sync--unsettled-p (plist-get record :given-up))\n                 (if (eq event 'not-so-far) 1 0))",
     "t"),
    (SYNC, 'unanswered-for-a-held-lookup', "       (not (plist-get record :held))\n       (pcase (plist-get record :state)",
     "       (pcase (plist-get record :state)"),
    # M3a4: re-pointed into the words of each change.
    (SYNC, 'life-change-unsaid', '      ("archived" ", archived on the server meanwhile', '      ("x" ", archived on the server meanwhile'),
    (SYNC, 'life-change-trash-unsaid', '      ("trashed" ", trashed on the server meanwhile', '      ("x" ", trashed on the server meanwhile'),
    # M2c2: the client backs off as a whole.  What fails (any 5xx, a 429, no answer but the client's own refusal);
    # the wait after it (doubling to its most, the jitter, Retry-After a floor, its end kept for a command); the
    # gate in the pump and in `owe'; the probe and its answer through the sync; the end of the wait (a probe's
    # answer lifts it, a real request's ends it); what is said; a command's answers aside; a command tries the
    # server now; the session's end; a read's or a lookup's 5xx or 429 a fault; a page's pausing the feed.
    (SYNC, 'backoff-429-not-a-failure', '(or (= status 429) (<= 500 status 599))', '(<= 500 status 599)'),
    (SYNC, 'backoff-502-not-a-failure', '(or (= status 429) (<= 500 status 599))',
     "(or (= status 429) (memq status '(500 503 504)))"),
    (SYNC, 'backoff-4xx-a-failure', '(or (= status 429) (<= 500 status 599))', '(or (= status 429) (<= 400 status 599))'),
    (SYNC, 'backoff-past-5xx-a-failure', '(or (= status 429) (<= 500 status 599))', '(or (= status 429) (<= 500 status))'),
    (SYNC, 'backoff-silence-not-a-failure', '          (lost (let ((detail (plist-get answer :detail)))',
     '          ((and nil lost) (let ((detail (plist-get answer :detail)))'),
    (SYNC, 'backoff-refusal-a-failure', "    (cond ((eq lost 'refused) nil)\n", '    (cond\n'),
    (SYNC, 'backoff-fails-not-counted', '(fails (1+ (or (plist-get down :fails) 0)))', '(fails 1)'),
    (SYNC, 'backoff-not-doubled', '(doubled (* first (expt 2 (min 30 (1- fails)))))', '(doubled (* first 1))'),
    (SYNC, 'backoff-doubling-overflows', '(expt 2 (min 30 (1- fails)))', '(expt 2 (1- fails))'),
    (SYNC, 'backoff-jitter-ignored', '(jittered (* doubled stretch))', '(jittered doubled)'),
    (SYNC, 'backoff-most-ignored', '(own (min (or most jittered) jittered))', '(own jittered)'),
    (SYNC, 'backoff-retry-after-ignored', '(wait (max own (or held 0)))', '(wait own)'),
    (SYNC, 'backoff-floor-not-kept', ':floor (and held (+ now held))', ':floor nil'),
    (SYNC, 'backoff-wait-holds-at-its-end', '    (and until (< now until))))', '    (and until (<= now until))))'),
    (SYNC, 'backoff-jitter-past-one', '(/ (random 1001) 1000.0))', '(/ (random 5001) 1000.0))'),
    (SYNC, 'backoff-most-not-five-minutes', '(defcustom techo-sync-backoff-most 300', '(defcustom techo-sync-backoff-most 60'),
    (SYNC, 'backoff-gate-ignored', "    (techo-sync--event #'techo-sync--pump-gated)))",
     "    (techo-sync--event #'techo-sync--pump-1)))"),
    (SYNC, 'backoff-pump-ignores-the-wait', "    ('wait nil)\n", ''),
    (SYNC, 'backoff-wait-not-kept', "        ((techo-sync-down-p techo-sync--down (float-time)) 'wait)",
     "        (nil 'wait)"),
    (SYNC, 'backoff-probe-skipped', "        (t 'probe)))", "        (t 'open)))"),
    (SYNC, 'backoff-owe-ignores-the-gate', '                (plist-get techo-sync--down :until)\n', ''),
    (SYNC, 'backoff-probe-answer-unmarked', '                         (lambda () (techo-sync--sync-answer answer nil)))))',
     "                         #'ignore)))"),
    (SYNC, 'backoff-probe-not-marked', "                    nil nil nil 'probe))", '                    nil nil nil nil))'),
    (SYNC, 'backoff-command-not-marked', "    (techo-sync--send request label (lambda (got _token) (setq answer got)) key\n"
     "                      nil nil 'command)",
     '    (techo-sync--send request label (lambda (got _token) (setq answer got)) key)'),
    (SYNC, 'backoff-command-gates', "      (unless (eq kind 'command)\n        (techo-sync--server-answered",
     '      (unless nil\n        (techo-sync--server-answered'),
    (SYNC, 'backoff-most-nil-still-waits', '(why (and techo-sync-backoff-most (techo-sync-failure answer))))',
     '(why (techo-sync-failure answer)))'),
    # M2c3 round 2: these three re-pointed, the wait's start now told once per cause.
    (SYNC, 'backoff-timer-not-armed',
     "           (techo-sync--down-arm)\n           (let ((cause (plist-get techo-sync--down :why)))",
     '           (let ((cause (plist-get techo-sync--down :why)))'),
    (SYNC, 'backoff-wait-said-each-time',
     "(if (or (plist-get down :asked)\n                                      (not (equal cause (alist-get 'wait techo-sync--said))))\n"
     "                                  'user 'step)",
     "'user"),
    (SYNC, 'backoff-asked-failure-unsaid', '(if (or (plist-get down :asked)\n', '(if (or nil\n'),
    (SYNC, 'backoff-reset-by-the-probe', '          (probe\n           ;; The timer has run',
     '          ((and nil probe)\n           ;; The timer has run'),
    (SYNC, 'backoff-probe-success-ignored', '(plist-put :until nil)', '(plist-put :until (plist-get down :until))'),
    (SYNC, 'backoff-never-cleared', '          (t (techo-sync--down-end)))))', '          (t (ignore)))))'),
    (SYNC, 'backoff-end-unsaid', "(techo-sync--log 'user \"the server answers again: syncing goes on\")",
     "(techo-sync--log 'step \"the server answers again: syncing goes on\")"),
    (SYNC, 'backoff-command-waits', '(plist-put :until now)', '(plist-put :until (plist-get down :until))'),
    (SYNC, 'backoff-command-probe-unmarked', '(plist-put :asked t)', '(plist-put :asked nil)'),
    (SYNC, 'backoff-command-ignores-retry-after', '(if (and (plist-get down :floor) (< now (plist-get down :floor)))',
     '(if nil'),
    (SYNC, 'backoff-command-timer-kept', "        (techo-sync--down-arm)\n        (techo-sync--log 'step \"a command tries",
     "        (techo-sync--log 'step \"a command tries"),
    # M3c4: re-pointed; a command is given its position.
    (SYNC, 'backoff-command-not-asked-now', '(techo-sync--command (lambda () (techo-sync--ask-now) (funcall function)) position))', '(techo-sync--command function position))'),
    (SYNC, 'poll-not-asked-now', "(techo-sync--command-now #'techo-sync--poll))", "(techo-sync--command #'techo-sync--poll))"),
    (SYNC, 'push-not-asked-now', '(techo-sync--command-now (lambda () (techo-sync--open) (techo-sync--pump))))',
     '(techo-sync--command (lambda () (techo-sync--open) (techo-sync--pump))))'),
    # M3c4: re-pointed; a command is given its position.  M3c8b: re-pointed; a Note a
    # promotion reserves carries the promotion on first.
    (SYNC, 'resume-not-asked-now',
     '  (techo-sync--command-now\n   (lambda ()\n     (techo-sync--open)\n     (let ((record (techo-sync--node-at file)))\n       (if (plist-get record :promotion)',
     '  (techo-sync--command\n   (lambda ()\n     (techo-sync--open)\n     (let ((record (techo-sync--node-at file)))\n       (if (plist-get record :promotion)'),
    # M2d1: re-pointed past the Note found by its old name.
    (SYNC, 'resolve-not-asked-now',
     '  (techo-sync--command-now\n   (lambda ()\n     (techo-sync--open)\n     ;; A Note in its local trash',
     '  (techo-sync--command\n   (lambda ()\n     (techo-sync--open)\n     ;; A Note in its local trash'),
    (SYNC, 'backoff-old-timer-kept',
     '  (when techo-sync--down-timer (cancel-timer techo-sync--down-timer))\n  (let ((until',
     '  (let ((until'),
    (SYNC, 'backoff-timer-left-at-the-end', '  (when techo-sync--down-timer\n    (cancel-timer techo-sync--down-timer))\n',
     ''),
    (SYNC, 'backoff-kept-at-close', '  ;; A new session starts with no wait (slice M2c2).\n  (techo-sync--down-clear)\n',
     ''),
    (SYNC, 'backoff-kept-at-logout',
     '        ;; is left to start a wait again (slice M2c2).\n        (techo-sync--down-clear)\n',
     '        ;; is left to start a wait again (slice M2c2).\n'),
    (SYNC, 'backoff-down-unsaid', '  (techo-sync-down-words techo-sync--down (float-time) (null (techo-sync--session-key))))',
     '  nil)'),
    (SYNC, 'read-5xx-stops-the-note',
     "             (404 'not-found)\n             (401 'unauthorized)\n             ((guard (techo-sync-failure answer)) 'fault)))",
     "             (404 'not-found)\n             (401 'unauthorized)\n             ((or 500 503 504) 'fault)))"),
    (SYNC, 'lookup-5xx-stops-the-note',
     "             (401 'unauthorized)\n             ((guard (techo-sync-failure answer)) 'fault)))\n          ((memq kind '(get getrev))",
     "             (401 'unauthorized)\n             ((or 500 503 504) 'fault)))\n          ((memq kind '(get getrev))"),
    # M2c2 round 2 (the review): the wait is never none, whatever the options; the options' types; a new
    # address ends the wait; a sign-in tries the server now; the timer is due when the wait ends; an answered
    # probe with nothing to send ends the wait; the server's wait's end said to a command; the end not said
    # after a 401 or a refusal, a refused probe waiting again as long; the floor jittered and capped; the
    # shell's jitter drawn; the words while signed out.
    (SYNC, 'backoff-first-not-floored', '(first (if (> techo-sync-backoff 0) techo-sync-backoff 1))',
     '(first techo-sync-backoff)'),
    (SYNC, 'backoff-most-not-floored', '(if (> techo-sync-backoff-most 0) techo-sync-backoff-most first)',
     'techo-sync-backoff-most'),
    (SYNC, 'backoff-type-takes-zero',
     "  :type '(restricted-sexp :tag \"Seconds, above 0\"\n"
     "                          :match-alternatives ((lambda (value) (and (numberp value) (> value 0)))))\n",
     "  :type 'number\n"),
    (SYNC, 'backoff-most-type-takes-zero',
     "                 (restricted-sexp :tag \"Seconds, above 0\"\n                                  :match-alternatives\n"
     "                                  ((lambda (value) (and (numberp value) (> value 0))))))",
     '                 number)'),
    (SYNC, 'backoff-kept-at-a-new-address',
     '    (setq techo-sync--key nil techo-sync--key-server nil)\n    (techo-sync--down-clear)\n',
     '    (setq techo-sync--key nil techo-sync--key-server nil)\n'),
    (SYNC, 'sign-in-not-asked-now', '  (techo-sync--ask-now)\n  (techo-sync--pump))', '  (techo-sync--pump))'),
    (SYNC, 'backoff-timer-armed-late', '(+ 0.001 (max 0 (- until (float-time))))', '(+ 3600 (max 0 (- until (float-time))))'),
    (SYNC, 'backoff-idle-wait-kept',
     '             (setq techo-sync--down (plist-put (copy-sequence techo-sync--down) :lifted nil))\n'
     '           (techo-sync--down-end))))))',
     '             (setq techo-sync--down (plist-put (copy-sequence techo-sync--down) :lifted nil))\n'
     '           nil)))))'),
    (SYNC, 'backoff-lifted-kept', '(setq techo-sync--down (plist-put (copy-sequence techo-sync--down) :lifted nil))',
     'nil'),
    (SYNC, 'backoff-lift-unmarked', '(plist-put :lifted t)', '(plist-put :lifted nil)'),
    (SYNC, 'backoff-floor-words-name-the-end', '(format-time-string "%T" (plist-get down :floor)))',
     '(format-time-string "%T" (plist-get down :until)))'),
    (SYNC, 'backoff-floor-not-jittered', '(min techo-sync-login-wait-most (* asked stretch))',
     '(min techo-sync-login-wait-most asked)'),
    (SYNC, 'backoff-jittered-floor-uncapped', '(min techo-sync-login-wait-most (* asked stretch))',
     '(* asked stretch)'),
    (SYNC, 'backoff-jitter-not-drawn', '(techo-sync-down-after down answer now (techo-sync--jitter))',
     '(techo-sync-down-after down answer now 0)'),
    (SYNC, 'backoff-signed-out-unsaid', '        (signed-out\n', '        ((and nil signed-out)\n'),
    (SYNC, 'backoff-down-signed-out-unasked', '(float-time) (null (techo-sync--session-key))))', '(float-time) nil))'),
    (SYNC, 'backoff-signed-out-answer-kept', '    (cond ((null (techo-sync--session-key)) (techo-sync--down-clear))\n',
     '    (cond\n'),
    (SYNC, 'backoff-refusal-ends-the-wait', "          ((eq (plist-get answer :error) 'refused)\n           (when (and probe",
     "          ((and nil (eq (plist-get answer :error) 'refused))\n           (when (and probe"),
    (SYNC, 'backoff-refused-probe-loops', '(plist-put (copy-sequence down) :until (+ now (plist-get down :wait))))',
     '(plist-put (copy-sequence down) :until (plist-get down :until)))'),
    (SYNC, 'backoff-refused-probe-not-rearmed',
     '(plist-put (copy-sequence down) :until (+ now (plist-get down :wait))))\n             (techo-sync--down-arm)))',
     '(plist-put (copy-sequence down) :until (+ now (plist-get down :wait))))))'),
    (SYNC, 'backoff-wait-length-lost', '          :wait wait\n', '          :wait 0\n'),
    (SYNC, 'page-5xx-stops-the-feed', '          ((techo-sync-failure answer)\n           ;; The server failing pauses the feed',
     '          ((and nil (techo-sync-failure answer))\n           ;; The server failing pauses the feed'),
    # M2c3: the poll runs by itself.  The timer: armed at a sign-in, its first tick soon, then one each
    # interval, one timer only, none for an interval nil or not above 0; disarmed by close and logout, not by a
    # 401; a new interval set as Customize does re-arms it while signed in or armed.  A tick is no command.  The
    # feed's words said once, forgotten when a page is applied, when the person polls or signs in, and at the
    # session's end; a feed's request failed during the client-wide wait keeps its page wanted, its fresh cursor
    # too, and only the wait's line is said; the pause says when Techo polls again.  The large Note's refresh:
    # its time limit, and the view kept when it replaces the text outright.
    (SYNC, 'poll-not-armed', '    (when interval\n      (setq techo-sync--timer', '    (when nil\n      (setq techo-sync--timer'),
    (SYNC, 'poll-armed-at-zero', '(and (numberp interval) (> interval 0) (max interval techo-sync-poll-least))',
     '(and (numberp interval) (max interval techo-sync-poll-least))'),
    (SYNC, 'poll-armed-once-only', "(run-at-time techo-sync-poll-first interval #'techo-sync--poll-timer)",
     "(run-at-time techo-sync-poll-first nil #'techo-sync--poll-timer)"),
    (SYNC, 'poll-first-tick-late', '(run-at-time techo-sync-poll-first interval', '(run-at-time interval interval'),
    (SYNC, 'poll-first-tick-not-a-second', '(defconst techo-sync-poll-first 1\n', '(defconst techo-sync-poll-first 5\n'),
    (SYNC, 'poll-old-timer-kept', '  (techo-sync--disarm-poll)\n  (let ((interval (techo-sync--poll-seconds)))',
     '  (let ((interval (techo-sync--poll-seconds)))'),
    (SYNC, 'poll-not-disarmed-at-close', '  ;; So also when the lock is lost (slice M2c3).\n  (techo-sync--disarm-poll)\n',
     '  ;; So also when the lock is lost (slice M2c3).\n'),
    (SYNC, 'poll-not-disarmed-at-logout',
     '      (setq techo-sync--key nil techo-sync--key-server nil)\n      (techo-sync--disarm-poll)\n',
     '      (setq techo-sync--key nil techo-sync--key-server nil)\n'),
    (SYNC, 'poll-disarmed-at-a-401',
     "    (setq techo-sync--key nil techo-sync--key-server nil)\n    (techo-sync--event #'techo-sync--key-dead)",
     "    (setq techo-sync--key nil techo-sync--key-server nil)\n    (techo-sync--disarm-poll)\n"
     "    (techo-sync--event #'techo-sync--key-dead)"),
    (SYNC, 'poll-interval-change-ignored', '  (when (or techo-sync--key techo-sync--timer)\n    (techo-sync--arm-poll)))',
     '  (ignore))'),
    (SYNC, 'poll-armed-signed-out', '(when (or techo-sync--key techo-sync--timer)', '(when t'),
    (SYNC, 'poll-not-re-armed-after-a-401', '(when (or techo-sync--key techo-sync--timer)', '(when techo-sync--key'),
    (SYNC, 'poll-not-armed-at-sign-in', '  (setq techo-sync--said nil)\n  (techo-sync--arm-poll)\n',
     '  (setq techo-sync--said nil)\n'),
    (SYNC, 'poll-tick-asks-now', "          (techo-sync--background #'techo-sync--poll)\n        (error",
     "          (techo-sync--background (lambda () (techo-sync--ask-now) (techo-sync--poll)))\n        (error"),
    (SYNC, 'poll-default-not-a-minute', '(defcustom techo-sync-poll-interval 60', '(defcustom techo-sync-poll-interval nil'),
    (SYNC, 'poll-interval-type-takes-zero',
     ':tag "Seconds between polls, above 0"\n                                  :match-alternatives\n'
     '                                  ((lambda (value) (and (numberp value) (> value 0))))))',
     ':tag "Seconds between polls, above 0"\n                                  :match-alternatives\n'
     '                                  ((lambda (value) (numberp value)))))'),
    (SYNC, 'poll-stop-said-every-tick',
     "(techo-sync--log (if (equal words (alist-get key techo-sync--said nil nil #'equal)) 'step level)",
     '(techo-sync--log level'),
    (SYNC, 'said-once-never-forgotten', "  (setq techo-sync--said (assq-delete-all 'feed techo-sync--said))\n", ''),
    (SYNC, 'said-once-kept-at-a-hand-poll', "  (setq techo-sync--said nil)\n  (when (plist-get techo-sync--feed :fresh)",
     "  (when (plist-get techo-sync--feed :fresh)"),
    (SYNC, 'said-once-kept-at-sign-in',
     '  ;; The person\'s: what the polls told once is told again (slice M2c3).\n  (setq techo-sync--said nil)\n',
     '  ;; The person\'s: what the polls told once is told again (slice M2c3).\n'),
    (SYNC, 'said-once-kept-at-close', '        techo-sync--said nil techo-sync--pending nil',
     '        techo-sync--pending nil'),
    (SYNC, 'pause-said-during-the-wait', "    (if waiting\n        (techo-sync--log 'step \"%s\" words)",
     "    (if nil\n        (techo-sync--log 'step \"%s\" words)"),
    (SYNC, 'poll-wanted-page-lost-in-a-wait',
     '          (and waiting (list :wanted t :fresh (plist-get techo-sync--feed :fresh))))', '          nil)'),
    (SYNC, 'paused-page-forgets-its-fresh-cursor', '(and waiting (list :wanted t :fresh (plist-get techo-sync--feed :fresh)))',
     '(and waiting (list :wanted t))'),
    (SYNC, 'catch-up-said-during-the-wait',
     "    (techo-sync--log (if (plist-get techo-sync--down :until) 'step 'user)\n                     \"the catch-up read",
     "    (techo-sync--log 'user\n                     \"the catch-up read"),
    (SYNC, 'again-words-ignore-the-timer', '        (techo-sync--timer\n         (format "Techo polls again within %g s"',
     '        (nil\n         (format "Techo polls again within %g s"'),
    (NOTE, 'refresh-limit-ignored',
     '(lambda () (substring text (nth 0 middle) (nth 2 middle)))\n               techo-note-refresh-max-secs))',
     '(lambda () (substring text (nth 0 middle) (nth 2 middle)))))'),
    (NOTE, 'refresh-limit-not-half-a-second', '(defconst techo-note-refresh-max-secs 0.5\n',
     '(defconst techo-note-refresh-max-secs 2.0\n'),
    (NOTE, 'refresh-view-reset-when-kept', '         (not (replace-region-contents\n',
     '         (prog1 t (replace-region-contents\n'),
    (NOTE, 'refresh-point-not-kept', '    (goto-char (at (nth 0 view)))\n', ''),
    (NOTE, 'refresh-mark-not-kept', '    (set-marker (mark-marker) (at (nth 1 view)))\n', ''),
    (NOTE, 'refresh-window-point-not-kept', '      (set-window-point (nth 0 window) (at (nth 1 window)))\n', ''),
    (NOTE, 'refresh-window-start-not-kept', '      (set-window-start (nth 0 window) (at (nth 2 window)) t))))',
     '      nil)))'),
    # M2c3 round 2: the review.  The interval floored, read at each tick from the timer; the pause's words
    # from the armed timer, or to log in; an error in a tick caught and told once; the person's poll starting
    # a feed the loop guard stopped; `techo-sync-behind' telling the feed's stop and the wait; the wait's start
    # told once per cause; the three repeating lines told once per Note; a pending key and a search as busy.
    # The refresh: its common start and end trimmed, the view put back after a cancel.
    (SYNC, 'poll-interval-not-floored', '(max interval techo-sync-poll-least)', 'interval'),
    (SYNC, 'again-words-read-the-option',
     '(format "Techo polls again within %g s" (timer--repeat-delay techo-sync--timer)))',
     '(format "Techo polls again within %g s" techo-sync-poll-interval))'),
    (SYNC, 'again-words-promise-a-poll-signed-out', '  (cond ((null techo-sync--key) "log in again, then poll")\n',
     '  (cond\n'),
    (SYNC, 'tick-ignores-a-new-interval', '    (if (or (and armed (not (and seconds (= seconds armed))))\n',
     '    (if (or nil\n'),
    (SYNC, 'tick-polls-a-changed-interval', '        (techo-sync--arm-poll)\n      (condition-case problem',
     "        (progn (techo-sync--arm-poll) (techo-sync--background #'techo-sync--poll))\n"
     '      (condition-case problem'),
    (SYNC, 'tick-lets-an-error-out', "          (techo-sync--background #'techo-sync--poll)\n        (error (techo-sync--say-once 'tick",
     "          (techo-sync--background #'techo-sync--poll)\n        (wrong-number-of-arguments (techo-sync--say-once 'tick"),
    (SYNC, 'tick-error-said-every-time', "        (error (techo-sync--say-once 'tick 'user",
     "        (error (techo-sync--log 'user \"%s\""),
    (SYNC, 'tick-resets-the-wait-s-count', "          (techo-sync--background #'techo-sync--poll)\n        (error",
     "          (progn (setq techo-sync--down (plist-put (copy-sequence techo-sync--down) :fails 0))\n"
     "                 (techo-sync--background #'techo-sync--poll))\n        (error"),
    (SYNC, 'hand-poll-keeps-the-loop-guard',
     '  (when (plist-get techo-sync--feed :fresh)\n'
     '    (setq techo-sync--feed (plist-put (copy-sequence techo-sync--feed) :fresh nil)))\n', ''),
    (SYNC, 'behind-omits-the-feed-stop',
     '(and (techo-sync-feed-stop)\n                                             (concat "the feed stopped: " (techo-sync-feed-stop)))',
     'nil'),
    (SYNC, 'behind-omits-the-wait', '                                        (techo-sync-down)))\n',
     '                                        nil))\n'),
    (SYNC, 'wait-said-every-cycle', "(not (equal cause (alist-get 'wait techo-sync--said))))",
     '(not (plist-get down :until)))'),
    (SYNC, 'wait-cause-kept-after-its-end', "  (setq techo-sync--said (assq-delete-all 'wait techo-sync--said))\n", ''),
    (SYNC, 'undecided-write-said-every-tick', "          (error (techo-sync--say-once\n                  (cons 'intent id) 'user",
     "          (error (techo-sync--log\n                  'user \"%s\""),
    (SYNC, 'sync-failed-again-said-every-tick', "    (error (techo-sync--say-once\n            (cons 'synced id) 'user",
     "    (error (techo-sync--log\n            'user \"%s\""),
    (SYNC, 'unmarked-settle-said-every-tick', "(techo-sync--say-once (cons 'unmarked id) 'user (cdr outcome))",
     "(techo-sync--log 'user \"%s\" (cdr outcome))"),
    (SYNC, 'said-sweep-skipped', '  (techo-sync--recover-intents)\n  (techo-sync--said-sweep)\n', '  (techo-sync--recover-intents)\n'),
    (SYNC, 'busy-misses-a-pending-key', '(or this-command (> (length (this-command-keys-vector)) 0))', 'this-command'),
    (SYNC, 'busy-misses-a-search', "      (and (buffer-local-value 'isearch-mode (window-buffer (selected-window))) t)\n", ''),
    (NOTE, 'refresh-trimming-skipped', '         (middle (techo-note--middle old text))',
     '         (middle (list 0 (length old) (length text)))'),
    (NOTE, 'refresh-suffix-overlaps-the-prefix', '(room (- (min (length old) (length new)) start))',
     '(room (min (length old) (length new)))'),
    (NOTE, 'refresh-middle-starts-one-late', '(start (if (eq head t) (length old) (1- (abs head))))',
     '(start (if (eq head t) (length old) (abs head)))'),
    (NOTE, 'refresh-middle-ends-one-early', '(end (if (eq tail t) room (1- (abs tail))))',
     '(end (if (eq tail t) room (abs tail)))'),
    (NOTE, 'refresh-suffix-not-trimmed', '(list start (- (length old) end) (- (length new) end))',
     '(list start (length old) (length new))'),
    (NOTE, 'refresh-view-after-the-middle-not-moved', '(+ position (- new-end old-end))', 'position'),
    (NOTE, 'refresh-view-lost-at-a-cancel',
     '            ;; The text is back, but not where the person was in it.\n'
     '            (when outright (techo-note--keep-view view))))',
     '            nil))'),
    # M2d1: the local trash.  The state test (a trash or an untrash taken as any change, an archive not);
    # what is owed, worked out each time; the purge mark, from a null item only, and its words; when a move
    # runs; what holds it (each cause); the move (its intent first, under the lock, the file never over
    # another, one acknowledging commit); its recovery; the words; the leftovers; the note's link-based move.
    # M3a4: re-pointed; an archive is taken now, so its mutant leaves it out.
    # M3b3b: re-pointed; a parent is no longer judged there.
    (SYNC, 'trash-kept-behind', '        (and (member now states) (member was states) t))))',
     '        nil)))'),
    (SYNC, 'archive-not-taken', "(states '(\"active\" \"archived\" \"trashed\")))", "(states '(\"active\" \"trashed\")))"),
    (SYNC, 'write-target-refuses-trash', '     ((not (techo-sync-state-takeable-p base node))\n      (techo-sync--fall-behind id',
     '     ((not (equal (plist-get node :state) (plist-get base :state)))\n      (techo-sync--fall-behind id'),
    (SYNC, 'trashed-hold-not-kept-by-the-judge', '                              (or (techo-sync--trashed-held record)\n',
     '                              (or nil\n'),
    (SYNC, 'agenda-asks-a-remote-name', "                        (and (stringp name) (not (file-remote-p name))",
     "                        (and (stringp name)"),
    (SYNC, 'trash-with-an-edit-not-said', '          ((and hold (equal (plist-get node :state) "trashed")',
     '          ((and nil hold (equal (plist-get node :state) "trashed")'),
    (SYNC, 'move-owed-ignores-a-local-edit', "(and (not (techo-sync-note-hold record)) (not (plist-get record :settle)) 'trash)",
     "(and (not (plist-get record :settle)) 'trash)"),
    (SYNC, 'move-owed-ignores-settle', "(and (not (techo-sync-note-hold record)) (not (plist-get record :settle)) 'trash)",
     "(and (not (techo-sync-note-hold record)) 'trash)"),
    (SYNC, 'move-owed-never-untrash', "          ((and in (not away)) 'untrash))))",
     "          ((and nil in (not away)) 'untrash))))"),
    # M3c4: re-pointed; a Task owes no move.
    (SYNC, 'move-owed-ignores-an-intent', "    (cond ((plist-get record :intent) nil)\n          ;; A Task's file holds other Tasks", "    (cond ((and nil (plist-get record :intent)) nil)\n          ;; A Task's file holds other Tasks"),
    (SYNC, 'trash-name-ignores-taken', '(seq-find (lambda (name) (not (funcall taken-p name))) (techo-sync-trash-names file id))',
     '(car (techo-sync-trash-names file id))'),
    (SYNC, 'read-404-marked-purged', '    (when (and record purged) (setq record (plist-put record :purged t)))',
     '    (when record (setq record (plist-put record :purged t)))'),
    (SYNC, 'purged-not-marked', '    (when (and record purged) (setq record (plist-put record :purged t)))',
     '    (when (and nil record purged) (setq record (plist-put record :purged t)))'),
    (SYNC, 'gone-said-at-a-purge', '(techo-sync--log (if purged \'step \'user) "%s is gone on the server',
     '(techo-sync--log \'user "%s is gone on the server'),
    (SYNC, 'purged-kept-after-come-back', '    (when (plist-get record :purged) (setq record (plist-put record :purged nil)))\n    (techo-sync--check-lock)',
     '    (techo-sync--check-lock)'),
    (SYNC, 'purged-kept-after-settle', '      (when (plist-get record key) (setq record (plist-put record key nil))))\n    (when (plist-get record :purged) (setq record (plist-put record :purged nil)))',
     '      (when (plist-get record key) (setq record (plist-put record key nil))))'),
    (SYNC, 'purge-moves-nothing-at-once', '                     (techo-sync--purged id))',
     '                     (ignore id))'),
    (SYNC, 'purged-in-the-trash-not-said', "          ((plist-get record :trash)\n           (techo-sync--say-once (cons 'move id) 'user (techo-sync--moved-words record)))",
     '          ((plist-get record :trash))'),
    (SYNC, 'purged-held-not-said', "          ((techo-sync-note-hold record)\n           (techo-sync--say-once (cons 'move id) 'user (techo-sync--kept-words record))))))",
     '          ((techo-sync-note-hold record)))))'),
    (SYNC, 'owed-moves-not-run-at-poll', '(techo-sync--lines-soon))\n  (techo-sync--owed-moves)\n',
     '(techo-sync--lines-soon))\n'),
    (SYNC, 'move-after-the-write-not-at-once', '            (unless took (techo-sync--owed-move id))',
     '            (ignore took)'),
    (SYNC, 'move-ignores-a-gone-directory', '    (cond ((not (plist-get facts :dir))',
     '    (cond ((and nil (not (plist-get facts :dir)))'),
    (SYNC, 'move-ignores-a-gone-file', '          ((not (plist-get facts :exists))',
     '          ((and nil (not (plist-get facts :exists)))'),
    (SYNC, 'move-ignores-both-names-taken', '          ((null to)\n           (format "%s, but %s are both taken',
     '          ((and nil (null to))\n           (format "%s, but %s are both taken'),
    (SYNC, 'move-ignores-buffers', '(mapcar (lambda (buffer) (cons (buffer-name buffer) from))\n                                   (techo-note-buffers from))',
     'nil'),
    (SYNC, 'move-ignores-the-target-buffer', '(and to (mapcar (lambda (buffer) (cons (buffer-name buffer) to))',
     '(and nil (mapcar (lambda (buffer) (cons (buffer-name buffer) to))'),
    (SYNC, 'move-ignores-auto-save', '          ((plist-get facts :auto-save)',
     '          ((and nil (plist-get facts :auto-save))'),
    (SYNC, 'move-ignores-a-hard-link', '          ((> (or (plist-get facts :links) 1) 1)',
     '          ((> (or (plist-get facts :links) 1) 2)'),
    (SYNC, 'move-ignores-a-read-only-directory', '          ((not (plist-get facts :writable))',
     '          ((and nil (not (plist-get facts :writable)))'),
    (SYNC, 'move-ignores-changed-bytes', '          ((not (equal (plist-get facts :hash) (plist-get facts :agreed)))',
     '          ((and nil (not (equal (plist-get facts :hash) (plist-get facts :agreed))))'),
    (SYNC, 'move-back-ignores-a-taken-name', '          ((plist-get facts :taken)',
     '          ((and nil (plist-get facts :taken))'),
    (SYNC, 'edited-trash-words-not-said', '          ((and (not took) (plist-get record :trash)',
     '          ((and nil (not took) (plist-get record :trash)'),
    (SYNC, 'move-inside-a-transaction', '     ((techo-store-in-transaction-p techo-sync--store)\n      (error "Techo: a file move inside a store transaction"))',
     '     (nil\n      (error "Techo: a file move inside a store transaction"))'),
    (SYNC, 'move-lock-unchecked', '        (techo-sync--check-lock)\n        (techo-sync--put-record id\n                                (plist-put (copy-sequence record) :intent intent))',
     '        (techo-sync--put-record id\n                                (plist-put (copy-sequence record) :intent intent))'),
    (SYNC, 'move-before-its-intent', '        (techo-sync--put-record id\n                                (plist-put (copy-sequence record) :intent intent))',
     '        (ignore intent)'),
    # M2d1 round 2: re-pointed.
    (SYNC, 'move-sync-failure-acknowledged', '              (error-message-string (nth 3 problem))))\n     nil)',
     '              (error-message-string (nth 3 problem))))\n     t)'),
    (SYNC, 'failed-move-left-undecided', '     (techo-sync--recover-move id (techo-sync-record id))',
     '     (ignore id)'),
    (SYNC, 'trash-file-enrolled', '(if trash (remove from enrolled)',
     '(if trash (cons to (remove from enrolled))'),
    (SYNC, 'untrash-not-enrolled', '(cons to (remove to enrolled))',
     '(remove to enrolled)'),
    (SYNC, 'untrash-hook-not-added', "    (unless trash (add-hook 'after-save-hook #'techo-sync--after-save))",
     '    (ignore trash)'),
    (SYNC, 'move-ack-keeps-no-origin', '(plist-put :trash (and trash (list :from from)))',
     '(plist-put :trash nil)'),
    # M3c8c: re-pointed; an arrival's intent is recovered by its own route too.
    (SYNC, 'move-intent-recovered-as-a-write',
     '            (cond ((plist-get (plist-get record :intent) :move)\n'
     '                   (techo-sync--recover-move id record))',
     '            (cond (nil\n                   (techo-sync--recover-move id record))'),
    # M2d1 round 2: re-pointed.
    (SYNC, 'move-recovery-keeps-the-second-name', '                                (progn (delete-file from) nil)',
     '                                (progn (ignore from) nil)'),
    # M2d1 round 2: re-pointed.
    (SYNC, 'move-recovery-sync-skipped', '                           (progn (funcall techo-note-sync-function (list dir)) nil)',
     '                           nil'),
    # M2d1 round 2: re-pointed.
    (SYNC, 'move-recovery-lock-unchecked', '         (old (file-name-nondirectory from)) (new (file-name-nondirectory to)))\n    (techo-sync--check-lock)\n',
     '         (old (file-name-nondirectory from)) (new (file-name-nondirectory to)))\n'),
    (SYNC, 'move-intent-words-as-a-write', '    (cond ((plist-get intent :move)\n           (format "the move of %s',
     '    (cond ((and nil (plist-get intent :move))\n           (format "the move of %s'),
    # M3c4: re-pointed; a Task is named by its title too.
    (SYNC, 'name-is-the-trash-file', '(let ((file (or (plist-get (plist-get record :trash) :from) (plist-get record :file)))\n        (title', '(let ((file (plist-get record :file))\n        (title'),
    (SYNC, 'behind-not-found-by-the-old-name',
     '(let ((record (and techo-sync--store (techo-sync--node-at file))))',
     '(let ((record (and techo-sync--store (techo-sync--record-of-file file))))'),
    (SYNC, 'agenda-never-said', "  (if (and (boundp 'org-agenda-files) (consp org-agenda-files)",
     "  (if (and nil (boundp 'org-agenda-files) (consp org-agenda-files)"),
    (SYNC, 'agenda-said-though-skipped', "           (not (and (boundp 'org-agenda-skip-unavailable-files)\n                     org-agenda-skip-unavailable-files))",
     '           t'),
    (SYNC, 'leftovers-only-beside-enrolled',
     '          (techo-sync--remove-leftovers file (plist-get opening :dirs))\n',
     '          (when (gethash file techo-sync--enrolled-at-open)\n'
     '            (techo-sync--remove-leftovers file (plist-get opening :dirs)))\n'),
    # The item's node is the node as it is now: a trash item whose node is active again moves nothing.
    # M2d1 round 2: re-pointed to the change of state alone, which a trash item now is.
    (SYNC, 'trash-taken-from-the-op',
     '          (only (techo-sync--state-taken id record node) nil)',
     '          (only (techo-sync--state-taken\n'
     '                 id record (if (equal (alist-get \'op item) "trash") (plist-put node :state "trashed") node))\n'
     '                nil)'),
    (NOTE, 'note-move-reentry-unguarded', "  (when techo-note--writing\n    ;; A move begun inside a worker's write, or inside another move.\n",
     "  (when nil\n    ;; A move begun inside a worker's write, or inside another move.\n"),
    (NOTE, 'move-clobbers', '    (add-name-to-file from to nil)',
     '    (add-name-to-file from to t)'),
    (NOTE, 'move-no-directory-sync', '        (funcall techo-note-sync-function (list (file-name-directory to)))',
     '        nil'),
    # M2d1 round 2: re-pointed.
    (NOTE, 'move-leaves-the-old-name', "      (signal 'techo-note-move-raced (list from to)))\n    (delete-file from)\n",
     "      (signal 'techo-note-move-raced (list from to)))\n"),
    # M2d1: guards whose pure specs no weakening mutant fails: purged counts as away; the trash name is
    # Org's form; one name holds nothing; a buffer holds the move; a changed file's move is dropped.
    (SYNC, 'move-owed-purged-not-away', '  (let ((away (or (equal (plist-get (plist-get record :base) :state) "trashed")\n                  (plist-get record :purged)))',
     '  (let ((away (or (equal (plist-get (plist-get record :base) :state) "trashed")\n                  nil))'),
    (SYNC, 'trash-name-not-as-org-archive', '  (list (concat file "_trash")',
     '  (list (concat (file-name-sans-extension file) "_trash")'),
    (SYNC, 'move-held-by-one-name', '          ((> (or (plist-get facts :links) 1) 1)',
     '          ((>= (or (plist-get facts :links) 1) 1)'),
    (SYNC, 'move-problem-ignores-buffers', '         (buffer (car (plist-get facts :buffers))))',
     '         (buffer nil))'),
    # M2d1 round 2: a move recovered by presence and identity, never dropped; the old name never a
    # stranger's; a change of state alone writes nothing, item or read; a trashed Note held says so;
    # commands by the Note's own name; a purge confirmed after a 404; a name another record holds; a
    # refused move waits for a person; the words.
    (SYNC, 'move-recovery-one-file-not-finished', "  (cond ((plist-get facts :same) 'finish)",
     "  (cond ((and nil (plist-get facts :same)) 'finish)"),
    (SYNC, 'move-recovery-new-name-retired', "        ((and (plist-get facts :to) (not (plist-get facts :from))) 'acknowledge)",
     "        ((and (plist-get facts :to) (not (plist-get facts :from))) 'retire)"),
    (SYNC, 'move-recovery-old-name-acknowledged', "        ((and (plist-get facts :from) (not (plist-get facts :to))) 'retire)",
     "        ((and (plist-get facts :from) (not (plist-get facts :to))) 'acknowledge)"),
    (SYNC, 'move-recovery-two-files-retired', "        ((plist-get facts :from) 'both)",
     "        ((plist-get facts :from) 'retire)"),
    (SYNC, 'move-recovery-nothing-there-retired', "        (t 'absent)))",
     "        (t 'retire)))"),
    (SYNC, 'move-recovery-same-file-by-presence', '                          :same (techo-sync--same-file-p from to))))',
     '                          :same (and (techo-sync--there-p from) (techo-sync--there-p to)))))'),
    (SYNC, 'move-recovery-two-files-unsaid', '       (techo-sync--intent-held\n        id record (format "%s and %s are both there',
     '       (ignore\n        id record (format "%s and %s are both there'),
    (SYNC, 'move-recovery-absence-unsaid', '      (_\n       (techo-sync--intent-held\n        id record\n        (if (file-directory-p dir)',
     '      (_\n       (ignore\n        id record\n        (if (file-directory-p dir)'),
    (SYNC, 'absence-words-ignore-the-directory', '        (if (file-directory-p dir)\n            (format "neither %s nor %s is there',
     '        (if t\n            (format "neither %s nor %s is there'),
    (SYNC, 'moved-back-edit-unsaid', '    (when (and (not trash) (not (equal (techo-sync--bytes-hash to) (plist-get record :hash))))',
     '    (when (and nil (not trash) (not (equal (techo-sync--bytes-hash to) (plist-get record :hash))))'),
    (NOTE, 'note-move-unlinks-another-file', '    (unless (techo-note--one-file-p from to)\n',
     '    (unless t\n'),
    (SYNC, 'state-only-item-written', '         (only (and (not fetch) (techo-sync-state-only-p (plist-get record :base) node)))',
     '         (only nil)'),
    # M3b3b: re-pointed; a move is no change of state alone.
    # M3e4's review: re-pointed, the two of the field list; a purge's question shares it.
    (SYNC, 'state-only-ignores-the-tags',
     "(defconst techo-sync--state-only-fields '(:title :tags :props :content-type :parent)",
     "(defconst techo-sync--state-only-fields '(:title :props :content-type :parent)"),
    (SYNC, 'state-only-taken-over-an-intent', '    (cond ((and only (plist-get record :intent))',
     '    (cond ((and nil only (plist-get record :intent))'),
    # M3e4's second review: re-pointed; the commit tells a purge wish it dropped.
    (SYNC, 'state-taken-without-the-lock', '  (techo-sync--check-lock)\n  (techo-sync--put-settled\n   id\n   (techo-sync-behind-settled',
     '  (techo-sync--put-settled\n   id\n   (techo-sync-behind-settled'),
    (SYNC, 'state-taken-keeps-the-behind', '   (techo-sync-behind-settled\n    (thread-first (copy-sequence record)',
     '   (identity\n    (thread-first (copy-sequence record)'),
    (SYNC, 'state-only-read-written', '               (techo-sync--state-only-read-p record',
     '               nil (techo-sync--state-only-read-p record'),
    (SYNC, 'state-only-read-ignores-the-body', '         (equal (plist-get node :body) (plist-get base :body))\n',
     '         t\n'),
    (SYNC, 'state-only-read-over-an-edit', '         (not (techo-sync-note-hold record)) (not (plist-get record :intent)))))',
     '         (not (plist-get record :intent)))))'),
    (SYNC, 'state-only-read-over-an-intent', '         (not (techo-sync-note-hold record)) (not (plist-get record :intent)))))',
     '         (not (techo-sync-note-hold record)))))'),
    # M3a4: `trashed-refusal-said-as-any' went with its branch: no step on a base in the trash is sent.
    (SYNC, 'trashed-held-unsaid-behind', '                    (equal (plist-get (plist-get record :base) :state) "trashed"))\n                (techo-sync-note-hold record))',
     '                    nil)\n                (techo-sync-note-hold record))'),
    (SYNC, 'forget-misses-a-note-in-its-trash', '  (let* ((record (techo-sync--node-at file))\n         (enrolled',
     '  (let* ((record (techo-sync--record-of-file file))\n         (enrolled'),
    (SYNC, 'forget-says-a-stranger-was-synced', "        ((or record enrolled)\n         (techo-sync--log 'user \"%s is no longer synced%s\"",
     "        (t\n         (techo-sync--log 'user \"%s is no longer synced%s\""),
    (SYNC, 'resume-misses-a-note-in-its-trash', '  (let ((record (techo-sync--node-at file)) (own nil) (held nil))',
     '  (let ((record (techo-sync--record-of-file file)) (own nil) (held nil))'),
    # M3b4b: re-pointed; the record is read once, for the review `parent' too.
    (SYNC, 'resolve-misses-a-note-in-its-trash', '     ;; A Note in its local trash, named by its old name (slice M2d1).\n     (setq file (techo-sync--note-file file))\n     (techo-sync--resolve file theirs)',
     # M3c4: split; it drops the mapping to the local trash alone, the node at point kept.
     '     (techo-sync--resolve file theirs)'),
    (SYNC, 'undo-misses-a-note-in-its-trash', '     ;; A Note in its local trash, named by its old name (slice M2d1).\n     (setq file (techo-sync--note-file file))\n     (if (null (techo-sync--node-at file))\n         (techo-sync--log \'user "%s is not synced: there is no merge to undo"',
     # M3c4: split; it drops the mapping to the local trash alone, the node at point kept.
     '     (if (null (techo-sync--node-at file))\n         (techo-sync--log \'user "%s is not synced: there is no merge to undo"'),
    # M3c4: the other half of the two above: the node at point misses a Note in its local trash.
    (SYNC, 'node-at-misses-a-note-in-its-trash',
     '      (or (car (techo-sync--records-of-file file)) (techo-sync--record-of-trashed file))',
     '      (car (techo-sync--records-of-file file))'),
    (SYNC, 'purge-after-a-404-not-confirmed', '               (when (and record (plist-get record :gone) (not (plist-get record :purged))',
     '               (when (and nil record (plist-get record :gone) (not (plist-get record :purged))'),
    (SYNC, 'trash-name-ignores-other-records', '  (or (techo-sync--there-p name) (and (techo-sync--claimer name own) t)))',
     '  (techo-sync--there-p name))'),
    (SYNC, 'claimer-counts-its-own-record', '              (and (not (equal id own))',
     '              (and t'),
    (SYNC, 'taken-kind-same-unsaid', "         (cond ((techo-sync--holds-id-p name id) 'same)",
     "         (cond (nil 'same)"),
    (SYNC, 'taken-kind-note-unsaid', "               ((or (techo-sync--claimer name id)\n                    (member (file-truename name) (techo-sync-field :enrolled)))\n                'note)",
     "               (nil\n                'note)"),
    (SYNC, 'taken-kind-claimed-unsaid', "        ((techo-sync--claimer name id) 'claimed)))",
     "        (nil 'claimed)))"),
    (SYNC, 'refused-move-tried-every-tick', '                   (not (and (member id techo-sync--moves-tried)\n                             (techo-sync--unmoved-words record direction))))',
     '                   t)'),
    (SYNC, 'refused-move-not-kept', '              (plist-put after :unmoved (list :direction direction :from from :words words)))',
     '              (plist-put after :unmoved nil))'),
    (SYNC, 'person-poll-not-retrying', '  (setq techo-sync--moves-tried nil)\n  (setq techo-sync--said nil)\n',
     '  (setq techo-sync--said nil)\n'),
    (SYNC, 'sign-in-not-retrying', '  ;; And a move the file system refused is tried again (slice M2d1).\n  (setq techo-sync--moves-tried nil)\n',
     '  ;; And a move the file system refused is tried again (slice M2d1).\n'),
    (SYNC, 'unmoved-unsaid-behind', '                 (techo-sync--unmoved-words record direction)\n',
     '                 nil\n'),
    (SYNC, 'kept-words-of-a-review-are-its-ways-out', '                     ((plist-get record :review) "it was in review")',
     '                     ((plist-get record :review) (techo-sync-note-hold record))'),
    (SYNC, 'trash-file-gone-unsaid', '          ((not (techo-sync--there-p (plist-get record :file)))\n           (format "%s %s, and %s, where its text was kept, is gone from disk"',
     '          (nil\n           (format "%s %s, and %s, where its text was kept, is gone from disk"'),
    (SYNC, 'move-error-said-as-a-write', '                    (if (plist-get intent :move)\n',
     '                    (if nil\n'),
    # M2d2: the missing list and restore.  The list's kinds and their order, worked out from the disk each time;
    # the restore's refusals (the file there, the directory, a buffer, the server's side, what the record
    # holds, signed out); its read (once, before other work, through the client-wide wait) and its answers;
    # the write (judged again, its intent first under the lock, a create that never replaces, the
    # acknowledgement, a failure decided at once); its recovery; the list's keys; enrolment of a trash file.
    (SYNC, 'missing-not-listed', "          ((not there)\n           (cons 'deleted",
     "          ((and nil (not there))\n           (cons 'deleted"),
    # M3c8c: re-pointed; a Task arriving is listed by none.
    (SYNC, 'missing-unavailable-as-deleted',
     "          (away (cons 'unavailable away))\n          ((plist-get facts :held)",
     "          ((and nil away) (cons 'unavailable away))\n          ((plist-get facts :held)"),
    # M3e9's review: these two and `missing-lost-file-unsaid' re-pointed; a heading here without its line.
    (SYNC, 'missing-gone-not-listed', "          ((plist-get record :gone)\n           (cons 'gone (if (or there",
     "          ((and nil (plist-get record :gone))\n           (cons 'gone (if (or there"),
    (SYNC, 'missing-held-not-listed', "          ((plist-get facts :held) (cons 'held (plist-get facts :move)))",
     "          ((and nil (plist-get facts :held)) (cons 'held (plist-get facts :move)))"),
    (SYNC, 'missing-purged-not-listed', "          ((plist-get record :purged)\n           (cons 'purged",
     "          ((and nil (plist-get record :purged))\n           (cons 'purged"),
    # M3b5: re-pointed; the clause is techo-sync--trashed-row-p's now.
    (SYNC, 'missing-trashed-not-listed', "          ((techo-sync--trashed-row-p record)\n           (cons 'trashed",
     "          ((and nil (techo-sync--trashed-row-p record))\n           (cons 'trashed"),
    # M3a4: a Note shown out of the trash, its edit held, is not listed in the trash.
    # M3b5: re-pointed into techo-sync--trashed-row-p.
    (SYNC, 'missing-lists-untrashed-as-trashed', '       (not (plist-get record :untrashed))))\n\n(defun techo-sync--folder-in-trash-p',
     '       t))\n\n(defun techo-sync--folder-in-trash-p'),
    # M3c8c: re-pointed; a Task arriving is listed by none.
    (SYNC, 'missing-held-above-unavailable',
     "          (away (cons 'unavailable away))\n          ((plist-get facts :held) (cons 'held (plist-get facts :move)))",
     "          ((plist-get facts :held) (cons 'held (plist-get facts :move)))\n          (away (cons 'unavailable away))"),
    (SYNC, 'missing-purged-above-held', "          ((plist-get facts :held) (cons 'held (plist-get facts :move)))\n          ((plist-get record :purged)\n",
     "          ((plist-get record :purged) (cons 'purged (plist-get facts :move)))\n          ((plist-get facts :held) (cons 'held (plist-get facts :move)))\n          ((plist-get record :purged)\n"),
    (SYNC, 'missing-trashed-above-purged', "          ((plist-get record :purged)\n           (cons 'purged (cond (lost",
     "          ((plist-get record :trash) (cons 'trashed (plist-get facts :move)))\n          ((plist-get record :purged)\n           (cons 'purged (cond (lost"),
    # M3b5: re-pointed, as missing-trashed-not-listed.
    (SYNC, 'missing-gone-above-trashed', "          ((techo-sync--trashed-row-p record)\n           (cons 'trashed",
     "          ((plist-get record :gone) (cons 'gone \"g\"))\n          ((techo-sync--trashed-row-p record)\n           (cons 'trashed"),
    (SYNC, 'missing-deleted-above-gone', "          ((plist-get record :gone)\n           (cons 'gone (if (or there",
     "          ((not there) (cons 'deleted \"d\"))\n          ((plist-get record :gone)\n           (cons 'gone (if (or there"),
    (SYNC, 'missing-lost-file-unsaid', '         (lost (and (not there) (not (plist-get record :trash)) (not (plist-get facts :unmanaged))))',
     '         (lost nil)'),
    (SYNC, 'missing-purged-own-words', "                               ((plist-get facts :move))\n                               (t (format \"purged on the server; its text is kept in %s\" file)))))",
     "                               (t (format \"purged on the server; its text is kept in %s\" file)))))"),
    (SYNC, 'missing-trashed-own-words', "                                ((plist-get facts :move))\n                                (t (format \"in the server's trash; its text is in %s\" file)))))",
     "                                (t (format \"in the server's trash; its text is in %s\" file)))))"),
    (SYNC, 'missing-looks-in-a-remote-directory', "    (cond ((file-remote-p dir) 'remote)", "    (cond (nil 'remote)"),
    (SYNC, 'missing-unreadable-as-there', "          ((not (and (file-accessible-directory-p dir) (file-readable-p dir))) 'unreadable)",
     "          (nil 'unreadable)"),
    (SYNC, 'missing-held-ignores-a-refused-move', '                                        (techo-sync--unmoved-words record direction))\n                                    t)))))))',
     '                                        nil)\n                                    t)))))))'),
    (SYNC, 'missing-empty-unsaid', '  (unless entries (techo-sync--log \'user "no Note Techo syncs is missing here")))',
     '  (ignore entries))'),
    (SYNC, 'missing-not-listed-again', "  (add-hook 'tabulated-list-revert-hook #'techo-missing--refresh nil t)", '  nil'),
    (SYNC, 'missing-visit-of-a-deleted-file-unsaid', "          ((eq kind 'deleted)\n           (techo-sync--log 'user \"%s is missing here, so there is no file to visit",
     "          ((and nil (eq kind 'deleted))\n           (techo-sync--log 'user \"%s is missing here, so there is no file to visit"),
    (SYNC, 'missing-restores-any-row', "    (if (memq (nth 3 entry) '(deleted unavailable))\n        (techo-restore-local-copy (nth 2 entry) anyway)",
     "    (if t\n        (techo-restore-local-copy (nth 2 entry) anyway)"),
    (SYNC, 'deleted-words-name-no-command',
     "is gone: M-x \\\ntecho-restore-local-copy brings back the server's version, or forget the Note; M-x \\\n"
     'techo-missing lists every Note whose file is missing"',
     'is gone: restore it, or forget it"'),
    (SYNC, 'enrol-takes-a-trash-file', '    (when trash\n      (user-error', '    (when nil\n      (user-error'),
    (SYNC, 'restore-ignores-a-file-there', '          ((plist-get facts :there) (format "%s is there on disk',
     '          ((and nil (plist-get facts :there)) (format "%s is there on disk'),
    (SYNC, 'restore-ignores-an-unavailable-directory', '          (away (format "%s cannot be restored: %s" name away))',
     '          ((and nil away) (format "%s cannot be restored: %s" name away))'),
    (SYNC, 'restore-ignores-a-buffer', '          ((and buffer (cdr buffer))\n', '          ((and nil buffer (cdr buffer))\n'),
    (SYNC, 'restore-ignores-a-read-only-directory', '          ((null (plist-get facts :writable))\n           (format "%s cannot be restored: its directory',
     '          ((and nil (null (plist-get facts :writable)))\n           (format "%s cannot be restored: its directory'),
    (SYNC, 'restore-of-a-purged-node', '          ((plist-get record :purged)\n           (format "%s was purged on the server: there is no version',
     '          ((and nil (plist-get record :purged))\n           (format "%s was purged on the server: there is no version'),
    (SYNC, 'restore-of-a-gone-node', '          ((plist-get record :gone)\n           (format "the server does not hold %s (%s): there is no version',
     '          ((and nil (plist-get record :gone))\n           (format "the server does not hold %s (%s): there is no version'),
    (SYNC, 'restore-of-a-note-in-its-trash', '          ((plist-get record :trash)\n           (format "%s is in the server\'s trash, its text in',
     '          ((and nil (plist-get record :trash))\n           (format "%s is in the server\'s trash, its text in'),
    (SYNC, 'restore-of-a-trashed-base', '          ((equal (plist-get (plist-get record :base) :state) "trashed")\n           (format "%s is in the server\'s trash: untrash',
     '          ((and nil (equal (plist-get (plist-get record :base) :state) "trashed"))\n           (format "%s is in the server\'s trash: untrash'),
    (SYNC, 'restore-sent-signed-out', '          ((not (plist-get facts :signed-in))', '          ((and nil (not (plist-get facts :signed-in)))'),
    # M3c4: re-pointed; a Task is held first.
    (SYNC, 'restore-over-a-stop', '          ((plist-get record :stopped)\n           (format "it is stopped (%s); %s"', '          ((and nil (plist-get record :stopped))\n           (format "it is stopped (%s); %s"'),
    (SYNC, 'restore-over-two-files', '          ((plist-get record :conflict)\n           (format "its ID is in two files',
     '          ((and nil (plist-get record :conflict))\n           (format "its ID is in two files'),
    (SYNC, 'restore-over-a-review', '          ((plist-get record :review)\n           (format "it is in review, and resolving',
     '          ((and nil (plist-get record :review))\n           (format "it is in review, and resolving'),
    (SYNC, 'restore-over-an-intent', '          ((plist-get record :intent) (techo-sync--intent-words record))\n          ((not (and (eq (plist-get record :machine)',
     '          ((and nil (plist-get record :intent)) (techo-sync--intent-words record))\n          ((not (and (eq (plist-get record :machine)'),
    (SYNC, 'restore-of-a-create', "        ((not (and (eq (plist-get record :machine) 'upload) (plist-get record :base)))",
     "        ((and nil (not (and (eq (plist-get record :machine) 'upload) (plist-get record :base))))"),
    (SYNC, 'restore-over-a-request-out', '          ((or (plist-get record :owed) (plist-get record :in-flight))\n',
     '          ((and nil (plist-get record :owed) (plist-get record :in-flight))\n'),
    (SYNC, 'restore-with-an-unsent-save', '          ((techo-sync-pending-p record)\n           "it holds an edit not sent yet',
     '          ((and nil (techo-sync-pending-p record))\n           "it holds an edit not sent yet'),
    (SYNC, 'restore-over-a-given-up-request', '          ((plist-get record :given-up)\n           (format "a request of it was given up',
     '          ((and nil (plist-get record :given-up))\n           (format "a request of it was given up'),
    (SYNC, 'restore-over-a-request-not-settled', '          ((techo-sync-local-edit-p record)\n           (format "a request of it is not settled',
     '          ((and nil (techo-sync-local-edit-p record))\n           (format "a request of it is not settled'),
    (SYNC, 'restore-of-a-dangling-link-not-found', '  (let* ((record (or (and (not (file-remote-p file)) (techo-sync--record-of-note file))\n                     (techo-sync--record-of-name file)))',
     '  (let* ((record (and (not (file-remote-p file)) (techo-sync--record-of-note file)))'),
    (SYNC, 'restore-asked-twice', '          ((assoc id techo-sync--restoring)', '          ((and nil (assoc id techo-sync--restoring))'),
    (SYNC, 'restore-queued-words-hide-the-wait', '                                    ((techo-sync-down) " once the server answers")',
     '                                    (nil " once the server answers")'),
    (SYNC, 'restore-not-sent-by-the-pump', '  (let ((taken nil) (id nil))\n    (techo-sync--send-restore)\n',
     '  (let ((taken nil) (id nil))\n'),
    (SYNC, 'restore-not-counted-busy', '               (or techo-sync--restoring\n',
     '               (or nil\n'),
    (SYNC, 'restore-of-a-forgotten-note-read', '        (if (null record)\n            (setq techo-sync--restoring (delq entry techo-sync--restoring))',
     '        (if nil\n            (setq techo-sync--restoring (delq entry techo-sync--restoring))'),
    (SYNC, 'restore-takes-an-old-mark', "     ((memq 'mark-old facts)\n      (techo-sync--log 'user \"%s was not restored: its read came",
     "     ((and nil (memq 'mark-old facts))\n      (techo-sync--log 'user \"%s was not restored: its read came"),
    (SYNC, 'restore-takes-another-mark', "     ((or (memq 'mark-new facts) (plist-get sync :suspect))", '     (nil'),
    (SYNC, 'restore-401-as-no-answer', "     ((eql status 401)\n      (techo-sync--log 'user \"%s was not restored: the server refused the key",
     "     ((and nil (eql status 401))\n      (techo-sync--log 'user \"%s was not restored: the server refused the key"),
    (SYNC, 'restore-no-answer-as-a-refusal', "     ((techo-sync-read-unanswered-p status)\n      (techo-sync--log 'user \"%s was not restored: its read got no answer",
     "     ((and nil (techo-sync-read-unanswered-p status))\n      (techo-sync--log 'user \"%s was not restored: its read got no answer"),
    (SYNC, 'restore-404-not-gone', '      (techo-sync--gone id (format "its node read answered 404 %s" (or code "")))',
     '      (ignore code)'),
    (SYNC, 'restore-not-judged-again-at-the-answer', '         (problem (or (techo-sync-restore-problem (techo-sync--restore-facts file record anyway))\n                      (techo-sync-restore-node-problem',
     '         (problem (or nil\n                      (techo-sync-restore-node-problem'),
    (SYNC, 'restore-writes-a-trashed-node', '        ((equal (plist-get node :state) "trashed")\n         (format "%s was not restored: it is in the server\'s trash',
     '        ((and nil (equal (plist-get node :state) "trashed"))\n         (format "%s was not restored: it is in the server\'s trash'),
    # M3a4: an archive is restored as any version.  M3b3b: so is a move; the check refuses a state Techo does
    # not know (the name kept for its record).
    (SYNC, 'restore-writes-a-moved-node', '        ((not (techo-sync-state-takeable-p base node))\n         (format "%s was not restored: %s"',
     '        ((and nil (not (techo-sync-state-takeable-p base node)))\n         (format "%s was not restored: %s"'),
    (SYNC, 'restore-writes-a-tags-line-for-none', "    (when (equal (plist-get value :tags) [])\n      (setq value (plist-put value :tags :keep)))\n",
     ''),
    (SYNC, 'restore-lock-unchecked', '      (techo-sync--check-lock)\n      (let* ((text (plist-get made :text))',
     '      (let* ((text (plist-get made :text))'),
    (SYNC, 'restore-before-its-intent', '          (techo-sync--put-record id intended))', '          (ignore intended))'),
    (SYNC, 'restore-intent-as-a-write', '                           :restore t))', '                           ))'),
    (NOTE, 'restore-overwrites-a-file', '          (add-name-to-file temp path nil)', '          (add-name-to-file temp path t)'),
    (SYNC, 'restore-sync-failure-unsaid', "                 (techo-sync--intent-held\n                  id (techo-sync-record id)\n                  (format \"it is back, but its directory's sync failed",
     "                 (ignore\n                  id (techo-sync-record id)\n                  (format \"it is back, but its directory's sync failed"),
    (SYNC, 'restore-failure-left-undecided', '                (error (techo-sync--restore-failed id file problem) nil)))', '                (error nil)))'),
    (SYNC, 'restore-failure-over-a-file-not-decided', '    (if (techo-sync--there-p file)\n        (techo-sync--recover-intent id record)',
     '    (if nil\n        (techo-sync--recover-intent id record)'),
    (SYNC, 'restore-not-settled', '          (techo-sync--acknowledge id record intent text (plist-get receipt :hash)\n                                   (plist-get record :settle))',
     '          (techo-sync--acknowledge id record intent text (plist-get receipt :hash)\n                                   nil)'),
    (SYNC, 'restore-done-unsaid', "          (techo-sync--log 'user \"%s\" (techo-sync--restored-words\n                                      name (plist-get node :revision)))",
     '          (ignore name)'),
    (SYNC, 'restore-recovery-retires-silently', "      (techo-sync--log 'user \"%s was not restored: Techo's write of it did not happen;",
     "      (techo-sync--log 'step \"%s was not restored: Techo's write of it did not happen;"),
    (SYNC, 'restore-recovery-drops-as-a-write', '     ((and (plist-get intent :restore) (not (equal hash (plist-get intent :after))))',
     '     ((and nil (plist-get intent :restore) (not (equal hash (plist-get intent :after))))'),
    (SYNC, 'restore-recovery-done-unsaid', '        (when (plist-get intent :restore)\n          (techo-sync--log \'user "%s" (techo-sync--restored-words',
     '        (when nil\n          (techo-sync--log \'user "%s" (techo-sync--restored-words'),
    (NOTE, 'create-leaves-the-temporary-name', "(list path problem))))\n          (delete-file temp)\n",
     "(list path problem))))\n"),
    (NOTE, 'create-no-directory-sync', '              (funcall techo-note-sync-function (list (file-name-directory path)))', '              nil'),
    (NOTE, 'create-reentry-unguarded', '  (when techo-note--writing\n    ;; A create begun inside', '  (when nil\n    ;; A create begun inside'),
    (NOTE, 'create-mode-private', '          (set-file-modes temp (logand #o666 (default-file-modes)))\n', ''),
    (NOTE, 'create-failed-sync-as-a-failed-write', "            (error (signal 'techo-note-not-synced (list path receipt problem))))",
     '            (error (signal (car problem) (cdr problem))))'),
    # M3a1: local pre-checks and a Note's props.  Each limit off by one and in the wrong unit; the
    # projection's own rules the twin of the prototype's spec holds; the hold: ignored, not kept by a
    # save, not judged again at the freeze, not carried at the hand-off, lapsing by no hash, kept by a
    # resolve, unsaid, an older save sent in its place; a restore, a resume, a resolve and `behind' that
    # do not know it; TECHO_AT not compared, not written, not merged, props sent when it is unchanged,
    # members the client does not know dropped; a content type reviewed and resolved; the request built
    # twice.
    (SYNC, 'precheck-title-at-the-limit-held', "((past 'title-too-long techo-sync-title-most (length title)))",
     "((past 'title-too-long techo-sync-title-most (1+ (length title))))"),
    (SYNC, 'precheck-title-in-utf-16-units', "((past 'title-too-long techo-sync-title-most (length title)))",
     "((past 'title-too-long techo-sync-title-most\n                   (/ (string-bytes (encode-coding-string title 'utf-16be t)) 2)))"),
    (SYNC, 'precheck-body-at-the-limit-held', "                   (string-bytes (encode-coding-string body 'utf-8 t))))",
     "                   (1+ (string-bytes (encode-coding-string body 'utf-8 t)))))"),
    (SYNC, 'precheck-body-in-characters', "                   (string-bytes (encode-coding-string body 'utf-8 t))))",
     '                   (length body)))'),
    (SYNC, 'precheck-request-at-the-limit-held', '                   (string-bytes (json-serialize object))))))))',
     '                   (1+ (string-bytes (json-serialize object)))))))))'),
    (SYNC, 'precheck-request-unescaped', '                   (string-bytes (json-serialize object))))))))',
     "                   (string-bytes (encode-coding-string (concat title body) 'utf-8 t))))))))"),
    (SYNC, 'precheck-id-unchecked', "      (cond ((not (techo-note-v7-p (plist-get value :id))) (list :rule 'id-not-v7))",
     "      (cond ((and nil (not (techo-note-v7-p (plist-get value :id)))) (list :rule 'id-not-v7))"),
    (SYNC, 'precheck-nul-unchecked', '            ((or (string-search "\\0" title) (string-search "\\0" body)) (list :rule \'nul))',
     '            ((and nil (string-search "\\0" title) (string-search "\\0" body)) (list :rule \'nul))'),
    (SYNC, 'precheck-fifty-one-tags-pass', "((and (vectorp tags) (past 'tags-too-many techo-sync-tags-most (length tags))))",
     "((and nil (vectorp tags) (past 'tags-too-many techo-sync-tags-most (length tags))))"),
    (SYNC, 'precheck-a-long-tag-passes', "(apply #'max 0 (mapcar #'length tags)))))",
     '0)))'),
    # M3d2: re-pointed; the record is made once, the body judged as sent.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'precheck-measures-another-request',
     "(record (if base (list :machine 'upload :base base :props-ack ack)\n                   (list :machine 'create)))",
     "(record (list :machine 'create))"),
    (SYNC, 'request-built-twice',
     '      (techo-sync-request-object (if was (plist-put (copy-sequence record) :base was) record)\n'
     '                                 value))',
     "      (append `((title . ,(plist-get value :title)) (body . ,(plist-get value :body))\n"
     "                (content_type . ,(plist-get (plist-get record :base) :content-type)))\n"
     "              (unless (eq (plist-get value :tags) :keep)\n"
     "                `((tags . ,(plist-get value :tags))))))"),
    (SYNC, 'put-props-judged-on-the-moved-base',
     '(techo-sync-request-object (if was (plist-put (copy-sequence record) :base was) record)',
     '(techo-sync-request-object (if nil (plist-put (copy-sequence record) :base was) record)'),
    # M3d2: re-pointed; an Org file's write sends text/org, whatever its base's type.
    (SYNC, 'put-content-type-of-the-base', '      (cons (plist-get value :body) "text/org"))))',
     '      (cons (plist-get value :body) (or (plist-get base :content-type) "text/org")))))'),
    # M4a4: what the server says a word is stored as, which lets a merge of a person's tags go unasked.
    (TAGS, 'ask-answers-matched-to-the-wrong-words', '                  words (append stored nil))))', '                  words (reverse (append stored nil)))))'),
    (TAGS, 'ask-short-answer-taken', '  (and (vectorp stored) (= (length stored) (length words))\n', '  (and (vectorp stored)\n'),
    (TAGS, 'ask-null-kept-as-a-stored-form', '(cons word (and (stringp form) form))', '(cons word (if (stringp form) form word))'),
    (TAGS, 'ask-word-proven-by-another-s-form', '(if (member raw known) (cons raw raw) (assoc raw forms))', '(if (member raw known) (cons raw raw) (car forms))'),
    (TAGS, 'ask-past-the-count', '(>= (length batch) techo-tags-ask-most)', '(> (length batch) techo-tags-ask-most)'),
    (TAGS, 'ask-past-the-bytes', '(> (+ empty bytes size -1) techo-tags-ask-bytes-most)', '(> (+ empty bytes -1) techo-tags-ask-bytes-most)'),
    (SYNC, 'ask-failed-answer-taken', "  (let ((answered (and (eql (plist-get answer :status) 200)\n", '  (let ((answered (and t\n'),
    (SYNC, 'ask-failed-holds-the-head', "         (not (member (plist-get record :id) techo-sync--tags-unasked))\n", ''),
    (SYNC, 'ask-in-a-refused-word-s-place', '          (mapcar #\'car (techo-sync--tags-learnt (plist-get value :tags)))))',
     '          (and (techo-sync--tags-learnt (plist-get value :tags)) (append (plist-get value :tags) nil))))'),
    (SYNC, 'ask-known-words-asked-again', "                                          (techo-sync--tags-learnt tags))))))\n", '                                          nil)))))\n'),
    (SYNC, 'ask-forgotten-by-a-create-s-merge', '(plist-get record :props-ack) forms)))))', '(plist-get record :props-ack))))))'),
    (SYNC, 'ask-forgotten-by-a-merge', '(techo-tags-merge base local remote ack nil forms)', '(techo-tags-merge base local remote ack)'),
    # A held word found stored: the person is told, and only the person's act takes the save.
    (SYNC, 'found-word-takes-the-save', '                       (plist-put (copy-sequence hold) :told t)))))\n',
     '                       (plist-put (copy-sequence hold) :told t)))\n           (techo-sync-saved (plist-get record :file))))\n'),
    (SYNC, 'found-word-hold-lifted-by-a-step', '          (techo-sync--retake-p record)\n          ;; A parent is judged', '          ;; A parent is judged'),
    (SYNC, 'tags-read-before-a-note', '    (techo-sync--send-attach)\n    (while', '    (techo-sync--send-attach)\n    (techo-sync--send-tags-read)\n    (while'),
    # M4a3: a refused word, and the mark that sends it.
    (SYNC, 'refused-word-not-held', "               (and refused (append (list :rule 'tag-refused) refused))))\n",
     "               (and nil refused (append (list :rule 'tag-refused) refused))))\n"),
    (SYNC, 'stored-tag-refused', '                             tags (append (plist-get base :tags) taken nil))))\n',
     '                             tags (append taken nil))))\n'),
    (SYNC, 'mark-ignored-at-a-resend',
     '    (let ((held (techo-sync--limit-passed record (plist-get record :save))))\n      (when held',
     '    (let ((held (techo-sync--limit-passed (techo-sync--without-key record :tag-marks)\n'
     '                                          (plist-get record :save))))\n      (when held'),
    (SYNC, 'mark-ignored-by-a-merge', '                (limit (techo-sync--limit-passed merged value)))',
     '                (limit (techo-sync--limit-passed (techo-sync--without-key merged :tag-marks) value)))'),
    (SYNC, 'mark-outlives-its-word', '     (if (equal kept marks) record (plist-put (copy-sequence record) :tag-marks kept))\n',
     '     (if (or t (equal kept marks)) record (plist-put (copy-sequence record) :tag-marks kept))\n'),
    (SYNC, 'mark-dropped-at-the-hand-off', '    :lines-out :lines-held :tag-marks :tag-rewrites :replaced)\n',
     '    :lines-out :lines-held :tag-rewrites :replaced)\n'),
    (SYNC, 'older-save-sent-in-place-of-a-refused-word',
     '         (hold (plist-get record :prechecked))\n         (events\n',
     '         (hold (plist-get record :prechecked))\n'
     '         (value (if (techo-sync--tag-rule-p hold) old value))\n'
     '         (hold (if (techo-sync--tag-rule-p hold) nil hold))\n'
     '         (record (plist-put record :prechecked hold))\n         (events\n'),
    (SYNC, 'hold-of-a-part-of-the-save', '          (setq record (plist-put record :prechecked hold))\n', ''),
    (SYNC, 'stopped-hold-of-a-part-of-the-save',
     '      (techo-sync--put-settled id (plist-put (techo-sync--stopped-save record value events)\n'
     '                                             :prechecked hold))\n',
     '      (techo-sync--put-settled id (techo-sync--stopped-save record value events))\n'),
    (SYNC, 'release-takes-no-save', '         (techo-sync-saved file)))))\n  (techo-sync--pump))',
     '         nil))))\n  (techo-sync--pump))'),
    (SYNC, 'release-judges-no-heading',
     "                  ;; A hold released: its save is taken whole, below.\n"
     '                  (not (techo-sync--retake-p record)))\n',
     '                  )\n'),
    (SYNC, 'stored-tag-stripped', '(and (techo-sync--refused-word unmarked (vector word))\n',
     '(and (techo-tags-refused-word (vector word) nil)\n'),
    (TAGS, 'unproven-word-held', "           when (eq class 'refused)\n", "           when (memq class '(refused unproven))\n"),
    (SYNC, 'hold-ignored', '       (not (techo-sync-precheck-hold record))\n', ''),
    (SYNC, 'hold-not-kept-by-a-save', '         (record (techo-sync--prechecked record value))\n',
     ''),
    (SYNC, 'older-save-sent-under-a-held-one', '         (hold (plist-get record :prechecked))\n         (events\n',
     '         (hold (plist-get record :prechecked))\n         (value (if hold old value)) (hold nil)\n         (record (plist-put record :prechecked nil))\n         (events\n'),
    (SYNC, 'hold-not-kept-at-a-capture',
     '              (techo-sync--prechecked\n               (techo-sync--lines-noted\n                (append (list :id id :file truename',
     '              (prog1\n               (techo-sync--lines-noted\n                (append (list :id id :file truename'),
    (SYNC, 'hold-not-judged-at-the-freeze', '                   (techo-sync--freeze-held id record event)))\n',
     '                   nil))\n'),
    (SYNC, 'hold-dropped-at-the-hand-off', "            :prechecked (plist-get created :prechecked)\n            :machine 'upload :state (plist-get techo-machine-upload :initial)\n", "            :machine 'upload :state (plist-get techo-machine-upload :initial)\n"),
    (SYNC, 'hold-by-no-hash', '    (and held (equal (plist-get held :hash) (plist-get record :hash)) held)))',
     '    held))'),
    (SYNC, 'resolve-keeps-a-hold', '                  (techo-sync--unheld)\n', ''),
    (SYNC, 'hold-unsaid-at-a-save', '    (when held (techo-sync--log \'refused "%s" (techo-sync--held-words record held)))\n', ''),
    (SYNC, 'hold-unsaid-at-the-freeze', '        (techo-sync--log \'refused "%s" (techo-sync--held-words record held))\n        t))))',
     '        t))))'),
    (SYNC, 'behind-misses-a-hold', '  (let ((held (and record (techo-sync-precheck-hold record))))\n    (if (null held)',
     '  (let ((held nil))\n    (if (null held)'),
    (SYNC, 'restore-over-a-held-save', '          ((techo-sync-precheck-hold record)\n           (format "it holds a save not sent,',
     '          ((and nil (techo-sync-precheck-hold record))\n           (format "it holds a save not sent,'),
    (SYNC, 'resume-says-no-hold', '      (when limit (techo-sync--log \'user "%s" (techo-sync--held-words record limit))))',
     '      (ignore limit))'),
    (SYNC, 'resolve-keeps-a-file-past-a-limit', '          (limit\n           (format "%s cannot be resolved keeping the file:',
     '          ((and nil limit)\n           (format "%s cannot be resolved keeping the file:'),
    # M3d2: an Org file kept over a version not Org agrees nothing with it (the keep is otherwise
    # held at once); taking such a version is no refusal since, nor a restore of one.
    (SYNC, 'keep-of-an-org-file-agrees-a-version-not-org',
     '         (agreed (and (eq (techo-sync--foreign-p node)\n',
     '         (agreed (and (or t (techo-sync--foreign-p node)\n'),
    (SYNC, 'at-not-held', '       (equal (techo-sync--at save) (techo-sync--at sent))\n', ''),
    (SYNC, 'at-not-at-base', '       (equal (techo-sync--at save) (techo-sync--at base))\n', ''),
    (SYNC, 'at-not-pending', '              (equal (techo-sync--at save) (techo-sync--at agreed))\n', ''),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'at-change-no-save',
     '                                 (equal (techo-sync--at value) (techo-sync--at old))\n                                 ;; A Contact',
     '                                 ;; A Contact'),
    (SYNC, 'at-not-written-by-a-save', '                                     (techo-sync--save-field record context :body)\n                                     context :props)))',
     '                                     record context :body)))'),
    (SYNC, 'at-sent-when-unchanged', "    (unless (equal at (alist-get 'at base-props))\n", '    (progn\n'),
    (SYNC, 'note-props-drop-unknown-on-set', '              (let ((props (copy-alist base-props)))', '              (let ((props nil))'),
    (SYNC, 'note-props-drop-unknown-on-removal', "            (assq-delete-all 'at (copy-alist base-props)))", '            nil)'),
    (SYNC, 'note-props-changes-the-base', '              (let ((props (copy-alist base-props)))', '              (let ((props base-props))'),
    # M3c4: re-pointed; a Task's props end alike.
    (SYNC, 'note-props-removal-omitted', "            (assq-delete-all 'at (copy-alist base-props)))\n          (make-hash-table)))))\n", "            (assq-delete-all 'at (copy-alist base-props)))\n          nil))))\n"),
    (SYNC, 'at-conflict-taken', "       ((null at) '(:fact merge-conflict :reason at))\n", ''),
    # M3c5: re-pointed; a Task's props merge too.
    # M3c6's review: re-pointed; the status rebases from the base.
    # M3c7: re-pointed; the status rebased is Decide's, given.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'at-merged-from-the-head',
     '                                      (plist-put :props\n                                                 (if contact (car props)\n                                                   (techo-sync--merged-props\n                                                    save head base (car at) (car deadline)\n                                                    (car scheduled) (car status))))',
     '                                      (plist-put :props (plist-get (techo-sync--node-value head)\n                                                                   :props))'),
    # M3d2: re-pointed; a body not Org, the save's body edited, is for a person.
    (SYNC, 'content-type-change-merged', "       ((null body) '(:fact merge-conflict :reason content-type))\n", ''),
    (SYNC, 'review-words-at-unsaid', "              ('at (format \"and the server's revision %s both changed the TECHO_AT of \\\n"
     "revision %s\" now since))\n", ''),
    # The coordinator's change (2026-12-18): props are the server's to judge, as it stores them; its
    # 413 names the limit.
    (SYNC, 'props-refusal-in-any-words', '                       "props_too_large")\n                (eq state \'refused))',
     '                       "no_such_code")\n                (eq state \'refused))'),
    # M3a1 round 2 (the review): a stopped Note's save kept whole, by the table or as a review keeps
    # one; a hold judged again at the hand-off and where a step moves the base; the save and the freeze
    # judged on the base, not as a create; a removal of `at' made on a copy; no answer freezing a save;
    # a merge past a limit said as such; a review's ways out by its version; a hold said with the rest.
    # M4a3: re-pointed; the save's own hold is put back on it.
    (SYNC, 'stopped-save-not-kept', '(plist-put (techo-sync--stopped-save record value events)\n',
     '(plist-put record\n'),
    (SYNC, 'stopped-save-unkept-without-a-row', '    (or stepped (techo-sync--review-save record value))))', '    (or stepped record)))'),
    (SYNC, 'hold-not-judged-again-at-the-hand-off', '     ;; Judged as a create, a hold is judged again as the replace it is now.\n     (techo-sync--held-again\n      (append\n', '     ;; Judged as a create, a hold is judged again as the replace it is now.\n     (progn\n      (append\n'),
    (SYNC, 'hold-not-judged-again-when-the-base-moves', '    (setq record (techo-sync--held-again record))\n', ''),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'save-judged-on-no-base',
     '                   (techo-sync--limit-passed record value)\n',
     '                   (techo-sync-precheck value nil)\n'),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'freeze-judged-on-no-base',
     '    (let ((held (techo-sync--limit-passed record (plist-get record :save))))\n      (when held',
     '    (let ((held (techo-sync-precheck (plist-get record :save) nil)))\n      (when held'),
    (SYNC, 'note-props-removal-changes-the-base', "            (assq-delete-all 'at (copy-alist base-props)))", "            (assq-delete-all 'at base-props))"),
    # Since M3b1 an answer's set-attempt recovers the kept request; only a dispatch or a retry, each
    # with a new ID, freezes the save. The mutant freezes the save under the answer's ID instead.
    (SYNC, 'attempt-frozen-on-an-answers-request-id',
     '               (put :attempt (techo-sync--recovered old context json))\n',
     '               (put :attempt (list :value (plist-get old :save) :rid (plist-get context :rid-sent)\n'
     '                                   :if-match (plist-get (plist-get old :base) :revision)\n'
     '                                   :hash (plist-get old :hash) :mark (plist-get old :base-mark)\n'
     '                                   :was (plist-get old :base)))\n'),
    (SYNC, 'outcome-of-a-request-not-its-own', "    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))\n           (cons sent (alist-get 'revision json)))",
     "    (cond ((memq event '(created applied replayed))\n           (cons sent (alist-get 'revision json)))"),
    (SYNC, 'merge-held-said-as-sent', "           (if limit\n               (techo-sync--log 'user", "           (if nil\n               (techo-sync--log 'user"),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'merge-not-judged-as-it-is-written',
     '                (limit (techo-sync--limit-passed merged value)))',
     '                (limit nil))'),
    # M3b4b: re-pointed; the ways out are told with the Note's move to make.
    # M3c7's second review: re-pointed; a held request's review says what keeping its file sends.
    (SYNC, 'ways-out-by-the-reason',
     '            (techo-sync--ways-out (plist-get record :head) record\n'
     '                                  (plist-get decision :restored)))))',
     "            (if (eq (plist-get decision :reason) 'content-type) techo-sync--foreign-ways-out\n"
     '              techo-sync--review-ways-out))))'),
    # M3c7's review: re-pointed; the ways out are judged under the read's mark.  Its second
    # review: re-pointed; judged as a review `restored'.
    (SYNC, 'settle-review-offers-a-version-not-org', '(ways (techo-sync--ways-out node record t))',
     '(ways techo-sync--review-ways-out)'),
    (SYNC, 'revision-words-hide-the-content-type', '  (if (techo-sync--foreign-p node)\n      (format "%s, %s, not Org"',
     '  (if nil\n      (format "%s, %s, not Org"'),
    (SYNC, 'behind-says-only-the-hold', '        (if why (concat why "; " words) words)))))', '        words))))'),
    # M3d2: re-pointed; an Org file over a version not Org.
    (SYNC, 'review-ways-out-of-a-content-type-as-any',
     '    (cond ((and (techo-sync--foreign-p node)\n',
     '    (cond ((and nil (techo-sync--foreign-p node)\n'),
    # M2d2 round 2: an empty directory, taken as an unmounted mount point, and the prefix that restores
    # there anyway; a deleted file whose Note is held; the guards round 1 left with no spec; a restore
    # kept till answered; a buffer that does not hold the Note; a trash name the person owns; plain
    # words for what can never be restored; a restore dropped at the session's end; what the list holds.
    (SYNC, 'missing-empty-as-there', "          ((null (directory-files dir nil directory-files-no-dot-files-regexp t 1)) 'empty)",
     "          (nil 'empty)"),
    (SYNC, 'restore-anyway-ignored', "         (away (and (not (and (plist-get facts :anyway) (eq (plist-get facts :dir) 'empty)))",
     "         (away (and (not nil)"),
    (SYNC, 'restore-anyway-over-any-directory', "(not (and (plist-get facts :anyway) (eq (plist-get facts :dir) 'empty)))",
     "(not (and (plist-get facts :anyway) t))"),
    (SYNC, 'restore-anyway-forgotten-at-the-answer', '                            (let ((anyway (plist-get (cdr entry) :anyway)))',
     '                            (let ((anyway nil))'),
    (SYNC, 'restore-anyway-not-looked-in', "         (looked (or (eq status 'there) (and anyway (eq status 'empty)))))",
     "         (looked (eq status 'there)))"),
    (SYNC, 'restore-command-drops-the-prefix', '     (techo-sync--restore (expand-file-name file) (and anyway t)))))',
     '     (techo-sync--restore (expand-file-name file) nil))))'),
    (SYNC, 'missing-restore-drops-the-prefix', '        (techo-restore-local-copy (nth 2 entry) anyway)',
     '        (techo-restore-local-copy (nth 2 entry) nil)'),
    (SYNC, 'gone-file-words-ignore-the-directory', '    (cond (away (format "the file of an enrolled Note, %s, is gone: %s" name away))',
     '    (cond ((and nil away) (format "the file of an enrolled Note, %s, is gone: %s" name away))'),
    (SYNC, 'deleted-words-ignore-the-hold', '          (hold (format "the file of an enrolled Note, %s, is gone, and it cannot be restored',
     '          ((and nil hold) (format "the file of an enrolled Note, %s, is gone, and it cannot be restored'),
    (SYNC, 'behind-misses-a-deleted-file', '          ((and record (techo-sync--deleted-here-p record))',
     '          ((and nil record (techo-sync--deleted-here-p record))'),
    (SYNC, 'deleted-here-of-a-note-away', '         (not (or (plist-get record :trash) (plist-get record :gone) (plist-get record :purged)\n                  (equal (plist-get (plist-get record :base) :state) "trashed")))',
     '         t'),
    (SYNC, 'missing-deleted-ignores-the-hold', "           (cons 'deleted (if hold", "           (cons 'deleted (if nil"),
    (SYNC, 'restore-over-a-merge-as-an-unsent-edit', "          ((eq (plist-get record :state) 'merging)\n",
     "          ((and nil (eq (plist-get record :state) 'merging))\n"),
    (SYNC, 'restore-over-a-refused-save-as-an-unsent-edit', "          ((eq (plist-get record :state) 'refused)\n",
     "          ((and nil (eq (plist-get record :state) 'refused))\n"),
    (SYNC, 'resolve-deleted-as-unreadable', '          ((and (null read) gone)\n           (format "%s was deleted here, and resolving',
     '          ((and nil (null read) gone)\n           (format "%s was deleted here, and resolving'),
    (SYNC, 'undo-deleted-as-unreadable', '          ((and (null read) gone)\n           (format "%s was deleted here, and undoing',
     '          ((and nil (null read) gone)\n           (format "%s was deleted here, and undoing'),
    (SYNC, 'restore-answer-skips-the-sync', '    (when status (techo-sync--sync-answer answer nil))', '    (ignore status)'),
    (SYNC, 'missing-visit-asks-a-remote-name', "    (cond ((eq kind 'unavailable)\n           (techo-sync--log 'user \"%s: %s, so there is no file to visit\"",
     "    (cond ((and nil (eq kind 'unavailable))\n           (techo-sync--log 'user \"%s: %s, so there is no file to visit\""),
    (SYNC, 'restore-ignores-a-buffer-at-the-answer', '         (problem (or (techo-sync-restore-problem (techo-sync--restore-facts file record anyway))',
     '         (problem (or (techo-sync-restore-problem (plist-put (techo-sync--restore-facts file record anyway) :buffers nil))'),
    (SYNC, 'restore-ignores-a-buffer-not-the-note', '          (buffer\n           (format "%s is open in buffer %s, which does not hold',
     '          (nil\n           (format "%s is open in buffer %s, which does not hold'),
    (SYNC, 'restore-says-save-to-any-buffer', '                                               (techo-sync--holds-note-p buffer record)))',
     '                                               t))'),
    (SYNC, 'restore-dropped-when-sent', '          (techo-sync--send (techo-sync-get-request id)\n                            (format "restore %s"',
     '          (setq techo-sync--restoring (delq entry techo-sync--restoring))\n          (techo-sync--send (techo-sync-get-request id)\n                            (format "restore %s"'),
    (SYNC, 'enrol-refuses-a-name-a-trash-would-take', '(techo-sync--ids-of-file truename)\n           for record = (techo-sync-record id)\n           when (and (plist-get record :trash) (equal (plist-get record :file) truename))',
     '(techo-store-ids techo-sync--store)\n           for record = (techo-sync-record id)\n           when (or (and (plist-get record :trash) (equal (plist-get record :file) truename))\n                    (member truename (techo-sync-trash-names (plist-get record :file) id)))'),
    (SYNC, 'restore-link-refusal-as-any-failure', "      (if (eq (car problem) 'techo-note-link-refused)", '      (if nil'),
    (NOTE, 'create-link-refusal-as-a-file-error', "            (file-error (signal 'techo-note-link-refused (list path problem))))",
     '            (file-error (signal (car problem) (cdr problem))))'),
    (SYNC, 'restore-says-the-refusal-rule', '      (techo-sync--log \'user "%s was not restored: %s" name (techo-sync--unwritable-words made)))',
     '      (techo-sync--log \'user "%s was not restored: %s" name (techo-sync--refusal-words made)))'),
    (SYNC, 'unwritable-title-unsaid', "    (cond ((and (eq rule 'unrepresentable) (eq detail :title))",
     "    (cond ((and nil (eq rule 'unrepresentable) (eq detail :title))"),
    (SYNC, 'unwritable-body-title-unsaid', "          ((eq rule 'body-has-title)", "          ((and nil (eq rule 'body-has-title))"),
    (SYNC, 'restores-dropped-unsaid-at-close', '  (techo-sync--restores-dropped "the session ended")', '  (ignore "the session ended")'),
    (SYNC, 'restores-dropped-unsaid-at-logout', '        (techo-sync--restores-dropped "you logged out")', '        (ignore "you logged out")'),
    (SYNC, 'restore-stalled-sync-unsaid', '                              (cond (stalled " once the sync of the restore mark goes on")',
     '                              (cond (nil " once the sync of the restore mark goes on")'),
    (SYNC, 'missing-lost-words-ignore-the-record', '         (lost-words (if (plist-get record :save)', '         (lost-words (if nil'),
    (SYNC, 'restore-done-keeps-the-list', '          (techo-missing--refresh-open)))))))', '          (ignore)))))))'),
    (SYNC, 'recovery-done-keeps-the-list', '          (techo-missing--refresh-open))))\n', '          (ignore))))\n'),
    (SYNC, 'missing-header-says-only-why', '         ("Why: missing here, or trashed, purged or gone on the server" 0 nil)]',
     '         ("Why" 0 nil)]'),
    # M3a4: Notes meet the queue core through a seam; an archived or trashed head after a
    # 412; the held edit and its way out; retry, cancel, forget; a lost write noted.
    (SYNC, 'held-gate-dropped', '       (not (techo-sync-held record))\n       (pcase (cons', '       (pcase (cons'),
    # M3e8a (D9): the edit goes by itself once its node is shown out of the trash, on the old
    # base; `held-release-ignored' and `trash-words-untrashed-unsaid' are retired: nothing waits
    # for the person there.
    (SYNC, 'shown-out-of-the-trash-still-held',
     "  (if (and (plist-get record :untrashed) (plist-get view :base))\n",
     "  (if (and nil (plist-get record :untrashed) (plist-get view :base))\n"),
    (SYNC, 'held-edit-released-in-the-trash',
     '          ((and (techo-sync--trash-held-p record) (not (equal (plist-get node :state) "trashed")))\n',
     '          ((techo-sync--trash-held-p record)\n'),
    (SYNC, 'purge-kept-when-untrashed-elsewhere',
     "                    (car (memq (plist-get record :life) '(untrash purge))))))\n",
     "                    (car (memq (plist-get record :life) '(untrash))))))\n"),
    (SYNC, 'queue-why-judges-a-frozen-request', "    (and (eq (plist-get view :state) 'idle)\n",
     "    (and t\n"),
    (SYNC, 'held-wait-tried-again', "         (not (and (eq (plist-get waiting :event) 'dispatch) (techo-sync-held record)))\n",
     ''),
    (SYNC, 'lost-write-set-aside', '           (not (techo-sync--lost-write-p record answer)))', '           (not nil))'),
    (SYNC, 'lost-read-taken', "       (member (cons (plist-get record :machine) (plist-get record :state))\n               '((create . creating) (upload . waiting)))",
     "       t"),
    (SYNC, 'lost-answer-only-an-error', '  (and (plist-get answer :error)\n       (member (cons', '  (and t\n       (member (cons'),
    (SYNC, 'feed-untrash-not-noted', "          ((and (techo-sync--trash-held-p record) (not (equal (plist-get node :state) \"trashed\")))\n",
     "          ((and nil (techo-sync--trash-held-p record) (not (equal (plist-get node :state) \"trashed\")))\n"),
    (SYNC, 'feed-retrash-not-noted',
     "          ((techo-sync--untrash-at-rest-p record)\n           (cons 'retrashed",
     "          ((and nil (techo-sync--untrash-at-rest-p record))\n           (cons 'retrashed"),
    (SYNC, 'trash-held-when-stopped', '  (and (not (techo-sync--own-hold record))\n       (or (eq (techo-sync-held record) \'held)',
     '  (and t\n       (or (eq (techo-sync-held record) \'held)'),
    (SYNC, 'untrashed-revision-not-kept', '                     (plist-put :untrashed\n                                (and (not again)',
     '                     (plist-put :untrashed\n                                (and nil (not again)'),
    (SYNC, 'untrashed-kept-when-trashed-again', '                                (and (not again)\n', '                                (and t\n'),
    (SYNC, 'untrashed-revision-the-oldest', '                                     (list :revision (max (or revision 0)',
     '                                     (list :revision (min (or revision 0)'),
    (SYNC, 'release-at-save-ignored', '          (setq record (techo-sync--released record))\n', ''),
    (SYNC, 'release-at-resume-ignored', '      (unless (eq released record)\n', '      (unless t\n'),
    (SYNC, 'held-save-unsaid', "          (let ((trash (and events (techo-sync--trash-words record))))",
     "          (let ((trash nil))"),
    (SYNC, 'held-resume-unsaid', "    (let ((trash (techo-sync--trash-words (techo-sync-record (plist-get record :id)))))",
     "    (let ((trash nil))"),
    (SYNC, 'trash-words-purged-as-trashed', '                (cond ((plist-get record :purged) (techo-sync--kept-words record))',
     '                (cond (nil (techo-sync--kept-words record))'),
    (SYNC, 'kept-words-held-unsaid', '          ((and (not (techo-sync--own-hold record)) (techo-sync--trash-words record)))\n', ''),
    (SYNC, 'judge-untrashed-unsaid', '                                       (techo-sync--trash-words record))\n',
     '                                       nil)\n'),
    # M3b4b: re-pointed; a move's words are told beside it.
    (SYNC, 'adopted-unsaid', '        (when adopted (techo-sync--log \'user "%s" adopted))\n', '        (ignore adopted)\n'),
    (SYNC, 'adopted-said-of-the-same-state', '            (and (not (equal was "archived"))\n', '            (and t\n'),
    (SYNC, 'adopted-archive-says-review-sends', '                         (if (eq fact \'merge-conflict)\n',
     '                         (if nil\n'),
    # M3b3b: `untakeable-unknown-state-said-moved' and `untakeable-move-unsaid' are retired: a
    # move is taken, so no Note is behind for one, and the words name an unknown state only.
    # M3b4a: re-pointed; a refused move may be retried too.
    (SYNC, 'retry-refused-not-checked', "          ((not (or (eq (plist-get record :state) 'refused)\n                    ;; A refused move (slice M3b4a).\n                    (eq (plist-get (plist-get record :move) :state) 'refused)))\n           (format \"%s has no refused save to send again\" name))",
     '          (nil\n           (format "%s has no refused save to send again" name))'),
    # Its site moved in M3e2: a re-key's hold is the first clause.
    (SYNC, 'retry-own-hold-ignored', '          ((techo-sync--own-hold record)\n           (format "%s cannot be retried: %s" name (techo-sync--own-hold record)))',
     '          (nil\n           (format "%s cannot be retried: %s" name (techo-sync--own-hold record)))'),
    (SYNC, 'retry-limit-ignored', '          (limit (format "%s cannot be retried: its latest save is held',
     '          (nil (format "%s cannot be retried: its latest save is held'),
    (SYNC, 'retry-trash-ignored', "                                      (techo-queue-note-step 'replace) nil)\n               'held)",
     "                                      (techo-queue-note-step 'replace) nil)\n               'never)"),
    (SYNC, 'retry-reuses-the-refused-id', "      (techo-sync--step (plist-get record :id) 'retry (list :rid-new (techo-sync-uuid)))",
     "      (techo-sync--step (plist-get record :id) 'retry\n                        (list :rid-new (plist-get (car (last (plist-get record :given-up))) :rid)))"),
    (SYNC, 'retry-said-when-stopped', "      (unless (plist-get (techo-sync-record (plist-get record :id)) :stopped)\n",
     '      (progn\n'),
    (SYNC, 'never-left-ignores-the-ids', '  (null (plist-get record :ids)))', '  t)'),
    (SYNC, 'may-have-landed-for-an-upload', "  (and (eq (plist-get record :machine) 'create)\n       (not (memq (plist-get record :state) '(empty queued refused)))\n       (not (techo-sync--identity-p record))))",
     "  (and t\n       (not (memq (plist-get record :state) '(empty queued refused)))\n       (not (techo-sync--identity-p record))))"),
    (SYNC, 'may-have-landed-when-refused', "       (not (memq (plist-get record :state) '(empty queued refused)))\n       (not (techo-sync--identity-p record))))",
     "       (not (memq (plist-get record :state) '(empty queued)))\n       (not (techo-sync--identity-p record))))"),
    # M3c8b's review: re-pointed; a refusal is judged first, so the branches are a cond.
    (SYNC, 'forget-warning-dropped', '     ((and record (not anyway) (techo-sync-may-have-landed-p record))',
     '     ((and nil record (not anyway) (techo-sync-may-have-landed-p record))'),
    (SYNC, 'forget-anyway-ignored', '     ((and record (not anyway) (techo-sync-may-have-landed-p record))',
     '     ((and record (techo-sync-may-have-landed-p record))'),
    (SYNC, 'never-left-never', '  (null (plist-get record :ids)))', '  nil)'),
    # M3a4, round 2: a held Note that missed its untrash is released by the person's
    # save, resume or resolve; the marks go once nothing waits on them; true words.
    (SYNC, 'gone-keeps-the-untrash-mark',
     '      (when (plist-get record :untrashed) (setq record (plist-put record :untrashed nil)))\n', ''),
    (SYNC, 'untrashed-not-settled-by-the-base',
     '    (when (and untrashed (>= revision (plist-get untrashed :revision)))\n',
     '    (when (and nil untrashed (>= revision (plist-get untrashed :revision)))\n'),
    (SYNC, 'untrashed-settled-only-past-its-revision',
     '    (when (and untrashed (>= revision (plist-get untrashed :revision)))\n',
     '    (when (and untrashed (> revision (plist-get untrashed :revision)))\n'),
    (SYNC, 'unread-release-ignored',
     '        (unread (techo-sync--unread-past-trash record)))\n',
     '        (unread nil))\n'),
    (SYNC, 'unread-of-a-node-shown-trashed', '         (not (techo-sync--trashed-held record))\n', ''),
    (SYNC, 'unread-of-a-gone-note',
     "    (and (eq (techo-sync-held record) 'held)\n         (not (plist-get record :gone))\n",
     "    (and (eq (techo-sync-held record) 'held)\n"),
    (SYNC, 'unread-of-a-base-not-in-the-trash',
     "    (and (eq (techo-sync-held record) 'held)\n         (not (plist-get record :gone))\n",
     "    (and t\n         (not (plist-get record :gone))\n"),
    # M3c6's second review: re-pointed; a Task command left to send counts.
    (SYNC, 'release-leaves-a-spent-mark',
     '           (plist-put (copy-sequence record) :untrashed nil))\n          (untrashed record)\n',
     '           record)\n          (untrashed record)\n'),
    (SYNC, 'release-marked-seen-when-unread', '(list :revision unread :unread t)', '(list :revision unread)'),
    (SYNC, 'release-said-with-nothing-to-send', '        (when (plist-get record :untrashed)\n          (techo-sync--log',
     '        (when t\n          (techo-sync--log'),
    (SYNC, 'trashed-again-said-when-unread',
     '  (if (plist-get (plist-get record :untrashed) :unread)\n      (techo-sync--in-the-trash-words record)',
     '  (if nil\n      (techo-sync--in-the-trash-words record)'),
    (SYNC, 'adopted-said-in-a-held-review', '         (not (plist-get decision :restored))\n', ''),
    (SYNC, 'adopted-again-unsaid',
     '           ("trashed" (if (equal was "trashed") (techo-sync--trashed-again-words before)\n',
     '           ("trashed" (if (equal was "trashed") nil\n'),
    # M3e8a: re-pointed; the clause before decides what is out of the trash.
    (SYNC, 'retrash-of-a-node-out-of-the-trash',
     '          ((and (techo-sync--trash-held-p record) (not (equal (plist-get node :state) "trashed")))\n',
     '          ((and (techo-sync--trash-held-p record) (not (techo-sync--untrash-at-rest-p record))\n'
     '                (not (equal (plist-get node :state) "trashed")))\n'),
    (SYNC, 'untrash-at-rest-unmarked', "  (and (plist-get record :untrashed)\n       (not (techo-sync--own-hold record))\n       (eq (plist-get record :state) 'idle)))",
     "  (and t\n       (not (techo-sync--own-hold record))\n       (eq (plist-get record :state) 'idle)))"),
    (SYNC, 'untrash-at-rest-when-stopped', "  (and (plist-get record :untrashed)\n       (not (techo-sync--own-hold record))\n       (eq (plist-get record :state) 'idle)))",
     "  (and (plist-get record :untrashed)\n       t\n       (eq (plist-get record :state) 'idle)))"),
    (SYNC, 'untrash-at-rest-when-frozen', "  (and (plist-get record :untrashed)\n       (not (techo-sync--own-hold record))\n       (eq (plist-get record :state) 'idle)))",
     "  (and (plist-get record :untrashed)\n       (not (techo-sync--own-hold record))\n       t))"),
    (SYNC, 'still-trashed-held-as-any', "          ((techo-sync--trash-held-p record) (cons 'behind techo-sync--trashed-held))\n", ''),
    (SYNC, 'judge-stop-unsaid-for-a-held-edit', '                                  (and (not (techo-sync--own-hold record))\n',
     '                                  (and t\n'),
    (SYNC, 'kept-words-trash-before-the-stop',
     '          ((and (not (techo-sync--own-hold record)) (techo-sync--trash-words record)))\n',
     '          ((techo-sync--trash-words record))\n'),
    (SYNC, 'trash-words-unread-unsaid', '                      ((techo-sync--unread-past-trash record)\n',
     '                      (nil\n'),
    (SYNC, 'resolve-release-ignored',
     '                     (let* ((resolved (techo-sync--released\n',
     '                     (let* ((resolved (identity\n'),
    (SYNC, 'resolve-held-said-sent', '                                     ((techo-sync--trash-words resolved)\n',
     '                                     (nil\n'),
    (SYNC, 'resolve-release-unsaid', '                                     (released\n',
     '                                     (nil\n'),
    # The Note's node as the shell's shows it to the queue (`techo-queue-note-node').
    ('techo-queue.el', 'queue-view-ignores-the-props',
     ':content-type (plist-get node :content-type) :props (plist-get node :props))',
     ':content-type (plist-get node :content-type) :props nil)'),
    (SYNC, 'cancel-forgets-what-left', '                ((techo-sync-never-left-p record)\n', '                (t\n'),
    (SYNC, 'cancel-of-an-upload-says-a-create', "                                       ((eq (plist-get record :machine) 'create)\n                                        \"its create was sent",
     '                                       (t\n                                        "its create was sent'),
    # M3b1: a write of ours found landed is read back and decided from; a create's echoed 412 runs the give-up
    # rule's lookups, after it, in the guide's order (the guide, "Giving a request up").
    (SYNC, 'getrev-not-sent', "    ('send-getrev 'getrev)", "    ('send-getrev nil)"),
    (SYNC, 'copy-404-taken-as-a-purge',
     "     ((and (eq kind 'getrev) (eq event 'not-found) (not (plist-get record :stopped)))",
     "     ((and nil (eq kind 'getrev) (eq event 'not-found) (not (plist-get record :stopped)))"),
    (SYNC, 'decide-from-the-revision-expected', '               (put :base (techo-sync--copy-node old json))',
     '               (put :base (plist-get old :base))'),
    (SYNC, 'identity-without-lookups', "         (when open (add 'given-up-open))", "         (when nil (add 'given-up-open))"),
    (SYNC, 'lookups-before-the-412',
     "                    ('create (techo-sync-create-request\n"
     "                              record (plist-get (techo-store-sync techo-sync--store)\n"
     "                                                :synced)))",
     "                    ('create (if (plist-get record :given-up)\n"
     "                                 (techo-sync-lookup-request (techo-sync--asking record))\n"
     "                               (techo-sync-create-request\n"
     "                                record (plist-get (techo-store-sync techo-sync--store)\n"
     "                                                  :synced))))"),
    # Round 2: a Note in the review `identity' takes a new ID at forget, written only when the file holds the
    # bytes of its last save here.
    (SYNC, 'new-id-written-over-a-changed-file',
     "          ((not (equal (plist-get read :hash) (plist-get record :hash)))",
     "          (nil"),
    # M3b2: a Project or a Journal is a file of its own kind, with no props; a Task is a heading.
    # (`note-project-kind-accepted', which held a Project outside the slice, is retired with that rule.)
    # M3b3: re-pointed; a create's parent follows its kind.
    (SYNC, 'folder-kind-sent-as-note', "      (append `((kind . ,(plist-get value :kind)))\n",
     "      (append '((kind . \"note\"))\n"),
    # M3c4: re-pointed; a Task sends props too.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'folder-props-sent',
     '  (member (plist-get value :kind) \'("note" "task" "contact")))',
     '  t)'),
    (NOTE, 'note-task-file-accepted', """'("task" "contact")) (techo-note--refuse 'kind-misplaced""",
     """'("contact")) (techo-note--refuse 'kind-misplaced"""),
    # M3b2, round 2: a save of local text alone becomes the agreement only on the bytes agreed before it.
    (SYNC, 'local-save-agreed-over-unagreed-bytes',
     '       (equal (plist-get record :hash) (plist-get record :agreed-hash))\n', ''),
    # M3b3: parents at create; the dependency, the pre-checks at the command, the orphan.
    (SYNC, 'parent-wait-sends', "                 ((techo-queue-lost-p why nil context) 'orphaned)\n                 (t 'waiting))))))",
     "                 ((techo-queue-lost-p why nil context) 'orphaned)\n                 (t nil))))))"),
    (SYNC, 'parent-dropped-from-the-create',
     "              (and (plist-get value :parent) `((parent . ,(plist-get value :parent))))\n",
     "              nil\n"),
    (SYNC, 'parent-kind-unchecked',
     "            ((not (member kind (cdr (assoc (plist-get folder :kind) techo-queue-holds))))\n",
     "            ((and nil (member kind (cdr (assoc (plist-get folder :kind) techo-queue-holds))))\n"),
    (SYNC, 'parent-depth-off-by-one',
     "            ((> (techo-sync--folders-above parent view-of) techo-sync-folders-above-most)",
     "            ((>= (techo-sync--folders-above parent view-of) techo-sync-folders-above-most)"),
    (SYNC, 'parent-orphan-sent', "                 ((techo-queue-lost-p why nil context) 'orphaned)\n",
     "                 ((techo-queue-lost-p why nil context) nil)\n"),
    # M3b4a: re-pointed; a create's parent is judged, a replace's not.
    (SYNC, 'parent-save-ignored', "       (or replace (equal (plist-get save :parent) (plist-get sent :parent)))\n", ""),
    # M3b3, round 2: a merge, an agreement, a given-up create and a loop.
    (SYNC, 'merge-takes-a-moved-parent',
     "          ((techo-sync--parent-moved record local)\n           (format \"%s was not sent: %s\" name (techo-sync--parent-moved record local))))))",
     "          (nil\n           (format \"%s was not sent: %s\" name (techo-sync--parent-moved record local))))))"),
    # M3b4b: re-pointed; a file under another parent agrees but for it, its bytes not.
    # M3c6's review: re-pointed; a Task's keyword of another status agrees no bytes either.
    (SYNC, 'agreed-on-ignores-the-parent',
     "                        (equal (plist-get value :parent) (plist-get node :parent))))\n",
     "                        t))\n"),
    # M3b4a: re-pointed; only a create's given-up parent is judged.
    (SYNC, 'given-up-parent-ignored', "         (given (and record value (not made) (null (plist-get record :base))\n                     (techo-sync--given-up-parent record value)))\n",
     "         (given nil)\n"),
    (SYNC, 'parent-loop-unchecked', "      (cond ((and id (techo-sync--loop-p id parent view-of)) 'parent-loop)\n",
     "      (cond ((and nil (techo-sync--loop-p id parent view-of)) 'parent-loop)\n"),
    # M3b3b: parents from the server.  A move made elsewhere is taken where no parent change of
    # the file's own is pending, and only there; the person's text and line are kept.
    # M3b4b: re-pointed; the base's parent is a set once a review `parent' is resolved.
    (SYNC, 'rebase-takes-over-our-parent', "          ((or (member mine was) (equal mine now)) (list now)))))",
     "          (t (list now)))))"),
    (SYNC, 'moved-head-edit-dropped',
     "                            (techo-sync--with-parent merged (car parent)))\n",
     "                            (techo-sync--with-parent (techo-sync--node-value head) (car parent)))\n"),
    (SYNC, 'moved-head-parent-line-removed', "    (if parent (nconc out (list :parent parent)) out)))",
     "    out))"),
    (SYNC, 'moved-head-kept-unwritten', "             (equal (car parent) (plist-get save :parent)))\n",
     "             t)\n"),
    (SYNC, 'create-move-of-its-own-taken',
     "                (not (equal (plist-get frozen :parent) (plist-get record :maker-parent))))\n",
     "                nil)\n"),
    (SYNC, 'resolve-keeps-a-file-under-another-parent',
     "  (and value node (not (equal (plist-get value :parent) (plist-get node :parent)))\n",
     "  (and nil value node (not (equal (plist-get value :parent) (plist-get node :parent)))\n"),
    (SYNC, 'undo-puts-the-old-parent-back', "    (if (equal parent (plist-get local :parent))\n",
     "    (if t\n"),
    (NOTE, 'parent-upper-case-not-folded', "(downcase raw)", "raw"),
    # M3b3b round 2: a file whose parent the server holds it under too is taken, and only that file.
    # M3b4a: re-pointed; a node the server holds takes any parent now, a move, so the
    # guard is where a move is asked for: a parent the server is known to hold it under
    # asks for none.
    (SYNC, 'merge-takes-another-parent-than-the-head',
     "                (not (and newer (equal parent (car newer))))\n",
     "                (not newer)\n"),
    (SYNC, 'feed-writes-over-another-parent', "         (equal (plist-get value :parent) (car there))\n",
     "         t\n"),
    (SYNC, 'feed-writes-over-an-edit',
     "         (not (techo-sync-pending-p (list :save value :agreed agreed))))))",
     "         t)))"),
    (SYNC, 'move-taken-as-state-alone',
     "(defconst techo-sync--state-only-fields '(:title :tags :props :content-type :parent)",
     "(defconst techo-sync--state-only-fields '(:title :tags :props :content-type)"),
    # M3b4a: a Note's move, on the queue table (the owner's decisions O5 and O6).
    # Round 2, design A: the move record keeps no base; each take is handed the upload's now.
    ('techo-queue.el', 'move-sent-on-a-remembered-base',
     "         (let* ((base (techo-queue-note-node (plist-get record :base)))",
     "         (let* ((base (or (plist-get (car (plist-get move :given-up)) :was)\n"
     "                          (techo-queue-note-node (plist-get record :base))))"),
    (SYNC, 'move-sent-without-a-request-id',
     "\\\"\"))\n        (\"Techo-Request-Id\" . ,(plist-get attempt :rid)))\n      `((parent . ,(or parent :null))))",
     "\\\"\")))\n      `((parent . ,(or parent :null))))"),
    (SYNC, 'move-409-taken-as-applied', "         (decoded (list :rid rid :status status :code (alist-get 'code json)",
     "         (decoded (list :rid rid :status (if (eql status 409) 200 status) :code (alist-get 'code json)"),
    ('techo-queue.el', 'move-sent-before-its-parent-is-made',
     "          ((and (memq op '(move children)) (not (techo-queue--ready-p arg record context)))",
     "          ((and nil (memq op '(move children)) (not (techo-queue--ready-p arg record context)))"),
    # M3e4: re-pointed; a lifecycle step the queue takes next comes first.
    (SYNC, 'content-held-while-a-move-waits',
     "                            ((techo-sync-pending-p record) 'dispatch)",
     "                            ((and (techo-sync-pending-p record)\n                                  (not (techo-sync--move-wanted record)))\n                             'dispatch)"),
    # Round 2: re-pointed; a refused move goes where the file says, so cancel writes the
    # node's parent back over any other.
    # M3c6: re-pointed; a refused Task command's cancel writes its keyword back the same way.
    (SYNC, 'cancel-leaves-the-refused-parent',
     "         (write (and value same\n",
     "         (write (and nil value same\n"),
    # Round 2, design B: no target is kept on a step; the save's is worked out at each dispatch.
    (SYNC, 'retry-sends-the-refused-target',
     "                                          (list :command (list :op 'move :arg (car wanted))))))",
     "                                          (list :command (list :op 'move :arg\n"
     "                                                               (if (plist-get move :given-up)\n"
     "                                                                   (plist-get (plist-get (car (plist-get move :given-up)) :step) :arg)\n"
     "                                                                 (car wanted)))))))"),
    ('techo-queue.el', 'move-sent-on-a-remembered-mark',
     "                (techo-queue--put move :base base :base-mark (plist-get record :base-mark)",
     "                (techo-queue--put move :base base\n"
     "                                  :base-mark (or (plist-get (car (plist-get move :given-up)) :mark)\n"
     "                                                 (plist-get record :base-mark))"),
    # A move is pre-checked at the save, as a create's parent is (M3b3a's reasons).
    (SYNC, 'move-pre-checks-skipped',
     "                          ;; A move the save asks for (slice M3b4a).\n                          (techo-sync--move-wanted\n",
     "                          ;; A move the save asks for (slice M3b4a).\n                          (ignore\n"),
    # M3b4b, the review round: taking the server's version drops a move to make (finding
    # F1), and is refused only while a move's request may still land.
    (SYNC, 'theirs-taken-over-a-move',
     "          ((and theirs (memq (plist-get (plist-get record :move) :state) '(out stalled)))\n",
     "          ((and nil theirs (memq (plist-get (plist-get record :move) :state) '(out stalled)))\n"),
    # Round 3: cancel judges the file as it is on disk, a line put back there taken.
    (SYNC, 'cancel-disk-check-skipped',
     "         (same (equal (plist-get read :hash) (plist-get record :hash)))\n",
     "         (same t)\n"),
    # Round 2: cancel decides first, writes second.
    # M3c4: re-pointed; a Task is refused first.
    # M3c5: re-pointed; a Task's refused move is cancelled as a Note's.
    (SYNC, 'cancel-writes-before-it-is-taken', '         (problem (cond ((plist-get taken :stop)\n                         (format "the queue does not take it now', '         (problem (cond (nil\n                         (format "the queue does not take it now'),
    # Round 2: a move to make holds the feed's write, whatever the file's bytes.
    (SYNC, 'feed-writes-over-a-move-to-make',
     "            (not (techo-sync-pending-p record))\n            (not (techo-sync--move-pending-p record)))))",
     "            (not (techo-sync-pending-p record))\n            t)))"),
    # Round 3: the feed keeps the newest parent shown, the top level too, whatever the base's.
    (SYNC, 'behind-forgets-the-top-level',
     "         (parent (cond ((and shown revision (>= revision newest)) shown)\n",
     "         (parent (cond ((and shown revision (>= revision newest)) (and (car shown) shown))\n"),
    # M3b4b: a move's 412 read at once, and the review `parent'.
    (SYNC, 'move-412-taken-as-applied', "         (decoded (list :rid rid :status status :code (alist-get 'code json)",
     "         (decoded (list :rid rid :status (if (eql status 412) 200 status) :code (alist-get 'code json)"),
    # The 412'd move sent again as if unanswered: the same request ID, on the stale revision.
    (SYNC, 'move-412-sent-again-with-its-id',
     "          ((or (techo-sync-failure answer) (not (techo-sync--echo-p answer rid))\n               ;; A 200 is the node",
     "          ((or (eql status 412) (techo-sync-failure answer) (not (techo-sync--echo-p answer rid))\n               ;; A 200 is the node"),
    # No head read: the move goes again on the revision its 412 refused.
    # M3e4: re-pointed; the read's record is settled now, for a lifecycle step's state.  M3e5:
    # re-pointed; a folder purge's own step past it moves its phase on first.
    (SYNC, 'move-read-not-read',
     "                         (plist-put :result nil)\n                         (plist-put :state 'checking)\n",
     "                         (plist-put :result nil)\n                         (plist-put :state 'idle)\n"),
    # A review `parent' resolved with no head read: the move on a stale revision, no merge.
    # M3c7: re-pointed; a review `status' is resolved the same way, below.
    (SYNC, 'parent-resolved-unread',
     "                       (plist-put :state 'checking)\n                       (plist-put :sends 0)\n                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)\n                                                 :if-match (plist-get base :revision)\n                                                 :hash hash :mark (plist-get record :base-mark)\n                                                 :was base\n                                                 :parents",
     "                       (plist-put :state 'idle)\n                       (plist-put :sends 0)\n                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)\n                                                 :if-match (plist-get base :revision)\n                                                 :hash hash :mark (plist-get record :base-mark)\n                                                 :was base\n                                                 :parents"),
    # Taking the server's parent drops the move without writing the file.
    (SYNC, 'parent-taken-without-the-write',
     "         (why (or (plist-get new :refused)\n                  (and write\n                       (condition-case failure\n                           (progn\n                             (techo-sync--check-lock)\n                             (techo-sync--node-write record file (car (techo-note-buffers file))",
     "         (why (or (plist-get new :refused)\n                  (and write\n                       (condition-case failure\n                           (progn\n                             (techo-sync--check-lock)\n                             (ignore record file (car (techo-note-buffers file))"),
    # Taking the server's parent writes the file but keeps the move.
    # M3c7: re-pointed; a review `status' is resolved the same way.
    (SYNC, 'parent-written-but-kept',
     "(techo-sync--parent-resolved (plist-get record :id)\n                                                      (if write (plist-get new :text) text)",
     "(techo-sync--parent-resolved (plist-get record :id)\n                                                      text"),
    (SYNC, 'move-sent-while-the-parent-review-is-open',
     "       (not (plist-get record :review)) (not (plist-get record :settle))",
     "       (not (and (plist-get record :review)\n                 (not (eq (plist-get (plist-get record :review) :reason) 'parent))))\n       (not (plist-get record :settle))"),
    (SYNC, 'parent-kept-unchecked',
     "      (let ((held (techo-sync--parent-held (techo-sync--parent-rebased record node) value)))",
     "      (let ((held nil))"),
    # M3c8d: keep in a review after a review `parent' kept passes the parent check for the
    # choice made alone: made unconditional, a move made on the server is sent over.
    (SYNC, 'keep-after-a-parent-choice-skips-the-parent-check',
     '               (techo-sync--parent-kept-p record value node))', '               t)'),
    # M3c8d's review: the choice stands in a review of content alone, never in one a restore
    # or an undo opened, whose words say keeping needs the server's parent named first.
    (SYNC, 'keep-after-a-parent-choice-in-a-restored-review',
     "(unless (memq (plist-get (techo-sync-review-of record) :kind) '(restored undone))", '(unless nil'),
    # M3c7: re-pointed; a review `status' is resolved the same way.
    (SYNC, 'parent-taken-over-a-changed-file',
     "               (techo-sync--new-id-problem record read \"resolve it again\")))\n      (let ((held",
     "               nil))\n      (let ((held"),
    # A cancel whose event failed after its write: a retry must judge the file on disk.
    (SYNC, 'retry-of-a-move-judges-the-record',
     "                        ((eq (plist-get (plist-get record :move) :state) 'refused)\n                         (techo-sync--retry-disk-problem record)))))",
     "                        ((eq (plist-get (plist-get record :move) :state) 'refused)\n                         nil))))"),
    # A file whose move is to make agrees but for its parent: no edit of the head's text goes.
    # The review round: keeping the file, the base's own parent counts too (finding F3);
    # taking the server's, its parent alone, so a move since is followed, not undone.
    (SYNC, 'parent-kept-asks-again-at-the-true-base',
     "                                                            (list there\n                                                                  (plist-get base :parent)))\n",
     "                                                            (list there))\n"),
    (SYNC, 'parent-taken-keeps-the-true-base', "                                                 :parents (if theirs (list there)\n",
     "                                                 :parents (if theirs (list there (plist-get base :parent))\n"),
    # Review round 2: a parent Techo took from the server is no move of the person's, so
    # a restore back to the base never finds that request as it was (finding T4).
    (SYNC, 'taken-parent-found-as-it-was',
     "                     ((and (memq 'held-never facts) (not (plist-get attempt :taken))\n",
     "                     ((and (memq 'held-never facts)\n"),
    # No review opens over a move out or stalled: the undo is refused then.
    # M3c7: re-pointed; the words name a Task's command too.
    (SYNC, 'undo-opens-a-review-over-a-move-out',
     "          ((memq (plist-get (plist-get record :move) :state) '(out stalled read look review))\n"
     "           (format \"%s's merge cannot be undone now: its %s %s, then undo\" name\n",
     "          (nil\n"
     "           (format \"%s's merge cannot be undone now: its %s %s, then undo\" name\n"),
    # A move's read holds a request ID never sent: a restore's lookup of it is a true one.
    # M3e4: re-pointed; the request names a lifecycle step's read too.  M3e5: re-pointed, as above.
    (SYNC, 'move-read-request-without-an-id',
     "                         (plist-put :attempt (append (list :value (plist-get record :save)\n"
     "                                                           :rid stand-in\n",
     "                         (plist-put :attempt (append (list :value (plist-get record :save)\n"
     "                                                           :rid nil\n"),
    # M3c6's review: re-pointed; so does a command to send.
    (SYNC, 'agreed-on-a-move-to-make-injected',
     "          (content (cons (techo-sync--with-parent (if status (techo-sync--with-status value node)\n"
     "                                                    value)\n"
     "                                                  (plist-get node :parent))\n"
     "                         nil))",
     "          (nil nil)"),
    # M3b5: a folder in the server's trash above a node.  The walk stops at the direct
    # parent, so a Note two levels down goes unlisted; a Note in the trash itself is listed,
    # or told, as in its folder's; a Note under a trashed folder is treated as trashed, its
    # file moved to its local trash or its save held.
    (SYNC, 'trashed-above-judges-the-parent-only',
     "              (t (setq above (plist-get (plist-get folder :base) :parent))))))",
     "              (t (setq above nil)))))"),
    (SYNC, 'own-trashed-row-replaced-by-the-folder-s',
     "          ((techo-sync--trashed-row-p record)\n           (cons 'trashed",
     "          ((and (not (plist-get facts :trashed-with)) (techo-sync--trashed-row-p record))\n"
     "           (cons 'trashed"),
    (SYNC, 'trashed-itself-told-in-the-folder-s-trash',
     "             for folder = (and (not (techo-sync--trashed-row-p record))",
     "             for folder = (and t"),
    (SYNC, 'folder-trash-moves-the-note',
     "  (let ((away (or (equal (plist-get (plist-get record :base) :state) \"trashed\")\n"
     "                  (plist-get record :purged)))",
     "  (let ((away (or (equal (plist-get (plist-get record :base) :state) \"trashed\")\n"
     "                  (plist-get record :purged)\n"
     "                  (techo-sync-trashed-above record #'techo-sync-record)))"),
    (SYNC, 'folder-trash-holds-the-save',
     "  (techo-sync--queue-why record))\n",
     "  (if (techo-sync-trashed-above record #'techo-sync-record) 'held (techo-sync--queue-why record)))\n"),
    # `untrashed-folder-judged-trashed' is `shown-out-of-the-trash-still-held' since M3e8a: one view.
    # M3c4: Task files.  A Task's hash is its subtree's, never its file's; each record projects its own
    # heading; a replace never sends status or closed, and sends back what it does not know; closed only
    # for a finished Task; a Note's file is never offered as a Task file, nor taken as one; the local trash
    # never moves a Task's file; the feed never writes into a Task; an ID twice, in one file or two, blocks
    # both; a Task's 412 never reaches a merge.
    (SYNC, 'task-hash-is-the-file-s',
     '                         (append node (list :hash (techo-note-node-hash\n                                                   text (plist-get node :start)\n                                                   (plist-get node :end)))))',
     '                         (append node (list :hash (techo-sync--text-hash text))))'),
    (SYNC, 'task-projects-another-heading',
     # M3e7: re-pointed; facts may be refused, an archive file's source gone.
     "                            (techo-sync--heading-of record (plist-get facts :nodes)))))\n"
     "              (if (plist-get found :refused) found\n",
     "                            (list :node (car (plist-get facts :nodes))))))\n"
     "              (if (plist-get found :refused) found\n"),
    (SYNC, 'task-replace-sends-status-and-closed', "(memq (car member) '(status closed deadline scheduled)))",
     "(memq (car member) '(deadline scheduled)))"),
    (SYNC, 'task-props-rebuilt-from-known-members',
     "(memq (car member) '(status closed deadline scheduled)))\n                                base-props)",
     "(memq (car member) '(status closed deadline scheduled)))\n                                nil)"),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'task-closed-sent-while-todo',
     '         (finished (and (equal (plist-get value :kind) "task")\n                        (member (alist-get \'status props) \'("DONE" "WONTDO"))))',
     '         (finished t)'),
    (SYNC, 'note-offered-as-a-task-file', '                          (not (techo-sync--enrolled-here-p))\n', ''),
    (SYNC, 'note-enrolled-as-a-task-file',
     "          ((techo-sync--enrolled-p truename)\n           (user-error \"Techo: %s is enrolled already, as a Note's file",
     "          (nil\n           (user-error \"Techo: %s is enrolled already, as a Note's file"),
    (SYNC, 'local-trash-moves-a-task-s-file', "          ((techo-sync--heading-p record) nil)\n", ''),
    (SYNC, 'task-twice-in-a-file-sent', "     ((or (plist-get node :twice)\n", "     ((or nil\n"),
    (SYNC, 'task-copy-in-another-file-taken',
     "           (techo-sync--own-file-holds-p record))\n      ;; Decision J9, across files",
     "           nil)\n      ;; Decision J9, across files"),
    # M3c4's review: forget in a Task file never un-enrols it while it holds Tasks; a Task gone from its
    # file sends nothing; an ID edited in place is no new Task; a context change alone sends no Task.
    (SYNC, 'task-file-un-enrolled-holding-tasks', '     ((or records headings)\n      (user-error',
     '     (nil\n      (user-error'),
    (SYNC, 'missing-task-s-step-dispatched',
     '       (not (plist-get record :missing)) (not (plist-get record :held-context))',
     '       (not (plist-get record :held-context))'),
    (SYNC, 'edited-id-created-as-a-new-task',
     '         (from (and (null record) value (techo-sync--edited-from id value gone)))',
     '         (from nil)'),
    (SYNC, 'context-change-alone-sent',
     '             (techo-sync--context-changed read record now))',
     '             (techo-sync--saved-heading truename read node record now gone))'),
    # M3c4's second review: a buffer is edited only when it holds the text its offsets were made on.
    (SYNC, 'buffer-edited-without-its-text-check',
     '      (unless (and (equal (buffer-substring-no-properties (point-min) (point-max)) old)\n',
     '      (unless (or t (equal (buffer-substring-no-properties (point-min) (point-max)) old)\n'),
    # M3c5: into a heading.  A Task's subtree is put back only over the bytes it was made from; its intent,
    # its acknowledgment and its recovery judge its subtree, never its file; a keyword showing a status
    # changed here holds every write of the server's; a keyword saved alone is never agreed by an answer
    # for the status sent; a mark that holds a Task holds its write; a deadline both sides changed is
    # reviewed, never merged away; an undo keeps the server's status as the keyword.
    (SYNC, 'task-splice-without-expected',
     '                                           (plist-get injected :text)\n'
     '                                           (plist-get injected :hash))))',
     '                                           (plist-get injected :text)\n'
     '                                           nil)))'),
    (SYNC, 'task-intent-by-the-file-s-hash',
     '                           :after (techo-sync--node-hash record text)\n                           :node node',
     '                           :after (techo-sync--node-hash nil text)\n                           :node node'),
    (SYNC, 'task-acknowledged-by-the-file-s-hash',
     "      ('heading (plist-put (copy-sequence receipt) :hash (techo-sync--node-hash record text))))))",
     "      ('heading receipt))))"),
    (SYNC, 'task-recovered-by-the-file-s-hash',
     '         (read (and (file-exists-p file) (techo-sync--node-read record)))\n         (hash',
     '         (read (and (file-exists-p file) (techo-sync--node-read nil file)))\n         (hash'),
    # M3c7: re-pointed; a third status no longer holds the write: it opens the review `status'.
    (SYNC, 'server-keyword-over-a-held-status',
     '         (third (and (not took) (techo-sync--status-third-p record value node)))',
     '         (third nil)'),
    (SYNC, 'keyword-saved-alone-agreed',
     '                     (plist-put record :save (techo-sync--with-status (plist-get record :save)\n'
     '                                                                      value))',
     '                     record'),
    (SYNC, 'task-written-though-held-for-its-context',
     "        ((plist-get record :held-context)\n         \"the Task reads otherwise",
     "        (nil\n         \"the Task reads otherwise"),
    (SYNC, 'deadline-conflict-merged-away', "       ((null deadline) '(:fact merge-conflict :reason deadline))\n", ''),
    (SYNC, 'undo-writes-the-old-keyword', '         (local (if (equal (plist-get local :kind) "task")', '         (local (if nil'),
    # M3c5's review: a Task's file's context, outside its subtree, changed outside Emacs: nothing is
    # written into the Task, merged, sent or agreed from a read under it; a save showing exactly what
    # the server holds agrees, and only that; a status both sides set holds no write, and lets no
    # edit be written over; a save's own closed drops no merge's undo.
    (SYNC, 'task-written-under-another-context',
     '          ((techo-sync--context-held-words record (plist-get (funcall disk) :text)))\n', ''),
    (SYNC, 'task-sent-under-another-context',
     '          ((techo-sync--context-held-words record text)\n           (format "%s cannot be resolved: %s" name',
     '          ((and nil (techo-sync--context-held-words record text))\n           (format "%s cannot be resolved: %s" name'),
    (SYNC, 'task-agreed-under-another-context',
     '     ((and hash (techo-sync--context-held-words record (plist-get read :text))\n',
     '     ((and hash nil (techo-sync--context-held-words record (plist-get read :text))\n'),
    (SYNC, 'task-parent-written-under-another-context',
     '                        ((and text (techo-sync--context-held-words record text)))',
     '                        ((and nil text (techo-sync--context-held-words record text)))'),
    (SYNC, 'task-move-retried-under-another-context',
     '          ((techo-sync--context-held-words record (plist-get read :text))\n           (format "%s cannot be retried',
     '          ((and nil (techo-sync--context-held-words record (plist-get read :text)))\n           (format "%s cannot be retried'),
    (SYNC, 'task-agreed-though-a-sent-field-differs',
     '         (techo-sync--sent-fields-equal-p\n          value (techo-sync--with-status',
     '         (or t\n          value (techo-sync--with-status'),
    # M3c7: re-pointed; no version is judged here: the rebase judges it.
    (SYNC, 'status-both-set-written-over-an-edit',
     '         (techo-sync--sent-fields-equal-p value (techo-sync--with-status agreed value)))))',
     '         t)))'),
    # M3c5's second review: a pending write's own bytes are no save of the person's, nor an edit on top of
    # them under a context the write was not made under; recovery keeps such an edit's intent; a context
    # that moved holds only a Task it reads otherwise.
    (SYNC, 'pending-write-s-own-bytes-taken-as-a-save',
     '            ((and record (techo-sync--own-bytes-pending-p record node))',
     '            ((and nil record (techo-sync--own-bytes-pending-p record node))'),
    (SYNC, 'edit-on-a-pending-write-sent-under-another-context',
     '            ((and record (techo-sync--write-pending-p record)\n',
     '            ((and nil record (techo-sync--write-pending-p record)\n'),
    (SYNC, 'edit-on-a-pending-write-dropped-under-another-context',
     '     ((and hash (techo-sync--context-held-words record (plist-get read :text))\n',
     '     ((and (equal hash (plist-get intent :after))\n'
     '           (techo-sync--context-held-words record (plist-get read :text))\n'),
    (SYNC, 'context-moved-read-as-the-same',
     '         (not (and now was (techo-sync--sent-fields-equal-p now was))))))',
     '         nil)))'),
    # M3c5's third review: a write is judged on the read it is made from, the feed's and the merge's.
    # M3c6's review: re-pointed; the person's status kept by the rebase.
    # M3c7: re-pointed; the third status is judged on that read first.
    (SYNC, 'write-judged-on-another-read',
     '         (injected (and (not problem) (not third) (plist-get read :text)\n'
     '                        (techo-sync--node-inject\n'
     '                         record (plist-get read :text)\n',
     '         (injected (and (not problem) (not third) (plist-get read :text)\n'
     '                        (techo-sync--node-inject\n'
     '                         record (plist-get (setq read (techo-sync--node-read record)) :text)\n'),
    (SYNC, 'merge-judged-on-another-read',
     '         (local (and (not problem) (plist-get read :text)\n',
     '         (local (and (not problem) (plist-get (setq read (techo-sync--node-read record)) :text)\n'),
    (SYNC, 'merge-undo-dropped-for-a-save-s-closed',
     '         (record (if (and merged (not (techo-sync--same-save-p value merged)))',
     '         (record (if (and merged (not (equal value merged)))'),
    # M3c6: Task commands.  A command goes on the revision it was frozen on, with a request ID of its
    # own, a new one for each new command; never to a node in the server's trash; the one that takes
    # the base's status to the latest save's; its answer gives the base no prose; its record is not
    # handed back while an ID is unsettled; a keyword Techo wrote back is never sent; the server's
    # keyword never goes over a status change not yet answered; no step for a keyword of one status.
    (SYNC, 'command-sent-on-a-stale-if-match',
     '                                      (symbol-name (plist-get (plist-get attempt :step) :op))))\n'
     '      `(("If-Match" . ,(concat "\\"" (number-to-string (plist-get attempt :if-match)) "\\""))',
     '                                      (symbol-name (plist-get (plist-get attempt :step) :op))))\n'
     '      `(("If-Match" . ,(concat "\\"" (number-to-string (1- (plist-get attempt :if-match))) "\\""))'),
    # M3e3: re-pointed; a lifecycle step's request ends the same way.
    (SYNC, 'command-sent-without-a-request-id',
     "\\\"\"))\n        (\"Techo-Request-Id\" . ,(plist-get attempt :rid)))\n      nil)\n"
     "     (plist-get attempt :mark))))\n\n(defun techo-sync--op-status",
     "\\\"\")))\n      nil)\n"
     "     (plist-get attempt :mark))))\n\n(defun techo-sync--op-status"),
    (SYNC, 'command-sent-again-under-a-given-up-id',
     "          (let ((frozen (techo-sync--move-take record (plist-get taken :record) 'dispatch\n"
     "                                               (list :rid-new (techo-sync-uuid)))))",
     "          (let ((frozen (techo-sync--move-take record (plist-get taken :record) 'dispatch\n"
     "                                               (list :rid-new (or (plist-get (car (plist-get move :given-up)) :rid)\n"
     "                                                                  (techo-sync-uuid))))))"),
    (SYNC, 'command-op-from-the-base-s-status',
     "                (list (techo-sync--status-op here)))))))",
     "                (list (if (equal (techo-sync--status-out record) \"TODO\") 'done 'reopen)))))))"),
    (SYNC, 'command-answer-s-missing-body-taken',
     "          (setq record (plist-put record :base (plist-put (plist-get record :base) :props\n"
     "                                                          (plist-get landed :props)))))",
     "          (setq record (plist-put record :base (plist-put (plist-put (plist-get record :base) :props\n"
     "                                                                     (plist-get landed :props))\n"
     "                                                          :body nil))))"),
    (SYNC, 'command-handed-back-with-an-id-unsettled',
     "    (if (and move (eq (plist-get move :state) 'idle) (null (techo-queue-note-move record)))",
     "    (if (and move (eq (plist-get move :state) 'idle))"),
    (SYNC, 'cancelled-keyword-sent-as-a-change', "    (when text\n      (let ((value (plist-get (techo-sync--node-project record text) :value))",
     "    (when (and text (not status))\n      (let ((value (plist-get (techo-sync--node-project record text) :value))"),
    # M3c7: re-pointed; the hold is gone: Decide reviews a third status after a 412 or in a
    # merge, which this drops, the head's status then written over the keyword.
    (SYNC, 'server-keyword-over-an-unanswered-status',
     "       ((null status) '(:fact merge-conflict :reason status))\n", ''),
    (SYNC, 'command-for-a-keyword-of-the-same-status',
     "           (and (not (equal here (techo-sync--status-out record)))",
     "           (and t"),
    # The review round: renamed; with the hold gone the pre-check still refuses the command, so
    # nothing reaches the wire, but the Task stops instead of holding its command, with its words.
    ('techo-queue.el', 'trashed-task-s-command-stopped-not-held',
     "  '(replace move children done wontdo reopen archive unarchive trash)",
     "  '(replace move children archive unarchive trash)"),
    # M3c6's review: the status rebase (operations.md D).  A version that left the status alone is
    # written with the person's keyword kept, by the feed and by a merge; the step stays, and its
    # bytes are agreed only once it lands; a third status is held; no command goes while a newer
    # version is known to wait.
    (SYNC, 'rebase-keyword-replaced-by-the-base-s', "      (techo-sync--with-status version value)",
     "      version"),
    # M3c7: re-pointed; the head written without the keyword kept, V the base's.
    (SYNC, 'rebase-merge-takes-the-head-s-status',
     "      (cond ((member v was) (list k))", "      (cond ((member v was) (list v))"),
    (SYNC, 'rebase-step-dropped-after-a-kept-write',
     "                               (plist-put :save value)\n"
     "                               (techo-sync--marks-kept)\n"
     "                               (plist-put :agreed (if kept",
     "                               (plist-put :save (if kept (techo-sync--with-status value node) value))\n"
     "                               (techo-sync--marks-kept)\n"
     "                               (plist-put :agreed (if kept"),
    (SYNC, 'rebase-third-status-written', "            (t 'third)))))", "            (t nil)))))"),
    # M3c6's second review: re-pointed; the wait is a predicate of its own.  And no command while a
    # write of Techo's is not acknowledged: its base is the one before that write.
    # M3e4: re-pointed; a lifecycle step's due-p holds the same line.
    (SYNC, 'command-sent-while-a-newer-version-waits',
     "is written first (slice M3c6's review).\n       (not (techo-sync--newer-waits-p record))\n",
     "is written first (slice M3c6's review).\n       t\n"),
    # M3c7: a Task command's 412, and the review `status'.  The 412 read at once, the copy read
    # first for a replay past, never the same request again; the head's status taken into the
    # base, so a command the head shows made goes no more; a third status reviewed, its ways out
    # each sending what it says on the head; the status Techo wrote never sent as the person's.
    (SYNC, 'command-copy-not-read',
     "                   (plist-put :state (if copy 'fetching 'checking))",
     "                   (plist-put :state 'checking)"),
    (SYNC, 'command-412-sent-again-with-its-id',
     "         (event (car decoded)))\n    (ignore token)",
     "         (event (if (and (eq (car decoded) 'precondition-failed) (techo-sync--status-step-p record))\n                    'timeout (car decoded))))\n    (ignore token)"),
    (SYNC, 'command-again-though-the-head-shows-it',
     "             (list :base head\n                   :agreed (techo-sync--agreed-on head text (plist-get record :tag-ack)",
     "             (list :base (techo-sync--with-status head (plist-get record :base))\n                   :agreed (techo-sync--agreed-on head text (plist-get record :tag-ack)"),
    (SYNC, 'given-up-command-not-looked-up',
     "         (given (and (not copy)\n", "         (given (and nil (not copy)\n"),
    (SYNC, 'status-kept-asks-again-at-the-base',
     "                                                 :statuses (if theirs (list there)\n"
     "                                                             (list there\n",
     "                                                 :statuses (if theirs (list there)\n"
     "                                                             (list\n"),
    (SYNC, 'status-resolved-unread',
     "                       (plist-put :state 'checking)\n                       (plist-put :sends 0)\n                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)\n                                                 :if-match (plist-get base :revision)\n                                                 :hash hash :mark (plist-get record :base-mark)\n                                                 :was base\n                                                 :statuses",
     "                       (plist-put :state 'idle)\n                       (plist-put :sends 0)\n                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)\n                                                 :if-match (plist-get base :revision)\n                                                 :hash hash :mark (plist-get record :base-mark)\n                                                 :was base\n                                                 :statuses"),
    (SYNC, 'status-taken-without-the-keyword',
     "(techo-sync--status-resolved (plist-get record :id)\n                                                      (if write (plist-get new :text) text)",
     "(techo-sync--status-resolved (plist-get record :id)\n                                                      text"),
    # M3c7's second review: re-pointed; a keep carries the parent a review `parent' took.
    (SYNC, 'taken-status-sent-as-a-command',
     "                                                 :taken (if theirs\n"
     "                                                            (list :status there\n",
     "                                                 :taken (if nil\n"
     "                                                            (list :status there\n"),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'take-theirs-keeps-a-command-to-make',
     '                         (if took (techo-sync--node-value node record)\n',
     '                         (if nil (techo-sync--node-value node record)\n'),
    # M3c7's review: keeping the file in any review rebases the status as Decide does, so a
    # keyword the person did not change takes the server's status, and no command goes; a read's
    # stand-in, held by a restore and found as it was, is never sent; a copy read back agrees
    # no edit the person has not sent.
    (SYNC, 'keep-takes-an-unchanged-keyword-as-the-person-s', "            (t 'take)))))",
     "            (t 'send)))))"),
    (SYNC, 'rebase-unchanged-keyword-reviewed', '            ((or (member k was) (equal k v)) (list v))))))',
     '            ((equal k v) (list v))))))'),
    (SYNC, 'stand-in-sent-when-found-as-it-was', '          ((techo-sync--stand-in-due-p record state)',
     '          ((and nil (techo-sync--stand-in-due-p record state))'),
    (SYNC, 'landed-command-copy-agrees-an-unsent-edit',
     "                              (list :value (techo-sync--with-status\n"
     "                                            (plist-get record :agreed)\n",
     "                              (list :value (techo-sync--with-status\n"
     "                                            (plist-get record :save)\n"),
    (SYNC, 'command-sent-while-a-write-is-unacknowledged',
     "       ;; one before that write (slice M3c6's second review).\n       (not (plist-get record :intent))\n",
     "       ;; one before that write (slice M3c6's second review).\n       t\n"),
    # M3c7's second review: keeping the file in a review `restored' keeps its keyword, the
    # person's, and sends its command; a review `parent' and a review `status' on one Task each
    # keep the other's choice, and the field Techo took, and their resolves carry both on; an
    # undo leaves the merge's status, so keeping the file sends no command.
    (SYNC, 'restored-keep-takes-the-server-s-status', "            (restored 'send)\n", ''),
    (SYNC, 'choice-not-kept-in-the-other-review',
     "            (and (plist-get attempt key) (list key (plist-get attempt key)))\n", ''),
    (SYNC, 'taken-not-kept-in-the-other-review', "                 (list :taken taken)))))",
     "                 nil))))"),
    (SYNC, 'parent-choice-not-carried-by-a-status-resolve',
     "                                                 :parents (plist-get (plist-get record :review)\n"
     "                                                                     :parents)\n",
     "                                                 :parents nil\n"),
    (SYNC, 'status-choice-not-carried-by-a-parent-resolve',
     "                                                 :statuses (plist-get (plist-get record :review)\n"
     "                                                                      :statuses)\n",
     "                                                 :statuses nil\n"),
    (SYNC, 'parent-taken-dropped-by-a-status-keep',
     "                                                                  (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n",
     "                                                                  (plist-get node :revision))\n"
     "                                                          nil)))))\n"),
    (SYNC, 'status-taken-dropped-by-a-parent-keep',
     "                                                            (list there (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n",
     "                                                            (list there (plist-get node :revision))\n"
     "                                                          nil)))))\n"),
    (SYNC, 'undo-puts-the-person-s-keyword-back', '(techo-sync--with-status local merged)', 'local'),
    # The status kept stands against a head gone back to the base's status, so its command goes
    # once on it; the review is not asked again.
    (SYNC, 'status-kept-asks-again-with-the-head-back-at-the-base',
     "                                                             (list there\n"
     "                                                                   (techo-sync--server-status\n"
     "                                                                    record)))\n",
     "                                                             (list there))\n"),
    # Slice M3c8b: promotion in the shell.  The Note's replace waits for the Task's create
    # (D9): the seam drops the wait, or a hand-off from the Note's create does.
    ('techo-queue.el', 'promotion-note-sent-before-the-task-is-made',
     '          :dependency (plist-get record :dependency))))', '          :dependency nil)))'),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'promotion-wait-lost-at-the-hand-off',
     ':review :settle :owed :in-flight :retry-at :promotion :dependency :edges :links :props-ack\n',
     ':review :settle :owed :in-flight :retry-at :promotion :edges :links :props-ack\n'),
    # The intent is committed before any write, the marker before the capture file's.
    (SYNC, 'promotion-intent-committed-after-a-write',
     '      (techo-sync--promotion-commit (plist-get record :id)\n',
     '      (techo-sync--promote-write capture (techo-sync--promote-read capture)\n'
     '                                 (plist-get cut :capture-after))\n'
     '      (techo-sync--promotion-commit (plist-get record :id)\n'),
    (SYNC, 'promotion-capture-written-before-the-marker',
     '      (progn (funcall mark)\n             (techo-sync--promote-write capture read text)\n',
     '      (progn (techo-sync--promote-write capture read text)\n             (funcall mark)\n'),
    # A buffer with unsaved edits, or stale, is never written.
    (SYNC, 'promotion-dirty-buffer-written',
     '    (or (techo-sync--judge-buffers file buffers text (techo-sync--busy-p techo-sync--promoting))',
     '    (or nil'),
    # The reservation: no save of either node is taken while the intent is open.
    (SYNC, 'reserved-note-save-taken', '    (cond ((plist-get known :promotion)\n',
     '    (cond ((and nil (plist-get known :promotion))\n'),
    (SYNC, 'reserved-task-save-taken', '            (if (member (plist-get node :id) reserved)',
     '            (if nil'),
    # One transaction finalises; split, a kill between leaves a Task made and the intent open.
    (SYNC, 'promotion-finalised-in-two-transactions',
     "           (techo-sync--step task-id 'capture (list :value task))\n",
     "           (techo-sync--step task-id 'capture (list :value task)))))\n"
     "      (techo-sync--event\n"
     "       (lambda ()\n"
     "         (let ((now (techo-sync-record id)))\n"),
    # A capture file missing at its read is made, never written over one put there since;
    # one there that is not text is never taken for missing.
    (SYNC, 'capture-created-over-a-file-put-there',
     '      (techo-note-create file text)\n    (let ((buffer (car (techo-note-buffers file))))',
     '      (techo-note-replace-and-write nil file text nil)\n    (let ((buffer (car (techo-note-buffers file))))'),
    (SYNC, 'unreadable-capture-taken-for-missing',
     '        (techo-sync--file-read file))\n    (file-error',
     "        (let ((read (techo-sync--file-read file)))\n"
     "          (if (plist-get read :refused) (list :missing t) read)))\n    (file-error"),
    # No promotion starts while one is open out of the Note.
    (SYNC, 'promotion-started-with-a-promotion-open',
     "     ((plist-get record :promotion) (techo-sync--not-promoted-words 'open-here))",
     "     ((and nil (plist-get record :promotion)) (techo-sync--not-promoted-words 'open-here))"),
    # Durable before published (S3), and never made as something else.
    (SYNC, 'promotion-published-before-its-files-are-synced',
     "     ((not (techo-sync--promotion-synced id file capture)) 'held)",
     "     ((and nil (techo-sync--promotion-synced id file capture)) 'held)"),
    # The reservation: no feed read or write goes into a Note a promotion reserves.
    (SYNC, 'reserved-note-written-by-the-feed', '        ((plist-get record :promotion)\n         (format "a TODO',
     '        ((and nil (plist-get record :promotion))\n         (format "a TODO'),
    # Abandon's way out: a text in neither file is given back, never dropped with the intent;
    # M3c8b's review: re-pointed, and judged byte for byte, never by a heading line, and given
    # back in a buffer too, which outlives the kill ring.
    # M3c8b's third review: a file there and not text is never taken for missing; a kept file
    # whose sync fails is the one, never followed by more; where no second name can be made, an
    # exclusive create keeps the text all the same.
    (SYNC, 'abandon-takes-an-unreadable-file-for-missing',
     '      (when unread\n        (user-error "Techo: the promotion was not dropped: %s; it is kept',
     '      (when nil\n        (user-error "Techo: the promotion was not dropped: %s; it is kept'),
    (SYNC, 'kept-file-made-again-after-a-failed-sync',
     '            (techo-note-not-synced (setq unsynced name problem (error-message-string failure)))',
     '            (techo-note-not-synced nil)'),
    (SYNC, 'kept-file-refused-where-no-second-name-can-be',
     "       (write-region text nil file nil 'silent nil 'excl)))))",
     "       (signal 'techo-note-link-refused (list file))))))"),
    # M3c8b's second review: the text in neither file is kept in a new file, before the intent
    # goes, or nothing goes; never given back while a file holds it; a twin is said to be one.
    (SYNC, 'abandon-keeps-no-file',
     '           (kept (and (not unread) (plist-get findings :given-back)\n'
     '                      (techo-sync--keep-promoted record intent))))',
     '           (kept nil))'),
    (SYNC, 'abandon-drops-the-intent-when-its-text-is-not-kept',
     '      (cond\n       (found found)\n       (unsynced',
     '      (cond\n       (t (or found (cons "nowhere" nil)))\n       (unsynced'),
    (SYNC, 'abandon-gives-back-a-task-standing-twice',
     '          :given-back (and (zerop todo) (zerop copies)))))',
     '          :given-back (and (zerop todo) (/= copies 1)))))'),
    (SYNC, 'abandon-takes-a-twin-for-the-promoted-todo', "                      ((plist-get intent :unique) 'todo)",
     "                      (t 'todo)"),
    (SYNC, 'abandon-judges-the-link-by-its-exact-line',
     '          :link (techo-sync--links-to-p note (plist-get intent :task-id))\n          :capture',
     '          :link (> (plist-get found :link) 0)\n          :capture'),
    (NOTE, 'abandon-judges-the-todo-by-its-heading-line',
     '    (list :todo (if note (length (techo-note--promote-candidates note subtree)) 0)',
     '    (list :todo (if (and note (string-search (car (split-string subtree "\\n")) note)) 1 0)'),
    # An abandon that leaves the link leaves the Note waiting for its Task (D9).
    (SYNC, 'abandon-sends-the-link-before-its-task',
     '                            (plist-put :dependency (and (plist-get findings :link)',
     '                            (plist-put :dependency (and nil (plist-get findings :link)'),
    # A Task with no record, its heading unsaved in a Task file: said to go at its save.
    (SYNC, 'unsaved-task-said-never-to-come', "                 (cond ((null headings) 'forgotten)",
     "                 (cond (t 'forgotten)"),
    # R1: the Note's wait follows its link, both ways.
    (SYNC, 'wait-kept-after-the-link-is-gone',
     '    (if (or (null task-id) (techo-sync--links-to-p text task-id))', '    (if t'),
    (SYNC, 'wait-ended-while-the-link-stands',
     '    (if (or (null task-id) (techo-sync--links-to-p text task-id))', '    (if (null task-id)'),
    # R2: a Task a Note waits for is not forgotten; a Note with a promotion open is not either.
    (SYNC, 'task-forgotten-while-a-note-waits',
     '          ((and (equal what "forgotten") (techo-sync--promoted-from id))',
     '          ((and nil (equal what "forgotten") (techo-sync--promoted-from id))'),
    # R2 at every call site: a managed heading with no record, a new ID at an identity review;
    # and a Note's identity forget, and its restore, with a promotion open.
    (SYNC, 'unsynced-task-heading-unmanaged-while-a-note-waits',
     "     (waiting (techo-sync--log 'user \"%s\" (techo-sync-refusal-words 'promoted-forget name waiting)))",
     "     ((and nil waiting) (techo-sync--log 'user \"%s\" (techo-sync-refusal-words 'promoted-forget name waiting)))"),
    (SYNC, 'identity-task-given-a-new-id-while-a-note-waits',
     "     (refusal (techo-sync--log 'user \"%s\" refusal))\n     ((plist-get new :refused)",
     "     ((and nil refusal) (techo-sync--log 'user \"%s\" refusal))\n     ((plist-get new :refused)"),
    (SYNC, 'identity-note-forgotten-with-a-promotion-open',
     "     (refusal (techo-sync--log 'user \"%s\" refusal))\n     ((and held",
     "     ((and nil refusal) (techo-sync--log 'user \"%s\" refusal))\n     ((and held"),
    (SYNC, 'restore-over-an-open-promotion',
     '          ((plist-get record :promotion)\n           (format "a TODO is being promoted out of it; let a poll',
     '          ((and nil (plist-get record :promotion))\n           (format "a TODO is being promoted out of it; let a poll'),
    # A lost lock during a promotion's recovery ends the session, as for the write intents.
    (SYNC, 'promotion-recovery-takes-a-lost-lock-as-a-failure',
     "                      (techo-sync--promotion-step id told)\n"
     "                    (techo-sync-not-open (signal (car problem) (cdr problem)))\n",
     "                      (techo-sync--promotion-step id told)\n"),
    (SYNC, 'note-forgotten-with-a-promotion-open',
     "    (cond ((plist-get record :promotion)\n           (techo-sync-refusal-words 'promotion-open",
     "    (cond ((and nil (plist-get record :promotion))\n           (techo-sync-refusal-words 'promotion-open"),
    (SYNC, 'promotion-made-as-the-task-reads-now',
     '     ((not (equal task (plist-get intent :value)))',
     '     ((and nil (not (equal task (plist-get intent :value))))'),
    # Slice M3c8c: a Task made on another device, appended to the capture file.  Never a
    # second copy of an ID an enrolled file holds, a forget's line among them.
    (SYNC, 'arrival-appended-though-it-stands-here',
     '        (dolist (id (plist-get found :ids))',
     '        (dolist (id nil)'),
    # Never appended again once its write began and it is gone: the person's deletion.
    (NOTE, 'arrival-appended-again-after-the-marker',
     "     ((plist-get intent :started) '(:step drop :reason target-missing))",
     "     (nil '(:step drop :reason target-missing))"),
    # Acknowledged by the Task's subtree, never the file: a sibling's bytes hold no Task.
    (SYNC, 'arrival-acknowledged-by-the-file-s-hash',
     "    (techo-sync--acknowledge id record intent text (techo-sync--arrival-hash text id))\n"
     "    (techo-sync--log 'user",
     "    (techo-sync--acknowledge id record intent text (techo-sync--node-hash nil text))\n"
     "    (techo-sync--log 'user"),
    # What is appended is agreed: the server's own text never goes back as the person's edit.
    (SYNC, 'arrival-sent-back-as-the-person-s-edit',
     "    (techo-sync--acknowledge id record intent text (techo-sync--arrival-hash text id))\n"
     "    (techo-sync--log 'user",
     "    (techo-sync--acknowledge id record intent text (techo-sync--arrival-hash text id))\n"
     "    (techo-sync--put-record id (plist-put (techo-sync-record id) :agreed nil))\n"
     "    (techo-sync--log 'user"),
    # A capture buffer with unsaved edits is never written over.
    (SYNC, 'arrival-appended-into-a-dirty-buffer',
     '  (or (techo-sync--promote-write-problem capture (or (plist-get read :text) ""))\n'
     '      (progn (funcall mark)',
     '  (or nil\n      (progn (funcall mark)'),
    # A Task in the server's trash never arrives, by its item or its read.
    (SYNC, 'arrival-of-a-trashed-task',
     '       (not (equal (plist-get node :state) "trashed"))))',
     '       t))'),
    (SYNC, 'arrival-held-then-trashed-appended',
     "                                     (not (techo-sync--arrival-p node)))\n"
     "                                '(unarrive))",
     "                                     nil)\n"
     "                                '(unarrive))"),
    # M3c8c's review: an enrolled file not read as text may hold a forgotten Task's ID: it
    # holds every arrival, never taken for a file holding none.
    (SYNC, 'arrival-appended-past-an-unreadable-enrolled-file',
     '              ((null text)\n               (list :unreadable',
     '              ((null text)\n               (list :ids nil :was'),
    # M3c8c's review: a failed write takes its marker back only when the file is the text
    # the append was made from; changed, the marker stays, and it is never appended again.
    (SYNC, 'arrival-marker-taken-back-though-the-file-changed',
     '         (let ((same (techo-sync--same-text-p capture read)))',
     '         (let ((same t))'),
    # M3c8c's second review: recovery's append asks whether the ID stands here first;
    # standing here, it never goes, a second copy.
    (SYNC, 'arrival-recovered-though-it-stands-here',
     '     (here (techo-sync--arrival-stands-here id intent here))',
     '     ((and nil here) (techo-sync--arrival-stands-here id intent here))'),
    # A lost lock during the append ends the session: never taken for a failed write.
    (SYNC, 'arrival-append-swallows-a-lost-lock',
     '        (techo-sync-not-open (signal (car problem) (cdr problem)))\n'
     '        (techo-note-not-synced',
     '        (techo-note-not-synced'),
    # M3d2: a body that is not Org, in the shell.  What a replace sends: the base's body and type
    # exactly, never the block's text, which reads a final newline in; an Org file's create text/org.
    (SYNC, 'replace-sends-the-block',
     '        (cons (plist-get base :body) (plist-get base :content-type))',
     '        (cons (plist-get value :body) (plist-get base :content-type))'),
    (SYNC, 'replace-sends-text-org-on-a-base-not-org',
     '        (cons (plist-get base :body) (plist-get base :content-type))',
     '        (cons (plist-get base :body) "text/org")'),
    (SYNC, 'create-sends-the-file-s-org-variant',
     '      (cons (plist-get value :body) "text/org"))))',
     '      (cons (plist-get value :body) (techo-sync--file-type record value)))))'),
    # A save that edits a block, or its type line, is held: never sent, and never agreed, so the
    # feed never writes over it; the hold is judged at a save only, so no step drops it.
    (SYNC, 'feed-writes-over-an-edited-block',
     '         (held (or (techo-sync--body-held record value)\n',
     '         (held (or nil\n'),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'held-node-s-tag-change-sent',
     '          (techo-sync--body-rule-p (techo-sync-precheck-hold record))\n          (techo-sync--contact-rule-p',
     '          nil\n          (techo-sync--contact-rule-p'),
    # A type line taken out of a body that is not Org reads under the agreed type: never Org.
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'type-line-taken-out-sends-the-block',
     '                       (techo-note-typed (plist-get projected :value)\n                                         (plist-get (plist-get record :agreed) :content-type))',
     '                       (plist-get projected :value)'),
    # M3d2's review: a replace answered by a replay rests on the body and type it put on the
    # wire, never its value's block read back; a keep never writes the server's block over a
    # block the person edited; the base's type string goes exactly as the server gave it.
    (SYNC, 'replayed-base-takes-the-value-s-body',
     '                           (plist-put :body (car sent))',
     '                           (plist-put :body (plist-get (plist-get (techo-sync--answer-request\n'
     '                                                                   record context)\n'
     '                                                                  :value)\n'
     '                                                       :body))'),
    (SYNC, 'keep-of-an-edited-block-allowed',
     '                  (techo-sync--body-held record value))\n              held))))',
     '                  nil)\n              held))))'),
    # M3d2's second review: the keep's block write is judged again on the read it is made from,
    # so an edit made since the keep's judgment is never written over.
    (SYNC, 'keep-block-written-on-the-judgment-before',
     '         (held (and blocks (techo-sync--keep-body-held record (plist-get read :text) value)))\n',
     '         (held nil)\n'),
    # M3d2's third review: a file made Org since the keep's judgment holds no block to write.
    (SYNC, 'keep-block-written-over-a-file-made-org',
     '         (blocks (and value (techo-sync--both-blocks-p record value node)))\n',
     '         (blocks value)\n'),
    (SYNC, 'replace-sends-the-base-s-type-bare',
     '        (cons (plist-get base :body) (plist-get base :content-type))',
     '        (cons (plist-get base :body) (downcase (techo-note--bare-type (plist-get base :content-type))))'),
    # A body that is not Org is never merged line by line.
    (SYNC, 'body-not-org-merged', '           (body (if foreign\n', '           (body (if nil\n'),
    # The revert's write is guarded: never over a file changed since its read.
    (SYNC, 'revert-writes-over-a-block-edited-after-its-read',
     '                (techo-sync--node-write record file (car buffers) text read)',
     '                (techo-sync--node-write record file (car buffers) text\n'
     '                                        (list :text (plist-get read :text)))'),
    # The read-only block: put on at a visit, kept after Techo's own writes, which it yields to,
    # and left behind by text copied out.
    (SYNC, 'protection-not-put-on-at-a-visit',
     "               (add-hook 'find-file-hook #'techo-sync--protect-visited)\n", ''),
    # M3d2's review: Org restarted in a buffer kills its copy filter; Org's hook puts it back.
    (SYNC, 'protection-not-put-on-at-an-org-restart',
     "               (add-hook 'org-mode-hook #'techo-sync--protect-visited)\n", ''),
    (SYNC, 'protection-dropped-on-techo-s-own-write',
     '                      (techo-note-replace-and-write buffer file text (plist-get read :attributes)\n'
     '                                                    before)\n'
     '                    (when buffer (techo-sync--protect-quietly buffer)))))',
     '                      (techo-note-replace-and-write buffer file text (plist-get read :attributes)\n'
     '                                                    before)\n'
     '                    nil)))'),
    (NOTE, 'techo-s-write-refused-by-its-own-read-only',
     '      (let ((inhibit-read-only (techo-note--own-inhibit))\n',
     '      (let ((inhibit-read-only inhibit-read-only)\n'),
    (NOTE, 'copied-text-keeps-the-read-only',
     "      (add-function :around (local 'filter-buffer-substring-function)\n"
     "                    #'techo-note--filter-substring)\n",
     "      (ignore 'filter-buffer-substring-function)\n"),
    # Only into an enrolled Task file: a poll asks nothing.
    # M3d8: re-pointed; the code it mutates moved.  M3d8b: re-pointed; a Contact's kind is judged
    # beside it.
    (SYNC, 'arrival-into-a-file-not-a-task-file',
     '         (file (and name (techo-sync--task-file-p name)\n',
     '         (file (and name\n'),
    # M3d3: the three link properties read into the value as sets, never written; a self-link refused.
    (NOTE, 'link-to-the-node-itself-taken',
     "      (when (member id set)\n        (techo-note--refuse 'links-invalid value))",
     "      (when nil\n        (techo-note--refuse 'links-invalid value))"),
    (NOTE, 'link-member-no-node-id-taken',
     "      (unless (and strings (cl-every #'techo-note-v7-p set))",
     '      (unless strings'),
    (NOTE, 'link-member-upper-case-kept', '                                          (downcase member)',
     '                                          member'),
    (NOTE, 'link-set-listing-none-in-the-value', '           when set append (list key set)))',
     '           append (list key set)))'),
    (NOTE, 'link-sets-read-back-from-the-text',
     '    (let* ((want (techo-note--without-links (techo-note-normal value)))',
     '    (let* ((want (techo-note-normal value))'),
    (NOTE, 'techo-mentions-the-person-s', '"TECHO_PARENT" "TECHO_MENTIONS"\n', '"TECHO_PARENT"\n'),
    # A3: a link set alone is no local edit, so no replace is sent for it (M3d4's mutant 6: a change to
    # an edge property sends a replace).
    (SYNC, 'link-set-taken-as-an-edit',
     '              (equal (plist-get save :title) (plist-get agreed :title))\n              (equal (techo-sync--dates save)',
     '              (equal (plist-get save :title) (plist-get agreed :title))\n'
     '              (equal (plist-get save :related) (plist-get agreed :related))\n'
     '              (equal (techo-sync--dates save)'),
    # M3d4: link steps in the shell, each killed by a named spec.
    (SYNC, 'link-sent-before-its-commit',
     '    (techo-sync--edge-put id (plist-put (copy-sequence edge) :sends\n                                        (1+ (or (plist-get edge :sends) 0))))\n    (techo-sync--send (techo-sync-link-request request)',
     '    (techo-sync--send (techo-sync-link-request request)'),
    (SYNC, 'link-sends-if-match', """    `(("Techo-Request-Id" . ,(plist-get request :rid)))""",
     """    `(("If-Match" . "\\"1\\"") ("Techo-Request-Id" . ,(plist-get request :rid)))"""),
    (SYNC, 'link-sent-again-under-a-new-id', "      ('send (techo-sync--edge-send id edge context))",
     "      ('send (techo-sync--edge-send id (plist-put (copy-sequence edge) :out\n"
     "                                                   (list :op (plist-get (plist-get edge :out) :op)\n"
     "                                                         :rid (techo-sync-uuid)))\n"
     "                                    context))"),
    (SYNC, 'link-sent-with-no-mark', '    nil)\n   (plist-get request :mark)))', '    nil)\n   nil))'),
    (SYNC, 'link-held-back-sent-before-its-lookup',
     '          ;; And its link requests out are held back (slice M3d4, rule 5).\n          (techo-sync--links-restore-learned id))',
     '          (ignore id))'),
    (SYNC, 'restored-file-asks-every-link-to-go', '  (if (plist-get intent :restore)\n      (thread-first record',
     '  (if nil\n      (thread-first record'),
    (SYNC, 'link-only-save-holds-the-next-feed-write',
     '              (let ((value (techo-note--without-links value)))', '              (let ((value value))'),
    (SYNC, 'link-asked-of-a-source-not-given',
     '              (cons id (append (mapcar (lambda (edge) (plist-get edge :target)) edges)',
     '              (cons nil (append (mapcar (lambda (edge) (plist-get edge :target)) edges)'),
    (SYNC, 'forget-leaves-the-edges',
     '  (when record (techo-store-drop-record techo-sync--store (plist-get record :id)))',
     '  (when record (techo-store-drop-record techo-sync--store (plist-get record :id))\n'
     '    (when (plist-get record :edges)\n'
     '      (techo-sync--put-record (plist-get record :id)\n'
     '                              (list :id (plist-get record :id) :edges (plist-get record :edges)))))'),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'hand-off-drops-the-edges',
     ':promotion :dependency :edges :links :props-ack\n',
     ':promotion :dependency :links :props-ack\n'),
    # M3d8: re-pointed; the code it mutates moved.
    (SYNC, 'hand-off-drops-the-baseline',
     ':promotion :dependency :edges :links :props-ack\n',
     ':promotion :dependency :edges :props-ack\n'),
    (SYNC, 'held-save-moves-the-baseline',
     '     ((techo-sync-precheck-hold record) record)\n     ;; An older copy lists',
     '     ;; An older copy lists'),
    (SYNC, 'link-intents-lost-at-enrolment',
     '             (techo-sync--step id \'capture (list :value value))\n             ;; Every member of its link sets is new (slice M3d4, A5).\n             (techo-sync--links-saved id value)',
     '             (techo-sync--step id \'capture (list :value value))'),
    (SYNC, 'link-never-stalls',
     '      ((and (or \'send \'look \'read)\n            (guard (>= (or (plist-get edge :sends) 0) techo-queue-attempt-budget)))',
     '      ((and (or \'send \'look \'read)\n            (guard nil))'),
    # M3d4's first review: two ways to get stuck, two link-intent gaps, four unpinned guards.
    (SYNC, 'link-refused-sent-again-without-a-retry',
     '                        (techo-queue-no-rule (techo-queue-edge-refused edge (cdr decoded)))',
     '                        (techo-queue-no-rule edge)'),
    (SYNC, 'answer-for-a-forgotten-note-makes-a-record',
     "  (if (null (techo-sync-record id))\n      (techo-sync--log 'step \"%s: an answer to its %s",
     "  (if nil\n      (techo-sync--log 'step \"%s: an answer to its %s"),
    (SYNC, 'link-due-whatever-holds-the-note',
     '    (and edges (techo-sync--may-step-p record)\n         (let* ((id (plist-get record :id))',
     '    (and edges\n         (let* ((id (plist-get record :id))'),
    (SYNC, 'stopped-save-takes-no-link',
     '      ;; Its links with it: they go once it is resumed (slice M3d4).\n      (techo-sync--links-saved id value)\n',
     ''),
    (SYNC, 'heading-capture-takes-no-link',
     "           (techo-sync--step id 'capture (list :value value))\n           ;; Every member of its link sets is new (slice M3d4, A5).\n           (techo-sync--links-saved id value)\n",
     "           (techo-sync--step id 'capture (list :value value))\n"),
    (SYNC, 'kept-review-takes-no-link',
     "                       (techo-sync--links-saved (plist-get record :id) (plist-get resolved :save))\n",
     ''),
    (SYNC, 'taken-review-takes-no-link',
     '         (taken (if (and review (not settled)) (techo-sync--links-taken record value) record)))',
     '         (taken record))'),
    (SYNC, 'parent-review-kept-takes-no-link',
     "                                                            (list there (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n"
     "        ;; The file as it stands is the latest save: its links too (slice\n"
     "        ;; M3d4's first review).\n"
     "        (techo-sync--links-saved id value)\n",
     "                                                            (list there (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n"),
    (SYNC, 'status-review-kept-takes-no-link',
     "                                                                  (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n"
     "        ;; The file as it stands is the latest save: its links too (slice\n"
     "        ;; M3d4's first review).\n"
     "        (techo-sync--links-saved id value)\n",
     "                                                                  (plist-get node :revision))\n"
     "                                                          (plist-get (plist-get record :review)\n"
     "                                                                     :taken))))))\n"),
    (SYNC, 'restore-keeps-unmet-link-wishes',
     '                    (plist-put :links (techo-sync--link-sets value))\n'
     "                    (plist-put :edges (mapcar #'techo-queue-edge-cancel\n"
     '                                              (plist-get record :edges))))',
     '                    (plist-put :links (techo-sync--link-sets value)))'),
    # M3d4's second review: a restore waits for a link that goes by itself.
    (SYNC, 'restore-hold-ignores-the-links', '          ((techo-sync--links-unsettled record)\n',
     '          ((and nil (techo-sync--links-unsettled record))\n'),
    (SYNC, 'held-review-save-takes-no-link',
     '      (techo-sync--put-record id (techo-sync--review-save record value))\n'
     '      (techo-sync--links-saved id value))',
     '      (techo-sync--put-record id (techo-sync--review-save record value)))'),
    (SYNC, 'link-answer-without-its-echo-taken',
     '          ((or (plist-get answer :error) (techo-sync-failure answer)\n               (not (techo-sync--echo-p answer rid)))',
     '          ((or (plist-get answer :error) (techo-sync-failure answer))'),
    # M3d5: edges from the feed, and the replay, each killed by the named spec.
    # a-link-item-keeps-its-edge-whatever-its-source
    (SYNC, 'link-item-skipped',
     '           (techo-store-edge-put techo-sync--store id type target (equal op "link")\n'
     "                                 (alist-get 'seq item)))",
     '           (ignore id type target op))'),
    # a-null-link-reads-the-source-s-links-before-the-cursor
    (SYNC, 'cursor-kept-before-the-links-read',
     "    (if source\n        (techo-sync--send-links-read 'feed source nil nil)",
     "    (if source\n        (progn (techo-store-set-field techo-sync--store :cursor\n"
     "                                      (alist-get 'cursor (plist-get techo-sync--feed :page)))\n"
     "               (techo-sync--send-links-read 'feed source nil nil))"),
    # the-replay-applies-links-and-heads-up-to-its-end-alone, both
    (SYNC, 'replay-ends-one-item-early', "(lambda (item) (<= (alist-get 'seq item) end))",
     "(lambda (item) (< (alist-get 'seq item) end))"),
    (SYNC, 'replay-ends-one-item-late', "(lambda (item) (<= (alist-get 'seq item) end))",
     "(lambda (item) (<= (alist-get 'seq item) (1+ end)))"),
    # an-item-carrying-the-link-s-request-is-its-landing
    (SYNC, 'landing-settles-nothing',
     '                                                                 :rid (and (stringp rid) rid))',
     '                                                                 :rid nil)'),
    # the-replay-applies-links-and-heads-up-to-its-end-alone: a record changed, a step queued
    (SYNC, 'replay-takes-held-edges',
     "        (techo-sync--edges-apply items (plist-get memory :reads)\n"
     "                                 (alist-get 'seq (alist-get 'latest page)))",
     "        (techo-sync--edges-apply items (plist-get memory :reads)\n"
     "                                 (alist-get 'seq (alist-get 'latest page)))\n"
     "        (techo-sync--edges-taken items)"),
    # the-replay-applies-links-and-heads-up-to-its-end-alone: a node read, a file written
    (SYNC, 'replay-applied-as-a-live-page',
     '             (techo-sync--replay-next)))))',
     "             (setq techo-sync--feed (list :wanted t :page json\n"
     "                                          :items (append (alist-get 'items json) nil)))\n"
     '             (techo-sync--links-next)))))'),
    # the-replay-applies-links-and-heads-up-to-its-end-alone: its position never kept
    (SYNC, 'replay-position-not-kept',
     "(list :after (alist-get 'cursor page) :end end :at last)", 'replay'),
    # a-peer-s-unlink-drops-a-wish-the-server-held
    (SYNC, 'peer-undo-sent-again',
     '                               (techo-queue-edge-item edge (list :op (intern op)\n'
     '                                                                 :rid (and (stringp rid) rid))\n'
     '                                                      state)',
     '                               (plist-put (copy-sequence edge) :ack state)'),
    # the-replay-ends-where-the-live-cursor-was: the old history's links kept past a start again
    (SYNC, 'start-again-keeps-the-links', '  (techo-store-clear-edges techo-sync--store)\n', ''),
    # an-item-met-while-a-link-is-out-reads-the-links-first: nothing ever goes for it again
    (SYNC, 'read-due-never-read', "          ((techo-queue-edge-read-due-p edge context) 'read)\n", ''),
    # M3d5's review.  a-404-without-techo-s-not-found-is-no-node-gone: a proxy's 404 drops a live node
    (SYNC, 'links-read-404-taken-as-gone',
     "          ((and (eql status 404) (equal (alist-get 'code json) \"not_found\"))\n"
     "           (techo-sync--links-read for source 'gone))",
     "          ((eql status 404)\n           (techo-sync--links-read for source 'gone))"),
    # the-replay-reads-a-null-link-s-links-before-it-keeps-its-place
    (SYNC, 'replay-reads-no-links',
     "    (if source\n        (techo-sync--send-links-read 'replay source nil nil)",
     "    (if nil\n        (techo-sync--send-links-read 'replay source nil nil)"),
    # an-edge-s-read-from-a-replaced-database-settles-nothing: a late read sets `:ack'
    (SYNC, 'edge-read-from-a-replaced-database-taken',
     "edge listed (list :mark-facts (techo-sync--note-mark-facts sync answer nil))",
     "edge listed (list :mark-facts nil)"),
    # M3d7: a Contact heading in the core, its props the JSON its block holds, all of them.
    (NOTE, 'contact-unknown-member-dropped', '          (t props))))',
     '          (t (cl-remove-if-not (lambda (m) (assq (car m) techo-note--contact-members)) props)))))'),
    (NOTE, 'contact-block-rewritten-when-only-member-order-differs',
     '  (cond ((or (eq props :keep) (and (not (eq now :keep)) (techo-note--json-equal props now)))',
     '  (cond ((or (eq props :keep) (equal props now))'),
    (NOTE, 'contact-read-back-in-member-order',
     '                               (and (not (eq got :keep)) (techo-note--json-equal field got))',
     '                               (equal field got)'),
    (NOTE, 'contact-child-drawer-read-as-the-block',
     '                (block (and own contact (eql (org-element-property :begin headline) 1))))',
     '                (block (and own contact)))'),
    (NOTE, 'contact-later-drawer-read-as-the-block',
     "                                   ('drawer (member (name element) drawers))",
     "                                   ('drawer (or (member (name element) drawers)\n"
     "                                                (and contact (equal (name element) \"TECHO_CONTACT\")\n"
     "                                                     (progn (mark element 'contact) nil))))"),
    (NOTE, 'contact-block-dropped-at-a-body-edit',
     "(memq (car element) '(title contact)))", "(memq (car element) '(title)))"),
    (NOTE, 'contact-duplicate-member-taken', '          ((techo-note--json-duplicate-p props)',
     '          ((ignore props)'),
    (NOTE, 'contact-number-form-taken', '          ((not (techo-note--json-numbers-exact-p json))',
     '          ((ignore json)'),
    (NOTE, 'contact-problems-not-refused',
     "          (problems (list :refused 'contact-invalid :detail problems)))))",
     "          (nil (list :refused 'contact-invalid :detail problems)))))"),
    (NOTE, 'contact-agreed-member-checked-in-member-order',
     '                (and agreed (techo-note--json-equal value (cdr agreed))))',
     '                (and agreed (equal value (cdr agreed))))'),
    # M4b1: re-pointed; a managed heading completed with its TECHO_ID gets no block.
    (NOTE, 'contact-enrolled-without-a-block',
     '(new (if (and (equal kind "contact") (not managed) (not (eq pair \'back)))\n', '(new (if (and (equal kind "contact") nil)\n'),
    # M3d8: Contact files in the shell.  M3d7's seven guard mutants went with the guard.
    (SYNC, 'contact-props-rebuilt-from-the-members-known',
     '      (or props (make-hash-table)))))\n\n(defun techo-sync--replace-props',
     '      (or (cl-remove-if-not (lambda (m) (assq (car m) techo-note--contact-members)) props)\n'
     '          (make-hash-table)))))\n\n(defun techo-sync--replace-props'),
    (SYNC, 'contact-props-left-out-though-the-block-changed',
     '    (unless (techo-sync--props-at-base-p props base-props ack)\n      (or props',
     '    (unless t\n      (or props'),
    (SYNC, 'contact-props-sent-though-unchanged',
     '    (unless (techo-sync--props-at-base-p props base-props ack)\n      (or props',
     '    (unless nil\n      (or props'),
    (SYNC, 'contact-feed-write-rewrites-the-block-for-the-server-s-form',
     '  (if (and (consp ack) (techo-note--json-equal props (cdr ack))) (car ack) props))',
     '  (if (ignore ack) (car ack) props))'),
    (SYNC, 'contact-server-s-rewrite-taken-as-an-edit',
     '      (and (consp ack) (techo-note--json-equal props (car ack))\n',
     '      (and nil (consp ack) (techo-note--json-equal props (car ack))\n'),
    (SYNC, 'contact-props-acknowledgment-never-kept',
     '                   (when (or ack (plist-get old :props-ack)) (put :props-ack ack))))))))',
     '                   (ignore ack)))))))'),
    (SYNC, 'contact-check-base-without-props',
     '               :props (and (techo-sync--contact-p agreed) (plist-get agreed :props))))))',
     '               :props nil))))'),
    (SYNC, 'contact-server-value-emacs-cannot-write-back-written',
     "          (held (list :refused 'props-inexact :detail held))",
     "          ((ignore held) (list :refused 'props-inexact :detail held))"),
    (SYNC, 'contact-props-missing-from-the-server-taken-as-none',
     '    (cond ((null member) :missing)', '    (cond ((null member) nil)'),
    (SYNC, 'contact-props-null-from-the-server-taken-as-none',
     '          ((eq (cdr member) :null) :null)', '          ((eq (cdr member) :null) nil)'),
    (SYNC, 'contact-props-not-an-object-from-the-server-taken',
     '          ((not (listp (cdr member))) :not-an-object)', '          ((not (listp (cdr member))) nil)'),
    (SYNC, 'contact-head-the-file-cannot-hold-merged',
     "       ((and contact (plist-get head :props-held)) '(:fact merge-conflict :reason props-held))",
     "       ((and nil contact (plist-get head :props-held)) '(:fact merge-conflict :reason props-held))"),
    (SYNC, 'contact-block-change-sends-nothing',
     '                                 (techo-sync--same-props-p value old))',
     '                                 t)'),
    (SYNC, 'contact-block-change-not-pending',
     '              (techo-sync--same-props-p save agreed)\n', ''),
    # The first review's round: a block taken out reads the props the record holds last.
    (SYNC, 'contact-block-taken-out-clears-the-server-s-props',
     '                 (plist-get (seq-find #\'techo-sync--contact-p\n',
     '                 (plist-get (seq-find #\'ignore\n'),
    # The second review's round: each fallback pinned by its own mutant; a refused request's
    # props are never read back.
    (SYNC, 'contact-block-taken-out-reads-no-base',
     '(list (plist-get record :agreed) (plist-get record :base)\n'
     '                                            (plist-get record :frozen)))',
     '(list (plist-get record :agreed)\n'
     '                                            (plist-get record :frozen)))'),
    (SYNC, 'contact-block-taken-out-reads-no-frozen-create',
     '(list (plist-get record :agreed) (plist-get record :base)\n'
     '                                            (plist-get record :frozen)))',
     '(list (plist-get record :agreed) (plist-get record :base)))'),
    (SYNC, 'contact-refused-request-s-props-read-back',
     '(list (plist-get record :agreed) (plist-get record :base)\n'
     '                                            (plist-get record :frozen)))',
     '(list (plist-get record :agreed) (plist-get record :base)\n'
     '                                            (plist-get record :frozen)\n'
     '                                            (plist-get (plist-get record :refused) :value)))'),
    (SYNC, 'contact-refused-create-s-save-kept-silent',
     "    (when (and (eq (plist-get record :machine) 'create) (eq (plist-get record :state) 'refused)\n",
     "    (when (and nil (eq (plist-get record :machine) 'create) (eq (plist-get record :state) 'refused)\n"),
    (SYNC, 'contact-held-base-merged-as-readable',
     '           (base-held (and contact (plist-get base :props-held)))\n',
     '           (base-held nil)\n'),
    (SYNC, 'contact-props-held-review-released-by-a-version-not-past-it',
     '         (natnump (plist-get node :revision))\n'
     '         (> (plist-get node :revision) (or (plist-get (plist-get review :node) :revision) 0)))))',
     '         t)))'),
    (SYNC, 'contact-props-held-review-not-ended-at-a-settle-read',
     '  (let* ((_released (techo-sync--props-held-release id node))\n',
     '  (let* ((_released nil)\n'),
    (SYNC, 'contact-merge-takes-the-server-s-props-it-left',
     '  (cond ((techo-note--json-equal remote base) (list local))',
     '  (cond ((techo-note--json-equal remote base) (list remote))'),
    (SYNC, 'contact-sent-form-at-base-whatever-the-base',
     '      (and (consp ack) (techo-note--json-equal props (car ack))\n'
     '           (techo-note--json-equal (cdr ack) base-props))))',
     '      (and (consp ack) (techo-note--json-equal props (car ack)))))'),
    (SYNC, 'contact-feed-write-keeps-the-sent-form-whatever-the-server-holds',
     '  (if (and (consp ack) (techo-note--json-equal props (cdr ack))) (car ack) props))',
     '  (if (consp ack) (car ack) props))'),
    (SYNC, 'contact-copy-read-back-props-taken-unjudged',
     '         (held (and (equal kind "contact") (techo-sync--props-problem json)))\n',
     '         (held nil)\n'),
    (SYNC, 'contact-acknowledgment-made-from-props-it-cannot-read',
     '  (if (and (techo-sync--contact-p sent) (consp node) (not (plist-get node :props-held)))',
     '  (if (and (techo-sync--contact-p sent) (consp node))'),
    (SYNC, 'contact-props-held-review-never-decided-again',
     "    (and (eq (plist-get review :kind) 'props-held) (consp node)\n",
     "    (and nil (eq (plist-get review :kind) 'props-held) (consp node)\n"),
    (SYNC, 'contact-file-takes-a-promoted-task',
     '     ((techo-sync--contact-file-p capture)\n', '     ((ignore capture)\n'),
    (SYNC, 'contact-file-takes-a-task-made-elsewhere',
     '(not (techo-sync--contact-file-p name))', 't'),
    (SYNC, 'contact-in-a-task-file-made',
     '     ((and (not (techo-sync--archive-only-p truename))\n           (techo-sync--misplaced-words truename (plist-get node :kind)))\n',
     '     ((ignore truename node)\n'),
    # M3d8b: Contacts made elsewhere arrive in the contacts file.  Shared with a Task's arrival, so
    # held by M3c8c's mutants: never appended though its ID stands here
    # (arrival-appended-though-it-stands-here, arrival-recovered-though-it-stands-here), nor again
    # after the marker (arrival-appended-again-after-the-marker), the acknowledgment agreeing the
    # bytes written (arrival-acknowledged-by-the-file-s-hash, arrival-sent-back-as-the-person-s-edit);
    # a Task never into the contacts file (contact-file-takes-a-task-made-elsewhere, M3d8's).
    (SYNC, 'contact-arrival-into-a-task-file',
     '(if contact (techo-sync--contact-file-p name)', '(if contact t'),
    (SYNC, 'contact-arrival-into-the-capture-file',
     '(capture (and (not here) (not unreadable) (techo-sync--arrival-capture nil kind)))',
     '(capture (and (not here) (not unreadable) (techo-sync--arrival-capture nil "task")))'),
    (SYNC, 'contact-arrival-writes-props-it-cannot-hold',
     "    (if held\n        (list :refused 'props-inexact :detail held)",
     "    (if nil\n        (list :refused 'props-inexact :detail held)"),
    # M3d8b's review: each kind bounded on its own, so Contacts waiting never push a Task out;
    # and a read showing another node's ID is no arrival of the item's.
    (SYNC, 'arrivals-bound-counted-over-both-kinds',
     '          ((< (techo-sync--arrivals-of-kind kind) techo-sync--arrivals-bound)',
     '          ((< (length arrivals) techo-sync--arrivals-bound)'),
    (SYNC, 'arrival-read-of-another-node-appended',
     '         ((not (and (equal (plist-get node :id) id) (techo-sync--arrival-p node)',
     '         ((not (and t (techo-sync--arrival-p node)'),
    (SYNC, 'arrival-record-without-props',
     ':node node :mark mark :started nil', ':node (plist-put (copy-sequence node) :props nil) :mark mark :started nil'),
    # M3e1: re-key and keep-local, pure.  Offered only where Techo said the node is gone for good
    # (D4): never on a 404 that may not be final, nor on Dead by a read's 404; only while
    # something is unsent, as incoming.md has it; never again once re-keyed.
    (SYNC, 'rekey-offered-on-gone',
     '        ((not (or (plist-get record :purged)\n',
     '        ((not (or (plist-get record :purged) (plist-get record :gone)\n'),
    (SYNC, 'rekey-offered-on-dead-by-a-read',
     "(and (eq (plist-get record :state) 'dead) (plist-get record :write-not-found))",
     "(eq (plist-get record :state) 'dead)"),
    (SYNC, 'rekey-offered-on-a-clean-purged-node',
     '        ((not (techo-sync--unsent-p record)) nil)\n', '        ((ignore record) nil)\n'),
    (SYNC, 'rekey-offered-once-rekeyed',
     '  (cond ((or (null record) (plist-get record :rekeyed)) nil)\n', '  (cond ((null record) nil)\n'),
    # A TECHO_ID is taken for the pair the re-key index names, and no other (D1).
    (NOTE, 'rekey-techo-id-under-another-org-id',
     '(equal (cdr (assoc org-id index)) techo-id)))', '(rassoc techo-id index)))'),
    (NOTE, 'rekey-techo-id-other-than-the-pair-s',
     '(equal (cdr (assoc org-id index)) techo-id)))', '(assoc org-id index)))'),
    # The write adds one line, and changes no other byte: the projection reads a last line
    # given a newline as it was, so only the bytes show it.
    (NOTE, 'rekey-write-ends-the-text-in-a-newline',
     '(written (concat (substring text 0 at) line (substring text at)))',
     '(written (techo-note--normal-body (concat (substring text 0 at) line (substring text at))))'),
    # The write is read back: O's link to N would make N link to itself.
    (NOTE, 'rekey-write-unread-back',
     '        (if (and now (equal (plist-get now :id) new)\n',
     '        (if (or t now (equal (plist-get now :id) new)\n'),
    # N is never O.  The read-back would refuse it too, as no index pair is an ID with itself:
    # this guard is what says why.
    (NOTE, 'rekey-written-to-its-own-id',
     '(unless (and id (equal id old) (not (equal new old)))', '(unless (and id (equal id old))'),
    # The shape is the intent's, never guessed from the text; an intent with none stops.
    (NOTE, 'rekey-shape-guessed-from-the-text',
     "(let* ((subtree-p (eq shape 'heading))", '(let* ((subtree-p (techo-note--heading-level text))'),
    (NOTE, 'rekey-recovery-without-a-shape',
     "    (cond ((not (memq shape '(file heading))) (funcall stop 'shape-unknown shape))\n",
     "    (cond ((ignore shape) (funcall stop 'shape-unknown shape))\n"),
    # Recovery by what the drawer shows: N acknowledged, never written again; another N never
    # taken for it; O's ID under two headings, neither written.
    (NOTE, 'rekey-recovery-not-acknowledged',
     '(equal (techo-note--drawer-get drawer "TECHO_ID") new))', 'nil)'),
    (NOTE, 'rekey-recovery-takes-another-id',
     '(equal (techo-note--drawer-get drawer "TECHO_ID") new))', '(techo-note--drawer-get drawer "TECHO_ID"))'),
    (NOTE, 'rekey-recovery-takes-one-of-two',
     "          ((cdr nodes) (funcall stop 'id-twice old))\n", "          ((ignore nodes) (funcall stop 'id-twice old))\n"),
    # M4b1: an Org ID kept beside the node's.  A TECHO_ID there is never written over, a v7 ID is
    # the node's own, what enrolment gives reads as the node, and what the store knows judges a pair.
    (NOTE, 'pair-second-techo-id-over-one-there',
     """(cond ((not (member techo-id '(nil ""))) (cons drawer techo-id))""",
     '(cond ((ignore techo-id) (cons drawer techo-id))'),
    (NOTE, 'pair-v7-id-given-a-second-id',
     '(own (cons drawer org-id))', '((ignore own) (cons drawer org-id))'),
    (NOTE, 'pair-enrolment-unread-back',
     "  (cond ((plist-get read :refused) (throw 'techo-note-refused read))\n", '  (cond (read)\n'),
    # The person's own drawer, where Org does not read it, is not left in the body under a new one.
    (NOTE, 'pair-late-drawer-left-in-the-body',
     "line t)\n               (techo-note--refuse 'drawer-invalid 'drawer-not-first))", 'line t)\n               (setq going nil))'),
    # M4b2: enrolment in the shell.  One node for one Org ID, N the file's, and a pair not the
    # node's sends nothing.
    (NOTE, 'pair-drawer-inside-another-left',
     "    (techo-note--refuse 'drawer-invalid 'drawer-not-first)))", '    nil))'),
    (SYNC, 'pair-new-node-though-a-record-has-the-org-id',
     "           when (and (equal (techo-sync--own-org-id record) org-id)", '           when (and nil (equal (techo-sync--own-org-id record) org-id)'),
    (SYNC, 'pair-second-file-takes-the-node',
     "      (setq place (techo-sync--org-id-place owner text truename))\n", ''),
    (SYNC, 'pair-record-s-id-not-the-file-s',
     '           (let ((id (plist-get value :id)))\n             (techo-sync--put-record\n              id\n              ;; A first save',
     '           (let ((id (techo-sync-uuid)))\n             (techo-sync--put-record\n              id\n              ;; A first save'),
    (SYNC, 'pair-lost-at-the-hand-off', ':rekey-of :rekeyed :org-id :kept-local\n', ':rekey-of :rekeyed :kept-local\n'),
    (SYNC, 'pair-changed-in-a-file-sent', "          ((and known (plist-get judged :why))\n", '          ((and nil known)\n'),
    (SYNC, 'pair-changed-in-a-heading-sent',
     '                 judged (techo-sync--pair-judged ids))\n           (plist-get judged :why))',
     '                 judged (techo-sync--pair-judged ids))\n           nil)'),
    (SYNC, 'pair-taken-where-the-org-id-is-a-node',
     "          ((and paired origin (not (equal (plist-get origin :rekeyed) paired))) 'node))))", '          (nil origin))))'),
    # The review: a copy takes no node while the original, a line of its pair lost, is in its own file;
    # an archived pair is read under its pair; and a node held for its IDs sends nothing queued.
    (SYNC, 'pair-copy-taken-with-its-original-there',
     '    (and (or (plist-get found :unreadable)\n             (seq-some (lambda (id) (and id',
     '    (and nil (or (plist-get found :unreadable)\n             (seq-some (lambda (id) (and id'),
    # M4b2b: a held original whose directory is away is not gone: a copy's text would go over its.
    (SYNC, 'pair-copy-taken-with-its-original-away',
     '             (and (plist-get record :id-changed)\n                  (not (eq (techo-sync--dir-status',
     '             (and nil (plist-get record :id-changed)\n                  (not (eq (techo-sync--dir-status'),
    (SYNC, 'pair-archived-read-with-no-pair',
     ' own\n                                          (techo-sync--rekey-config record))', ' own)'),
    (SYNC, 'pair-held-and-its-edit-sent', '(plist-put :missing t) (plist-put :id-changed id)',
     '(plist-put :id-changed id)'),
    # M4b4: the ways out of a pair.  It is never re-keyed; its new ID goes in the TECHO_ID line; a
    # heading beside its copy is attached to no node; and no forget leaves its text saying no node.
    (SYNC, 'pair-re-key-offered', "(and (not (techo-sync--own-org-id record)) (not",
     "(and (not (plist-get record :rekey-of)) (not"),
    (NOTE, 'pair-new-id-in-the-id-line',
     """  (if (member (cdr (assoc "TECHO_ID" keys)) '(nil "")) "ID" "TECHO_ID"))""",
     '  (progn (ignore keys) "ID"))'),
    (SYNC, 'pair-copy-attached-as-the-original',
     '((and (plist-get ids :techo-id) (techo-sync--org-id-twice-p',
     '((and nil (plist-get ids :techo-id) (techo-sync--org-id-twice-p'),
    (SYNC, 'pair-forgotten-with-its-techo-id-lost',
     """          ((equal what "forgotten") (techo-sync--forget-pair-problem record)))))""",
     """          ((equal what "forgotten") (ignore record)))))"""),
    (SYNC, 'pair-forgotten-lost-on-disk',
     "(texts (append (and (plist-get read :text) (list (plist-get read :text)))",
     "(texts (append nil"),
    (SYNC, 'pair-forgotten-lost-in-the-buffer',
     "                          (techo-sync--buffer-texts file)))\n           (away",
     "                          nil))\n           (away"),
    # The review: N on a line that is not the node's own drawer's names no text of it.
    (SYNC, 'pair-node-id-on-any-line-counts', "(cond ((or (techo-sync--pair-in-p record entries) (",
     "(cond ((or (< 0 (techo-note-id-count text id)) (techo-sync--pair-in-p record entries) ("),
    (SYNC, 'pair-forgotten-held-and-away',
     "           (away (and (plist-get read :missing)\n", "           (away (and nil (plist-get read :missing)\n"),
    (SYNC, 'pair-forgotten-its-text-in-another-file',
     "(let ((other (techo-sync--pair-lost-elsewhere record)))", "(let ((other nil))"),
    (SYNC, 'pair-forgotten-its-text-in-another-file-s-buffer',
     "(append (and saved (list saved)) (techo-sync--buffer-texts file))", "(and saved (list saved))"),
    (SYNC, 'pair-forgotten-a-blank-buffer-taken-as-named',
     "(named (lambda (text) (or (techo-sync--pair-given-new record text)",
     "(named (lambda (text) (or (string-blank-p text) (techo-sync--pair-given-new record text)"),
    # M4b5: a promotion.  An Org ID a node here has makes no second one, and recovery reads the Note
    # under its pair.
    (SYNC, 'pair-promoted-though-a-node-has-the-org-id',
     "    (and (plist-get judged :why)\n         (or (plist-get judged :owner)",
     "    (and nil (plist-get judged :why)\n         (or (plist-get judged :owner)"),
    (SYNC, 'pair-promotion-recovered-with-no-pair',
     "                                                  (techo-sync--rekey-config record)\n"
     "                                                  (techo-sync--file-rekey-config capture))))\n",
     "                                                  nil\n"
     "                                                  (techo-sync--file-rekey-config capture))))\n"),
    # The review: recovery writes neither file for an Org ID that became another node's; and the
    # TODO's own version 7 ID stands once in the Note.
    (SYNC, 'pair-promotion-written-though-its-org-id-was-taken',
     "         (owner\n          (techo-sync--promotion-held\n",
     "         ((and owner (plist-get intent :started))\n          (techo-sync--promotion-held\n"),
    (NOTE, 'promote-own-id-twice-in-the-note-taken',
     "(delq nil (list (plist-get enrolled :org-id) id))", "(delq nil (list (plist-get enrolled :org-id)))"),
    # One span put in as enrolment did until M4b2: a drawer that gains lines in two places is broken.
    (SYNC, 'enrol-inserts-one-span', '    (unless (equal new text) (techo-sync--change-buffer text new))\n',
     '    (unless (equal new text)\n      (let ((at (or (cl-mismatch text new) (length text))))\n'
     '        (save-excursion\n          (goto-char (1+ at))\n'
     '          (insert (substring new at (+ at (- (length new) (length text))))))))\n'),
    (NOTE, 'pair-unknown-taken-under-an-index',
     '(cond ((plist-member config :index) (plist-get config :index))',
     '(cond ((and (not (plist-get config :any-pair)) (plist-get config :index)))'),
    # N is made from the latest save: a Task's status its keyword's, as a Task made here, never
    # the base's as the model's re-key takes it.
    (SYNC, 'rekey-task-status-from-the-base',
     '    (and save (plist-put (copy-sequence save) :id new))))',
     '    (and save (plist-put (plist-put (copy-sequence save) :id new)\n'
     '                         :props (plist-get (plist-get record :base) :props)))))'),
    # M3e2: re-key and keep-local in the shell.  The event's order: the intent with O's mark,
    # then the write, then N's create in the commit that acknowledges it.  N's create made
    # before the write is acknowledged could land beside a file of ID O; O's intent dropped at
    # the choice leaves that file with no record, and its next save a create of O, a 412.
    (SYNC, 'rekey-create-before-the-acknowledgment',
     '  (let ((receipt (techo-sync--rekey-written id record text read)))\n'
     '    (when receipt (techo-sync--rekey-acknowledge id text (plist-get receipt :hash)))))',
     '  (progn (techo-sync--rekey-acknowledge\n'
     '          id text (techo-sync--node-hash (techo-sync--rekey-probe record) text))\n'
     '         (techo-sync--rekey-written id record text read)))'),
    (SYNC, 'rekey-old-retired-before-the-write',
     '                                        (plist-put :intent intent))))',
     '                                        (plist-put :intent nil))))'),
    # N is made from the written file: never O's base, nor its latest save, which an edit made
    # after a kill outruns.
    (SYNC, 'rekey-new-node-from-the-base',
     '            (value (plist-get projected :value)))',
     '            (value (plist-put (copy-sequence (plist-get old :agreed)) :id new)))'),
    (SYNC, 'rekey-new-node-from-the-latest-save',
     '            (value (plist-get projected :value)))',
     '            (value (techo-sync-rekey-value old new)))'),
    # O keeps its request IDs at the choice, with its tombstone, as decided; nothing reads them
    # yet, for a node chosen takes no settle read, item or answer (M3e2's fix round).
    (SYNC, 'rekey-old-request-ids-dropped',
     '                (plist-put :retry-at nil)))',
     '                (plist-put :retry-at nil)\n                (plist-put :attempt nil)\n'
     '                (plist-put :given-up nil)))'),
    # Nothing is sent for a node kept here, nor for one offered the choice and not chosen yet
    # (D4); a save while its re-key is not finished is nobody's.
    (SYNC, 'rekey-kept-save-sent',
     "        ((techo-sync-kept-local-p record) 'kept)\n", ''),
    (SYNC, 'rekey-offered-save-sent',
     "        ((techo-sync-rekey-offer record) 'offered)))", '        ))'),
    (SYNC, 'rekey-save-taken-while-not-finished',
     "          (rekeying (techo-sync--log 'refused \"%s\" (techo-sync--rekeying-words rekeying)))\n", ''),
    # An item for O is never applied: N's file is not O's.
    (SYNC, 'rekey-old-item-applied',
     "          ((plist-get record :rekeyed) '(skip . \"re-keyed\"))\n", ''),
    # Recovery's write is judged as the first write is: no buffer but one that takes it.
    (SYNC, 'rekey-recovery-written-past-a-buffer',
     '  (or (techo-sync--judge-buffers file (techo-note-buffers file) text (techo-sync--busy-p t))\n',
     '  (or nil\n'),
    (SYNC, 'rekey-recovery-written-past-a-block',
     '      (techo-sync--write-blocked file (techo-note-blocked file))))\n\n(defun techo-sync--rekey-stop-words',
     '      nil))\n\n(defun techo-sync--rekey-stop-words'),
    # M3e2's fix round: nothing at all is sent for a node its re-key's choice holds: no retry,
    # no owed request, no resend of one that was out; no forget mid-re-key; a copy of O's
    # drawer never moves O nor makes it again; a feed read's answer changes nothing.
    (SYNC, 'rekey-held-retried',
     "    (cond ((techo-sync--rekey-held record)\n"
     "           (format \"%s cannot be retried: %s\" name (techo-sync--rekey-hold-words record)))\n",
     "    (cond ((ignore record)\n"
     "           (format \"%s cannot be retried: %s\" name (techo-sync--rekey-hold-words record)))\n"),
    (SYNC, 'rekey-held-owed-sent',
     '    (if (techo-sync--owed-held-p record kind)\n        (techo-sync--log \'step "%s: its %s is owed, and not sent: %s"',
     '    (if nil\n        (techo-sync--log \'step "%s: its %s is owed, and not sent: %s"'),
    (SYNC, 'rekey-held-owed-picked',
     '  (and (plist-get record :owed)\n       (not (techo-sync--owed-held-p record (plist-get record :owed)))\n',
     '  (and (plist-get record :owed)\n'),
    # M3e2's second fix round: a node only offered the choice still reads (a restore can bring it
    # back), at a start again and when owed one; its writes stay held; a node chosen reads nothing.
    (SYNC, 'rekey-offered-read-held',
     "    ('offered (and (memq kind '(create put move)) t))))", "    ('offered t)))"),
    # M3e4: re-pointed; a node purged from here is chosen too.
    (SYNC, 'rekey-chosen-read-sent',
     "    ((or 'rekeyed 'kept 'purged) t)\n",
     "    ((or 'rekeyed 'kept 'purged) (and (memq kind '(create put move)) t))\n"),
    (SYNC, 'rekey-offered-not-settled',
     "  (and (eq (plist-get record :machine) 'upload)\n       (not (techo-sync--chosen-p record))\n",
     "  (and (eq (plist-get record :machine) 'upload)\n       (not (techo-sync--rekey-held record))\n"),
    (SYNC, 'rekey-offered-not-caught-up',
     "    (and (not (techo-sync--chosen-p record))\n         (or (and (plist-get record :settle) t)",
     "    (and (not (techo-sync--rekey-held record))\n         (or (and (plist-get record :settle) t)"),
    (SYNC, 'rekey-ended-conflict-refuses',
     '  (let* ((record (techo-sync--conflict-settled record))\n         (id (plist-get record :id))\n',
     '  (let* ((id (plist-get record :id))\n'),
    (SYNC, 'rekey-held-restart-says-send',
     '                             (if (techo-sync--rekey-held record)\n                                 (concat "Save it again to take it',
     '                             (if nil\n                                 (concat "Save it again to take it'),
    (SYNC, 'rekey-forgotten-mid-rekey',
     '      ((techo-sync--rekeying-forget file)\n', '      ((ignore file)\n'),
    # M3e4: re-pointed, the two below; a node purged from here is retired as one re-keyed is.
    (SYNC, 'rekey-copy-moves-the-old-record',
     "          ((techo-sync--retired-p same-id)\n", "          ((ignore same-id)\n"),
    (SYNC, 'rekey-copy-heading-moves-the-old-record',
     "     ((and record (techo-sync--retired-p record))\n", "     ((ignore record)\n"),
    (SYNC, 'rekey-made-across-two-files',
     "        ((plist-get record :conflict)\n         (format \"its ID is in two files, %s the other",
     "        ((ignore record)\n         (format \"its ID is in two files, %s the other"),
    (SYNC, 'rekey-chosen-read-written',
     '         ((techo-sync--chosen-p record)\n          (techo-sync--log \'step "%s, read for the feed',
     '         ((ignore record)\n          (techo-sync--log \'step "%s, read for the feed'),
    (SYNC, 'rekey-promoted-into-a-rekey',
     '     ((techo-sync--rekeying-in capture)\n', '     ((ignore capture)\n'),
    # The first write is judged as a new ID is: the file as last saved, its buffers; and O is
    # its file's record no more from the intent on.
    (SYNC, 'rekey-first-write-unjudged',
     '        (t (techo-sync--new-id-problem record (techo-sync--write-read record) "re-key it again"))))',
     '        (t nil)))'),
    # M3e4: re-pointed; one purged from here is its file's no more either.
    (SYNC, 'rekey-old-record-still-the-file-s',
     '  (and (equal (plist-get record :file) truename) (not (techo-sync--retired-p record))))',
     '  (equal (plist-get record :file) truename))'),
    # A write's echoed 404 alone marks Dead for a re-key: never a read's, which may not be final.
    (SYNC, 'rekey-write-not-found-on-a-read',
     "    (and (memq (plist-get context :kind) '(create put))\n"
     "         (eq (plist-get taken :next) 'dead)\n"
     "         (eql (plist-get answer :status) 404)\n"
     "         (equal (alist-get 'code (techo-sync--json answer)) \"not_found\")\n"
     "         (techo-sync--echo-p answer (plist-get context :rid-sent))\n",
     "    (and (eq (plist-get taken :next) 'dead)\n"
     "         (eql (plist-get answer :status) 404)\n"
     "         (equal (alist-get 'code (techo-sync--json answer)) \"not_found\")\n"),
    # M3e3: a lifecycle step, pure.  Its request goes on the revision it was frozen on, with its own
    # request ID; a purge only from the server's trash; a wish once made asks for nothing more, and
    # goes at its landing; while its step is out, the state that step leaves counts; its landing gives
    # the base its state.
    (SYNC, 'life-request-without-if-match',
     "      `((\"If-Match\" . ,(concat \"\\\"\" (number-to-string (plist-get attempt :if-match)) \"\\\"\"))\n"
     "        (\"Techo-Request-Id\" . ,(plist-get attempt :rid)))\n"
     "      nil)\n"
     "     (plist-get attempt :mark))))\n\n"
     "(defun techo-sync--life-step-words",
     "      `((\"Techo-Request-Id\" . ,(plist-get attempt :rid)))\n"
     "      nil)\n"
     "     (plist-get attempt :mark))))\n\n"
     "(defun techo-sync--life-step-words"),
    (SYNC, 'life-request-without-its-id',
     "        (\"Techo-Request-Id\" . ,(plist-get attempt :rid)))\n"
     "      nil)\n"
     "     (plist-get attempt :mark))))\n\n"
     "(defun techo-sync--life-step-words",
     "        )\n"
     "      nil)\n"
     "     (plist-get attempt :mark))))\n\n"
     "(defun techo-sync--life-step-words"),
    # M3e5: re-pointed, the two below; a folder's purge asks for its phase's step instead.
    (SYNC, 'life-purge-wanted-off-the-trash',
     '             (and (if (eq op \'purge)\n                      (equal state "trashed")\n',
     "             (and (if (eq op 'purge)\n                      t\n"),
    (SYNC, 'life-wish-asked-again-once-made',
     '                    (member (cons state op) techo-queue-life-steps))\n                  (list op)))))))',
     '                    t)\n                  (list op)))))))'),
    (SYNC, 'life-step-out-not-counted',
     "    (if (memq op techo-queue-life-ops)\n        (alist-get op techo-queue-targets)\n"
     "      (plist-get (plist-get record :base) :state))))",
     "    (if nil\n        (alist-get op techo-queue-targets)\n"
     "      (plist-get (plist-get record :base) :state))))"),
    # M3e4: re-pointed; the wish made goes wherever the base shows its target, a landing too.
    # M3e5: re-pointed; a folder purge's phase goes with it.
    (SYNC, 'life-wish-kept-once-made',
     "          ((and life state (techo-sync--life-rests-p record)\n",
     "          ((and nil life state (techo-sync--life-rests-p record)\n"),
    # M3e3's review: the shell's view holds the wish; a trash is a POST; the wish goes only at a
    # landing of its own target; neither request is built for another step, so a lifecycle step
    # never goes as a move to the top level.
    # M3e5: re-pointed; the view names a folder purge's move-children target.
    (SYNC, 'life-wish-not-in-the-shell-s-view',
     "                                     (techo-sync--status-wanted record)\n"
     "                                     (techo-sync--life-wanted record))))",
     "                                     (techo-sync--status-wanted record))))"),
    (SYNC, 'life-trash-sent-as-a-delete',
     "(if (eq op 'purge) \"DELETE\" \"POST\")", "(if (memq op '(purge trash)) \"DELETE\" \"POST\")"),
    # M3e4: re-pointed; the wish goes when the base shows its target, by a landing or otherwise.
    (SYNC, 'life-wish-cleared-at-any-landing',
     "                (if (eq life 'untrash) (not (equal state \"trashed\"))\n"
     "                  (equal state (alist-get life techo-queue-targets))))\n",
     "                t)\n"),
    # M3e8a's review: the person's next step, dropped at a save while another is out.
    (SYNC, 'life-wish-cleared-while-another-step-is-out',
     "       (not (memq (plist-get (plist-get record :move) :state) '(out stalled read)))))\n",
     "       t))\n"),
    # And while that step's 412 is being read: the base is the one it was sent on.
    (SYNC, 'life-wish-judged-while-a-412-is-read',
     "  (and (eq (plist-get record :state) 'idle)\n       (not (plist-get record :settle))\n",
     "  (and t\n       (not (plist-get record :settle))\n"),
    # And while the read owed after a restore is out: the step given up may have landed.
    (SYNC, 'life-wish-judged-while-a-restore-s-read-is-owed',
     "  (and (eq (plist-get record :state) 'idle)\n       (not (plist-get record :settle))\n",
     "  (and (eq (plist-get record :state) 'idle)\n"),
    # An untrash wished of a node archived elsewhere: kept, a later trash there is undone from here.
    (SYNC, 'untrash-wish-kept-on-a-node-not-trashed',
     "                (if (eq life 'untrash) (not (equal state \"trashed\"))\n",
     "                (if nil (not (equal state \"trashed\"))\n"),
    (SYNC, 'life-request-for-another-step',
     "    (unless (memq op techo-queue-life-ops)\n      (error \"Techo: %s's step frozen, %S, is no lifecycle step\"",
     "    (when nil\n      (error \"Techo: %s's step frozen, %S, is no lifecycle step\""),
    (SYNC, 'move-request-for-another-step',
     "    (unless (eq (plist-get (plist-get attempt :step) :op) 'move)\n      (error \"Techo: %s's step frozen, %S, is no move\"",
     "    (when nil\n      (error \"Techo: %s's step frozen, %S, is no move\""),
    (SYNC, 'life-landing-keeps-the-old-state',
     "                                              (plist-put :state\n"
     "                                                         (or (plist-get landed :state)\n",
     "                                              (plist-put :state\n"
     "                                                         (or nil\n"),
    # M3e4: trash, untrash and purge in the shell.  The wish commits before its step is sent; a
    # lifecycle step never goes ahead of an unsent edit, nor is a held edit released before the
    # untrash's answer; the step goes as its own request, never a move; a purge goes only on the
    # person's yes, never twice over content changed since; our own purge is offered no re-key, and
    # a purged heading loses its TECHO_KIND line, never over a buffer's unsaved edits; a wish the
    # feed made goes; and a parent is read off a move's step alone.
    # M3e4's review: re-pointed; the wish commits on what its question was asked of.
    (SYNC, 'life-sent-before-its-wish-commits',
     "          (t (techo-sync--event\n"
     "              (lambda () (techo-sync--life-wished (plist-get record :id) op asked)))))))",
     "          (t (techo-sync--event\n"
     "              (lambda () (techo-sync--life-wished (plist-get record :id) op asked)\n"
     "                (let ((techo-sync--in-event nil)) (techo-sync--pump-gated))))))))"),
    # M3e5: re-pointed; a folder purge's move-children call is one of its steps.
    (SYNC, 'life-trash-ahead-of-an-unsent-edit',
     "       (let ((view (techo-sync--queue-view record)))\n"
     "         (memq (plist-get (car (techo-queue-eligible view (techo-sync--queue-context view))) :op)\n"
     "               techo-sync--life-ops))\n"
     "       t))",
     "       t))"),
    (SYNC, 'life-release-before-the-untrash-answers',
     "                            ((techo-sync--life-next-p record)\n"
     "                             (and (techo-sync--life-due-p record) 'life))\n"
     "                            ((techo-sync--rewrite-holds-p record 'dispatch) nil)\n"
     "                            ((techo-sync-pending-p record) 'dispatch)",
     "                            ((techo-sync-pending-p record) 'dispatch)\n"
     "                            ((techo-sync--life-next-p record)\n"
     "                             (and (techo-sync--life-due-p record) 'life))"),
    (SYNC, 'life-step-sent-as-a-move',
     "          ((memq op techo-queue-life-ops) (techo-sync-life-request record))",
     "          ((memq op techo-queue-life-ops) (techo-sync-move-request record))"),
    (SYNC, 'life-purge-sent-without-its-answer',
     "                (not (yes-or-no-p (techo-sync--purge-question record))))",
     "                (progn (yes-or-no-p (techo-sync--purge-question record)) nil))"),
    # M3e4's review: re-pointed; a purge wish lives on what it was asked of, wherever the base
    # moves: out of the trash, or its content changed; a second purge is not asked; a purge
    # waits for a lifecycle step of ours to be answered; its question's base is taken before it
    # is asked; and what it is asked of holds the tags too.
    # M3e5: re-pointed; a folder's purge is held to its revision there too.
    (SYNC, 'life-purge-sent-again-after-the-node-changed',
     "          ((or (not (techo-sync--life-seen-p record))\n",
     "          ((or (ignore record)\n"),
    # M3e5: re-pointed; a folder's purge holds its base to the state its own steps left.
    (SYNC, 'life-purge-wish-outlives-the-trash',
     "    (cond ((not (equal state (if folder (plist-get folder :state) \"trashed\")))\n"
     "           (format \"it is %s on the server now, at revision %s%s\"",
     "    (cond ((ignore state)\n"
     "           (format \"it is %s on the server now, at revision %s%s\""),
    (SYNC, 'life-purge-asked-twice',
     "     ((eq wish 'purge)\n"
     "      (format \"%s: its purge is asked for already",
     "     ((ignore wish)\n"
     "      (format \"%s: its purge is asked for already"),
    (SYNC, 'life-purge-while-a-step-is-unanswered',
     "     (out (format \"%s's %s is not answered yet",
     "     ((ignore out) (format \"%s's %s is not answered yet"),
    (SYNC, 'life-purge-asked-after-its-question',
     "              (lambda () (techo-sync--life-wished (plist-get record :id) op asked)))))))",
     "              (lambda () (techo-sync--life-wished (plist-get record :id) op\n"
     "                                                  (techo-sync--purge-asked\n"
     "                                                   (techo-sync-record (plist-get record :id))))))))))"),
    (SYNC, 'life-content-without-tags',
     "                                         techo-sync--state-only-fields)))))))",
     "                                         (remq :tags techo-sync--state-only-fields))))))))"),
    (SYNC, 'life-own-purge-offered-a-re-key',
     "        ((or (techo-sync--purged-here-p record)\n"
     "             (equal (techo-sync--life-out record) \"purged\"))\n"
     "         nil)",
     "        ((ignore record)\n"
     "         nil)"),
    (SYNC, 'life-purged-heading-left-managed',
     "                   (plist-put :unmanage (and heading t))))",
     "                   (plist-put :unmanage nil)))"),
    (SYNC, 'life-unmanage-over-unsaved-edits',
     "                             ((techo-sync--judge-buffers file (techo-note-buffers file) text\n"
     "                                                         (techo-sync--busy-p)))\n",
     "                             ((ignore file))\n"),
    (SYNC, 'life-due-ahead-of-a-newer-version',
     "       (null (plist-get record :given-up)) (not (techo-sync--move-busy-p record))\n"
     "       (or (not (techo-sync--newer-waits-p record))\n"
     "           (and (equal (plist-get (plist-get record :base) :state) \"trashed\")\n"
     "                (or (techo-sync-pending-p record) (techo-sync--move-pending-p record))))\n"
     "       (not (plist-get record :intent))\n"
     "       (techo-sync--life-next-p record)))",
     "       (null (plist-get record :given-up)) (not (techo-sync--move-busy-p record))\n"
     "       (not (plist-get record :intent))\n"
     "       (techo-sync--life-next-p record)))"),
    (SYNC, 'life-sent-again-under-a-given-up-id',
     "                        (techo-sync--move-take record (plist-get queued :record) 'dispatch\n"
     "                                               (list :rid-new (techo-sync-uuid))))))",
     "                        (techo-sync--move-take record (plist-get queued :record) 'dispatch\n"
     "                                               (list :rid-new (or (plist-get (car (plist-get move :given-up)) :rid)\n"
     "                                                                  (techo-sync-uuid)))))))"),
    # M3e4's second review: a wish whose step is not out goes with a node gone elsewhere, so no
    # DELETE goes for a node another device purged.
    (SYNC, 'life-wish-outlives-a-purge-elsewhere',
     "      (when (and (plist-get record :life) (not (techo-sync--life-step-out record)))\n",
     "      (when (and nil (plist-get record :life) (not (techo-sync--life-step-out record)))\n"),
    (SYNC, 'life-moved-parent-of-any-step',
     "                       (eq (plist-get (plist-get (plist-get move :attempt) :step) :op) 'move)\n",
     "                       t\n"),
    # M3e5: a folder's purge.  No DELETE before a move-children call moved none and left none; the
    # call goes with no request ID; whatever it answers, a lost answer's resend among them, the
    # nodes under the folder are read again; a cancel sends nothing, never an untrash or a trash;
    # what the question is asked of is taken before it; the wish lives on the state its own steps
    # left the folder in; a second purge is refused before any question.
    (SYNC, 'folder-delete-before-its-nodes-are-out',
     "          ((and (zerop moved) (zerop left)) (plist-put (plist-put folder :phase 'trash) :left nil))",
     "          ((or t (and (zerop moved) (zerop left))) (plist-put (plist-put folder :phase 'trash) :left nil))"),
    (SYNC, 'folder-move-children-sent-with-a-request-id',
     "      `((\"If-Match\" . ,(concat \"\\\"\" (number-to-string (plist-get attempt :if-match)) \"\\\"\")))\n"
     "      `((parent . ,(or (plist-get step :arg) :null))))",
     "      `((\"If-Match\" . ,(concat \"\\\"\" (number-to-string (plist-get attempt :if-match)) \"\\\"\"))\n"
     "        (\"Techo-Request-Id\" . ,(techo-sync-uuid)))\n"
     "      `((parent . ,(or (plist-get step :arg) :null))))"),
    (SYNC, 'folder-lost-answer-not-re-checked',
     "    (unless (plist-get taken :stop) (techo-sync--rechecks-marked taken))",
     "    (unless (or (plist-get taken :stop) (eql 0 (plist-get (plist-get context :answer) :moved)))\n"
     "      (techo-sync--rechecks-marked taken))"),
    (SYNC, 'folder-cancel-puts-the-folder-back',
     "                              (techo-sync--moves-settled (techo-sync--life-cleared rest)))",
     "                              (techo-sync--moves-settled\n"
     "                               (plist-put (techo-sync--life-cleared rest) :life\n"
     "                                          (if (equal (plist-get (plist-get rest :base) :state) \"trashed\")\n"
     "                                              'untrash 'trash))))"),
    (SYNC, 'folder-purge-asked-after-its-question',
     "              (lambda () (techo-sync--folder-wished (plist-get record :id) asked)))))))",
     "              (lambda () (techo-sync--folder-wished\n"
     "                          (plist-get record :id)\n"
     "                          (techo-sync--purge-asked (techo-sync-record (plist-get record :id))))))))))"),
    (SYNC, 'folder-wish-outlives-a-state-change',
     "    (cond ((not (equal state (if folder (plist-get folder :state) \"trashed\")))\n"
     "           (format \"it is %s on the server now, at revision %s%s\" state (plist-get base :revision)\n"
     "                   tail))\n"
     "          ((or (not (techo-sync--life-seen-p record))\n"
     "               ;; Any write elsewhere moves a folder's revision; our own are\n"
     "               ;; counted (`techo-sync--folder-own-step', slice M3e5).\n"
     "               (and folder (not (eql (plist-get base :revision) (plist-get folder :revision)))))\n",
     "    (cond ((not (equal state (if folder state \"trashed\")))\n"
     "           (format \"it is %s on the server now, at revision %s%s\" state (plist-get base :revision)\n"
     "                   tail))\n"
     "          ((or (not (techo-sync--life-seen-p record))\n"
     "               ;; Any write elsewhere moves a folder's revision; our own are\n"
     "               ;; counted (`techo-sync--folder-own-step', slice M3e5).\n"
     "               (and nil folder (not (eql (plist-get base :revision) (plist-get folder :revision)))))\n"),
    (SYNC, 'folder-purge-asked-twice',
     "     ((or (plist-get record :life-folder) (eq (plist-get record :life) 'purge))\n",
     "     ((ignore record)\n"),
    # M3e5's review: a 404 to the call, Techo's code or not, is no proof the folder is gone: a
    # server without the route answers so too.  Taken as Purged, the folder would be unenrolled
    # while it is on the server.
    (SYNC, 'folder-404-taken-as-purged',
     "      ('not-found\n"
     "       (techo-sync--commit id (list :record (techo-sync--children-rested\n"
     "                                             (techo-sync--move-taken record rest) said t)))\n",
     "      ('not-found\n"
     "       (techo-sync--commit id (list :record (techo-sync--move-taken\n"
     "                                             record (plist-put (copy-sequence rest) :state 'purged))))\n"
     "       (techo-sync--life-purged id record)\n"),
    # M3e6: archive, pure.  The change archives, never the place: a heading that sits in an archive
    # file sends nothing, nor one that sits in F archived elsewhere; in both files it is held; the
    # archive file reads by its source's context, never its own; `ARCHIVE_*' is local text; a location
    # in F itself is none; a wish not sent is taken back by the move back, whatever else is out.
    (SYNC, 'archive-wished-from-the-place',
     "(cond ((and (equal own file) (member at archives)) 'archive)", "(cond ((member at archives) 'archive)"),
    (SYNC, 'unarchive-wished-from-the-place',
     "((and (member own archives) (equal at file)) 'unarchive)", "((equal at file) 'unarchive)"),
    (SYNC, 'archive-edit-wishes-unarchive',
     "((and (member own archives) (equal at file)) 'unarchive)", "((member own archives) 'unarchive)"),
    (SYNC, 'archive-in-both-files-taken-as-moved',
     "         (at (and here (null (cdr here)) (= 1 (cdar here)) (caar here)))\n",
     "         (at (car (or (assoc (car (seq-difference (mapcar #'car here) (list own))) here) (car here))))\n"),
    (SYNC, 'archive-wished-when-the-base-shows-it',
     "     ((and op (member (cons state op) techo-queue-life-steps)) op))))\n", "     (op op))))\n"),
    (SYNC, 'archive-wish-not-taken-back',
     "     ((and at (eq life (if (equal at file) 'archive 'unarchive))\n", "     ((and nil at\n"),
    # An archive nobody wants would go once that step is answered.
    (SYNC, 'archive-not-taken-back-while-another-step-is-out',
     "           (not (eq (techo-sync--life-step-out record) life)))\n      'take-back)\n",
     "           (not (memq (plist-get (plist-get record :move) :state) '(out stalled))))\n      'take-back)\n"),
    (SYNC, 'archive-taken-back-past-its-own-step',
     "           (not (eq (techo-sync--life-step-out record) life)))\n      'take-back)\n",
     "           )\n      'take-back)\n"),
    (SYNC, 'archive-of-a-file-node-by-its-place',
     "     ((or (not (techo-sync--heading-p record)) (techo-sync--retired-p record)\n          (plist-get record :gone)",
     "     ((or (techo-sync--retired-p record)\n          (plist-get record :gone)"),
    (SYNC, 'archive-another-file-s-record-held',
     "          (not (member own (cons file archives))))\n      nil)\n", "          )\n      nil)\n"),
    (SYNC, 'archive-places-elsewhere-counted',
     "(and (< 0 (cdr place)) (member (car place) (cons file archives)))", "(< 0 (cdr place))"),
    (SYNC, 'archive-file-its-own-archive',
     "         (archives (remove file archives))\n", ""),
    (SYNC, 'archive-read-by-its-own-context',
     "    (if context (techo-sync--task-file-facts text context)\n",
     "    (if context (techo-sync--task-file-facts text)\n"),
    (SYNC, 'archive-with-no-source-read-by-its-own-context',
     "    (if context (techo-sync--task-file-facts text context)\n",
     "    (if t (techo-sync--task-file-facts text context)\n"),
    # M4b1: re-pointed.
    (NOTE, 'archive-context-given-not-used',
     "(or context (techo-note-file-context text)))))\n      (append (list :value",
     "(techo-note-file-context text))))\n      (append (list :value"),
    (NOTE, 'archive-property-sent',
     "                            (and deadline (list (cons 'deadline deadline)))\n",
     "                            (and (funcall get \"ARCHIVE_TIME\")\n"
     "                                 (list (cons 'archive_time (funcall get \"ARCHIVE_TIME\"))))\n"
     "                            (and deadline (list (cons 'deadline deadline)))\n"),
    (NOTE, 'archive-file-in-the-same-file', "      (and full (not (equal full file)) full))))", "      full)))"),
    # M3e7: archive in the shell.  Nothing is asked before F's save, nor with the heading in more than one
    # place, nor for an edit in the archive file; the record follows when nothing is asked too; Org's own
    # edits are no edit; an archive outlives its node's create; the archive file's own keyword is no title.
    (SYNC, 'archive-asked-before-f-is-saved',
     "                                               :hash (plist-get record :hash))))))))))))))\n",
     "                                               :hash (plist-get record :hash))))))\n"
     "                         (techo-sync--life-wished id 'archive)))))))))\n"),
    (SYNC, 'archive-followed-with-two-copies',
     "       ((not (equal places (list (cons truename 1))))\n", "       (nil\n"),
    (SYNC, 'archive-file-edit-unarchives',
     "        (setq read (techo-sync--archive-read record read) facts (plist-get read :facts)))\n",
     "        (setq read (techo-sync--archive-read record read) facts (plist-get read :facts))\n"
     "        (when (and (plist-get record :source) (not (equal (plist-get record :hash) (plist-get node :hash))))\n"
     "          (techo-sync--life-wished id 'unarchive) (setq record (techo-sync-record id))))\n"),
    (SYNC, 'archived-elsewhere-record-left-behind',
     "                                   (plist-put :file truename)\n"
     "                                   (plist-put :source (and (not (equal truename home)) home))\n",
     "                                   (plist-put :file (if step truename (plist-get record :file)))\n"
     "                                   (plist-put :source (and (not (equal truename home)) home))\n"),
    (SYNC, 'archive-s-blank-line-sent',
     "  (if (not (and (plist-get record :source) (stringp (plist-get value :body))\n",
     "  (if (not (and nil (plist-get record :source) (stringp (plist-get value :body))\n"),
    (SYNC, 'archive-s-blank-line-written-over',
     "  (let ((there (and (plist-get record :source) (stringp (plist-get value :body))\n",
     "  (let ((there (and nil (plist-get record :source) (stringp (plist-get value :body))\n"),
    (NOTE, 'archive-person-s-line-taken-as-org-s',
     "    (while (and lines (string-match-p \"\\\\`[ \\t]*\\n?\\\\'\" (car lines))) (pop lines))\n",
     "    (setq lines (seq-remove (lambda (l) (string-match-p \"\\\\`[ \\t]*\\n?\\\\'\" l)) lines))\n"),
    (SYNC, 'archive-lost-across-the-create', "    :source :archiving :archiving-from :old-copy :life\n",
     "    :source :archiving :archiving-from :old-copy\n"),
    (SYNC, 'archive-source-lost-across-the-create', "    :source :archiving :archiving-from :old-copy :life\n",
     "    :archiving :archiving-from :old-copy :life\n"),
    (SYNC, 'archive-file-keyword-sent-as-title',
     "    (when word\n      (unless (plist-get record :held-context)\n",
     "    (when (setq word nil)\n      (unless (plist-get record :held-context)\n"),
    (SYNC, 'archive-over-a-purge-wish',
     "     (refusal (techo-sync--log 'user \"%s\" refusal) nil)\n     ;; The base moved",
     "     ((and refusal (not (eq op 'archive))) (techo-sync--log 'user \"%s\" refusal) nil)\n     ;; The base moved"),
    (SYNC, 'archive-move-back-leaves-its-wish',
     "          (when (eq step 'take-back) (setq moved", "          (when nil (setq moved"),
    (SYNC, 'archive-file-unreadable-taken-as-empty',
     "              ((null unreadable)\n               (setq unreadable (cons file (or (plist-get read :detail)\n",
     "              ((and nil (null unreadable))\n               (setq unreadable (cons file (or (plist-get read :detail)\n"),
    (SYNC, 'archive-perhaps-elsewhere-offers-trash',
     "          ((and (not there) (plist-get facts :archive))\n", "          ((and nil (not there) (plist-get facts :archive))\n"),
    (SYNC, 'archive-written-by-its-own-keywords',
     "                                          parent-title nil (techo-sync--context-of record text)\n",
     "                                          parent-title nil nil\n"),
    # Its review: a re-keyed node reads as the old one did; an edit made while held goes; a file one other
    # heading was archived to archives no refile; an archive not sent does not outlive a refile.
    (SYNC, 'archive-rekey-keyword-sent-as-title',
     "          :source (plist-get record :source) :context (plist-get record :context))))\n",
     "          )))\n"),
    (SYNC, 'archive-hold-ended-edit-unsent',
     "           (unless (plist-get settled :conflict)\n", "           (unless t\n"),
    (SYNC, 'archive-once-there-archives-a-refile',
     "                                        (techo-sync--archive-only-p to)))\n",
     "                                        t))\n"),
    (SYNC, 'archive-not-sent-kept-by-a-refile',
     "    (when drop (setq moved", "    (when nil (setq moved"),
    # An undone archive's copy, in a file not enrolled, would later be sent over newer text.
    (SYNC, 'archive-copy-left-not-looked-for',
     "      (when record (setq record (techo-sync--archive-copy-seen record)))\n", ""),
    # Its second review: F saved between Org's hook and its cut loses no archive; an old row trashes nothing.
    (SYNC, 'archive-mark-cleared-while-it-is-there',
     "(and record (techo-sync--archive-undone-p record))", "(and record (plist-get record :archiving))"),
    (SYNC, 'missing-list-s-old-row-acted-on',
     "     ((not (eq (nth 3 now) (nth 3 entry)))\n", "     (nil\n"),
    # Its third review: whenever Org's copy is found, it is not sent over a base newer than it was made on; a
    # file no text now may hold the ID still.
    (SYNC, 'archive-old-copy-sent-over-newer',
     "             (older (techo-sync--old-copy-p record))\n", "             (older nil)\n"),
    (SYNC, 'archive-old-copy-merged-as-an-edit',
     "           (not (plist-get decision :restored)) (techo-sync--old-copy-p record))\n",
     "           nil)\n"),
    (SYNC, 'hold-ended-by-an-unreadable-file',
     "             (not (plist-get (techo-sync--archive-texts (list other)) :unreadable))\n", ""),
    # Its fourth review: an older copy still there keeps its mark at a second archive; the mark ends with the
    # copy; and the copy's links take back none made since.
    (SYNC, 'archive-older-mark-overwritten',
     "                                       (if (techo-sync--older-copy-there-p record to)\n",
     "                                       (if nil\n"),
    (SYNC, 'archive-old-mark-kept-on-the-same-bytes',
     "        (techo-sync--old-copy-same id (plist-get node :hash))\n", ""),
    (SYNC, 'archive-old-mark-kept-past-its-review',
     "                                             (techo-sync--review-ended taken) :old-copy))\n",
     "                                             (techo-sync--review-ended taken) :no-key))\n"),
    (SYNC, 'archive-old-copy-s-links-taken-as-a-wish',
     "     ((and (plist-get record :old-copy) (not (plist-get (plist-get record :old-copy) :linked)))\n",
     "     (nil\n"),
    # M3e8a: the small rules.  An edit of an archived node asks for its `unarchive', which lives on that
    # edit: not before the replace landed, nor when it did not (D8).
    (SYNC, 'edit-s-unarchive-before-the-replace',
     "         (not (eq (plist-get record :life-edit) 'waits))\n", ""),
    (SYNC, 'edit-s-unarchive-kept-though-it-did-not-land',
     "        ((and (eq (plist-get record :life-edit) 'waits) (eq (plist-get record :state) 'idle)\n",
     "        ((and nil (eq (plist-get record :state) 'idle)\n"),
    (SYNC, 'edit-taken-as-landed-at-the-save',
     "                     (append (and edit (list :life-edit 'waits)))))\n",
     "                     (append (and edit (list :life-edit 'landed)))))\n"),
    (SYNC, 'edit-taken-as-landed-by-its-412',
     "               (natnump (cdr (plist-get record :outcome))))\n", "               t)\n"),
    (SYNC, 'edit-in-an-archive-file-unarchives',
     "       (not (plist-get record :source)) (not (plist-get record :life))\n",
     "       (not (plist-get record :life))\n"),
    (SYNC, 'edit-replaces-the-person-s-wish',
     "       (not (plist-get record :source)) (not (plist-get record :life))\n",
     "       (not (plist-get record :source))\n"),
    # An untrash passes an edit held while a newer trashed revision waits, or waits for ever.
    (SYNC, 'untrash-waits-behind-a-held-edit-s-version',
     "                (or (techo-sync-pending-p record) (techo-sync--move-pending-p record))))\n"
     "       (not (plist-get record :intent))\n",
     "                nil))\n       (not (plist-get record :intent))\n"),
    # Answered 200, the node as it was: the same step again at each answer, for ever.
    (SYNC, 'step-answered-not-made-goes-again',
     "           ((and op (or 'archive 'unarchive 'trash 'untrash))\n",
     "           ((and op (or 'archive 'unarchive 'trash 'untrash) (guard nil))\n"),
    (SYNC, 'move-answered-not-made-goes-again',
     "           ('move (not (equal (plist-get landed :parent) (plist-get step :arg))))\n",
     "           ('move nil)\n"),
    # M3e8b: a Task command's too.
    (SYNC, 'command-answered-not-made-goes-again',
     "           ((and op (or 'done 'wontdo 'reopen))\n",
     "           ((and op (or 'done 'wontdo 'reopen) (guard nil))\n"),
    # No status in the answer read as TODO: a `reopen' not made taken as made.
    (SYNC, 'command-answered-with-no-status-taken',
     "    (and (stringp status) status)))\n",
     '    (if (stringp status) status "TODO")))\n'),
    # A 200 naming no node, no Techo's: a purge taken as made ends the record.
    (SYNC, 'step-s-200-with-no-node-taken',
     "                    (not (and (natnump (alist-get 'revision json))\n",
     "                    (not (or t (natnump (alist-get 'revision json))\n"),
    (SYNC, 'replay-with-no-node-taken',
     "                              (if replayed (assq 'node json)\n",
     "                              (if replayed t\n"),
    # Its node is there still: ended, the text is no longer synced.
    (SYNC, 'purge-s-200-taken-as-made',
     "                                (and (assq 'state json) (not (eq op 'purge))))))))\n",
     "                                (and (assq 'state json) t))))))\n"),
    # M3e8a's review: the state the feed only showed, stored at a revision that was trashed.
    (SYNC, 'shown-state-stored',
     "                                 (plist-put :state (or (and (not (eql (plist-get true :revision)\n"
     "                                                                      (plist-get base :revision)))\n",
     "                                 (plist-put :state (or (and t\n"),
    # An untrash or purge of ours, unsent or refused, hides the hold: the edit never goes by itself.
    (SYNC, 'edit-behind-our-untrash-not-held',
     "           (techo-sync--trash-held-by-wish-p record))\n", "           nil)\n"),
    # M3e9: a Task fetched again.  A heading that differs is neither rested nor sent; another kind, a second
    # place, unsaved edits, an unknown source refused; the record before the TECHO_KIND line.
    (SYNC, 'attach-rests-a-heading-that-differs', '        (if (or (techo-sync-pending-p record) (techo-sync--status-wanted record)\n                (techo-sync--move-wanted record))\n            (list :review',
     '        (if nil\n            (list :review'),
    (SYNC, 'attach-ignores-a-status', '        (if (or (techo-sync-pending-p record) (techo-sync--status-wanted record)\n',
     '        (if (or (techo-sync-pending-p record)\n'),
    (SYNC, 'attach-ignores-a-parent', '(techo-sync--status-wanted record)\n                (techo-sync--move-wanted record))\n            (list :review',
     '(techo-sync--status-wanted record))\n            (list :review'),
    (SYNC, 'attach-sends-what-differs-unasked', "(plist-put record :review\n                             (list :reason 'prose :attached t",
     "(plist-put record :not-review\n                             (list :reason 'prose :attached t"),
    (SYNC, 'settled-lifts-an-attach-s-review', '(or (plist-get review :undone) (plist-get review :attached))',
     '(plist-get review :undone)'),
    (SYNC, 'attach-takes-another-kind', '(kind (equal (plist-get probe :kind) (plist-get node :kind)))', '(kind t)'),
    (SYNC, 'attach-with-no-restore-mark', '                               :base node :base-mark mark :sends 0 :generation 0)))\n         (record (techo-sync--with-context record text))\n         (kind',
     '                               :base node :base-mark nil :sends 0 :generation 0)))\n         (record (techo-sync--with-context record text))\n         (kind'),
    (SYNC, 'attach-asks-for-the-links-listed', '                                          :links (techo-sync--link-sets value)))))\n        (if (or',
     '                                          :links nil))))\n        (if (or'),
    (SYNC, 'attach-over-a-record', '     (record (list :problem (techo-sync--attach-recorded-words record)))\n', ''),
    (SYNC, 'attach-of-an-id-held-twice', '     ((and file (< 1 (techo-note-id-count text id)))', '     ((and nil (< 1 (techo-note-id-count text id)))'),
    (SYNC, 'attach-of-an-id-held-elsewhere', '               when (assoc (downcase id) (plist-get found :ids))\n               return (if file',
     '               when (and nil (assoc (downcase id) (plist-get found :ids)))\n               return (if file'),
    (SYNC, 'attach-past-a-file-not-read', "               when (plist-get found :unreadable)\n               return (format \"%s, an enrolled file, cannot be read as text (%s), and may hold",
     "               when nil\n               return (format \"%s, an enrolled file, cannot be read as text (%s), and may hold"),
    (SYNC, 'attach-over-unsaved-edits', '     ((techo-sync--attach-buffers-problem file text busy)\n',
     '     ((and nil (techo-sync--attach-buffers-problem file text busy))\n'),
    # Re-pointed by M4b4: a pair is judged as an enrolment judges it.
    (SYNC, 'attach-by-a-techo-id-not-ours', "     ((plist-get judged :why)\n      (list :problem",
     "     ((and nil (plist-get judged :why))\n      (list :problem"),
    (SYNC, 'attach-in-an-archive-of-no-known-source', '     ((and archive (null source))\n      (list :problem', '     ((and nil archive (null source))\n      (list :problem'),
    (SYNC, 'attach-guesses-past-the-source-named', "          (named (car (member (file-truename",
     "          ((and nil named) (car (member (file-truename"),
    (SYNC, 'attach-on-a-replaced-database', "     ((or (memq 'mark-old facts) (memq 'mark-new facts) (plist-get sync :suspect))\n      \"the server's database was restored meanwhile, and Techo syncs with it first; give the \\\ncommand again",
     "     (nil\n      \"the server's database was restored meanwhile, and Techo syncs with it first; give the \\\ncommand again"),
    (SYNC, 'attach-answer-skips-the-sync', '    (and status (techo-sync--sync-answer answer nil))', '    (and nil status)'),
    (SYNC, 'attach-of-another-node-s-answer', '     ((not (and node (equal (plist-get node :id) id) (natnump (plist-get node :revision))\n',
     '     ((not (and node\n'),
    (SYNC, 'attach-manages-before-its-record', '     (t\n      (techo-sync--event\n       (lambda ()\n         (when (techo-sync-record id) (error "It is synced here already"))',
     '     (t\n      (unless (equal new text) (with-current-buffer buffer (techo-sync--change-buffer text new)))\n      (techo-sync--event\n       (lambda ()\n         (when (techo-sync-record id) (error "It is synced here already"))'),
    (SYNC, 'attach-appends-an-id-held-here', '      (let ((why (or (techo-sync--attach-elsewhere id nil nil)\n', '      (let ((why (or nil\n'),
    (SYNC, 'attach-appends-a-trashed-task', '     ((not (techo-sync--arrival-p node))\n      "it is in the server', '     (nil\n      "it is in the server'),
    (NOTE, 'manage-beside-a-managed-heading', "        (techo-note--refuse 'nested-managed))\n      (if (plist-get heading :kind)",
     "        nil)\n      (if (plist-get heading :kind)"),
    # M3e9's review: an unsaved copy, a heading here offered the trash, half a node, a drawer, a promotion, a
    # record made meanwhile; an archive file's enrolment with no record there.
    (SYNC, 'attach-appends-beside-an-unsaved-copy', '                     (techo-sync--attach-unsaved-copy id))))\n', '                     nil)))\n'),
    (SYNC, 'attach-missing-not-judged-again', '  (let ((problem (plist-get (techo-sync--attach-judged id nil) :problem)))', '  (let ((problem nil))'),
    (SYNC, 'missing-list-trashes-a-heading-here', '          ((plist-get facts :unmanaged)\n           (cons', '          ((and nil (plist-get facts :unmanaged))\n           (cons'),
    (SYNC, 'attach-of-half-a-node', "                (cl-every (lambda (key) (stringp (alist-get key json))) '(kind state title body))\n                (not (eq (alist-get 'props json :null) :null))))",
     '                ))'),
    (SYNC, 'attach-in-a-file-with-a-drawer', '     ((techo-sync--file-drawer-p text)\n      (list :problem (techo-sync--task-file-drawer-words name)))\n     ((techo-sync--attach-buffers',
     '     ((techo-sync--attach-buffers'),
    (SYNC, 'attach-beside-a-promotion', "     ((equal (techo-sync--arrival-here id (list (make-hash-table))) '(promotion))", '     (nil'),
    (SYNC, 'attach-replaces-a-record-made-meanwhile',
     '         (when (techo-sync-record id) (error "It is synced here already"))\n         ;; Its first text',
     '         ;; Its first text'),
    (SYNC, 'enrol-in-an-archive-file-with-no-record', '         (new (and record (equal (plist-get record :file) truename)\n                   (plist-get record :base) (not (plist-get record :rekeyed))\n',
     '         (new (and heading\n'),
    # M4a5: the tag editor.  A narrowed buffer's node, the server's tags kept by a node with no line, whatever file
    # its record names, and never guessed; a list that changed under the prompt; the strip on a yes alone; and
    # nothing sent of a text the buffer does not show.
    (SYNC, 'editor-counts-from-the-narrowing', '(techo-sync--managed-at text (point))\n                                            (user-error',
     '(techo-sync--managed-at text (- (point) (point-min) -1))\n                                            (user-error'),
    (SYNC, 'editor-strips-unasked', "      ((and 'strip (guard (assq 'strip offer)))\n", "      ((guard (assq 'strip offer))\n"),
    (SYNC, 'editor-drops-the-server-s-tags', '         (holder (and value (techo-sync-record (plist-get value :id))))\n',
     '         (holder record)\n'),
    (SYNC, 'editor-guesses-while-a-write-is-out', "     ((or (plist-get record :in-flight) (plist-get record :owed) (plist-get record :given-up)\n          (not (eq (plist-get record :machine) 'upload))",
     "     ((and nil\n          (not (eq (plist-get record :machine) 'upload))"),
    (SYNC, 'editor-guesses-while-its-tags-wait', "     ((not (or (memq saved '(nil :keep)) (techo-sync--same-tags-p saved tags)))\n", '     (nil\n'),
    (SYNC, 'editor-sends-under-unsaved-changes', '               (and (not (buffer-modified-p))\n                    (verify-visited', '               (and t\n                    (verify-visited'),
    (SYNC, 'editor-takes-an-old-list', '    (cond ((not (equal tags (plist-get node :tags)))\n', '    (cond (nil\n'),
    (SYNC, 'editor-sends-over-a-changed-file', "                    (verify-visited-file-modtime (or (buffer-base-buffer) (current-buffer)))))\n             (equal (plist-get record :file) (plist-get node :file))",
     "                    t))\n             (equal (plist-get record :file) (plist-get node :file))"),
    # M4a6: the bulk command's record and step (techo-tags.el): an account-wide write.  What a call sends, whose
    # answer counts, the sweep, the count, the barrier, the rewrite and the record's end.
    (TAGS, 'bulk-later-call-sends-other-names', '(to . ,(plist-get record :to)))))',
     '(to . ,(if (> token 1) (downcase (plist-get record :to)) (plist-get record :to))))))'),
    (TAGS, 'bulk-call-names-no-mark', "                 (list :mark 'last-sync))))))))",
     '                 nil)))))))'),
    (TAGS, 'bulk-retired-answer-taken', '                (eql (techo-tags-bulk--given data :token) (plist-get record :token))))',
     '                t))'),
    (TAGS, 'bulk-finished-with-a-sweep-owed', '(more (or (> left 0) (plist-get record :owed)))',
     '(more (> left 0))'),
    (TAGS, 'bulk-finished-with-some-left', '(more (or (> left 0) (plist-get record :owed)))',
     '(more (plist-get record :owed))'),
    (TAGS, 'bulk-no-sweep-while-a-call-is-out', '(techo-tags-bulk--put record :owed t))))',
     'record)))'),
    (TAGS, 'bulk-no-sweep-after-the-end', "             (techo-tags-bulk--did (techo-tags-bulk--put record :phase 'ready))\n",
     '             (techo-tags-bulk--watched record)\n'),
    (TAGS, 'bulk-carrier-refused-brings-a-sweep', '         (if applied\n             (techo-tags-bulk--did',
     '         (if t\n             (techo-tags-bulk--did'),
    (TAGS, 'bulk-request-made-after-the-end-is-a-carrier', "((and 'finished (guard (member rid carriers)))",
     "((and 'finished (guard rid))"),
    (TAGS, 'bulk-unproven-word-is-no-carrier', "        (not (eq (car (techo-tags-classify word stored proof)) 'proven))\n",
     ''),
    (TAGS, 'bulk-carriers-not-asked-for', '                                  (techo-tags-bulk--given data :requests))))',
     '                                  (plist-get data :requests))))'),
    (TAGS, 'bulk-sweep-still-owed-by-the-next-call', ':token token :tokens token :owed nil\n',
     ':token token :tokens token\n'),
    (TAGS, 'bulk-restart-resets-the-count', ":phase 'ready :token nil :unanswered t)",
     ":phase 'ready :token nil :unanswered t :sends 0)"),
    (TAGS, 'bulk-restart-clears-a-stall', "                 (if (eq phase 'calling)\n",
     "                 (if (memq phase '(calling stalled))\n"),
    (TAGS, 'bulk-restart-keeps-the-live-call', "                 (if (eq phase 'calling)\n",
     '                 (if nil\n'),
    (TAGS, 'bulk-call-after-a-cancel', "(not (memq phase '(waiting ready)))",
     "(not (memq phase '(waiting ready cancelled)))"),
    (TAGS, 'bulk-cancel-keeps-the-live-call', ":phase 'cancelled :token nil :why nil",
     ':phase phase :why nil'),
    (TAGS, 'bulk-cancel-after-a-refusal', "(if (memq phase '(refused cancelled))",
     "(if (eq phase 'cancelled)"),
    (TAGS, 'bulk-budget-off-by-one', '((>= (plist-get record :sends) (plist-get record :budget))',
     '((> (plist-get record :sends) (plist-get record :budget))'),
    (TAGS, 'bulk-budget-ignores-the-count', '(ceiling (or count 0) techo-tags-bulk-call-most)',
     '(ceiling 0 techo-tags-bulk-call-most)'),
    (TAGS, 'bulk-resume-keeps-the-count', ":phase 'ready :sends 0 :why nil)",
     ":phase 'ready :why nil)"),
    (TAGS, 'bulk-resume-from-ready', "('resume (if (eq phase 'stalled)",
     "('resume (if (memq phase '(stalled ready))"),
    (TAGS, 'bulk-barrier-holds-nothing', '           when (and moves (<',
     '           when (and nil moves (<'),
    (TAGS, 'bulk-barrier-holds-for-a-later-step', '(and moves (< seq (plist-get record :seq)))',
     'moves'),
    (TAGS, 'bulk-barrier-holds-for-a-blocked-step', "((or 'none 'refused 'review 'stalled 'watch 'dead 'purged 'stopped) nil)",
     "((or 'none 'refused 'review 'stalled 'watch 'dead 'purged 'stopped) t)"),
    (TAGS, 'bulk-barrier-on-every-call', "          (and (eq phase 'waiting)\n",
     '          (and t\n'),
    (TAGS, 'bulk-rewrite-at-every-200', "(rewrite (and (not (plist-get record :taken)) '((rewrite))))",
     "(rewrite '((rewrite)))"),
    (TAGS, 'bulk-rewrite-never', "(rewrite (and (not (plist-get record :taken)) '((rewrite))))",
     '(rewrite nil)'),
    (TAGS, 'bulk-rewrite-of-a-word-the-base-has', '(seq-some old-p tags) (not (seq-some old-p base))',
     '(seq-some old-p tags)'),
    (TAGS, 'bulk-rewrite-of-an-unproven-word', '(old-p (lambda (word) (techo-tags--stored-alike-p word from proof)))',
     '(old-p (lambda (word) (techo-tags-bulk--may-be-p word from proof)))'),
    (TAGS, 'bulk-another-database-s-answer-taken', '(and mark synced (not (equal mark synced)))',
     'nil'),
    (TAGS, 'bulk-restored-is-unexpected', '                ((and (eql status 412) (equal code "restored")) \'restored)\n',
     ''),
    (TAGS, 'bulk-proxy-s-400-refuses', "((and code (memql status '(400 413))) 'refused)",
     "((memql status '(400 413)) 'refused)"),
    (TAGS, 'bulk-400-called-again', "((and code (memql status '(400 413))) 'refused)",
     "((and code (memql status '(400 413))) 'again)"),
    (TAGS, 'bulk-counts-of-another-route-taken', "(if (and (natnump changed) (natnump left)) 'counted 'again)",
     "(if (natnump left) 'counted 'again)"),
    (TAGS, 'bulk-new-name-folded-at-issue', '(list :kind kind :from from :to to :seq seq',
     '(list :kind kind :from from :to (and to (downcase to)) :seq seq'),
    (TAGS, 'bulk-503-resets-the-count', "(apply #'techo-tags-bulk--put record :phase phase :why why said) effect)))",
     "(apply #'techo-tags-bulk--put record :phase phase :why why\n                          (append (and (eql status 503) '(:sends 0)) said))\n                   effect)))"),
    (TAGS, 'bulk-no-mark-is-a-restore', '(and mark synced (not (equal mark synced)))',
     '(and synced (not (equal mark synced)))'),
    (TAGS, 'bulk-ended-with-a-carrier-open', '       (null (plist-get record :carriers))\n',
     ''),
    (TAGS, 'bulk-ended-before-the-feed', '       (null (plist-get record :carriers))\n       (plist-get record :fed)))',
     '       (null (plist-get record :carriers))))'),
    (TAGS, 'bulk-feed-asked-before-the-end-taken', '                (eql (techo-tags-bulk--given data :asked) (plist-get record :finishes))\n',
     ''),
    (TAGS, 'bulk-feed-goal-of-the-last-page', '(goal (min latest (or (plist-get record :goal) latest)))',
     '(goal latest)'),
    (TAGS, 'bulk-one-tag-for-both-names-issued', '((and to (techo-tags--stored-alike-p from to proof))',
     '((and nil to (techo-tags--stored-alike-p from to proof))'),
    (TAGS, 'bulk-refused-name-issued', '     (refused\n      (techo-tags-bulk--did nil',
     '     ((and nil refused)\n      (techo-tags-bulk--did nil'),
    (TAGS, 'bulk-name-json-cannot-hold-issued', '     (unsendable\n      (techo-tags-bulk--did nil',
     '     ((and nil unsendable)\n      (techo-tags-bulk--did nil'),
    (TAGS, 'bulk-answer-taken-while-a-sync-is-due', '    (or (techo-tags-bulk--given data :syncing)\n',
     '    (or nil\n'),
    (TAGS, 'bulk-answer-to-another-command-taken', "  (if (not (and (eql (techo-tags-bulk--given data :command) (plist-get record :seq))\n                (eq (plist-get record :phase) 'calling)",
     "  (if (not (and (eq (plist-get record :phase) 'calling)"),
    (TAGS, 'bulk-feed-page-of-another-command-taken', "  (if (not (and (eql (techo-tags-bulk--given data :command) (plist-get record :seq))\n                (eq (plist-get record :phase) 'finished)",
     "  (if (not (and (eq (plist-get record :phase) 'finished)"),
    (TAGS, 'bulk-feed-page-of-another-database-taken', '                (equal (techo-tags-bulk--given data :mark) (techo-tags-bulk--given data :synced))\n',
     ''),
    (TAGS, 'bulk-feed-place-of-another-database-taken', '                (<= (techo-tags-bulk--given data :through) (techo-tags-bulk--given data :latest))))',
     '                t))'),
    (TAGS, 'bulk-earlier-command-not-waited-for', '          (techo-tags-bulk--given data :earlier)\n',
     ''),
    (TAGS, 'bulk-earlier-command-finished-not-waited-for', '(not (techo-tags-bulk-ended-p other))',
     "(not (eq (plist-get other :phase) 'finished))"),
    (TAGS, 'bulk-work-with-no-id-goes', "                        (signal 'techo-tags-bulk-error (list 'not-given :id)))",
     '                        nil)'),
    (TAGS, 'bulk-work-not-said-eligible-goes', '(techo-tags-bulk--given node :eligible)',
     '(plist-get node :eligible)'),
    (TAGS, 'bulk-old-name-not-proven-is-no-carrier', "        (not (eq (car (techo-tags-classify word stored proof)) 'proven))\n        (not (eq (car (techo-tags-classify name stored proof)) 'proven)))))",
     "        (not (eq (car (techo-tags-classify word stored proof)) 'proven)))))"),
    (TAGS, 'bulk-proxy-s-502-stalls', "((or (= status 429) (<= 500 status 599)) 'again)",
     "((memql status '(500 503 504)) 'again)"),
    (TAGS, 'bulk-empty-code-is-techo-s', '(and (stringp code) (not (string-empty-p code)) code)',
     '(and (stringp code) code)'),
    (TAGS, 'bulk-cancel-forgets-an-unanswered-call', ":unanswered (or (eq phase 'calling)\n                                                        (plist-get record :unanswered))",
     ":unanswered (eq phase 'calling)"),
    # M4a7: the bulk command in the shell: an account-wide write.  When a call goes, with what mark, once its
    # record is kept; what holds a rename; what may bring the old name back.
    (TAGS, 'bulk-call-while-a-sync-is-due', '          (techo-tags-bulk--given data :syncing)\n          (techo-tags-bulk--given data :earlier)\n',
     '          (techo-tags-bulk--given data :earlier)\n'),
    (SYNC, 'tag-call-before-the-edits-made-before-it', '                        (seq-filter #\'techo-sync--step-left-p (plist-get record :before))))))',
     '                        nil))))'),
    (SYNC, 'tag-call-before-a-note-to-settle', "  '(purged rekeyed kept offered stopped limit", "  '(settle purged rekeyed kept offered stopped limit"),
    (SYNC, 'tag-call-before-a-merge-its-file-holds', "  '(purged rekeyed kept offered stopped limit", "  '(merge purged rekeyed kept offered stopped limit"),
    (SYNC, 'tag-call-past-a-hold-not-known-here', "        :eligible (not (memq (techo-sync--tag-wait-reason (techo-sync-record id))\n                             techo-sync--tag-person-only))))",
     "        :eligible (and (memq (techo-sync--tag-wait-reason (techo-sync-record id))\n                             '(moving settle merge)) t)))"),
    (SYNC, 'tag-call-with-no-mark', '      mark)\n     (if (eq kind \'remove) "remove a tag"',
     '      nil)\n     (if (eq kind \'remove) "remove a tag"'),
    (SYNC, 'tag-call-before-its-record-commits', "        (kind (plist-get record :kind)))\n    (techo-sync--send\n",
     "        (kind (plist-get record :kind)) (techo-sync--in-event nil))\n    (techo-sync--send\n"),
    (SYNC, 'tag-command-typed-for-another-store', "  (unless (eq store techo-sync--store)\n    (techo-sync--log 'user \"The session ended meanwhile: nothing was sent\")",
     "  (unless t\n    (techo-sync--log 'user \"The session ended meanwhile: nothing was sent\")"),
    (SYNC, 'tag-stalled-write-not-watched', "          (add (plist-get attempt :rid) (plist-get (plist-get attempt :value) :tags))", "          (ignore attempt)"),
    (SYNC, 'tag-commands-share-a-place-in-the-queue', '                       (techo-store-set-field techo-sync--store :queue-seq (1+ seq))\n',
     ''),
    (SYNC, 'tag-answer-skips-the-sync', "           (when (plist-get answer :status)\n             (techo-sync--sync-answer\n              answer (and (null shown)",
     "           (when nil\n             (techo-sync--sync-answer\n              answer (and (null shown)"),
    (SYNC, 'tag-write-given-up-not-watched', "      (dolist (given (seq-filter #'techo-sync--unsettled-p (plist-get record :given-up)))\n        (let* ((rid",
     "      (dolist (given nil)\n        (let* ((rid"),
    (SYNC, 'tag-write-landed-late-brings-no-sweep', "'settled (append (list :rid rid :applied applied",
     "'settled (append (list :rid rid :applied (and nil applied)"),
    # M4a8: a save held here that adds the old name follows the command: the mark, what it holds back, the file.
    (SYNC, 'rewrite-before-the-first-200', "      (`(call . ,call) (techo-sync--tag-command-send record call))\n",
     "      (`(call . ,call) (techo-sync--rewrites-marked record) (techo-sync--tag-command-send record call))\n"),
    (SYNC, 'rewrite-of-a-frozen-request', "          (setq marked (techo-sync--rewrites-kept marked))\n",
     "          (setq marked (techo-sync--rewrites-kept marked))\n          (when-let* ((attempt (plist-get marked :attempt)) (tags (techo-sync--rewrite-owed marked)))\n            (setq marked (plist-put marked :attempt (plist-put (copy-sequence attempt) :value\n                           (plist-put (copy-sequence (plist-get attempt :value)) :tags tags)))))\n"),
    (SYNC, 'rewrite-node-sent-while-marked', "((or '(create . queued) '(upload . idle)) (eq event 'dispatch))",
     "((or '(create . queued) '(upload . idle)) nil)"),
    (SYNC, 'rewrite-node-retried-while-marked', "         ('(upload . refused) (eq event 'retry)))\n       (techo-sync--rewrite-owed", "         ('(upload . refused) nil))\n       (techo-sync--rewrite-owed"),
    (SYNC, 'rewrite-mark-lost-at-a-restart', "       (let ((record (techo-store-record techo-sync--store id)))\n         (when (plist-get record :retry-at)\n",
     "       (let ((record (plist-put (techo-store-record techo-sync--store id) :tag-rewrites nil)))\n         (techo-sync--put-record id record)\n         (when (plist-get record :retry-at)\n"),
    (SYNC, 'rewrite-mark-dropped-at-the-hand-off', '    :lines-out :lines-held :tag-marks :tag-rewrites :replaced)\n',
     '    :lines-out :lines-held :tag-marks :replaced)\n'),
    (SYNC, 'rewrite-mark-outlives-its-word', '  (if (or (null (plist-get record :tag-rewrites)) (techo-sync--rewrites record value))\n',
     '  (if (progn (ignore value) t)\n'),
    (SYNC, 'rewrite-mark-dropped-at-a-re-key', "                                      :tag-rewrites (plist-get old :tag-rewrites)\n",
     "                                      :tag-rewrites nil\n"),
    (SYNC, 'rewrite-drops-a-merge-s-undo', "      (setq record (plist-put record :merge (plist-put (copy-sequence merge) :merged value))))\n    (dolist (name names)",
     "      (setq record (plist-put record :merge nil)))\n    (dolist (name names)"),
    (SYNC, 'rewrite-of-a-file-the-person-keeps', "       (not (techo-sync--chosen-p record))\n       (techo-sync--rewrites record)))",
     "       (techo-sync--rewrites record)))"),
    (SYNC, 'rewrite-of-a-file-on-an-absent-drive', "(or (not (eq (techo-sync--dir-status (file-name-directory file)) 'there))\n                         (file-exists-p file)",
     "(or (file-exists-p file)"),
    (SYNC, 'rewrite-hold-outlives-its-word', "                       ((and (techo-sync--tag-rule-p hold)\n                             (not (seq-contains-p tags",
     "                       ((and nil (techo-sync--tag-rule-p hold)\n                             (not (seq-contains-p tags"),
    (SYNC, 'rewrite-ends-a-hold-unjudged', "                        (techo-sync--prechecked record value))\n                       (t (plist-put (techo-sync--marks-kept record)",
     "                        (plist-put (techo-sync--marks-kept record) :prechecked nil))\n                       (t (plist-put (techo-sync--marks-kept record)"),
    (SYNC, 'rewrite-over-bytes-no-save-took', '          ((not (equal (plist-get record :hash) (plist-get read :hash)))\n           "its file changed since its last save: save it in Emacs")\n',
     ''),
    (SYNC, 'rewrite-recovered-as-the-feed-s', "     ((and (plist-get intent :rewrite) (equal hash (plist-get intent :after)))",
     "     ((and nil (plist-get intent :rewrite) (equal hash (plist-get intent :after)))"),
    (SYNC, 'tag-command-dropped-with-a-carrier-open', '    (when (techo-tags-bulk-ended-p record)\n      (techo-sync--tag-command-put',
     "    (when (eq (plist-get record :phase) 'finished)\n      (techo-sync--tag-command-put"),
    # M4a10: a node deleted for good is no carrier; one in the server's trash is, for an untrash brings it back.
    (SYNC, 'tag-trashed-node-s-write-not-watched', "           (and (plist-get record :write-not-found) (eq (plist-get record :state) 'dead)))\n       t))",
     "           (equal (plist-get (techo-store-head techo-sync--store (plist-get record :id)) :state) \"trashed\")\n"
     "           (and (plist-get record :write-not-found) (eq (plist-get record :state) 'dead)))\n       t))"),
    (SYNC, 'tag-re-opened-node-s-write-not-watched', "           (and (plist-get record :write-not-found) (eq (plist-get record :state) 'dead)))\n       t))",
     "           (plist-get record :write-not-found))\n       t))"),
    (SYNC, 'tag-node-gone-by-a-read-not-watched', "           (and (plist-get record :write-not-found) (eq (plist-get record :state) 'dead)))\n       t))",
     "           (plist-get record :gone)\n"
     "           (and (plist-get record :write-not-found) (eq (plist-get record :state) 'dead)))\n       t))"),
    # M4c1: the text the file held when a take is about to replace it is kept in the intent's commit, beside the
    # earlier ones; nothing but such a commit and the person's drop changes the list.  A key of the review's view acts on what it showed: the review, and the file's text.
    (SYNC, 'take-keeps-no-copy', "(copied (if took (techo-sync-with-replaced", "(copied (if nil (techo-sync-with-replaced"),
    (SYNC, 'copy-made-after-the-write',
     '(plist-put (copy-sequence copied)\n                                                          :intent intent))',
     '(plist-put (copy-sequence record)\n                                                          :intent intent))'),
    (SYNC, 'take-overwrites-the-kept-texts',
     "                 (cons (list :text text :revision revision :at time)\n                       (plist-get record :replaced))))))",
     "                 (list (list :text text :revision revision :at time))))))"),
    (SYNC, 'kept-text-dropped-by-recovery',
     "                                             (plist-put record :review nil)\n                                           record)\n",
     "                                             (plist-put record :review nil)\n"
     "                                           (plist-put record :replaced (cdr (plist-get record :replaced))))\n"),
    (SYNC, 'kept-texts-lost-at-the-hand-off', ":tag-marks :tag-rewrites :replaced)", ":tag-marks :tag-rewrites)"),
    (SYNC, 'kept-texts-lost-at-a-re-key', "                                      :replaced (plist-get old :replaced)))",
     "                                      :replaced nil))"),
    (SYNC, 'kept-texts-dropped-unasked', "                  (yes-or-no-p (format \"%s kept of %s, which",
     "                  (identity (format \"%s kept of %s, which"),
    (SYNC, 'kept-text-dropped-unseen', "(seq-difference (plist-get now :replaced) kept)", "nil"),
    (SYNC, 'view-keep-of-a-text-not-shown',
     ";; Read again here: what goes is what was shown (M4c1).\n                        (problem (or (techo-sync--unshown record read)\n",
     ";; Read again here: what goes is what was shown (M4c1).\n                        (problem (or nil\n"),
    (SYNC, 'view-key-on-a-review-not-shown', "  (cond ((not (equal (plist-get shown :review) (plist-get now :review))) 'review)\n",
     "  (cond (nil 'review)\n"),
    (SYNC, 'view-key-on-a-text-not-shown', "        ((not (equal (plist-get shown :hash) (plist-get now :hash))) 'text)))",
     "        (nil 'text)))"),
    # M4c2: techo-move changes the node it was asked on, and only where the ground did not move.
    (SYNC, 'move-found-by-point', "(now (techo-sync--move-target (plist-get node :id)))",
     "(now (techo-sync--move-target))"),
    (SYNC, 'move-over-a-changed-line', "(unless (equal (plist-get now :line) (plist-get node :line))",
     "(unless t"),
    (SYNC, 'move-into-another-node-s-text', "(when (and id (not (equal (plist-get value :id) id)))",
     "(when (and nil id (not (equal (plist-get value :id) id)))"),
    # M4c3: the list's key takes the person's buffer as it is, unsaved text and all, and runs nothing on a row
    # that changed since it was shown.  M4c4: what a pass read of a file is no event's to write from.
    (SYNC, 'list-key-rereads-a-live-buffer',
     "    (or (seq-find (lambda (buffer) (equal (buffer-file-name buffer) file)) buffers)\n",
     "    (or (find-file-noselect file)\n"),
    (SYNC, 'list-key-on-a-row-that-changed', "        (if (equal now row)\n            now\n",
     "        (if now\n            now\n"),
    (SYNC, 'event-takes-a-pass-s-kept-read',
     "(sends nil) (committed nil) (result nil) (techo-sync--file-reads nil))",
     "(sends nil) (committed nil) (result nil))"),
    # M5 G4: a record marked at rest is skipped by every pass, so a mark wrongly there keeps a person's edit
    # from going; and the version a base replaces is known as agreed, so a backup put back is not sent as an edit.
    (SYNC, 'rest-with-a-key-not-known', 'always (or (null value) (memq key techo-sync--rest-keys)))', 'always t)'),
    (SYNC, 'rest-with-an-edit-pending', '         (not (techo-sync-pending-p record))\n         (not (techo-sync--move-wanted',
     '         (not (techo-sync--move-wanted'),
    (SYNC, 'rest-with-a-link-owed', "         (not (seq-some #'techo-sync--edge-open-p (plist-get record :edges))))))", '         t)))'),
    (SYNC, 'rest-kept-from-the-record-replaced', '(and (not awake) (techo-sync--surely-at-rest-p record))',
     '(and (not awake) (techo-sync--surely-at-rest-p (or (techo-store-record store id) record)))'),
    (STORE, 'lookup-skips-a-file-not-known', 'WHERE file IS NULL OR file = ', 'WHERE file = '),
    (SYNC, 'save-skips-its-headings-of-another-file', '(techo-sync--ids-of-file truename (copy-sequence ids) (techo-sync--ids-awake))',
     '(techo-sync--ids-of-file truename (techo-sync--ids-awake))'),
    (SYNC, 'sweep-trusts-the-mark', '(list :ids (techo-store-ids techo-sync--store) :awake awake)',
     '(list :ids (techo-sync--ids-awake) :awake awake)'),
    (SYNC, 'sweep-leaves-the-mark', '(techo-sync--put-record id record t)', '(techo-sync--put-record id record)'),
    (SYNC, 'replaced-base-s-image-not-kept', "(append (techo-sync--images-or-none\n                              id record (lambda () (techo-store-record store id)))\n                             new)", 'new'),
    (SYNC, 'sweep-ends-at-a-record-that-fails', '    (error (techo-sync--log-once (concat "sweep " id)\n', '    (wrong-number-of-arguments (techo-sync--log-once (concat "sweep " id)\n'),
    (SYNC, 'claimer-skips-a-local-trash', '(techo-sync--ids-of-file name (techo-sync--ids-awake))', '(techo-sync--ids-of-file name)'),
    # M5 G5: a file not checked since the session opened takes no write of Techo's; a save made before
    # the sign-in is kept; no login is sent by an Emacs that could not keep its key.
    (SYNC, 'unchecked-file-written', '  (and (techo-sync--unchecked-ids file)\n', '  (and nil (techo-sync--unchecked-ids file)\n'),
    (SYNC, 'seam-writes-an-unchecked-file', '    (when why (signal \'techo-sync-not-checked (list why)))))', '    (ignore why)))'),
    (SYNC, 'checks-ended-early-mark-every-file', "              ('done (setq techo-sync--polls (max 1 techo-sync--polls))\n",
     "              ((and _ (guard (progn (clrhash techo-sync--unchecked) nil))) nil)\n"
     "              ('done (setq techo-sync--polls (max 1 techo-sync--polls))\n"),
    (SYNC, 'save-before-the-sign-in-not-kept', "             techo-sync--store)\n    (techo-sync--take-save buffer-file-name",
     "             techo-sync--store (techo-sync--session-key))\n    (techo-sync--take-save buffer-file-name"),
    (SYNC, 'unchecked-file-s-intent-commits', '  (or (techo-sync--check-file file)\n      (and buffers', '  (or nil\n      (and buffers'),
    (SYNC, 'unchecked-file-moved', '(problem (or (techo-sync--check-file (plist-get facts :from))', '(problem (or nil'),
    (SYNC, 'logout-leaves-a-start', '          (if (techo-sync--start-dropped)\n', '          (if nil\n'),
    (SYNC, 'login-under-a-floor', "        ((techo-sync--floor-told) 'floor)\n        ;; identity.md, step 1.", "        ;; identity.md, step 1."),
    # M5 A3: the Techo directory a session holds.
    (SYNC, 'another-account-s-tree-opens',
     "        (`(refuse other-account . ,_)\n         (signal 'techo-sync-not-open (list 'tree-account tree)))\n", ''),
    (SYNC, 'login-for-another-account-than-the-tree-s',
     "(guard (and account (not (equal named account)))))", "(guard (and nil named)))"),
    (SYNC, 'tree-lock-refused-goes-on', "    ('nil (signal 'techo-sync-not-open (list 'tree-held tree (techo-sync--held-here))))\n", "    ('nil nil)\n"),
    (SYNC, 'network-data-directory-allowed', "(`(refuse network ,type) (list 'network type))", "(`(refuse network ,_) nil)"),
    # Its guard goes: thousands left on `file-name-handler-alist' slow the suite past its time limit.
    (SYNC, 'tree-lock-kept-at-close', '        (when tree-lock (techo-tree-lock-release tree-lock))\n',
     '        (when tree-lock (techo-store--guard-remove (techo-store-lock--names tree-lock)))\n'),
    (SYNC, 'invalid-marker-opens',
     "        (`(refuse marker-invalid ,problem)\n         (signal 'techo-sync-not-open (list 'marker-invalid tree problem)))\n", ''),
    (SYNC, 'another-tree-than-the-store-s-opens', "        (when (or files (not (eq (car asking) 'adopt)))\n", '        (when files\n'),
    (SYNC, 'adopt-leaves-files-in-the-old-tree', "        (when (or files (not (eq (car asking) 'adopt)))\n",
     "        (when (not (eq (car asking) 'adopt))\n"),
    (SYNC, 'tree-lock-not-checked-before-an-event',
     '  (when (and techo-sync--tree-lock (not (techo-tree-lock-held-p techo-sync--tree-lock)))\n', '  (when nil\n'),
    (SYNC, 'first-login-takes-files-unasked', "(or `(bind-tree ,_) '(first-login))", '(or `(bind-tree ,_))'),
    (SYNC, 'empty-mount-point-bound', "      (techo-sync--tree-ask 'missing tree (cons nil (cdr asking)))))))\n", '      nil))))\n'),
    (SYNC, 'marker-not-read-again-under-the-lock',
     "          (techo-sync--tree-tried tree)\n          (techo-sync--tree-ready account asking)\n",
     '          (techo-sync--tree-tried tree)\n'),
    (SYNC, 'marker-of-another-account-met-at-the-bind-ignored',
     "      (`(other-account ,_) (signal 'techo-sync-not-open (list 'tree-account tree)))\n", '      (`(other-account ,_))\n'),
    (SYNC, 'account-file-left-with-no-marker',
     '                   (when made (ignore-errors (delete-file (techo-sync--account-file))))\n', ''),
    # The sweep deletes files.
    (SYNC, 'sweep-with-the-tree-lock-lost', '  (techo-sync--check-lock)\n  (when (techo-sync--tree-folder-p folder)\n',
     '  (when (techo-sync--tree-folder-p folder)\n'),
    (SYNC, 'sweep-follows-a-link', '        (and (equal true name)\n             (null (file-attributes (techo-tree-marker',
     '        (and true name\n             (null (file-attributes (techo-tree-marker'),
    (SYNC, 'sweep-enters-a-tree-being-bound', '(null (file-attributes (expand-file-name techo-tree-lock-name folder)))', 't'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice 0k's shell: mutation evidence",
    intro=('Mutants of the shell\'s production Elisp, [techo-note.el](../techo-note.el),\n'
           '[techo-http.el](../techo-http.el), [techo-tags.el](../techo-tags.el),\n'
           '[techo-sync.el](../techo-sync.el) and\n'
           '[techo-store.el](../techo-store.el), each run against the shell\'s ERT suites:\n'
           '[techo-tags-test.el](../test/techo-tags-test.el) (the tag core, its lists held to the\n'
           'server\'s record),\n'
           '[techo-note-test.el](../test/techo-note-test.el) (held to the Org contract\'s prototype),\n'
           '[techo-http-test.el](../test/techo-http-test.el) (url.el against a loopback server\n'
           'written in the spec),\n'
           '[techo-sync-test.el](../test/techo-sync-test.el) (the shell through a fake transport),\n'
           '[techo-sync-trace-test.el](../test/techo-sync-trace-test.el) (the sync\'s facts and values\n'
           'held to every step of the models\' named traces),\n'
           '[techo-create-trace-test.el](../test/techo-create-trace-test.el) (the create\'s, likewise),\n'
           '[techo-upload-trace-test.el](../test/techo-upload-trace-test.el) (the upload\'s, likewise) and\n'
           '[techo-feed-trace-test.el](../test/techo-feed-trace-test.el) (the feed\'s pure functions held\n'
           'to the incoming core\'s named specs for pages, heads and purges).\n'
           'No Techo server: the end-to-end run and its deliberate breakages are\n'
           '[one-note.md](one-note.md)\'s.'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-tags-test.el',
                               '-l', '{dir}/test/techo-note-test.el',
                               '-l', '{dir}/test/techo-http-test.el', '-l', '{dir}/test/techo-sync-test.el',
                               '-l', '{dir}/test/techo-sync-trace-test.el',
                               '-l', '{dir}/test/techo-create-trace-test.el',
                               '-l', '{dir}/test/techo-upload-trace-test.el',
                               '-l', '{dir}/test/techo-feed-trace-test.el',
                               '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-', timeout=900),),
    mutants=tuple(Mutant(name, path, old, new) for path, name, old, new in MUTANTS),
    root=ROOT,
    expected_survivors={
        'store-ids-unsorted': (
            'equivalent here: the order only picks which of two Notes due at once goes first, and no rule of '
            "this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own. Since "
            "M1a SQLite reads the IDs through the primary key's index, in order, with or without ORDER BY."),
        'theirs-taken-over-a-move': (
            'equivalent since M3b4b (review round 2): no review opens over a move out or stalled. '
            'Decide, which makes the reviews prose, title, tags, at, content-type and parent, runs '
            'only on a content request, and content waits while a move is out or stalled '
            '(techo-sync--due-event). The settle read reviews only after a restore, and '
            'techo-sync--restore-learned puts a move out or stalled at rest, in the same event, '
            'before the feed starts again; without a restore it never reviews (the mark is the '
            "base's, and a newer revision applies). An undo, which makes the review undone, is "
            'refused while a move is out or stalled (techo-sync-undo-problem, the mutant '
            'undo-opens-a-review-over-a-move-out). A move goes out only from a Note that may '
            'step, never one in review. A request in flight is refused earlier. The clause stays '
            'as a guard.'),
        'merge-takes-a-moved-parent': (
            'equivalent since M3b4a: a merge is made on an upload\'s record, whose file takes any parent, a '
            'move (techo-sync--move-wanted), so techo-sync--parent-moved never refuses one there; the '
            'clause stays as a backstop.'),
        'dead-stored-key-sent-again': (
            'equivalent since M1b3b: a login reads a stored key only by the user the store names, and a key '
            'marked dead is never the one named, so the check on :dead can no longer be reached with a dead '
            'key; it stays as a backstop.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
