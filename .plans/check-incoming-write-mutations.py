"""Mutants of the incoming-write prototype, each against its whole ERT suite."""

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
# SURVIVORS is one the suite does not catch yet, with the slice that will.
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
SURVIVORS = {
    'prepare-allows-older-or-equal-target': 'slice 0b: needs a spec',
    'recover-skips-stale-cache-check': 'slice 0b: needs a spec',
    'observe-accepts-duplicate-ids': 'slice 0b: needs a spec',
    'apply-buffer-drops-modified-check': 'slice 0b: needs a spec',
    'valid-drops-payload-revision': 'slice 0b: needs a spec',
    'valid-drops-payload-tags': 'slice 0b: needs a spec',
    'apply-no-widen': 'slice 0b: needs a spec',
    'ack-drops-review-check': 'slice 0b: needs a spec',
    'prepare-allows-second-intent': 'slice 0b: needs a spec',
    'no-atomic-change-group': 'slice 0b: needs a spec',
    'cache-stale-no-widen': 'slice 0b: needs a spec',
}


SUITE = Suite(
    title='Incoming-write mutation evidence',
    intro=('Mutants of [incoming-write.el](incoming-write.el) against the whole ERT suite in\n'
           '[check-incoming-writes.el](check-incoming-writes.el). Crash specs use real SIGKILL\n'
           'checkpoints, files and SQLite WAL transactions.'),
    files=FILES,
    checks=(Check('check-incoming-writes.el', 'ert',
                  ('emacs', '-Q', '--batch', '-l', '{dir}/check-incoming-writes.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-in-'),),
    mutants=tuple(Mutant(name, 'incoming-write.el', old, new, tests) for name, old, new, tests in MUTATIONS)
    + tuple(Mutant(*row) for row in REVIEW),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
