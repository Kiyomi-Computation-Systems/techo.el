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
FILES = ('techo-machine.el', STORE, 'techo-http.el', 'techo-note.el', SYNC, 'test/techo-store-test.el')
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
    (STORE, 'schema-not-checked', '(unless (eql version techo-store-schema)',
     '(unless (or t (eql version techo-store-schema))', 'a-store-of-another-schema-is-refused-by-name'),
    # The shell: one transaction per event, the send after its commit, the restore's holds in its commit.
    (SYNC, 'sent-before-the-commit',
     '    (if techo-sync--in-event\n        (push send techo-sync--event-sends)\n      (funcall send))',
     '    (funcall send)', 'each-event-is-one-transaction-and-sends-after-it'),
    (SYNC, 'an-answer-not-one-event',
     '(techo-sync--event\n                             (lambda () (techo-sync--note-answer id kind rid answer token))))',
     '(techo-sync--note-answer id kind rid answer token))', 'each-event-is-one-transaction-and-sends-after-it'),
    (SYNC, 'holds-after-the-sync', '             (techo-sync--restore-learned)))',
     "             (run-at-time 0 nil #'techo-sync--restore-learned)))",
     'a-restore-commits-the-sync-and-every-hold-together'),
    # Restart, the cursor, the key.
    (SYNC, 'in-flight-kept-across-a-restart',
     "         (when (plist-get record :in-flight)\n           (techo-sync--log 'step",
     "         (when nil\n           (techo-sync--log 'step",
     'the-round-trip-survives-a-kill-at-every-commit'),
    (SYNC, 'cursor-replaced-at-login', "  (let ((outcome 'signed-in))\n    (unless (techo-sync-field :cursor)",
     "  (let ((outcome 'signed-in))\n    (progn", 'a-later-session-keeps-the-store'),
    (SYNC, 'cursor-before-the-items',
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-sync--feed-next)))))",
     "                         :items (append (alist-get 'items json) nil)))\n"
     "             (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor json))\n"
     "             (techo-sync--feed-next)))))",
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
     '         (when (plist-get record :retry-at)\n           (techo-store-put-record',
     '         (when nil\n           (techo-store-put-record', 'a-restart-ends-every-backoff'),
    (SYNC, 'sync-retry-at-kept-at-restart', '       (when (plist-get sync :retry-at)\n         (techo-store-put-sync',
     '       (when nil\n         (techo-store-put-sync', 'a-restart-ends-every-backoff'),
    (SYNC, 'resume-not-one-event', '  (techo-sync--event (lambda () (techo-sync--resume-1 file))))',
     '  (techo-sync--open) (techo-sync--resume-1 file))', 'each-event-is-one-transaction-and-sends-after-it'),
    (SYNC, 'forget-not-one-event', '  (techo-sync--event (lambda () (techo-sync--forget-1 file))))',
     '  (techo-sync--open) (techo-sync--forget-1 file))', 'each-event-is-one-transaction-and-sends-after-it'),
    # M1a4: a waiting Note, kept in its record, waits in a later session till its facts change; it says so.
    (SYNC, 'waiting-not-shown', "(when (memq level '(stop wait refused user))",
     "(when (memq level '(stop refused user))", 'a-waiting-note-waits-in-a-later-session-till-its-facts-change'),
    (SYNC, 'waiting-tried-at-each-sign-in', '    (and waiting (techo-sync--may-step-p record)\n         (not (equal',
     '    (and waiting (techo-sync--may-step-p record)\n         (or t (equal',
     'a-waiting-note-waits-in-a-later-session-till-its-facts-change'),
    (SYNC, 'waiting-stops-instead',
     '     ((and (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     '     ((and nil (plist-get taken :no-row) (memq event techo-sync--client-events))\n',
     'a-waiting-note-waits-in-a-later-session-till-its-facts-change'),
    (STORE, 'tables-made-by-a-batch',
     '        (techo-store--exec store "CREATE TABLE meta (name TEXT PRIMARY KEY, value)")\n'
     '        (techo-store--exec store "CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL)")\n'
     '        (techo-store--exec store "CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL)")\n',
     '        (sqlite-execute-batch (techo-store--db store) "CREATE TABLE meta (name TEXT PRIMARY KEY, value); '
     'CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL); '
     'CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL);")\n',
     'only-the-stores-helpers-touch-sqlite'),
    (STORE, 'extra-table-accepted', "((not (equal tables '(\"fields\" \"meta\" \"records\")))",
     "((not (cl-subsetp '(\"fields\" \"meta\" \"records\") tables :test #'equal))",
     'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'wal-set-before-the-schema',
     '          (techo-store--schema store)\n          (when file (techo-store--set-pragma store "journal_mode" "wal"))\n',
     '          (when file (techo-store--set-pragma store "journal_mode" "wal"))\n          (techo-store--schema store)\n',
     'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'sqlite-tables-judged', " \\\nAND name NOT LIKE 'sqlite\\\\_%' ESCAPE '\\\\' ORDER BY name\")))",
     ' \\\nORDER BY name")))', 'a-store-of-another-schema-is-refused-by-name'),
    (STORE, 'loops-kept', "  (when (techo-store--loop-p value)\n", '  (when nil\n',
     'every-value-a-record-holds-comes-back-as-it-was'),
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
