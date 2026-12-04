"""Mutants of the identity machine, its shell and the owner-lock probe, each against the whole suite."""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ('identity-machine.el', 'identity-shell.el', 'check-identity.el', 'identity.md',
         'probe-owner-lock.el')
M = 'identity-machine.el'
S = 'identity-shell.el'
P = 'probe-owner-lock.el'
D = 'identity.md'

# Logic mutants of the machine, by the rule each breaks, written from
# identity.md by the author of the specifications; none names a test it
# expects to fail. The rows marked BLIND are the reviewer's blind set of
# 2026-12-02 (B1 to B7), adapted where this round rewrote the code.
MACHINE = (
    # The account must be the scope's before anything is sent or stored.
    ('verify-any-account', "(techo-id--row (verifying) (account)\n  (if (equal (cadr e) (techo-id-get s :scope))",
     "(techo-id--row (verifying) (account)\n  (if (cadr e)"),
    ('relogin-any-account', "((equal account scope)\n           (techo-id--go s (list :verified account :stage 'save)",
     "(account\n           (techo-id--go s (list :verified account :stage 'save)"),
    ('rotation-probe-any-account', "((equal (cadr e) (techo-id-get s :scope))\n         (techo-id--signed-in s (list :verified (cadr e)) '(tell rotation-not-applied)))",
     "((cadr e)\n         (techo-id--signed-in s (list :verified (cadr e)) '(tell rotation-not-applied)))"),
    ('relogin-other-account-key-kept', "(t (techo-id--back s `(revoke ,key foreign ,(techo-id-get s :host))\n                             '(tell wrong-account))))))",
     "(t (techo-id--back s '(tell wrong-account))))))"),
    # Requests go to the configured host, and nothing on the way into or out of off.
    ('key-for-another-host-sent', "((equal host (techo-id-get s :host))\n           (techo-id--go s (list :phase 'verifying :key key :stage nil)",
     "(t\n           (techo-id--go s (list :phase 'verifying :key key :stage nil)"),
    ('off-keeps-the-host', "    (cons (techo-id-state)\n          (delq nil (list (and (eq (techo-id-get state :phase) 'signed-in)",
     "    (cons (techo-id-state :host (techo-id-get state :host))\n          (delq nil (list (and (eq (techo-id-get state :phase) 'signed-in)"),
    ('stale-login-any-host', "((equal host (techo-id-get s :host))\n           (techo-id--go s nil `(revoke ,key foreign ,host)))",
     "(t\n           (techo-id--go s nil `(revoke ,key foreign ,host)))"),
    ('disable-revokes-fresh-key', "`(record-pending ,fresh)\n                                 `(tell orphan-key ,fresh)))",
     "`(record-pending ,fresh)\n                                 `(revoke ,fresh foreign ,(techo-id-get state :host))))"),
    # A login is sent only on the command, never while a 429's wait runs.
    ('login-ignores-the-wait', "(if (techo-id-get s :wait)\n      (techo-id--go s nil '(tell wait))", "(if nil\n      (techo-id--go s nil '(tell wait))"),
    ('rate-limit-sets-no-wait', "(techo-id--back (techo-id--put s '(:wait t)) `(tell ,code)", "(techo-id--back s `(tell ,code)"),
    ('rate-limit-not-recorded', "'(record-wait) '(retry-later wait-over)))", "'(retry-later wait-over)))"),
    ('enable-forgets-the-wait', "(let ((waiting (eq (nth 2 e) 'waiting)))", "(let ((waiting nil))"),
    ('key-cap-waits', "((eq code 'rate-limited)", "((memq code '(rate-limited key-cap))"),
    ('wrong-password-waits', "((eq code 'rate-limited)", "((memq code '(rate-limited credentials))"),
    # Every login answer is settled; only the scope's keys are left pending.
    ('B1-login-ok-overwrites', "((and (eq (techo-id-get s :phase) 'logging-in)\n                (eq (techo-id-get s :stage) 'login)\n                (equal token (techo-id-get s :login)))",
     "((eq (techo-id-get s :phase) 'logging-in)"),
    ('login-ok-any-token', "(eq (techo-id-get s :stage) 'login)\n                (equal token (techo-id-get s :login)))",
     "(eq (techo-id-get s :stage) 'login))"),
    ('login-refused-any-token', "(cond ((not (and (techo-id--at s 'login) (equal token (techo-id-get s :login))))",
     "(cond ((not (techo-id--at s 'login))"),
    ('B4-revoke-failed-silent', "`(record-pending ,key)\n                          `(tell orphan-key ,key)))))", "`(record-pending ,key)\n                          nil))))"),
    ('foreign-key-left-pending', "(if (and (eq kind 'own) (techo-id-get s :owner))", "(if (techo-id-get s :owner)"),
    ('lock-refused-key-not-revoked', "`(revoke ,(techo-id-get s :new-key) foreign ,(techo-id-get s :host))\n                    (if (eq (car e) 'lock-refused)",
     "nil\n                    (if (eq (car e) 'lock-refused)"),
    ('unsaved-key-kept', "(techo-id--back s `(revoke ,(techo-id-get s :new-key) own ,(techo-id-get s :host))\n                      '(tell key-not-saved))",
     "(techo-id--signed-in s (list :key (techo-id-get s :new-key)) '(tell key-not-saved))"),
    ('save-before-record', "(techo-id--go s '(:stage save) `(record-pending ,key) `(save-key ,key)))",
     "(techo-id--go s '(:stage save) `(save-key ,key) `(record-pending ,key)))"),
    ('bind-refused-key-dropped', "(let ((pending `(record-pending ,(techo-id-get s :new-key))))", "(let ((pending nil))"),
    ('own-key-unverified', "(and (equal key (techo-id-get state :new-key))\n                (equal (techo-id-get state :verified) (techo-id-get state :scope)))",
     "(equal key (techo-id-get state :new-key))"),
    # A 401 signs out, keeps the work, and drops the key for good.
    ('401-stays-signed-in', "(techo-id--row (signed-in) (http-401)\n  (techo-id--dead-key s '(stop-dispatch) '(tell rejected)))",
     "(techo-id--row (signed-in) (http-401)\n  (techo-id--go s nil '(stop-dispatch) '(tell rejected)))"),
    ('401-dispatch-not-stopped', "(techo-id--dead-key s '(stop-dispatch) '(tell rejected)))", "(techo-id--dead-key s '(tell rejected)))"),
    ('B5-dead-key-not-forgotten', "`((forget-key ,key) (drop-key ,key) (clear-rotation)", "`((drop-key ,key) (clear-rotation)"),
    ('dead-key-stays-stored', "`((forget-key ,key) (drop-key ,key) (clear-rotation)", "`((forget-key ,key) (clear-rotation)"),
    ('dead-key-not-pending', "                     (record-pending ,key))))))", "                     )))))"),
    ('offline-start-dispatches', "(techo-id--row (verifying) (account-lost)\n  (techo-id--go s nil '(retry-later account)))",
     "(techo-id--row (verifying) (account-lost)\n  (techo-id--signed-in s (list :verified (techo-id-get s :scope))))"),
    ('account-lost-no-timer', "(techo-id--row (verifying) (account-lost)\n  (techo-id--go s nil '(retry-later account)))",
     "(techo-id--row (verifying) (account-lost)\n  (techo-id--go s nil))"),
    # No wait without its request (BLIND B2, B3).
    ('B2-key-found-asks-nothing', "(techo-id--go s (list :phase 'verifying :key key :stage nil)\n                         `(get-account ,host)))",
     "(techo-id--go s (list :phase 'verifying :key key :stage nil)))"),
    ('B3-login-ok-asks-nothing', "(techo-id--go s (list :new-key key :stage 'account)\n                         `(get-account ,(techo-id-get s :host))))",
     "(techo-id--go s (list :new-key key :stage 'account)))"),
    ('store-opened-reads-no-key', "(t (techo-id--go s '(:stage key :adopt nil) '(read-key)))))", "(t (techo-id--go s '(:stage key :adopt nil)))))"),
    # Leaving signed-in stops the queue; entering it resumes, last.
    ('logout-dispatch-not-stopped', "(techo-id--signed-out s (and (eq (techo-id-get s :phase) 'signed-in)\n                                 '(stop-dispatch))",
     "(techo-id--signed-out s nil"),
    ('dispatch-before-new-session', "`((clear-rotation) (new-session) (revoke-pending ,host)\n                    (dispatch ,host))))))",
     "`((clear-rotation) (dispatch ,host) (new-session) (revoke-pending ,host))))))"),
    ('sign-in-without-revoking-pending', "`((clear-rotation) (new-session) (revoke-pending ,host)\n                    (dispatch ,host))))))",
     "`((clear-rotation) (new-session) (dispatch ,host))))))"),
    ('B7-sign-in-keeps-rotation-record', "`((clear-rotation) (new-session) (revoke-pending ,host)\n                    (dispatch ,host))))))",
     "`((new-session) (revoke-pending ,host) (dispatch ,host))))))"),
    ('B6-rotate-unrecorded', "`(record-rotation ,key)\n                  `(send-regenerate ,key ,(techo-id-get s :host)))))",
     "`(send-regenerate ,key ,(techo-id-get s :host)))))"),
    ('login-while-signed-in', "(techo-id--row (signed-in) (login retry repair adopt)\n  (techo-id--go s nil '(tell already-signed-in)))",
     "(techo-id--row (signed-in) (login retry repair adopt)\n  (techo-id--go s (list :phase 'logging-in :login (cadr e) :stage 'login)\n                `(post-login ,(cadr e) ,(techo-id-get s :host))))"),
    # The lock: phases with a store hold it; nothing persists without it.
    ('lock-refused-signs-out', "(techo-id--go s '(:phase not-owner :stage nil :quiet nil :adopt nil)", "(techo-id--go s '(:phase signed-out :stage nil :quiet nil :adopt nil)"),
    ('tree-conflict-keeps-the-lock', "(techo-id--go s '(:phase tree-conflict :owner nil :stage nil :quiet nil :adopt nil)\n                    '(release-lock) '(tell tree-conflict))",
     "(techo-id--go s '(:phase tree-conflict :owner nil :stage nil :quiet nil :adopt nil)\n                    '(tell tree-conflict))"),
    ('back-ignores-the-lock', "(list :phase (if (techo-id-get state :owner)\n                                              'signed-out",
     "(list :phase (if nil\n                                              'signed-out"),
    ('persist-after-release', "                    pending '(release-lock) '(tell bind-failed))))", "                    '(release-lock) pending '(tell bind-failed))))"),
    ('lost-lock-still-persists', "(if (and owner (not lost) (techo-id--own-key-p state fresh))", "(if (and owner (techo-id--own-key-p state fresh))"),
    ('disable-keeps-the-lock', "(and owner '(release-lock))\n                          (and lost", "nil\n                          (and lost"),
    ('disable-no-new-session', "'(new-session)\n                          (and key `(forget-key ,key))", "nil\n                          (and key `(forget-key ,key))"),
    ('lock-lost-ignored', "(if (techo-id-get s :owner) (techo-id--off s 'lock-lost) (list s)))", "(list s))"),
    ('timer-start-reads-the-key', "((techo-id-get s :quiet)\n         (techo-id--go s '(:phase signed-out :stage nil :quiet nil :adopt nil) '(tell owner-now)))",
     "(nil\n         (techo-id--go s '(:phase signed-out :stage nil :quiet nil :adopt nil) '(tell owner-now)))"),
    ('tick-starts-loudly', "(techo-id--start s '(:quiet t))", "(techo-id--start s nil)"),
    ('adopt-forgotten', "(techo-id--start s '(:adopt t)))", "(techo-id--start s nil))"),
    ('repair-keeps-the-marker', "(techo-id--start s nil '(set-marker-aside)))", "(techo-id--start s nil))"),
    ('failure-is-a-dead-end', "(techo-id--row (no-scope failed) (retry)", "(techo-id--row (no-scope) (retry)"),
    # The table, its vocabulary and its purity.
    ('enable-does-nothing', "(cons (techo-id-state :phase 'starting :host (nth 1 e) :stage 'marker :wait waiting)",
     "(cons (techo-id-state :phase 'disabled :host (nth 1 e) :stage 'marker :wait waiting)"),
    ('ignored-twice', "'((disabled disable tick", "'((disabled enable disable tick"),
    ('ignored-event-tells', '((memq name (alist-get phase techo-id-ignored)) (list state))',
     "((memq name (alist-get phase techo-id-ignored)) (list state '(tell busy)))"),
    ('unknown-event-ignored', "(t (signal 'techo-id-unhandled (list phase name))))))", '(t (list state)))))'),
    ('step-mutates-its-state', '(let ((out (copy-sequence state)))', '(let ((out state))'),
    ('retry-names-no-lock', "'(tell owner-elsewhere) '(retry-later lock))", "'(tell owner-elsewhere) '(retry-later locks))"),
    ('tell-unnamed', "'(tell no-scope))\n    (list s)))", "'(tell no-binding))\n    (list s)))"),
)

# Mutants of the shell's decisions.
SHELL = (
    ('account-id-any-length', '\\\\{12\\\\}\\\\\'"', '+\\\\\'"'),
    ('marker-without-newline', '(if (and (string-suffix-p "\\n" text)', '(if (and t'),
    ('P5-bind-overwrites', '(progn (add-name-to-file temp marker nil) \'(bound))', '(progn (rename-file temp marker t) \'(bound))'),
    ('bind-takes-file-lock', "          (create-lockfiles nil)\n          (write-region-inhibit-fsync nil)",
     "          (write-region-inhibit-fsync nil)"),
    ('bind-trusts-account', "  (if (not (techo-shell-account-id-p account))\n      '(bind-failed account-invalid)",
     "  (if nil\n      '(bind-failed account-invalid)"),
    ('inside-by-name', '(let ((file (file-name-as-directory (file-truename file)))\n        (dir (file-name-as-directory (file-truename dir))))',
     '(let ((file (file-name-as-directory (expand-file-name file)))\n        (dir (file-name-as-directory (expand-file-name dir))))'),
    ('data-dir-around-tree-ok', "((techo-shell--inside-p tree data) 'holds-tree)", "(nil 'holds-tree)"),
    ('sync-marker-ignored', "techo-shell-sync-markers))\n             (let ((up", "nil))\n             (let ((up"),
    ('overlap-one-way', "(or (techo-shell--inside-p tree other)\n                    (techo-shell--inside-p other tree))", "(techo-shell--inside-p tree other)"),
    ('floor-29', "'(:emacs \"30.1\" :sqlite", "'(:emacs \"29.1\" :sqlite"),
    ('no-sqlite-ok', "((null sqlite) (list 'sqlite nil", "(nil (list 'sqlite nil"),
    ('500-is-refused', "    ((or 400 413 415) 'invalid)\n    (_ 'lost)))", "    ((or 400 413 415 500 502 504) 'invalid)\n    (_ 'lost)))"),
    ('debug-left-on', '`(let ((auth-source-debug nil)\n', '`(let ((auth-source-debug auth-source-debug)\n'),
    ('cache-left-on', '         (auth-source-do-cache nil)\n', '         (auth-source-do-cache auth-source-do-cache)\n'),
    ('read-ignores-user', '(car (auth-source-search :max 1 :host host :port port :user user)))))',
     '(car (auth-source-search :max 1 :host host :port port)))))'),
    ('save-without-read-back', "(if (equal (techo-shell-key-read host port user) secret)\n              'saved", "(if t\n              'saved"),
    ('drop-claims-deleted', "(if left (list 'left left) 'deleted))))", "'deleted)))"),
    ('gpg-counted-plaintext', '((string-match-p "\\\\.gpg\\\\\'" file) (cl-return nil))', '(nil (cl-return nil))'),
)

# Mutants of the probe's prototype, and of the probe where a check reads
# what SQLite or Emacs does: removing the act the check depends on shows
# the check can fail. P1 to P5 are the reviewer's blind set, adapted.
PROBE = (
    ('lock-normal-mode', '(techo-own--set db "locking_mode" "exclusive")', '(techo-own--set db "locking_mode" "normal")'),
    ('lock-busy-waits', '(defconst techo-own-lock-busy-ms 0', '(defconst techo-own-lock-busy-ms 2000'),
    ('store-busy-zero', '(defconst techo-own-store-busy-ms 100', '(defconst techo-own-store-busy-ms 0'),
    ('store-busy-long', '(defconst techo-own-store-busy-ms 100', '(defconst techo-own-store-busy-ms 3000'),
    ('pragma-not-read-back', '(unless (equal (format "%s" got) (format "%s" value))', '(unless t'),
    ('busy-is-any-error', "(or (eq (car err) 'sqlite-locked-error)\n      (and (eq (car err) 'sqlite-error)", "(or t\n      (and (eq (car err) 'sqlite-error)"),
    ('busy-is-locked-error-only', "(and (eq (car err) 'sqlite-error)\n           (let ((data (cadr err)))", "(and nil\n           (let ((data (cadr err)))"),
    ('busy-message-unread', '(member data \'("database is locked" "database table is locked"))', 'nil'),
    ('rows-via-execute', "(let ((set (sqlite-select db sql values 'set))\n        rows row)\n    (unwind-protect\n        (while (setq row (sqlite-next set))\n          (push row rows))\n      (sqlite-finalize set))\n    (nreverse rows)))",
     "(let ((rows (sqlite-execute db sql values)))\n    (and (listp rows) rows)))"),
    ('rows-via-select', "(let ((set (sqlite-select db sql values 'set))\n        rows row)\n    (unwind-protect\n        (while (setq row (sqlite-next set))\n          (push row rows))\n      (sqlite-finalize set))\n    (nreverse rows)))",
     "(sqlite-select db sql values))"),
    ('scope-dir-not-private', '(with-file-modes #o700 (make-directory dir t))', '(make-directory dir t)'),
    ('P1-no-owner-token', "(list token (emacs-pid) (system-name) (float-time)))", "(list nil (emacs-pid) (system-name) (float-time)))"),
    ('token-not-read-back', "(or (null (plist-get info :token))", "(or t"),
    ('token-read-from-cache', '(sqlite-execute db "PRAGMA shrink_memory")', '(ignore db)'),
    ('held-by-existence', "(and (equal (plist-get info :identity) (techo-own--identity (plist-get info :file)))",
     "(and (techo-own--identity (plist-get info :file))"),
    ('no-identity-recheck', "(if (and before (equal before (techo-own--identity file)))", "(if before"),
    ('guard-not-installed', "(when (eq (car result) 'owner) (techo-own--guard-add file))", "(ignore file)"),
    ('guard-lets-insert', "'(insert-file-contents write-region copy-file rename-file delete-file", "'(write-region copy-file rename-file delete-file"),
    ('guard-is-a-file-error', '(define-error \'techo-own-guarded "Techo holds this lock file; opening it here would free the lock")',
     '(define-error \'techo-own-guarded "Techo holds this lock file; opening it here would free the lock" \'file-error)'),
    ('guard-left-after-release', "    (techo-own--guard-remove (plist-get (cdr lock) :file))\n", ''),
    ('tree-lock-commits', '(sqlite-execute db "ROLLBACK"))))', '(sqlite-execute db "COMMIT"))))'),
    ('take-keeps-scope-on-tree-refusal', "          (techo-own-release scope)\n          '(refused tree))))))", "          '(refused tree))))))"),
    ('store-rollback-journal', '(techo-own--set db "journal_mode" "wal")', '(techo-own--set db "journal_mode" "delete")'),
    ('P4-store-sync-normal', '(techo-own--set db "synchronous" 2)', '(techo-own--set db "synchronous" 1)'),
    ('store-tree-ignored', "((equal recorded here) db)\n              (t (sqlite-close db) (list 'other-tree recorded)))))))",
     "(t db))))))"),
    ('P2-hook-catches-errors-only', "          (when (techo-own-held-p techo-own--lock)\n            (techo-own--index file)\n            (setq techo-own--pending (delete file techo-own--pending)))\n        (t nil))",
     "          (when (techo-own-held-p techo-own--lock)\n            (techo-own--index file)\n            (setq techo-own--pending (delete file techo-own--pending)))\n        (error nil))"),
    ('hook-marks-pending-after', "      (cl-pushnew file techo-own--pending :test #'equal)\n      (condition-case nil\n          (when (techo-own-held-p techo-own--lock)\n            (techo-own--index file)\n            (setq techo-own--pending (delete file techo-own--pending)))\n        (t nil))",
     "      (condition-case nil\n          (when (techo-own-held-p techo-own--lock)\n            (techo-own--index file)\n            (setq techo-own--pending (delete file techo-own--pending)))\n        (t (cl-pushnew file techo-own--pending :test #'equal)))"),
    ('hook-ignores-the-lock', "          (when (techo-own-held-p techo-own--lock)\n            (techo-own--index file)", "          (progn\n            (techo-own--index file)"),
    ('hook-ignores-ownership', 'signal, not even a quit, leaves the hook."\n  (when techo-own--lock', 'signal, not even a quit, leaves the hook."\n  (when t'),
    ('hook-forgets-success', "            (setq techo-own--pending (delete file techo-own--pending)))\n        (t nil))", "            nil)\n        (t nil))"),
    ('P3-retry-drops-failures', "                            (and (techo-own-held-p techo-own--lock)\n                                 (progn (techo-own--index file) t))\n                          (error nil)))",
     "                            (and (techo-own-held-p techo-own--lock)\n                                 (progn (techo-own--index file) t))\n                          (error t)))"),
    ('retry-keeps-everything', "(progn (techo-own--index file) t))\n                          (error nil)))", "(progn (techo-own--index file) nil))\n                          (error nil)))"),
    ('freed-without-kill', "      (techo-own-probe--kill owner)\n      (let ((lock (techo-own-acquire scope)))\n        (techo-own-probe--assert 'freed",
     "      (let ((lock (techo-own-acquire scope)))\n        (techo-own-probe--assert 'freed"),
    ('reader-does-not-read', '(techo-own-rows db "SELECT count(*) FROM sqlite_master")\n    (techo-own-probe--ready ready)\n    (sleep-for 120)))\n\n(defun techo-own-probe-hold-wal',
     '(techo-own-probe--ready ready)\n    (sleep-for 120)))\n\n(defun techo-own-probe-hold-wal'),
    ('wal-holder-normal-locking', '(sqlite-execute db "PRAGMA locking_mode=EXCLUSIVE")\n    (sqlite-execute db "PRAGMA journal_mode=WAL")',
     '(sqlite-execute db "PRAGMA journal_mode=WAL")'),
    ('bind-wrapper-skips-tree-lock', "    (if (not (eq (car lock) 'owner))\n        'tree-owned-elsewhere", "    (if nil\n        'tree-owned-elsewhere"),
)

# The document's tables are read by `techo-id-doc-table-matches` and
# `techo-id-doc-phase-table-matches`. D1 and D2 are the reviewer's,
# adapted to this round's rows.
DOC = (
    ('D1-doc-401-keeps-sending', "| `signed-in` | `http-401` | Stop the queue (`stop-dispatch`); the key is dead (`forget-key`, `drop-key`, `clear-rotation`, `record-pending`); say log in (`tell`). The queue is kept | `signed-out` |",
     "| `signed-in` | `http-401` | Keep the queue running; keep the key; retry the request with it | `signed-out` |"),
    ('D2-doc-verifying-sends-everything', "| `verifying` | A key, its account not yet confirmed this session | `get-account`, `revoke` (logout), `revoke-pending`, `dispatch` | yes |",
     "| `verifying` | A key, its account not yet confirmed this session | everything | no |"),
    ('doc-401-next-wrong', "say log in (`tell`). The queue is kept | `signed-out` |", "say log in (`tell`). The queue is kept | `signed-out`, or the same |"),
    ('doc-ignored-event-missing', "| `signed-in` | `enable`, `tick`, `marker-none`,", "| `signed-in` | `tick`, `marker-none`,"),
    ('doc-lock-column-wrong', "| `logging-in` | A login is out, then its account check, locks, store, binding and key store | `get-account`, `revoke`, `revoke-pending`, `dispatch` | either |",
     "| `logging-in` | A login is out, then its account check, locks, store, binding and key store | `get-account`, `revoke`, `revoke-pending`, `dispatch` | yes |"),
)

SUITE = Suite(
    title='Identity machine, shell and owner-lock mutation evidence',
    intro=('Mutants of the identity machine, [identity-machine.el](identity-machine.el), its shell,\n'
           '[identity-shell.el](identity-shell.el), and the owner-lock probe,\n'
           '[probe-owner-lock.el](probe-owner-lock.el), each run against the ERT suite in\n'
           '[check-identity.el](check-identity.el) and then the probe. The ERT suite also holds\n'
           "[identity.md](identity.md)'s supervisor tables to the machine. Rows whose names begin\n"
           'with B, P or D are the read-only review\'s blind set of 2026-12-02, adapted where this\n'
           'round rewrote the code.'),
    files=FILES,
    checks=(Check('check-identity.el', 'ert',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/check-identity.el',
                   '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-id-', timeout=300),
            Check('probe-owner-lock.el', 'script',
                  (os.environ.get('EMACS', 'emacs'), '-Q', '--batch', '-l', '{dir}/probe-owner-lock.el',
                   '-f', 'techo-probe-owner-lock'), timeout=300)),
    mutants=tuple(Mutant(name, M, old, new) for name, old, new in MACHINE)
    + tuple(Mutant(name, S, old, new) for name, old, new in SHELL)
    + tuple(Mutant(name, P, old, new) for name, old, new in PROBE)
    + tuple(Mutant(name, D, old, new) for name, old, new in DOC),
    expected_survivors={
        'bind-takes-file-lock': ('equivalent: the marker is made by a link, which takes no Emacs file lock, '
                                 'and the temporary file it links is named afresh by each call, so no other '
                                 "lock can meet it. Binding create-lockfiles keeps a passing `.#` link out of "
                                 'a synced tree; nothing in a batch Emacs can observe that link.'),
    },
)

if __name__ == '__main__':
    main(SUITE)
