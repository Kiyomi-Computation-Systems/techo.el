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
SYNC, HTTP, MACHINE, STORE = 'techo-sync.el', 'techo-http.el', 'techo-machine.el', 'techo-store.el'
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
    (SYNC, 'cursor-not-advanced', '(if (> (length items) 0)', '(if nil'),
    (SYNC, 'remote-edit-to-the-wrong-file',
     '                     (car buffers) file text (plist-get read :attributes)',
     '                     (car buffers) (concat file ".remote") text nil'),
    (SYNC, '412-taken-as-success', "'restored\n                      'precondition-failed))",
     "'restored\n                      'applied))"),
    (SYNC, 'request-id-not-sent', '("Techo-Request-Id" . ,(plist-get attempt :rid)))',
     '("X-Not-Techo" . ,(plist-get attempt :rid)))'),
    (SYNC, 'create-request-id-not-sent', '("Techo-Request-Id" . ,(plist-get record :rid)))',
     '("X-Not-Techo" . ,(plist-get record :rid)))'),
    (SYNC, 'race-not-redecided',
     "     ((and (not took)\n           (or (techo-sync-local-edit-p record)\n"
     "               (not (eql (plist-get record :generation)\n"
     "                         (plist-get techo-sync--feed :generation)))))",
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
    (SYNC, 'restore-not-learned', '             (techo-sync--restore-learned)\n', '             (ignore)\n'),
    (SYNC, 'sync-never-stalls', "  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)",
     "  (and nil (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)"),
    (SYNC, 'stall-words-changed', "showed the restore mark; every \\\n", "showed no mark; every \\\n"),
    # M1r4: a hold met by a 5xx stays held and reads its node again; without its row the Note stops.
    (MACHINE, 'held-fault-row-removed',
     '     (checking fault ((not syncing) base-mark-stale held (not held-open) live\n'
     '                      (not own-write) (not given-up-landed) (not given-up-open)\n'
     '                      (not budget-spent)) checking\n'
     '               (clear-result write-request-count send-get))\n', ''),
    # Rule 2: a client that holds no mark reads one before its first write.  A new store
    # that starts out believing it holds a mark it never read sends its first create with it.
    (STORE, 'first-write-before-the-mark-is-read',
     "'(:synced nil :left nil :suspect :unshown :sends 0 :round 1 :stalled nil)",
     "'(:synced \"00000000000000ff\" :left nil :suspect nil :sends 0 :round 1 :stalled nil)"),
    (HTTP, 'bearer-not-registered', '(url-register-auth-scheme "bearer" #\'techo-http--url-no-bearer 1)', 'nil'),
    (HTTP, 'url-headers-not-unibyte', '(url-request-extra-headers (plist-get sendable :headers))',
     '(url-request-extra-headers (plist-get request :headers))'),
    (HTTP, 'curl-reads-curlrc', '(list techo-http-curl-program "-q" "--silent"',
     '(list techo-http-curl-program "--silent"'),
    # M2b1: an open, unmodified buffer takes the server's version; without it the buffer is left stale.
    (SYNC, 'open-buffer-not-refreshed', '                     (car buffers) file text (plist-get read :attributes)',
     '                     nil file text (plist-get read :attributes)'),
    # M2b2: keeping the file agrees what the review's node means for it; agreeing the file's own text sends nothing.
    # M2b3: a merge rests the Note on the head, the merge a local edit to send; agreeing the merge sends nothing.
    (SYNC, 'merge-agreed-unsent', "             (list :base head :agreed (techo-sync--agreed-on head text nil))))",
     "             (list :base head :agreed (cons (plist-get context :value) nil))))"),
    (SYNC, 'resolve-agrees-the-file', '(plist-put :agreed (plist-get agreed :value))',
     '(plist-put :agreed (plist-get (techo-note-project text) :value))'),
    # M2b4: undoing a merge puts back the file's text from before it, which keeping the file then sends;
    # an undo that writes the merge again leaves the server holding the merge.
    (SYNC, 'undo-writes-the-merge', '  (plist-put (copy-sequence (plist-get merge :local)) :props',
     '  (plist-put (copy-sequence (plist-get merge :merged)) :props'),
    # M2b5: after a 412 every request given up is looked up before the merge goes (the give-up rule); a merge sent
    # unasked could land beside a given-up copy that landed after all.
    (SYNC, 'given-up-never-looked-up', "            ((techo-sync--pending given-up) (add 'given-up-open))",
     "            ((and nil (techo-sync--pending given-up)) (add 'given-up-open))"),
    # M2c2: the client backs off as a whole.  A pump that ignores the wait resends a.org's PUT into the outage
    # till it stalls; with no probe at the wait's end the PUT goes instead, and stalls too; a wait that ignores
    # the server's Retry-After sends its probes sooner than the second it asked for.
    (SYNC, 'backoff-gate-ignored', "    (techo-sync--event #'techo-sync--pump-gated)))",
     "    (techo-sync--event #'techo-sync--pump-1)))"),
    (SYNC, 'backoff-probe-skipped', "        (t 'probe)))", "        (t 'open)))"),
    (SYNC, 'retry-after-ignored', '(wait (max own (or held 0)))', '(wait own)'),
    # M2c3: the poll runs by itself.  With no timer armed the unattended phase's interval arms nothing; with one
    # that ticks once, the first edit lands and the second never does.
    (SYNC, 'poll-not-armed', '    (when interval\n      (setq techo-sync--timer', '    (when nil\n      (setq techo-sync--timer'),
    (SYNC, 'poll-armed-once-only', "(run-at-time techo-sync-poll-first interval #'techo-sync--poll-timer)",
     "(run-at-time techo-sync-poll-first nil #'techo-sync--poll-timer)"),
    # M2c3 round 2: a page the 503 left not wanted goes only at the next tick, 30 s on, past the phase's wait.
    (SYNC, 'poll-wanted-page-lost-in-a-wait',
     '          (and waiting (list :wanted t :fresh (plist-get techo-sync--feed :fresh))))', '          nil)'),
    # M2d1: the local trash.  A trash kept behind leaves t.org where it is; a move back never owed leaves it in
    # its trash; a purge never marked leaves the deleted Note's file where it is.
    (SYNC, 'trash-not-moved',
     "(and (member now '(\"active\" \"trashed\")) (member was '(\"active\" \"trashed\"))\n                  t)",
     'nil'),
    (SYNC, 'untrash-not-moved-back', "          ((and in (not away)) 'untrash))))",
     "          ((and nil in (not away)) 'untrash))))"),
    (SYNC, 'purge-not-moved', '    (when (and record purged) (setq record (plist-put record :purged t)))',
     '    (when (and nil record purged) (setq record (plist-put record :purged t)))'),
    # M2d2: the missing list and restore.  A deleted file never listed leaves d.org off the list; a restore
    # that writes nothing leaves it deleted, its read answered.
    (SYNC, 'missing-not-listed', "          ((not there)\n           (cons 'deleted",
     "          ((and nil (not there))\n           (cons 'deleted"),
    (SYNC, 'restore-writes-nothing', '                  (techo-note-create file text)\n',
     '                  (ignore file text)\n'),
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
    # M2d1: a move killed before its acknowledgement, taken as a write's intent, is retired with the record on
    # a file no longer there; the Note never reaches its trash, which the trash trip's end checks.
    (SYNC, 'kills-move-intent-not-recovered',
     '            (if (plist-get (plist-get record :intent) :move)\n                (techo-sync--recover-move id record)',
     '            (if nil\n                (techo-sync--recover-move id record)'),
    # M2d2 round 2: a restore killed after its file is made, its intent dropped at the open as if
    # the file were another program's, leaves rd.org's record on revision 1 under the edit the file holds.
    (SYNC, 'kills-restore-intent-dropped',
     '     ((and (plist-get intent :restore) (not (equal hash (plist-get intent :after))))',
     '     ((plist-get intent :restore)'),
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
