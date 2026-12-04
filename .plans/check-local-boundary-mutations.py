"""Mutants of the local boundary (slice 0i), each against its whole ERT suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('local-boundary.el', 'check-local-boundary.el', 'body-contract.el', 'identity-shell.el',
         'org-tags.el', 'probe-save-recovery.el', 'probe-task-promotion.el',
         'incoming-write.el', 'probe-promotion-hooks.el')


def lb(name, old, new):
    return (name, 'local-boundary.el', old, new)


# Written from the code, slice 0i.  The parts of local-boundary.el only a live
# incoming write shows are in check-incoming-write-mutations.py.
MUTANTS = (
    # L1: one transaction wrapper; reads through a cursor.
    lb('nested-transaction-allowed',
       "(when (memq db techo-lb--open)\n    (signal 'techo-lb-nested (list db)))", 'nil'),
    lb('begin-unchecked',
       "(unless (eq (sqlite-transaction db) t)\n    (signal 'techo-lb-transaction-failed (list 'begin db)))",
       '(sqlite-transaction db)'),
    lb('commit-unchecked',
       "(unless (eq (sqlite-commit db) t)\n              (signal 'techo-lb-transaction-failed (list 'commit db)))",
       '(sqlite-commit db)'),
    lb('no-rollback', '(unless committed\n        (sqlite-rollback db))', 'nil'),
    lb('depth-not-tracked', '(let ((techo-lb--open (cons db techo-lb--open)))', '(let ((techo-lb--open techo-lb--open))'),
    lb('returns-the-commit', '(prog1 (funcall thunk)', '(progn (funcall thunk)'),
    lb('write-inside-a-transaction',
       "(when techo-lb--open\n    (signal 'techo-lb-write-in-transaction (list file)))", 'nil'),
    lb('yield-inside-a-transaction',
       "(when techo-lb--open\n          (signal 'techo-lb-nested (list 'yield-in-transaction)))", 'nil'),
    lb('rows-through-a-list-select',
       "(let ((set (sqlite-select db sql values 'set))\n        rows row)\n    (unwind-protect\n"
       "        (while (setq row (sqlite-next set))\n          (push row rows))\n      (sqlite-finalize set))\n"
       "    (nreverse rows))",
       '(sqlite-select db sql values)'),
    lb('pragma-not-read-back',
       '(unless (equal (format "%s" got) (format "%s" value))\n      (error "PRAGMA %s is %S, not %S" pragma got value))',
       'nil'),
    # L2: the store and the file are durable.
    lb('store-synchronous-off', '(techo-lb-set db "synchronous" 2)', '(techo-lb-set db "synchronous" 0)'),
    lb('store-busy-timeout-zero', '(techo-lb-set db "busy_timeout" techo-lb-store-busy-ms)',
       '(techo-lb-set db "busy_timeout" 0)'),
    lb('store-not-wal', '(techo-lb-set db "journal_mode" "wal")', '(techo-lb-set db "journal_mode" "delete")'),
    lb('write-with-fsync-off', '(write-region-inhibit-fsync nil)', '(write-region-inhibit-fsync t)'),
    lb('write-with-dos-line-ends', "(let ((coding-system-for-write 'utf-8-unix)\n                (write-region-inhibit-fsync nil)",
       "(let ((coding-system-for-write 'utf-8-dos)\n                (write-region-inhibit-fsync nil)"),
    lb('copy-in-place-of-rename', '(rename-file temp real t)', '(copy-file temp real t)'),
    lb('directory-not-synced', '(funcall techo-lb-sync-function (list dir))', 'nil'),
    lb('directory-synced-before-the-rename',
       '(rename-file temp real t)\n          (setq temp nil)\n          (setq techo-lb--receipt receipt)\n          (funcall techo-lb-sync-function (list dir))',
       '(funcall techo-lb-sync-function (list dir))\n          (rename-file temp real t)\n          (setq temp nil)\n          (setq techo-lb--receipt receipt)'),
    lb('modes-not-kept',
       '(set-file-modes temp (if attributes (file-modes real) (logand #o666 (default-file-modes))))', 'nil'),
    lb('hard-link-split',
       "(when (and attributes (> (file-attribute-link-number attributes) 1))\n"
       "      (signal 'techo-lb-write-failed (list 'hard-linked file)))", 'nil'),
    lb('link-replaced-by-a-file', '(real (file-truename (file-name-unquote file)))\n         (dir', '(real file)\n         (dir'),
    lb('failed-sync-ignored',
       "(unless (eq status 0)\n      (signal 'techo-lb-write-failed (list 'sync paths status)))", 'nil'),
    # L3: one write at a time; a failure puts the buffer back.
    lb('write-reentered', "(when techo-lb--writing\n    (signal 'techo-lb-reentered (list techo-lb--writing file)))", 'nil'),
    lb('failed-write-not-restored',
       '                 (changed\n                  (let ((buffer-undo-list t))',
       '                 ((ignore changed)\n                  (let ((buffer-undo-list t))'),
    lb('restored-over-a-replaced-file', '(cond ((and changed techo-lb--receipt)', '(cond ((and nil changed techo-lb--receipt)'),
    lb('undo-kept-after-a-late-failure', '(unless (eq undo t) (setq buffer-undo-list nil))', 'nil'),
    # L11, L14: buffers by truename and inode; one file by two names.
    lb('buffers-by-name-only', "(or (equal (file-truename (file-name-unquote name)) truename)", '(or (equal name file)'),
    lb('buffers-without-file-numbers',
       "(and identity\n                       (equal (buffer-local-value 'buffer-file-number buffer) identity))", 'nil'),
    lb('same-file-by-truename-only',
       '(let ((identity (techo-lb-identity a)))\n        (and identity (equal identity (techo-lb-identity b))))', 'nil'),
    lb('identity-of-the-link', '(if (stringp (file-attribute-type attributes))', '(if nil'),
    # L7: the scan.
    lb('lock-file-not-named', "((string-prefix-p \".#\" name) 'lock)", '(nil nil)'),
    lb('dot-files-read', "((string-prefix-p \".\" name) 'dot)", '(nil nil)'),
    lb('conflict-copies-read',
       '((cl-loop for (tool . pattern) in techo-lb-conflict-copy-patterns\n'
       '                    thereis (and (string-match-p pattern name) tool)))', '(nil nil)'),
    lb('dropbox-case-conflict-read', '\\\\|Case Conflict', ''),
    lb('dot-directories-entered',
       "(lambda (dir)\n     (not (string-prefix-p \".\" (file-name-nondirectory (directory-file-name dir)))))))\n\n(defun techo-lb-list-files",
       "(lambda (_dir) t)))\n\n(defun techo-lb-list-files"),
    lb('one-file-listed-twice', '(unless (gethash key seen)', '(unless nil'),
    lb('link-listed-before-the-file',
       '(if (eq (nth 1 a) (nth 1 b)) (string< (car a) (car b)) (nth 1 b))',
       '(if (eq (nth 1 a) (nth 1 b)) (string< (car a) (car b)) (nth 1 a))'),
    lb('only-file-errors-isolated', '(error (list file :error err))', '(file-error (list file :error err))'),
    lb('conflict-markers-read', '((techo-lb-conflict-markers-p (plist-get decoded :text))', '((ignore decoded)'),
    lb('encoding-refusal-read', '((plist-get decoded :refused)\n', '((ignore decoded)\n'),
    lb('identity-conflict-ignored', '(when (cdr files)', '(when nil'),
    lb('decode-misses-raw-bytes', "((string-match-p techo-lb--raw-byte text) (list :refused 'file-encoding :detail 'not-utf-8))",
       '(nil nil)'),
    lb('decode-misses-crlf', "(not (string-match-p \"\\\\(?:\\\\`\\\\|[^\\r]\\\\)\\n\" text)))", "nil)"),
    # L12: chunks, no mode hook, each file's own Org options.
    lb('no-yield-between-chunks', '(funcall techo-lb-yield-function))', 'nil)'),
    lb('hidden-buffer-runs-mode-hooks', '(buffer-disable-undo)\n      (delay-mode-hooks (org-mode))',
       '(buffer-disable-undo)\n      (org-mode)'),
    lb('nested-read-runs-mode-hooks', '(insert text)\n        (delay-mode-hooks (org-mode))',
       '(insert text)\n        (org-mode)'),
    lb('nested-read-shares-the-buffer', '(if techo-lb--org-buffer-busy', '(if nil'),
    lb('org-options-never-read', '(when (or options techo-lb--org-options)', '(when nil'),
    lb('org-options-never-dropped', '(setq techo-lb--org-options options)', 'nil'),
    ('scan-in-one-chunk', 'probe-save-recovery.el', '(techo-lb-list-files dir) techo-lb-scan-chunk',
     '(techo-lb-list-files dir) most-positive-fixnum'),
    ('scan-lists-by-pattern', 'probe-save-recovery.el', '(techo-lb-in-chunks (techo-lb-list-files dir)',
     "(techo-lb-in-chunks (directory-files dir t \"\\\\.org\\\\'\")"),
    ('conflicting-id-indexed', 'probe-save-recovery.el', '(unless (assoc (car row) conflicts)', '(unless nil'),
    # L8: changes made outside Emacs.
    lb('status-without-ctime', "(time-convert (file-attribute-status-change-time attributes) 'list)", 'nil'),
    lb('every-file-hashed', '((equal (nth 1 row) (techo-lb-status attributes)))', '((ignore attributes))'),
    lb('touched-taken-for-changed',
       "((equal (nth 2 row) (techo-lb-hash file)) (push (cons file 'touched) changes))", '(nil nil)'),
    lb('missing-not-reported',
       "(unless (gethash (car row) listed)\n            (push (cons (car row) 'missing) changes))", 'nil'),
    lb('marker-not-checked', "((not (equal (techo-shell-read-marker tree) (list 'marker account))) 'marker)",
       '(nil nil)'),
    lb('empty-tree-taken-for-deletions', "(when (and (not why) known (null listing))\n      (setq why 'empty))", 'nil'),
    lb('own-write-not-recorded', "(list file stat (if receipt (plist-get receipt :hash) (techo-lb-hash file)))",
       "(list file \"unrecorded\" (if receipt (plist-get receipt :hash) (techo-lb-hash file)))"),
    lb('rollback-taken-for-an-edit',
       "((rassoc image history) (list 'rollback (car (rassoc image history))))", '(nil nil)'),
    lb('rollback-judged-before-the-base',
       "(cond ((equal image base) 'unchanged)\n        ((rassoc image history)",
       "(cond ((rassoc image history) (list 'rollback (car (rassoc image history))))\n"
       "        ((equal image base) 'unchanged)\n        ((rassoc image history)"),
    lb('rollback-uploaded', "(`(rollback ,revision) (push (cons (car node) revision) review))",
       "(`(rollback ,_) (push (car node) edited))"),
    lb('bulk-guard-off', '(if (> (length edited) threshold)', '(if nil'),
    lb('bulk-guard-at-the-threshold', '(if (> (length edited) threshold)', '(if (>= (length edited) threshold)'),
    lb('watch-reports-skipped-files',
       '(not (techo-lb-skip-reason (file-name-nondirectory file))))\n                       (funcall callback file)',
       't)\n                       (funcall callback file)'),
    lb('watch-top-directory-only', "(let ((dirs (cons tree (seq-filter #'file-directory-p",
       "(let ((dirs (cons tree (seq-filter #'ignore"),
    # Decision 9: two running clients.
    lb('beat-clone-ignored', "((and seen (> number (car seen)))\n              (setf (alist-get who memory nil nil #'equal) (cons number now))\n              (push (list 'refuse who) decisions))\n             ((and seen (= number (car seen)))\n              (push",
       "((and seen (> number (car seen)) nil)\n              (setf (alist-get who memory nil nil #'equal) (cons number now))\n              (push (list 'refuse who) decisions))\n             ((and seen (= number (car seen)))\n              (push"),
    lb('beat-stopped-kept', "((eq state 'stopped)", "((eq state 'never)"),
    lb('beat-advance-ignored', "((and seen (> number (car seen)))\n            (setf", "((and seen (> number (car seen)) nil)\n            (setf"),
    lb('beat-never-stale', '(when (< (- now (cdr seen)) period)', '(when t'),
    lb('beat-trusts-its-own-clock', '((> (- now time) techo-lb-beat-oldest)', '((> (- now time) techo-lb-beat-period)'),
    lb('wait-wins-over-refuse', "(or (assq 'refuse decisions) (assq 'wait decisions) (assq 'adopt decisions) 'alone)",
       "(or (assq 'wait decisions) (assq 'refuse decisions) (assq 'adopt decisions) 'alone)"),
    lb('beat-name-not-checked', '(cond ((equal writer who) (push (cons who beat) beats))', '(cond (t (push (cons who beat) beats))'),
    # B4, L6: promotion.
    ('same-file-by-name', 'probe-task-promotion.el',
     '(if (techo-lb-same-file-p (expand-file-name "meeting.org" dir) (techo-promo-target dir))',
     '(if (equal (expand-file-name "meeting.org" dir) (techo-promo-target dir))'),
    ('dirty-capture-buffer-written', 'probe-task-promotion.el',
     "(cond ((cl-some #'buffer-modified-p buffers) 'deferred)", '(cond (nil nil)'),
    ('stale-capture-buffer-written', 'probe-task-promotion.el',
     "                    buffers)\n           'review))))", "                    nil)\n           'review))))"),
    ('promotion-ignores-the-live-buffer', 'probe-task-promotion.el',
     '(let ((buffer (techo-lb-buffer file)))\n    (if buffer', '(let ((buffer nil))\n    (if buffer'),
    ('capture-target-not-recorded', 'probe-task-promotion.el',
     '(dst (or target (expand-file-name "todos.org" dir)))', '(dst (techo-promo-target dir))'),
    ('subtree-dropped-at-the-final-commit', 'probe-task-promotion.el',
     '(techo-lb-exec db "INSERT INTO promoted VALUES (?,?,?) ON CONFLICT(id) DO NOTHING"\n'
     '                            (list id source-id entry))', 'nil'),
    ('acknowledge-keeps-the-subtree', 'probe-task-promotion.el',
     '"DELETE FROM promoted WHERE id=?"', '"UPDATE promoted SET entry=entry WHERE id=?"'),
    ('promotion-reads-by-list', 'probe-task-promotion.el',
     '(car (techo-lb-rows db "SELECT id,source_id,src0,src1,entry,capture_started,target FROM intent"))',
     '(car (sqlite-select db "SELECT id,source_id,src0,src1,entry,capture_started,target FROM intent"))'),
)

# The fix round of slice 0i, written from the code, and the 0i review's blind
# mutants of these files under their own names, on the code as it now is.
FIX_ROUND = (
    # The review's blind mutants (work/0i-review/blind_mutants.py).
    lb('B01-new-file-owner-only', '(logand #o666 (default-file-modes))', '#o600'),
    lb('B02-hard-link-checked-on-the-link', '(attributes (file-attributes real))', '(attributes (file-attributes file))'),
    lb('B03-temp-left-on-failure', '(when (and temp (file-exists-p temp))\n        (delete-file temp))', 'nil'),
    lb('B04-bom-anywhere-refused', '((string-prefix-p (string #xfeff) text)', '((string-search (string #xfeff) text)'),
    lb('B05-hash-prefix-is-auto-save',
       "((and (string-prefix-p \"#\" name) (string-suffix-p \"#\" name)) 'auto-save)",
       "((string-prefix-p \"#\" name) 'auto-save)"),
    lb('B06-conflict-markers-any-order', '(string-match "^=======$" text (match-end 0))', '(string-match "^=======$" text 0)'),
    lb('B07-own-older-beat-refused', '((<= number seq)', '((= number seq)'),
    lb('B08-element-cache-kept', '(org-element-cache-reset)\n        (goto-char (point-min))\n        (funcall thunk)',
       '(goto-char (point-min))\n        (funcall thunk)'),
    lb('B09-filetags-not-an-option', '"PROPERTY" "FILETAGS"', '"PROPERTY"'),
    lb('B10-id-twice-in-one-file-ok', '(push (car result) (gethash (car row) where))',
       "(cl-pushnew (car result) (gethash (car row) where) :test #'equal)"),
    lb('B11-unreadable-tree-scanned', "((not (file-readable-p tree)) 'unreadable)", '(nil nil)'),
    lb('B12-org-text-not-at-start', '(org-element-cache-reset)\n        (goto-char (point-min))',
       '(org-element-cache-reset)\n        (goto-char (point-max))'),
    lb('B13-beat-trailing-garbage', '\\\\([0-9]+\\\\)\\n\\\\\'" text)', '\\\\([0-9]+\\\\)\\n" text)'),
    lb('B17-memory-shared-with-caller', '(memory (copy-alist memory))', '(memory memory)'),
    # S1: bytes and cookies.
    lb('coding-cookie-ignored', '(if (and coding (not (techo-lb-utf-8-coding-p coding)))', '(if nil'),
    lb('dos-line-ends-are-utf-8', '(or (vectorp eol) (eq eol 0))', 't'),
    lb('cookie-by-name-only', '(car (find-auto-coding file (buffer-size)))', '(car (find-auto-coding file 0))'),
    # S2: the read's status, the write's check, the receipt.
    lb('status-after-the-read', '(attributes (techo-lb-attributes file))\n         (bytes (techo-lb-read-bytes file))',
       '(bytes (techo-lb-read-bytes file))\n         (attributes (techo-lb-attributes file))'),
    lb('version-ignores-the-inode', '(equal (file-attribute-file-identifier a) (file-attribute-file-identifier b))', 't'),
    lb('version-ignores-the-size', '(eql (file-attribute-size a) (file-attribute-size b))', 't'),
    lb('changed-underneath-written-anyway',
       "(when (and expected (not (techo-lb-same-version-p expected (file-attributes real))))\n            (signal 'techo-lb-changed-underneath (list file)))",
       'nil'),
    lb('receipt-from-the-disk-after-the-rename', '(setq receipt (list :attributes (file-attributes temp)',
       '(setq receipt (list :attributes (file-attributes real)'),
    lb('receipt-hash-of-the-text', ':hash (secure-hash \'sha256 bytes)))\n          (when', ':hash (secure-hash \'sha256 text)))\n          (when'),
    # S2, L1: the one write path.
    lb('exec-runs-a-read', "(when (let ((case-fold-search t)) (string-match-p techo-lb--not-a-write-re sql))\n    (signal 'techo-lb-not-a-write (list sql)))", 'nil'),
    lb('exec-returns-rows', "(unless (integerp result)\n      (signal 'techo-lb-not-a-write (list sql)))", 'nil'),
    # S2, S3: remote, quoted and moved names.
    lb('remote-buffer-looked-at', '(not (file-remote-p name))', 't'),
    lb('quoted-name-kept', '(or (equal (file-truename (file-name-unquote name)) truename)', '(or (equal (file-truename name) truename)'),
    lb('remote-tree-asked', "(cond ((file-remote-p tree) 'remote)", "(cond (nil 'remote)"),
    # L7, S3: what the scan shows and what start-up removes.
    lb('conflict-copies-hidden', '(push (cons file reason) copies)', 'nil'),
    lb('leftover-kept', '(unless (member file keep)\n        (delete-file file)', '(unless t\n        (delete-file file)'),
    lb('leftover-in-use-removed', '(unless (member file keep)', '(unless nil'),
    # Decision 9: the order, the own heartbeat ahead, the conflict copy.
    lb('beat-file-before-counter',
       "(let ((seq (techo-lb-transaction db\n               (techo-lb-exec db \"INSERT INTO lb_installation VALUES (?, 1)\n                                  ON CONFLICT(id) DO UPDATE SET seq=seq+1\" (list me))\n               (techo-lb-value db \"SELECT seq FROM lb_installation WHERE id=?\" (list me)))))\n    (techo-lb-write-beat tree me seq state now)\n    seq)",
       "(let ((next (1+ (or (techo-lb-value db \"SELECT seq FROM lb_installation WHERE id=?\" (list me)) 0))))\n    (techo-lb-write-beat tree me next state now)\n    (techo-lb-transaction db\n      (techo-lb-exec db \"INSERT INTO lb_installation VALUES (?, 1)\n                         ON CONFLICT(id) DO UPDATE SET seq=seq+1\" (list me)))\n    next)"),
    lb('own-ahead-refused-at-once', "(t\n              (setf (alist-get who memory nil nil #'equal) (cons number now))\n              (push (list 'wait who) decisions))))\n           ((eq state 'stopped)",
       "(t\n              (setf (alist-get who memory nil nil #'equal) (cons number now))\n              (push (list 'refuse who) decisions))))\n           ((eq state 'stopped)"),
    lb('own-ahead-never-adopted', "(push (if (< (- now (cdr seen)) period) (list 'wait who) (list 'adopt number)) decisions)",
       "(push (list 'wait who) decisions)"),
    lb('conflict-copy-dropped', '((not (string-match-p "\\\\`[0-9a-f-]+\\\\\'" who)) (push (cons name beat) beats))', '(nil nil)'),
    # S3: promotion syncs its files before it publishes.
    ('promotion-publishes-unsynced', 'probe-task-promotion.el',
     '(funcall techo-lb-sync-function\n                   (delete-dups (list dst src (file-name-directory (file-truename dst))\n                                      (file-name-directory (file-truename src)))))',
     'nil'),
)

SURVIVORS = {
    'B08-element-cache-kept':
        "Equivalent: `erase-buffer' and `insert' run Org's after-change function, which drops every cached "
        "element the change touches, and the change is the whole text; the reads give the same answers with "
        "and without the reset (work/0i-fix/b08.el). The reset stays, as cheap insurance against Org's cache.",
    'receipt-hash-of-the-text':
        "Equivalent: Emacs hashes a multibyte string by its UTF-8 bytes, and the text written never holds a "
        "raw byte (it was decoded as strict UTF-8), so its hash is the hash of the bytes written.",
    'remote-buffer-looked-at':
        "Equivalent while `non-essential' is t: TRAMP then opens no connection for the truename and the remote "
        "buffer matches nothing. The skip is the second of the two guards the fix round asks for "
        "(`non-essential' around every file operation, and `file-remote-p').",
}


SUITE = Suite(
    title='Local-boundary mutation evidence',
    intro=('Mutants of [local-boundary.el](local-boundary.el), the scan in\n'
           '[probe-save-recovery.el](probe-save-recovery.el) and the promotion fixes in\n'
           '[probe-task-promotion.el](probe-task-promotion.el), against the whole ERT suite in\n'
           '[check-local-boundary.el](check-local-boundary.el). The parts of local-boundary.el only a\n'
           'live incoming write shows are in [incoming-write-mutations.md](incoming-write-mutations.md).'),
    files=FILES,
    checks=(Check('check-local-boundary.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-local-boundary.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-lb-'),),
    mutants=tuple(Mutant(*row) for row in MUTANTS + FIX_ROUND),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
