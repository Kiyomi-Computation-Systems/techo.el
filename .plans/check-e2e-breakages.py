"""Deliberate breakages of slice 0k's shell, each of which `make check-e2e` must fail (host).

Each breakage is one text change to the production Elisp in a scratch copy,
then the whole round trip against a real, disposable Techo server at the pin
(test/check-e2e.py, url.el, then curl when url.el passes). A breakage the round
trip passes fails this run: the end-to-end check would not have seen it.

Slice M1a's breakages run against the kill sweep alone (`make check-e2e-kills`'s
first two trips, slice 0k's and the trash trip, url.el): each must fail it, so the
sweep is seen to catch a restart done wrong. The merge trip's run against that
trip's kill sweep alone (`--trip merge`); with TECHO_E2E_MERGE_TRIP=0 in the
environment (`make check-e2e-breakages MERGE_TRIP=0`) that check and its
breakages are left out.

    [TECHO_E2E_MERGE_TRIP=0] scripts/server-env python3 -B .plans/check-e2e-breakages.py [--only NAME]
"""

import os
from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
SERVER = Path(os.environ.get('TECHO_SERVER', ROOT.parent / 'techo')).resolve()
SYNC, HTTP, MACHINE, STORE = 'techo-sync.el', 'techo-http.el', 'techo-machine.el', 'techo-store.el'
FILES = ('techo-machine.el', 'techo-queue.el', 'techo-store.el', HTTP, 'techo-note.el', SYNC, 'test/techo-e2e.el',
         'test/check-e2e.py',
         '.plans/server_pin.py', '.plans/check-incoming-http.py')

BREAKAGES = (
    (SYNC, 'wrong-if-match', '(format "\\"%d\\"" (plist-get attempt :if-match))',
     '(format "\\"%d\\"" (1+ (plist-get attempt :if-match)))'),
    # M3a1: re-pointed into the one request builder, a create's and a replace's.
    (SYNC, 'body-not-sent',
     "  (let ((content `((title . ,(plist-get value :title)) (body . ,(plist-get value :body))\n",
     "  (let ((content `((title . ,(plist-get value :title))\n"),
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
    (SYNC, 'undo-writes-the-merge', '  (copy-sequence (plist-get merge :local)))',
     '  (copy-sequence (plist-get merge :merged)))'),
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
    # M3a4: re-pointed; any change of state is taken now.
    (SYNC, 'trash-not-moved', '             (and (member now states) (member was states) t)))))',
     '             nil))))'),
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
    # M3a1: local pre-checks and a Note's props.  A title past 1,000 characters sent, which the server
    # refuses; a TECHO_AT changed here never sent, so the other device never reads it.
    (SYNC, 'title-limit-unchecked', "            ((past 'title-too-long techo-sync-title-most (length title)))\n", ''),
    (SYNC, 'at-change-not-sent', "    (unless (equal at (alist-get 'at base-props))\n", '    (unless t\n'),
    # M3a4: Notes meet the queue core through a seam: a held step sent, a retry under the refused
    # request's ID, a rebase onto an archived or trashed head that drops the person's edit.
    (SYNC, 'held-step-sent', '       (not (techo-sync-held record))\n       (pcase (cons', '       (pcase (cons'),
    (SYNC, 'retry-reuses-the-old-id', "      (techo-sync--step (plist-get record :id) 'retry (list :rid-new (techo-sync-uuid)))",
     "      (techo-sync--step (plist-get record :id) 'retry\n"
     "                        (list :rid-new (plist-get (car (last (plist-get record :given-up))) :rid)))"),
    (SYNC, 'rebase-drops-the-local-edit',
     "       ((not (equal (plist-get head :content-type) (plist-get base :content-type)))\n",
     "       ((not (equal (plist-get head :state) (plist-get base :state)))\n"
     "        (list :fact 'merge-changes :merged (techo-sync--node-value head) :hunks nil))\n"
     "       ((not (equal (plist-get head :content-type) (plist-get base :content-type)))\n"),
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

# The condition-case handlers of the merge's write, between the intent's commit and the acknowledgement.
MERGE_WRITE_HANDLERS = '''\
               (techo-note-buffer-refused
                (techo-sync--apply-held
                 id (format "its buffer would not take the merge: %s; the next poll tries again"
                            (error-message-string (nth 2 problem))))
                nil)
               (techo-note-not-synced
                (techo-sync--apply-held
                 id "the file holds the merge, but its sync failed: the next poll tries again")
                nil)
               (techo-note-changed-underneath
                (techo-sync--apply-held
                 id (format "%s changed while the merge was written: the next poll makes it again"
                            (techo-sync--name merging)))
                nil)
               (techo-note-error
                (techo-sync--apply-held
                 id (format "the write of the merge failed (%s): the next poll tries again"
                            (error-message-string problem)))
                nil))))
'''

# The kill sweep crosses a merge. Each runs against the merge trip's kill sweep alone (url.el).
MERGE_KILL_BREAKAGES = (
    # A merge written, its intent dropped at the open: the merge is made again from the file, which
    # holds it already, so the undo record puts the merge back, not the person's text.
    (SYNC, 'kills-merge-intent-dropped',
     '        (techo-sync--applied id intent (plist-get read :text) hash)))\n',
     '        (techo-store-put-record techo-sync--store id (plist-put record :intent nil))))\n'),
    # The merge sent `If-Match' its old base, not the head's revision: it meets a 412 the client
    # had read past, and only a second merge goes on the head.
    (SYNC, 'kills-merge-on-the-old-base',
     '             (list :base head :agreed (techo-sync--agreed-on head text nil))))',
     '             (list :base (plist-get record :base) :agreed (techo-sync--agreed-on head text nil))))'),
    # The apply acknowledged in its intent's place, before the file is written: killed between the
    # two, the record holds a merge the file does not, and the file's next save goes over the other
    # device's line.
    (SYNC, 'kills-merge-acknowledged-before-the-write',
     '''\
                  (lambda ()
                    ;; The write intent, in a commit of its own before the write.
                    (techo-store-put-record techo-sync--store id
                                            (plist-put (techo-sync-record id) :intent intent))))
''' + MERGE_WRITE_HANDLERS + '''\
        (when receipt
          (techo-sync--applied id intent text (plist-get receipt :hash))))))))''',
     '''\
                  (lambda ()
                    (techo-sync--applied id intent text (techo-sync--text-hash text))))
''' + MERGE_WRITE_HANDLERS + '''\
        (ignore receipt))))))'''),
    # The settle read's write skipped after the 410: the Note settles on its base, and the other
    # device's edit never reaches the file.
    (SYNC, 'kills-settle-take-skipped', '       (techo-sync--write-target id node t t)\n',
     '       (ignore node)\n'),
    # A merge never written, its intent recovered by writing the head into the file and resting on
    # it: the person's line is gone, and nothing is sent. The person's marker sees the line missing.
    (SYNC, 'kills-merge-recovery-takes-the-head',
     '     ((equal hash (plist-get intent :before))\n'
     '      ;; An undo never written leaves the merge as it was: no review.\n',
     '     ((and (plist-get intent :apply) (equal hash (plist-get intent :before)))\n'
     '      (let ((text (plist-get (techo-sync--agreed-for (plist-get intent :node) (plist-get read :text))\n'
     '                             :text)))\n'
     '        (techo-note-write file text)\n'
     "        (techo-sync--acknowledge id (thread-first record (plist-put :state 'idle) (plist-put :head nil))\n"
     '                                 intent text (techo-sync--text-hash text))))\n'
     '     ((equal hash (plist-get intent :before))\n'
     '      ;; An undo never written leaves the merge as it was: no review.\n'),
    # A write whose answer was lost, sent again at the restart under a new request ID: the classic
    # duplicate. It meets a 412, or lands twice, and the server never replays the first.
    (SYNC, 'kills-resend-takes-a-new-request-id',
     "           (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                    (plist-get record :in-flight)))))',
     '           (when (plist-get record :attempt)\n'
     '             (techo-store-put-record\n'
     '              techo-sync--store id\n'
     '              (plist-put record :attempt (plist-put (copy-sequence (plist-get record :attempt))\n'
     '                                                    :rid (techo-sync-uuid)))))\n'
     "           (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                    (plist-get record :in-flight)))))'),
    # A restart that forgets the requests given up: after the next 412 the merge goes with no
    # lookup, where a copy of a given-up write could still land (the guide, "Giving a request up").
    (SYNC, 'kills-given-up-forgotten-at-restart',
     '         (when (plist-get record :retry-at)\n'
     '           (techo-store-put-record techo-sync--store id (plist-put record :retry-at nil)))\n',
     '         (when (or (plist-get record :retry-at) (plist-get record :given-up))\n'
     '           (techo-store-put-record techo-sync--store id\n'
     '                                   (thread-first record (plist-put :retry-at nil)\n'
     '                                                 (plist-put :given-up nil))))\n'),
    # The settle read's write never made, its intent retired with the Note's settle cleared: it is
    # never read again, and line 9 never reaches the file.
    (SYNC, 'kills-settle-intent-retired-unsettled',
     '                              (plist-put (if (plist-get intent :undo)\n'
     '                                             (plist-put record :review nil)\n'
     '                                           record)\n'
     '                                         :intent nil))',
     '                              (plist-put (plist-put (if (plist-get intent :undo)\n'
     '                                                        (plist-put record :review nil)\n'
     '                                                      record)\n'
     '                                                    :settle nil)\n'
     '                                         :intent nil))'),
    # A write recorded as out but never sent, taken at the restart as answered: agreed as if it
    # landed, at rest, nothing sent again.
    (SYNC, 'kills-request-out-taken-as-answered',
     "           (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                    (plist-get record :in-flight)))))',
     '           (if (plist-get record :attempt)\n'
     '               (techo-store-put-record\n'
     '                techo-sync--store id\n'
     "                (thread-first record (plist-put :in-flight nil) (plist-put :state 'idle)\n"
     '                              (plist-put :agreed (plist-get (plist-get record :attempt) :value))\n'
     '                              (plist-put :attempt nil)))\n'
     "             (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                      (plist-get record :in-flight))))))'),
)

# TECHO_E2E_MERGE_TRIP=0 (`make check-e2e-breakages MERGE_TRIP=0`, what a slice runs) leaves out the merge
# trip's kill sweep and the breakages only it can catch; unset, or anything else, keeps everything.
MERGE_TRIP = os.environ.get('TECHO_E2E_MERGE_TRIP', '1') != '0'

CHECKS = (Check('check-e2e', 'script',
                (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--transport', 'url'),
                timeout=900),
          Check('check-e2e curl', 'script',
                (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--transport', 'curl'),
                timeout=900),
          # Slice 0k's trip and the trash trip; the merge trip is the next check's alone.
          Check('check-e2e kills', 'script',
                (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--kills',
                 '--trip', 'both', '--transport', 'url'),
                timeout=1800))
MERGE_CHECKS = (Check('check-e2e kills merge', 'script',
                      (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--kills',
                       '--trip', 'merge', '--transport', 'url'),
                      timeout=1200),)

SUITE = Suite(
    title="Slice 0k's end-to-end check: deliberate breakages",
    intro='Each breakage must fail `make check-e2e` (url.el); see one-note.md.',
    files=FILES,
    checks=CHECKS + (MERGE_CHECKS if MERGE_TRIP else ()),
    mutants=(tuple(Mutant(name, path, old, new) for path, name, old, new in BREAKAGES)
             + tuple(Mutant(name, path, old, new, (), ('check-e2e kills',))
                     for path, name, old, new in KILL_BREAKAGES)
             + (tuple(Mutant(name, path, old, new, (), ('check-e2e kills merge',))
                      for path, name, old, new in MERGE_KILL_BREAKAGES) if MERGE_TRIP else ())),
    root=ROOT,
)

if __name__ == '__main__':
    main(SUITE)
