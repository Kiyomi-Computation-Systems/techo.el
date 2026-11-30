;;; -*- lexical-binding: t; -*-
(require 'sqlite)
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
(let* ((dir (make-temp-file "sql1-" t)) (db (sqlite-open (expand-file-name "t.db" dir))))
  (sqlite-select db "PRAGMA journal_mode=WAL")
  (sqlite-execute db "CREATE TABLE t(x)")
  ;; throw out of the body: looks like a normal early return to the caller
  (catch 'done (with-sqlite-transaction db (sqlite-execute db "INSERT INTO t VALUES (1)") (throw 'done 'early)))
  (x-report "S1-throw" :rows (sqlite-select db "SELECT count(*) FROM t"))
  ;; nested: a save hook that opens its own transaction while the caller holds one
  (x-report "S1-nested" :result
            (condition-case err (with-sqlite-transaction db (with-sqlite-transaction db (sqlite-execute db "INSERT INTO t VALUES (2)")))
              (error err))
            :rows (sqlite-select db "SELECT count(*) FROM t"))
  ;; the macro's expansion
  (x-report "S1-expansion" :macro (macroexpand-1 '(with-sqlite-transaction db body))))
