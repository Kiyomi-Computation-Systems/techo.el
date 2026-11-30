"""Mutants of the Org tag boundary, each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('org-tags.el', 'tag-normalize.el', 'check-org-tags.el',
         'probe-save-recovery.el', 'probe-task-promotion.el')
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
       '(with-sqlite-transaction db\n      (techo-probe-scan db dir)',
       '(progn db\n      (techo-probe-scan db dir)', 'crash-transaction-rolls-back')
mutant('absent-indexed-as-empty', 'probe-save-recovery.el',
       "(tags (pcase (plist-get field :status)\n                     ('absent nil)",
       "(tags (pcase (plist-get field :status)\n                     ('absent \"[]\")",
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


SUITE = Suite(
    title='Org tag boundary mutation evidence',
    intro=('Mutants of the Org tag reader, writer, preview and the two probes against the\n'
           'whole ERT suite in [check-org-tags.el](check-org-tags.el). Persistence specs use\n'
           'real disposable Emacs children, SIGKILL, files and SQLite WAL transactions.'),
    files=FILES,
    checks=(Check('check-org-tags.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-org-tags.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-tags-'),),
    mutants=tuple(Mutant(*row) for row in MUTATIONS) + tuple(Mutant(*row) for row in REVIEW + SECOND),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
