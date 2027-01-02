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

A breakage whose text change is a shell mutant's, byte for byte, is not kept
here: the gate runs that mutant against the specs at every slice. Twenty-eight
were cut on 2026-12-20; the ones left have no such twin.
"""

import os
from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
SERVER = Path(os.environ.get('TECHO_SERVER', ROOT.parent / 'techo')).resolve()
SYNC, HTTP, MACHINE, STORE = 'techo-sync.el', 'techo-http.el', 'techo-machine.el', 'techo-store.el'
TAGS = 'techo-tags.el'
FILES = ('techo-machine.el', 'techo-queue.el', 'techo-store.el', HTTP, 'techo-note.el', 'techo-pieces.el', 'techo-tags.el', 'techo-tree.el', SYNC, 'test/techo-e2e.el',
         'test/check-e2e.py',
         '.plans/server_pin.py', '.plans/check-incoming-http.py')

BREAKAGES = (
    # M3a1: re-pointed into the one request builder, a create's and a replace's.
    (SYNC, 'cursor-not-advanced', '(if (> (length items) 0)', '(if nil'),
    (SYNC, 'remote-edit-to-the-wrong-file',
     '                     record file (car buffers) text read',
     '                     record (concat file ".remote") (car buffers) text nil'),
    (SYNC, '412-taken-as-success', "'restored\n                      'precondition-failed))",
     "'restored\n                      'applied))"),
    # M3b5: re-pointed to the replace's headers; M3b4a's move carries the same line.
    (SYNC, 'request-id-not-sent',
     '(format "\\"%d\\"" (plist-get attempt :if-match)))\n        ("Techo-Request-Id" . ,(plist-get attempt :rid)))',
     '(format "\\"%d\\"" (plist-get attempt :if-match)))\n        ("X-Not-Techo" . ,(plist-get attempt :rid)))'),
    (SYNC, 'create-request-id-not-sent', '("Techo-Request-Id" . ,(plist-get record :rid)))',
     '("X-Not-Techo" . ,(plist-get record :rid)))'),
    # M1r3: the restore mark.
    (HTTP, 'mark-never-read', '    (and (stringp mark) (string-match-p', '    (and nil (stringp mark) (string-match-p'),
    (SYNC, 'sync-never-stalls', "  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)",
     "  (and nil (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)"),
    (SYNC, 'stall-words-changed', "showed the restore mark; every \\\n", "showed no mark; every \\\n"),
    # Rule 2: a client that holds no mark reads one before its first write.  A new store
    # that starts out believing it holds a mark it never read sends its first create with it.
    (STORE, 'first-write-before-the-mark-is-read',
     "'(:synced nil :left nil :suspect :unshown :sends 0 :round 1 :stalled nil)",
     "'(:synced \"00000000000000ff\" :left nil :suspect nil :sends 0 :round 1 :stalled nil)"),
    (HTTP, 'bearer-not-registered', '(url-register-auth-scheme "bearer" #\'techo-http--url-no-bearer 1)', 'nil'),
    (HTTP, 'url-headers-not-unibyte', '(url-request-extra-headers (plist-get sendable :headers))',
     '(url-request-extra-headers (plist-get request :headers))'),
    # M3b5: re-pointed; since M3b3b the undo keeps a parent the merge took.
    # M3c5: re-pointed; a Task's undo keeps the server's status.
    (SYNC, 'undo-writes-the-merge', '  (let* ((local (plist-get merge :local))\n',
     '  (let* ((local (plist-get merge :merged))\n'),
    # M2b5: after a 412 every request given up is looked up before the merge goes (the give-up rule); a merge sent
    # unasked could land beside a given-up copy that landed after all.
    (SYNC, 'given-up-never-looked-up', "            ((techo-sync--pending given-up) (add 'given-up-open))",
     "            ((and nil (techo-sync--pending given-up)) (add 'given-up-open))"),
    # M2d2: the missing list and restore.  A deleted file never listed leaves d.org off the list; a restore
    # that writes nothing leaves it deleted, its read answered.
    # M3c4: re-pointed; the restore's file is made through the node seam.
    (SYNC, 'restore-writes-nothing', '                  (techo-sync--node-create record file text)\n',
     '                  (ignore file text)\n'),
    # M3a1: local pre-checks and a Note's props.  A title past 1,000 characters sent, which the server
    # refuses; a TECHO_AT changed here never sent, so the other device never reads it.
    (SYNC, 'title-limit-unchecked', "            ((past 'title-too-long techo-sync-title-most (length title)))\n", ''),
    (SYNC, 'at-change-not-sent', "    (unless (equal at (alist-get 'at base-props))\n", '    (unless t\n'),
    # M3a4: Notes meet the queue core through a seam: a held step sent, a retry under the refused
    # request's ID, a rebase onto an archived or trashed head that drops the person's edit.
    # M3d9: re-pointed; since M3d2 the content-type clause reads the body.
    (SYNC, 'rebase-drops-the-local-edit',
     "       ((null body) '(:fact merge-conflict :reason content-type))\n",
     "       ((not (equal (plist-get head :state) (plist-get base :state)))\n"
     "        (list :fact 'merge-changes :merged (techo-sync--node-value head) :hunks nil))\n"
     "       ((null body) '(:fact merge-conflict :reason content-type))\n"),
    # M4a7: a tag on every node: two names of one tag, the rename there and in the file, a cancel, the removal.
    (SYNC, 'tag-names-not-asked', '    (when (and words (techo-sync--session-key) (null techo-sync--down))', '    (when (and nil words)'),
    (TAGS, 'tag-renamed-the-wrong-way', '`((from . ,from) (to . ,(plist-get record :to)))',
     '`((from . ,(plist-get record :to)) (to . ,from))'),
    (SYNC, 'tag-renamed-and-no-poll', "('(poll finished) (techo-sync--feed-want-also))", "('(poll finished) nil)"),
    (SYNC, 'tag-cancel-that-changes-nothing', "(techo-sync--tag-command-step record 'cancel)", "(ignore record)"),
    (TAGS, 'tag-removed-by-another-route', '(list :path "/v1/tags/remove"', '(list :path "/v1/tags/removed"'),
    # M4a8: a save that adds the old name goes with the new one; a write that lands late brings one call more.
    (SYNC, 'rewrite-marks-nothing', "('(rewrite) (techo-sync--rewrites-marked record))", "('(rewrite) nil)"),
    (SYNC, 'rewrite-file-never-written', '          (techo-sync--rewrite-write id)\n', ''),
    (SYNC, 'tag-late-write-not-watched', '                            :requests (techo-sync--tag-requests-for record))',
     '                            :requests nil)'),
    # M4a9: a rename a 401 stopped, resumed.
    (SYNC, 'tag-resume-that-changes-nothing', "(techo-sync--tag-command-step record 'resume)", "(ignore record)"),
    # M4a10: the write a re-keyed node left given up, watched for ever.
    (SYNC, 'tag-deleted-node-s-write-watched', "                  (unless (techo-sync--deleted-for-good-p record)\n", "                  (unless nil\n"),
    # M4b2: a pair whose record forgets its Org ID, so its node is not its file's; a heading's.
    (SYNC, 'org-id-not-kept-by-its-record', "                        (techo-sync--pair-mark ids))\n", "                        nil)\n"),
    (SYNC, 'org-id-of-a-heading-not-kept', "                      mark)\n              (plist-get read :text) facts)",
     "                      nil)\n              (plist-get read :text) facts)"),
    # M4b3: nothing put in Org's ID table, at a save or at a session's open: a link by an Org ID opens
    # only what Org scans.
    (SYNC, 'org-id-table-never-told',
     "  (if (and (hash-table-p org-id-locations) (< 0 (hash-table-count org-id-locations)))\n"
     "      org-id-locations\n",
     "  (if t\n      \"broken\"\n"),
    # M4b4: a pair attached as a plain node: its record has no Org ID, and its text is not its node's.
    (SYNC, 'org-id-of-an-attach-not-kept', "                             (techo-sync--pair-mark ids)))))))",
     "                             nil))))))"),
    # M4b5: a promoted Task is read with no pair, so its promotion is held in review, never made.
    (SYNC, 'org-id-of-a-promoted-task-not-kept',
     "         (mark (techo-sync--pair-mark ids))\n         (probe", "         (mark (progn (ignore ids) nil))\n         (probe"),
)

# M1a: the store. Each runs against the kill sweep alone.
KILL_BREAKAGES = (
    (SYNC, 'kills-request-out-kept-at-restart',
     "         (when (plist-get record :in-flight)\n           (techo-sync--log 'step",
     "         (when nil\n           (techo-sync--log 'step"),
    # M5g5: re-pointed; the login's steps are functions of their own.
    (SYNC, 'kills-cursor-replaced-at-login',
     "  (let ((outcome 'signed-in))\n    (unless (or (techo-sync-field :cursor)\n",
     "  (let ((outcome 'signed-in))\n    (unless (or nil\n"),
    # M3d9: re-pointed; since M3d5 a page's link reads go before its items.
    (SYNC, 'kills-cursor-before-the-items',
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             ;; The reads of links its items ask for first (slice M3d5).\n"
     "             (techo-sync--links-next)))))",
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor json))\n"
     "             ;; The reads of links its items ask for first (slice M3d5).\n"
     "             (techo-sync--links-next)))))"),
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
    # M3d9: re-pointed; since M3d2 the acknowledgement sits in a `let'.
    (SYNC, 'kills-merge-intent-dropped',
     '          (techo-sync--applied id intent (plist-get read :text) hash)\n',
     '          (techo-sync--put-record id (plist-put record :intent nil))\n'),
    # The apply acknowledged in its intent's place, before the file is written: killed between the
    # two, the record holds a merge the file does not, and the file's next save goes over the other
    # device's line.
    # M3d9: re-pointed, and the hash is the node's: the file's hash failed a heading's merge
    # at point 1, before any kill this breakage is about.
    (SYNC, 'kills-merge-acknowledged-before-the-write',
     '''\
                  (lambda ()
                    ;; The write intent, in a commit of its own before the write.
                    (techo-sync--put-record id
                                            (plist-put (techo-sync-record id) :intent intent))))
''' + MERGE_WRITE_HANDLERS + '''\
        (when receipt
          (techo-sync--applied id intent text (plist-get receipt :hash))
''',
     '''\
                  (lambda ()
                    (techo-sync--applied id intent text (techo-sync--node-hash merging text))))
''' + MERGE_WRITE_HANDLERS + '''\
        (when receipt
'''),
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
    # M3b5: re-pointed; since M3b4a a Note's write is the `if''s else, beside a move's.
    (SYNC, 'kills-resend-takes-a-new-request-id',
     "             (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                      (plist-get record :in-flight))))))',
     '             (progn\n'
     '               (when (plist-get record :attempt)\n'
     '                 (techo-sync--put-record\n'
     '                  id\n'
     '                  (plist-put record :attempt (plist-put (copy-sequence (plist-get record :attempt))\n'
     '                                                        :rid (techo-sync-uuid)))))\n'
     "               (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                        (plist-get record :in-flight)))))))'),
    # A restart that forgets the requests given up: after the next 412 the merge goes with no
    # lookup, where a copy of a given-up write could still land (the guide, "Giving a request up").
    (SYNC, 'kills-given-up-forgotten-at-restart',
     '         (when (plist-get record :retry-at)\n'
     '           (techo-sync--put-record id (plist-put record :retry-at nil)))\n',
     '         (when (or (plist-get record :retry-at) (plist-get record :given-up))\n'
     '           (techo-sync--put-record id\n'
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
    # M3b5: re-pointed, as the one before.
    (SYNC, 'kills-request-out-taken-as-answered',
     "             (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                      (plist-get record :in-flight))))))',
     '             (if (plist-get record :attempt)\n'
     '                 (techo-sync--put-record\n'
     '                  id\n'
     "                  (thread-first record (plist-put :in-flight nil) (plist-put :state 'idle)\n"
     '                                (plist-put :agreed (plist-get (plist-get record :attempt) :value))\n'
     '                                (plist-put :attempt nil)))\n'
     "               (techo-sync--note-answer id nil nil '(:error restart)\n"
     '                                        (plist-get record :in-flight)))))))'),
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
# The merge trip's whole sweep, 133 points at M3d9, took past 1,200 s alone; its breakages run side by side.
MERGE_CHECKS = (Check('check-e2e kills merge', 'script',
                      (sys.executable, '-B', '{dir}/test/check-e2e.py', '--server', str(SERVER), '--kills',
                       '--trip', 'merge', '--transport', 'url'),
                      timeout=3600),)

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
