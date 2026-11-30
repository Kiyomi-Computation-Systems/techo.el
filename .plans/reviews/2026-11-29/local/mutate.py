import shutil, subprocess, sys
from pathlib import Path
S = Path(__file__).resolve().parent
M = S / 'mut'
for f in ('incoming-write.el', 'check-incoming-writes.el', 'org-tags.el', 'probe-save-recovery.el'):
    shutil.copy2(S / f, M / f)
SRC = (S / 'incoming-write.el').read_text()
muts = [
 ('prepare-allows-older-or-equal-target', "(<= (techo-in-target-revision target) (nth 1 base))", "nil"),
 ('recover-skips-stale-cache-check',
  '((techo-in-cache-stale-p file)\n           (techo-in-review db id row (techo-in-observe file id) "file-changed"))\n          (t\n           (let ((seen (techo-in-observe file id)))\n             (if (and',
  '(t\n           (let ((seen (techo-in-observe file id)))\n             (if (and'),
 ('observe-accepts-duplicate-ids', "(if (/= (length positions) 1)", "(if (null positions)"),
 ('apply-buffer-drops-modified-check', "(cond ((buffer-modified-p) 'deferred)", "(cond (nil 'deferred)"),
 ('valid-drops-payload-revision', "(equal (alist-get 'revision payload) (techo-in-target-revision target))", "t"),
 ('valid-drops-payload-tags', "(equal (techo-org-tags-encode (alist-get 'tags payload)) (techo-in-target-tags target))", "t"),
 ('apply-no-widen', "(save-restriction\n               (widen)", "(save-restriction\n               nil"),
 ('ack-drops-review-check', "(/= token (car row))) 'stale)\n          ((techo-in-reviewed-p db id) 'review)", "(/= token (car row))) 'stale)"),
 ('prepare-allows-second-intent', "(<= (techo-in-target-revision target) (nth 1 base))\n               (techo-in-intent db id))", "(<= (techo-in-target-revision target) (nth 1 base)))"),
 ('no-atomic-change-group', "(atomic-change-group\n        (delete-region start end) (goto-char start) (insert (nth 4 row)))", "(progn\n        (delete-region start end) (goto-char start) (insert (nth 4 row)))"),
 ('cache-stale-no-widen', "(save-restriction (widen) (buffer-string))", "(buffer-string)"),
]
for name, old, new in muts:
    n = SRC.count(old)
    if n != 1:
        print(f'{name}: site count {n}'); continue
    (M / 'incoming-write.el').write_text(SRC.replace(old, new, 1))
    r = subprocess.run(['emacs', '-Q', '--batch', '-l', str(M / 'check-incoming-writes.el'), '-f', 'ert-run-tests-batch-and-exit'],
                       capture_output=True, text=True, timeout=120, stdin=subprocess.DEVNULL)
    out = r.stdout + r.stderr
    ran = [l for l in out.splitlines() if l.startswith('Ran ')]
    failed = [l.split()[1] for l in out.splitlines() if l.strip().startswith('FAILED')]
    print(f"{'SURVIVED' if r.returncode == 0 else 'killed  '} {name}: {ran[0] if ran else out[-300:]} {failed}")
(M / 'incoming-write.el').write_text(SRC)
