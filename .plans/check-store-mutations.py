"""Mutants of slice M1a's store and of the shell's rules on it, against the store's ERT suite.

The suite is test/techo-store-test.el: the store's own rules (the floors, the
settings read back, one transaction wrapper, one write path, reads through a
cursor, the values, the schema, SQLite only in the helpers) and the shell on
it (one transaction per event, a request on the wire only after its commit, a
restore's holds in the sync's commit, a restart, the round trip killed at
every commit). Each mutant breaks one of them, as store.md names them; each
was written to be killed by a named spec, and the run checks that it is.
"""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
STORE, SYNC = 'techo-store.el', 'techo-sync.el'
FILES = ('techo-machine.el', 'techo-queue.el', STORE, 'techo-http.el', 'techo-note.el', 'techo-tags.el', SYNC,
         # Its own specs list the package's files.
         'techo-pieces.el', 'techo-outside.el', 'techo-tree.el', 'techo-scan.el',
         'test/techo-store-test.el',
         'test/store-schema-2.sqlite')
ERT = 'store-ert'

OPEN = ("  (let ((problem (techo-store-floor-problem)))\n"
        "    (when problem (signal 'techo-store-floor (list problem))))\n"
        "  (when file\n"
        "    (make-directory (file-name-directory (expand-file-name file)) t))\n"
        "  (let ((store (techo-store--make :db (sqlite-open (and file (expand-file-name file)))\n"
        "                                  :file file))\n"
        "        (opened nil))\n"
        "    (unwind-protect\n"
        "        (progn\n")

MUTANTS = (
    # The floors, before the database opens.
    (STORE, 'floor-checked-after-the-open', OPEN,
     OPEN.replace("  (let ((problem (techo-store-floor-problem)))\n"
                  "    (when problem (signal 'techo-store-floor (list problem))))\n", '')
     + "          (let ((problem (techo-store-floor-problem)))\n"
       "            (when problem (signal 'techo-store-floor (list problem))))\n",
     'the-floors-come-before-the-database-opens'),
    (STORE, 'floor-versions-as-text', '((version< (sqlite-version) techo-store-sqlite-floor)',
     '((string< (sqlite-version) techo-store-sqlite-floor)', 'the-floors-come-before-the-database-opens'),
    # The settings.
    (STORE, 'synchronous-normal', '(techo-store--set-pragma store "synchronous" 2)',
     '(techo-store--set-pragma store "synchronous" 1)', 'a-file-store-is-wal-synced-in-full-and-waits-100-ms'),
    (STORE, 'setting-not-read-back', '(unless (equal (techo-store--text got) (techo-store--text value))',
     '(unless (or t (equal (techo-store--text got) (techo-store--text value)))',
     'a-setting-that-does-not-take-is-an-error'),
    # One transaction wrapper.
    (STORE, 'nested-transaction-allowed', "    (when (techo-store--open store)\n      (signal 'techo-store-nested",
     "    (when nil\n      (signal 'techo-store-nested", 'a-nested-transaction-signals-and-runs-nothing'),
    (STORE, 'begin-unchecked',
     "    (unless (eq (sqlite-transaction db) t)\n"
     "      (signal 'techo-store-transaction-failed (list 'begin (techo-store--file store))))",
     '    (sqlite-transaction db)', 'a-failed-begin-runs-nothing'),
    (STORE, 'commit-unchecked',
     "              (unless (eq (sqlite-commit db) t)\n"
     "                (signal 'techo-store-transaction-failed\n"
     "                        (list 'commit (techo-store--file store))))",
     '              (sqlite-commit db)', 'a-failed-commit-signals-and-rolls-back'),
    # One write path; reads through a cursor; SQLite only in the helpers.
    (STORE, 'write-path-takes-a-read',
     "  (when (let ((case-fold-search t)) (string-match-p techo-store--not-a-write-re sql))\n"
     "    (signal 'techo-store-not-a-write (list sql)))\n", '',
     'the-write-path-takes-only-writes'),
    (STORE, 'rows-read-as-a-list',
     "  (let ((set (sqlite-select (techo-store--db store) sql values 'set))\n"
     "        rows row)\n"
     "    (unwind-protect\n"
     "        (while (setq row (sqlite-next set))\n"
     "          (push row rows))\n"
     "      (sqlite-finalize set))\n"
     "    (nreverse rows)))",
     '  (sqlite-select (techo-store--db store) sql values))', 'a-read-that-fails-partway-signals'),
    (STORE, 'rows-binds-a-value',
     "  (when values\n"
     '    (error "Techo: a read through a cursor binds no value: %S" values))\n', '',
     'a-read-binds-no-value'),
    (STORE, 'record-read-binds-its-id',
     '  (let ((text (caar (techo-store--rows\n'
     '                     store (concat "SELECT record FROM records WHERE id = "\n'
     '                                   (techo-store--literal id))))))\n',
     '  (let ((text (let* ((set (sqlite-select (techo-store--db store)\n'
     '                                         "SELECT record FROM records WHERE id = ?"\n'
     "                                         (list id) 'set))\n"
     '                     (row (sqlite-next set)))\n'
     '                (sqlite-finalize set)\n'
     '                (car row))))\n',
     'a-read-is-right-across-a-collection'),
    (STORE, 'literal-in-another-coding',
     "(encode-coding-string string 'utf-8 t)", "(encode-coding-string string 'iso-8859-1 t)",
     'a-read-binds-no-value'),
    (STORE, 'sqlite-outside-the-helpers',
     '(mapcar #\'car (techo-store--rows store "SELECT id FROM records ORDER BY id")))',
     '(mapcar #\'car (sqlite-select (techo-store--db store) "SELECT id FROM records ORDER BY id")))',
     'only-the-stores-helpers-touch-sqlite'),
    # Values and the schema.
    (STORE, 'floats-printed-as-the-caller-prints', '        (float-output-format nil)\n', '',
     'every-value-a-record-holds-comes-back-as-it-was'),
    (STORE, 'fresh-sync-shared', '(copy-sequence techo-store-fresh-sync)', 'techo-store-fresh-sync',
     'records-fields-and-the-sync-record'),
    # A client that holds no mark has a sync due: a record an earlier build kept synced to none, with no
    # sync due, is read as due, in a round after its own.
    (STORE, 'unheld-sync-not-due', '  (if (or (plist-get sync :synced) (plist-get sync :suspect))',
     '  (if t', 'a-sync-record-with-no-mark-has-a-sync-due'),
    (STORE, 'unheld-sync-due-in-its-own-round', '(plist-put :round (1+ (or (plist-get sync :round) 0)))',
     '(plist-put :round (or (plist-get sync :round) 0))', 'a-sync-record-with-no-mark-has-a-sync-due'),
    # M5 G2: re-pointed; each schema's tables and version are judged together.
    (STORE, 'schema-not-checked',
     '((not (equal tables its))', '((not (or its (equal tables ours)))', 'a-store-of-another-schema-is-refused-by-name'),
    # The shell: one transaction per event, the send after its commit, the restore's holds in its commit.
    (SYNC, 'sent-before-the-commit',
     '    (if techo-sync--in-event\n        (push send techo-sync--event-sends)\n      (funcall send))',
     '    (funcall send)', 'each-event-is-one-transaction-and-sends-after-it'),
    # M3b4a: re-pointed; a move's answer is taken in the same event.
    (SYNC, 'an-answer-not-one-event',
     '(techo-sync--event\n                         (lambda ()\n                           (if (eq kind \'move)',
     '(funcall\n                         (lambda ()\n                           (if (eq kind \'move)',
     'each-event-is-one-transaction-and-sends-after-it'),
    (SYNC, 'holds-after-the-sync', '             (techo-sync--restore-learned)\n',
     "             (run-at-time 0 nil #'techo-sync--restore-learned)\n",
     'a-restore-commits-the-sync-and-every-hold-together'),
    # Restart, the cursor, the key.
    (SYNC, 'in-flight-kept-across-a-restart',
     "         (when (plist-get record :in-flight)\n           (techo-sync--log 'step",
     "         (when nil\n           (techo-sync--log 'step",
     'the-round-trip-survives-a-kill-at-every-commit'),
    (SYNC, 'cursor-replaced-at-login', "  (let ((outcome 'signed-in))\n    (unless (or (techo-sync-field :cursor)\n",
     "  (let ((outcome 'signed-in))\n    (unless (or nil\n", 'a-later-session-keeps-the-store'),
    # M3d5: re-pointed; the page's reads of links go before its items.
    (SYNC, 'cursor-before-the-items',
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             ;; The reads of links its items ask for first (slice M3d5).\n"
     "             (techo-sync--links-next)))))",
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor json))\n"
     "             (techo-sync--links-next)))))",
     'the-round-trip-survives-a-kill-at-every-commit'),
    (SYNC, 'key-kept-in-the-store', '(techo-store-set-field techo-sync--store :key-user user)))',
     '(techo-store-set-field techo-sync--store :key-user key)))',
     'the-round-trip-survives-a-kill-at-every-commit'),
    # The M1a review's fix round.
    (SYNC, 'out-not-restored-on-rollback',
     '        (unless committed\n'
     '          ;; What the event would have sent never goes: the wire is as it was.\n'
     '          (setq techo-sync--out out)))',
     '        (unless committed\n          nil))', 'an-event-that-does-not-commit-frees-the-wire'),
    (SYNC, 'stall-not-shown-at-sign-in', "(when stall (techo-sync--log 'stop \"%s\" stall)))",
     '(ignore stall))', 'a-stalled-sync-is-shown-at-each-sign-in'),
    (SYNC, 'cut-save-not-named', '         (when (techo-sync--changed-since-taken-p record)\n',
     '         (when nil\n', 'a-save-cut-before-its-commit-is-named-at-restart'),
    (SYNC, 'retry-at-kept-at-restart',
     '         (when (plist-get record :retry-at)\n           (techo-sync--put-record',
     '         (when nil\n           (techo-sync--put-record', 'a-restart-ends-every-backoff'),
    (SYNC, 'sync-retry-at-kept-at-restart', '       (when (plist-get sync :retry-at)\n         (techo-store-put-sync',
     '       (when nil\n         (techo-store-put-sync', 'a-restart-ends-every-backoff'),
    (SYNC, 'resume-not-one-event', '(techo-sync--event (lambda () (techo-sync--resume-1 file)))',
     '(progn (techo-sync--open) (techo-sync--resume-1 file))', 'each-event-is-one-transaction-and-sends-after-it'),
    # M3c4: re-pointed; a Task file's forget has its own path.
    (SYNC, 'forget-not-one-event', '(techo-sync--event (lambda () (techo-sync--forget-1 file anyway)))))))) position))',
     '(progn (techo-sync--open) (techo-sync--forget-1 file anyway))))))) position))', 'each-event-is-one-transaction-and-sends-after-it'),
    # M1a4: a waiting Note, kept in its record, waits in a later session till its facts change; it says so.
    (SYNC, 'waiting-not-shown', "(when (memq level '(stop wait refused user))",
     "(when (memq level '(stop refused user))", 'a-waiting-note-waits-in-a-later-session-till-a-step-ends-it'),
    (SYNC, 'waiting-tried-at-each-sign-in', '         (not (equal (techo-sync-facts record (plist-get waiting :event)',
     '         (or t (equal (techo-sync-facts record (plist-get waiting :event)',
     'a-waiting-note-waits-in-a-later-session-till-a-step-ends-it'),
    (SYNC, 'waiting-stops-instead',
     '     ((and (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     '     ((and nil (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     'a-waiting-note-waits-in-a-later-session-till-a-step-ends-it'),
    (STORE, 'tables-made-by-a-batch',
     '        (techo-store--exec store "CREATE TABLE meta (name TEXT PRIMARY KEY, value)")\n'
     '        (techo-store--exec store "CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL)")\n'
     '        (techo-store--exec store "CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL)")\n',
     '        (sqlite-execute-batch (techo-store--db store) "CREATE TABLE meta (name TEXT PRIMARY KEY, value); '
     'CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL); '
     'CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL);")\n',
     'only-the-stores-helpers-touch-sqlite'),
    # M5 G2: re-pointed; a store of one schema's tables, and no other.
    (STORE, 'extra-table-accepted',
     '((not (rassoc tables techo-store--tables))',
     "((not (cl-some (lambda (each) (cl-subsetp (cdr each) tables :test #'equal)) techo-store--tables))",
     'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'wal-set-before-the-schema',
     '          (techo-store--schema store)\n          (when file (techo-store--set-pragma store "journal_mode" "wal"))\n',
     '          (when file (techo-store--set-pragma store "journal_mode" "wal"))\n          (techo-store--schema store)\n',
     'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'sqlite-tables-judged', " \\\nAND name NOT LIKE 'sqlite\\\\_%' ESCAPE '\\\\' ORDER BY name\")))",
     ' \\\nORDER BY name")))', 'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'loops-kept', "  (when (techo-store--loop-p value)\n", '  (when nil\n',
     'every-value-a-record-holds-comes-back-as-it-was'),
    # M1b3b: the scope lock (identity.md, "The owner locks"), against child Emacs processes: one owner,
    # refused at once, freed by SIGKILL; the guard; the device and inode; the session token read back.
    (STORE, 'lock-waits-when-busy', '(defconst techo-store-lock-busy-ms 0\n', '(defconst techo-store-lock-busy-ms 2000\n',
     'the-scope-lock-has-one-owner-till-sigkill'),
    (STORE, 'lock-not-exclusive', '(techo-store--set-pragma conn "locking_mode" "exclusive")',
     '(techo-store--set-pragma conn "locking_mode" "normal")', 'the-scope-lock-has-one-owner-till-sigkill'),
    (STORE, 'lock-busy-is-an-error', '                   (if (techo-store--busy-p err)\n',
     '                   (if nil\n', 'the-scope-lock-has-one-owner-till-sigkill'),
    (STORE, 'lock-any-error-refused', '                   (if (techo-store--busy-p err)\n',
     '                   (if t\n', 'a-lock-file-that-is-no-database-is-an-error'),
    (STORE, 'lock-directory-public', '  (with-file-modes #o700 (make-directory dir t))\n  (techo-store--lock-take',
     '  (with-file-modes #o755 (make-directory dir t))\n  (techo-store--lock-take', 'a-second-acquire-in-the-owner-is-refused'),
    (STORE, 'guarded-acquire-signals', "        (techo-store-guarded (setq result 'refused)))",
     "        (wrong-number-of-arguments (setq result 'refused)))", 'a-second-acquire-in-the-owner-is-refused'),
    (STORE, 'guard-not-added', '(setf (techo-store-lock--names result) (techo-store--guard-add file))',
     '(setf (techo-store-lock--names result) nil)', 'a-stray-open-of-the-lock-file-is-refused'),
    (STORE, 'guard-is-a-file-error',
     '(define-error \'techo-store-guarded\n  "Techo holds this lock file; opening it here would free the lock")',
     '(define-error \'techo-store-guarded\n  "Techo holds this lock file; opening it here would free the lock" \'file-error)',
     'a-stray-open-of-the-lock-file-is-refused'),
    (STORE, 'guard-left-after-release', '  (techo-store--guard-remove (techo-store-lock--names lock))\n', '',
     'a-stray-open-of-the-lock-file-is-refused'),
    (STORE, 'lock-identity-unchecked',
     '  (and (equal (techo-store-lock--identity lock)\n              (techo-store--identity (techo-store-lock--file lock)))\n',
     '  (and t\n', 'a-replaced-lock-file-is-noticed'),
    (STORE, 'token-read-from-cache', '             (techo-store--lock-execute conn "PRAGMA shrink_memory")\n', '',
     'a-stray-close-of-the-lock-file-is-noticed'),
    (STORE, 'token-not-checked',
     '             (equal (caar (techo-store--rows conn "SELECT token FROM owner"))\n'
     '                    (techo-store-lock--token lock)))',
     '             t)', 'a-stray-close-of-the-lock-file-is-noticed'),
    # M1d4: a survivor of the third blind set: an owner row that cannot be read is no lock held.
    (STORE, 'store-lock-held-on-error',
     '                    (techo-store-lock--token lock)))\n         (error nil))))',
     '                    (techo-store-lock--token lock)))\n         (error t))))',
     'a-lock-file-overwritten-in-place-is-noticed'),
    (STORE, 'lock-identity-after-unchecked', '(if (and before (equal before (techo-store--identity file)))',
     '(if (and before (progn (techo-store--identity file) t))', 'a-lock-file-replaced-while-it-is-taken-is-not-owned'),
    # M1b3b: the shell on a scope. Another Emacs's lock opens nothing; the lock checked before each event,
    # a writer that lost it writing nothing; a busy store never fails a save (save-never-fails).
    (SYNC, 'not-owner-opens-without-the-lock', "                         (signal 'techo-sync-not-open\n                                 (list 'not-owner dir (techo-sync--held-here))))\n",
     '                         nil)\n', 'another-emacs-holding-the-scope-opens-nothing-here'),
    (SYNC, 'lock-not-checked-before-an-event',
     '      (techo-sync--check-lock)\n      (unwind-protect', '      (unwind-protect',
     'a-lost-lock-writes-nothing'),
    (SYNC, 'lost-lock-keeps-the-store-open',
     "  (techo-sync--close)\n  (techo-sync--log 'user \"%s\" (techo-sync--not-open-message (list 'lock-lost tree)))",
     "  (techo-sync--log 'user \"%s\" (techo-sync--not-open-message (list 'lock-lost tree)))", 'a-lost-lock-writes-nothing'),
    (SYNC, 'lost-lock-not-told', "  (techo-sync--log 'user \"%s\" (techo-sync--not-open-message (list 'lock-lost tree)))\n", '',
     'a-lost-lock-writes-nothing'),
    (SYNC, 'save-hook-lets-errors-out', "                taken t))\n      (t (techo-sync--log 'step", "                taken t))\n      (quit (techo-sync--log 'step",
     'a-busy-store-never-fails-a-save'),
    (SYNC, 'quit-escapes-the-save-hook', "                taken t))\n      (t (techo-sync--log 'step", "                taken t))\n      (error (techo-sync--log 'step",
     'a-busy-store-never-fails-a-save'),
    (SYNC, 'save-not-pending', "  (cl-pushnew file techo-sync--pending :test #'equal)\n", '', 'a-busy-store-never-fails-a-save'),
    (SYNC, 'retry-drops-a-failure', '          (techo-sync--take-save file)\n',
     '          (progn (techo-sync--take-save file) (setq techo-sync--pending (delete file techo-sync--pending)))\n',
     'a-busy-store-never-fails-a-save'),
    (SYNC, 'no-retry-timer', '    (unless taken (techo-sync--retry-later))\n', '', 'a-busy-store-never-fails-a-save'),
    (SYNC, 'quit-flag-kept', '    ;; A C-g pressed meanwhile is absorbed.\n    (setq quit-flag nil)\n', '',
     'a-busy-store-never-fails-a-save'),
    # The M1b3b review's fix round: every store write and every Note file write behind the lock check;
    # the pending retry stops once the store is closed.
    (SYNC, 'enrol-writes-outside-an-event',
     '    (techo-sync--event\n     (lambda ()\n       (unless (techo-sync--enrolled-p (file-truename file))',
     '    (funcall\n     (lambda ()\n       (unless (techo-sync--enrolled-p (file-truename file))',
     'a-lost-lock-stops-an-enrol-before-it-writes'),
    (SYNC, 'feed-answer-unchecked',
     'items\' writes come after."\n  (techo-sync--check-lock)\n  (let* ((sync (techo-store-sync techo-sync--store))',
     'items\' writes come after."\n  (let* ((sync (techo-store-sync techo-sync--store))',
     'a-lost-lock-stops-the-feed-before-it-writes'),
    (SYNC, 'feed-takes-a-lost-lock-as-a-stop',
     '     (techo-sync-not-open (signal (car problem) (cdr problem)))\n     (error (techo-sync--feed-stop',
     '     (error (techo-sync--feed-stop', 'a-lost-lock-stops-the-feed-before-it-writes'),
    (SYNC, 'worker-write-unchecked', '      (techo-sync--check-lock)\n      (let* ((text (plist-get injected :text))',
     '      (let* ((text (plist-get injected :text))', 'a-lock-lost-just-before-a-workers-write-writes-no-file'),
    (SYNC, 'answer-stop-outside-an-event',
     '                   (techo-sync--event\n                    (lambda () (techo-sync--stop id why :in-flight nil)))',
     '                   (techo-sync--stop id why :in-flight nil)', 'a-lock-lost-while-an-answer-is-taken-writes-no-stop'),
    (SYNC, 'retry-goes-on-after-the-close', '           while techo-sync--store\n', '',
     'the-pending-retry-stops-once-the-store-is-closed'),
    # M3d5: schema 2 and the server's links, each killed by the named spec.
    (STORE, 'upgrade-loses-a-record',
     '  (techo-store--exec store "UPDATE meta SET value = ? WHERE name = \'schema\'"',
     '  (techo-store--exec store "DELETE FROM records WHERE rowid = (SELECT MIN(rowid) FROM records)")\n'
     '  (techo-store--exec store "UPDATE meta SET value = ? WHERE name = \'schema\'"',
     'a-schema-1-store-is-upgraded-with-its-records-intact'),
    (STORE, 'upgrade-owes-no-replay',
     '    (techo-store--put-replay store\n'
     '                             (techo-store-replay-from-start (techo-store-field store :seq))))',
     '    (ignore store))', 'a-schema-1-store-is-upgraded-with-its-records-intact'),
    (STORE, 'old-item-undoes-a-newer-one', '\\\nWHERE edges.seq < excluded.seq"', '"',
     'an-edge-is-kept-by-the-newest-item-that-set-it'),
    (STORE, 'old-item-links-a-purged-node',
     "SELECT ?, ?, ?, ?, ? WHERE NOT EXISTS (SELECT 1 FROM heads WHERE purged = 1 AND id IN (?, ?))",
     "SELECT ?, ?, ?, ?, ? WHERE 1 OR NOT EXISTS (SELECT 1 FROM heads WHERE purged = 1 AND id IN (?, ?))",
     'a-purged-node-keeps-no-edge-and-no-head'),
    # M3d5's review: an item older than a read of its source's whole links.
    (STORE, 'old-item-outlives-a-newer-read',
     "AND NOT EXISTS (SELECT 1 FROM heads WHERE id = ? AND read >= ?) \\",
     "AND NOT EXISTS (SELECT 1 FROM heads WHERE id = ? AND read >= ? AND 0) \\",
     'a-read-of-links-outranks-every-older-item-of-its-source'),
    # M5 G2: schema 3. A record wrongly at rest is skipped, and its edit not sent; a node left out on purpose
    # and owed is written again.
    (STORE, 'upgraded-record-at-rest', 'ADD COLUMN rest INTEGER NOT NULL DEFAULT 0', 'ADD COLUMN rest INTEGER NOT NULL DEFAULT 1',
     'an-upgraded-record-is-not-at-rest-and-its-file-not-known'),
    (STORE, 'put-at-rest-unless-told', '(list id text (if rest 1 0) file)', '(list id text 1 file)',
     'a-record-is-at-rest-only-when-its-last-put-said-so'),
    (STORE, 'put-keeps-the-old-rest', 'rest = excluded.rest, file = excluded.file', 'file = excluded.file',
     'a-record-is-at-rest-only-when-its-last-put-said-so'),
    (STORE, 'left-out-node-owed', ' \\\nAND NOT EXISTS (SELECT 1 FROM left_out WHERE left_out.id = heads.id)', '',
     'a-node-left-out-on-purpose-is-never-owed'),
    # The review's F21: a record whose file is not known, as every upgraded one's, is missed by a save of its file.
    (STORE, 'file-not-known-not-found', 'WHERE file IS NULL OR file = "', 'WHERE file = "',
     'records-are-found-by-file'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice M1a's store: mutation evidence",
    intro=('Mutants of the store, [techo-store.el](../techo-store.el), and of the shell\'s rules on it in\n'
           '[techo-sync.el](../techo-sync.el), each run against the store\'s ERT suite,\n'
           '[techo-store-test.el](../test/techo-store-test.el): the store\'s own rules, and the shell on it\n'
           'against a fake server, the round trip killed at every commit among them. Each mutant names\n'
           'the spec written to kill it ([store.md](store.md)). The end-to-end kill sweep and its breakages\n'
           'are [one-note.md](one-note.md)\'s.'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-store-test.el',
                               '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-store-test-', timeout=300),),
    mutants=tuple(Mutant(name, path, old, new, (test,)) for path, name, old, new, test in MUTANTS),
    root=ROOT,
)

if __name__ == '__main__':
    main(SUITE)
