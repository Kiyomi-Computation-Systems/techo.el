"""Replay Org boundary and persistence defects outside the repository."""

import argparse
import re
from pathlib import Path
import shutil
import subprocess
import tempfile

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


def run(directory, test=None):
    selector = "t" if test is None else "'techo-tags-" + test
    return subprocess.run(['emacs', '-Q', '--batch', '-l', str(directory / 'check-org-tags.el'),
                           '--eval', f'(ert-run-tests-batch-and-exit {selector})'],
                          text=True, capture_output=True, timeout=40)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    tests = set(re.findall(r'\(ert-deftest techo-tags-([^\s()]+)', (ROOT / 'check-org-tags.el').read_text()))
    covered = {test for *_, names in MUTATIONS for test in names}
    if tests != covered:
        raise SystemExit(f'Mutation coverage differs: missing={tests-covered}, stale={covered-tests}')
    baseline = run(ROOT)
    if baseline.returncode:
        raise SystemExit('Baseline failed:\n' + baseline.stdout + baseline.stderr)
    rows = []
    with tempfile.TemporaryDirectory(prefix='techo-org-tag-mutations-') as temp:
        directory = Path(temp)
        for name in FILES:
            shutil.copy2(ROOT / name, directory / name)
        for name, file, old, new, names in MUTATIONS:
            target = directory / file
            original = target.read_text()
            if original.count(old) != 1:
                raise SystemExit(f'{name}: expected one mutation site, found {original.count(old)}')
            target.write_text(original.replace(old, new, 1))
            for test in names:
                result = run(directory, test)
                output = result.stdout + result.stderr
                if result.returncode != 1 or 'ert-test-failed' not in output or f'FAILED  techo-tags-{test}' not in output:
                    raise SystemExit(f'{name}: not the predicted assertion failure:\n{output}')
                if 'Invalid read syntax' in output or 'Cannot open load file' in output:
                    raise SystemExit(f'{name}: syntax/import error is not evidence:\n{output}')
                rows.append((name, file, test))
            target.write_text(original)
            for test in names:
                restored = run(directory, test)
                if restored.returncode:
                    raise SystemExit(f'{name}: restored test failed:\n{restored.stdout}{restored.stderr}')
            print(f'PASS {name}: named failure, restored pass', flush=True)
    if args.report:
        lines = ['# Org tag boundary mutation evidence', '',
                 f'{len(MUTATIONS)} mutants; {len(rows)} named failure/restored-pass pairs; {len(tests)} ERT tests.', '',
                 'Each mutation ran outside the repository. Syntax and import failures',
                 'were rejected. Every targeted ERT assertion failed by name, then passed',
                 'with the source restored. Persistence cases use actual disposable Emacs',
                 'children, SIGKILL, files and SQLite WAL transactions.', '',
                 '| Mutation | Source | Named test |', '|---|---|---|']
        lines += [f'| `{name}` | `{file}` | `techo-tags-{test}` |' for name, file, test in rows]
        args.report.write_text('\n'.join(lines) + '\n')
    print(f'{len(MUTATIONS)} mutants caught; {len(rows)} named failures and restored passes.')


if __name__ == '__main__':
    main()
