;;; -*- lexical-binding: t; -*-
(require 'sqlite)
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
(let* ((dir (make-temp-file "sql3-" t)) (db (sqlite-open (expand-file-name "t.db" dir))))
  (sqlite-select db "PRAGMA journal_mode=WAL")
  (sqlite-execute db "CREATE TABLE t(x)")
  ;; Outer transaction; a nested one (e.g. a save-hook indexer) runs inside; then the outer fails.
  (let ((inner-begin nil))
    (condition-case err
        (with-sqlite-transaction db
          (sqlite-execute db "INSERT INTO t VALUES (1)")
          (with-sqlite-transaction db
            (setq inner-begin (sqlite-execute db "INSERT INTO t VALUES (2)")))
          (sqlite-execute db "INSERT INTO t VALUES (3)")
          (error "outer step fails after nested commit"))
      (error (x-report "S1-nested-then-error" :signal (cadr err)
                       :rows-that-should-be-rolled-back (sqlite-select db "SELECT x FROM t ORDER BY x")))))
  (x-report "S1-begin-inside-tx" :value (progn (sqlite-transaction db)
                                              (condition-case e (sqlite-transaction db) (error (list 'signal e))))))
