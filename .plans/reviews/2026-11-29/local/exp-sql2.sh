set -u
T=$(mktemp -d)
# S2: commit in a writer, SIGKILL it (no checkpoint), copy only the main db file.
emacs -Q --batch --eval "(let ((db (sqlite-open \"$T/index.db\"))) (sqlite-select db \"PRAGMA journal_mode=WAL\") (sqlite-execute db \"PRAGMA synchronous=FULL\") (sqlite-execute db \"CREATE TABLE base(id, revision)\") (sqlite-execute db \"INSERT INTO base VALUES ('a',7)\") (sqlite-close db))"
emacs -Q --batch --eval "(require (quote sqlite))" --eval "(let ((db (sqlite-open \"$T/index.db\"))) (with-sqlite-transaction db (sqlite-execute db \"UPDATE base SET revision=8\")) (signal-process (emacs-pid) 9))"
ls -la $T | awk '{print $5, $9}' | grep index
mkdir $T/copy && cp $T/index.db $T/copy/index.db
emacs -Q --batch --eval "(princ (format \"S2 full-set=%S main-file-only=%S\n\" (sqlite-select (sqlite-open \"$T/index.db\") \"SELECT revision FROM base\") (sqlite-select (sqlite-open \"$T/copy/index.db\") \"SELECT revision FROM base\")))"
# S3: ownership by an exclusive SQLite lock held for the session.
emacs -Q --batch --eval "(let ((db (sqlite-open \"$T/own.db\"))) (sqlite-select db \"PRAGMA locking_mode=EXCLUSIVE\") (sqlite-execute db \"CREATE TABLE IF NOT EXISTS owner(pid)\") (sqlite-execute db \"INSERT INTO owner VALUES (?)\" (list (emacs-pid))) (princ \"A holds\n\") (sleep-for 30))" &
A=$!
sleep 2
emacs -Q --batch --eval "(let ((t0 (float-time))) (princ (format \"S3 second-owner=%S after %.2fs\n\" (condition-case e (sqlite-select (sqlite-open \"$T/own.db\") \"SELECT * FROM owner\") (error e)) (- (float-time) t0))))"
kill -9 $A; wait $A 2>/dev/null
emacs -Q --batch --eval "(princ (format \"S3 after-SIGKILL=%S\n\" (condition-case e (let ((db (sqlite-open \"$T/own.db\"))) (sqlite-select db \"PRAGMA locking_mode=EXCLUSIVE\") (sqlite-execute db \"INSERT INTO owner VALUES (2)\") (sqlite-select db \"SELECT * FROM owner\")) (error e))))"
# S3b: default busy timeout: writer B fails immediately while A holds a write transaction (normal locking).
emacs -Q --batch --eval "(let ((db (sqlite-open \"$T/index.db\"))) (sqlite-transaction db) (sqlite-execute db \"UPDATE base SET revision=9\") (sleep-for 6))" &
A=$!; sleep 2
emacs -Q --batch --eval "(let ((t0 (float-time)) (db (sqlite-open \"$T/index.db\"))) (princ (format \"S3b concurrent-write=%S after %.3fs\n\" (condition-case e (sqlite-execute db \"UPDATE base SET revision=10\") (error e)) (- (float-time) t0))))"
wait $A
rm -rf $T
