"""Mutants of slice 0k's shell, each against the shell's whole ERT suite.

The suite is the six ERT files of the shell: the Note file's projection
and the worker's write (held to the Org contract's prototype), the
transports (url.el against a loopback server written in the spec, curl as a
fake program), the shell through a fake transport, and (M1d3a, M1d3b, M1d3c)
the sync's, the create's and the upload's facts and values held to every step
of the models' named traces of them (test/traces/sync.json, create.json and
upload.json, copied with them). No Techo server:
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
TESTS = ('test/techo-note-test.el', 'test/techo-http-test.el', 'test/techo-sync-test.el',
         'test/techo-sync-trace-test.el', 'test/techo-create-trace-test.el', 'test/techo-upload-trace-test.el')
FILES = (('techo-machine.el', STORE, HTTP, NOTE, SYNC) + TESTS
         + ('.plans/body-contract.el', '.plans/org-tags.el', 'test/traces/sync.json', 'test/traces/create.json',
            'test/traces/upload.json'))
ERT = 'shell-ert'

ENROL_EVENT = '    ;; In an event, so under the lock, and before the buffer changes: a\n    ;; lock lost leaves the buffer as it was.\n    (techo-sync--event\n     (lambda ()\n       (unless (techo-sync--enrolled-p (file-truename file))\n         (techo-store-set-field techo-sync--store :enrolled\n                                (cons (file-truename file)\n                                      (techo-sync-field :enrolled))))))\n'
ENROL_INSERT = '    (unless (equal new text)\n      (let ((at (or (cl-mismatch text new) (length text))))\n        (save-excursion\n          (goto-char (1+ at))\n          (insert (substring new at (+ at (- (length new) (length text))))))))\n'

MUTANTS = (
    # The Note file: the Org contract's port, the bytes and the worker's write.
    (NOTE, 'note-at-dropped', "(list (cons 'at at))", 'nil'),
    (NOTE, 'note-title-not-trimmed', r'"[ \t\r]+" "[ \t\r]+"))', r'"[\r]+" "[\r]+"))'),
    (NOTE, 'note-techo-id-in-slice', """(dolist (key '("TECHO_ID" "TECHO_PARENT" """, """(dolist (key '("TECHO_PARENT" """),
    (NOTE, 'note-title-twice-unchecked', "(when (cdr titles) (techo-note--refuse 'title-twice))",
     "(when nil (techo-note--refuse 'title-twice))"),
    (NOTE, 'note-tags-never-written', '(unless (or (eq tags :keep) (equal tags (plist-get now :tags)))',
     '(unless (or t (eq tags :keep) (equal tags (plist-get now :tags)))'),
    (NOTE, 'note-new-title-last', "(cons (cons 'title line) elements)", "(append elements (list (cons 'title line)))"),
    (NOTE, 'note-body-clock-unchecked', "(when (assq 'local checked)", '(when nil'),
    (NOTE, 'note-enrol-no-content-type', r':TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"',
     r':TECHO_KIND: note\n:END:\n"'),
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
    (NOTE, 'note-project-kind-accepted', '((not (equal kind "note")) (techo-note--refuse \'outside-slice',
     '((not (member kind \'("note" "project"))) (techo-note--refuse \'outside-slice'),
    (NOTE, 'note-head-counted-after-it-is-reversed', '      (list :head (reverse head) :drawer drawer',
     '      (list :head (nreverse head) :drawer drawer'),
    (NOTE, 'note-enrol-comments-reversed', "(concat (apply #'concat (nreverse head))",
     "(concat (apply #'concat head)"),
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
    (SYNC, 'sync-fresh-ignored',
     "         (when (plist-get server :fresh) (add 'fresh))\n         (when (plist-get server :keeps)",
     "         (when (plist-get server :keeps)"),
    (SYNC, 'sync-resume-keeps-the-count', "(eq event 'resume))", 'nil)'),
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
    (SYNC, 'sync-server-changed-in-place', '         (server (copy-sequence server))\n', '         (server server)\n'),
    (SYNC, 'sync-attempt-without-hash', '                        :hash (plist-get old :hash)\n',
     '                        :hash nil\n'),
    (SYNC, 'sync-base-from-any-answer',
     "    (cond ((and (memq event '(created applied)) (techo-sync--own-live-p context))",
     "    (cond ((memq event '(created applied))"),
    (SYNC, 'holds-ignores-title', '(equal (plist-get save :title) (plist-get sent :title))', 't'),
    (SYNC, 'sync-pending-against-the-base',
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :agreed)))",
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :base)))"),
    (SYNC, 'sync-v7-says-4', '(logior (if milliseconds #x70 #x40)', '(logior (if milliseconds #x40 #x40)'),
    (SYNC, 'sync-cursor-bound-off-by-one', '(1+ techo-sync-cursor-bound)', 'techo-sync-cursor-bound'),
    (SYNC, 'sync-held-strictly', '(>= (plist-get base :revision) (plist-get node :revision))',
     '(> (plist-get base :revision) (plist-get node :revision))'),
    (SYNC, 'pending-not-checked', '            (not (techo-sync-pending-p record)))))', '            t)))'),
    (SYNC, 'sync-in-flight-ignored',
     '            (null (plist-get record :in-flight)) (null (plist-get record :given-up))',
     '            (null (plist-get record :given-up))'),
    (SYNC, 'sync-an-effect-unhandled', 'clear-head write-base-mark', 'write-base-mark'),
    # M1r2: a mark fact the shell does not list as computed (it never holds: the shell reads no mark).
    (SYNC, 'sync-a-mark-fact-uncomputed', 'given-up-unmarked mark-new mark-old', 'given-up-unmarked mark-old'),
    (SYNC, 'sync-create-without-if-none-match', '`(("If-None-Match" . "*") ("Techo-Request-Id"',
     '`(("Techo-Request-Id"'),
    (SYNC, 'sync-probe-asks-the-node', "('probe (techo-sync-probe-request probe))",
     "('probe (techo-sync-probe-request id))"),
    (SYNC, 'sync-echo-not-logged', '                           :echo (and (techo-sync--echo-p\n',
     '                           :echo (and nil (techo-sync--echo-p\n'),
    (SYNC, 'sync-if-match-off-by-one', '(format "\\"%d\\"" (plist-get attempt :if-match))',
     '(format "\\"%d\\"" (1+ (plist-get attempt :if-match)))'),
    (SYNC, 'sync-put-without-body',
     "      (append `((title . ,(plist-get value :title))\n                (body . ,(plist-get value :body))\n"
     "                (content_type . ,(plist-get (plist-get record :base)",
     "      (append `((title . ,(plist-get value :title))\n"
     "                (content_type . ,(plist-get (plist-get record :base)"),
    (SYNC, 'sync-412-reads-on', "('send-get (and (techo-sync--mark-read-p record) 'get))", "('send-get 'get)"),
    (SYNC, 'sync-refusal-not-given-up', "          ((and (memq event '(refused too-large)) (memq 'live facts))\n           (append",
     "          ((and (memq event '(refused-never too-large)) (memq 'live facts))\n           (append"),
    (SYNC, 'sync-stop-changes-the-state', "      (setq record (plist-put record :stopped why))",
     "      (setq record (plist-put (plist-put record :state 'stopped) :stopped why))"),
    (SYNC, 'sync-partial-save-kept', '        (cond (stop (techo-sync--stop id stop))',
     '        (cond (stop (techo-store-put-record techo-sync--store id record)\n'
     '                    (techo-sync--stop id stop))'),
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
    (SYNC, 'sync-props-change-sent', '           (not (and (equal (plist-get old :props) (plist-get value :props))',
     '           (not (or t (equal (plist-get old :props) (plist-get value :props))'),
    (SYNC, 'sync-save-clears-live', '              (t (techo-store-put-record techo-sync--store id record)\n',
     '              (t (techo-store-put-record techo-sync--store id (plist-put record :live nil))\n'),
    (SYNC, 'sync-stopped-answer-dropped',
     '          (techo-sync--commit id taken)\n          (techo-sync--log \'step "%s: an answer to a stopped Note settled: %s"',
     '          (techo-sync--log \'step "%s: an answer to a stopped Note settled: %s"'),
    (SYNC, 'sync-answer-keeps-in-flight', "  (let* ((record (plist-put (techo-sync-record id) :in-flight nil))",
     '  (let* ((record (techo-sync-record id))'),
    (SYNC, 'sync-malformed-answer-taken', "           (not (natnump (alist-get 'revision (techo-sync--json answer)))))",
     '           nil)'),
    (SYNC, 'sync-resume-keeps-the-stop', '                   (plist-put :stopped nil)\n',
     '                   (plist-put :stopped (plist-get record :stopped))\n'),
    (SYNC, 'sync-copy-replaces-the-record', '                (techo-sync--holds-id-p (plist-get same-id :file)',
     '                (and nil (techo-sync--holds-id-p (plist-get same-id :file))'),
    (SYNC, 'sync-move-is-a-new-note', "          ((and same-id (not (equal (plist-get same-id :file) truename)))\n           ;; The Note's file moved",
     "          ((and nil same-id (not (equal (plist-get same-id :file) truename)))\n           ;; The Note's file moved"),
    # The feed.
    (SYNC, 'sync-never-reads-the-node', "          (t (cons 'apply (> (or (plist-get node :snapshot) 0)",
     "          (t (cons 'apply (> (or (plist-get node :revision) 0)"),
    (SYNC, 'sync-race-not-redecided',
     "     ((or (techo-sync-local-edit-p record)\n          (not (eql (plist-get record :generation)\n"
     "                    (plist-get techo-sync--feed :generation))))",
     '     (nil'),
    (SYNC, 'sync-agreed-is-the-server-value', "  (let ((agreed (plist-get (techo-note-project text) :value)))",
     '  (let ((agreed (techo-sync--node-value (plist-get intent :node))))'),
    (SYNC, 'sync-open-buffer-unchecked', '          ((techo-note-buffers file)\n',
     '          ((and nil (techo-note-buffers file))\n'),
    (SYNC, 'sync-disk-hash-unchecked', '          ((not (equal (plist-get (techo-note-read file) :hash)',
     '          ((and nil (equal (plist-get (techo-note-read file) :hash)'),
    (SYNC, 'sync-gone-file-unnamed', '    (cond ((not (file-exists-p file))', '    (cond ((and nil (not (file-exists-p file)))'),
    (SYNC, 'sync-feed-error-swallowed', "     (error (techo-sync--feed-stop\n             (format \"an error while applying the feed: %s\"",
     "     (error (ignore\n             (format \"an error while applying the feed: %s\""),
    # Since M1c1 the record's first write before the file's is the intent's commit, so the base moves there.
    (SYNC, 'base-before-write', '(plist-put (copy-sequence record) :intent intent))',
     '(plist-put (plist-put (copy-sequence record) :base node) :intent intent))'),
    (SYNC, 'sync-unsynced-write-told-as-failed', "                (techo-note-not-synced\n",
     "                (techo-note-never-signalled\n"),
    (SYNC, 'sync-poll-wipes-the-page', '  (if (plist-get techo-sync--feed :page)\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))',
     '  (if nil\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))'),
    (SYNC, 'sync-410-unnamed', '((eql status 410)', '((eql status 4100)'),
    (SYNC, 'sync-caught-up-by-count', "        (>= (alist-get 'seq (aref items (1- (length items))))\n"
     "            (alist-get 'seq (alist-get 'latest page))))))",
     '        (< (length items) techo-sync-page-limit))))'),
    (SYNC, 'sync-cursor-not-moved', '    (when (> (length items) 0)\n      (techo-store-set-field', '    (when nil\n      (techo-store-set-field'),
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
    (SYNC, 'sync-enrol-without-hook', "    (add-hook 'after-save-hook #'techo-sync--after-save)\n    (techo-sync--log 'user \"%s is enrolled",
     "    (ignore 'after-save-hook)\n    (techo-sync--log 'user \"%s is enrolled"),
    (SYNC, 'sync-forget-keeps-the-hook', "    (unless (techo-sync-field :enrolled)\n      (remove-hook",
     "    (unless t\n      (remove-hook"),
    (SYNC, 'sync-enrol-refusal-ignored', '    (when (plist-get projected :refused)\n      (user-error "Techo: this file is not a Note',
     '    (when nil\n      (user-error "Techo: this file is not a Note'),
    (SYNC, 'sync-hook-calls-truename', '(techo-sync--take-save buffer-file-name (expand-file-name buffer-file-truename))',
     '(techo-sync--take-save buffer-file-name (file-truename buffer-file-name))'),
    (SYNC, 'sync-hook-looks-at-remote', '             (not (file-remote-p buffer-file-name))\n',
     '             t\n'),
    (SYNC, 'sync-logs-unbounded', '  (if (> (length list) techo-sync-log-size)', '  (if nil'),
    (SYNC, 'sync-log-follows-the-quoting-style', "  (let ((text (apply #'format format-string args)))",
     "  (let ((text (apply #'format-message format-string args)))"),
    (SYNC, 'sync-resume-not-autoloaded', ';;;###autoload\n(defun techo-sync-resume', '(defun techo-sync-resume'),
    # M1r3: the restore mark, read and sent; the sync; the hold, rule 1 and rule 5.
    (HTTP, 'mark-read-in-any-case', '(case-fold-search nil))\n    (and (stringp mark)',
     '(case-fold-search t))\n    (and (stringp mark)'),
    # The M1r3 review's fix round: true stops after a restore, and a held Note's own stop kept.
    (SYNC, 'sync-landed-said-unanswered', "                      ((eq (plist-get record :stage) 'fetching)\n",
     "                      ((eq (plist-get record :stage) 'never)\n"),
    (SYNC, 'sync-budget-spent-said-unanswered', '                      ((or (null answer)\n', '                      ((and nil (null answer)\n'),
    (SYNC, 'sync-why-says-nil', '(said (if answer (format "%s %s: " status code) ""))',
     '(said (format "%s %s: " status code))'),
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
    (SYNC, 'review-fanout-first-only', "  (dolist (id (techo-store-ids techo-sync--store))\n    (condition-case problem\n        (techo-sync--step id 'restore-learned)",
     "  (dolist (id (seq-take (techo-store-ids techo-sync--store) 1))\n    (condition-case problem\n        (techo-sync--step id 'restore-learned)"),
    (SYNC, 'review-asking-own-first', '  (or (plist-get (techo-sync--pending (plist-get record :given-up)) :rid)\n      (if',
     '  (or nil\n      (if'),
    (SYNC, 'review-restore-no-given-up-reset', '(mapcar (lambda (g) (plist-put (copy-sequence g) :landed nil)) given-up))',
     'given-up)'),
    (SYNC, 'review-create-unmarked-never', "(or (eq (plist-get record :machine) 'create)\n           (equal",
     '(or nil\n           (equal'),
    (SYNC, 'review-bare-final', "                   (not (and (eq (plist-get record :machine) 'create)\n                             (plist-get record :bare)",
     '                   (not (and nil\n                             (plist-get record :bare)'),
    (SYNC, 'review-given-up-unmarked-never', "                  (unless (plist-get sent :mark)\n                    (add 'given-up-unmarked)",
     "                  (unless t\n                    (add 'given-up-unmarked)"),
    # The closure over each event's facts (M1r3's fix round): `pending' is a state of `idle' alone; a fact
    # the shell computes for an event no model computes it for stops the step.
    (SYNC, 'sync-pending-in-every-state',
     "(when (and (eq (plist-get record :state) 'idle) (techo-sync-pending-p record))",
     '(when (techo-sync-pending-p record)'),
    (SYNC, 'sync-stray-facts-unchecked', '(stray (and (listp known)', '(stray (and nil (listp known)'),
    (SYNC, 'sync-echo-read-on-a-401', "(and (not (eq event 'unauthorized)) (techo-sync--echo-p answer rid)))",
     '(techo-sync--echo-p answer rid))'),
    (SYNC, 'sync-syncing-on-a-save', "(memq event '(dispatch recover resume retry recheck)))",
     "(memq event '(save dispatch recover resume retry recheck)))"),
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
    (SYNC, 'mark-restore-not-learned', '             (techo-sync--restore-learned)))', '             (ignore)))'),
    (SYNC, 'mark-as-it-was-by-revision',
     "'(:revision :kind :title :body :content-type :state :parent\n                             :tags :props)",
     "'(:revision)"),
    (SYNC, 'mark-base-mark-unwritten', "('write-base-mark (put :base-mark synced))", "('write-base-mark nil)"),
    (SYNC, 'mark-hold-unset', "('set-held (put :held t))", "('set-held nil)"),
    (SYNC, 'mark-reading-kept', "('clear-reading (put :reading nil))", "('clear-reading nil)"),
    (SYNC, 'mark-rule-1-skipped', '(when (and (null attempt) (null (plist-get record :base-mark))',
     '(when (and nil (null attempt) (null (plist-get record :base-mark))'),
    (SYNC, 'mark-base-never-stale', "      (unless (equal (plist-get record :base-mark) (plist-get sync :synced))\n",
     '      (unless t\n'),
    (SYNC, 'mark-unheld-ignored', "(when (and (null (plist-get sync :synced)) (not (plist-get record :bare)))",
     "(when (and nil (null (plist-get sync :synced)) (not (plist-get record :bare)))"),
    (SYNC, 'mark-given-up-kept-at-the-hold', "(and (eq event 'restored) (memq 'base-mark-stale facts))",
     "(and nil (eq event 'restored) (memq 'base-mark-stale facts))"),
    (SYNC, 'mark-stall-stage-unchanged', "  (cond ((eq event 'restore-learned) 'checking)\n", '  (cond\n'),
    (SYNC, 'mark-owed-sent-while-stopped', '(unless (or techo-sync--out (plist-get record :stopped)',
     '(unless (or techo-sync--out'),
    (SYNC, 'mark-feed-takes-a-new-mark', "((or (plist-get sync :suspect) (memq 'mark-new facts))",
     '((plist-get sync :suspect)'),
    (SYNC, 'mark-feed-takes-an-old-mark', "    (cond ((memq 'mark-old facts)\n           (techo-sync--feed-stop",
     "    (cond ((memq 'mark-older facts)\n           (techo-sync--feed-stop"),
    (SYNC, 'mark-handoff-base-unmarked', '           :base-mark (plist-get (techo-store-sync techo-sync--store) :synced)\n',
     '           :base-mark nil\n'),
    (SYNC, 'mark-dropped-answer-resent-at-once', '      (techo-sync--later id (techo-sync--backoff-delay',
     '      (ignore id (techo-sync--backoff-delay'),
    (SYNC, 'mark-sync-read-again-at-once', '                                              :retry-at (+ (float-time) delay)))',
     '                                              :retry-at nil))'),
    (SYNC, 'mark-sync-resume-ignored', "    (when (plist-get (techo-store-sync techo-sync--store) :stalled)\n      (techo-sync--sync-take 'resume nil)",
     "    (when nil\n      (techo-sync--sync-take 'resume nil)"),
    # M1r4: a hold met by anything but its own answers stays held and reads its node again. The shell's
    # own part (an upload's read with nothing out goes again as `recover'; a budget found spent after an
    # answer was taken says so), and the regenerated rows the hold's specs stand on.
    (SYNC, 'hold-read-not-due-again', "(and (techo-sync--mark-read-p record) 'recover)",
     "(and (techo-sync--mark-read-p record) nil)"),
    (SYNC, 'hold-budget-said-unanswered', '                           (not (or (plist-get answer :error)\n',
     '                           (and nil (or (plist-get answer :error)\n'),
    (MACHINE, 'hold-timeout-row-sends-nothing',
     '     (checking recover ((not syncing) base-mark-stale (not reading) held\n'
     '                        (not held-open) (not given-up-open) frozen\n'
     '                        (not budget-spent) flag-set covered) checking\n'
     '               (clear-result set-may-have-landed write-request-count send-get))\n',
     '     (checking recover ((not syncing) base-mark-stale (not reading) held\n'
     '                        (not held-open) (not given-up-open) frozen\n'
     '                        (not budget-spent) flag-set covered) checking\n'
     '               (clear-result set-may-have-landed write-request-count))\n'),
    (MACHINE, 'hold-create-timeout-row-removed',
     '     (checking restart ((not mark-unheld) held frozen (not fresh) flag-set\n'
     '                        covered) checking (set-may-have-landed))\n', ''),
    (MACHINE, 'hold-fault-row-removed',
     '     (checking fault ((not syncing) base-mark-stale (not reading) held\n'
     '                      (not held-open) live (not own-write) (not landed-covered)\n'
     '                      (not given-up-landed) (not given-up-open)\n'
     '                      (not budget-spent) (not budget-left) (not fresh) flag-set\n'
     '                      covered) checking\n'
     '               (clear-result write-request-count send-get))\n', ''),
    (MACHINE, 'hold-save-row-ends-the-hold',
     '     (checking save (base-mark-stale (not reading) held flag-set covered\n'
     '                     (not refused-differs)) checking\n'
     '               (write-generation write-text))\n',
     '     (checking save (base-mark-stale (not reading) held flag-set covered\n'
     '                     (not refused-differs)) checking\n'
     '               (clear-held write-generation write-text))\n'),
    (MACHINE, 'hold-second-restore-row-removed',
     '     (checking restore-learned (base-mark-stale (not reading) frozen\n'
     '                                (not budget-spent) flag-set covered) checking\n'
     '               (clear-head clear-outcome clear-result set-held write-given-up\n'
     '                write-request-count send-get))\n', ''),
    # M1a2: a new Note whose probes are lost until its budget is spent stalls, saying so, and resumes; the
    # regenerated row the lost probe stands on.
    (SYNC, 'probe-stall-said-as-a-spent-budget', "                            (eq (plist-get record :stage) 'probing))",
     "                            (eq (plist-get record :stage) 'never))"),
    (MACHINE, 'probe-lost-row-removed',
     '     (probing restart (mark-unheld (not held) frozen budget-spent fresh\n'
     '                       (not flag-set) covered may-have-landed) probing\n'
     '              (set-may-have-landed))\n', ''),
    # M1a3: a Note whose turn on the wire sends nothing leaves it to the next Note due, then to the feed's
    # page, in the same pump.
    (SYNC, 'pump-one-turn', '    (while (and (not techo-sync--out)\n',
     '    (while (and (null taken) (not techo-sync--out)\n'),
    (SYNC, 'pump-page-waits-behind-a-turn', '    (when (and (not techo-sync--out)\n',
     '    (when (and (null taken) (not techo-sync--out)\n'),
    # M1a3: two new Notes share the flag; the regenerated rows a Note freezing on a flag another Note's probe
    # set, still fresh, stands on: no mark held, and the mark held.
    (MACHINE, 'shared-flag-unmarked-row-not-fresh',
     '     (queued dispatch (mark-unheld (not syncing) (not held) (not frozen)\n'
     '                       (not budget-spent) flag-set (not covered)\n',
     '     (queued dispatch (mark-unheld (not syncing) (not held) (not frozen)\n'
     '                       (not budget-spent) (not fresh) flag-set (not covered)\n'),
    (MACHINE, 'shared-flag-marked-row-removed',
     '     (queued dispatch ((not mark-unheld) (not syncing) (not held) (not frozen)\n'
     '                       (not budget-spent) fresh flag-set (not covered)\n'
     '                       (not may-have-landed)) creating\n'
     '             (clear-flag-fresh clear-may-have-landed clear-outcome\n'
     '              clear-refusal-code clear-result set-covered set-frozen\n'
     '              set-request-id write-maker-parent write-request-count\n'
     '              write-request-ids send-create))\n', ''),
    # M1a4: an event the client raises itself with no row makes the Note wait, visibly, sending nothing;
    # each pump tries it again on new facts only; a resume clears the wait. An answer with no row stops.
    (SYNC, 'wait-every-no-row-stops',
     '     ((and (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     '     ((and nil (plist-get taken :no-row) (memq event techo-sync--client-events))\n'),
    (SYNC, 'wait-on-an-answer-too', '(memq event techo-sync--client-events))\n      (techo-sync--wait',
     't)\n      (techo-sync--wait'),
    (SYNC, 'wait-stray-fact-stops', '\n              :no-row why :facts facts)))', '\n              :facts facts)))'),
    (SYNC, 'wait-kept-after-its-step', '      (when (plist-get record :waiting)\n',
     '      (when nil\n'),
    (SYNC, 'wait-ends-only-at-its-own-event', '      (when (plist-get record :waiting)\n',
     '      (when (eq event (plist-get (plist-get record :waiting) :event))\n'),
    (SYNC, 'wait-said-every-time', "(techo-sync--log (if again 'step 'wait)", "(techo-sync--log (if nil 'step 'wait)"),
    (SYNC, 'wait-never-said', "(techo-sync--log (if again 'step 'wait)", "(techo-sync--log (if t 'step 'wait)"),
    (SYNC, 'wait-unmarked', '     (plist-put record :waiting\n', '     (plist-put record :not-waiting\n'),
    (SYNC, 'wait-context-keeps-the-sync', 'unless (eq key :sync) append (list key value)',
     'unless nil append (list key value)'),
    (SYNC, 'wait-tried-on-the-same-facts', '    (and waiting (techo-sync--may-step-p record)\n         (not (equal',
     '    (and waiting (techo-sync--may-step-p record)\n         (or t (equal'),
    (SYNC, 'wait-never-tried-again', '    (and waiting (techo-sync--may-step-p record)\n         (not (equal',
     '    (and nil waiting (techo-sync--may-step-p record)\n         (not (equal'),
    (SYNC, 'wait-due-as-before', '  (and (techo-sync--may-step-p record) (not (plist-get record :waiting))\n',
     '  (and (techo-sync--may-step-p record)\n'),
    (SYNC, 'wait-takes-no-turn-after-a-try',
     '            (when (plist-get (techo-sync-record id) :waiting)\n'
     '              (techo-sync--try-again id))\n'
     '            (unless techo-sync--out\n'
     '              (techo-sync--turn id)))',
     '            (if (plist-get (techo-sync-record id) :waiting)\n'
     '                (techo-sync--try-again id)\n'
     '              (techo-sync--turn id)))'),
    (SYNC, 'wait-owe-sends-at-once', '(plist-get record :stopped) (plist-get record :waiting)\n                (null techo-sync--key)',
     '(plist-get record :stopped)\n                (null techo-sync--key)'),
    (SYNC, 'wait-owed-sent-by-the-pump', '       (not (plist-get record :stopped)) (not (plist-get record :waiting))))',
     '       (not (plist-get record :stopped))))'),
    (SYNC, 'wait-kept-by-a-resume', '                   (plist-put :waiting nil)))\n    (when stalled',
     '                   (plist-put :waiting (plist-get record :waiting))))\n    (when stalled'),
    # M1a5: a Note still probing, its probe not settled and nothing in doubt, meets a flag another Note set;
    # the regenerated row no longer asks for a send in doubt.
    (MACHINE, 'unsettled-probe-row-asks-for-doubt',
     '     (probing dispatch ((not mark-unheld) (not syncing) (not held) frozen\n'
     '                        (not budget-spent) (not fresh) flag-set covered)\n'
     '              creating\n',
     '     (probing dispatch ((not mark-unheld) (not syncing) (not held) frozen\n'
     '                        (not budget-spent) (not fresh) flag-set covered\n'
     '                        may-have-landed) creating\n'),
    # M1d3b2: four combinations where the Note waited (or stopped), each a named run of the create model now;
    # the regenerated rows the shell takes there, each put back as it was or removed.
    (MACHINE, 'waited-lost-probes-flag-set-row-not-flag-set',
     '     (creating dispatch (mark-unheld (not syncing) (not held) frozen\n'
     '                         budget-spent fresh covered may-have-landed) stalled\n'
     '               (set-result set-stage))\n',
     '     (creating dispatch (mark-unheld (not syncing) (not held) frozen\n'
     '                         budget-spent fresh (not flag-set) covered\n'
     '                         may-have-landed) stalled (set-result set-stage))\n'),
    (MACHINE, 'waited-refused-create-at-its-budget-row-removed',
     '     (creating fault ((not syncing) (not held) bare (not asked-held)\n'
     '                      (not no-node) live (not own-write) (not covered)\n'
     '                      (not may-have-landed) (not may-have-applied)\n'
     '                      (not given-up-open) holds-frozen) creating\n'
     '               (clear-may-have-landed))\n', ''),
    (MACHINE, 'waited-restart-on-a-flag-set-since-row-removed',
     '     (creating restart ((not mark-unheld) (not held) frozen budget-spent\n'
     '                        (not fresh) flag-set (not covered) may-have-landed)\n'
     '               creating\n'
     '               (set-may-have-landed))\n', ''),
    (MACHINE, 'waited-fresh-clear-flag-in-doubt-row-not-in-doubt',
     '     (creating dispatch ((not mark-unheld) (not syncing) (not held) frozen\n'
     '                         (not budget-spent) fresh (not flag-set) covered)\n'
     '               creating\n',
     '     (creating dispatch ((not mark-unheld) (not syncing) (not held) frozen\n'
     '                         (not budget-spent) fresh (not flag-set) covered\n'
     '                         (not may-have-landed)) creating\n'),
    # M1b1: the login's checks. Plain http: off this machine (I9); the store is one account's; a fresh key
    # not kept is revoked or named (I5); the key goes to no other address (I6).
    (SYNC, 'plain-http-login-goes', "    (cond (problem (techo-sync--log 'user \"Not logged in: %s.\" problem)",
     "    (cond (nil (techo-sync--log 'user \"Not logged in: %s.\" problem)"),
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
    (SYNC, 'sign-in-not-bound-to-its-address', "      (setq techo-sync--key key techo-sync--key-server techo-sync-server)",
     "      (setq techo-sync--key key)"),
    # M1b2: the key's life. A 401 ends the key for good (I12); the next key revokes what was left;
    # logout (I4); the keys listed and revoked; rotation (I7).
    (SYNC, 'a-401-keeps-the-key',
     "      (when (and session (eql (plist-get answer :status) 401))\n        (techo-sync--key-refused))\n", ''),
    (SYNC, 'refused-key-stays-in-the-store', "    (techo-sync--event #'techo-sync--key-dead)\n", ''),
    (SYNC, 'dead-key-not-left-for-revoking', "    (when user (techo-sync--leave-for-revoking user))\n", ''),
    (SYNC, 'dead-stored-key-sent-again',
     "                      (not (member (car stored) (techo-sync-field :dead)))\n", ''),
    (SYNC, 'login-while-signed-in', "          ((techo-sync--session-key)\n           (techo-sync--log 'user \"Already logged in.\")",
     "          (nil\n           (techo-sync--log 'user \"Already logged in.\")"),
    (SYNC, 'owed-request-past-the-hold', "                (null techo-sync--key) techo-sync--hold", "                (null techo-sync--key)"),
    (SYNC, 'command-sends-with-no-key',
     "          ((not (or key (techo-sync--session-key))) '(:error signed-out))\n", ''),
    (SYNC, 'busy-rotation-tries-the-old-secret', "               ((eq (plist-get answer :error) 'busy) 'busy)\n", ''),
    (SYNC, 'login-reads-any-key',
     "(techo-sync--key-read (car address) (cdr address) user)))",
     "(techo-sync--key-read (car address) (cdr address))))"),
    (SYNC, 'refused-stored-key-not-left', "           (techo-sync--leave-for-revoking (car stored))\n", ''),
    (SYNC, 'left-keys-not-revoked', "      (techo-sync--revoke-left key)\n", ''),
    (SYNC, 'unanswered-revoke-forgotten', "(when (or own (memq status '(200 404))", "(when (or own status"),
    (SYNC, 'unknown-key-stays-left', "(when (or own (memq status '(200 404))", "(when (or own (memq status '(200))"),
    (SYNC, 'own-key-revoked-by-a-login',
     "           (status (and (not own) (techo-sync-account-id-p id)", "           (status (and (techo-sync-account-id-p id)"),
    (SYNC, 'replaced-key-not-left', "       (when (and old (not (equal old user)))", "       (when nil"),
    (SYNC, 'login-does-not-resume', "      (techo-sync--event #'techo-sync--resume-refused)\n", ''),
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
    (SYNC, 'lost-rotation-not-tried', "               (t (techo-sync--try-old-secret)))))", "               (t 'unknown))))"),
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
    (SYNC, 'login-wait-unkept-not-said', '            (when techo-data-directory\n              (techo-sync--log \'user "The login\'s wait is kept for this session \\\nonly: `techo-data-directory\' is %s."\n                               (techo-sync-data-dir-refusal techo-data-directory)))',
     '            nil'),
    (SYNC, 'login-wait-not-told', "          (progn (techo-sync--log-login-wait address) 'waiting)",
     "          'waiting"),
    (SYNC, 'login-wait-seconds-not-told', "                ((and (eq outcome 'rate-limited) (techo-sync--login-wait address))\n                 (techo-sync--log-login-wait address))\n",
     ''),
    (SYNC, 'retry-after-zero-waits', '         (and (> seconds 0) (min seconds techo-sync-login-wait-most)))))',
     '         (min seconds techo-sync-login-wait-most))))'),
    (SYNC, 'retry-after-not-capped', '         (and (> seconds 0) (min seconds techo-sync-login-wait-most)))))',
     '         (and (> seconds 0) seconds))))'),
    (SYNC, 'retry-after-any-text', '       (string-match-p "\\\\`[0-9]\\\\{1,9\\\\}\\\\\'" value)\n',
     ''),
    (SYNC, 'data-dir-remote-allowed', "  (cond ((file-remote-p data) 'remote)\n        ((let ((dir (file-name-as-directory (file-truename data))) (found nil))",
     '  (cond ((let ((dir (file-name-as-directory (file-truename data))) (found nil))'),
    (SYNC, 'data-dir-marker-above-missed', "               (setq dir (and up (not (equal up dir)) up))))\n           found)\n         'synced)))",
     "               (ignore up) (setq dir nil)))\n           found)\n         'synced)))"),
    (SYNC, 'data-dir-dropbox-missed', '(defconst techo-sync-sync-markers \'(".stfolder" ".dropbox")',
     '(defconst techo-sync-sync-markers \'(".stfolder")'),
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
    (SYNC, 'poll-opens-nothing', '  (techo-sync--open)\n  (techo-sync--recover-intents)\n  (if (plist-get techo-sync--feed :page)',
     '  (if (plist-get techo-sync--feed :page)'),
    (SYNC, 'data-dir-unchecked-at-open', "          (when refusal\n            (signal 'techo-sync-not-open (list 'data-dir refusal)))",
     "          (when nil\n            (signal 'techo-sync-not-open (list 'data-dir refusal)))"),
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
     '        (techo-store-put-record techo-sync--store id\n'
     '                                (plist-put (copy-sequence record) :intent intent))\n', ''),
    (SYNC, 'intent-before-and-after-swapped',
     "(list :before (plist-get read :hash)\n                           :after (secure-hash",
     "(list :after (plist-get read :hash)\n                           :before (secure-hash"),
    (SYNC, 'intent-without-its-mark',
     "                           :mark (plist-get (techo-store-sync techo-sync--store)\n"
     "                                            :synced)))\n             (receipt nil))",
     "                           :mark nil))\n             (receipt nil))"),
    (SYNC, 'recovery-labels-the-base-with-the-mark-now',
     '                   (plist-put :base-mark (plist-get intent :mark))',
     '                   (plist-put :base-mark\n'
     '                              (plist-get (techo-store-sync techo-sync--store) :synced))'),
    (SYNC, 'acknowledgement-keeps-the-intent',
     '                   (plist-put :agreed-hash hash)\n                   (plist-put :intent nil)))))',
     '                   (plist-put :agreed-hash hash)))))'),
    (SYNC, 'unsynced-write-agreed',
     'the next poll tries again" (file-name-nondirectory file)))\n                 nil)',
     'the next poll tries again" (file-name-nondirectory file)))\n                 (nth 2 problem))'),
    (SYNC, 'recovery-not-at-open',
     '        (progn (techo-sync--restarted)\n               (techo-sync--recover-intents)\n',
     '        (progn (techo-sync--restarted)\n'),
    (SYNC, 'recovery-not-at-poll',
     '  (techo-sync--open)\n  (techo-sync--recover-intents)\n  (if (plist-get techo-sync--feed :page)',
     '  (techo-sync--open)\n  (if (plist-get techo-sync--feed :page)'),
    (SYNC, 'recovery-retires-nothing', '     ((equal hash (plist-get intent :before))\n',
     '     ((and nil (equal hash (plist-get intent :before)))\n'),
    (SYNC, 'recovery-acknowledges-nothing', '     ((equal hash (plist-get intent :after))\n',
     '     ((and nil (equal hash (plist-get intent :after)))\n'),
    (SYNC, 'recovery-acknowledges-a-failed-sync',
     '                     nil))\n        (techo-sync--acknowledge id record intent (plist-get read :text) hash)',
     '                     t))\n        (techo-sync--acknowledge id record intent (plist-get read :text) hash)'),
    (SYNC, 'recovery-syncs-the-directory-alone', '(list real (file-name-directory real))',
     '(list (file-name-directory real))'),
    (SYNC, 'recovery-syncs-beside-the-link', "(let ((real (file-truename file)))\n                  (funcall",
     "(let ((real file))\n                  (funcall"),
    (SYNC, 'leftovers-beside-the-link',
     '(if (file-remote-p file) file (file-truename file))', 'file'),
    (SYNC, 'recovery-without-the-lock',
     '         (name (techo-sync--name record)))\n    (techo-sync--check-lock)\n',
     '         (name (techo-sync--name record)))\n'),
    (SYNC, 'recovery-takes-a-lost-lock-as-a-failure',
     "          (techo-sync-not-open (signal (car problem) (cdr problem)))\n"
     "          (error (techo-sync--log 'user \"%s: the write of the server's version \\\n",
     "          (error (techo-sync--log 'user \"%s: the write of the server's version \\\n"),
    (SYNC, 'recovery-stops-at-a-failure',
     "          (error (techo-sync--log 'user \"%s: the write of the server's version \\\n",
     "          (wrong-number-of-arguments (techo-sync--log 'user \"%s: the write of the server's version \\\n"),
    (SYNC, 'recovery-drops-silently',
     "      (techo-sync--log 'user \"%s changed after Techo began to write the server's \\\n"
     "version into it: that write is dropped\" name)",
     '      (ignore name)'),
    (SYNC, 'recovery-keeps-a-changed-intent',
     "      (techo-store-put-record techo-sync--store id (plist-put record :intent nil))\n"
     "      (techo-sync--log 'user \"%s changed after",
     "      (techo-sync--log 'user \"%s changed after"),
    (SYNC, 'restart-names-an-intended-file', '         (not (plist-get record :intent))\n', ''),
    (SYNC, 'intent-told-as-a-change',
     "          ((plist-get record :intent)\n           (format \"a write of the server's version",
     "          ((and nil (plist-get record :intent))\n           (format \"a write of the server's version"),
    (SYNC, 'leftovers-not-removed', '               (techo-sync--remove-leftovers)\n', ''),
    (SYNC, 'leftovers-of-any-type',
     '(when (string-prefix-p "-" (file-attribute-modes (file-attributes file)))', '(when t'),
    (SYNC, 'leftovers-through-a-link',
     '(when (string-prefix-p "-" (file-attribute-modes (file-attributes file)))', '(when (file-regular-p file)'),
    (SYNC, 'leftovers-in-a-remote-directory', '      (unless (file-remote-p dir)\n', '      (unless nil\n'),
    (SYNC, 'leftover-failure-escapes',
     "            (error (techo-sync--log 'step \"%s, left by a write cut short, was not \\\n",
     "            (wrong-number-of-arguments (techo-sync--log 'step \"%s, left by a write cut short, was not \\\n"),
    (SYNC, 'leftover-unreadable-directory-escapes',
     "                        (error (techo-sync--log 'step \"%s was not searched for \\\n",
     "                        (wrong-number-of-arguments (techo-sync--log 'step \"%s was not searched for \\\n"),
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
    (SYNC, 'blocked-unchecked-before-the-read',
     '(problem (or (techo-sync--file-problem record)\n                      (techo-sync--write-problem id record))))',
     '(problem (techo-sync--file-problem record)))'),
    (SYNC, 'blocked-unchecked-before-the-intent',
     '(problem (or (techo-sync--file-problem record)\n                      (techo-sync--write-problem id record)))\n'
     '         (read',
     '(problem (techo-sync--file-problem record))\n         (read'),
    (SYNC, 'blocked-not-kept',
     '      (techo-store-put-record techo-sync--store id\n'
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
    (SYNC, 'acknowledgement-keeps-the-block', '                   (plist-put :blocked nil)\n', ''),
    (SYNC, 'blocked-not-named-at-the-open',
     "         (when (plist-get record :blocked)\n           (techo-sync--log 'user",
     "         (when nil\n           (techo-sync--log 'user"),
    (SYNC, 'blocked-words-without-the-reason', '(format "%s %s [%s]: %s, then poll again"',
     '(format "%s %s%.0s: %s, then poll again"'),
    (SYNC, 'auto-save-unchecked', '         (auto-save (techo-note-newer-auto-save file)))',
     '         (auto-save nil))'),
    (SYNC, 'auto-save-told-before-the-block',
     '    (cond (reason (techo-sync--blocked-words file reason))\n          (auto-save',
     '    (cond ((and (not auto-save) reason) (techo-sync--blocked-words file reason))\n          (auto-save'),
    (SYNC, 'auto-save-kept-as-a-block', '         (reason (techo-note-blocked file))\n',
     "         (reason (or (techo-note-blocked file)\n"
     "                     (and (techo-note-newer-auto-save file) 'file-auto-saved)))\n"),
    # M1d2: a create being sent stalls at the models' budget, every request of the frozen create counted, its probe
    # included; the stall names that count; the backoff between resends doubles with it. The shell's cap is gone.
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
    (SYNC, 'trace-create-flag-set-read-as-fresh',
     "         (when (plist-get server :keeps) (add 'flag-set))\n         (when (plist-get record :covered) (add 'covered))\n"
     "         (when (plist-get record :may-have-landed)",
     "         (when (plist-get server :fresh) (add 'flag-set))\n         (when (plist-get record :covered) (add 'covered))\n"
     "         (when (plist-get record :may-have-landed)"),
    (SYNC, 'trace-create-stage-fact-from-the-state', """('resume (add (intern (format "stage-%s" (plist-get record :stage)))))""",
     """('resume (add (intern (format "stage-%s" (plist-get record :state)))))"""),
    (SYNC, 'trace-create-budget-left-one-late', "(when (< sends (1- techo-sync-attempt-budget)) (add 'budget-left))",
     "(when (< sends techo-sync-attempt-budget) (add 'budget-left))"),
    (SYNC, 'trace-create-503-may-have-applied',
     "         (when (memq (plist-get answer :status) '(500 504))\n           (add 'may-have-applied))",
     "         (when (memq (plist-get answer :status) '(500 503 504))\n           (add 'may-have-applied))"),
    (SYNC, 'trace-create-mark-none-without-a-restore',
     "(when (and (eq event 'restored) (null mark)) (push 'mark-none facts))", "(when (null mark) (push 'mark-none facts))"),
    (SYNC, 'trace-create-no-node-for-any-head', "(when (eq (plist-get record :head) 'none) (add 'no-node))",
     "(when (plist-get record :head) (add 'no-node))"),
    (SYNC, 'trace-create-own-without-a-frozen-create', "(when (and frozen rid (equal sent rid)) (add 'own))",
     "(when (and rid (equal sent rid)) (add 'own))"),
    (SYNC, 'trace-create-adopts-any-revision', "(eql (plist-get head :revision) 1)", "(natnump (plist-get head :revision))"),
    (SYNC, 'trace-create-other-open-always',
     "(when (cl-find-if (lambda (g) (not (equal (plist-get g :rid)\n"
     "                                                      (plist-get (car open) :rid))))\n                              open)",
     "(when open"),
    (SYNC, 'trace-create-count-kept-at-a-quiet-step', "                      0)))\n      ;; A given-up request is kept",
     "                      (or (plist-get old :sends) 0))))\n      ;; A given-up request is kept"),
    (SYNC, 'trace-create-ids-forgotten',
     "(put :ids (append (plist-get old :ids)\n                             (list (techo-sync--need context :rid-new)))))",
     "(put :ids (list (techo-sync--need context :rid-new))))"),
    (SYNC, 'trace-create-frozen-from-the-context', "('set-frozen (put :frozen (plist-get old :save))",
     "('set-frozen (put :frozen (plist-get context :value))"),
    (SYNC, 'trace-create-final-412-outcome-unnamed',
     "((and (eq event 'precondition-failed) (memq 'live facts))\n           (cons sent 'never))",
     "((and (eq event 'precondition-failed) (memq 'live facts))\n           (cons sent nil))"),
    (SYNC, 'trace-create-given-up-uncovered',
     "                               :covered (plist-get record :covered)\n                               :landed nil))))",
     "                               :covered nil\n                               :landed nil))))"),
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
    (SYNC, 'trace-create-replay-base-without-the-body',
     "(plist-put (techo-sync--node (alist-get 'node json)) :body\n                      (plist-get (techo-sync--sent record) :body)))",
     "(techo-sync--node (alist-get 'node json)))"),
    (SYNC, 'trace-create-flag-set-unwritten', "('set-flag (setq server (plist-put server :keeps t)))",
     "('set-flag (setq server (plist-put server :keeps (plist-get server :keeps))))"),
    (SYNC, 'trace-create-sent-unmarked-unwritten', "('set-sent-unmarked (put :bare t))", "('set-sent-unmarked (put :bare nil))"),
    (SYNC, 'trace-create-unmarked-for-a-marked-412', "(and (eq event 'restored) (null (techo-http-mark answer))\n       (or",
     "(and (eq event 'restored)\n       (or"),
    # M1d3b's review: a head with the outcome known reads as Decide; the set-aside judgement, taken out of the
    # answer's handler; a node as the shell keeps it, built from the answer.
    (SYNC, 'trace-create-decide-never-reached', "(cond (outcome (add 'outcome-known) (add 'undecided))",
     "(cond (nil (add 'outcome-known) (add 'undecided))"),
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
    # M1d3b's review: a head is adopted only as the create made it, and while the save still holds it.
    (SYNC, 'create-adopt-ignores-the-body', "         (equal (plist-get head :body) (plist-get frozen :body))\n",
     "         t\n"),
    (SYNC, 'create-adopt-ignores-the-title', "         (equal (plist-get head :title) (plist-get frozen :title))\n",
     "         t\n"),
    (SYNC, 'create-adopt-ignores-the-state', "         (equal (plist-get head :state) \"active\")\n", "         t\n"),
    (SYNC, 'create-adopt-without-the-save',
     "                          (techo-sync--holds save frozen)\n                          (techo-sync--create-agrees-p record node))",
     "                          (techo-sync--create-agrees-p record node))"),
    # M1d3c: the upload's facts and values, held to every step of the models' named traces
    # (test/techo-upload-trace-test.el); one per fact family and value helper, written for that file.
    # The upload's facts: those every event reads.
    (SYNC, 'trace-upload-flag-set-read-as-fresh',
     "      (when (plist-get server :keeps) (add 'flag-set))\n      (when (plist-get record :covered) (add 'covered))\n      (unless",
     "      (when (plist-get server :fresh) (add 'flag-set))\n      (when (plist-get record :covered) (add 'covered))\n      (unless"),
    (SYNC, 'trace-upload-covered-forgotten',
     "      (when (plist-get record :covered) (add 'covered))\n      (unless (equal (plist-get record :base-mark)",
     "      (unless (equal (plist-get record :base-mark)"),
    (SYNC, 'trace-upload-held-forgotten',
     "      (when (plist-get record :held) (add 'held))\n      (when (plist-get record :reading) (add 'reading))",
     "      (when (plist-get record :reading) (add 'reading))"),
    (SYNC, 'trace-upload-reading-forgotten', "      (when (plist-get record :reading) (add 'reading))\n", ''),
    # A save; a send falling due; a timeout; a resume; a restore learnt.
    (SYNC, 'trace-upload-refused-differs-on-the-old-save',
     '(after (plist-put (copy-sequence save) key (plist-get new key))))', '(after save))'),
    (SYNC, 'trace-upload-ack-kept-never', "(when (and (eq event 'save-tags) (plist-get record :tag-ack)",
     "(when (and nil (eq event 'save-tags) (plist-get record :tag-ack)"),
    (SYNC, 'trace-upload-dispatch-fresh-ignored',
     "         (when (plist-get server :fresh) (add 'fresh))\n         (when (and (null attempt) (null (plist-get record :base-mark))",
     "         (when (and (null attempt) (null (plist-get record :base-mark))"),
    (SYNC, 'trace-upload-recover-frozen-never', "        ('recover\n         (when attempt (add 'frozen))",
     "        ('recover\n         (when nil (add 'frozen))"),
    (SYNC, 'trace-upload-recover-settle-dropped', "         (cond ((eq (plist-get record :state) 'looking)\n                (dolist (fact (techo-sync--settle-facts",
     "         (cond ((and nil (eq (plist-get record :state) 'looking))\n                (dolist (fact (techo-sync--settle-facts"),
    (SYNC, 'trace-upload-recover-budget-ignored', "               (budget (add 'budget-spent))))\n        ('resume",
     "               (nil (add 'budget-spent))))\n        ('resume"),
    (SYNC, 'trace-upload-resume-settles-on-the-old-count', "                          (plist-get record :may-have-landed) 0))",
     "                          (plist-get record :may-have-landed)))"),
    (SYNC, 'trace-upload-restore-budget-ignored',
     "         (when attempt (add 'frozen))\n         (when budget (add 'budget-spent)))\n        ((guard answer)",
     "         (when attempt (add 'frozen)))\n        ((guard answer)"),
    # An answer's facts.
    (SYNC, 'trace-upload-live-in-any-state',
     "      (when (and attempt (techo-sync--live-p record context)\n                 (memq (plist-get record :state)\n"
     "                       '(waiting checking fetching probing looking)))",
     "      (when (and attempt (techo-sync--live-p record context))"),
    (SYNC, 'trace-upload-200-to-a-put-unnamed', "                          ((eq kind 'put) 'applied)))",
     "                          ((eq kind 'create) 'applied)))"),
    (SYNC, 'trace-upload-unmarked-for-a-stale-base',
     '           (equal (plist-get record :base-mark) (plist-get sync :synced)))))', '           t)))'),
    (SYNC, 'trace-upload-503-may-have-applied', "(when (memq (plist-get answer :status) '(500 504)) (add 'may-have-applied))",
     "(when (memq (plist-get answer :status) '(500 503 504)) (add 'may-have-applied))"),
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
    (SYNC, 'trace-upload-given-up-covered-ignored', "(when (plist-get given :covered) (add 'given-up-covered))", 'nil'),
    (SYNC, 'trace-upload-maker-in-any-state',
     "              (when (and (memq (plist-get record :state) '(merging review handoff))\n                         outcome (equal (car outcome) sent))",
     "              (when (and outcome (equal (car outcome) sent))"),
    (SYNC, 'trace-upload-no-news-strictly-below', '(when (or (and base r (<= r (plist-get base :revision)))',
     '(when (or (and base r (< r (plist-get base :revision)))'),
    (SYNC, 'trace-upload-at-revision-always', "(when (eql (plist-get node :revision) r) (add 'at-revision))", "(add 'at-revision)"),
    (SYNC, 'trace-upload-unresolved-review-never', "              (when (eq (plist-get record :result) 'unresolved)\n",
     '              (when nil\n'),
    (SYNC, 'trace-upload-refusal-cleared-by-its-id-alone',
     "                                 (or (equal (plist-get refused :rid) sent)\n                                     (techo-sync--at-base-p save node ack)))",
     "                                 (equal (plist-get refused :rid) sent))"),
    (SYNC, 'trace-upload-at-rest-refusal-stands-never', '                  (when (and kept version\n',
     '                  (when (and nil kept version\n'),
    (SYNC, 'trace-upload-holds-attempt-always',
     "        (when (and attempt (techo-sync--holds save (plist-get attempt :value)))\n          (add 'holds-attempt))",
     "        (when attempt\n          (add 'holds-attempt))"),
    (SYNC, 'trace-upload-landed-covered-ignored', "            (when (plist-get landed :covered) (add 'landed-covered))))", '            nil))'),
    (SYNC, 'trace-upload-answer-landed-includes-unknown',
     '        (let ((landed (cl-find-if (lambda (g) (natnump (plist-get g :landed)))',
     '        (let ((landed (cl-find-if (lambda (g) (plist-get g :landed))'),
    # Rule 9's settle.
    (SYNC, 'trace-upload-settle-budget-ignored',
     "      (when (and attempt (>= sends techo-sync-attempt-budget)) (add 'budget-spent))\n      (cond ((cl-some",
     "      (cond ((cl-some"),
    (SYNC, 'trace-upload-settle-unknown-is-landed', "      (cond ((cl-some (lambda (g) (natnump (plist-get g :landed))) given-up)",
     "      (cond ((cl-some (lambda (g) (plist-get g :landed)) given-up)"),
    (SYNC, 'trace-upload-settle-held-open-never', "            ((and held (null outcome)) (add 'held-open))",
     "            ((and nil held (null outcome)) (add 'held-open))"),
    (SYNC, 'trace-upload-settle-unknown-is-none', "            (given-up (add 'given-up-unknown))", "            (nil (add 'given-up-unknown))"),
    (SYNC, 'trace-upload-held-never-of-any-outcome', "                           (equal outcome (cons (plist-get attempt :rid) 'never)))",
     '                           outcome)'),
    (SYNC, 'trace-upload-true-base-needs-every-send-answered', '                     ((or outcome (not unresolved))\n',
     '                     ((not unresolved)\n'),
    # The reads' facts: the head, a fault, a lookup.
    (SYNC, 'trace-upload-head-acknowledgment-unread',
     "      (when (and (eq event 'head) attempt\n                 (techo-sync--holds-tags-otherwise",
     "      (when (and nil (eq event 'head) attempt\n                 (techo-sync--holds-tags-otherwise"),
    (SYNC, 'trace-upload-fault-while-looking-unsettled',
     "       ((and (eq event 'fault) (eq state 'looking))\n        (settle given-up (plist-get record :head)))",
     "       ((and nil (eq event 'fault) (eq state 'looking))\n        (settle given-up (plist-get record :head)))"),
    (SYNC, 'trace-upload-probe-budget-left-one-late', "             (< sends (1- techo-sync-attempt-budget)))\n        (add 'budget-left)",
     "             (< sends techo-sync-attempt-budget))\n        (add 'budget-left)"),
    (SYNC, 'trace-upload-probe-fresh-ignored', "        (add 'budget-left)\n        (when (plist-get server :fresh) (add 'fresh)))",
     "        (add 'budget-left))"),
    (SYNC, 'trace-upload-asked-held-with-an-id-to-ask', '             (null (techo-sync--pending given-up)))\n        ;; Rule 5',
     '             t)\n        ;; Rule 5'),
    (SYNC, 'trace-upload-marked-without-a-mark', "           (when (plist-get attempt :mark)\n             (add 'marked)",
     "           (when t\n             (add 'marked)"),
    (SYNC, 'trace-upload-lookup-budget-ignored',
     "                  (if (null (techo-sync--answer-node event json)) (add 'purged)\n                    (when budget (add 'budget-spent)))\n                (settle",
     "                  (if (null (techo-sync--answer-node event json)) (add 'purged)\n                    nil)\n                (settle"),
    (SYNC, 'trace-upload-unknown-id-kept-asked', "           collect (if (equal (plist-get g :rid) (plist-get asked :rid))\n",
     '           collect (if nil\n'),
    (SYNC, 'trace-upload-covered-unknown-id-kept',
     '           unless (and covered (equal (plist-get g :rid) (plist-get asked :rid)))\n', ''),
    # The upload's values.
    (SYNC, 'trace-upload-freeze-if-match-unread', "                        :if-match (plist-get (plist-get old :base) :revision)\n",
     '                        :if-match nil\n'),
    (SYNC, 'trace-upload-freeze-mark-is-the-synced', '                        :mark (or (plist-get old :base-mark) synced)\n',
     '                        :mark synced\n'),
    (SYNC, 'trace-upload-freeze-forgets-the-node-as-it-was', '                        :was (plist-get old :base)))))',
     '                        :was nil))))'),
    (SYNC, 'trace-upload-generation-not-counted', "('write-generation (put :generation (1+ (or (plist-get old :generation) 0))))",
     "('write-generation (put :generation 1))"),
    (SYNC, 'trace-upload-title-saved-as-the-body', "('write-title (setq record (techo-sync--save-field record context :title)))",
     "('write-title (setq record (techo-sync--save-field record context :body)))"),
    (SYNC, 'trace-upload-rule-1-put-counted-afresh',
     "                                    (and (memq 'set-attempt effects)\n                                         (not (eq event 'head)))",
     "                                    (memq 'set-attempt effects)"),
    (SYNC, 'trace-upload-rule-1-base-unread', "        ('head (techo-sync--node json))\n        ('not-so-far (plist-get record :head))))))",
     "        ('head nil)\n        ('not-so-far (plist-get record :head))))))"),
    (SYNC, 'trace-upload-rule-5-base-unread', "        ('not-so-far (plist-get record :head))))))", "        ('not-so-far nil)))))"),
    (SYNC, 'trace-upload-found-at-revision-1', "           (cons sent (if (eq (plist-get record :machine) 'create) 1\n",
     '           (cons sent (if t 1\n'),
    (SYNC, 'trace-upload-given-up-without-its-if-match',
     '                               :if-match (plist-get (plist-get record :attempt)\n                                                    :if-match)\n',
     '                               :if-match nil\n'),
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
    (SYNC, 'trace-upload-rule-1-read-unmarked', "('set-reading (put :reading t))", "('set-reading nil)"),
    (SYNC, 'trace-upload-covered-never-cleared', "('clear-covered (put :covered nil))", "('clear-covered nil)"),
    (SYNC, 'trace-upload-flag-never-cleared', "('clear-flag (setq server (plist-put server :keeps nil)))", "('clear-flag nil)"),
    (SYNC, 'trace-upload-attempt-never-cleared', "('clear-attempt (put :attempt nil))", "('clear-attempt nil)"),
    (SYNC, 'trace-upload-head-never-cleared', "('clear-head (put :head nil))", "('clear-head nil)"),
    (SYNC, 'trace-upload-landing-never-in-doubt', "('set-may-have-landed (put :may-have-landed t))", "('set-may-have-landed nil)"),
    # M1d3c's review: a judgement the decide exception once excused, a value the landing exception once excused,
    # three guards held by direct specs now, and the drop of a given-up request's record with its ID.
    (SYNC, 'trace-upload-as-it-was-undecided', "(add 'as-it-was)\n                        (add 'undecided)))",
     "(progn (add 'as-it-was) (add 'undecided))\n                        (add 'undecided)))"),
    (SYNC, 'trace-upload-own-replay-past-r-outcome-unwritten',
     "    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))\n           (cons sent (alist-get 'revision json)))",
     "    (cond ((and (memq event '(created applied replayed)) (memq 'own facts)\n"
     "                (or (not (eq event 'replayed)) (memq 'at-revision facts)))\n           (cons sent (alist-get 'revision json)))"),
    (SYNC, 'trace-upload-rule-1-budget-ignored', "        (when (plist-get server :fresh) (add 'fresh))\n        (when budget (add 'budget-spent)))",
     "        (when (plist-get server :fresh) (add 'fresh)))"),
    (SYNC, 'trace-upload-replay-past-r-budget-ignored',
     "                  (when budget (add 'budget-spent)))))))\n        (when (and attempt (techo-sync--holds save",
     "                  nil)))))\n        (when (and attempt (techo-sync--holds save"),
    (SYNC, 'trace-upload-stall-stage-after-a-412', "        ((memq event '(precondition-failed revision)) 'checking)",
     "        ((memq event '(precondition-failed revision)) 'waiting)"),
    (SYNC, 'kept-outlives-its-id', "      (when (plist-get record :kept)\n        (let ((rids", "      (when nil\n        (let ((rids"),
    # M1d6: a save that only reorders the tags keeps the acknowledgment held, as the models' `save_tags' does.
    (SYNC, 'reorder-drops-the-acknowledgment', "                  (put :tag-ack (plist-get old :tag-ack)))",
     "                  (put :tag-ack nil))"),
    # Only with `ack-kept': no row writes `set-tag-ack' on a tag save without it, so only a pure spec meets this.
    (SYNC, 'reorder-keeps-the-acknowledgment-without-ack-kept',
     "(cond ((and (eq event 'save-tags) (memq 'ack-kept facts))", "(cond ((eq event 'save-tags)"),
    # The regenerated rows a reorder after the create's hand-off stands on (no covered mark there): the
    # flag set, the row put back as it was; the flag clear, the row removed.
    (MACHINE, 'reorder-after-the-hand-off-row-needs-covered',
     '     (idle save-tags ((not base-mark-stale) (not reading) (not held) flag-set\n'
     '                      (not refused-differs) ack-kept) idle\n',
     '     (idle save-tags ((not base-mark-stale) (not reading) (not held) flag-set\n'
     '                      covered (not refused-differs) ack-kept) idle\n'),
    (MACHINE, 'reorder-after-the-hand-off-flag-clear-row-removed',
     '     (idle save-tags ((not base-mark-stale) (not reading) (not held)\n'
     '                      (not flag-set) (not covered) (not refused-differs)\n'
     '                      ack-kept) idle\n'
     '           (set-tag-ack write-generation write-tags))\n', ''),
    # The regenerated rows a reorder with an acknowledgment held stands on while a request is out, while
    # Refused, and in a hold: each removed, or its behaviour changed.
    (MACHINE, 'reorder-while-a-put-is-out-row-drops-the-acknowledgment',
     '                         flag-set (not refused-differs) ack-kept) waiting\n'
     '              (set-tag-ack write-generation write-tags))\n',
     '                         flag-set (not refused-differs) ack-kept) waiting\n'
     '              (clear-tag-ack write-generation write-tags))\n'),
    (MACHINE, 'reorder-while-a-put-is-out-flag-clear-row-removed',
     '     (waiting save-tags ((not base-mark-stale) (not reading) (not held)\n'
     '                         (not flag-set) (not covered) (not refused-differs)\n'
     '                         ack-kept) waiting\n'
     '              (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-while-held-reading-the-node-row-removed',
     '     (checking save-tags (base-mark-stale (not reading) held flag-set covered\n'
     '                          (not refused-differs) ack-kept) checking\n'
     '               (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-while-held-looking-row-drops-the-acknowledgment',
     '                         (not refused-differs) ack-kept) looking\n'
     '              (set-tag-ack write-generation write-tags))\n',
     '                         (not refused-differs) ack-kept) looking\n'
     '              (clear-tag-ack write-generation write-tags))\n'),
    (MACHINE, 'reorder-while-refused-row-leaves-refused',
     '                         flag-set (not refused-differs) ack-kept) refused\n',
     '                         flag-set (not refused-differs) ack-kept) idle\n'),
    (MACHINE, 'reorder-while-refused-flag-clear-row-removed',
     '     (refused save-tags ((not base-mark-stale) (not reading) (not held)\n'
     '                         (not flag-set) (not covered) (not refused-differs)\n'
     '                         ack-kept) refused\n'
     '              (set-tag-ack write-generation write-tags))\n', ''),
    # The rows a reorder stands on with the base read before the mark synced to (a restore learnt, or the first
    # mark met since the hand-off), during rule 1's read, and with the flag set after an uncovered request.
    (MACHINE, 'reorder-after-a-restore-learnt-row-removed',
     '     (idle save-tags (base-mark-stale (not reading) (not held) flag-set\n'
     '                      (not refused-differs) ack-kept) idle\n'
     '           (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-while-a-put-is-out-after-a-restore-row-drops-the-acknowledgment',
     '                         covered (not refused-differs) ack-kept) waiting\n'
     '              (set-tag-ack write-generation write-tags))\n',
     '                         covered (not refused-differs) ack-kept) waiting\n'
     '              (clear-tag-ack write-generation write-tags))\n'),
    (MACHINE, 'reorder-while-a-put-is-out-row-needs-covered',
     '                         flag-set (not refused-differs) ack-kept) waiting\n',
     '                         flag-set covered (not refused-differs) ack-kept) waiting\n'),
    (MACHINE, 'reorder-while-reading-the-node-row-removed',
     '     (checking save-tags (base-mark-stale reading (not held) flag-set covered\n'
     '                          (not refused-differs) ack-kept) checking\n'
     '               (set-tag-ack write-generation write-tags))\n', ''),
    (MACHINE, 'reorder-while-refused-row-needs-covered',
     '                         flag-set (not refused-differs) ack-kept) refused\n',
     '                         flag-set covered (not refused-differs) ack-kept) refused\n'),
    # M2a1a: a Note that cannot take a change holds only itself. Its record keeps the highest revision known to
    # wait and why (`:behind'), under the lock, committed only when it changes and before the page's cursor; the
    # person is told when the words change; the feed goes on. Each poll judges a Note behind again, reads the ready
    # ones once before the page (a kept poll's after its page), and passes over one no longer behind. A base that
    # reaches the revision settles it: a step's, an acknowledgement's; the hand-off carries it. A node null or a
    # read's 404 marks the Note gone, under the lock, and a gone Note is neither tried nor given its items; link
    # items are passed over; an op the guide does not list still stops the whole feed.
    (SYNC, 'behind-not-kept',
     '        (techo-store-put-record techo-sync--store id (plist-put record :behind behind)))',
     '        (ignore id))'),
    (SYNC, 'behind-stops-the-feed',
     "      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)",
     "      (techo-sync--feed-stop why)\n      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)"),
    (SYNC, 'behind-item-stops-the-feed', "              ('behind (techo-sync--fall-behind\n",
     "              ('behind (setq done t) (techo-sync--feed-stop (cdr action)) (ignore\n"),
    (SYNC, 'behind-before-the-read-ends-the-page',
     '    (cond (problem (techo-sync--fall-behind id (plist-get node :revision) problem)\n                   nil)',
     '    (cond (problem (techo-sync--fall-behind id (plist-get node :revision) problem)\n                   t)'),
    (SYNC, 'behind-read-does-not-go-on', '    (techo-sync--feed-go-on)))', '    nil))'),
    (SYNC, 'behind-revision-not-the-highest',
     '(max (or revision 0) (or (plist-get behind :revision) 0)\n                                 (or tried 0))',
     '(or revision (plist-get behind :revision) tried)'),
    (SYNC, 'behind-failed-read-forgets-its-revision', '           id revision\n', '           id nil\n'),
    (SYNC, 'behind-kept-without-the-lock',
     '      (unless (equal behind old)\n        (unless techo-sync--in-event (techo-sync--check-lock))\n',
     '      (unless (equal behind old)\n'),
    (SYNC, 'behind-written-every-time', '      (unless (equal behind old)\n', '      (progn\n'),
    (SYNC, 'behind-told-every-time', "(if (equal why (plist-get old :why)) 'step 'user)", "'user"),
    (SYNC, 'behind-words-not-said', '(let ((record (and techo-sync--store (techo-sync--record-of-file file))))',
     '(let ((record nil))'),
    (SYNC, 'catch-up-never-judged', '  (techo-sync--judge-behind)\n  (techo-sync--pump))', '  (techo-sync--pump))'),
    (SYNC, 'catch-up-not-judged-first', '                  (if why\n                      (techo-sync--fall-behind id nil why)',
     '                  (if nil\n                      (techo-sync--fall-behind id nil why)'),
    (SYNC, 'catch-up-never-read', '    (if id\n        (techo-sync--read-node id', '    (if nil\n        (techo-sync--read-node id'),
    # The review's mE: only a forgotten Note passed over, not one caught up since the judge.
    (SYNC, 'catch-up-reads-a-note-no-longer-behind', '        (when (techo-sync-catch-up-p record)\n          (let ((hold',
     '        (when record\n          (let ((hold'),
    (SYNC, 'catch-up-dropped-by-a-kept-poll', '                :catch-up (plist-get techo-sync--feed :catch-up)))',
     '                :catch-up nil))'),
    (SYNC, 'catch-up-read-without-its-generation',
     '          (setq techo-sync--feed (plist-put techo-sync--feed :generation generation))',
     '          (ignore generation)'),
    (SYNC, 'behind-never-settled',
     '    (if (and behind (>= (or (plist-get (plist-get record :base) :revision) 0)',
     '    (if (and nil behind (>= (or (plist-get (plist-get record :base) :revision) 0)'),
    (SYNC, 'behind-settled-only-past-the-revision',
     '    (if (and behind (>= (or (plist-get (plist-get record :base) :revision) 0)',
     '    (if (and behind (> (or (plist-get (plist-get record :base) :revision) 0)'),
    (SYNC, 'behind-not-settled-by-an-acknowledgement',
     '                   (plist-put :base (plist-get intent :node))\n                   (techo-sync-behind-settled)\n',
     '                   (plist-put :base (plist-get intent :node))\n'),
    (SYNC, 'behind-not-settled-by-a-step', '    (list (techo-sync-behind-settled record) server (nreverse sends))))',
     '    (list record server (nreverse sends))))'),
    (SYNC, 'behind-not-carried-at-the-hand-off', "      (cl-loop for key in '(:behind :gone)",
     "      (cl-loop for key in '(:gone)"),
    (SYNC, 'gone-not-kept', '      (techo-store-put-record techo-sync--store id (plist-put record :gone why))',
     '      (ignore id)'),
    (SYNC, 'gone-kept-without-the-lock',
     '    (when record\n      (techo-sync--check-lock)\n      (techo-store-put-record techo-sync--store id (plist-put record :gone why))',
     '    (when record\n      (techo-store-put-record techo-sync--store id (plist-put record :gone why))'),
    (SYNC, 'gone-still-tried', '  (and (plist-get record :behind) (not (plist-get record :gone))))',
     '  (plist-get record :behind))'),
    (SYNC, 'gone-given-its-items', "          ((plist-get record :gone)\n           (if node",
     "          ((and nil (plist-get record :gone))\n           (if node"),
    (SYNC, 'deleted-node-stops-the-feed', '           (cons \'gone (format "its node was deleted on the server (%s)" op)))',
     '           (cons \'stop (format "its node was deleted on the server (%s)" op)))'),
    (SYNC, 'read-404-not-gone', '         ((eql status 404)\n', '         ((eql status 4040)\n'),
    (SYNC, 'link-not-passed-over', "          ((member op '(\"link\" \"unlink\"))\n", "          ((member op '(\"unlink\"))\n"),
    (SYNC, 'unlink-not-passed-over', "          ((member op '(\"link\" \"unlink\"))\n", "          ((member op '(\"link\"))\n"),
    (SYNC, 'unknown-op-holds-only-its-note', '(cons \'stop (format "an op the guide does not list: %s" op)))',
     '(cons \'behind (format "an op the guide does not list: %s" op)))'),
    # M2a1a, round two (the review): a gone Note comes back when an item shows its node alive, under the lock; a
    # cause only a read shows keeps that read's revision (`:tried'), and the poll reads it no more till a newer
    # one waits; an error judging one Note, or a file it cannot read, holds only that Note; a read the server
    # did not answer (none, 401, 429, 5xx) pauses the feed, the Note not behind and the cursor not kept; the
    # Note's own hold is judged again just before a catch-up read and after any read; a Note forgotten while
    # its read is out is passed over. The review's mA, mB, mC (mE is catch-up-reads-a-note-no-longer-behind).
    (SYNC, 'gone-never-lifted', "           (if node '(back . \"its node is on the server again\")",
     "           (if nil '(back . \"its node is on the server again\")"),
    (SYNC, 'gone-lift-not-kept', '    (techo-store-put-record techo-sync--store id (plist-put record :gone nil))',
     '    (ignore id record)'),
    (SYNC, 'gone-lifted-without-the-lock',
     '    (techo-sync--check-lock)\n    (techo-store-put-record techo-sync--store id (plist-put record :gone nil))',
     '    (techo-store-put-record techo-sync--store id (plist-put record :gone nil))'),
    (SYNC, 'tried-not-kept', '            (and tried (list :tried tried)))))', '            nil)))'),
    (SYNC, 'tried-ignored-by-the-judge', '          (when (techo-sync-catch-up-p record)',
     '          (when (techo-sync-behind-p record)'),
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
    (SYNC, 'read-pause-commits-the-cursor',
     '    (setq techo-sync--feed nil)\n    (techo-sync--log \'user "the read of %s got no answer',
     '    (techo-sync--feed-go-on)\n    (techo-sync--log \'user "the read of %s got no answer'),
    (SYNC, 'late-hold-unchecked-before-the-read',
     '          (let ((hold (techo-sync-note-hold (techo-sync--conflict-settled record))))',
     '          (let ((hold nil))'),
    (SYNC, 'late-hold-keeps-a-settled-conflict',
     '          (let ((hold (techo-sync-note-hold (techo-sync--conflict-settled record))))',
     '          (let ((hold (techo-sync-note-hold record)))'),
    (SYNC, 'late-hold-unchecked-at-the-write', '     ((techo-sync-note-hold record)\n',
     '     ((and nil (techo-sync-note-hold record))\n'),
    (SYNC, 'forgotten-read-stops-the-feed',
     '         ((null record)\n          (techo-sync--log \'step "%s, read for the feed, is no longer synced" id))\n', ''),
    (SYNC, 'judge-ignores-the-notes-hold', '                       (why (or (techo-sync-note-hold record)\n',
     '                       (why (or nil\n'),
    (SYNC, 'judge-keeps-a-settled-conflict', '                (let* ((record (techo-sync--conflict-settled record))\n',
     '                (let* ((record record)\n'),
    (SYNC, 'catch-up-writes-an-archived-note',
     '     (problem (techo-sync--fall-behind id (plist-get node :revision) problem))\n'
     '     ((not (and (equal (plist-get node :state) (plist-get base :state))',
     '     (problem (techo-sync--fall-behind id (plist-get node :revision) problem))\n'
     '     ((not (or t (equal (plist-get node :state) (plist-get base :state))'),
    # M2a1a, round three (the second review): a catch-up read the server did not answer leaves the Note as it
    # was and asks the page, the rest of the catch-up dropped (a 401 still pauses); a conflict settled outside
    # an event checks the lock; a catch-up read goes only to a Note still to be read; and three guards the
    # review found unheld: no store open goes up out of the judge, a Note back is taken as not gone, and a
    # Note falls behind at its item's node's revision.
    (SYNC, 'catch-up-unanswered-pauses', '          (if (or (eql status 401) (plist-get techo-sync--feed :page))',
     '          (if t'),
    (SYNC, 'catch-up-unanswered-keeps-the-rest', '    (setq techo-sync--feed (plist-put techo-sync--feed :catch-up nil))\n',
     ''),
    (SYNC, 'catch-up-401-not-a-pause', '(or (eql status 401) (plist-get techo-sync--feed :page))',
     '(plist-get techo-sync--feed :page)'),
    (SYNC, 'conflict-settled-without-the-lock',
     '          (unless techo-sync--in-event (techo-sync--check-lock))\n'
     '          (techo-store-put-record techo-sync--store (plist-get record :id)',
     '          (techo-store-put-record techo-sync--store (plist-get record :id)'),
    (SYNC, 'catch-up-reads-a-note-a-read-just-tried', '        (when (techo-sync-catch-up-p record)\n          (let ((hold',
     '        (when (techo-sync-behind-p record)\n          (let ((hold'),
    (SYNC, 'judge-swallows-not-open',
     '              (techo-sync-not-open (signal (car problem) (cdr problem)))\n'
     '              (error (techo-sync--fall-behind\n',
     '              (error (techo-sync--fall-behind\n'),
    (SYNC, 'back-taken-as-gone', '                            item (plist-put (copy-sequence record) :gone nil))))',
     '                            item record)))'),
    (SYNC, 'behind-at-the-items-revision',
     "                        id (alist-get 'revision (alist-get 'node item)) (cdr action)))",
     "                        id (alist-get 'revision item) (cdr action)))"),
    # The store (M1a: SQLite). Its own rules are check-store-mutations.py's; these three keep what the
    # shell puts, the sync record it starts from, and the order of its Notes.
    (STORE, 'store-record-not-replaced', 'ON CONFLICT (id) DO UPDATE SET record = excluded.record"',
     'ON CONFLICT (id) DO NOTHING"'),
    (STORE, 'store-fresh-sync-shared', '(copy-sequence techo-store-fresh-sync)', 'techo-store-fresh-sync'),
    (STORE, 'store-ids-unsorted', '"SELECT id FROM records ORDER BY id"', '"SELECT id FROM records"'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice 0k's shell: mutation evidence",
    intro=('Mutants of the shell\'s production Elisp, [techo-note.el](../techo-note.el),\n'
           '[techo-http.el](../techo-http.el), [techo-sync.el](../techo-sync.el) and\n'
           '[techo-store.el](../techo-store.el), each run against the shell\'s ERT suites:\n'
           '[techo-note-test.el](../test/techo-note-test.el) (held to the Org contract\'s prototype),\n'
           '[techo-http-test.el](../test/techo-http-test.el) (url.el against a loopback server\n'
           'written in the spec),\n'
           '[techo-sync-test.el](../test/techo-sync-test.el) (the shell through a fake transport),\n'
           '[techo-sync-trace-test.el](../test/techo-sync-trace-test.el) (the sync\'s facts and values\n'
           'held to every step of the models\' named traces),\n'
           '[techo-create-trace-test.el](../test/techo-create-trace-test.el) (the create\'s, likewise) and\n'
           '[techo-upload-trace-test.el](../test/techo-upload-trace-test.el) (the upload\'s, likewise).\n'
           'No Techo server: the end-to-end run and its deliberate breakages are\n'
           '[one-note.md](one-note.md)\'s.'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-note-test.el',
                               '-l', '{dir}/test/techo-http-test.el', '-l', '{dir}/test/techo-sync-test.el',
                               '-l', '{dir}/test/techo-sync-trace-test.el',
                               '-l', '{dir}/test/techo-create-trace-test.el',
                               '-l', '{dir}/test/techo-upload-trace-test.el',
                               '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-'),),
    mutants=tuple(Mutant(name, path, old, new) for path, name, old, new in MUTANTS),
    root=ROOT,
    expected_survivors={
        'store-ids-unsorted': (
            'equivalent here: the order only picks which of two Notes due at once goes first, and no rule of '
            "this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own. Since "
            "M1a SQLite reads the IDs through the primary key's index, in order, with or without ORDER BY."),
        'dead-stored-key-sent-again': (
            'equivalent since M1b3b: a login reads a stored key only by the user the store names, and a key '
            'marked dead is never the one named, so the check on :dead can no longer be reached with a dead '
            'key; it stays as a backstop.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
