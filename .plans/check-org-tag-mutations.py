"""Mutants of the Org tag boundary, each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('org-tags.el', 'tag-normalize.el', 'check-org-tags.el',
         'probe-save-recovery.el', 'probe-task-promotion.el', 'tag-normalization-results.json',
         'local-boundary.el', 'body-contract.el', 'identity-shell.el')
MUTATIONS = []


def mutant(name, file, old, new, *tests):
    MUTATIONS.append((name, file, old, new, tests))


mutant('borrow-parent-property', 'org-tags.el',
       '(list :status \'absent)))\n        (goto-char (car block))',
       '(let ((v (org-entry-get nil "TECHO_TAGS" t)))\n'
       '                (if v (techo-org-tags-decode v) (list :status \'absent)))))\n'
       '        (goto-char (car block))', 'direct-property-only')
mutant('allow-duplicate-properties', 'org-tags.el', '(> (length values) 1)', '(> (length values) 2)',
       'duplicate-property-invalid')
mutant('ignore-continuation-marker', 'org-tags.el',
       '(when (match-string 1) (setq continuation t))', '(when nil (setq continuation t))', 'continuation-invalid')
mutant('reader-moves-point', 'org-tags.el',
       '(save-excursion\n    (let ((block', '(progn\n    (let ((block', 'unicode-file-read-is-pure')
mutant('empty-array-means-absent', 'org-tags.el',
       '(list :status \'present :tags value)',
       '(if (= (length value) 0) (list :status \'absent) (list :status \'present :tags value))', 'empty-is-present')
mutant('borrow-native-tags', 'org-tags.el',
       '((null values) (list :status \'absent))',
       '((null values) (list :status \'present :tags (vconcat (org-get-tags))))', 'native-labels-are-not-node-tags')
mutant('broken-drawer-means-absent', 'org-tags.el',
       '(list :status \'invalid)\n              (list :status \'absent)',
       '(list :status \'absent)\n              (list :status \'absent)', 'unterminated-drawer-invalid')
mutant('bad-json-values-accepted', 'org-tags.el',
       '(list :status \'invalid)))\n    (json-error', '(list :status \'present :tags value)))\n    (json-error',
       'invalid-json-shapes')
mutant('fifty-refused', 'org-tags.el', '(<= (length value) 50)', '(< (length value) 50)',
       'fifty-raw-members-accepted')
mutant('fifty-one-accepted', 'org-tags.el', '(<= (length value) 50)', '(<= (length value) 51)',
       'fifty-one-raw-members-refused')
mutant('raw-cap-not-enforced', 'org-tags.el',
       '(cl-every (lambda (s) (<= (length s) 256)) value)',
       '(cl-every (lambda (s) (<= (length s) 257)) value)', 'raw-length-cap')
mutant('reader-refuses-valid-raw-limit', 'org-tags.el',
       '(cl-every (lambda (s) (<= (length s) 256)) value)',
       '(cl-every (lambda (s) (< (length s) 256)) value)', 'raw-limit-accepted-before-folding')
mutant('writer-refuses-valid-raw-limit', 'org-tags.el',
       '(cl-every (lambda (s) (<= (length s) 256)) tags)',
       '(cl-every (lambda (s) (< (length s) 256)) tags)', 'raw-limit-accepted-before-folding')
mutant('json-bytes-inserted-as-text', 'org-tags.el',
       '(decode-coding-string (json-serialize tags) \'utf-8)', '(json-serialize tags)',
       'write-preserves-siblings-and-prose')
mutant('file-node-not-found', 'org-tags.el',
       '(when (and (org-before-first-heading-p)', '(when (and nil', 'write-file-property')
mutant('dirty-buffer-not-deferred', 'org-tags.el', '(if (buffer-modified-p)', '(if nil',
       'write-defers-modified-buffer')
mutant('stale-node-not-checked', 'org-tags.el',
       '(not (equal expected (techo-org-tags-node-text)))', 'nil', 'write-refuses-stale-node')
mutant('duplicate-id-accepted', 'org-tags.el', '(/= (length positions) 1)', '(< (length positions) 1)',
       'write-refuses-duplicate-id')
mutant('bad-property-overwritten', 'org-tags.el',
       '(eq (plist-get (techo-org-tags-read) :status) \'invalid)', 'nil', 'write-refuses-invalid-property')
mutant('bad-outgoing-array-accepted', 'org-tags.el',
       '(unless (and (vectorp tags) (cl-every #\'stringp tags)\n'
       '               (<= (length tags) 50)\n'
       '               (cl-every (lambda (s) (<= (length s) 256)) tags))',
       '(unless t', 'write-rejects-invalid-array-without-edit')
mutant('wrong-id-selected', 'org-tags.el',
       '(when (equal (org-entry-get nil "ID" nil t) id)',
       '(when (org-entry-get nil "ID" nil t)', 'write-refuses-missing-id')
mutant('json-strings-interpolated', 'org-tags.el',
       '(decode-coding-string (json-serialize tags) \'utf-8)',
       '(concat "[" (mapconcat (lambda (s) (concat "\\\"" s "\\\"")) tags ",") "]")',
       'json-escaping-round-trip')
mutant('ascii-preview-not-folded', 'tag-normalize.el',
       '(if (<= ?A c ?Z) (+ c 32) c)', 'c', 'safe-ascii-preview')
mutant('unicode-preview-trusted', 'tag-normalize.el',
       '(and (stringp raw) (cl-every (lambda (c) (< c 128)) raw))', '(stringp raw)',
       'safe-unicode-preview-unverified')
mutant('ascii-control-accepted', 'tag-normalize.el', '(< c 32)', '(< c 0)', 'safe-ascii-refuses-control')
mutant('ascii-preview-uses-buffer-case-table', 'tag-normalize.el',
       '(if (<= ?A c ?Z) (+ c 32) c)', '(if (<= ?A c ?Z) (aref (downcase (string c)) 0) c)',
       'safe-ascii-independent-of-buffer-case-table')
mutant('known-canonical-words-refolded', 'tag-normalize.el',
       '(if (member raw known) raw (techo-tag-preview-safe raw))',
       '(techo-tag-preview-safe raw)', 'known-words-and-new-ascii-provable')
mutant('new-word-trusted-by-unrelated-base', 'tag-normalize.el',
       '(member raw known)', 'known', 'unproved-word-not-trusted-by-known-data')
mutant('new-ascii-word-not-normalized', 'tag-normalize.el',
       '(if (member raw known) raw (techo-tag-preview-safe raw))',
       'raw', 'known-words-and-new-ascii-provable')
mutant('tag-only-save-not-indexed', 'probe-save-recovery.el',
       ' OR local.tags IS NOT excluded.tags', '', 'crash-tag-only-save')
mutant('null-to-empty-save-not-indexed', 'probe-save-recovery.el',
       'local.tags IS NOT excluded.tags', 'local.tags <> excluded.tags', 'crash-omitted-to-empty')
mutant('frozen-tag-field-lost', 'probe-save-recovery.el',
       'SELECT id,7,generation,body,tags FROM local', 'SELECT id,7,generation,body,NULL FROM local',
       'crash-frozen-tags-preserved')
mutant('base-mutated-by-local-scan', 'probe-save-recovery.el',
       '(list (car row) (nth 2 row))))))',
       '(list (car row) (nth 2 row)))\n'
       '      (sqlite-execute db "UPDATE base SET tags=? WHERE id=?" (list (nth 2 row) (car row))))))',
       'crash-base-pinned')
mutant('same-raw-ack-lost', 'probe-save-recovery.el',
       'WHERE id=? AND raw_tags IS NOT ?', 'WHERE id=? AND ? IS NOT NULL', 'crash-normalization-ack-preserved')
mutant('superseded-ack-kept', 'probe-save-recovery.el',
       'WHERE id=? AND raw_tags IS NOT ?', 'WHERE id=? AND raw_tags IS ?', 'crash-superseded-ack-retired')
mutant('local-transaction-removed', 'probe-save-recovery.el',
       '(techo-lb-transaction db\n      (dolist (result results)',
       '(progn db\n      (dolist (result results)', 'crash-transaction-rolls-back')
mutant('absent-indexed-as-empty', 'probe-save-recovery.el',
       "(tags (pcase (plist-get field :status)\n                   ('absent nil)",
       "(tags (pcase (plist-get field :status)\n                   ('absent \"[]\")",
       'crash-absent-is-not-empty')
mutant('promoted-property-dropped', 'probe-task-promotion.el',
       '(org-entry-put nil "TECHO_KIND" "task"))',
       '(org-entry-put nil "TECHO_KIND" "task")\n        (org-entry-delete nil "TECHO_TAGS"))',
       'promotion-keeps-direct-server-tags')
mutant('promotion-borrows-source-tags', 'probe-task-promotion.el',
       '(org-entry-put nil "TECHO_KIND" "task"))',
       '(org-entry-put nil "TECHO_KIND" "task")\n'
       '        (unless (org-entry-get nil "TECHO_TAGS")\n'
       '          (org-entry-put nil "TECHO_TAGS" "[\\\"note-only\\\"]")))',
       'promotion-does-not-inherit-server-tags')

# Slice 0g: the server's refused lists, the U+FE0F strip and classification,
# written from the code.
mutant('refused-c1-controls-accepted', 'tag-normalize.el',
       '(control (#x0 . #x1f) (#x7f . #x9f))', '(control (#x0 . #x1f) (#x7f . #x7f))',
       'refused-list-edges', 'refused-anywhere-in-the-word', 'refused-counts-match-the-server')
mutant('refused-line-break-short', 'tag-normalize.el',
       '(line-break (#x2028 . #x2029))', '(line-break (#x2028 . #x2028))',
       'refused-list-edges', 'refused-counts-match-the-server')
mutant('refused-noncharacters-one-plane-short', 'tag-normalize.el',
       '(number-sequence 0 16)))', '(number-sequence 0 15)))',
       'refused-list-edges', 'refused-anywhere-in-the-word', 'refused-counts-match-the-server')
mutant('refused-variation-selectors-short', 'tag-normalize.el',
       '(#xfe00 . #xfe0f) (#xfeff . #xfeff)', '(#xfe00 . #xfe0e) (#xfeff . #xfeff)',
       'refused-emoji-variation-selector', 'refused-list-edges')
mutant('refused-forgets-format-characters', 'tag-normalize.el',
       '(#xfff9 . #xfffb) (#x13430 . #x1343f)', '', 'refused-list-edges', 'refused-counts-match-the-server')
mutant('refused-forgets-blank-looking-characters', 'tag-normalize.el',
       '(#x2800 . #x2800) (#x16fe4 . #x16fe4) (#x1d159 . #x1d159)', '',
       'refused-list-edges', 'refused-anywhere-in-the-word', 'refused-counts-match-the-server')
mutant('refused-tag-characters-short', 'tag-normalize.el',
       '(#xe0000 . #xe0fff)\n', '(#xe0000 . #xe007f)\n',
       'refused-list-edges', 'refused-anywhere-in-the-word', 'refused-counts-match-the-server')
mutant('refused-private-plane-16-accepted', 'tag-normalize.el',
       '(#xf0000 . #xffffd) (#x100000 . #x10fffd)', '(#xf0000 . #xffffd)',
       'refused-list-edges', 'refused-anywhere-in-the-word', 'refused-counts-match-the-server')
mutant('refused-claims-a-visible-character', 'tag-normalize.el',
       '(private-use (#xe000 . #xf8ff)', '(private-use (#x2764 . #x2764) (#xe000 . #xf8ff)',
       'refused-claims-nothing-it-cannot-prove', 'refused-counts-match-the-server')
mutant('refused-first-character-only', 'tag-normalize.el',
       '(t (cl-loop for c across raw', '(t (cl-loop for c across (substring raw 0 (min 1 (length raw)))',
       'refused-emoji-variation-selector', 'refused-anywhere-in-the-word')
mutant('refused-index-off-by-one', 'tag-normalize.el',
       '                    for i from 0\n', '                    for i from 1\n',
       'refused-emoji-variation-selector', 'refused-anywhere-in-the-word')
mutant('refused-blank-not-judged', 'tag-normalize.el',
       "((cl-every (lambda (c) (memq c techo-tag-space-chars)) raw) (list :reason 'blank))",
       '(nil nil)', 'refused-blank')
mutant('refused-space-list-short', 'tag-normalize.el',
       '#x2009 #x200a #x202f #x205f #x3000)', '#x2009 #x200a #x202f #x205f)', 'refused-blank')
mutant('refused-raw-cap-off-by-one', 'tag-normalize.el',
       "((> (length raw) 256) (list :reason 'too-long))", "((> (length raw) 257) (list :reason 'too-long))",
       'refused-raw-cap')
mutant('strip-drops-every-variation-selector', 'tag-normalize.el',
       '(string-replace "\\uFE0F" "" raw)', '(replace-regexp-in-string "[\\uFE00-\\uFE0F]" "" raw)',
       'strip-fe0f-offer')
mutant('strip-offers-a-still-refused-word', 'tag-normalize.el',
       "(unless (eq (car (techo-tag-classify stripped nil)) 'refused) stripped)", 'stripped',
       'strip-fe0f-offer', 'strip-offers-nothing-the-classifier-refuses')
# The fix round of slice 0g, written from the code.
mutant('strip-checks-only-the-lists', 'tag-normalize.el',
       "(unless (eq (car (techo-tag-classify stripped nil)) 'refused) stripped)",
       '(unless (techo-tag-refusal stripped) stripped)', 'strip-offers-nothing-the-classifier-refuses')
mutant('nil-is-a-word', 'tag-normalize.el',
       '(cond ((not (stringp raw)) (signal', '(cond ((not (or (null raw) (stringp raw))) (signal',
       'only-words-are-judged')
mutant('unibyte-bytes-are-a-word', 'tag-normalize.el',
       '(cl-find-if (lambda (b) (> b 127)) raw)', 'nil', 'only-words-are-judged')
mutant('refused-lists-claim-a-combining-mark', 'tag-normalize.el',
       '(#x2800 . #x2800) (#x16fe4 . #x16fe4)', '(#x2800 . #x2800) (#x301 . #x301) (#x16fe4 . #x16fe4)',
       'refused-characters-survive-folding', 'refused-lists-match-the-recorded-server')
mutant('strip-offered-without-fe0f', 'tag-normalize.el',
       '(when (cl-position #xfe0f raw)', '(when t', 'strip-fe0f-offer')
mutant('classify-refuses-a-stored-word', 'tag-normalize.el',
       '(let ((preview (techo-tag-preview-with-known raw known)))',
       "(let ((preview (if (techo-tag-refusal raw) 'unverified (techo-tag-preview-with-known raw known))))",
       'classify-stored-first-then-refused')
mutant('classify-unproven-as-refused', 'tag-normalize.el',
       "(t (cons 'unproven raw))", "(t (cons 'refused nil))", 'classify-stored-first-then-refused')
mutant('classify-ascii-rule-ignored', 'tag-normalize.el',
       "((eq preview 'invalid)", "((eq preview 'never)", 'classify-stored-first-then-refused')


# Slice 0i: L15, written from the code.
mutant('file-drawer-after-comments-unseen', 'org-tags.el',
       '(while (looking-at-p "[ \\t]*#\\\\(?:[ \\t].*\\\\)?$") (forward-line 1))', 'nil',
       'file-drawer-after-comment-lines')
mutant('file-drawer-after-a-blank-line', 'org-tags.el',
       '(while (looking-at-p "[ \\t]*#\\\\(?:[ \\t].*\\\\)?$") (forward-line 1))',
       '(while (looking-at-p "[ \\t]*\\\\(?:#\\\\(?:[ \\t].*\\\\)?\\\\)?$") (forward-line 1))',
       'file-drawer-after-comment-lines')


# The 2026-11-29 review's mutants, written without reading the tests. A name in
# SURVIVORS is one the suite does not catch: either the slice that will, or
# the proof that no input can tell it from the original.
REVIEW = (
    ('preview-64-to-65',
     'tag-normalize.el',
     '(if (<= 1 (length tag) 64) tag',
     '(if (<= 1 (length tag) 65) tag'),
    ('preview-raw-256-to-300',
     'tag-normalize.el',
     '(if (or (> (length raw) 256) (cl-some',
     '(if (or (> (length raw) 300) (cl-some'),
    ('preview-accepts-DEL',
     'tag-normalize.el',
     '(or (< c 32) (= c 127))',
     '(< c 32)'),
    ('reader-case-sensitive',
     'org-tags.el',
     '(case-fold-search t)',
     '(case-fold-search nil)'),
    ('reader-heading-broken-drawer-absent',
     'org-tags.el',
     '(org-back-to-heading t) (forward-line 1)',
     '(org-back-to-heading t)'),
    ('reader-ignores-planning-lines',
     'org-tags.el',
     '(while (looking-at-p org-planning-line-re) (forward-line 1))',
     'nil'),
)
SURVIVORS = {}


# A second blind set, from the 2026-11-30 review of slice 0b: written after the
# first set's specs existed, without reading them.
SECOND = (
    ('reader-unindented-broken-drawer-only',
     'org-tags.el',
     '"[ \\t]*:PROPERTIES:[ \\t]*$"',
     '":PROPERTIES:[ \\t]*$"'),
    ('reader-ignores-indented-property',
     'org-tags.el',
     '"^[ \\t]*:TECHO_TAGS',
     '"^:TECHO_TAGS'),
    ('encode-allows-51',
     'org-tags.el',
     '(<= (length tags) 50)',
     '(<= (length tags) 51)'),
    ('encode-allows-257',
     'org-tags.el',
     '(lambda (s) (<= (length s) 256)) tags)',
     '(lambda (s) (<= (length s) 257)) tags)'),
    ('write-ignores-narrowing',
     'org-tags.el',
     '(widen)',
     'nil'),
    ('write-not-atomic',
     'org-tags.el',
     '(atomic-change-group (org-entry-put nil "TECHO_TAGS" json))',
     '(progn (org-entry-put nil "TECHO_TAGS" json))'),
    ('reader-search-unbounded',
     'org-tags.el',
     '(cdr block) t)',
     'nil t)'),
    ('preview-accepts-empty',
     'tag-normalize.el',
     '(if (<= 1 (length tag) 64) tag',
     '(if (<= 0 (length tag) 64) tag'),
    ('preview-latin1-as-ascii',
     'tag-normalize.el',
     '(cl-every (lambda (c) (< c 128)) raw)',
     '(cl-every (lambda (c) (< c 256)) raw)'),
    ('preview-accepts-unit-separator',
     'tag-normalize.el',
     '(or (< c 32) (= c 127))',
     '(or (< c 31) (= c 127))'),
    ('preview-collapses-dashes',
     'tag-normalize.el',
     '(replace-regexp-in-string " +" "-"',
     '(replace-regexp-in-string "[ -]+" "-"'),
    ('preview-trims-dashes',
     'tag-normalize.el',
     '(string-trim lower " +" " +")',
     '(string-trim lower "[ -]+" "[ -]+")'),
    ('candidate-cap-65',
     'tag-normalize.el',
     '(if (and (<= 1 (length tag) 64)',
     '(if (and (<= 1 (length tag) 65)'),
    # Not blind: near neighbours of the set above, written with its specs,
    # other wrong ways to break the same rules.
    ('drawer-check-spaces-only',
     'org-tags.el',
     '"[ \\t]*:PROPERTIES:[ \\t]*$"',
     '" *:PROPERTIES:[ \\t]*$"'),
    ('drawer-check-bare-line-only',
     'org-tags.el',
     '"[ \\t]*:PROPERTIES:[ \\t]*$"',
     '"[ \\t]*:PROPERTIES:$"'),
    ('drawer-check-case-sensitive',
     'org-tags.el',
     '(looking-at-p "[ \\t]*:PROPERTIES:[ \\t]*$")',
     '(let ((case-fold-search nil)) (looking-at-p "[ \\t]*:PROPERTIES:[ \\t]*$"))'),
    ('drawer-check-unanchored',
     'org-tags.el',
     '(looking-at-p "[ \\t]*:PROPERTIES:[ \\t]*$")',
     '(looking-at-p ".*:PROPERTIES:")'),
    ('property-search-spaces-only',
     'org-tags.el',
     '"^[ \\t]*:TECHO_TAGS',
     '"^ *:TECHO_TAGS'),
    ('encode-counts-distinct',
     'org-tags.el',
     '(<= (length tags) 50)',
     '(<= (length (delete-dups (append tags nil))) 50)'),
    ('encode-checks-first-member-only',
     'org-tags.el',
     '(cl-every (lambda (s) (<= (length s) 256)) tags)',
     '(cl-every (lambda (s) (<= (length s) 256)) (seq-take tags 1))'),
    ('encode-counts-bytes',
     'org-tags.el',
     '(lambda (s) (<= (length s) 256)) tags)',
     '(lambda (s) (<= (string-bytes s) 256)) tags)'),
    ('decode-counts-bytes',
     'org-tags.el',
     '(cl-every (lambda (s) (<= (length s) 256)) value)',
     '(cl-every (lambda (s) (<= (string-bytes s) 256)) value)'),
    ('write-loses-narrowing',
     'org-tags.el',
     '(save-restriction\n        (widen)',
     '(progn\n        (widen)'),
    ('write-moves-point',
     'org-tags.el',
     '(save-excursion\n      (save-restriction',
     '(progn\n      (save-restriction'),
    ('write-widens-only-to-find',
     'org-tags.el',
     '(widen)\n        (let ((positions (techo-org-tags-positions id)))',
     'nil\n        (let ((positions (save-restriction (widen) (techo-org-tags-positions id))))'),
    ('write-swallows-interruption',
     'org-tags.el',
     '(atomic-change-group (org-entry-put nil "TECHO_TAGS" json))',
     '(ignore-errors (atomic-change-group (org-entry-put nil "TECHO_TAGS" json)))'),
    ('preview-empty-judged-before-trim',
     'tag-normalize.el',
     "(if (<= 1 (length tag) 64) tag 'invalid)",
     "(if (and (> (length raw) 0) (<= (length tag) 64)) tag 'invalid)"),
    ('preview-accepts-null',
     'tag-normalize.el',
     '(or (< c 32) (= c 127))',
     '(or (<= 1 c 31) (= c 127))'),
    ('preview-controls-judged-after-trim',
     'tag-normalize.el',
     '(= c 127))) raw))',
     '(= c 127))) (string-trim raw)))'),
    ('preview-c1-as-ascii',
     'tag-normalize.el',
     '(cl-every (lambda (c) (< c 128)) raw)',
     '(cl-every (lambda (c) (<= c 128)) raw)'),
    ('candidate-accepts-empty',
     'tag-normalize.el',
     '(if (and (<= 1 (length tag) 64)',
     '(if (and (<= 0 (length tag) 64)'),
    ('candidate-raw-cap-257',
     'tag-normalize.el',
     '(not (stringp raw)) (> (length raw) 256)',
     '(not (stringp raw)) (> (length raw) 257)'),
)


# The read-only review of slice 0g: its blind mutants that the suite missed. Its
# raw-cap-counts-bytes mutant was killed already.
REVIEW_0G = (
    ('el-strip-first-fe0f-only',
     'tag-normalize.el',
     '(let ((stripped (string-replace "\\uFE0F" "" raw)))',
     '(let ((stripped (let ((i (cl-position #xfe0f raw))) (concat (substring raw 0 i) (substring raw (1+ i))))))'),
    ('el-space-list-drops-u2005',
     'tag-normalize.el',
     '#x2003 #x2004 #x2005 #x2006',
     '#x2003 #x2004 #x2006'),
    ('el-invisible-swaps-lrm-for-e-acute',
     'tag-normalize.el',
     '(invisible (#xad . #xad) (#x34f . #x34f) (#x61c . #x61c) (#x115f . #x1160)\n'
     '               (#x17b4 . #x17b5) (#x180b . #x180f) (#x200b . #x200f)',
     '(invisible (#xad . #xad) (#xe9 . #xe9) (#x34f . #x34f) (#x61c . #x61c) (#x115f . #x1160)\n'
     '               (#x17b4 . #x17b5) (#x180b . #x180f) (#x200b . #x200d) (#x200f . #x200f)'),
    ('el-known-matched-ignoring-case',
     'tag-normalize.el',
     '(if (member raw known) raw (techo-tag-preview-safe raw))',
     '(if (member-ignore-case raw known) raw (techo-tag-preview-safe raw))'),
)


SUITE = Suite(
    title='Org tag boundary mutation evidence',
    intro=('Mutants of the Org tag reader, writer, preview and the two probes against the\n'
           'whole ERT suite in [check-org-tags.el](check-org-tags.el). Persistence specs use\n'
           'real disposable Emacs children, SIGKILL, files and SQLite WAL transactions.'),
    files=FILES,
    checks=(Check('check-org-tags.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-org-tags.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-tags-'),),
    mutants=tuple(Mutant(*row) for row in MUTATIONS) + tuple(Mutant(*row) for row in REVIEW + SECOND + REVIEW_0G),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
