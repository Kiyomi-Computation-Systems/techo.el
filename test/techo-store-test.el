;;; techo-store-test.el --- Tests for techo-store.el and the shell on it -*- lexical-binding: t; -*-

;;; Commentary:

;; The store (`techo-store.el', slice M1a, `.plans/store.md'): the
;; floors checked before the database opens, the settings read back,
;; one transaction wrapper, one write path, reads through a cursor, the
;; schema's version, and every kind of value a record holds kept as it
;; was.  Then the shell on it: one transaction per event, a request on
;; the wire only after the commit that records it as out, a restore's
;; holds in the sync's own commit, a restart, and the round trip killed
;; at every commit, against a fake server written here.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)
(require 'sqlite)
(require 'subr-x)
(require 'url-parse)
(require 'url-util)

(eval-and-compile
  (defconst techo-store-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-store-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-store-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-store-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-store-test-directory)))
(require 'techo-pieces
         (eval-when-compile (expand-file-name "../techo-pieces.el"
                                              techo-store-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-store-test-directory)))
(require 'techo-tags
         (eval-when-compile (expand-file-name "../techo-tags.el"
                                              techo-store-test-directory)))
(require 'techo-tree
         (eval-when-compile (expand-file-name "../techo-tree.el"
                                              techo-store-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-store-test-directory)))

;; Org's ID table is the suite's, never a person's (R12, slice M4b3): a
;; rescan outside a session of these specs has no directory to save it in.
(require 'org-id)
(setq org-id-locations-file (expand-file-name "techo-no-such-directory/org-id-locations"
                                              temporary-file-directory))

(defmacro techo-store-test-in-dir (&rest body)
  "Run BODY with `dir' a fresh directory, removed afterwards."
  (declare (indent 0) (debug t))
  `(let ((dir (file-name-as-directory (make-temp-file "techo-store-test" t))))
     (unwind-protect (progn ,@body)
       (delete-directory dir t))))

(defmacro techo-store-test-open (var file &rest body)
  "Run BODY with VAR the store FILE opens, closed afterwards."
  (declare (indent 2) (debug t))
  `(let ((,var (techo-store-open ,file)))
     (unwind-protect (progn ,@body)
       (techo-store-close ,var))))

(defun techo-store-test-error (function)
  "Return what FUNCTION signals, as (SYMBOL . DATA), or (ok . VALUE)."
  (condition-case problem (cons 'ok (funcall function))
    (error problem)))

;;;; The floors

(ert-deftest techo-store-test-the-floors-come-before-the-database-opens ()
  "An older Emacs or SQLite, or none, is refused by name before any open.
Versions compare as versions, not as text."
  (let ((opened 0) (real (symbol-function 'sqlite-open)))
    (cl-letf (((symbol-function 'sqlite-open)
               (lambda (&rest args) (cl-incf opened) (apply real args))))
      (cl-flet ((refusal (emacs sqlite available)
                  (let ((emacs-version emacs))
                    (cl-letf (((symbol-function 'sqlite-version) (lambda () sqlite))
                              ((symbol-function 'sqlite-available-p)
                               (lambda () available)))
                      (pcase (techo-store-test-error (lambda () (techo-store-open nil)))
                        (`(ok . ,store) (techo-store-close store) 'opened)
                        (`(techo-store-floor ,why) why)
                        (other other))))))
        (should (equal (list (refusal "29.4" "3.39.3" t) (refusal "9.4" "3.39.3" t)
                             (refusal "30.2" "3.31.0" t) (refusal "30.2" "3.4.0" t)
                             (refusal "30.2" "3.39.3" nil))
                       '("Techo needs Emacs 30.1 or newer; this is Emacs 29.4"
                         "Techo needs Emacs 30.1 or newer; this is Emacs 9.4"
                         "Techo needs SQLite 3.39.3 or newer; this Emacs has SQLite 3.31.0"
                         "Techo needs SQLite 3.39.3 or newer; this Emacs has SQLite 3.4.0"
                         "Techo needs Emacs built with SQLite 3.39.3 or newer; this Emacs has none")))
        (should (= opened 0))
        (should (equal (list (refusal "30.1" "3.39.3" t) (refusal "30.2" "3.100.0" t)
                             (refusal "31.0.50" "3.45.1" t))
                       '(opened opened opened)))
        (should (= opened 3))))))

;;;; Settings, the wrapper, the write path, the reads

(ert-deftest techo-store-test-a-file-store-is-wal-synced-in-full-and-waits-100-ms ()
  "A file store: WAL, `synchronous=FULL' and the 100 ms busy wait, read back.
The in-memory store has no WAL (SQLite keeps its journal in memory);
the rest holds there too."
  (techo-store-test-in-dir
    (cl-flet ((settings (store)
                (mapcar (lambda (pragma)
                          (caar (techo-store--rows store (format "PRAGMA %s" pragma))))
                        '("journal_mode" "synchronous" "busy_timeout"))))
      (techo-store-test-open store (expand-file-name "s.sqlite" dir)
        (should (equal (settings store) '("wal" 2 100))))
      (techo-store-test-open store nil
        (should (equal (settings store) '("memory" 2 100)))))))

(ert-deftest techo-store-test-a-setting-that-does-not-take-is-an-error ()
  "A malformed value is no error to SQLite: it is read back.
SQLite before 3.54 makes it 0; 3.54 and later keep the old value, 100.
The error names the value in effect."
  (techo-store-test-open store nil
    (let* ((err (techo-store-test-error
                 (lambda () (techo-store--set-pragma store "busy_timeout" "abc"))))
           (got (caar (techo-store--rows store "PRAGMA busy_timeout"))))
      (should (equal (list err (if (memql got (list 0 techo-store-busy-ms)) 'not-taken got))
                     (list (list 'techo-store-setting "busy_timeout" got "abc") 'not-taken))))))

(ert-deftest techo-store-test-a-nested-transaction-signals-and-runs-nothing ()
  "A transaction inside another signals; the outer one fails and keeps nothing.
`with-sqlite-transaction' let the inner COMMIT commit the outer work."
  (techo-store-test-open store nil
    (let ((inner nil) (ran nil))
      (should (equal (list (techo-store-test-error
                            (lambda ()
                              (techo-store-transaction store
                                (techo-store-put-record store "a" '(:n 1))
                                (setq inner (car (techo-store-test-error
                                                  (lambda ()
                                                    (techo-store-transaction store
                                                      (setq ran t)
                                                      (techo-store-put-record store "b" '(:n 2)))))))
                                (techo-store-put-record store "c" '(:n 3))
                                (error "The outer step fails"))))
                           inner ran (techo-store-ids store))
                     '((error "The outer step fails") techo-store-nested nil nil))))))

(ert-deftest techo-store-test-a-failed-begin-runs-nothing ()
  "BEGIN inside a transaction the wrapper does not own returns nil, no signal.
A wrapper that ignores it runs its body in that transaction."
  (techo-store-test-open store nil
    (let ((db (techo-store--db store)) (ran nil))
      (sqlite-execute db "BEGIN")
      (sqlite-execute db "INSERT INTO records (id, record) VALUES ('a', '(:n 1)')")
      (should (equal (list (car (techo-store-test-error
                                 (lambda () (techo-store-transaction store (setq ran t)))))
                           ran
                           (progn (ignore-errors (sqlite-execute db "ROLLBACK"))
                                  (techo-store-ids store)))
                     '(techo-store-transaction-failed nil nil))))))

(ert-deftest techo-store-test-a-failed-commit-signals-and-rolls-back ()
  "COMMIT can fail, here on a deferred foreign key; `sqlite-commit' returns nil.
Emacs's own wrapper rolled back and returned as though it had committed."
  (techo-store-test-open store nil
    (let ((db (techo-store--db store)))
      (sqlite-execute db "PRAGMA foreign_keys=ON")
      (sqlite-execute db "CREATE TABLE p(id INTEGER PRIMARY KEY)")
      (sqlite-execute db "CREATE TABLE c(pid INTEGER REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED)")
      (should (equal (list (car (techo-store-test-error
                                 (lambda ()
                                   (techo-store-transaction store
                                     (techo-store-put-record store "a" '(:n 1))
                                     (sqlite-execute db "INSERT INTO c VALUES (5)")
                                     'done))))
                           (techo-store-ids store)
                           (techo-store--rows store "SELECT pid FROM c"))
                     '(techo-store-transaction-failed nil nil))))))

(ert-deftest techo-store-test-the-write-path-takes-only-writes ()
  "A read, or a transaction statement, through the write path signals.
`sqlite-execute' answers a query with the rows read before a failing
step, or with a change count when there are none."
  (techo-store-test-open store nil
    (should (equal (list (techo-store--exec store "INSERT INTO records (id, record) VALUES ('a', '1')")
                         (mapcar (lambda (sql)
                                   (car (techo-store-test-error
                                         (lambda () (techo-store--exec store sql)))))
                                 '("SELECT id FROM records" "select id from records where id > 'z'"
                                   "  begin" "COMMIT" "savepoint a" "rollback" "pragma synchronous"))
                         (car (techo-store-test-error
                               (lambda ()
                                 (techo-store-transaction store
                                   (techo-store--exec
                                    store "INSERT INTO records (id, record) \
VALUES ('b', '2') RETURNING id")))))
                         (techo-store-ids store))
                   (list 1 (make-list 7 'techo-store-not-a-write) 'techo-store-not-a-write
                         '("a"))))))

(ert-deftest techo-store-test-a-read-that-fails-partway-signals ()
  "A page broken under 200 records: the store's read signals, never 192 rows.
`sqlite-select' as a list, and `sqlite-execute', return the rows read
before the failing step and no error; a cursor signals."
  (techo-store-test-in-dir
    (let ((file (expand-file-name "s.sqlite" dir)))
      (techo-store-test-open store file
        (techo-store-transaction store
          (dotimes (i 200)
            (techo-store-put-record store (format "%04d" i)
                                    (list :body (make-string 300 ?x))))))
      (with-temp-buffer
        (set-buffer-multibyte nil)
        (insert-file-contents-literally file)
        (goto-char (- (point-max) (* 4 4096)))
        (delete-char 1024)
        (insert (make-string 1024 #xff))
        (let ((coding-system-for-write 'no-conversion))
          (write-region nil nil file nil 'silent)))
      (techo-store-test-open store file
        (should (equal (list (< 0 (length (sqlite-select (techo-store--db store)
                                                         "SELECT id, record FROM records"))
                                200)
                             (car (techo-store-test-error
                                   (lambda ()
                                     (techo-store--rows store "SELECT id, record FROM records"))))
                             (techo-store--rows store "SELECT id FROM records WHERE id > 'z'"))
                       '(t sqlite-error nil)))))))

;; A collection between a cursor's opening and its step, as `sqlite-next'
;; is called: the garbage made before it is freed, and new strings are
;; written where SQLite was shown a bound string.  Whether they land
;; there depends on the heap, so the trial runs in an Emacs of its own
;; that loads the store and nothing else: there a lookup that bound its
;; ID missed a third to a half of the time.
(defconst techo-store-test-collection-trial
  '(progn
     (require 'cl-lib)
     (defvar trial-kept nil)
     (defun trial-collect (&rest _)
       (garbage-collect)
       (setq trial-kept (cl-loop repeat 5000 collect (make-string 36 ?x))))
     (let ((store (techo-store-open nil))
           (id "019ae000-0000-7000-8000-000000000001") (missed 0))
       (techo-store-transaction store
         (techo-store-put-record store id '(:state creating))
         (techo-store-set-field store :cursor "c0"))
       (advice-add 'sqlite-next :before #'trial-collect)
       (dotimes (_ 100)
         (dotimes (_ 500) (make-string 40 ?j))
         (unless (and (equal (techo-store-record store (concat id)) '(:state creating))
                      (equal (techo-store-field store (intern (concat ":cur" "sor")))
                             "c0"))
           (setq missed (1+ missed))))
       (princ (format "missed %d of 100" missed))))
  "What the child Emacs of the collection test runs.")

(ert-deftest techo-store-test-a-read-is-right-across-a-collection ()
  "A record and a field are found when garbage is collected inside the read.
SQLite keeps a pointer to a bound string; Emacs moves the bytes when it
collects (traps.md)."
  (with-temp-buffer
    (let ((status (call-process
                   (expand-file-name invocation-name invocation-directory) nil t nil
                   "-Q" "--batch" "-l"
                   (expand-file-name "../techo-store.el" techo-store-test-directory)
                   "--eval" (prin1-to-string techo-store-test-collection-trial))))
      (should (equal (list status (buffer-string)) '(0 "missed 0 of 100"))))))

(ert-deftest techo-store-test-a-read-binds-no-value ()
  "The store's read refuses a value to bind; a value goes in as its bytes.
A record is found by an ID that holds quotes and letters beyond ASCII."
  (techo-store-test-open store nil
    (techo-store-transaction store
      (techo-store-put-record store "it's \"ü\" %_" '(:state queued)))
    (should (equal (list (car (techo-store-test-error
                               (lambda () (techo-store--rows store "SELECT ?" '("a")))))
                         (mapcar (lambda (string)
                                   (caar (techo-store--rows
                                          store (concat "SELECT "
                                                        (techo-store--literal string)))))
                                 '("" "a" "it's" "\"ü\" %_\\" "line\nnext"))
                         (techo-store-record store "it's \"ü\" %_")
                         (techo-store-record store "it"))
                   '(error ("" "a" "it's" "\"ü\" %_\\" "line\nnext")
                           (:state queued) nil)))))

;;;; Values and the schema

(defconst techo-store-test-values
  (list "plain" "" (concat "café 日本語 " (string #x1F600) " e" (string #x301))
        (unibyte-string 0 1 233 255 10) (string 0 ?a 10 13 9 ?\" ?\\ 12 127)
        "line one\nline two\n\"quoted\"\\ back\\slash" (string #x2028 #xFEFF)
        1733500000.123456 0.1 -0.0 1e300 1.0e-300 most-positive-fixnum
        (1+ most-positive-fixnum) -42 0
        nil t 'idle :keep '\#weird\ symbol 'a.b
        '(:id "x" :save (:body "b\n" :title "t" :tags ["Work" "日本"] :props ((at . "2026-01-01")))
              :outcome ("r1" . 3) :given-up ((:rid "r2" :if-match 1 :landed nil)))
        '((id . "n") (props (nested (deep . :null)) (flag . :false)) (tags . []))
        [1 "two" (3 . 4) [5]] '(1 . 2) '(1 2 . 3)
        (number-sequence 1 300))
  "A value of every kind a record holds, and their edges.")

(ert-deftest techo-store-test-every-value-a-record-holds-comes-back-as-it-was ()
  "Each value, kept as a record, a field and the sync record, reads back `equal'.
Through a file closed and opened again: printed with every print
variable bound, read back with `read', never evaluated.  A value that
cannot be read back is refused, a loop among them, and the record
stays as it was."
  (techo-store-test-in-dir
    (let ((file (expand-file-name "s.sqlite" dir)))
      (let ((print-length 2) (print-level 1) (float-output-format "%.3g")
            (print-escape-newlines nil) (print-circle t) (print-quoted nil)
            (print-integers-as-characters t) (print-escape-nonascii t))
        (techo-store-test-open store file
          (cl-loop for value in techo-store-test-values for i from 0
                   do (techo-store-put-record store (format "%03d" i) (list :v value))
                   (techo-store-set-field store (intern (format ":f%03d" i)) value))
          (techo-store-put-sync store (list :synced "00000000000000a0" :v techo-store-test-values))))
      (progn
        (techo-store-test-open store file
          (should (equal (cl-loop for i from 0 below (length techo-store-test-values)
                                  collect (plist-get (techo-store-record store (format "%03d" i))
                                                     :v))
                         techo-store-test-values))
          (should (equal (cl-loop for i from 0 below (length techo-store-test-values)
                                  collect (techo-store-field store (intern (format ":f%03d" i))))
                         techo-store-test-values))
          (should (equal (techo-store-sync store)
                         (list :synced "00000000000000a0" :v techo-store-test-values)))
          (should (equal (list (car (techo-store-test-error
                                     (lambda ()
                                       (techo-store-put-record
                                        store "000" (list :v (current-buffer))))))
                               (car (techo-store-test-error
                                     (lambda ()
                                       (let ((loop (list 1 2))) (setcdr (cdr loop) loop)
                                            (techo-store-put-record store "000" (list :v loop))))))
                               (car (techo-store-test-error
                                     (lambda ()
                                       (let ((loop (list 1))) (setcar loop loop)
                                            (techo-store-put-sync store (list :v loop))))))
                               (cdr (techo-store-test-error
                                     (lambda () (techo-store-record store "000"))))
                               (cdr (techo-store-test-error
                                     (lambda () (plist-get (techo-store-sync store) :synced)))))
                         (list 'techo-store-unprintable 'techo-store-unprintable
                               'techo-store-unprintable
                               (list :v (car techo-store-test-values)) "00000000000000a0")))
          ;; Shared structure that is no loop is kept, as two equal copies.
          (let ((shared (list "a" (list :b 1))))
            (techo-store-put-record store "000" (list :x shared :y shared))
            (should (equal (techo-store-record store "000")
                           '(:x ("a" (:b 1)) :y ("a" (:b 1)))))))))))

(ert-deftest techo-store-test-records-fields-and-the-sync-record ()
  "Records by ID, sorted; fields in the order first set; one sync record.
Putting fields replaces them all; a fresh store's sync record is the
fresh one."
  (techo-store-test-open store nil
    (dolist (id '("b" "a" "c")) (techo-store-put-record store id (list :id id)))
    (techo-store-drop-record store "c")
    (techo-store-set-field store :spare t)
    (techo-store-set-field store :cursor "c0")
    (techo-store-set-field store :spare nil)
    (should (equal (list (techo-store-ids store) (techo-store-record store "a")
                         (techo-store-record store "c") (techo-store-fields store)
                         (techo-store-field store :cursor) (techo-store-field store :none)
                         (techo-store-sync store))
                   (list '("a" "b") '(:id "a") nil '(:spare nil :cursor "c0") "c0" nil
                         techo-store-fresh-sync)))
    (techo-store-put-fields store '(:cursor "c1" :seq 4))
    (should (equal (techo-store-fields store) '(:cursor "c1" :seq 4)))
    ;; The fresh sync record handed out is a copy: changing it changes no
    ;; later one.  Moved from the shell's suite, where it built a store by hand.
    (plist-put (techo-store-sync store) :round 9)
    (should (eql (plist-get (techo-store-sync store) :round) 1))
    (let ((sync (techo-store-sync store)))
      (techo-store-put-sync store (plist-put sync :synced "00000000000000a0"))
      (plist-put sync :synced "changed")
      (should (equal (plist-get (techo-store-sync store) :synced) "00000000000000a0")))))

(ert-deftest techo-store-test-a-sync-record-with-no-mark-has-a-sync-due ()
  "A client that holds no mark has a sync due: its first write waits for it.
A new store's sync record has one, a round begun and no mark shown to
bring it.  So does one an earlier build kept synced to none with no
sync due: it is read as due, a round after its own, its count kept.
One that holds a mark, or has a sync due, is read as it was kept."
  (techo-store-test-open store nil
    (should (equal (techo-store-sync store)
                   '(:synced nil :left nil :suspect :unshown :sends 0 :round 1
                             :stalled nil)))
    (techo-store-put-sync store '(:synced nil :left nil :suspect nil :sends 0 :round 0
                                          :stalled nil))
    (should (equal (techo-store-sync store)
                   '(:synced nil :left nil :suspect :unshown :sends 0 :round 1
                             :stalled nil)))
    (techo-store-put-sync store '(:synced nil :left ("00000000000000a0") :suspect nil
                                          :sends 2 :round 3 :stalled nil))
    (should (equal (techo-store-sync store)
                   '(:synced nil :left ("00000000000000a0") :suspect :unshown :sends 2
                             :round 4 :stalled nil)))
    (dolist (kept '((:synced "00000000000000a0" :left nil :suspect nil :sends 0 :round 2
                             :stalled nil)
                    (:synced nil :left nil :suspect "00000000000000a1" :sends 1 :round 1
                             :stalled nil)
                    (:synced nil :left nil :suspect :unshown :sends 4 :round 1
                             :stalled "unanswered")))
      (techo-store-put-sync store kept)
      (should (equal (techo-store-sync store) kept)))))

(ert-deftest techo-store-test-a-store-of-another-schema-is-refused-by-name ()
  "A newer or unknown schema version, or tables not the store's, is refused.
Ours and another table is refused too.  Nothing is migrated, and a
refused file is as it was: its journal mode kept, no log made beside
it.  SQLite's own tables (an `ANALYZE' leaves one) are not judged."
  (techo-store-test-in-dir
    (let ((file (expand-file-name "s.sqlite" dir)) (other (expand-file-name "o.sqlite" dir))
          (more (expand-file-name "m.sqlite" dir)) (analyzed (expand-file-name "a.sqlite" dir)))
      (dolist (each (list file more analyzed))
        (techo-store-test-open store each (techo-store-put-record store "a" '(:n 1))))
      (let ((db (sqlite-open file)))
        (sqlite-execute db "UPDATE meta SET value = 4 WHERE name = 'schema'")
        (sqlite-close db))
      (let ((db (sqlite-open other)))
        (sqlite-execute db "CREATE TABLE notes(id)")
        (sqlite-close db))
      (let ((db (sqlite-open more)))
        (sqlite-execute db "CREATE TABLE notes(id)")
        (sqlite-close db))
      (let ((db (sqlite-open analyzed)))
        (sqlite-execute db "ANALYZE")
        (sqlite-close db))
      (should (equal (list (techo-store-test-error (lambda () (techo-store-open file)))
                           (techo-store-test-error (lambda () (techo-store-open other)))
                           (techo-store-test-error (lambda () (techo-store-open more))))
                     (list (list 'techo-store-schema
                                 (format "%s has schema version 4; this Techo reads version 3, \
and older ones by upgrading them" file))
                           (list 'techo-store-schema
                                 (format "%s holds tables this Techo did not make: notes" other))
                           (list 'techo-store-schema
                                 (format "%s holds tables this Techo did not make: notes" more)))))
      (let ((db (sqlite-open other)))
        (should (equal (list (sqlite-select db "PRAGMA journal_mode")
                             (directory-files dir nil "\\`o\\.sqlite"))
                       '((("delete")) ("o.sqlite"))))
        (sqlite-close db))
      (let ((db (sqlite-open file)))
        (should (equal (sqlite-select db "SELECT value FROM meta WHERE name = 'schema'") '((4))))
        (sqlite-close db))
      (should (equal (techo-store-test-error
                      (lambda ()
                        (let ((store (techo-store-open analyzed)))
                          (prog1 (techo-store-record store "a") (techo-store-close store)))))
                     '(ok :n 1))))))

;;;; Only the store's helpers touch SQLite

(defconst techo-store-test-package
  '("techo-machine.el" "techo-store.el" "techo-http.el" "techo-note.el" "techo-tags.el"
    "techo-outside.el" "techo-pieces.el" "techo-tree.el" "techo-scan.el"
    "techo-sync.el")
  "The package's Elisp.")

(defun techo-store-test-symbols (form)
  "Return every symbol in FORM, in any position."
  (let (out)
    (cl-labels ((walk (x) (cond ((symbolp x) (push x out))
                                ((consp x) (walk (car x)) (walk (cdr x)))
                                ((vectorp x) (mapc #'walk x)))))
      (walk form))
    out))

(defun techo-store-test-uses (file names)
  "Return the top-level forms of FILE holding any of NAMES, as (KIND NAME SYMBOL)."
  (with-temp-buffer
    (insert-file-contents (expand-file-name (concat "../" file) techo-store-test-directory))
    (goto-char (point-min))
    (let (found)
      (condition-case nil
          (while t
            (let* ((form (read (current-buffer))) (symbols (techo-store-test-symbols form)))
              (dolist (name names)
                (when (memq name symbols)
                  (push (list (car-safe form) (car-safe (cdr-safe form)) name) found)))))
        (end-of-file nil))
      (nreverse found))))

(ert-deftest techo-store-test-only-the-stores-helpers-touch-sqlite ()
  "SQLite's raw calls appear only inside the store's helpers, in any position.
`sqlite-execute-batch' is one of them, and appears nowhere.
Called, quoted, sharp-quoted, through `funcall' or `apply': each top
level form of the package is read and every symbol walked (0i's L1)."
  (should (equal (cl-loop for file in techo-store-test-package
                          append (mapcar (lambda (use) (cons file use))
                                         (techo-store-test-uses
                                          file '(sqlite-select sqlite-execute sqlite-execute-batch
                                                               sqlite-transaction sqlite-commit
                                                               sqlite-rollback sqlite-pragma
                                                               with-sqlite-transaction))))
                 '(("techo-store.el" defun techo-store--rows sqlite-select)
                   ("techo-store.el" defun techo-store--exec sqlite-execute)
                   ("techo-store.el" defun techo-store--set-pragma sqlite-execute)
                   ("techo-store.el" defun techo-store-call-in-transaction sqlite-transaction)
                   ("techo-store.el" defun techo-store-call-in-transaction sqlite-commit)
                   ("techo-store.el" defun techo-store-call-in-transaction sqlite-rollback)
                   ("techo-store.el" defun techo-store--lock-execute sqlite-execute)))))

(ert-deftest techo-store-test-only-one-function-puts-a-record ()
  "The shell puts a record in one place, which judges whether it is at rest.
So no put says so by mistake, or leaves the record's file out (slice M5 G4)."
  (should (equal (cl-loop for file in techo-store-test-package
                          append (mapcar (lambda (use) (cons file use))
                                         (techo-store-test-uses
                                          file '(techo-store-put-record techo-store-add-image))))
                 '(("techo-store.el" defun techo-store-put-record techo-store-put-record)
                   ("techo-store.el" defun techo-store-add-image techo-store-add-image)
                   ("techo-sync.el" defun techo-sync--put-record techo-store-put-record)
                   ("techo-sync.el" defun techo-sync--images-kept techo-store-add-image)))))

(ert-deftest techo-store-test-what-reads-only-the-awake-is-known ()
  "What reads only the records not at rest is listed here, each judged.
A pass that looks for work, or a lookup by a key no record at rest has."
  (ert-info ("A pass that reads only the awake IDs must have its predicate in \
`techo-sync--wanted': add it there, and a row to the spec of its clauses, then its name here")
    (should (equal (cl-loop for file in techo-store-test-package
                            append (mapcar (lambda (use) (list file (nth 1 use) (nth 2 use)))
                                           (techo-store-test-uses
                                            file '(techo-sync--ids-awake
                                                   techo-store-ids-not-at-rest))))
                   '(("techo-store.el" techo-store-ids-not-at-rest techo-store-ids-not-at-rest)
                     ("techo-sync.el" techo-sync--restarted techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--ids-awake techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--ids-awake techo-store-ids-not-at-rest)
                     ("techo-sync.el" techo-sync--sweep-step techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--swept techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--held-words-told techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--next-work techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--saved-tasks techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--archives-polled techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--promotions techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--poll techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--judge-behind techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--lines-due techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--apply-due techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--recover-writes techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--claimer techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--record-of-trashed techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--owed-moves techo-sync--ids-awake)
                     ("techo-sync.el" techo-sync--say-trashed-above techo-sync--ids-awake))))))

;;;; Only the node seam reaches a node's text

;; The package's files but `techo-note.el', which makes a node's text.
(defun techo-store-test-shell ()
  "Return the package's Elisp files but `techo-note.el', by name, sorted.
Every `techo-*.el' file beside the tests' directory: one a later slice
adds is held to the rule without a change here."
  (remove "techo-note.el"
          (directory-files (expand-file-name ".." techo-store-test-directory) nil
                           "\\`techo-.*\\.el\\'")))

(defun techo-store-test-seam ()
  "Return the functions in the section \"The node seam\" of `techo-sync.el'.
From its heading to the next section's, as the file holds them now."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "../techo-sync.el" techo-store-test-directory))
    (goto-char (point-min))
    (re-search-forward "^;;;; The node seam")
    (let ((end (save-excursion (re-search-forward "^;;;; ") (point))) (names nil))
      (while (re-search-forward "^(defun \\(\\(?:\\sw\\|\\s_\\)+\\)" end t)
        (push (intern (match-string 1)) names))
      (nreverse names))))

(defconst techo-store-test-node-text
  '(techo-note-read techo-note-project techo-note-inject techo-note-write
    techo-note-replace-and-write techo-note-heading-project techo-note-heading-inject
    techo-note-splice techo-note-node-hash techo-note-node-bytes techo-note-file-nodes
    techo-note-file-context techo-note-enrol-text techo-note-file-enrol-text
    techo-note-heading-enrol-text techo-note-heading-new-id techo-note-drawer-ids
    techo-note-heading-forget-text techo-note-heading-closed techo-note-heading-closed-line-p
    techo-note-wontdo-text techo-note-new-id techo-note-create techo-note-local-text-p
    techo-note-heading-local-text-p techo-note-promote-cut techo-note-promote-intent
    techo-note-promote-recover techo-note-promote-found techo-note-heading-new
    techo-note-arrival-target techo-note-arrival-recover
    techo-note-held-lines techo-note-with-lines
    techo-sync--text-hash secure-hash)
  "What reads, hashes or writes a node's text: only the node seam may name them.
`secure-hash' too, so no agreement is a hash made by hand; the local
trash's whole-file hash (`techo-sync--bytes-hash') is its one other use.")

(ert-deftest techo-store-test-only-the-node-seam-reaches-a-nodes-text ()
  "A node's text is read, projected, hashed and written only in the node seam.
Each of `techo-store-test-node-text' appears only inside the seam's own
functions (slice M3c3; slice M3c4 named the heading's, enrolment's and
restore's too, and `secure-hash', but in `techo-sync--bytes-hash', the
local trash's), so a Task heading is reached in one place.  Called,
quoted, sharp-quoted, through `funcall' or `apply': each top level
form of every package file but `techo-note.el', which makes them, is
read and every symbol walked, as for SQLite."
  (should (equal (techo-store-test-shell)
                 '("techo-http.el" "techo-machine.el" "techo-outside.el" "techo-pieces.el"
                   "techo-queue.el" "techo-scan.el"
                   "techo-store.el" "techo-sync.el" "techo-tags.el" "techo-tree.el")))
  (let ((seam (techo-store-test-seam)))
    (should (memq 'techo-sync--node-read seam))
    (should (memq 'techo-sync--node-at seam))
    (should (equal (cl-loop for file in (techo-store-test-shell)
                            append (cl-loop for use in (techo-store-test-uses
                                                        file techo-store-test-node-text)
                                            unless (and (equal file "techo-sync.el")
                                                        (memq (nth 1 use) seam))
                                            collect (cons file use)))
                   ;; The scan reads which IDs a file holds, no text (slice M5 A2).
                   '(("techo-scan.el" defun techo-scan-places techo-note-drawer-ids)
                     ("techo-sync.el" defun techo-sync--bytes-hash secure-hash))))))

;;;; A fake Techo server

(defconst techo-store-test-m0 "00000000000000a0" "The fake server's first restore mark.")
(defconst techo-store-test-m1 "00000000000000a1" "Its mark after a restore.")
(defconst techo-store-test-account "0193a5c0-7b1e-7000-8000-0123456789ab"
  "The fake server's one account.")
(defconst techo-store-test-email "ada@example.com" "The account's email.")
(defconst techo-store-test-password "pass word" "The account's password.")

(defvar techo-store-test-server nil
  "The fake server's state, a plist.
Its keys: :nodes, :items (newest first), :requests (each request ID's
item), :keys, :creates (the creates applied) and :mark.")

(defvar techo-store-test-timers nil
  "The fake's answers on their way, as timers.")

(defvar techo-store-test-sent nil
  "Every request the fake took, newest first.")

(defun techo-store-test-server-start ()
  "Start the fake server afresh: no node, no key."
  (setq techo-store-test-server
        (list :nodes (make-hash-table :test #'equal) :items nil
              :requests (make-hash-table :test #'equal) :keys nil :creates 0
              :mark techo-store-test-m0)
        techo-store-test-timers nil techo-store-test-sent nil))

(defun techo-store-test-get (key)
  "Return KEY of the fake server's state."
  (plist-get techo-store-test-server key))

(defun techo-store-test-set (key value)
  "Set KEY of the fake server's state to VALUE."
  (setq techo-store-test-server (plist-put techo-store-test-server key value)))

(defun techo-store-test-answer (status json &optional marked &rest headers)
  "Return an answer of STATUS with JSON.
MARKED non-nil puts the server's mark on it; HEADERS are more headers."
  (list :status status
        :headers (append (and marked (list (cons "techo-mark" (techo-store-test-get :mark))))
                         headers)
        :body (if json (decode-coding-string (json-serialize json) 'utf-8) "")))

(defun techo-store-test-item (item)
  "Return the feed ITEM with its node as it is now, without its body."
  (let ((node (gethash (alist-get 'id item) (techo-store-test-get :nodes))))
    (append item (list (cons 'node (if node (assq-delete-all 'body (copy-tree node)) :null))))))

(defun techo-store-test-write (id fields rid)
  "Make or replace node ID with FIELDS, a JSON alist, made by request RID.
Return the node."
  (let* ((nodes (techo-store-test-get :nodes))
         (old (gethash id nodes))
         (revision (if old (1+ (alist-get 'revision old)) 1))
         (node (or (copy-tree old)
                   (list (cons 'id id) (cons 'kind "note") (cons 'state "active")
                         (cons 'parent :null) (cons 'title "") (cons 'body "")
                         (cons 'content_type "text/org") (cons 'props (make-hash-table))
                         (cons 'tags []) (cons 'created 1))))
         (item (list (cons 'seq (1+ (length (techo-store-test-get :items))))
                     (cons 'op (if old "update" "create")) (cons 'id id)
                     (cons 'revision revision) (cons 'created 1) (cons 'request (or rid :null)))))
    (dolist (field fields)
      (when (memq (car field) '(title body tags))
        (setf (alist-get (car field) node) (cdr field))))
    (setf (alist-get 'revision node) revision (alist-get 'snapshot node) revision
          (alist-get 'updated node) revision)
    (puthash id node nodes)
    (techo-store-test-set :items (cons item (techo-store-test-get :items)))
    (when rid (puthash rid item (techo-store-test-get :requests)))
    node))

(defun techo-store-test-serve (request)
  "Answer REQUEST as a Techo server at the pin would, changing its state now.
Login, the account, the feed's end and its pages, a request ID's
lookup, a node's read, its create and its replace: request IDs judged
first, then the mark, then the node (the guide, \"The restore mark\")."
  (let* ((method (plist-get request :method))
         (parts (split-string (url-filename (url-generic-parse-url (plist-get request :url)))
                              "?"))
         (path (car parts))
         (query (and (cadr parts) (url-parse-query-string (cadr parts))))
         (headers (plist-get request :headers))
         (rid (cdr (assoc "Techo-Request-Id" headers)))
         (key (string-remove-prefix "Bearer " (or (cdr (assoc "Authorization" headers)) "")))
         (json (and (plist-get request :body)
                    (json-parse-string (decode-coding-string (plist-get request :body) 'utf-8)
                                       :object-type 'alist)))
         (nodes (techo-store-test-get :nodes))
         (echo (and rid (list (cons "techo-request-id" rid)))))
    (cond
     ((equal path "/v1/login")
      (if (not (equal (alist-get 'password json) techo-store-test-password))
          (techo-store-test-answer 401 '((code . "invalid_credentials")))
        (let ((n (1+ (length (techo-store-test-get :keys)))))
          (techo-store-test-set :keys (cons (format "techo_%064x" n) (techo-store-test-get :keys)))
          (techo-store-test-answer 201 `((id . ,(format "0193a5c0-8000-7000-8000-%012x" n))
                                         (key . ,(format "techo_%064x" n)))))))
     ((not (member key (techo-store-test-get :keys)))
      (techo-store-test-answer 401 '((code . "unauthorized"))))
     ((equal path "/v1/account")
      (techo-store-test-answer 200 `((id . ,techo-store-test-account))))
     ((equal path "/v1/changes/latest")
      (let ((seq (length (techo-store-test-get :items))))
        (techo-store-test-answer 200 `((cursor . ,(format "c%d" seq)) (seq . ,seq)) t)))
     ((equal path "/v1/changes")
      (let* ((after (cadr (assoc "after" query)))
             (items (seq-take (nthcdr (string-to-number (substring after 1))
                                      (reverse (techo-store-test-get :items)))
                              (string-to-number (cadr (assoc "limit" query))))))
        (techo-store-test-answer
         200 `((items . ,(vconcat (mapcar #'techo-store-test-item items)))
               (cursor . ,(if items (format "c%d" (alist-get 'seq (car (last items)))) after))
               (latest . ((seq . ,(length (techo-store-test-get :items))))))
         t)))
     ((string-prefix-p "/v1/requests/" path)
      (let ((item (gethash (substring path 13) (techo-store-test-get :requests))))
        (if item (techo-store-test-answer 200 (techo-store-test-item item) t)
          (techo-store-test-answer 404 '((code . "unknown_request")) t))))
     ((equal method "GET")
      (let ((node (gethash (substring path 10) nodes)))
        (if node (techo-store-test-answer 200 node t)
          (techo-store-test-answer 404 '((code . "not_found")) t))))
     (t
      (let* ((id (substring path 10)) (node (gethash id nodes))
             (done (and rid (gethash rid (techo-store-test-get :requests))))
             (mark (cdr (assoc "Techo-Mark" headers))))
        (cond
         (done (apply #'techo-store-test-answer 200 (techo-store-test-item done) t
                      (cons (cons "techo-replayed" "true") echo)))
         ((and mark (not (equal mark (techo-store-test-get :mark))))
          (apply #'techo-store-test-answer 412 '((code . "restored")) t echo))
         ((assoc "If-None-Match" headers)
          (if node
              (apply #'techo-store-test-answer 412 '((code . "precondition_failed")) t echo)
            (techo-store-test-set :creates (1+ (techo-store-test-get :creates)))
            (apply #'techo-store-test-answer 201 (techo-store-test-write id json rid) t echo)))
         ((null node) (apply #'techo-store-test-answer 404 '((code . "not_found")) t echo))
         ((not (equal (cdr (assoc "If-Match" headers))
                      (format "\"%d\"" (alist-get 'revision node))))
          (apply #'techo-store-test-answer 412 '((code . "precondition_failed")) t echo))
         (t (apply #'techo-store-test-answer 200 (techo-store-test-write id json rid) t
                   echo))))))))

(defun techo-store-test-transport (request callback)
  "Hand REQUEST to the fake server now; call CALLBACK with its answer later."
  (push request techo-store-test-sent)
  (let ((answer (techo-store-test-serve request)))
    (push (run-at-time 0 nil callback answer) techo-store-test-timers)))

(defun techo-store-test-only-id ()
  "Return the ID of the fake server's one node."
  (car (hash-table-keys (techo-store-test-get :nodes))))

(defun techo-store-test-bytes (file)
  "Return FILE's bytes, raw."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

;;;; Killing a session at a commit

(defvar techo-store-test-commits 0
  "How many transactions that wrote have committed in this run.")

(defvar techo-store-test-wrote nil
  "Non-nil once the open transaction wrote.")

(defvar techo-store-test-written nil
  "Non-nil once a worker's file write came since the last commit that wrote.")

(defvar techo-store-test-points nil
  "Each commit that wrote, newest first: (K . a worker's write came before it).")

(defvar techo-store-test-kill nil
  "Where this run is killed, once, or nil.
\(before . K) or (after . K), K counting the commits that write.
Before: the transaction is rolled back, as SQLite does with one a kill
cut.  After: nothing more of the event
runs, the requests it would send included.")

(defun techo-store-test--wrote (&rest _)
  "Note a write in the open transaction."
  (setq techo-store-test-wrote t))

(defun techo-store-test--file-written (&rest _)
  "Note a worker's file write."
  (setq techo-store-test-written t))

(defun techo-store-test--transaction (transaction store function)
  "Call TRANSACTION, the store's wrapper, on STORE and FUNCTION; kill there.
Throw `techo-store-test-killed' at `techo-store-test-kill'."
  (setq techo-store-test-wrote nil)
  (prog1 (funcall transaction store
                  (lambda ()
                    (prog1 (funcall function)
                      (let ((point (cons 'before (1+ techo-store-test-commits))))
                        (when (and techo-store-test-wrote (equal techo-store-test-kill point))
                          (setq techo-store-test-kill nil)
                          (throw 'techo-store-test-killed point))))))
    (when techo-store-test-wrote
      (cl-incf techo-store-test-commits)
      (push (cons techo-store-test-commits techo-store-test-written) techo-store-test-points)
      (setq techo-store-test-written nil)
      (let ((point (cons 'after techo-store-test-commits)))
        (when (equal techo-store-test-kill point)
          (setq techo-store-test-kill nil)
          (throw 'techo-store-test-killed point))))))

(defmacro techo-store-test-trip (&rest body)
  "Run BODY in a new directory, with a new fake server and a store file there.
The commits are counted, and a run can be killed at one."
  (declare (indent 0) (debug t))
  `(let* ((dir (file-name-as-directory (make-temp-file "techo-store-trip" t)))
          (default-directory dir)
          ;; Org's ID table, empty, and its file, this directory's (slice M4b3).
          (org-id-locations-file (expand-file-name "org-id-locations" dir))
          (org-id-locations nil) (org-id-files nil) (org-id--locations-checksum nil)
          (techo-data-directory (expand-file-name "data" dir))
          (techo-directory (expand-file-name "techo" dir))
          (techo-http-transport #'techo-store-test-transport)
          (techo-note-sync-function #'ignore)
          (techo-sync-server "http://techo.test")
          (techo-sync-allow-plain-http t)
          (techo-sync-backoff 0) (techo-http-timeout 1) (techo-sync-poll-interval nil)
          ;; No client-wide wait: the trip's offline creates are each Note's own.
          (techo-sync-backoff-most nil)
          ;; No replay (slice M3d5): the trip's specs of it turn it on.
          (techo-sync-replay-limit nil)
          (auth-sources (list (expand-file-name "authinfo" dir)))
          (auth-source-save-behavior t)
          (make-backup-files nil) (create-lockfiles nil) (auto-mode-alist nil)
          (techo-store-test-server nil) (techo-store-test-timers nil)
          (techo-store-test-sent nil) (techo-store-test-commits 0)
          (techo-store-test-kill nil) (techo-store-test-points nil)
          (techo-store-test-written nil))
     (techo-sync-reset)
     (techo-store-test-server-start)
     (advice-add 'techo-store-call-in-transaction :around #'techo-store-test--transaction)
     (advice-add 'techo-store--exec :before #'techo-store-test--wrote)
     (advice-add 'techo-note-write :before #'techo-store-test--file-written)
     (unwind-protect (progn ,@body)
       (advice-remove 'techo-store-call-in-transaction #'techo-store-test--transaction)
       (advice-remove 'techo-store--exec #'techo-store-test--wrote)
       (advice-remove 'techo-note-write #'techo-store-test--file-written)
       (techo-store-test-crash dir)
       (delete-directory dir t))))

(defun techo-store-test-crash (dir)
  "End the session as a kill would.
No timer of it is left, no buffer of DIR stays open, and its store's
connection closes."
  (mapc #'cancel-timer techo-store-test-timers)
  (setq techo-store-test-timers nil)
  (dolist (timer (copy-sequence timer-list))
    (when (memq (timer--function timer) '(techo-sync--pump techo-sync--pump-timer))
      (cancel-timer timer)))
  (dolist (buffer (buffer-list))
    (when (and (buffer-file-name buffer) (file-in-directory-p (buffer-file-name buffer) dir))
      (with-current-buffer buffer (set-buffer-modified-p nil))
      (kill-buffer buffer)))
  (techo-sync-reset))

(defun techo-store-test-settle ()
  "Run timers until the shell has nothing out and nothing due; fail after 10 s."
  (let ((deadline (+ (float-time) 10)))
    (while (progn (accept-process-output nil 0.001) (techo-sync-busy-p))
      (when (> (float-time) deadline)
        (ert-fail (list "the shell never settled" techo-sync--out (techo-sync-feed-stop)))))))

;;;; The round trip

(defconst techo-store-test-remote '("Errands" . "* apples\n* pears\n* bread\n")
  "The other device's title and body.")

(defun techo-store-test-act-login ()
  "Sign in: with the password the first time, then with the stored key.
After a kill the person has signed in again already, and the login cut
is done again: it is refused as `already'."
  (should (memq (techo-sync-login techo-store-test-email techo-store-test-password)
                '(signed-in already))))

(defun techo-store-test-in-buffer (function)
  "Call FUNCTION in a buffer visiting n.org, killed after."
  (let ((buffer (find-file-noselect (expand-file-name "n.org"))))
    (unwind-protect (with-current-buffer buffer (funcall function))
      (with-current-buffer buffer (set-buffer-modified-p nil))
      (kill-buffer buffer))))

(defun techo-store-test-act-enrol ()
  "Enrol n.org and save it, so that the Note is created."
  (unless (file-exists-p "n.org")
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region "#+title: Shopping\n* apples\n" nil "n.org" nil 'silent)))
  (techo-store-test-in-buffer (lambda ()
                                (techo-sync-enrol)
                                (set-buffer-modified-p t)
                                (save-buffer))))

(defun techo-store-test-act-edit ()
  "Add a line to n.org and save it, so that the Note is replaced."
  (techo-store-test-in-buffer (lambda ()
                                (goto-char (point-max))
                                (unless (search-backward "* pears\n" nil t)
                                  (insert "* pears\n"))
                                (set-buffer-modified-p t)
                                (save-buffer))))

(defun techo-store-test-act-remote ()
  "Edit the Note as the other device would, once; then poll."
  (let ((id (techo-store-test-only-id)))
    (unless (equal (alist-get 'title (gethash id (techo-store-test-get :nodes)))
                   (car techo-store-test-remote))
      (techo-store-test-write id `((title . ,(car techo-store-test-remote))
                                   (body . ,(cdr techo-store-test-remote)))
                              nil))
    (techo-sync-poll)))

(defconst techo-store-test-actions
  '(techo-store-test-act-login techo-store-test-act-enrol techo-store-test-act-edit
                               techo-store-test-act-remote)
  "The round trip of slice 0k: log in, enrol and create, replace, a remote edit.")

(defun techo-store-test-run (kill)
  "Run the round trip, killed once at KILL when non-nil, and finish it.
After a kill the person starts again: signs in, then does again what
was cut, and goes on.  Return a plist: :hit, where the kill hit;
:commits, the commits that wrote; :points, each of them."
  (let ((actions techo-store-test-actions) (hit nil))
    (setq techo-store-test-kill kill)
    (while actions
      (let ((killed (catch 'techo-store-test-killed
                      (funcall (car actions))
                      (techo-store-test-settle)
                      nil)))
        (if (not killed)
            (pop actions)
          (setq hit killed)
          (techo-store-test-crash default-directory)
          (techo-store-test-act-login)
          (techo-store-test-settle))))
    (list :hit hit :commits techo-store-test-commits
          :points (reverse techo-store-test-points))))

(defun techo-store-test-end ()
  "Return the round trip's end: the server, the file, the record, the cursor."
  (let* ((id (techo-store-test-only-id))
         (node (gethash id (techo-store-test-get :nodes)))
         (record (techo-sync-record id))
         (value (plist-get (techo-note-project
                            (decode-coding-string (techo-store-test-bytes "n.org") 'utf-8))
                           :value)))
    (list :nodes (hash-table-count (techo-store-test-get :nodes))
          :creates (techo-store-test-get :creates)
          :server (list (alist-get 'title node) (alist-get 'body node) (alist-get 'revision node))
          :file (list (plist-get value :id) (plist-get value :title) (plist-get value :body))
          :record (list (plist-get record :machine) (plist-get record :state)
                        (plist-get (plist-get record :base) :revision)
                        (techo-sync-pending-p record)
                        (plist-get record :in-flight) (plist-get record :owed)
                        (plist-get record :given-up) (plist-get record :intent))
          :stopped (cl-loop for each in (techo-store-ids techo-sync--store)
                            when (plist-get (techo-sync-record each) :stopped) collect each)
          :cursor (list (techo-sync-field :cursor) (techo-sync-field :seq))
          :feed (techo-sync-feed-stop))))

(defun techo-store-test-expected-end ()
  "Return the end of a round trip done right, for the server's one node."
  (list :nodes 1 :creates 1
        :server (list (car techo-store-test-remote) (cdr techo-store-test-remote) 3)
        :file (list (techo-store-test-only-id) (car techo-store-test-remote)
                    (cdr techo-store-test-remote))
        :record (list 'upload 'idle 3 nil nil nil nil nil)
        :stopped nil :cursor '("c3" 3) :feed nil))

(ert-deftest techo-store-test-the-round-trip-survives-a-kill-at-every-commit ()
  "Killed after any commit, or just before it, the round trip still ends right.
Log in, enrol and create, replace, a remote edit by the feed; a kill at
the K-th commit that writes; then the person signs in again and does
what was cut again.  The end: one create applied, the final text on
the server and in the file, the record at rest, the cursor at the
feed's end, nothing stopped.  No point is skipped.  The worker's file
write comes before one commit, its acknowledgement: a kill just before
that commit lands between the write and it, and the write is
acknowledged when the store opens again (M1c1).  A kill just after the
write intent's commit leaves the file as it was: the intent is retired,
and the page applies the item again.  The key is never in the store's
file."
  (let* ((whole (techo-store-test-trip
                  (let ((run (techo-store-test-run nil)))
                    (should (equal (techo-store-test-end) (techo-store-test-expected-end)))
                    (dolist (file (list (techo-store-file techo-sync--store)
                                        (concat (techo-store-file techo-sync--store) "-wal")))
                      (when (file-exists-p file)
                        (dolist (key (techo-store-test-get :keys))
                          (should-not (string-search key (techo-store-test-bytes file))))))
                    run)))
         (commits (plist-get whole :commits))
         (ran nil))
    (should (> commits 0))
    (dolist (when '(after before))
      (dotimes (i commits)
        (let ((point (cons when (1+ i))))
          (techo-store-test-trip
            (let ((run (techo-store-test-run point)))
              (push (plist-get run :hit) ran)
              (should (equal (list point (techo-store-test-end))
                             (list point (techo-store-test-expected-end)))))))))
    (should (equal (reverse ran)
                   (append (mapcar (lambda (k) (cons 'after k)) (number-sequence 1 commits))
                           (mapcar (lambda (k) (cons 'before k)) (number-sequence 1 commits)))))
    ;; One commit comes after a worker's write: the swept points include
    ;; a kill between them.
    (should (= (cl-count-if #'cdr (plist-get whole :points)) 1))))

(defun techo-store-test-said-p (regexp text)
  "Return t when TEXT, a message or nil, matches REGEXP."
  (and (stringp text) (string-match-p regexp text) t))

(defconst techo-store-test-events
  '(techo-sync--note-answer techo-sync--sync-answered techo-sync--saved-1 techo-sync--pump-1
                            techo-sync--resume-1 techo-sync--forget-1)
  "The shell's functions that each begin inside the transaction of one event.")

(ert-deftest techo-store-test-each-event-is-one-transaction-and-sends-after-it ()
  "An event runs in one transaction; its request goes on the wire after the commit.
An answer's step, a save, a dispatch and the sync's decision begin
inside a transaction, so all they change commits together.  When a
request reaches the transport no transaction is open, and a Note's
record already holds it as out.  A resume and a forget are events too."
  (let ((checked nil) (wrong nil))
    (cl-flet ((inside (name)
                (lambda (&rest _)
                  (push name checked)
                  (unless (techo-store-in-transaction-p techo-sync--store)
                    (push (list name 'outside-a-transaction) wrong)))))
      (techo-store-test-trip
        (let ((techo-http-transport
               (lambda (request callback)
                 (push 'sent checked)
                 (let ((id (plist-get techo-sync--out :id)))
                   ;; A first login's requests go before any store is open.
                   (when (and techo-sync--store
                              (techo-store-in-transaction-p techo-sync--store))
                     (push (list (plist-get request :url) 'sent-inside-a-transaction) wrong))
                   (when (and id (not (eql (plist-get (techo-sync-record id) :in-flight)
                                           (plist-get techo-sync--out :token))))
                     (push (list (plist-get request :url) 'not-recorded-as-out) wrong)))
                 (techo-store-test-transport request callback))))
          (dolist (name techo-store-test-events)
            (advice-add name :before (inside name) '((name . techo-store-test))))
          (unwind-protect
              (progn (techo-store-test-run nil)
                     (techo-sync-resume (expand-file-name "n.org"))
                     (techo-sync-forget (expand-file-name "n.org")))
            (dolist (name techo-store-test-events)
              (advice-remove name 'techo-store-test))))))
    (should (equal wrong nil))
    (should (equal (seq-difference (cons 'sent techo-store-test-events) checked) nil))))


(defun techo-store-test-peek (file id)
  "Return what another connection to the store FILE sees now.
\(MARK-SYNCED HELD) of the sync record and node ID's record."
  (let ((db (sqlite-open file)))
    (unwind-protect
        (let ((sync (caar (sqlite-select db "SELECT value FROM meta WHERE name = 'sync'")))
              (record (caar (sqlite-select db "SELECT record FROM records WHERE id = ?"
                                           (list id)))))
          (list (plist-get (and sync (car (read-from-string sync))) :synced)
                (plist-get (and record (car (read-from-string record))) :held)))
      (sqlite-close db))))

(ert-deftest techo-store-test-a-restore-commits-the-sync-and-every-hold-together ()
  "The sync's read that learns a restore, and every Note's hold, commit as one.
When the Notes take `restore-learned' a transaction is open, holding
the sync's new mark, which another connection does not see yet; once
the answer is taken, it sees the mark and the hold together."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let ((id (techo-store-test-only-id)) (learned nil) (after nil))
      (advice-add 'techo-sync--restore-learned :before
                  (lambda (&rest _)
                    (push (list (techo-store-in-transaction-p techo-sync--store)
                                (plist-get (techo-store-sync techo-sync--store) :synced)
                                (techo-store-test-peek (techo-store-file techo-sync--store) id))
                          learned))
                  '((name . techo-store-test)))
      (advice-add 'techo-sync--answered :after
                  (lambda (_token _request label &rest _)
                    (when (equal label "sync")
                      (push (techo-store-test-peek (techo-store-file techo-sync--store) id) after)))
                  '((name . techo-store-test)))
      (unwind-protect
          (progn
            (techo-store-test-set :mark techo-store-test-m1)
            (techo-store-test-act-edit)
            (techo-store-test-settle))
        (advice-remove 'techo-sync--restore-learned 'techo-store-test)
        (advice-remove 'techo-sync--answered 'techo-store-test))
      (should (equal (list learned (car (last after)))
                     (list (list (list t techo-store-test-m1 (list techo-store-test-m0 nil)))
                           (list techo-store-test-m1 t))))
      (should (equal (plist-get (techo-store-test-end) :record)
                     '(upload idle 2 nil nil nil nil nil))))))

(ert-deftest techo-store-test-a-later-session-keeps-the-store ()
  "Ending a session opens and leaves nothing; the next keeps records and cursor.
Its login asks only whose the key is: the cursor is not replaced.  Saves
of the enrolled files are taken again.  By default the store is under
the XDG data directory, not `user-emacs-directory'."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let* ((id (techo-store-test-only-id)) (record (techo-sync-record id))
           (cursor (techo-sync-field :cursor)) (sent nil))
      (techo-sync-reset)
      (should-not (memq #'techo-sync--after-save after-save-hook))
      (setq sent (length techo-store-test-sent))
      (techo-store-test-act-login)
      (should (equal (list (mapcar (lambda (r) (url-filename (url-generic-parse-url
                                                              (plist-get r :url))))
                                   (seq-take techo-store-test-sent
                                             (- (length techo-store-test-sent) sent)))
                           (techo-sync-field :cursor) (techo-sync-record id)
                           (and (memq #'techo-sync--after-save after-save-hook) t))
                     (list '("/v1/account") cursor record t)))))
  (techo-store-test-in-dir
    (let ((techo-data-directory (expand-file-name "x/" dir)))
      (techo-sync-reset)
      (techo-sync--pump)
      (should-not (file-exists-p techo-data-directory))))
  (let ((default (eval (car (get 'techo-data-directory 'standard-value)) t)))
    (should (equal default (expand-file-name "techo" (xdg-data-home))))
    (should-not (string-prefix-p (expand-file-name user-emacs-directory)
                                 (expand-file-name default)))))

(defmacro techo-store-test-shown (&rest body)
  "Run BODY; return what `message' showed meanwhile, oldest first."
  (declare (indent 0) (debug t))
  `(let ((shown nil))
     (advice-add 'message :before
                 (lambda (format-string &rest args)
                   (when format-string (push (apply #'format-message format-string args) shown)))
                 '((name . techo-store-test-shown)))
     (unwind-protect (progn ,@body)
       (advice-remove 'message 'techo-store-test-shown))
     (reverse shown)))

(defun techo-store-test-paths-since (count)
  "Return the paths of the requests the fake took after its first COUNT."
  (mapcar (lambda (r) (url-filename (url-generic-parse-url (plist-get r :url))))
          (reverse (seq-take techo-store-test-sent (- (length techo-store-test-sent) count)))))

(ert-deftest techo-store-test-a-stalled-sync-is-shown-at-each-sign-in ()
  "A sync of the restore mark stalled in an earlier session is shown again.
Each sign-in names it, in the words `techo-sync-sync-stop' gives."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (techo-store-put-sync techo-sync--store
                          (list :synced techo-store-test-m0 :left nil :suspect techo-store-test-m1
                                :sends 4 :round 2 :stalled "unanswered"))
    (techo-store-test-crash default-directory)
    (let* ((first (techo-store-test-shown (techo-store-test-act-login)))
           (stall (techo-sync-sync-stop))
           (second (progn (techo-sync-reset)
                          (techo-store-test-shown (techo-store-test-act-login)))))
      (should (stringp stall))
      (should (equal (list (member (concat "Techo: " stall) first)
                           (member (concat "Techo: " stall) second))
                     (list (list (concat "Techo: " stall)) (list (concat "Techo: " stall))))))))

(ert-deftest techo-store-test-a-create-stalled-offline-stays-stalled-in-a-later-session ()
  "A new Note whose creates got no answer stays stalled in a later session.
The sign-in reads the first mark.  Its first save, offline: four
creates lost, and it stalls, saying so.  The next session keeps the
stall: nothing was out, so the restart takes nothing for it, and a save
says the Note is stopped.  Or the fourth create was out when the
session ended: the restart takes it as lost, and the Note stalls at the
sign-in, saying so.  Either way a resume sends the create: one node."
  (dolist (out '(nil t))
    (techo-store-test-trip
      (techo-store-test-act-login) (techo-store-test-settle)
      (let ((lost 0) (deadline (+ (float-time) 10)))
        (let ((techo-http-transport
               (lambda (request callback)
                 (push request techo-store-test-sent)
                 (cl-incf lost)
                 ;; With OUT the last create is never answered: the session ends first.
                 (unless (and out (= lost techo-sync-attempt-budget))
                   (push (run-at-time 0 nil callback '(:error timeout))
                         techo-store-test-timers)))))
          (techo-store-test-act-enrol)
          (while (and (< lost techo-sync-attempt-budget) (< (float-time) deadline))
            (accept-process-output nil 0.001))
          (unless out (techo-store-test-settle)))
        (let ((record (techo-sync-record (car (techo-store-ids techo-sync--store)))))
          (should (equal (list lost (plist-get record :state) (plist-get record :stopped)
                               (and (plist-get record :in-flight) t))
                         (if out (list 4 'creating nil t)
                           (list 4 'stalled "the create got no answer after 4 requests; \
resume to try again"
                                 nil))))))
      (techo-store-test-crash default-directory)
      (let* ((shown (techo-store-test-shown
                      (techo-store-test-act-login) (techo-store-test-settle)
                      ;; A save of the same bytes: the Note is stopped, and says so.
                      (techo-store-test-in-buffer (lambda ()
                                                    (set-buffer-modified-p t)
                                                    (save-buffer)))
                      (techo-store-test-settle)))
             (id (car (techo-store-ids techo-sync--store)))
             (record (techo-sync-record id)))
        (should (equal (list (plist-get record :state) (plist-get record :stage)
                             (plist-get record :stopped)
                             (and (member "Techo: n.org: the create got no answer after 4 \
requests; resume to try again" shown) t)
                             (and (member "Techo: n.org is stopped; the save was not sent" shown)
                                  t)
                             (hash-table-count (techo-store-test-get :nodes)))
                       (list 'stalled 'creating "the create got no answer after 4 requests; \
resume to try again"
                             out t 0)))
        (techo-sync-resume (expand-file-name "n.org")) (techo-store-test-settle)
        (setq record (techo-sync-record id))
        (should (equal (list (hash-table-count (techo-store-test-get :nodes))
                             (techo-store-test-get :creates)
                             (alist-get 'body (gethash id (techo-store-test-get :nodes)))
                             (plist-get record :machine) (plist-get record :state)
                             (plist-get record :stopped))
                       '(1 1 "* apples\n" upload idle nil)))))))

(ert-deftest techo-store-test-a-waiting-note-waits-in-a-later-session-till-a-step-ends-it ()
  "A Note that waits still waits in a later session, till a step ends it.
The sign-in reads the first mark.  The Note's first save meets a spec's
create table, which has no row for a queued Note's dispatch: the Note
waits, sends nothing, says so, and the shell settles.  The next session
has the real table, and the Note still waits, its wait in its record:
its facts are as they were, so it is not tried, and nothing is sent for
it.  A poll: the feed's page shows another mark, a restore, which the
sync's read takes, and every Note's table takes `restore-learned'.
That step ends the wait: the Note is tried, and created under the new
mark."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (let* ((real (symbol-function 'techo-machine-step))
           (shown (cl-letf (((symbol-function 'techo-machine-step)
                             (lambda (machine state input)
                               (if (and (eq machine techo-machine-create) (eq state 'queued)
                                        (eq (car input) 'dispatch))
                                   (signal 'techo-machine-no-transition
                                           (list 'create state input))
                                 (funcall real machine state input)))))
                    (techo-store-test-shown
                      (techo-store-test-act-enrol) (techo-store-test-settle))))
           (id (car (techo-store-ids techo-sync--store))) (record (techo-sync-record id))
           (sent nil))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           (plist-get (plist-get record :waiting) :event)
                           (plist-get (plist-get record :waiting) :facts)
                           (hash-table-count (techo-store-test-get :nodes))
                           (seq-filter (lambda (line) (string-search " waits: " line)) shown))
                     (list 'queued nil 'dispatch nil 0
                           (list (concat "Techo: n.org waits: the create table has no row for \
state `queued' and event `dispatch' nil.  Nothing was sent; it is tried again when something \
changes, and M-x techo-sync-resume tries it now")))))
      (techo-store-test-crash default-directory)
      (setq sent (length techo-store-test-sent))
      (techo-store-test-act-login) (techo-store-test-settle)
      (should (equal (list (techo-store-test-paths-since sent) (techo-sync-record id))
                     (list '("/v1/account") record)))
      (techo-store-test-set :mark techo-store-test-m1)
      (techo-sync-poll) (techo-store-test-settle)
      (setq record (techo-sync-record id))
      (should (equal (list (hash-table-count (techo-store-test-get :nodes))
                           (techo-store-test-get :creates)
                           (plist-get (techo-store-sync techo-sync--store) :synced)
                           (plist-get record :machine) (plist-get record :state)
                           (plist-get record :stopped) (plist-get record :waiting))
                     (list 1 1 techo-store-test-m1 'upload 'idle nil nil))))))

(ert-deftest techo-store-test-a-save-cut-before-its-commit-is-named-at-restart ()
  "A file whose bytes are not those its record last took is named at restart.
A kill can cut a save after the file is written and before its event
commits.  The next session says to save the file again; it sends
nothing by itself."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let ((record (techo-sync-record (techo-store-test-only-id))) (sent nil) (shown nil))
      ;; The save's bytes reach the file; the kill comes before its commit.
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region "* pears\n" nil "n.org" t 'silent))
      (techo-store-test-crash default-directory)
      (setq sent (length techo-store-test-sent))
      (setq shown (techo-store-test-shown (techo-store-test-act-login) (techo-store-test-settle)))
      (should (equal (list (seq-filter (lambda (line) (string-search "Save it again" line)) shown)
                           (techo-store-test-paths-since sent)
                           (techo-sync-record (techo-store-test-only-id)))
                     (list (list (concat "Techo: n.org changed since Techo last took it: a save \
may have been cut short when the last session ended.  Save it again to send it"))
                           '("/v1/account") record))))))

(ert-deftest techo-store-test-an-event-that-does-not-commit-frees-the-wire ()
  "An event whose COMMIT fails sends nothing, and leaves the wire free.
The request it would have sent never goes; the next save's does.  The
save itself does not fail: its file is pending (`save-never-fails')."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let ((real (symbol-function 'sqlite-commit)) (fail t) (sent (length techo-store-test-sent)))
      (cl-letf (((symbol-function 'sqlite-commit)
                 (lambda (db) (if fail (progn (setq fail nil) nil) (funcall real db)))))
        (should (equal (car (techo-store-test-error #'techo-store-test-act-edit)) 'ok)))
      (should (equal (list fail techo-sync--pending) (list nil (list (expand-file-name "n.org")))))
      (should (equal (list techo-sync--out
                           (plist-get (techo-sync-record (techo-store-test-only-id)) :in-flight)
                           (techo-store-test-paths-since sent))
                     '(nil nil nil)))
      (techo-store-test-act-edit) (techo-store-test-settle)
      (should (equal (alist-get 'body (gethash (techo-store-test-only-id)
                                               (techo-store-test-get :nodes)))
                     "* apples\n* pears\n")))))

(ert-deftest techo-store-test-a-restart-ends-every-backoff ()
  "A Note's wait for a backoff, or the sync's, ends at a restart.
No timer of the earlier session runs, so a wait kept would wait for
nothing: the Note's edit goes at the sign-in, and so does the sync's
read."
  (let ((techo-sync-backoff 60) (far (+ (float-time) 3600)))
    (techo-store-test-trip
      (techo-store-test-act-login) (techo-store-test-settle)
      (techo-store-test-act-enrol) (techo-store-test-settle)
      (let ((id (techo-store-test-only-id)))
        ;; An edit taken and then a backoff, when the session ended.
        (setq techo-sync--key nil)
        (techo-store-test-act-edit)
        (techo-store-put-record techo-sync--store id
                                (plist-put (techo-sync-record id) :retry-at far))
        (techo-store-test-crash default-directory)
        (techo-store-test-act-login) (techo-store-test-settle)
        (should (equal (alist-get 'body (gethash id (techo-store-test-get :nodes)))
                       "* apples\n* pears\n"))))
    (techo-store-test-trip
      (techo-store-test-act-login) (techo-store-test-settle)
      ;; A sync due, its read waiting out a backoff, when the session ended.
      (techo-store-put-sync techo-sync--store
                            (list :synced techo-store-test-m0 :left nil
                                  :suspect techo-store-test-m0 :sends 1 :round 1 :stalled nil
                                  :retry-at far))
      (techo-store-test-crash default-directory)
      (let ((sent (length techo-store-test-sent)) (deadline (+ (float-time) 2)))
        (techo-store-test-act-login)
        (while (and (not (member "/v1/changes/latest" (techo-store-test-paths-since sent)))
                    (< (float-time) deadline))
          (accept-process-output nil 0.01))
        (should (member "/v1/changes/latest" (techo-store-test-paths-since sent)))))))

;;;; The scope lock (M1b3b), against child Emacs processes

;; A child Emacs loads the store (this suite's copy) and holds a lock,
;; or a write transaction on the store, until it is killed with
;; SIGKILL, as `.plans/probe-owner-lock.el' does.

(defvar techo-store-test-children nil
  "The child Emacs processes the running spec started.")

(defun techo-store-test-emacs (&rest args)
  "Return the command line of a child Emacs: the store loaded, then ARGS."
  (append (list (expand-file-name invocation-name invocation-directory) "-Q" "--batch"
                "-l" (expand-file-name "../techo-store.el" techo-store-test-directory))
          args))

(defun techo-store-test-child (ready form)
  "Start a child Emacs to run FORM, then to wait to be killed.
FORM makes the file READY once the child holds what it should.  Wait
for it; fail if it never comes.  Return the process."
  (let* ((deadline (+ (float-time) 30))
         (proc (make-process
                :name "techo-store-test-child" :noquery t :connection-type 'pipe
                :buffer (generate-new-buffer " *techo-store-test-child*")
                :command (techo-store-test-emacs
                          "--eval" (prin1-to-string `(progn ,form (sleep-for 120)))))))
    (push proc techo-store-test-children)
    (while (and (not (file-exists-p ready)) (process-live-p proc) (< (float-time) deadline))
      (accept-process-output proc 0.05))
    (unless (file-exists-p ready)
      (ert-fail (list "the child never got ready"
                      (with-current-buffer (process-buffer proc) (buffer-string)))))
    proc))

(defun techo-store-test-holder (dir ready)
  "Start a child Emacs to take the scope lock in DIR, then make READY."
  (techo-store-test-child ready `(when (techo-store-lock-acquire ,dir)
                                   (write-region "" nil ,ready nil 'silent))))

(defun techo-store-test-kill (proc)
  "SIGKILL PROC and wait until it is gone."
  (when (process-live-p proc) (signal-process proc 9))
  (while (process-live-p proc) (accept-process-output proc 0.05))
  (kill-buffer (process-buffer proc)))

(defun techo-store-test-try (dir)
  "Return whether a new child Emacs takes DIR's scope lock: `owner' or `refused'."
  (with-temp-buffer
    (apply #'call-process (car (techo-store-test-emacs)) nil '(t nil) nil
           (cdr (techo-store-test-emacs
                 "--eval" (prin1-to-string
                           `(princ (if (techo-store-lock-acquire ,dir) "owner" "refused"))))))
    (intern (string-trim (buffer-string)))))

(defun techo-store-test-take (dir)
  "Try to take DIR's scope lock here, and let go of it at once.
Return `owner', `refused', or what it signalled."
  (condition-case problem
      (let ((lock (techo-store-lock-acquire dir)))
        (if (not lock) 'refused (techo-store-lock-release lock) 'owner))
    (error problem)))

(defmacro techo-store-test-with-children (&rest body)
  "Run BODY; then kill every child it started, and take off any guard left."
  (declare (indent 0) (debug t))
  `(let ((techo-store-test-children nil))
     (unwind-protect (progn ,@body)
       (mapc #'techo-store-test-kill techo-store-test-children)
       (setq file-name-handler-alist
             (cl-remove #'techo-store--guard file-name-handler-alist :key #'cdr)))))

(defmacro techo-store-test-locks (&rest body)
  "Run BODY with `dir' a fresh directory, and with children; clean both up after."
  (declare (indent 0) (debug t))
  `(techo-store-test-in-dir (techo-store-test-with-children ,@body)))

(ert-deftest techo-store-test-the-scope-lock-has-one-owner-till-sigkill ()
  "Another Emacs holding the scope lock: an acquire here is refused at once.
Refused, it holds nothing; once that Emacs is killed with SIGKILL the
lock is free."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "data/scopes/a" dir))
           (holder (techo-store-test-holder scope (expand-file-name "ready" dir)))
           (start (float-time))
           (first (techo-store-test-take scope))
           (took (- (float-time) start)))
      (should (equal (list first (< took 0.5)) '(refused t)))
      (should (eq (techo-store-test-take scope) 'refused))
      (techo-store-test-kill holder)
      (let ((lock (techo-store-lock-acquire scope)))
        (unwind-protect (should (and lock (techo-store-lock-held-p lock)))
          (when lock (techo-store-lock-release lock)))))))

(ert-deftest techo-store-test-a-second-acquire-in-the-owner-is-refused ()
  "In the Emacs that holds the scope lock, a second acquire is refused.
It frees nothing: another Emacs is still refused, and the lock still
holds.  Released, the lock is free.  The scope's directory is the
user's alone."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "data/scopes/a" dir))
           (lock (techo-store-lock-acquire scope)))
      (unwind-protect
          (progn
            (should (eql (file-modes scope) #o700))
            (should (eq (techo-store-test-take scope) 'refused))
            (should (eq (techo-store-test-try scope) 'refused))
            (should (techo-store-lock-held-p lock)))
        (techo-store-lock-release lock))
      (should (eq (techo-store-test-try scope) 'owner)))))

(ert-deftest techo-store-test-a-stray-open-of-the-lock-file-is-refused ()
  "In the owning Emacs, nothing opens, replaces or removes the held lock file.
Closing it would free the lock.  Each is refused with
`techo-store-guarded', which is no `file-error', so `find-file-noselect'
stops too.  The lock still holds; another Emacs is refused.  Released,
the guard is off."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "scope" dir))
           (lock (techo-store-lock-acquire scope))
           (file (techo-store-lock-file lock)))
      (unwind-protect
          (progn
            (should (equal (mapcar (lambda (try) (car (techo-store-test-error try)))
                                   (list (lambda () (with-temp-buffer (insert-file-contents file)))
                                         (lambda () (with-temp-buffer
                                                      (insert-file-contents-literally file)))
                                         (lambda () (copy-file file (expand-file-name "copy.db" dir)))
                                         (lambda () (kill-buffer (find-file-noselect file t t)))
                                         (lambda () (delete-file file))
                                         (lambda () (rename-file file (expand-file-name "moved.db" dir)))
                                         (lambda () (write-region "" nil file nil 'silent nil 'excl))))
                           (make-list 7 'techo-store-guarded)))
            (should (eq (techo-store-test-try scope) 'refused))
            (should (techo-store-lock-held-p lock)))
        (techo-store-lock-release lock))
      ;; The visit that was refused leaves an empty buffer.
      (dolist (buffer (buffer-list))
        (when (string-prefix-p "lock.db" (buffer-name buffer)) (kill-buffer buffer)))
      (let ((left (rassq #'techo-store--guard file-name-handler-alist)))
        (setq file-name-handler-alist
              (cl-remove #'techo-store--guard file-name-handler-alist :key #'cdr))
        (should-not left)))))

(ert-deftest techo-store-test-a-replaced-lock-file-is-noticed ()
  "A lock file deleted from outside, and owned anew elsewhere: the owner sees it.
Another Emacs owns a new one.  The owner's file is no longer the one
it locked, by device and inode."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "scope" dir))
           (lock (techo-store-lock-acquire scope)))
      (unwind-protect
          (progn
            (should (techo-store-lock-held-p lock))
            (let ((inhibit-file-name-handlers '(techo-store--guard))
                  (inhibit-file-name-operation 'delete-file))
              (delete-file (techo-store-lock-file lock)))
            (techo-store-test-holder scope (expand-file-name "ready" dir))
            (should-not (techo-store-lock-held-p lock)))
        (techo-store-lock-release lock)))))

(ert-deftest techo-store-test-a-stray-close-of-the-lock-file-is-noticed ()
  "An open and close of the lock file past the guard: the owner sees it.
It frees the lock.  Another Emacs takes it and writes its token, which
the owner reads back from the file, its page cache dropped first."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "scope" dir))
           (lock (techo-store-lock-acquire scope)))
      (unwind-protect
          (progn
            (let ((inhibit-file-name-handlers '(techo-store--guard))
                  (inhibit-file-name-operation 'insert-file-contents))
              (with-temp-buffer (insert-file-contents-literally (techo-store-lock-file lock))))
            (techo-store-test-holder scope (expand-file-name "ready" dir))
            (should-not (techo-store-lock-held-p lock)))
        (techo-store-lock-release lock)))))

(ert-deftest techo-store-test-a-lock-file-overwritten-in-place-is-noticed ()
  "A lock file written over in place from outside: the owner sees it.
Its device and inode are the ones locked, but its owner row can no
longer be read, so the token is not shown to be there: not held."
  (techo-store-test-locks
    (let* ((scope (expand-file-name "scope" dir))
           (lock (techo-store-lock-acquire scope))
           (file (techo-store-lock-file lock))
           (identity (techo-store--identity file)))
      (unwind-protect
          (progn
            (should (techo-store-lock-held-p lock))
            (let ((inhibit-file-name-handlers '(techo-store--guard))
                  (inhibit-file-name-operation 'write-region)
                  (create-lockfiles nil))
              (write-region (make-string 4096 ?x) nil file nil 'silent))
            (should (equal (techo-store--identity file) identity))
            (should-not (techo-store-lock-held-p lock)))
        (techo-store-lock-release lock)))))

(ert-deftest techo-store-test-a-lock-file-that-is-no-database-is-an-error ()
  "Busy is a refusal; any other error is an error, and holds nothing."
  (techo-store-test-locks
    (let ((scope (expand-file-name "scope" dir)))
      (make-directory scope)
      (with-temp-file (expand-file-name "lock.db" scope) (insert (make-string 4096 ?x)))
      (let ((taken (techo-store-test-take scope)))
        (should (consp taken))
        (should-not (techo-store--busy-p taken))
        (should-not (rassq #'techo-store--guard file-name-handler-alist))))))

(ert-deftest techo-store-test-a-lock-file-replaced-while-it-is-taken-is-not-owned ()
  "The lock file's device and inode are read before the open and again after.
A file replaced in between, and locked by another Emacs, is not taken."
  (techo-store-test-locks
    (let ((scope (expand-file-name "scope" dir)) (calls 0))
      (make-directory scope)
      (advice-add 'techo-store--identity :before
                  (lambda (file)
                    (when (= (cl-incf calls) 2)
                      (delete-file file)
                      (techo-store-test-holder scope (expand-file-name "ready" dir))))
                  '((name . techo-store-test-window)))
      (unwind-protect (should (eq (techo-store-test-take scope) 'refused))
        (advice-remove 'techo-store--identity 'techo-store-test-window))
      (should (> calls 2)))))

;;;; The shell on a scope (M1b3b)

(defun techo-store-test-told (regexp)
  "Return how many log entries shown to the person match REGEXP."
  (seq-count (lambda (l) (and (memq (nth 1 l) '(stop wait refused user))
                              (techo-store-test-said-p regexp (nth 2 l))))
             techo-sync-log))

(defun techo-store-test-save-edit (line)
  "Add LINE to n.org in a buffer and save it, with a hook after Techo's.
Return (ERROR LATER): what the save signalled, a quit included, and
whether the later hook ran."
  (let ((later nil) (error nil))
    (techo-store-test-in-buffer
     (lambda ()
       (goto-char (point-max))
       (insert line)
       (add-hook 'after-save-hook (lambda () (setq later t)) 90 t)
       (setq error (condition-case problem (progn (save-buffer) nil)
                     ((debug error quit) problem)))))
    (list error later)))

(ert-deftest techo-store-test-another-emacs-holding-the-scope-opens-nothing-here ()
  "While another Emacs holds the scope's lock, this one opens and sends nothing.
A login and a poll each say that Emacs syncs this account, and give
`not-owner'.  Once it is killed with SIGKILL, the login opens the scope
and signs in with the stored key."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (let ((scope (file-name-directory (techo-store-file techo-sync--store)))
            (holder nil) (sent nil))
        (techo-sync-reset)
        (setq holder (techo-store-test-holder scope (expand-file-name "ready" dir))
              sent (length techo-store-test-sent))
        (should (equal (list (techo-sync-login techo-store-test-email techo-store-test-password)
                             (techo-sync-poll) techo-sync--store (techo-store-test-paths-since sent))
                       '(not-owner not-owner nil nil)))
        (should (= (techo-store-test-told "\\`Another Emacs syncs this account") 2))
        (techo-store-test-kill holder)
        (should (eq (techo-sync-login) 'signed-in))
        (should (equal (techo-store-test-paths-since sent) '("/v1/account")))))))

(ert-deftest techo-store-test-a-lost-lock-writes-nothing ()
  "A lock file replaced from outside: the next event writes nothing.
The session ends.  The save that finds it does not fail, and the hooks
after Techo's run.
The store is closed and its lock let go; the key is forgotten in
memory, not left for revoking, since it still works; the person is
told, once.  Nothing is sent."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (techo-store-test-act-enrol) (techo-store-test-settle)
      (let* ((file (techo-store-file techo-sync--store))
             (scope (file-name-directory file))
             (id (techo-store-test-only-id))
             (before (techo-sync-record id))
             (sent (length techo-store-test-sent)))
        (let ((inhibit-file-name-handlers '(techo-store--guard))
              (inhibit-file-name-operation 'delete-file))
          (delete-file (expand-file-name "lock.db" scope)))
        (techo-store-test-holder scope (expand-file-name "ready" dir))
        (should (equal (techo-store-test-save-edit "* pears\n") '(nil t)))
        (should (equal (list techo-sync--store techo-sync--lock techo-sync--key
                             techo-sync--pending (techo-store-test-paths-since sent))
                       '(nil nil nil nil nil)))
        (should (= (techo-store-test-told "lost the lock") 1))
        (techo-store-test-open store file
          (should (equal (list (techo-store-record store id) (techo-store-field store :revoke)
                               (techo-store-field store :dead))
                         (list before nil nil))))))))

(ert-deftest techo-store-test-a-busy-store-never-fails-a-save ()
  "A store another program keeps busy: the save does not fail; its file is pending.
The hooks after Techo's run, and nothing is sent.  A timer is set to
try again; a try while the store is busy keeps the file pending, and
once it is free a try takes the save, which is sent.  A quit in the
hook stays there, and a quit flag set meanwhile is cleared."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (techo-store-test-act-enrol) (techo-store-test-settle)
      (let* ((file (techo-store-file techo-sync--store))
             (note (expand-file-name "n.org"))
             (ready (expand-file-name "ready" dir))
             (sent (length techo-store-test-sent))
             (holder (techo-store-test-child ready
                                             `(let ((db (sqlite-open ,file)))
                                                (sqlite-execute db "BEGIN EXCLUSIVE")
                                                (write-region "" nil ,ready nil 'silent)))))
        (should (equal (techo-store-test-save-edit "* pears\n") '(nil t)))
        (should (equal (list techo-sync--pending (techo-store-test-paths-since sent))
                       (list (list note) nil)))
        (should (and (timerp techo-sync--pending-timer)
                     (eq (timer--function techo-sync--pending-timer) #'techo-sync--retry-pending)))
        (techo-sync--retry-pending)
        (should (equal techo-sync--pending (list note)))
        (techo-store-test-kill holder)
        (techo-sync--retry-pending)
        (should-not techo-sync--pending)
        (techo-store-test-settle)
        (should (equal (alist-get 'body (gethash (techo-store-test-only-id)
                                                 (techo-store-test-get :nodes)))
                       "* apples\n* pears\n"))
        (cl-letf (((symbol-function 'techo-sync-saved) (lambda (_file) (signal 'quit nil))))
          (should (equal (techo-store-test-save-edit "* bread\n") '(nil t))))
        (should (equal techo-sync--pending (list note)))
        (cl-letf (((symbol-function 'techo-sync-saved) (lambda (_file) (setq quit-flag t))))
          (should (equal (techo-store-test-save-edit "* milk\n") '(nil t))))))))

;;;; Every write behind the lock: the review's fix round (M1b3b)

(defun techo-store-test-unlock (scope)
  "Delete SCOPE's lock file from outside, past the guard, as a shell's `rm' would."
  (let ((inhibit-file-name-handlers '(techo-store--guard))
        (inhibit-file-name-operation 'delete-file))
    (delete-file (expand-file-name "lock.db" scope))))

(defmacro techo-store-test-watching-writes (var &rest body)
  "Run BODY, pushing onto VAR each store or Note file write made with a lock lost.
That is, while the session still has its lock but no longer holds it."
  (declare (indent 1) (debug t))
  `(let ((watch (lambda (name)
                  (lambda (&rest _)
                    (when (and techo-sync--lock
                               (not (techo-store-lock-held-p techo-sync--lock)))
                      (push name ,var))))))
     (advice-add 'techo-store--exec :before (funcall watch 'store)
                 '((name . techo-store-test-watch)))
     (advice-add 'techo-note-write :before (funcall watch 'file)
                 '((name . techo-store-test-watch)))
     (unwind-protect (progn ,@body)
       (advice-remove 'techo-store--exec 'techo-store-test-watch)
       (advice-remove 'techo-note-write 'techo-store-test-watch))))

(ert-deftest techo-store-test-a-lost-lock-stops-an-enrol-before-it-writes ()
  "Another Emacs owns the scope now: an enrol writes nothing, nor changes a buffer.
Its enrolment is an event, so the lock is checked first; the session
ends, said once."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (let* ((file (techo-store-file techo-sync--store))
             (m (expand-file-name "m.org"))
             (buffer nil) (result nil) (wrote nil))
        (write-region "#+title: Other\n* x\n" nil m nil 'silent)
        (techo-store-test-unlock (file-name-directory file))
        (techo-store-test-holder (file-name-directory file) (expand-file-name "ready" dir))
        (setq buffer (find-file-noselect m))
        (unwind-protect
            (techo-store-test-watching-writes wrote
              (with-current-buffer buffer
                (setq result (list (techo-sync-enrol) (buffer-modified-p)))))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer))
        (should (equal (list result wrote techo-sync--store) '((lock-lost nil) nil nil)))
        (should (= (techo-store-test-told "lost the lock") 1))
        (techo-store-test-open store file
          (should-not (member (file-truename m) (techo-store-field store :enrolled))))))))

(ert-deftest techo-store-test-a-lost-lock-stops-the-feed-before-it-writes ()
  "Another Emacs owns the scope while a page is out: its answer applies nothing.
The answer to the feed is no event, so the lock is checked first:
nothing is written to the store or to a Note file, and nothing more is
sent.  The session ends, said once; the feed is not stopped as well."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (techo-store-test-act-enrol) (techo-store-test-settle)
      (let* ((file (techo-store-file techo-sync--store))
             (id (techo-store-test-only-id))
             (record (techo-sync-record id))
             (bytes (techo-store-test-bytes (expand-file-name "n.org")))
             (stash nil) (sent nil) (wrote nil))
        ;; Answers wait in STASH till released, so no timer takes them early.
        (let ((techo-http-transport
               (lambda (request callback)
                 (push request techo-store-test-sent)
                 (push (cons callback (techo-store-test-serve request)) stash))))
          (techo-store-test-act-remote)
          (should (equal (plist-get techo-sync--out :label) "page"))
          (techo-store-test-unlock (file-name-directory file))
          (techo-store-test-holder (file-name-directory file) (expand-file-name "ready" dir))
          (setq sent (length techo-store-test-sent))
          (techo-store-test-watching-writes wrote
            (while stash
              (let ((next (car (last stash))))
                (setq stash (butlast stash))
                (funcall (car next) (cdr next))))))
        (should (equal (list wrote (techo-store-test-paths-since sent) techo-sync--store
                             (techo-sync-feed-stop))
                       '(nil nil nil nil)))
        (should (equal (list (techo-store-test-told "lost the lock")
                             (techo-store-test-told "the feed stopped"))
                       '(1 0)))
        (should (equal (techo-store-test-bytes (expand-file-name "n.org")) bytes))
        (techo-store-test-open store file
          (should (equal (techo-store-record store id) record)))))))

(ert-deftest techo-store-test-a-lock-lost-just-before-a-workers-write-writes-no-file ()
  "The lock is checked again just before the worker writes a Note file.
Lost after the node was read and judged: the file is not written, nor
its record, and the session ends."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let* ((file (techo-store-file techo-sync--store))
           (id (techo-store-test-only-id))
           (record (techo-sync-record id))
           (bytes (techo-store-test-bytes (expand-file-name "n.org")))
           (wrote nil))
      (advice-add 'techo-sync--write-target :before
                  (lambda (&rest _) (techo-store-test-unlock (file-name-directory file)))
                  '((name . techo-store-test-window)))
      (unwind-protect
          (techo-store-test-watching-writes wrote
            (techo-store-test-act-remote)
            (let ((deadline (+ (float-time) 5)))
              (while (and techo-sync--store (< (float-time) deadline))
                (accept-process-output nil 0.01))))
        (advice-remove 'techo-sync--write-target 'techo-store-test-window))
      (should (equal (list wrote techo-sync--store) '(nil nil)))
      (should (equal (techo-store-test-bytes (expand-file-name "n.org")) bytes))
      (techo-store-test-open store file
        (should (equal (techo-store-record store id) record))))))

(ert-deftest techo-store-test-a-lock-lost-while-an-answer-is-taken-writes-no-stop ()
  "An answer whose step fails is stopped in an event of its own, under the lock.
The lock lost while the answer was taken: the Note's stop is not
written, and the session ends, said once."
  (techo-store-test-trip
    (techo-store-test-act-login) (techo-store-test-settle)
    (techo-store-test-act-enrol) (techo-store-test-settle)
    (let ((file (techo-store-file techo-sync--store)) (id (techo-store-test-only-id)))
      (cl-letf (((symbol-function 'techo-sync--note-answer)
                 (lambda (&rest _)
                   (techo-store-test-unlock (file-name-directory file))
                   (error "Something unexpected"))))
        (techo-store-test-act-edit)
        (let ((deadline (+ (float-time) 5)))
          (while (and techo-sync--store (< (float-time) deadline))
            (accept-process-output nil 0.01))))
      (should (equal (list techo-sync--store (techo-store-test-told "lost the lock"))
                     '(nil 1)))
      (techo-store-test-open store file
        (should-not (plist-get (techo-store-record store id) :stopped))))))

(ert-deftest techo-store-test-the-pending-retry-stops-once-the-store-is-closed ()
  "The retry of pending saves stops once the store is closed; it opens none.
Two saves wait for a busy store.  The lock file goes meanwhile: the
first save tried ends the session, and the second is not taken by
opening the store again and taking a new lock."
  (techo-store-test-trip
    (techo-store-test-with-children
      (techo-store-test-act-login) (techo-store-test-settle)
      (techo-store-test-act-enrol) (techo-store-test-settle)
      (write-region "#+title: Two\n* a\n" nil "m.org" nil 'silent)
      (let ((buffer (find-file-noselect (expand-file-name "m.org"))))
        (unwind-protect (with-current-buffer buffer (techo-sync-enrol) (save-buffer))
          (kill-buffer buffer)))
      (techo-store-test-settle)
      (let* ((file (techo-store-file techo-sync--store))
             (scope (file-name-directory file))
             (ready (expand-file-name "ready" dir))
             (holder (techo-store-test-child ready
                                             `(let ((db (sqlite-open ,file)))
                                                (sqlite-execute db "BEGIN EXCLUSIVE")
                                                (write-region "" nil ,ready nil 'silent)))))
        (techo-store-test-save-edit "* x\n")
        (let ((default-directory dir))
          (let ((buffer (find-file-noselect (expand-file-name "m.org"))))
            (unwind-protect
                (with-current-buffer buffer
                  (goto-char (point-max)) (insert "* y\n") (save-buffer))
              (with-current-buffer buffer (set-buffer-modified-p nil))
              (kill-buffer buffer))))
        (should (= (length techo-sync--pending) 2))
        (techo-store-test-kill holder)
        (techo-store-test-unlock scope)
        (techo-sync--retry-pending)
        (should (equal (list techo-sync--store techo-sync--lock techo-sync--pending
                             (and (memq #'techo-sync--after-save after-save-hook) t)
                             (file-exists-p (expand-file-name "lock.db" scope)))
                       '(nil nil nil nil nil)))
        (should (= (techo-store-test-told "lost the lock") 1))))))

;;;; Schema 1 upgraded, and the server's links (slice M3d5)

(defconst techo-store-test-schema-1
  '("CREATE TABLE meta (name TEXT PRIMARY KEY, value)"
    "CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL)"
    "CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL)"
    "INSERT INTO meta VALUES ('schema', 1)")
  "The statements slice M1a's store made, schema 1, before slice M3d5.")

(defun techo-store-test-old-store (file count &optional fields)
  "Make FILE a store of schema 1 holding COUNT records, FIELDS and a sync record.
As a build before slice M3d5 kept it.  FIELDS is a plist of the
server's fields.  Return the records, by ID, as kept."
  (let ((db (sqlite-open file)) (records nil))
    (dolist (statement techo-store-test-schema-1) (sqlite-execute db statement))
    (dotimes (i count)
      (let ((id (format "019ae000-0000-7000-8000-%012d" i))
            (record (list :machine 'upload :state 'idle :n i
                          :base (list :revision (1+ i) :title (format "Note %d café" i)))))
        (sqlite-execute db "INSERT INTO records VALUES (?, ?)"
                        (list id (prin1-to-string record)))
        (push (cons id record) records)))
    (cl-loop for (name value) on fields by #'cddr
             do (sqlite-execute db "INSERT INTO fields VALUES (?, ?)"
                                (list (symbol-name name) (prin1-to-string value))))
    (sqlite-execute db "INSERT INTO meta VALUES ('sync', ?)"
                    (list (prin1-to-string '(:synced "00000000000000a0" :left nil :suspect nil
                                                     :sends 0 :round 2 :stalled nil))))
    (sqlite-close db)
    (nreverse records)))

(defconst techo-store-test-schema-now
  '(("edges" "fields" "files" "heads" "images" "left_out" "meta" "records") 3)
  "What `techo-store-test-tables' returns of a store of this schema.")

(defun techo-store-test-tables (file)
  "Return the tables of the store FILE and its schema version, read raw."
  (let ((db (sqlite-open file)))
    (prog1 (list (mapcar #'car (sqlite-select db "SELECT name FROM sqlite_master \
WHERE type = 'table' ORDER BY name"))
                 (caar (sqlite-select db "SELECT value FROM meta WHERE name = 'schema'")))
      (sqlite-close db))))

(ert-deftest techo-store-test-a-schema-1-store-is-upgraded-with-its-records-intact ()
  "A store an earlier build kept, schema 1, opens as this one, all of it there.
Its records, fields and sync record are as they were; the tables
`edges' and `heads' are new and empty; and the replay that fills them
is owed up to the feed's position its seq names (slice M3d5, D6), none
when the feed held nothing, and one whose end the next page fixes when
no seq was kept.  Opened again, it is as it was: no second upgrade."
  (techo-store-test-in-dir
    (pcase-dolist (`(,name ,fields ,replay)
                   '(("s.sqlite" (:cursor "c41" :seq 41 :account "acct") (:after nil :end 41 :at 0))
                     ("z.sqlite" (:cursor "c0" :seq 0) nil)
                     ("n.sqlite" (:cursor "c9") (:after nil :end nil :at 0))))
      (let* ((file (expand-file-name name dir))
             (records (techo-store-test-old-store file 3 fields)))
        (should (equal (techo-store-test-tables file) '(("fields" "meta" "records") 1)))
        (dotimes (_ 2)
          (techo-store-test-open store file
            (should (equal (list (mapcar (lambda (entry) (techo-store-record store (car entry)))
                                         records)
                                 (techo-store-ids store) (techo-store-fields store)
                                 (techo-store-sync store) (techo-store-replay store)
                                 (techo-store-links-out store (car (car records)))
                                 (techo-store-head store (car (car records))))
                           (list (mapcar #'cdr records) (mapcar #'car records) fields
                                 '(:synced "00000000000000a0" :left nil :suspect nil :sends 0
                                           :round 2 :stalled nil)
                                 replay nil nil))))
          (should (equal (techo-store-test-tables file)
                         techo-store-test-schema-now)))))))

(ert-deftest techo-store-test-a-kill-before-the-upgrade-s-commit-leaves-schema-1 ()
  "A kill in the upgrade, before its one commit, leaves the store as it was.
Schema 1, three tables, every record; the next open upgrades it whole.
The upgrade is one transaction (`techo-store--upgrade'): a kill
between its new tables and its new version would otherwise leave a
store no build reads."
  (techo-store-test-in-dir
    (let* ((file (expand-file-name "s.sqlite" dir))
           (records (techo-store-test-old-store file 2 '(:cursor "c5" :seq 5)))
           (techo-store-test-kill '(before . 1)) (techo-store-test-commits 0)
           (techo-store-test-points nil))
      (advice-add 'techo-store-call-in-transaction :around #'techo-store-test--transaction)
      (advice-add 'techo-store--exec :before #'techo-store-test--wrote)
      (unwind-protect
          (should (equal (catch 'techo-store-test-killed (techo-store-open file) 'opened)
                         '(before . 1)))
        (advice-remove 'techo-store-call-in-transaction #'techo-store-test--transaction)
        (advice-remove 'techo-store--exec #'techo-store-test--wrote))
      (should (equal (techo-store-test-tables file) '(("fields" "meta" "records") 1)))
      (techo-store-test-open store file
        (should (equal (list (mapcar (lambda (entry) (techo-store-record store (car entry))) records)
                             (techo-store-replay store))
                       (list (mapcar #'cdr records) '(:after nil :end 5 :at 0)))))
      (should (equal (techo-store-test-tables file)
                     techo-store-test-schema-now)))))

(ert-deftest techo-store-test-an-edge-is-kept-by-the-newest-item-that-set-it ()
  "An edge changes only for an item after the one that last set it.
A link item then an older unlink: still there; a newer unlink removes
it; the same item again changes nothing.  So a page applied twice, or
an old item of the replay applied after a live one, undoes nothing
\(slice M3d5, D6).  A read of the source's links sets every edge out of
it kept from the page's latest or before: listed, present; not listed,
absent; one kept from a later item stays."
  (techo-store-test-open store nil
    (techo-store-transaction store
      (should (techo-store-edge-put store "a" "related" "b" t 5))
      (should-not (techo-store-edge-put store "a" "related" "b" nil 4))
      (should-not (techo-store-edge-put store "a" "related" "b" nil 5))
      (should (equal (techo-store-edge store "a" "related" "b") '(t . 5)))
      (should (techo-store-edge-put store "a" "related" "b" nil 7))
      (should (equal (techo-store-edge store "a" "related" "b") '(nil . 7)))
      (should-not (techo-store-edge-put store "a" "related" "b" t 6))
      (should (techo-store-edge-put store "a" "mentions" "c" t 2))
      (should (techo-store-edge-put store "a" "blocks" "d" t 9))
      (should (equal (techo-store-links-out store "a") '(("blocks" . "d") ("mentions" . "c"))))
      ;; A read after the page whose latest is 8: c gone, e new, d's item 9 stands.
      (techo-store-edges-read store "a" '(("mentions" . "e") ("related" . "b")) 8)
      (should (equal (list (techo-store-links-out store "a") (techo-store-links-in store "e")
                           (techo-store-edge store "a" "mentions" "c"))
                     '((("blocks" . "d") ("mentions" . "e") ("related" . "b"))
                       (("mentions" . "a")) (nil . 8)))))))

(ert-deftest techo-store-test-a-read-of-links-outranks-every-older-item-of-its-source ()
  "No item of a source at or before a read of its links changes its edges.
The read, after the page whose latest is 10, holds every change of the
source up to 10, the links it does not list among them: an item at 5
or 10 linking the source to a node the read did not list is not kept,
nor one removing a link it listed; one at 11 is.  The stamp is the
source's alone, and no head: a start again forgets it with the rest
\(slice M3d5's review)."
  (techo-store-test-open store nil
    (techo-store-transaction store
      (techo-store-edges-read store "s" '(("related" . "t")) 10)
      (should-not (techo-store-edge-put store "s" "mentions" "u" t 5))
      (should-not (techo-store-edge-put store "s" "mentions" "u" t 10))
      (should-not (techo-store-edge-put store "s" "related" "t" nil 7))
      (should (equal (list (techo-store-links-out store "s") (techo-store-head store "s"))
                     '((("related" . "t")) nil)))
      (should (techo-store-edge-put store "o" "mentions" "u" t 5))
      (should (techo-store-edge-put store "s" "mentions" "u" t 11))
      (should (equal (techo-store-links-out store "s") '(("mentions" . "u") ("related" . "t"))))
      (techo-store-clear-edges store)
      (should (techo-store-edge-put store "s" "blocks" "u" t 5)))))

(ert-deftest techo-store-test-a-read-stamped-lower-keeps-the-higher-stamp ()
  "A read of a source's links stamped lower than an earlier one keeps the higher.
Pages are applied in the order they were read, but a stamp never goes
back: an item between the two stays refused (the second review)."
  (techo-store-test-open store nil
    (techo-store-transaction store
      (techo-store-edges-read store "s" nil 20)
      (techo-store-edges-read store "s" nil 10)
      (should-not (techo-store-edge-put store "s" "related" "u" t 15))
      (should (techo-store-edge-put store "s" "related" "u" t 21)))))

(ert-deftest techo-store-test-a-purged-node-keeps-no-edge-and-no-head ()
  "A node the feed showed purged loses every edge, and never gets one back.
Its edges to and from it go; an older item linking to it, as the
replay meets one after a live purge, is not kept, nor a read listing
it; nor a head of it from an older item.  Its last head stays, marked,
for naming it.  A head is kept by the newest revision.  Clearing the
copy, as a start again does, forgets tombstones too."
  (techo-store-test-open store nil
    (techo-store-transaction store
      (techo-store-head-put store "p" '(:kind "note" :title "Gone soon" :state "active"
                                              :revision 3))
      (should-not (techo-store-head-put store "p" '(:kind "note" :title "Older" :state "active"
                                                          :revision 2)))
      (techo-store-edge-put store "a" "related" "p" t 4)
      (techo-store-edge-put store "p" "mentions" "a" t 5)
      (techo-store-purge store "p")
      (should (equal (list (techo-store-links-out store "a") (techo-store-links-in store "a")
                           (techo-store-edge store "a" "related" "p"))
                     '(nil nil nil)))
      (should-not (techo-store-edge-put store "a" "blocks" "p" t 2))
      (should-not (techo-store-edge-put store "p" "blocks" "a" t 9))
      (techo-store-edges-read store "a" '(("related" . "p")) 10)
      (should-not (techo-store-head-put store "p" '(:kind "note" :title "Back" :state "active"
                                                          :revision 9)))
      (should (equal (list (techo-store-links-out store "a") (techo-store-head store "p")
                           (techo-store-purged-p store "p"))
                     '(nil (:id "p" :kind "note" :title "Gone soon" :state "active" :revision 3
                                :purged t)
                           t)))
      (techo-store-clear-edges store)
      (should (techo-store-edge-put store "a" "related" "p" t 1))
      (should (equal (list (techo-store-purged-p store "p") (techo-store-head store "p"))
                     '(nil nil))))))

;;;; Schema 2 upgraded, and what schema 3 keeps (slice M5 G2)

(defun techo-store-test-schema-2 (dir)
  "Copy the kept store of schema 2 into DIR and return the copy's name.
`test/store-schema-2.sqlite' was made by `techo-store.el' at `4d621cb',
the last build of schema 2: two enrolled Notes, one with an edit not
sent, a link, a head with no record, a tombstone, and a replay half
done."
  (let ((file (expand-file-name "two.sqlite" dir)))
    (copy-file (expand-file-name "store-schema-2.sqlite" techo-store-test-directory) file)
    (set-file-modes file #o600)
    file))

(defconst techo-store-test-two-ids
  '("019ae000-0000-7000-8000-000000000001" "019ae000-0000-7000-8000-000000000002")
  "The IDs of the records in the kept store of schema 2.")

(defun techo-store-test-two-held (store)
  "Return all the kept store of schema 2 held, as STORE has it now."
  (list (mapcar (lambda (id) (techo-store-record store id)) (techo-store-ids store))
        (techo-store-fields store) (techo-store-sync store) (techo-store-replay store)
        (techo-store-links-out store (car techo-store-test-two-ids))
        (techo-store-head store "019ae000-0000-7000-8000-000000000003")
        (techo-store-head store "019ae000-0000-7000-8000-000000000004")))

(defconst techo-store-test-two-expected
  '(((:id "019ae000-0000-7000-8000-000000000001" :machine upload :state idle
          :file "/home/ada/notes/errands.org"
          :base (:revision 3 :title "Errands" :body "* apples\n"))
     (:id "019ae000-0000-7000-8000-000000000002" :machine upload :state sending
          :file "/home/ada/notes/café.org" :base (:revision 7 :title "Café" :body "old\n")
          :request (:rid "r-1" :if-match 7 :body "an edit not sent yet: café 日本\n")))
    (:cursor "c41" :seq 41 :account "0193a5c0-7b1e-7000-8000-0123456789ab"
             :enrolled ("/home/ada/notes/errands.org" "/home/ada/notes/café.org"))
    (:synced "00000000000000a0" :left nil :suspect nil :sends 0 :round 2 :stalled nil)
    (:after "c20" :end 41 :at 20)
    (("related" . "019ae000-0000-7000-8000-000000000003"))
    (:id "019ae000-0000-7000-8000-000000000003" :kind "note" :title "Made elsewhere"
         :state "active" :revision 1)
    (:id "019ae000-0000-7000-8000-000000000004" :kind "note" :title "Gone" :state "trashed"
         :revision 2 :purged t))
  "What `techo-store-test-two-held' returns when nothing was lost.")

(ert-deftest techo-store-test-a-schema-2-store-is-upgraded-with-all-it-held ()
  "A store the last build of schema 2 made opens as this schema, all of it there.
The edit not sent among it, and the replay half done, which goes on
from its place.  Opened again, it is as it was."
  (techo-store-test-in-dir
    (let ((file (techo-store-test-schema-2 dir)))
      (should (equal (techo-store-test-tables file)
                     '(("edges" "fields" "heads" "meta" "records") 2)))
      (dotimes (_ 2)
        (techo-store-test-open store file
          (should (equal (techo-store-test-two-held store) techo-store-test-two-expected)))
        (should (equal (techo-store-test-tables file) techo-store-test-schema-now))))))

(ert-deftest techo-store-test-a-kill-in-the-upgrade-leaves-schema-2 ()
  "A kill before the upgrade's one commit leaves a store of schema 2, whole.
The next open upgrades it."
  (techo-store-test-in-dir
    (let* ((file (techo-store-test-schema-2 dir))
           (techo-store-test-kill '(before . 1)) (techo-store-test-commits 0)
           (techo-store-test-points nil))
      (advice-add 'techo-store-call-in-transaction :around #'techo-store-test--transaction)
      (advice-add 'techo-store--exec :before #'techo-store-test--wrote)
      (unwind-protect
          (should (equal (catch 'techo-store-test-killed (techo-store-open file) 'opened)
                         '(before . 1)))
        (advice-remove 'techo-store-call-in-transaction #'techo-store-test--transaction)
        (advice-remove 'techo-store--exec #'techo-store-test--wrote))
      (should (equal (techo-store-test-tables file)
                     '(("edges" "fields" "heads" "meta" "records") 2)))
      (techo-store-test-open store file
        (should (equal (techo-store-test-two-held store) techo-store-test-two-expected)))
      (should (equal (techo-store-test-tables file) techo-store-test-schema-now)))))

(ert-deftest techo-store-test-an-upgraded-record-is-not-at-rest-and-its-file-not-known ()
  "After the upgrade every record is looked at, till its next put says more.
None was judged, so none is at rest: skipped, an edit not sent would
wait.  No file name was kept, so each may be any file's.  A put with
both settles that record alone."
  (techo-store-test-in-dir
    (techo-store-test-open store (techo-store-test-schema-2 dir)
      (should (equal (techo-store-ids-not-at-rest store) techo-store-test-two-ids))
      (should (equal (techo-store-ids-of-file store "/any.org") techo-store-test-two-ids))
      (let ((id (car techo-store-test-two-ids)))
        (techo-store-put-record store id (techo-store-record store id) t "/n/errands.org")
        (should (equal (list (techo-store-ids-not-at-rest store)
                             (techo-store-ids-of-file store "/any.org")
                             (techo-store-ids-of-file store "/n/errands.org"))
                       (list (cdr techo-store-test-two-ids) (cdr techo-store-test-two-ids)
                             techo-store-test-two-ids)))))))

(ert-deftest techo-store-test-a-record-is-at-rest-only-when-its-last-put-said-so ()
  "A record is skipped only when the put that wrote it said it is at rest.
A put without the argument is not at rest, a new record's or one over a
record that was: the change it keeps may be an edit to send."
  (techo-store-test-open store nil
    (techo-store-put-record store "b" '(:n 1))
    (techo-store-put-record store "a" '(:n 1) t "/a.org")
    (techo-store-put-record store "c" '(:n 1) nil "/c.org")
    (should (equal (techo-store-ids-not-at-rest store) '("b" "c")))
    (techo-store-put-record store "a" '(:n 2))
    (techo-store-put-record store "b" '(:n 2) t)
    (should (equal (techo-store-ids-not-at-rest store) '("a" "c")))
    (techo-store-drop-record store "a")
    (should (equal (techo-store-ids-not-at-rest store) '("c")))
    (should (equal (techo-store-record store "b") '(:n 2)))))

(ert-deftest techo-store-test-records-are-found-by-file ()
  "The records put with a file are found by it, several in one file too.
One put with no file may be any file's, so it is always among them; one
put with another file leaves the first.  A name past ASCII is found."
  (techo-store-test-open store nil
    (techo-store-put-record store "b" '(:n 1) t "/café 日本.org")
    (techo-store-put-record store "a" '(:n 1) nil "/café 日本.org")
    (techo-store-put-record store "c" '(:n 1) t "/it's.org")
    (should (equal (list (techo-store-ids-of-file store "/café 日本.org")
                         (techo-store-ids-of-file store "/it's.org")
                         (techo-store-ids-of-file store "/none.org"))
                   '(("a" "b") ("c") nil)))
    (techo-store-put-record store "b" '(:n 2) t "/it's.org")
    (techo-store-put-record store "a" '(:n 2))
    (should (equal (list (techo-store-ids-of-file store "/café 日本.org")
                         (techo-store-ids-of-file store "/it's.org"))
                   '(("a") ("a" "b" "c"))))))

(ert-deftest techo-store-test-a-files-status-is-kept-till-it-is-forgotten ()
  "A file's status and its bytes' hash are kept together, the last put's.
The status comes back `equal', whatever it is made of; nil forgets the
file, and only that one."
  (techo-store-test-in-dir
    (let ((file (expand-file-name "s.sqlite" dir)) (status '(12 (26000 1 2 3) (26000 1 2 4) (99 . 7))))
      (techo-store-test-open store file
        (should-not (techo-store-file-status store "/a é.org"))
        (techo-store-put-file-status store "/a é.org" '(1) "h0")
        (techo-store-put-file-status store "/b.org" '(2) "h2")
        (techo-store-put-file-status store "/a é.org" status "h1"))
      (techo-store-test-open store file
        (should (equal (techo-store-file-status store "/a é.org") (cons status "h1")))
        (techo-store-put-file-status store "/a é.org" nil nil)
        (should (equal (list (techo-store-file-status store "/a é.org")
                             (techo-store-file-status store "/b.org"))
                       '(nil ((2) . "h2"))))))))

(ert-deftest techo-store-test-every-agreed-image-is-kept ()
  "Each hash agreed for a node is an image of it for ever, and of no other node.
Dropping the record or starting the server's copy again forgets none:
the old file may come back long after.  One agreed again is one image,
at the later revision."
  (techo-store-test-open store nil
    (techo-store-add-image store "a" "h3" 3)
    (techo-store-add-image store "a" "h4" 4)
    (techo-store-add-image store "a" "h3" 10)
    (techo-store-add-image store "a" "h3" 10)
    (techo-store-add-image store "b" "h5" 5)
    (techo-store-put-record store "a" '(:n 1))
    (techo-store-drop-record store "a")
    (techo-store-purge store "a")
    (techo-store-clear-edges store)
    (should (equal (list (techo-store-image-history store "a")
                         (techo-store-image-history store "a" "h4")
                         (techo-store-image-history store "a" "h5")
                         (techo-store-image-history store "c"))
                   '(((10 . "h3") (4 . "h4")) ((4 . "h4")) nil nil)))))

(ert-deftest techo-store-test-an-images-text-is-the-values-alone ()
  "Equal values give the same bytes to hash, another value or version others.
An old version not known again would be sent over newer text, so the
print variables, text properties and sharing count for nothing.  The
projection's version is in the bytes: a hash made under another one
matches none of this."
  (let* ((value '(:title "Café" :body "* a\n日本\n" :tags ["x" "y"] :links ((related . "n")) :due nil))
         (text (techo-store-image-text value)))
    (should-not (multibyte-string-p text))
    (should (equal text
                   (let ((print-length 1) (print-level 1) (print-escape-newlines nil)
                         (print-escape-nonascii t) (print-quoted nil))
                     (techo-store-image-text
                      (list :title (propertize "Café" 'face 'bold) :body (concat "* a\n" "日本\n")
                            :tags (vector (propertize "x" 'a 1) "y")
                            :links (list (cons 'related (propertize "n" 'b 2))) :due nil)))))
    (should-not (equal text (techo-store-image-text (plist-put (copy-sequence value) :due "x"))))
    (should-not (equal text (let ((techo-store-image-version (1+ techo-store-image-version)))
                              (techo-store-image-text value))))))

(ert-deftest techo-store-test-an-images-text-is-in-one-order ()
  "The order of a plist's keys, or of an object's members, changes no byte.
The projection may build either in another order one day.  A list's
order is its value's, and kinds that print alike are not alike."
  (should (equal (techo-store-image-text
                  '(:title "T" :props ((status . "TODO") (at . (:b 1 :a :null))) :tags ["x" "y"]))
                 (techo-store-image-text
                  '(:tags ["x" "y"] :props ((at . (:a :null :b 1)) (status . "TODO")) :title "T"))))
  (let ((texts (mapcar #'techo-store-image-text
                       '((:tags ["x" "y"]) (:tags ["y" "x"]) (:tags ("x" "y")) (:tags ["xy"])
                         (:tags ["x" ["y"]]) (:tags "x") (:tags x) (:tags nil) (:tags :null)
                         (:tags 1) (:tags "1") (:tags 1.0) (:tags ("x" . "y")) (:x "tags")
                         (:title "a" :body "b") (:title "ab" :body "")))))
    (should (equal (length (delete-dups (copy-sequence texts))) (length texts)))))

(ert-deftest techo-store-test-an-image-of-an-unknown-type-is-refused ()
  "A value with a type whose bytes are not fixed is refused, never printed.
A hash table prints in the order it was filled, its strings' properties
with it: the same version would be two images."
  (dolist (value (list (make-hash-table) (current-buffer) (make-bool-vector 3 t)
                       (let ((loop (list 1))) (setcdr loop loop))))
    (should (equal (car (techo-store-test-error
                         (lambda () (techo-store-image-text (list :props (vector value))))))
                   'techo-store-unprintable))))

(ert-deftest techo-store-test-no-id-is-left-out-and-none-empties-what-is-owed ()
  "Leaving out no ID, or an empty one, is an error, and keeps nothing.
One row without an ID would make every node look left out, and the
first download empty.  The new tables refuse such a row, and the query
bears one in `records', which does not."
  (techo-store-test-open store nil
    (dolist (id '("a" "b"))
      (techo-store-head-put store id '(:kind "note" :title "T" :state "active" :revision 1)))
    (dolist (id '(nil "" 7))
      (should-not (eq (car (techo-store-test-error (lambda () (techo-store-leave-out store id))))
                      'ok))
      (should (equal (techo-store-owed-ids store) '("a" "b"))))
    (dolist (sql '("INSERT INTO left_out (id) VALUES (NULL)"
                   "INSERT INTO files (file, status, hash) VALUES (NULL, '1', 'h')"
                   "INSERT INTO images (id, hash, revision) VALUES (NULL, 'h', 1)"))
      (should-not (eq (car (techo-store-test-error (lambda () (techo-store--exec store sql))))
                      'ok)))
    (techo-store--exec store "INSERT INTO records (id, record) VALUES (NULL, '1')")
    (should (equal (techo-store-owed-ids store) '("a" "b")))))

(ert-deftest techo-store-test-an-upgraded-store-is-made-as-a-new-one ()
  "A store upgraded from schema 2 has a new store's tables and indexes, to the letter."
  (techo-store-test-in-dir
    (let ((made (lambda (file)
                  (techo-store-close (techo-store-open file))
                  (let ((db (sqlite-open file)))
                    (prog1 (sqlite-select db "SELECT type, name, sql FROM sqlite_master \
ORDER BY type, name")
                      (sqlite-close db))))))
      (should (equal (funcall made (techo-store-test-schema-2 dir))
                     (funcall made (expand-file-name "new.sqlite" dir)))))))

(ert-deftest techo-store-test-the-nodes-owed-are-those-with-a-live-head-and-no-record ()
  "A node is owed when the feed showed it alive and no record holds it.
In any state, trashed too.  Not one the feed showed deleted, nor one of
which only the links were read.  A record put ends it, one dropped
brings it back."
  (techo-store-test-open store nil
    (should-not (techo-store-owed-ids store))
    (dolist (head '(("c" . "trashed") ("a" . "active") ("b" . "archived") ("d" . "active")))
      (techo-store-head-put store (car head) (list :kind "note" :title "T" :state (cdr head)
                                                   :revision 1)))
    (techo-store-edges-read store "links-only" '(("related" . "a")) 5)
    (techo-store-purge store "d")
    (should (equal (techo-store-owed-ids store) '("a" "b" "c")))
    (techo-store-put-record store "a" '(:n 1))
    (should (equal (techo-store-owed-ids store) '("b" "c")))
    (techo-store-drop-record store "a")
    (should (equal (techo-store-owed-ids store) '("a" "b" "c")))))

(ert-deftest techo-store-test-a-node-left-out-on-purpose-is-never-owed ()
  "A node the person forgot is not owed, so it is not written again (P8).
Not when its head comes again after the server's copy began anew, nor
when a record of it was put and dropped; only taking it back ends it.
Leaving out twice, or taking back what was not left out, is nothing."
  (techo-store-test-open store nil
    (let ((head (lambda (id) (techo-store-head-put
                              store id '(:kind "note" :title "T" :state "active" :revision 1)))))
      (mapc head '("a" "b"))
      (techo-store-leave-out store "a")
      (techo-store-leave-out store "a")
      (techo-store-take-back store "b")
      (should (equal (list (techo-store-owed-ids store) (techo-store-left-out-p store "a")
                           (techo-store-left-out-p store "b"))
                     '(("b") t nil)))
      (techo-store-clear-edges store)
      (techo-store-put-record store "a" '(:n 1))
      (techo-store-drop-record store "a")
      (mapc head '("a" "b"))
      (should (equal (techo-store-owed-ids store) '("b")))
      (techo-store-take-back store "a")
      (should (equal (list (techo-store-owed-ids store) (techo-store-left-out-p store "a"))
                     '(("a" "b") nil))))))

(ert-deftest techo-store-test-a-head-carries-tags-and-a-parent ()
  "A head's other members are kept as given: no schema change is needed for them.
One put again at the same revision is replaced, so a replay adds them to
a head kept without."
  (techo-store-test-open store nil
    (let ((head '(:kind "task" :title "T" :state "active" :revision 4)))
      (techo-store-head-put store "a" head)
      (techo-store-head-put store "a" (append head '(:tags ["home" "日本"] :parent "p")))
      (should (equal (techo-store-head store "a")
                     '(:id "a" :kind "task" :title "T" :state "active" :revision 4
                           :tags ["home" "日本"] :parent "p"))))))

(provide 'techo-store-test)

;;; techo-store-test.el ends here
