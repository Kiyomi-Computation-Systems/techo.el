"""Mutants of slice 0k's shell, each against the shell's whole ERT suite.

The suite is the three ERT files of the shell: the Note file's projection
and the worker's write (held to the Org contract's prototype), the
transports (url.el against a loopback server written in the spec, curl as a
fake program), and the shell through a fake transport. No Techo server:
the end-to-end run is `make check-e2e`, and its own breakages are
check-e2e-breakages.py. Mutants were written against the code, one guard
or one value each, before the run showed which spec each fails.
"""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
NOTE, HTTP, SYNC, STORE = 'techo-note.el', 'techo-http.el', 'techo-sync.el', 'techo-store.el'
TESTS = ('test/techo-note-test.el', 'test/techo-http-test.el', 'test/techo-sync-test.el')
FILES = ('techo-machine.el', STORE, HTTP, NOTE, SYNC) + TESTS + ('.plans/body-contract.el', '.plans/org-tags.el')
ERT = 'shell-ert'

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
     "                       (equal (buffer-local-value 'buffer-file-number buffer)\n"
     "                              identity))))))",
     '(equal name file))))'),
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
    # The shell: answers, facts, effects.
    (SYNC, 'sync-412-is-a-refusal', "(412 'precondition-failed)", "(412 'refused)"),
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
    (SYNC, 'sync-server-changed-in-place', '         (server (copy-sequence server))\n', '         (server server)\n'),
    (SYNC, 'sync-attempt-without-hash', '                               :hash (plist-get old :hash))))',
     '                               :hash nil)))'),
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
    (SYNC, 'sync-a-mark-fact-uncomputed', 'stage-looking mark-new mark-old', 'stage-looking mark-old'),
    (SYNC, 'sync-create-without-if-none-match', '`(("If-None-Match" . "*") ("Techo-Request-Id"',
     '`(("Techo-Request-Id"'),
    (SYNC, 'sync-probe-asks-the-node', "('probe (techo-sync-probe-request probe))",
     "('probe (techo-sync-probe-request id))"),
    (SYNC, 'sync-echo-not-logged', '                           :echo (and (techo-sync--echo-p\n',
     '                           :echo (and nil (techo-sync--echo-p\n'),
    (SYNC, 'sync-if-match-off-by-one', '(format "\\"%d\\"" (plist-get attempt :if-match))',
     '(format "\\"%d\\"" (1+ (plist-get attempt :if-match)))'),
    (SYNC, 'sync-put-without-body',
     "     (append `((title . ,(plist-get value :title))\n               (body . ,(plist-get value :body))\n"
     "               (content_type . ,(plist-get (plist-get record :base)",
     "     (append `((title . ,(plist-get value :title))\n"
     "               (content_type . ,(plist-get (plist-get record :base)"),
    (SYNC, 'sync-412-reads-on', "((memq (car sends) '(send-probe send-create send-put))",
     "((memq (car sends) '(send-probe send-create send-put send-get))"),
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
    (SYNC, 'sync-no-resend-cap', '(if (and (eq kind \'create) (> resends techo-sync-create-resends))',
     '(if nil'),
    (SYNC, 'sync-no-backoff', '                                     (plist-put record :retry-at\n',
     '                                     (plist-put record :no-retry-at\n'),
    (SYNC, 'sync-budget-spent-late',
     '         (budget (and attempt (>= sends techo-sync-attempt-budget)))\n         (answer',
     '         (budget (and attempt (> sends techo-sync-attempt-budget)))\n         (answer'),
    (SYNC, 'sync-stall-reason-ignored', "('stalled (cond ((eq (plist-get record :result) 'unauthorized)",
     "('stalled (cond (nil"),
    (SYNC, 'sync-create-budget-the-attempt-budget',
     "      (> (or (plist-get record :create-sends) 0) techo-sync-create-resends)",
     "      (>= sends techo-sync-attempt-budget)"),
    (SYNC, 'sync-create-stall-reason-the-attempt-budget', "                       (format \"the create got no answer after %d sends; \\",
     "                       (format \"the create got no answer after %d requests; \\"),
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
    (SYNC, 'sync-resume-keeps-the-stop', '                                          (plist-put :stopped nil)',
     '                                          (plist-put :stopped (plist-get record :stopped))'),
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
    (SYNC, 'sync-agreed-is-the-server-value', "          (let ((agreed (plist-get (techo-note-project text) :value)))",
     '          (let ((agreed (techo-sync--node-value node)))'),
    (SYNC, 'sync-open-buffer-unchecked', '          ((techo-note-buffers file)\n',
     '          ((and nil (techo-note-buffers file))\n'),
    (SYNC, 'sync-disk-hash-unchecked', '          ((not (equal (plist-get (techo-note-read file) :hash)',
     '          ((and nil (equal (plist-get (techo-note-read file) :hash)'),
    (SYNC, 'sync-gone-file-unnamed', '    (cond ((not (file-exists-p file))', '    (cond ((and nil (not (file-exists-p file)))'),
    (SYNC, 'sync-feed-error-swallowed', "     (error (techo-sync--feed-stop\n             (format \"an error while applying the feed: %s\"",
     "     (error (ignore\n             (format \"an error while applying the feed: %s\""),
    (SYNC, 'base-before-write', "     (t\n      (let* ((text (plist-get injected :text))",
     "     (t\n      (techo-store-put-record techo-sync--store id (plist-put (copy-sequence record) :base node))\n"
     "      (let* ((text (plist-get injected :text))"),
    (SYNC, 'sync-unsynced-write-not-agreed', "                        (techo-note-not-synced\n",
     "                        (techo-note-never-signalled\n"),
    (SYNC, 'sync-poll-wipes-the-page', '  (if (plist-get techo-sync--feed :page)\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))',
     '  (if nil\n      (setq techo-sync--feed (plist-put techo-sync--feed :again t))'),
    (SYNC, 'sync-410-unnamed', '((eql status 410)', '((eql status 4100)'),
    (SYNC, 'sync-caught-up-by-count', "        (>= (alist-get 'seq (aref items (1- (length items))))\n"
     "            (alist-get 'seq (alist-get 'latest page))))))",
     '        (< (length items) techo-sync-page-limit))))'),
    (SYNC, 'sync-cursor-not-moved', '    (when (> (length items) 0)\n      (techo-store-set-field', '    (when nil\n      (techo-store-set-field'),
    # Login, enrolment, the session.
    (SYNC, 'sync-key-under-the-account', '((not (techo-sync--key-save (car address) (cdr address) key-id key))',
     '((not (techo-sync--key-save (car address) (cdr address) account key))'),
    (SYNC, 'sync-forgets-every-cached-secret', '    (auth-source-forget (list :host host :port port))',
     '    (auth-source-forget-all-cached)'),
    (SYNC, 'sync-stored-key-ignored', '         (stored (techo-sync--key-read (car address) (cdr address)))',
     '         (stored nil)'),
    (SYNC, 'sync-refused-key-is-lost', "     ((and stored (not (eq account 'refused)))", '     (stored'),
    (SYNC, 'sync-wrong-password-lost', """(401 (if (equal code "invalid_credentials") 'credentials 'lost))""", "(401 'lost)"),
    (SYNC, 'sync-enrol-without-hook', "    (add-hook 'after-save-hook #'techo-sync--after-save)\n    (techo-sync--log 'user \"%s is enrolled",
     "    (ignore 'after-save-hook)\n    (techo-sync--log 'user \"%s is enrolled"),
    (SYNC, 'sync-forget-keeps-the-hook', "    (unless (techo-sync-field :enrolled)\n      (remove-hook",
     "    (unless t\n      (remove-hook"),
    (SYNC, 'sync-enrol-refusal-ignored', '    (when (plist-get projected :refused)\n      (user-error "Techo: this file is not a Note',
     '    (when nil\n      (user-error "Techo: this file is not a Note'),
    (SYNC, 'sync-hook-calls-truename', '             (techo-sync--enrolled-p (expand-file-name buffer-file-truename)))',
     '             (techo-sync--enrolled-p (file-truename buffer-file-name)))'),
    (SYNC, 'sync-hook-looks-at-remote', '             (not (file-remote-p buffer-file-name))\n',
     '             t\n'),
    (SYNC, 'sync-logs-unbounded', '  (if (> (length list) techo-sync-log-size)', '  (if nil'),
    (SYNC, 'sync-resume-not-autoloaded', ';;;###autoload\n(defun techo-sync-resume', '(defun techo-sync-resume'),
    # Round 5 of the M1r2 review: a fact no Note holds here, negated by a row the shell takes, unlisted.
    (SYNC, 'sync-absent-fact-unlisted', "  '((create asked-held no-node)\n", "  '((create asked-held)\n"),
    # The store.
    (STORE, 'store-record-not-copied', '(copy-sequence (gethash id (techo-store-records store))))',
     '(gethash id (techo-store-records store)))'),
    (STORE, 'store-ids-unsorted', "(sort (hash-table-keys (techo-store-records store)) #'string<))",
     '(hash-table-keys (techo-store-records store)))'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice 0k's shell: mutation evidence",
    intro=('Mutants of the shell\'s production Elisp, [techo-note.el](../techo-note.el),\n'
           '[techo-http.el](../techo-http.el), [techo-sync.el](../techo-sync.el) and\n'
           '[techo-store.el](../techo-store.el), each run against the shell\'s ERT suites:\n'
           '[techo-note-test.el](../test/techo-note-test.el) (held to the Org contract\'s prototype),\n'
           '[techo-http-test.el](../test/techo-http-test.el) (url.el against a loopback server\n'
           'written in the spec) and\n'
           '[techo-sync-test.el](../test/techo-sync-test.el) (the shell through a fake transport).\n'
           'No Techo server: the end-to-end run and its deliberate breakages are\n'
           '[one-note.md](one-note.md)\'s.'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-note-test.el',
                               '-l', '{dir}/test/techo-http-test.el', '-l', '{dir}/test/techo-sync-test.el',
                               '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-'),),
    mutants=tuple(Mutant(name, path, old, new) for path, name, old, new in MUTANTS),
    root=ROOT,
    expected_survivors={
        'store-ids-unsorted': (
            'equivalent here: the order only picks which of two Notes due at once goes first, and no rule of '
            "this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own."),
        'sync-no-resend-cap': (
            "equivalent since M1r2's round 2: the create table's budget row now stalls every create, covered "
            'or not, and the shell counts that budget in the same resends, so the table stalls the Note '
            'before this cap would stop it; the cap stays as a backstop.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
