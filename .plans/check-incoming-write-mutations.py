"""Break incoming persistence decisions in scratch copies, then restore them."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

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


def run(directory, test=None):
    selector = 't' if test is None else "'techo-in-" + test
    return subprocess.run(['emacs', '-Q', '--batch', '-l', str(directory / 'check-incoming-writes.el'),
                           '--eval', f'(ert-run-tests-batch-and-exit {selector})'],
                          capture_output=True, text=True, timeout=40)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    text = (ROOT / 'check-incoming-writes.el').read_text()
    tests = set(re.findall(r'\((?:ert-deftest|techo-in-crash-spec) techo-in-([^\s()]+)', text))
    covered = {test for *_, names in MUTATIONS for test in names}
    if tests != covered:
        raise SystemExit(f'Coverage differs: missing={tests-covered}, stale={covered-tests}')
    for name, old, _, _ in MUTATIONS:
        if SOURCE.count(old) != 1:
            raise SystemExit(f'{name}: expected one mutation site, found {SOURCE.count(old)}')
    baseline = run(ROOT)
    if baseline.returncode:
        raise SystemExit('Baseline failed:\n' + baseline.stdout + baseline.stderr)
    rows = []
    with tempfile.TemporaryDirectory(prefix='techo-incoming-mutations-') as temp:
        directory = Path(temp)
        for file in FILES:
            shutil.copy2(ROOT / file, directory / file)
        target = directory / 'incoming-write.el'
        for name, old, new, names in MUTATIONS:
            target.write_text(SOURCE.replace(old, new, 1))
            for test in names:
                result = run(directory, test)
                output = result.stdout + result.stderr
                if (result.returncode != 1 or 'ert-test-failed' not in output
                        or f'FAILED  techo-in-{test}' not in output
                        or 'Invalid read syntax' in output or 'Cannot open load file' in output):
                    raise SystemExit(f'{name}: not the predicted assertion failure:\n{output}')
                rows.append((name, test))
            target.write_text(SOURCE)
            for test in names:
                restored = run(directory, test)
                if restored.returncode:
                    raise SystemExit(f'{name}: restored test failed:\n{restored.stdout}{restored.stderr}')
            print(f'PASS {name}: named failure, restored pass', flush=True)
    if args.report:
        lines = ['# Incoming-write mutation evidence', '',
                 f'{len(MUTATIONS)} mutants; {len(rows)} named failure/restored-pass pairs; {len(tests)} ERT tests.', '',
                 'All mutations ran in disposable copies outside the repository.',
                 'The named ERT assertion failed, then passed after restoration.',
                 'Syntax/import errors do not count. Crash rows use real SIGKILL',
                 'checkpoints, files and SQLite WAL transactions.', '',
                 '| Mutation | Failing test, then restored pass |', '|---|---|']
        lines += [f'| `{name}` | `techo-in-{test}` |' for name, test in rows]
        args.report.write_text('\n'.join(lines) + '\n')
    print(f'{len(MUTATIONS)} mutants caught; {len(rows)} named failures and restored passes.')


if __name__ == '__main__':
    main()
