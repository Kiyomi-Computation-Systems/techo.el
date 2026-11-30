"""Mutants of the incoming-write prototype, each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('incoming-write.el', 'check-incoming-writes.el', 'org-tags.el', 'probe-save-recovery.el')
SOURCE = (ROOT / 'incoming-write.el').read_text()
MUTATIONS = []


def m(name, old, new, *tests):
    MUTATIONS.append((name, old, new, tests))


m('save-omitted', '(save-buffer)', 'nil', 'live-apply-persists-target')
m('confirmed-target-never-acked', '(techo-in-ack db id (car row))', "'queued",
  'recovery-acknowledges-confirmed-target')
m('dirty-buffer-classified-as-review',
  "((techo-in-dirty-p file) 'deferred)\n          (t\n           (with-current-buffer",
  "((techo-in-dirty-p file) 'review)\n          (t\n           (with-current-buffer", 'dirty-shared-file-defers')
m('intent-transaction-removed',
  '(with-sqlite-transaction db\n               (sqlite-execute db "UPDATE meta SET serial=serial+1")',
  '(progn db\n               (sqlite-execute db "UPDATE meta SET serial=serial+1")', 'crash-before-intent')
m('restart-reconstructs-write-permission', '(techo-in-review db id row seen "uncertain-write")',
  '(techo-in-apply db (make-techo-in-plan :id id :token (car row)))', 'crash-after-intent')
m('base-advanced-before-file-save',
  "(techo-probe-cut (file-name-directory file) cut 'buffer-written)",
  '(sqlite-execute db "UPDATE base SET revision=? WHERE id=?" (list (nth 2 row) id))\n'
  "      (techo-probe-cut (file-name-directory file) cut 'buffer-written)", 'crash-before-save')
m('ack-keeps-old-tag-column', '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)',
  '(list (nth 2 row) (nth 4 row) (nth 3 base) (nth 6 row)', 'crash-after-save')
m('ack-keeps-old-wire-node', '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)',
  '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 4 base)', 'crash-after-save')
m('ack-transaction-removed', '(with-sqlite-transaction db\n                   (sqlite-execute db "UPDATE base',
  '(progn db\n                   (sqlite-execute db "UPDATE base', 'crash-during-ack')
m('ack-keeps-retired-intent', 'DELETE FROM intent WHERE id=? AND token=?',
  'DELETE FROM intent WHERE id=? AND token<>?', 'crash-after-ack')
m('prose-only-confirmation', '(equal a b)',
  '(equal (replace-regexp-in-string "^:TECHO_TAGS:.*\\n" "" a)\n'
  '         (replace-regexp-in-string "^:TECHO_TAGS:.*\\n" "" b))', 'tag-only-target-must-be-on-disk')
m('newer-obligation-deleted', 'DELETE FROM inbox WHERE id=? AND required<=?',
  'DELETE FROM inbox WHERE id=? AND ? IS NOT NULL', 'newer-notification-survives-old-ack')
m('dirty-file-blocks-all-files', '(and buffer (buffer-modified-p buffer))',
  '(cl-some (lambda (b) (and (buffer-file-name b) (buffer-modified-p b))) (buffer-list))',
  'other-file-continues-while-shared-file-dirty')
m('dirty-prepare-not-deferred', "((techo-in-dirty-p (car base)) 'deferred)",
  "((techo-in-dirty-p (car base)) 'review)", 'prepare-defers-modified-file')
m('whole-file-overwrites-sibling', '(save-excursion (org-end-of-subtree t t))', '(point-max)',
  'saved-sibling-preserved')
m('saved-local-edit-not-checked', '(not (techo-in-same-image-p (techo-org-tags-node-text) (nth 3 row)))',
  'nil', 'saved-local-edit-retains-review-inputs')
m('missing-id-left-retrying', '((/= (length positions) 1) (techo-in-review db id row seen "identity"))',
  '((/= (length positions) 1) (if (null positions) \'queued (techo-in-review db id row seen "identity")))',
  'missing-id-preserves-file')
m('duplicate-id-permitted', '((/= (length positions) 1) (techo-in-review db id row seen "identity"))',
  '((< (length positions) 1) (techo-in-review db id row seen "identity"))', 'duplicate-id-preserves-file')
m('external-change-not-retained-for-review', '(techo-in-review db id row seen "file-changed")',
  "'queued", 'external-file-change-not-overwritten')
m('old-permission-applies-new-intent', '(/= (techo-in-plan-token plan) (car row))', 'nil',
  'late-permission-cannot-retire-new-intent')
m('invalid-target-permitted', '(not (techo-in-target-valid-p target))', 'nil',
  'invalid-target-does-not-create-intent')
m('old-target-covers-newer-notification', '(< (techo-in-target-revision target) needed)', 'nil',
  'old-target-cannot-cover-newer-notification')
m('recovery-ignores-dirty-buffer', '(and buffer (buffer-modified-p buffer))', 'nil',
  'recovery-defers-unsaved-edits')
m('ack-skips-disk-confirmation',
  "(not (and (eq (plist-get seen :status) 'found)\n"
  '                           (techo-in-same-image-p (plist-get seen :image) (nth 4 row))))',
  'nil', 'ack-rechecks-actual-disk')
m('base-revision-cas-removed', 'WHERE id=? AND revision=?', 'WHERE id=? AND ? IS NOT NULL',
  'base-cas-prevents-revision-regression')
m('review-automatically-resolved', '(sqlite-select db "SELECT id FROM review WHERE id=?" (list id))', 'nil',
  'review-stays-frozen-until-resolution')
start = SOURCE.index('(defun techo-in-cache-stale-p')
end = SOURCE.index('(defun techo-in-target-valid-p', start)
m('stale-cache-accepted', SOURCE[start:end], '(defun techo-in-cache-stale-p (_file) nil)\n\n',
  'recovery-refuses-stale-cached-buffer', 'ack-refuses-stale-cached-sibling')
m('recovery-rewrites-confirmed-file', '(techo-in-ack db id (car row))',
  '(progn (save-buffer) (techo-in-ack db id (car row)))', 'crash-after-save')
m('ack-advances-feed-cursor', "(setq result 'applied)",
  '(sqlite-execute db "UPDATE meta SET cursor=cursor+1")\n                     (setq result \'applied)',
  'newer-notification-survives-old-ack')


# The 2026-11-29 review's mutants, written without reading the tests. A name in
# SURVIVORS is one the suite does not catch: either the slice that will, or
# the proof that no input can tell it from the original.
REVIEW = (
    ('prepare-allows-older-or-equal-target',
     'incoming-write.el',
     '(<= (techo-in-target-revision target) (nth 1 base))',
     'nil'),
    ('recover-skips-stale-cache-check',
     'incoming-write.el',
     '((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (and',
     '(t\n           (let ((seen (techo-in-observe file id)))\n             (if (and'),
    ('observe-accepts-duplicate-ids',
     'incoming-write.el',
     '(if (/= (length positions) 1)',
     '(if (null positions)'),
    ('apply-buffer-drops-modified-check',
     'incoming-write.el',
     "(cond ((buffer-modified-p) 'deferred)",
     "(cond (nil 'deferred)"),
    ('valid-drops-payload-revision',
     'incoming-write.el',
     "(equal (alist-get 'revision payload) (techo-in-target-revision target))",
     't'),
    ('valid-drops-payload-tags',
     'incoming-write.el',
     "(equal (techo-org-tags-encode (alist-get 'tags payload)) (techo-in-target-tags target))",
     't'),
    ('apply-no-widen',
     'incoming-write.el',
     '(save-restriction\n               (widen)',
     '(save-restriction\n               nil'),
    ('ack-drops-review-check',
     'incoming-write.el',
     "(/= token (car row))) 'stale)\n          ((techo-in-reviewed-p db id) 'review)",
     "(/= token (car row))) 'stale)"),
    ('prepare-allows-second-intent',
     'incoming-write.el',
     '(<= (techo-in-target-revision target) (nth 1 base))\n               (techo-in-intent db id))',
     '(<= (techo-in-target-revision target) (nth 1 base)))'),
    ('no-atomic-change-group',
     'incoming-write.el',
     '(atomic-change-group\n        (delete-region start end) (goto-char start) (insert (nth 4 row)))',
     '(progn\n        (delete-region start end) (goto-char start) (insert (nth 4 row)))'),
    ('cache-stale-no-widen',
     'incoming-write.el',
     '(save-restriction (widen) (buffer-string))',
     '(buffer-string)'),
)
SURVIVORS = {}


# A second blind set, from the 2026-11-30 review of slice 0b: written after the
# first set's specs existed, without reading them.
SECOND = (
    ('valid-drops-payload-id',
     'incoming-write.el',
     "(equal (alist-get 'id payload) (techo-in-target-id target))",
     't'),
    ('valid-drops-whole-node-image',
     'incoming-write.el',
     '(progn (goto-char (car positions))\n                      (equal (buffer-string) (techo-org-tags-node-text)))',
     '(progn (goto-char (car positions)) t)'),
    ('ack-drops-dirty-check',
     'incoming-write.el',
     '((techo-in-dirty-p file) \'deferred)\n          ((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not',
     '((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not'),
    ('prepare-without-notification',
     'incoming-write.el',
     '(or (not needed) (< (techo-in-target-revision target) needed)',
     '(or (and needed (< (techo-in-target-revision target) needed))'),
    ('review-stores-base-as-target-revision',
     'incoming-write.el',
     '(list id (nth 1 row) (nth 3 row) (nth 2 row) (nth 4 row)',
     '(list id (nth 1 row) (nth 3 row) (nth 1 row) (nth 4 row)'),
    ('apply-skips-file-equality',
     'incoming-write.el',
     '((not (equal (buffer-string) (techo-in-file-text file)))\n           (techo-in-review db id row seen "file-changed"))',
     '((not t) nil)'),
    # Near neighbours of the same six rules, each the only mutant some case of
    # the new specs kills: without that case it would survive.
    ('valid-payload-id-prefix',
     'incoming-write.el',
     "(equal (alist-get 'id payload) (techo-in-target-id target))",
     "(string-prefix-p (alist-get 'id payload) (techo-in-target-id target))"),
    ('valid-payload-id-optional',
     'incoming-write.el',
     "(equal (alist-get 'id payload) (techo-in-target-id target))",
     "(member (alist-get 'id payload) (list nil (techo-in-target-id target)))"),
    ('valid-payload-id-null-optional',
     'incoming-write.el',
     "(equal (alist-get 'id payload) (techo-in-target-id target))",
     "(member (alist-get 'id payload) (list :null (techo-in-target-id target)))"),
    ('valid-node-image-prefix',
     'incoming-write.el',
     '(equal (buffer-string) (techo-org-tags-node-text))',
     '(string-prefix-p (techo-org-tags-node-text) (buffer-string))'),
    ('valid-node-image-ends-file-starts-heading',
     'incoming-write.el',
     '(equal (buffer-string) (techo-org-tags-node-text))',
     '(and (= (save-excursion (org-end-of-subtree t t)) (point-max))\n'
     '                           (save-excursion (goto-char (point-min)) (org-at-heading-p)))'),
    ('valid-node-image-one-top-heading',
     'incoming-write.el',
     '(equal (buffer-string) (techo-org-tags-node-text))',
     '(= 1 (length (org-map-entries t "LEVEL=1")))'),
    ('valid-node-image-requires-heading',
     'incoming-write.el',
     '(equal (buffer-string) (techo-org-tags-node-text))',
     '(and (org-at-heading-p) (equal (buffer-string) (techo-org-tags-node-text)))'),
    ('ack-dirty-after-cache-check',
     'incoming-write.el',
     '((techo-in-dirty-p file) \'deferred)\n          ((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not',
     '((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          ((techo-in-dirty-p file) \'deferred)\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not'),
    ('ack-defers-only-changed-text',
     'incoming-write.el',
     '((techo-in-dirty-p file) \'deferred)\n          ((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not',
     '((and (techo-in-dirty-p file) (techo-in-cache-stale-p file)) \'deferred)\n          ((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not'),
    ('prepare-reads-any-notification',
     'incoming-write.el',
     '"SELECT required FROM inbox WHERE id=?" (list id)',
     '"SELECT required FROM inbox WHERE ? IS NOT NULL" (list id)'),
    ('prepare-needs-exact-notification',
     'incoming-write.el',
     '(< (techo-in-target-revision target) needed)',
     '(/= (techo-in-target-revision target) needed)'),
    # Signals on a nil notification; the spec returns the signal as data.
    ('prepare-notification-unguarded',
     'incoming-write.el',
     '(or (not needed) (< (techo-in-target-revision target) needed)',
     '(or (< (techo-in-target-revision target) needed)'),
    ('review-identity-named-local',
     'incoming-write.el',
     '"identity"',
     '"local-diverged"'),
    ('review-local-named-uncertain',
     'incoming-write.el',
     '"local-diverged"',
     '"uncertain-write"'),
    ('review-disk-named-uncertain',
     'incoming-write.el',
     '"disk-diverged"',
     '"uncertain-write"'),
    ('review-ack-file-change-named-disk',
     'incoming-write.el',
     '"file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not',
     '"disk-diverged"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (not'),
    ('apply-trusts-modtime',
     'incoming-write.el',
     '(not (equal (buffer-string) (techo-in-file-text file)))',
     '(not (verify-visited-file-modtime))'),
    ('apply-compares-node-only',
     'incoming-write.el',
     '(not (equal (buffer-string) (techo-in-file-text file)))',
     '(and (= (length positions) 1)\n'
     '                (not (equal (plist-get seen :image)\n'
     '                            (save-excursion (goto-char (car positions)) (techo-org-tags-node-text)))))'),
    ('cache-stale-trusts-modtime',
     'incoming-write.el',
     '(not (equal (with-current-buffer buffer\n                       (save-restriction (widen) (buffer-string)))\n'
     '                     (techo-in-file-text file)))',
     '(not (verify-visited-file-modtime buffer))'),
)


SUITE = Suite(
    title='Incoming-write mutation evidence',
    intro=('Mutants of [incoming-write.el](incoming-write.el) against the whole ERT suite in\n'
           '[check-incoming-writes.el](check-incoming-writes.el). Crash specs use real SIGKILL\n'
           'checkpoints, files and SQLite WAL transactions.'),
    files=FILES,
    checks=(Check('check-incoming-writes.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-incoming-writes.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-in-'),),
    mutants=tuple(Mutant(name, 'incoming-write.el', old, new, tests) for name, old, new, tests in MUTATIONS)
    + tuple(Mutant(*row) for row in REVIEW + SECOND),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
