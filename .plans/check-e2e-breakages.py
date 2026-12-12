"""Deliberate breakages of slice 0k's shell, each of which `make check-e2e` must fail (host).

Each breakage is one text change to the production Elisp in a scratch copy,
then the whole round trip against a real, disposable Techo server at the pin
(test/check-e2e.py, url.el, then curl when url.el passes). A breakage the round
trip passes fails this run: the end-to-end check would not have seen it.

Slice M1a's breakages run against the kill sweep alone (`make check-e2e-kills`,
url.el): each must fail it, so the sweep is seen to catch a restart done wrong.

    scripts/server-env python3 -B .plans/check-e2e-breakages.py [--only NAME]
"""

import os
from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
SERVER = Path(os.environ.get('TECHO_SERVER', ROOT.parent / 'techo')).resolve()
SYNC, HTTP, MACHINE = 'techo-sync.el', 'techo-http.el', 'techo-machine.el'
FILES = ('techo-machine.el', 'techo-store.el', HTTP, 'techo-note.el', SYNC, 'test/techo-e2e.el', 'test/check-e2e.py',
         '.plans/server_pin.py', '.plans/check-incoming-http.py')

BREAKAGES = (
    (SYNC, 'wrong-if-match', '(format "\\"%d\\"" (plist-get attempt :if-match))',
     '(format "\\"%d\\"" (1+ (plist-get attempt :if-match)))'),
    (SYNC, 'body-not-sent',
     "      (append `((title . ,(plist-get value :title))\n                (body . ,(plist-get value :body))\n"
     "                (content_type . ,(plist-get (plist-get record :base)",
     "      (append `((title . ,(plist-get value :title))\n"
     "                (content_type . ,(plist-get (plist-get record :base)"),
    (SYNC, 'cursor-not-advanced', '(when (> (length items) 0)', '(when nil'),
    (SYNC, 'remote-edit-to-the-wrong-file',
     '(techo-note-write file text (plist-get read :attributes))',
     '(techo-note-write (concat file ".remote") text nil)'),
    (SYNC, '412-taken-as-success', "'restored\n                      'precondition-failed))",
     "'restored\n                      'applied))"),
    (SYNC, 'request-id-not-sent', '("Techo-Request-Id" . ,(plist-get attempt :rid)))',
     '("X-Not-Techo" . ,(plist-get attempt :rid)))'),
    (SYNC, 'create-request-id-not-sent', '("Techo-Request-Id" . ,(plist-get record :rid)))',
     '("X-Not-Techo" . ,(plist-get record :rid)))'),
    (SYNC, 'probe-skipped',
     "         (token (cl-incf techo-sync--tokens)))\n    (setq record (plist-put record :live token))",
     "         (token (cl-incf techo-sync--tokens)))\n"
     "    (when (eq kind 'probe) (setq request (techo-sync-create-request record) kind 'create))\n"
     "    (setq record (plist-put record :live token))"),
    (SYNC, 'race-not-redecided',
     "     ((or (techo-sync-local-edit-p record)\n          (not (eql (plist-get record :generation)\n"
     "                    (plist-get techo-sync--feed :generation))))",
     '     (nil'),
    (SYNC, 'edited-against-the-server-value',
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :agreed)))",
     "  (let ((save (plist-get record :save)) (agreed (plist-get record :base)))"),
    (SYNC, 'stored-key-ignored',
     '         (stored (and user\n'
     '                      (techo-sync--key-read (car address) (cdr address) user)))',
     '         (stored nil)'),
    # M1r3: the restore mark.
    (SYNC, 'mark-not-sent-on-a-replace', '     (plist-get record :base-mark))))', '     nil)))'),
    (SYNC, 'mark-not-sent-on-a-create',
     "('create (techo-sync-create-request\n                              record (plist-get (techo-store-sync techo-sync--store)\n"
     "                                                :synced)))",
     "('create (techo-sync-create-request record nil))"),
    (HTTP, 'mark-never-read', '    (and (stringp mark) (string-match-p', '    (and nil (stringp mark) (string-match-p'),
    (SYNC, 'restore-not-learned', '             (techo-sync--restore-learned)))', '             (ignore)))'),
    (SYNC, 'sync-never-stalls', "  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)",
     "  (and nil (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)"),
    (SYNC, 'stall-words-changed', "showed the restore mark; every \\\n", "showed no mark; every \\\n"),
    # M1r4: a hold met by a 5xx stays held and reads its node again; without its row the Note stops.
    (MACHINE, 'held-fault-row-removed',
     '     (checking fault ((not syncing) base-mark-stale (not reading) held\n'
     '                      (not held-open) live (not own-write) (not landed-covered)\n'
     '                      (not given-up-landed) (not given-up-open)\n'
     '                      (not budget-spent) (not budget-left) (not fresh) flag-set\n'
     '                      covered) checking\n'
     '               (clear-result write-request-count send-get))\n', ''),
    (HTTP, 'bearer-not-registered', '(url-register-auth-scheme "bearer" #\'techo-http--url-no-bearer 1)', 'nil'),
    (HTTP, 'url-headers-not-unibyte', '(url-request-extra-headers (plist-get sendable :headers))',
     '(url-request-extra-headers (plist-get request :headers))'),
    (HTTP, 'curl-reads-curlrc', '(list techo-http-curl-program "-q" "--silent"',
     '(list techo-http-curl-program "--silent"'),
)

# M1a: the store. Each runs against the kill sweep alone.
KILL_BREAKAGES = (
    (SYNC, 'kills-request-out-kept-at-restart',
     "         (when (plist-get record :in-flight)\n           (techo-sync--log 'step",
     "         (when nil\n           (techo-sync--log 'step"),
    (SYNC, 'kills-cursor-replaced-at-login', "  (let ((outcome 'signed-in))\n    (unless (techo-sync-field :cursor)",
     "  (let ((outcome 'signed-in))\n    (progn"),
    (SYNC, 'kills-cursor-before-the-items',
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-sync--feed-next)))))",
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor json))\n"
     "             (techo-sync--feed-next)))))"),
    # M1c1: a write killed before its acknowledgement is acknowledged when the store opens, before any save
    # is taken; without that, the next save goes against the old base.
    (SYNC, 'kills-intent-not-recovered-at-open',
     '        (progn (techo-sync--restarted)\n               (techo-sync--recover-intents)\n',
     '        (progn (techo-sync--restarted)\n'),
)

SUITE = Suite(
    title="Slice 0k's end-to-end check: deliberate breakages",
    intro='Each breakage must fail `make check-e2e` (url.el); see one-note.md.',
    files=FILES,
    checks=(Check('check-e2e', 'script',
                  (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--transport', 'url'),
                  timeout=900),
            Check('check-e2e curl', 'script',
                  (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--transport', 'curl'),
                  timeout=900),
            Check('check-e2e kills', 'script',
                  (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--kills',
                   '--transport', 'url'),
                  timeout=1800)),
    mutants=(tuple(Mutant(name, path, old, new) for path, name, old, new in BREAKAGES)
             + tuple(Mutant(name, path, old, new, (), ('check-e2e kills',))
                     for path, name, old, new in KILL_BREAKAGES)),
    root=ROOT,
)

if __name__ == '__main__':
    main(SUITE)
