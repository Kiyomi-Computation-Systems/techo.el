"""Mutants of the scan's guards, techo-scan.el (slice M5 A2), against its own ERT suite.

Only the guards on a person's text (AGENTS.md): a file's name that is taken
or would never be seen again, a node in two places, and one whose ID stands
in a file that cannot be read. Each names the spec written to kill it, and a
run meets those specs alone: the file's others hold rules that get no mutant,
and a whole run would fail for each of them.
"""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
SCAN = 'techo-scan.el'
FILES = (SCAN, 'techo-note.el', 'techo-outside.el', 'test/techo-scan-test.el')
ERT = 'scan-ert'

MUTANTS = (
    # A name is taken: org-format.md, "Local files".
    ('name-there-is-free', "(cond ((funcall in :names name) 'there)", "(cond (nil 'there)",
     'a-name-with-anything-at-it-is-taken'),
    ('name-compared-with-its-case', '(ucs-normalize-NFC-string (downcase (upcase (ucs-normalize-NFC-string name)))))',
     '(ucs-normalize-NFC-string name))', 'a-name-with-anything-at-it-is-taken'),
    ('name-of-a-trash-is-free', "((funcall in :names trash) 'trash)", "(nil 'trash)",
     'a-name-whose-trash-or-archive-is-there-is-taken'),
    ('name-of-an-archive-is-free', "((funcall in :names archive) 'archive)", "(nil 'archive)",
     'a-name-whose-trash-or-archive-is-there-is-taken'),
    ('name-a-buffer-visits-is-free', "((funcall any :visited) 'visited)", "(nil 'visited)",
     'a-name-a-buffer-visits-is-taken'),
    ('name-with-an-auto-save-is-free', "((funcall in :names (concat \"#\" name \"#\")) 'auto-save)", "(nil 'auto-save)",
     'a-name-with-unsaved-work-beside-it-is-taken'),
    ('name-with-a-lock-is-free', "((funcall in :names (concat \".#\" name)) 'lock)", "(nil 'lock)",
     'a-name-with-unsaved-work-beside-it-is-taken'),
    ('name-a-record-names-is-free', "((funcall any :named) 'named)", "(nil 'named)",
     'a-name-a-record-or-an-intent-names-is-taken'),
    ('name-with-a-backup-is-free', "((funcall any :backups) 'backup)", "(nil 'backup)",
     'a-name-with-a-backup-is-taken'),
    ('name-just-chosen-is-free', '  (puthash (techo-scan--name-key name) t (plist-get facts :named)))', '  (ignore facts name))',
     'a-name-a-record-or-an-intent-names-is-taken'),
    ('buffer-s-true-name-not-asked', "(funcall both (delq nil (mapcar #'buffer-file-name (buffer-list))))",
     "(delq nil (mapcar #'buffer-file-name (buffer-list)))", 'the-facts-now-see-what-is-there'),
    ('record-s-true-name-not-asked', '(funcall both named)', 'named',
     'a-record-by-another-name-of-the-directory-counts'),
    ('unsaved-work-elsewhere-not-asked', "((and auto-save (or (file-attributes auto-save)", "((and nil (or (file-attributes auto-save)",
     'unsaved-work-kept-elsewhere-takes-the-name'),
    ('backup-elsewhere-not-asked', "((seq-some (lambda (file) (techo-scan--backup-p file true))\n", "((seq-some #'ignore\n",
     'a-backup-kept-elsewhere-takes-the-name'),
    ('elsewhere-not-asked', '      (let ((directories (plist-get facts :directories)))\n', '      (let ((directories nil))\n',
     'unsaved-work-kept-elsewhere-takes-the-name'),
    ('elsewhere-asked-by-the-true-name-alone', '                  directories))))', '                  (last directories)))))',
     'what-is-kept-elsewhere-is-asked-under-both-names'),
    ('elsewhere-asked-by-the-given-name-alone', '                  directories))))', '                  (list (car directories))))))',
     'what-is-kept-elsewhere-is-asked-under-both-names'),
    ('kept-by-a-link-s-name-not-known', '    (and (string-search "!" (file-name-nondirectory kept))',
     '    (and nil (string-search "!" (file-name-nondirectory kept))', 'what-is-kept-elsewhere-is-known-by-any-name'),
    ('taken-not-asked', '                       (not (funcall taken-p name)))', '                       t)',
     'a-taken-name-gets-the-id'),
    # A name the scan would skip is never chosen.
    ('skipped-name-chosen', "        ((techo-outside-skip-p name) 'skipped)))", '        (nil nil)))',
     'a-skipped-name-is-never-chosen'),
    ('unfit-not-asked', '                       (not (techo-scan-name-unfit name))\n', '',
     'a-skipped-name-is-never-chosen'),
    # An ID found twice is held, and named.
    ('id-twice-takes-the-first', "(cond ((cdr places) (cons 'twice places))", "(cond (nil (cons 'twice places))",
     'an-id-found-twice-is-held-and-named'),
    ('id-line-not-read-is-free', '(when (> left 0)', '(when nil',
     'an-id-no-drawer-read-has-is-not-free'),
    # A file that cannot be read.
    ('nul-bytes-read-as-text', '(or (null bytes) (string-search "\\0" bytes))', '(null bytes)',
     'a-nul-byte-holds-everything'),
    ('nul-holds-nothing', "(or (plist-get result :all) (gethash id (plist-get result :raw)))",
     '(gethash id (plist-get result :raw))', 'a-nul-byte-holds-everything'),
    ('id-in-raw-bytes-is-free', "(or (plist-get result :all) (gethash id (plist-get result :raw)))",
     '(plist-get result :all)', 'an-id-in-a-file-not-read-waits'),
    ('conflict-markers-read-as-text', "((techo-outside-conflict-markers-p text) 'conflict-markers)", "(nil 'conflict-markers)",
     'an-id-in-a-file-not-read-waits'),
    ('directory-not-read-holds-nothing', "(cons name (cons why 'all))", '(cons name (cons why nil))',
     'a-directory-not-read-holds-everything'),
    ('file-not-read-is-empty', '          (buffer-string))\n      (file-error nil))))', '          (buffer-string))\n      (file-error ""))))',
     'a-file-that-cannot-be-read-is-not-empty'),
    # The review of A2: what nobody looked at is never "nothing there".
    ('link-not-looked-behind-is-dangling', "(push (cons file 'not-seen) unlisted)", "(push (cons file 'dangling) skipped)",
     'a-link-not-looked-behind-holds-everything'),
    ('linked-folder-not-entered', '(link (push inside linked))', "(link (push (cons (car inside) 'link) skipped))",
     'a-linked-folder-is-entered-like-a-folder'),
    ('another-tree-s-folder-entered', '(assoc techo-scan--marker-name entries)', 'nil',
     'a-folder-with-a-marker-is-another-tree-s'),
    ('folder-named-tilde-is-home', '(concat (file-name-as-directory directory) name))', '(expand-file-name name directory))',
     'a-folder-named-tilde-is-not-home'),
    ('id-in-a-skipped-file-is-free', "(cond (found (cons 'skipped found))", "(cond (nil (cons 'skipped found))",
     'an-id-in-a-skipped-file-is-not-free'),
    ('skipped-file-not-yet-searched-is-free', "(pending (cons 'pending pending))", "(nil (cons 'pending pending))",
     'a-skipped-file-not-searched-is-named'),
    ('id-line-with-more-in-it-is-free', '(group (* (not (any "\\r\\n")))))', '(group (* (any blank)) (= 36 (any "-0-9a-f")) (* blank)) eol)',
     'an-id-line-that-says-more-still-holds'),
)

PREFIX = 'techo-scan-test-'
SPECS = ' '.join(sorted({PREFIX + test for *_, test in MUTANTS}))
EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice M5 A2's scan: mutation evidence",
    intro=('Mutants of the scan, [techo-scan.el](../techo-scan.el), each run against the specs of\n'
           '[techo-scan-test.el](../test/techo-scan-test.el) that a mutant names. Only the guards on a person\'s text have one: a\n'
           'name that is taken, a name the scan would skip, an ID in two places, an ID in a file that\n'
           'cannot be read. Each names the spec written to kill it. The rules are\n'
           '[org-format.md](org-format.md)\'s, "Local files".'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-scan-test.el',
                               '--eval', f"(ert-run-tests-batch-and-exit '(member {SPECS}))"),
                  prefix=PREFIX, timeout=120),),
    mutants=tuple(Mutant(name, SCAN, old, new, (test,)) for name, old, new, test in MUTANTS),
    root=ROOT,
)

if __name__ == '__main__':
    main(SUITE)
