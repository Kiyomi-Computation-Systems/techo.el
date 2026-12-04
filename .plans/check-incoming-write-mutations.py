"""Mutants of the incoming-write prototype, each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('incoming-write.el', 'check-incoming-writes.el', 'org-tags.el', 'probe-save-recovery.el',
         'local-boundary.el', 'body-contract.el', 'identity-shell.el')
SOURCE = (ROOT / 'incoming-write.el').read_text()
MUTATIONS = []


def m(name, old, new, *tests):
    MUTATIONS.append((name, old, new, tests))


m('save-omitted', '(techo-lb-replace-and-write\n                        file start end (nth 4 row)',
  '(ignore\n                        file start end (nth 4 row)', 'live-apply-persists-target')
m('confirmed-target-never-acked', '(techo-in-ack db id (car row))', "'queued",
  'recovery-acknowledges-confirmed-target')
m('dirty-buffer-classified-as-review',
  "((techo-in-dirty-p file) 'deferred)\n          (t\n           (let* ((buffers",
  "((techo-in-dirty-p file) 'review)\n          (t\n           (let* ((buffers", 'dirty-shared-file-defers')
m('intent-transaction-removed',
  '(techo-lb-transaction db\n               (techo-lb-exec db "UPDATE meta SET serial=serial+1")',
  '(progn db\n               (techo-lb-exec db "UPDATE meta SET serial=serial+1")', 'crash-before-intent')
m('restart-reconstructs-write-permission', '(techo-in-review db id row seen "uncertain-write")',
  '(techo-in-apply db (make-techo-in-plan :id id :token (car row)))', 'recovery-refuses-duplicated-target')
m('base-advanced-before-file-save',
  "(techo-probe-cut (file-name-directory file) cut 'buffer-written)",
  '(techo-lb-exec db "UPDATE base SET revision=? WHERE id=?" (list (nth 2 row) id))\n'
  "      (techo-probe-cut (file-name-directory file) cut 'buffer-written)", 'crash-before-save')
m('ack-keeps-old-tag-column', '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)',
  '(list (nth 2 row) (nth 4 row) (nth 3 base) (nth 6 row)', 'crash-after-save')
m('ack-keeps-old-wire-node', '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)',
  '(list (nth 2 row) (nth 4 row) (nth 5 row) (nth 4 base)', 'crash-after-save')
m('ack-transaction-removed', '(techo-lb-transaction db\n                   (techo-lb-exec db "UPDATE base',
  '(progn db\n                   (techo-lb-exec db "UPDATE base', 'crash-during-ack')
m('ack-keeps-retired-intent', 'DELETE FROM intent WHERE id=? AND token=?',
  'DELETE FROM intent WHERE id=? AND token<>?', 'crash-after-ack')
m('prose-only-confirmation', '(equal a b)',
  '(equal (replace-regexp-in-string "^:TECHO_TAGS:.*\\n" "" a)\n'
  '         (replace-regexp-in-string "^:TECHO_TAGS:.*\\n" "" b))', 'tag-only-target-must-be-on-disk')
m('newer-obligation-deleted', 'DELETE FROM inbox WHERE id=? AND required<=?',
  'DELETE FROM inbox WHERE id=? AND ? IS NOT NULL', 'newer-notification-survives-old-ack')
m('dirty-file-blocks-all-files', "(cl-some #'buffer-modified-p (techo-lb-buffers file))",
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
m('recovery-ignores-dirty-buffer', "(cl-some #'buffer-modified-p (techo-lb-buffers file))", 'nil',
  'recovery-defers-unsaved-edits')
m('ack-skips-disk-confirmation',
  "(not (and (eq (plist-get seen :status) 'found)\n"
  '                           (techo-in-same-image-p (plist-get seen :image) (nth 4 row))))',
  'nil', 'ack-rechecks-actual-disk')
m('base-revision-cas-removed', 'WHERE id=? AND revision=?', 'WHERE id=? AND ? IS NOT NULL',
  'base-cas-prevents-revision-regression')
m('review-automatically-resolved', '(techo-lb-rows db "SELECT id FROM review WHERE id=?" (list id))', 'nil',
  'review-stays-frozen-until-resolution')
start = SOURCE.index('(defun techo-in-cache-stale-p')
end = SOURCE.index('(defun techo-in-target-valid-p', start)
m('stale-cache-accepted', SOURCE[start:end], '(defun techo-in-cache-stale-p (_file) nil)\n\n',
  'recovery-refuses-stale-cached-buffer', 'ack-refuses-stale-cached-sibling')
m('recovery-rewrites-confirmed-file', '(techo-in-ack db id (car row))',
  '(progn (save-buffer) (techo-in-ack db id (car row)))', 'crash-after-save')
m('ack-advances-feed-cursor', "(setq result 'applied)",
  '(techo-lb-exec db "UPDATE meta SET cursor=cursor+1")\n                     (setq result \'applied)',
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
     '((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (cond ((and',
     '(t\n           (let ((seen (techo-in-observe file id)))\n             (cond ((and'),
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
     '(save-restriction\n                           (widen)',
     '(save-restriction\n                           nil'),
    ('ack-drops-review-check',
     'incoming-write.el',
     "(/= token (car row))) 'stale)\n          ((techo-in-reviewed-p db id) 'review)",
     "(/= token (car row))) 'stale)"),
    ('prepare-allows-second-intent',
     'incoming-write.el',
     '(<= (techo-in-target-revision target) (nth 1 base))\n               (techo-in-intent db id))',
     '(<= (techo-in-target-revision target) (nth 1 base)))'),
    # The replacement moved into local-boundary.el in slice 0i.
    ('no-atomic-change-group',
     'local-boundary.el',
     '(atomic-change-group\n                (replace-region-contents start end (lambda () text)))',
     '(progn\n                (replace-region-contents start end (lambda () text)))'),
    ('cache-stale-no-widen',
     'incoming-write.el',
     '(save-restriction (widen) (buffer-string))',
     '(buffer-string)'),
)
SURVIVORS = {
    'apply-buffer-drops-modified-check':
        'Equivalent since slice 0i (L14): `techo-in-apply` defers first when any buffer visiting the file '
        'under any name is modified, and the buffer apply then works in is one of those, so its own check '
        'can never see a modified buffer. Its spec reached it only through the file-name gap.',
}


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
     '((not (equal (buffer-string) (plist-get disk :text)))\n           (techo-in-review db id row seen "file-changed"))',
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
     '(not (equal (buffer-string) (plist-get disk :text)))',
     '(not (verify-visited-file-modtime))'),
    ('apply-compares-node-only',
     'incoming-write.el',
     '(not (equal (buffer-string) (plist-get disk :text)))',
     '(and (= (length positions) 1)\n'
     '                (not (equal (plist-get seen :image)\n'
     '                            (save-excursion (goto-char (car positions)) (techo-org-tags-node-text)))))'),
    ('cache-stale-trusts-modtime',
     'incoming-write.el',
     '(not (equal (with-current-buffer buffer\n                           (save-restriction (widen) (buffer-string)))\n'
     '                         (techo-in-disk-text file)))',
     '(not (verify-visited-file-modtime buffer))'),
)


# Slice 0i, the local boundary (local-boundary.md), written from the code.
# The incoming write's own rules, and those of local-boundary.el that only
# a live incoming write shows; local-boundary.el's others are in
# check-local-boundary-mutations.py.
SLICE_0I = (
    # L11, L14: a guard by file name.
    ('dirty-by-name-only',
     'incoming-write.el',
     "(cl-some #'buffer-modified-p (techo-lb-buffers file))",
     '(let ((b (get-file-buffer file))) (and b (buffer-modified-p b)))'),
    ('cache-stale-by-name-only',
     'incoming-write.el',
     '                         (techo-in-disk-text file))))\n           (techo-lb-buffers file)))',
     '                         (techo-in-disk-text file))))\n           (delq nil (list (get-file-buffer file)))))'),
    ('apply-finds-buffer-by-name',
     'incoming-write.el',
     '(let* ((buffers (techo-lb-buffers file))',
     '(let* ((buffers (delq nil (list (get-file-buffer file))))'),
    ('buffers-without-file-numbers',
     'local-boundary.el',
     "(and identity\n                       (equal (buffer-local-value 'buffer-file-number buffer) identity))",
     'nil'),
    # L4: an untouched intent.
    ('recover-reviews-untouched-intent',
     'incoming-write.el',
     '((techo-in-untouched-p seen row) (techo-in-retire db id (car row)))',
     '(nil nil)'),
    ('ack-reviews-untouched-intent',
     'incoming-write.el',
     '(if (techo-in-untouched-p seen row)\n                     (techo-in-retire db id token)',
     '(if nil\n                     (techo-in-retire db id token)'),
    ('untouched-means-the-target',
     'incoming-write.el',
     "(techo-in-same-image-p (plist-get seen :image) (nth 3 row))))",
     "(techo-in-same-image-p (plist-get seen :image) (nth 4 row))))"),
    ('retire-keeps-the-intent',
     'incoming-write.el',
     '"DELETE FROM intent WHERE token=? AND id=?"',
     '"UPDATE intent SET token=token WHERE token=? AND id=?"'),
    ('retire-drops-the-incoming-work',
     'incoming-write.el',
     '(techo-lb-exec db "DELETE FROM intent WHERE token=? AND id=?" (list token id))',
     '(techo-lb-exec db "DELETE FROM intent WHERE token=? AND id=?" (list token id))\n'
     '  (techo-lb-exec db "DELETE FROM inbox WHERE id=?" (list id))'),
    # L2: durable before the acknowledgment.
    ('ack-skips-the-durability-sync',
     'incoming-write.el',
     '(funcall techo-lb-sync-function (list file (file-name-directory (file-truename file))))',
     'nil'),
    ('write-with-fsync-off',
     'local-boundary.el',
     '(write-region-inhibit-fsync nil)',
     '(write-region-inhibit-fsync t)'),
    # L8: the worker's own write is recorded.
    ('ack-forgets-its-own-write',
     'incoming-write.el',
     '(when receipt (techo-lb-record db file receipt))',
     'nil'),
    # L3, L10: what the write may and may not do.
    ('closed-file-visited',
     'incoming-write.el',
     '(let* ((buffers (techo-lb-buffers file))',
     '(let* ((buffers (list (find-file-noselect file)))'),
    ('closed-file-runs-mode-hooks',
     'incoming-write.el',
     '(delay-mode-hooks (org-mode))',
     '(org-mode)'),
    ('unwritable-file-written',
     'incoming-write.el',
     '((techo-in-unwritable-p file) "file-unwritable")',
     '(nil "file-unwritable")'),
    ('file-encoding-not-checked',
     'incoming-write.el',
     '((or (plist-get disk :refused)',
     '((or (ignore disk)'),
    ('write-adds-a-final-newline',
     'incoming-write.el',
     '                        file start end (nth 4 row)\n',
     '                        file start end (if (string-suffix-p "\n" (nth 4 row)) (nth 4 row) (concat (nth 4 row) "\n"))\n'),
    ('live-write-takes-a-lock',
     'local-boundary.el',
     '(old (buffer-substring-no-properties start end))\n         (create-lockfiles nil)',
     '(old (buffer-substring-no-properties start end))\n         (create-lockfiles t)'),
    ('failed-write-leaves-the-remote-text',
     'local-boundary.el',
     '                 (changed\n                  (let ((buffer-undo-list t))',
     '                 ((ignore changed)\n                  (let ((buffer-undo-list t))'),
    # L9: the person's view and undo.
    # Not the replacement's own save-excursion: apply's, around it, restores
    # point as well, so mutating the inner one alone changes nothing.
    ('apply-moves-point',
     'incoming-write.el',
     '(save-excursion\n             (goto-char (car positions))\n             (if (not',
     '(progn\n             (goto-char (car positions))\n             (if (not'),
    ('replace-wholesale',
     'local-boundary.el',
     '(replace-region-contents start end (lambda () text))))',
     '(delete-region start end) (goto-char start) (insert text)))'),
    ('undo-keeps-the-remote-change',
     'local-boundary.el',
     '(unless (eq undo t) (setq buffer-undo-list nil))',
     'nil'),
    ('visited-modtime-not-updated',
     'local-boundary.el',
     '(set-visited-file-modtime (file-attribute-modification-time attributes))',
     '(ignore attributes)'),
    ('file-number-left-stale',
     'local-boundary.el',
     '(setq buffer-file-number (file-attribute-file-identifier attributes))',
     'nil'),
)


# The fix round of slice 0i, written from the code, and the 0i review's blind
# mutants of incoming-write.el under their own names (B14 to B16), on the
# code as it now is.
FIX_ROUND = (
    # S1: the bytes, the cookie, the receipt.
    ('B15-closed-path-text-by-emacs-not-contract',
     'incoming-write.el',
     '(insert (plist-get disk :text))',
     '(insert (with-temp-buffer (insert-file-contents file) (buffer-string)))'),
    ('buffer-coding-not-checked',
     'incoming-write.el',
     "(and buffers (not (techo-lb-utf-8-coding-p\n                                  (buffer-local-value 'buffer-file-coding-system (car buffers))))))",
     'nil)'),
    ('buffer-marked-from-the-disk-after-the-rename',
     'local-boundary.el',
     '(set-visited-file-modtime (file-attribute-modification-time attributes))',
     '(set-visited-file-modtime)'),
    # S2: a change underneath; the record; the blocked writes.
    ('write-not-told-what-was-read',
     'incoming-write.el',
     '(plist-get disk :attributes))))',
     'nil)))'),
    ('changed-underneath-not-retried',
     'incoming-write.el',
     "(if retried '(deferred changed-underneath) (techo-in-apply db plan cut t))",
     "'(deferred changed-underneath)"),
    ('changed-underneath-retried-for-ever',
     'incoming-write.el',
     "(if retried '(deferred changed-underneath) (techo-in-apply db plan cut t))",
     '(techo-in-apply db plan cut t)'),
    ('record-from-the-disk-not-the-receipt',
     'incoming-write.el',
     '(when receipt (techo-lb-record db file receipt))',
     '(when receipt (techo-lb-record db file))'),
    ('moved-buffer-edited',
     'incoming-write.el',
     "((cl-some (lambda (buffer) (techo-lb-buffer-moved-p buffer file)) buffers)\n           '(deferred buffer-file-moved))",
     '(nil nil)'),
    ('two-buffers-written',
     'incoming-write.el',
     "((cdr buffers) '(deferred two-buffers))",
     '(nil nil)'),
    ('owner-not-checked',
     'incoming-write.el',
     '((not (eql (file-attribute-user-id attributes) (user-uid))) "file-owner")',
     '(nil "file-owner")'),
    ('directory-not-checked',
     'incoming-write.el',
     '((not (file-writable-p (file-name-directory real))) "directory-unwritable")',
     '(nil "directory-unwritable")'),
    ('hard-link-not-checked',
     'incoming-write.el',
     '((> (file-attribute-link-number attributes) 1) "file-hard-linked")',
     '(nil "file-hard-linked")'),
    ('read-only-buffer-not-checked',
     'incoming-write.el',
     "((and buffers (buffer-local-value 'buffer-read-only (car buffers))) \"buffer-read-only\")",
     '(nil "buffer-read-only")'),
    ('read-only-text-not-checked',
     'incoming-write.el',
     "(if (text-property-not-all start end 'read-only nil)",
     '(if nil'),
    ('blocked-review-keeps-no-state',
     'incoming-write.el',
     '(blocked (techo-in-review db id row (techo-in-observe file id) blocked (techo-in-write-state file)))',
     '(blocked (techo-in-review db id row (techo-in-observe file id) blocked))'),
    ('blocked-review-never-released',
     'incoming-write.el',
     '(techo-lb-exec db "DELETE FROM review WHERE id=?" (list id))',
     'nil'),
    ('every-review-released',
     'incoming-write.el',
     '(when (and row (member (car row) techo-in-state-reasons) (cadr row)',
     '(when (and row'),
    ('write-state-ignores-the-directory',
     'incoming-write.el',
     '(list (techo-lb-stat real) (techo-lb-stat dir) (file-modes dir)',
     '(list (techo-lb-stat real)'),
    ('write-state-ignores-buffers',
     'incoming-write.el',
     "(list buffer-read-only (buffer-modified-tick) buffer-file-coding-system\n"
     "                             (save-restriction (widen) (text-property-not-all (point-min) (point-max) 'read-only nil)))",
     'nil'),
    # The review's blind mutants B14 and B16, on the code as it now is.
    ('B14-stale-check-first-buffer-only',
     'incoming-write.el',
     '                         (techo-in-disk-text file))))\n           (techo-lb-buffers file)))',
     '                         (techo-in-disk-text file))))\n           (seq-take (techo-lb-buffers file) 1)))'),
    ('B16-ack-syncs-dir-before-record-not-file',
     'incoming-write.el',
     '(funcall techo-lb-sync-function (list file (file-name-directory (file-truename file))))',
     '(funcall techo-lb-sync-function (list (file-name-directory (file-truename file)) file))'),
)


SUITE = Suite(
    title='Incoming-write mutation evidence',
    intro=('Mutants of [incoming-write.el](incoming-write.el), and of the parts of\n'
           '[local-boundary.el](local-boundary.el) only a live incoming write shows, against the\n'
           'whole ERT suite in [check-incoming-writes.el](check-incoming-writes.el). Crash specs use\n'
           'real SIGKILL checkpoints, files and SQLite WAL transactions.'),
    files=FILES,
    checks=(Check('check-incoming-writes.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-incoming-writes.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-in-'),),
    mutants=tuple(Mutant(name, 'incoming-write.el', old, new, tests) for name, old, new, tests in MUTATIONS)
    + tuple(Mutant(*row) for row in REVIEW + SECOND + SLICE_0I + FIX_ROUND),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
