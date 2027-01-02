;;; techo-scan-test.el --- Tests for techo-scan.el -*- lexical-binding: t; -*-

;;; Commentary:

;; What a tree of Org files already holds, and a new file's name
;; (`techo-scan.el', slice M5 A2): twins of the prototype's scan specs
;; (`.plans/check-local-boundary.el', L7), and what production adds.  The
;; rules are tested on values; only the specs of "The file system" make
;; files, in a directory of their own.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-scan-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in.")
  (add-to-list 'load-path (expand-file-name ".." techo-scan-test-directory)))

(require 'techo-scan)
(require 'techo-note)
(require 'techo-outside)

(declare-function techo-sync-restore-text "techo-sync")

;; Never the table of who runs this.
(defvar org-id-locations-file)
(setq org-id-locations-file (expand-file-name "techo-no-such-directory/org-id-locations"
                                              temporary-file-directory))

;;;; Fixtures

(defun techo-scan-test-id (n)
  "Return the node ID numbered N, whose last 8 characters are N's."
  (format "019ae000-0000-7000-8000-0000%08x" n))

(defconst techo-scan-test-a (techo-scan-test-id 10) "A node ID.")
(defconst techo-scan-test-b (techo-scan-test-id 11) "Another node ID.")
(defconst techo-scan-test-c (techo-scan-test-id 12) "A third node ID.")

(defun techo-scan-test-note (id &optional body)
  "Return the text of a Note's file with ID and BODY."
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:END:\n#+title: T\n" (or body "")))

(defun techo-scan-test-task (id &optional title)
  "Return the text of a Task's heading with ID and TITLE."
  (concat "* TODO " (or title "T") "\n:PROPERTIES:\n:ID: " id "\n:TECHO_KIND: task\n:END:\n"))

(defun techo-scan-test-bytes (text)
  "Return the bytes of a file of TEXT."
  (encode-coding-string text 'utf-8-unix t))

(defun techo-scan-test-brief (places)
  "Return PLACES as (ID WHERE KIND) each."
  (mapcar (lambda (place)
            (list (plist-get place :id) (plist-get place :where) (plist-get place :kind)))
          places))

(defun techo-scan-test-whole (files)
  "Return the result of a scan of FILES, ((NAME . BYTES) ...)."
  (let ((whole nil))
    (pcase-dolist (`(,name . ,bytes) files)
      (setq whole (techo-scan-join (techo-scan-file name bytes) whole)))
    (techo-scan-result whole)))

(defun techo-scan-test-plain (result)
  "Return RESULT with its hash tables as lists sorted by key, to compare."
  (cl-loop for (key value) on result by #'cddr
           append (list key (if (hash-table-p value)
                                (sort (cl-loop for id being the hash-keys of value using (hash-values v)
                                               collect (cons id v))
                                      (lambda (a b) (string< (car a) (car b))))
                              value))))

(defun techo-scan-test-verdict (result id)
  "Return RESULT's verdict on ID, each place as its file's name."
  (let ((verdict (techo-scan-verdict result id)))
    (cons (car verdict)
          (mapcar (lambda (each) (if (stringp each) each (plist-get each :file))) (cdr verdict)))))

(defun techo-scan-test-shuffled (list)
  "Return the elements of LIST in a random order."
  (mapcar #'cdr (sort (mapcar (lambda (each) (cons (random 1000000) each)) list)
                      (lambda (a b) (< (car a) (car b))))))

;;;; The listing

(defun techo-scan-test-listing (tree &optional enrolled)
  "Return the listing of TREE, ((DIRECTORY ENTRY ...) ...), ENROLLED as given.
An entry is a name, a regular file's, its identity the name's own; or
as `techo-scan-read-directory' makes one.  A DIRECTORY TREE lacks cannot
be read.  The files without their identities."
  (let ((listing (techo-scan-listing
                  (lambda (directory)
                    (mapcar (lambda (entry)
                              (if (stringp entry)
                                  (list entry 'file (concat directory entry) nil)
                                entry))
                            (cdr (or (assoc directory tree)
                                     (signal 'file-missing (list directory))))))
                  enrolled)))
    (list (mapcar #'car (plist-get listing :files)) (plist-get listing :skipped)
          (plist-get listing :unlisted))))

(ert-deftest techo-scan-test-a-listing-keeps-why-it-skipped-each-name ()
  "Org, archive and trash files are read; every other name is kept with why.
The twin of `techo-lb-scan-skips-lock-backup-and-conflict-files'.  A
conflict copy is never dropped silently: it may hold the only edit."
  (should (equal (techo-scan-test-listing
                  '(("" "note.org" ".#note.org" "#note.org#" "note.org~" ".techo-write-a"
                     "note.org_archive" "note.org_trash" "notes.txt" "notes.md" "notes.txt_trash"
                     "note (Case Conflict).org" "note (Case Conflict).org_trash"
                     "a.sync-conflict-20261129-101500-ABCDEFG.org")))
                 '(("note.org" "note.org_archive" "note.org_trash")
                   (("#note.org#" . auto-save) (".#note.org" . lock) (".techo-write-a" . dot)
                    ("a.sync-conflict-20261129-101500-ABCDEFG.org" . syncthing)
                    ("note (Case Conflict).org" . dropbox) ("note (Case Conflict).org_trash" . dropbox)
                    ("note.org~" . backup) ("notes.md" . not-org) ("notes.txt" . not-org)
                    ("notes.txt_trash" . not-org))
                   nil))))

(ert-deftest techo-scan-test-an-enrolled-file-is-never-skipped-by-its-name ()
  "A file Techo syncs already is read whatever its name, and no other is."
  (should (equal (techo-scan-test-listing
                  '(("" ("sub" directory 1 nil)) ("sub/" "a (Case Conflict).org" "b (Case Conflict).org"))
                  '("sub/a (Case Conflict).org"))
                 '(("sub/a (Case Conflict).org") (("sub/b (Case Conflict).org" . dropbox)) nil))))

(ert-deftest techo-scan-test-a-listing-enters-folders ()
  "Folders are entered; a dot directory is not.
The twin of `techo-lb-scan-reads-each-file-once', its directories."
  (should (equal (techo-scan-test-listing
                  '(("" "b.org" ("sub" directory 1 nil) (".stversions" directory 2 nil)
                     ("x.org" directory 4 nil))
                    ("sub/" "a.org" ("deep" directory 5 nil)) ("sub/deep/" "c.org") ("x.org/" "d.org")
                    (".stversions/" "old.org")))
                 '(("b.org" "sub/a.org" "sub/deep/c.org" "x.org/d.org")
                   ((".stversions/" . dot)) nil))))

(ert-deftest techo-scan-test-a-file-by-two-names-is-read-once ()
  "Under its own name before a link's, then the first; the other is kept.
Else a Note would be a double of itself."
  (should (equal (techo-scan-test-listing
                  '(("" ("alias.org" file 1 t) ("note.org" file 1 nil)
                     ("hard2.org" file 2 nil) ("hard1.org" file 2 nil) ("outside.org" file 3 t))))
                 '(("hard1.org" "note.org" "outside.org")
                   (("alias.org" . same-file) ("hard2.org" . same-file)) nil))))

(ert-deftest techo-scan-test-what-is-no-regular-file-is-not-read ()
  "A pipe would stop Emacs; a link that names nothing has no text."
  (should (equal (techo-scan-test-listing '(("" ("pipe.org" other 1 nil) ("gone.org" nil nil t))))
                 '(nil (("gone.org" . dangling) ("pipe.org" . special)) nil))))

(ert-deftest techo-scan-test-a-tree-that-holds-itself-ends ()
  "A directory met again is not entered; without identities, the depth ends it."
  (should (equal (techo-scan-test-listing
                  '(("" ("a" directory 1 nil)) ("a/" "n.org" ("b" directory 1 nil)) ("a/b/" "n.org")))
                 '(("a/n.org") (("a/b/" . same-file)) nil)))
  (let* ((calls 0)
         (listing (techo-scan-listing (lambda (_)
                                        (when (> (setq calls (1+ calls)) 100)
                                          (ert-fail "the scan goes on for ever"))
                                        (list (list "a" 'directory calls nil))))))
    (should (equal (mapcar #'cdr (plist-get listing :unlisted)) '(too-deep)))
    ;; The tree, and each directory down to the deepest.
    (should (equal calls (1+ techo-scan-deepest)))))

(ert-deftest techo-scan-test-a-directory-not-read-holds-everything ()
  "What is in it is not known, so no node is free; the rest is still listed."
  (should (equal (techo-scan-test-listing '(("" "a.org" ("shut" directory 1 nil))))
                 '(("a.org") nil (("shut/" . file-missing)))))
  (let ((piece (techo-scan-listing-piece '(:files (("a.org" . 1)) :skipped (("x" . not-org))
                                                  :unlisted (("shut/" . file-missing))))))
    (should (equal (plist-get piece :unread) '(("shut/" file-missing . all))))
    (should (equal (plist-get piece :skipped) '(("x" . not-org))))
    (should (equal (techo-scan-test-verdict (techo-scan-result piece) techo-scan-test-a)
                   '(unread "shut/")))))

(ert-deftest techo-scan-test-a-linked-folder-is-entered-like-a-folder ()
  "What is in it is here; its own name, and its files', come before a link's.
One that leads back into the tree adds nothing, and the depth ends it."
  (should (equal (techo-scan-test-listing
                  '(("" ("." directory 0 nil) ("a" directory 1 t) ("work" directory 2 t) ("z" directory 1 nil)
                     ("up" directory 0 t) ("zz.org" file 9 nil))
                    ("z/" "n.org" ("deep" directory 3 nil)) ("z/deep/" "d.org")
                    ("work/" "w.org" ("in" directory 4 nil) ("again.org" file 9 nil)) ("work/in/" "i.org")))
                 '(("work/in/i.org" "work/w.org" "z/deep/d.org" "z/n.org" "zz.org")
                   (("a/" . same-file) ("up/" . same-file) ("work/again.org" . same-file)) nil)))
  (let* ((calls 0)
         (listing (techo-scan-listing (lambda (_)
                                        (when (> (setq calls (1+ calls)) 100)
                                          (ert-fail "the scan goes on for ever"))
                                        (list (list "a" 'directory calls t))))))
    (should (equal (mapcar #'cdr (plist-get listing :unlisted)) '(too-deep)))))

(ert-deftest techo-scan-test-a-link-not-looked-behind-holds-everything ()
  "Whatever its name, for it may be a folder; `dangling' is known to name nothing.
A lock of Emacs's is a link too, and says nothing of a node."
  (should (equal (techo-scan-test-listing
                  '(("" ("n.org" unknown nil t) ("work" unknown nil t) (".#n.org" unknown nil t)
                     ("usb" nil nil t) ("gone.org" nil nil t) (".#m.org" nil nil t))))
                 '(nil ((".#m.org" . lock) (".#n.org" . lock) ("gone.org" . dangling) ("usb" . dangling))
                       (("n.org" . not-seen) ("work" . not-seen)))))
  (let ((result (techo-scan-result
                 (techo-scan-listing-piece '(:skipped (("usb" . dangling) ("a.txt" . not-org)
                                                       ("gone.org" . dangling)))))))
    ;; The person is told of these before a download; they hold nothing.
    (should (equal (plist-get result :dangling) '("gone.org" "usb")))
    (should-not (techo-scan-verdict result techo-scan-test-a))))

(ert-deftest techo-scan-test-a-folder-with-a-marker-is-another-tree-s ()
  "Linked or not, it is not entered, so no file of it is a node's place here.
It is named, and holds nothing back.  The tree's own marker is no such case."
  (let* ((listing (techo-scan-listing
                   (lambda (directory)
                     (cdr (assoc directory
                                 '(("" (".techo-account" file 1 nil) ("n.org" file 2 nil)
                                    ("sub" directory 3 nil) ("link" directory 4 t) ("mine" directory 5 nil))
                                   ("sub/" ("a.org" file 6 nil) ("b.txt" file 7 nil) ("in" directory 8 nil)
                                    ("gone" unknown nil t) (".techo-account" file 9 nil))
                                   ("link/" (".techo-account" file 10 nil) ("c.org" file 11 nil))
                                   ("mine/" ("d.org" file 12 nil))))))))
         (result (techo-scan-result (techo-scan-listing-piece listing))))
    (should (equal (mapcar #'car (plist-get listing :files)) '("mine/d.org" "n.org")))
    (should (equal (plist-get listing :skipped) '((".techo-account" . dot))))
    (should (equal (plist-get result :other-trees) '("link/" "sub/")))
    (should-not (techo-scan-verdict result techo-scan-test-a))))

;;;; The files the listing skipped

(defun techo-scan-test-skipped (files &optional tree)
  "Return the result of a scan whose listing skipped FILES, ((NAME . BYTES) ...).
TREE is ((NAME . BYTES) ...), the files it read."
  (let ((whole (techo-scan-listing-piece
                (techo-scan-listing
                 (lambda (_) (cl-loop for (name . bytes) in (append files tree)
                                      collect (list name 'file name nil (length bytes))))))))
    (pcase-dolist (`(,name . ,bytes) files)
      (setq whole (techo-scan-join (techo-scan-skipped-file name bytes) whole)))
    (pcase-dolist (`(,name . ,bytes) tree)
      (setq whole (techo-scan-join (techo-scan-file name bytes) whole)))
    (techo-scan-result whole)))

(ert-deftest techo-scan-test-an-id-in-a-skipped-file-is-not-free ()
  "Found in another extension, .ORG, a conflict copy or a backup: held by its name.
A node with a place of its own is not: every saved Note has a backup."
  (let ((note (techo-scan-test-note techo-scan-test-a)))
    (dolist (name '("n.ORG" "n.txt" "n.md" "n.org~" "n.org.~2~" "n (Case Conflict).org"))
      (ert-info (name)
        (let ((result (techo-scan-test-skipped (list (cons name note)))))
          (should (equal (techo-scan-test-verdict result techo-scan-test-a) (list 'skipped name)))
          (should-not (techo-scan-verdict result techo-scan-test-b)))
        (should (equal (techo-scan-test-verdict
                        (techo-scan-test-skipped (list (cons name note)) (list (cons "own.org" note)))
                        techo-scan-test-a)
                       '(place "own.org")))))
    ;; A picture, or UTF-16 under another name, holds only what is found in it.
    (should-not (techo-scan-verdict (techo-scan-test-skipped '(("a.png" . "\0\0"))) techo-scan-test-a))))

(ert-deftest techo-scan-test-a-skipped-file-not-searched-is-named ()
  "One too large, or that could not be read, is named, never passed silently.
Till each other one is searched, no node is free."
  (let* ((listing (techo-scan-listing
                   (lambda (_) `(("big.txt" file 1 nil ,(1+ techo-scan-search-most))
                                 ("most.txt" file 2 nil ,techo-scan-search-most)
                                 ("shut.txt" file 3 nil 5) ("#a.org#" file 4 nil 5) (".x" file 5 nil 5)
                                 ("pipe" other 6 nil 0) ("most-link.txt" file 2 t 5) ("n.org" file 7 nil 5)
                                 ("n-link.txt" file 7 t 5)))))
         (piece (techo-scan-listing-piece listing))
         (join (lambda (name bytes) (setq piece (techo-scan-join (techo-scan-skipped-file name bytes) piece))))
         (verdict (lambda () (techo-scan-verdict (techo-scan-result piece) techo-scan-test-a))))
    (should (equal (plist-get listing :search) '("most.txt" "shut.txt")))
    (should (equal (funcall verdict) '(pending "most.txt" "shut.txt")))
    (funcall join "most.txt" "x")
    (should (equal (funcall verdict) '(pending "shut.txt")))
    (funcall join "shut.txt" nil)
    (should-not (funcall verdict))
    (should (equal (plist-get (techo-scan-result piece) :unsearched)
                   '(("big.txt" . too-large) ("shut.txt" . unreadable))))))

;;;; The IDs in a file

(ert-deftest techo-scan-test-ids-are-read-as-production-reads-them ()
  "A file's own drawer and each heading's, managed or not, with offsets."
  (let* ((head "#+title: Tasks\n")
         (one (techo-scan-test-task techo-scan-test-a)) (two (techo-scan-test-task techo-scan-test-b))
         (places (techo-scan-places "t.org" (concat head one two))))
    (should (equal (techo-scan-test-brief places)
                   `((,techo-scan-test-a heading "task") (,techo-scan-test-b heading "task"))))
    (should (equal (mapcar (lambda (place) (plist-get place :at)) places)
                   (list (length head) (+ (length head) (length one))))))
  (should (equal (techo-scan-places "n.org" (techo-scan-test-note techo-scan-test-a "[[id:x]]\n"))
                 `((:id ,techo-scan-test-a :file "n.org" :where file :at 0 :kind "note"
                        :org-id ,techo-scan-test-a))))
  ;; A pair: the node is TECHO_ID's, whatever the `ID' beside it is.
  (should (equal (techo-scan-test-brief
                  (techo-scan-places "p.org" (concat ":PROPERTIES:\n:ID: " techo-scan-test-b "\n:TECHO_ID: "
                                                     techo-scan-test-a "\n:TECHO_KIND: note\n:END:\n")))
                 `((,techo-scan-test-a file "note"))))
  ;; Not managed: one Techo forgot, and an ordinary Org ID.
  (should (equal (techo-scan-test-brief
                  (techo-scan-places "o.org" (concat "* A\n:PROPERTIES:\n:ID: " (upcase techo-scan-test-a)
                                                     "\n:END:\n* B\n:PROPERTIES:\n:ID: my-id\n:END:\n")))
                 `((,techo-scan-test-a heading nil)))))

(ert-deftest techo-scan-test-an-id-no-drawer-read-has-is-not-free ()
  "An ID line outside the drawers production reads still holds its node.
Else the node would be downloaded beside the text that is its own."
  (dolist (text (list (concat "#+title: T\n" (techo-scan-test-note techo-scan-test-a))
                      (concat "\n" (techo-scan-test-note techo-scan-test-a))
                      ;; A line twice: the contract refuses the drawer.
                      (concat ":PROPERTIES:\n:TECHO_ID: " techo-scan-test-a "\n:TECHO_KIND: note\n"
                              ":TECHO_KIND: note\n:END:\n")))
    (ert-info (text)
      (should (equal (techo-scan-test-brief (techo-scan-places "n.org" text))
                     `((,techo-scan-test-a line nil))))))
  ;; A mention is no ID line.
  (should-not (techo-scan-places "n.org" (concat "[[id:" techo-scan-test-a "]] :ID: "
                                                 techo-scan-test-a "\n"))))

(ert-deftest techo-scan-test-a-managed-node-with-no-node-id-is-kept ()
  "Its TECHO_ID line is lost: it is listed with no ID, not left out."
  (should (equal (mapcar (lambda (place) (list (plist-get place :id) (plist-get place :org-id)))
                         (techo-scan-places "t.org" (techo-scan-test-task "my-own-id")))
                 '((nil "my-own-id")))))

(ert-deftest techo-scan-test-an-id-line-that-says-more-still-holds ()
  "A line that begins as an ID property holds each node ID in it.
Production reads none of them, and the node would be downloaded."
  (let ((a techo-scan-test-a))
    (dolist (line (list (concat ":ID: " a "\u00a0") (concat ":ID: " a " x") (concat ":ID:" a)
                        (concat ":TECHO_ID: \u200b" a) (concat "\u200b:ID: " a) (concat ":id: [[id:" a "]]")
                        (concat ":ID+: " a)))
      (dolist (text (list (concat ":PROPERTIES:\n" line "\n:TECHO_KIND: note\n:END:\n")
                          (concat ":PROPERTIES:\n" line "\n:END:\n")
                          (concat "* H\n:PROPERTIES:\n" line "\n:TECHO_KIND: task\n:END:\n")
                          ;; Bare carriage returns, in a file that has a newline too.
                          (concat "x\n:PROPERTIES:\r" line "\r:END:\r\n")))
        (ert-info ((string-replace "\r" "^M" text))
          (should (equal (techo-scan-test-verdict
                          (techo-scan-test-whole (list (cons "n.org" (techo-scan-test-bytes text)))) a)
                         '(line "n.org"))))))
    (should-not (techo-scan-places "n.org" (concat "x :ID: " a "\n:OTHER_ID: " a "\n:ID: y\n" a "\n")))))

(ert-deftest techo-scan-test-one-drawer-that-names-a-node-twice-is-one-place ()
  "`ID' and TECHO_ID the same: one node in one place.  A line more is a second."
  (let* ((a techo-scan-test-a)
         (drawer (concat ":PROPERTIES:\n:ID: " a "\n:TECHO_ID: " a "\n:TECHO_KIND: task\n:END:\n")))
    (should (equal (techo-scan-test-brief (techo-scan-places "n.org" drawer)) `((,a file "task"))))
    (should (equal (techo-scan-test-brief (techo-scan-places "n.org" (concat "* H\n" drawer)))
                   `((,a heading "task"))))
    (should (equal (techo-scan-test-brief
                    (techo-scan-places "n.org" (concat "* H\n" drawer "\n:TECHO_ID: " a "\n")))
                   `((,a heading "task") (,a line nil))))))

(ert-deftest techo-scan-test-id-lines-are-never-fewer-than-production-counts ()
  "Each line `techo-note-id-count' finds is counted, on random texts.
It is one pass for every ID, where that one looks for an ID it is given."
  (random "techo-scan-id-lines")
  (let ((ids (list techo-scan-test-a techo-scan-test-b)) (most 0))
    (dotimes (_ 300)
      (let* ((text (mapconcat
                    (lambda (_)
                      (format (seq-random-elt '(":ID: %s\n" ":TECHO_ID:\t%s  \n" "  :techo_id: %s\r\n" ":ID:%s\n"
                                                ":ID: %s x\n" "x :ID: %s\n" ":OTHER_ID: %s\n" ":ID+: %s\n" ":ID: %s"))
                              (let ((id (seq-random-elt ids)))
                                (if (zerop (random 3)) (upcase id) id))))
                    (number-sequence 1 (random 8)) ""))
             (counts (techo-scan--line-counts text)))
        (dolist (id ids)
          (setq most (max most (gethash id counts 0)))
          (ert-info (text)
            (should (>= (gethash id counts 0) (techo-note-id-count text id)))))))
    ;; The texts had some to count.
    (should (> most 2))))

;;;; A file that cannot be read as text

(ert-deftest techo-scan-test-raw-ids-are-found-in-any-bytes ()
  "Each ID once, sorted, in lower case, beside bytes that are no text.
Two that share digits are both found."
  (should (equal (techo-scan-raw-ids
                  (concat (unibyte-string #xe2 #xff) techo-scan-test-b (unibyte-string #xe9) "\r\n[[id:"
                          (upcase techo-scan-test-a) "]] " techo-scan-test-b))
                 (list techo-scan-test-a techo-scan-test-b)))
  ;; No node ID: another version, one digit short.
  (should-not (techo-scan-raw-ids (concat "019ae000-0000-4000-8000-00000000000a "
                                          (substring techo-scan-test-a 0 -1))))
  (should-not (techo-scan-raw-ids ""))
  ;; The second ID's first 8 digits are the first one's last.
  (should (equal (techo-scan-raw-ids "019ae000-0000-7000-8000-0000019ae001-0000-7000-8000-00000000000a")
                 '("019ae000-0000-7000-8000-0000019ae001" "019ae001-0000-7000-8000-00000000000a"))))

(ert-deftest techo-scan-test-an-id-in-a-file-not-read-waits ()
  "Only the nodes whose ID is in its bytes wait; the others are free.
A Latin-1 file, one with git's conflict markers, one with CR LF ends."
  (pcase-dolist (`(,why . ,bytes)
                 (list (cons 'not-utf-8 (concat (techo-scan-test-note techo-scan-test-a)
                                                (unibyte-string #xe9) "\n"))
                       (cons 'conflict-markers
                             (techo-scan-test-note techo-scan-test-a
                                                   "<<<<<<< HEAD\na\n=======\nb\n>>>>>>> x\n"))
                       (cons 'crlf (string-replace "\n" "\r\n" (techo-scan-test-note techo-scan-test-a)))))
    (ert-info ((symbol-name why))
      (should (equal (techo-scan-file "x.org" bytes)
                     `(:places nil :unread (("x.org" ,why ,techo-scan-test-a)) :skipped nil)))
      (let ((result (techo-scan-test-whole
                     (list (cons "x.org" bytes)
                           (cons "b.org" (techo-scan-test-bytes (techo-scan-test-note techo-scan-test-b)))))))
        (should (equal (mapcar (lambda (id) (techo-scan-test-verdict result id))
                               (list techo-scan-test-a techo-scan-test-b techo-scan-test-c))
                       '((unread "x.org") (place "b.org") (nil))))))))

(ert-deftest techo-scan-test-a-nul-byte-holds-everything ()
  "UTF-16 hides its IDs: every node waits, one in a file of its own too.
So does a file that could not be read at all.  Each by name."
  (should (equal (techo-scan-file "u.org" (encode-coding-string (techo-scan-test-note techo-scan-test-a)
                                                                'utf-16le-unix t))
                 '(:places nil :unread (("u.org" nul . all)) :skipped nil)))
  (should (equal (techo-scan-file "shut.org" nil)
                 '(:places nil :unread (("shut.org" unreadable . all)) :skipped nil)))
  (let ((result (techo-scan-test-whole
                 (list (cons "b.org" (techo-scan-test-bytes (techo-scan-test-note techo-scan-test-b)))
                       (cons "u.org" "a\0b")))))
    (should (equal (mapcar (lambda (id) (techo-scan-test-verdict result id))
                           (list techo-scan-test-b techo-scan-test-c))
                   '((unread "u.org") (unread "u.org"))))))

;;;; The whole scan

(ert-deftest techo-scan-test-an-id-found-twice-is-held-and-named ()
  "In two files, or twice in one: every place is named, and none is chosen.
The twin of `techo-lb-an-id-twice-in-one-file-is-a-conflict' and of
`techo-lb-scan-blocks-an-id-in-two-files'.  A local trash counts."
  (let* ((note (techo-scan-test-bytes (techo-scan-test-note techo-scan-test-a)))
         (result (techo-scan-test-whole
                  (list (cons "b.org" note) (cons "a.org" note)
                        (cons "t.org" (concat (techo-scan-test-task techo-scan-test-b "One")
                                              (techo-scan-test-task techo-scan-test-b "Two")))
                        (cons "c.org" (techo-scan-test-note techo-scan-test-c))
                        (cons "c.org_trash" (techo-scan-test-note techo-scan-test-c))))))
    (should (equal (mapcar (lambda (id) (techo-scan-test-verdict result id))
                           (list techo-scan-test-a techo-scan-test-b techo-scan-test-c))
                   '((twice "a.org" "b.org") (twice "t.org" "t.org") (twice "c.org" "c.org_trash"))))
    (should (equal (mapcar #'car (plist-get result :twice))
                   (list techo-scan-test-a techo-scan-test-b techo-scan-test-c))))
  ;; A second drawer production does not read is a second place.
  (let ((result (techo-scan-test-whole
                 (list (cons "n.org" (techo-scan-test-note
                                      techo-scan-test-a (concat ":PROPERTIES:\n:ID: " techo-scan-test-a
                                                                "\n:END:\n")))))))
    (should (equal (mapcar (lambda (place) (plist-get place :where))
                           (cdr (techo-scan-verdict result techo-scan-test-a)))
                   '(file line)))))

(ert-deftest techo-scan-test-a-verdict-is-free-only-for-an-id-nowhere ()
  "An ID line no drawer read has holds its node; case does not hide one."
  (let ((result (techo-scan-test-whole
                 (list (cons "a.org" (techo-scan-test-note techo-scan-test-a))
                       (cons "b.org" (concat "\n" (techo-scan-test-note techo-scan-test-b)))))))
    (should (equal (techo-scan-test-verdict result techo-scan-test-b) '(line "b.org")))
    (should (equal (techo-scan-test-verdict result (upcase techo-scan-test-a)) '(place "a.org")))
    (should-not (techo-scan-verdict result techo-scan-test-c))))

(defun techo-scan-test-random-piece (n)
  "Return the random piece of a file numbered N, over a few IDs."
  (let ((file (format "f%02d.org" n)) (id (lambda () (techo-scan-test-id (random 6)))))
    (pcase (random 7)
      (5 (list :search (list file)))
      (6 (if (zerop (random 3)) (techo-scan-skipped-file file nil)
           (techo-scan-skipped-file file (concat (funcall id) " " (funcall id)))))
      (0 (list :places nil :unread nil :skipped (list (cons file 'backup))))
      (1 (list :places nil :unread (list (cons file (cons 'not-utf-8 (list (funcall id))))) :skipped nil))
      (2 (if (zerop (random 4)) (techo-scan-file file nil) nil))
      (_ (techo-scan-file file (mapconcat (lambda (_) (techo-scan-test-task (funcall id)))
                                          (number-sequence 1 (random 4)) ""))))))

(ert-deftest techo-scan-test-pieces-join-in-any-order ()
  "Joining is associative, nil changes nothing, and the order does not show.
Over random pieces, cut and ordered at random."
  (should (equal (techo-scan-join '(:places (p) :unread (u) :skipped (s) :search (a) :searched (b) :unsearched (c)
                                            :other-trees (g))
                                  '(:places (q) :unread (v) :skipped (x) :search (d) :searched (e) :unsearched (f)
                                            :other-trees (h)))
                 '(:places (p q) :unread (u v) :skipped (s x) :search (a d) :searched (b e) :unsearched (c f)
                           :other-trees (g h))))
  (random "techo-scan-join")
  (dotimes (_ 200)
    (let* ((pieces (mapcar #'techo-scan-test-random-piece (number-sequence 1 (1+ (random 8)))))
           (copy (copy-tree pieces))
           (fold (lambda (pieces) (seq-reduce #'techo-scan-join pieces nil)))
           (cut (random (1+ (length pieces))))
           (whole (funcall fold pieces)))
      (should (equal (techo-scan-join (funcall fold (seq-take pieces cut))
                                      (funcall fold (seq-drop pieces cut)))
                     whole))
      (should (equal (techo-scan-test-plain (techo-scan-result (techo-scan-join whole nil)))
                     (techo-scan-test-plain (techo-scan-result whole))))
      (should (equal (techo-scan-test-plain
                      (techo-scan-result (funcall fold (techo-scan-test-shuffled pieces))))
                     (techo-scan-test-plain (techo-scan-result whole))))
      ;; Nothing given was changed.
      (should (equal pieces copy)))))

(ert-deftest techo-scan-test-the-result-is-sorted-and-says-each-place-once ()
  "Every member by value; a file's piece joined twice is no double."
  (let* ((place (lambda (id file at where)
                  (list :id id :file file :where where :at at :kind "task" :org-id id)))
         (a1 (funcall place "a" "1.org" 5 'heading)) (a2 (funcall place "a" "1.org" 40 'heading))
         (a3 (funcall place "a" "1.org" nil 'line)) (a4 (funcall place "a" "2.org" 0 'file))
         (b (funcall place "b" "1.org" 9 'heading)) (none (funcall place nil "3.org" 0 'file)))
    (should (equal (techo-scan-test-plain
                    (techo-scan-result
                     (list :places (list a4 none a3 a2 b a1 b)
                           :unread '(("y.org" nul . all) ("x.org" crlf "a" "c") ("w.org" bom "c")
                                     ("d/" file-missing . all))
                           :skipped '(("q~" . backup) ("l" . dangling) ("p" . not-org))
                           :search '("q~" "p" "o") :searched '(("q~" "b" "c") ("q~" "b" "c") ("p" "c"))
                           :unsearched '(("z" . too-large) ("y" . unreadable)) :other-trees '("v/" "t/"))))
                   (list :places (list (list "a" a1 a2 a3 a4) (list "b" b))
                         :twice (list (list "a" a1 a2 a3 a4))
                         :nameless (list none)
                         :raw '(("a" "x.org") ("c" "w.org" "x.org"))
                         :all '("d/" "y.org")
                         :unread '(("d/" file-missing . all) ("w.org" bom "c") ("x.org" crlf "a" "c")
                                   ("y.org" nul . all))
                         :skipped '(("l" . dangling) ("p" . not-org) ("q~" . backup))
                         :dangling '("l") :found '(("b" "q~") ("c" "p" "q~")) :pending '("o")
                         :unsearched '(("y" . unreadable) ("z" . too-large)) :other-trees '("t/" "v/"))))))

;;;; A new file's name

(defun techo-scan-test-facts (&rest more)
  "Return facts for a name in /t/, with MORE: `:names', `:visited', `:named'."
  (techo-scan-name-facts '("/t" "/real/t/") (plist-get more :names) (plist-get more :visited)
                         (plist-get more :named)))

(defun techo-scan-test-name (title &rest more)
  "Return the name of a Note with TITLE, MORE as `techo-scan-test-facts' takes it."
  (let ((facts (apply #'techo-scan-test-facts more)))
    (techo-scan-name title "note" techo-scan-test-a
                     (lambda (name) (techo-scan-name-taken name facts)))))

(ert-deftest techo-scan-test-a-name-with-anything-at-it-is-taken ()
  "A file, a directory or a dangling link, each a name in the listing.
Without regard to case or Unicode form: one file to macOS."
  (dolist (there '("Plan é.org" "plan É.ORG" "Plan e\u0301.org"))
    (should (eq (techo-scan-name-taken "Plan é.org" (techo-scan-test-facts :names (list there)))
                'there)))
  (should-not (techo-scan-name-taken "Plan é.org"
                                     (techo-scan-test-facts :names '("Plan.org" "Plan é.txt")))))

(ert-deftest techo-scan-test-a-name-whose-trash-or-archive-is-there-is-taken ()
  "Org would add to the person's old archive, and Techo's trash has two names."
  (should (equal (mapcar (lambda (there)
                           (techo-scan-name-taken "a.org" (techo-scan-test-facts :names (list there))))
                         '("A.org_trash" "a.ORG_archive" "a_trash"))
                 '(trash archive nil))))

(ert-deftest techo-scan-test-a-name-a-buffer-visits-is-taken ()
  "Saved or not, by either name of the directory, or its archive's name."
  (should (equal (mapcar (lambda (visited)
                           (techo-scan-name-taken "a.org" (techo-scan-test-facts :visited (list visited))))
                         '("/t/a.org" "/real/t/A.org" "/t/a.org_archive" "/t/a.org_trash"
                           "/t/sub/a.org" "/other/a.org"))
                 '(visited visited visited visited nil nil))))

(ert-deftest techo-scan-test-a-name-with-unsaved-work-beside-it-is-taken ()
  "A newer file would stop Emacs offering the auto-save file's text."
  (should (equal (mapcar (lambda (there)
                           (techo-scan-name-taken "a.org" (techo-scan-test-facts :names (list there))))
                         '("#a.org#" ".#A.org" "a.org.txt"))
                 '(auto-save lock nil))))

(ert-deftest techo-scan-test-a-name-with-a-backup-is-taken ()
  "The first save of a new file would replace it: it may be the only copy.
Plain or numbered, of the name or of what Org or Techo would make of it."
  (should (equal (mapcar (lambda (there)
                           (techo-scan-name-taken "a.org" (techo-scan-test-facts :names (list there))))
                         '("a.org~" "A.ORG~" "a.org.~1~" "a.org.~12~" "a.org_archive~" "a.org_trash.~2~"
                           "b.org~" "a.org.~x" "a~"))
                 '(backup backup backup backup backup backup nil nil nil)))
  (should (equal (techo-scan-test-name "shopping" :names '("shopping.org~")) "shopping-0000000a.org")))

(ert-deftest techo-scan-test-a-name-a-record-or-an-intent-names-is-taken ()
  "No file need be there: it may be on its way.  A name just chosen counts."
  (should (equal (mapcar (lambda (named)
                           (techo-scan-name-taken "a.org" (techo-scan-test-facts :named (list named))))
                         '("/t/A.org" "/t/a.org_trash" "/other/a.org"))
                 '(named named nil)))
  (let ((facts (techo-scan-test-facts)))
    (should-not (techo-scan-name-taken "a.org" facts))
    (techo-scan-name-claim facts "A.org")
    (should (eq (techo-scan-name-taken "a.org" facts) 'named))))

(ert-deftest techo-scan-test-a-title-gives-a-name ()
  "By table: the title as the person wrote it, made safe."
  (pcase-dolist (`(,title . ,name)
                 '(("shopping" . "shopping.org") ("Winter edition" . "Winter edition.org")
                   ("日本の旅" . "日本の旅.org") ("Cafe\u0301" . "Café.org")
                   ("a/b: c?" . "a-b- c-.org") ("  two \t\n lines  " . "two lines.org")
                   (".emacs" . "emacs.org") ("#1 thing" . "1 thing.org") ("~root" . "root.org")
                   ("../../etc/passwd" . "etc-passwd.org") ("wait..." . "wait.org") ("x~" . "x.org")
                   ("a\u202eb\ufeff" . "ab.org") ("C++ & 100%" . "C++ & 100%.org")
                   ("note.org" . "note.org.org")
                   ;; Nothing left: the kind and the ID's end.
                   ("" . "note-0000000a.org") ("///" . "note-0000000a.org") (" . " . "note-0000000a.org")
                   ;; A device's name to Windows; with a dot, the ID's end does not help.
                   ("con" . "con-0000000a.org") ("Lpt1" . "Lpt1-0000000a.org")
                   ("aux.h" . "note-0000000a.org") ("console" . "console.org")))
    (should (equal (cons title (techo-scan-test-name title)) (cons title name)))))

(ert-deftest techo-scan-test-a-skipped-name-is-never-chosen ()
  "A title the scan would take for a tool's copy gets the ID's end.
Else the Note would be written, then never seen again."
  (should (equal (mapcar #'techo-scan-test-name
                         '("Plan (Ann's conflicted copy)" "note (Case Conflict)"
                           "a_conflict-20261129-101500"))
                 '("Plan (Ann's conflicted copy)-0000000a.org" "note (Case Conflict)-0000000a.org"
                   "a_conflict-20261129-101500-0000000a.org")))
  (should (eq (techo-scan-name-unfit "note (Case Conflict).org") 'skipped)))

(ert-deftest techo-scan-test-a-name-is-unfit-by-table ()
  "The last guard by itself: it does not trust the title's cleaning."
  (should (equal (mapcar #'techo-scan-name-unfit
                         (list "a.org" "a/b.org" "a\nb.org" "a\\b.org" "a\u202eb.org" "e\u0301.org"
                               (concat "a" (string #x3fffe9) ".org") "a.txt" "a.org_archive"
                               ".a.org" "#a.org" "~a.org" " a.org" "a~.org" "a .org" "a..org" ".org"
                               "NUL.org" "com¹.x.org" "nullable.org"
                               (concat (make-string 196 ?a) ".org") (concat (make-string 197 ?a) ".org")
                               (concat (make-string 99 ?é) ".org")))
                 '(nil character character character character form character not-org not-org
                       edge edge edge edge edge edge edge edge reserved reserved nil nil long long))))

(ert-deftest techo-scan-test-a-taken-name-gets-the-id ()
  "The ID's last 8 characters, then the whole ID, then the kind; then no name."
  (let ((names '("shopping.org" "shopping-0000000a.org")) (whole (concat "-" techo-scan-test-a ".org")))
    (should (equal (techo-scan-test-name "shopping" :names '("Shopping.ORG")) "shopping-0000000a.org"))
    (should (equal (techo-scan-test-name "shopping" :names names) (concat "shopping" whole)))
    (setq names (cons (concat "shopping" whole) names))
    (should (equal (techo-scan-test-name "shopping" :names names) "note-0000000a.org"))
    (should-not (techo-scan-test-name "shopping"
                                      :names (append (list "note-0000000a.org" (concat "note" whole)) names)))))

(ert-deftest techo-scan-test-a-long-title-is-cut-between-characters ()
  "To 200 bytes at most, the ID's end whole, and no space left at the cut."
  (let* ((title (make-string 150 ?日)) (plain (techo-scan-test-name title))
         (other (techo-scan-test-name title :names (list plain))))
    (should (equal plain (concat (make-string 65 ?日) ".org")))
    (should (equal other (concat (make-string 62 ?日) "-0000000a.org"))))
  (should (equal (techo-scan-test-name (concat (make-string 195 ?a) " b"))
                 (concat (make-string 195 ?a) ".org"))))

(defconst techo-scan-test-words
  '("a" "B" "é" "e\u0301" "日本" "🦉" " " "  " "." "/" "\\" ":" "#" "~" "-" "_" "\n" "\t" "\r" "\0" "\u202e" "\ufeff"
    "con" "NUL" "lpt1" ".org" "_trash" "_archive" " (Case Conflict)" " (Ann's conflicted copy)" ".#"
    "_conflict-20261129-101500" ".sync-conflict-20261129-101500-ABCDEFG" "%s" "*" "?" "|" "\"" "<" ">")
  "What random titles are made of.")

(defun techo-scan-test-title ()
  "Return a random title, now and then a long one."
  (mapconcat (lambda (_) (seq-random-elt techo-scan-test-words))
             (number-sequence 1 (if (zerop (random 5)) 150 (random 6))) ""))

(ert-deftest techo-scan-test-random-titles-give-fit-and-free-names ()
  "Never a skipped name, never a taken one, and the same for the same title.
Each rule is asked again here, not through `techo-scan-name-unfit'."
  (random "techo-scan-names")
  (let ((facts (techo-scan-test-facts)) (used nil) (suffixed 0))
    (dotimes (n 1500)
      (let* ((title (techo-scan-test-title)) (id (techo-scan-test-id (+ n 4096)))
             (taken-p (lambda (name) (techo-scan-name-taken name facts)))
             (name (techo-scan-name title "note" id taken-p))
             (key (and name (downcase (upcase name)))))
        (ert-info ((format "%S gives %S" title name))
          (should (stringp name))
          (should (equal name (techo-scan-name title "note" id taken-p)))
          (should-not (techo-outside-skip-p name))
          (should-not (member key used))
          (should (<= (string-bytes name) 200))
          (should (equal name (ucs-normalize-NFC-string name)))
          (should-not (string-match-p "[\0-\x1f/\\<>:\"|?*\u202e\ufeff]" name))
          (should-not (string-match-p "\\`[.#~ ]\\|~\\'" name))
          (should-not (member (downcase (car (split-string name "\\."))) '("con" "nul" "lpt1")))
          (should (equal (expand-file-name name "/t/") (concat "/t/" name))))
        (when (string-search (substring id -8) name) (setq suffixed (1+ suffixed)))
        (push key used)
        (techo-scan-name-claim facts name)))
    ;; Both ways were met.
    (should (< 100 suffixed 1400))))

;;;; A node that gets no file

(ert-deftest techo-scan-test-a-node-no-file-can-hold-has-a-reason ()
  "By what the restore's own rule says of each node, not by a second rule."
  (require 'techo-sync)
  (let ((reason (lambda (title body)
                  (techo-scan-no-file-reason
                   (techo-sync-restore-text
                    techo-scan-test-a (list :id techo-scan-test-a :kind "note" :title title :body body
                                            :content-type "text/org" :tags [] :state "active"))))))
    (should (equal (list (funcall reason "T" "Plain.\n") (funcall reason "T\nU" "")
                         (funcall reason "T" "a\0b\n") (funcall reason "T" "a\n#+title: U\n")
                         (funcall reason "T" "* H\nCLOCK: [2026-11-29 Sun 10:00]\n"))
                   '(nil title nul title-line local-text)))
    (should (eq (techo-scan-no-file-reason '(:refused unrepresentable :detail :changed)) 'other))))

;;;; The file system

(defmacro techo-scan-test-in-tree (&rest body)
  "Run BODY with `dir' a new directory, its truename, removed afterwards."
  (declare (indent 0) (debug t))
  `(let ((dir (file-name-as-directory (file-truename (make-temp-file "techo-scan" t)))))
     (unwind-protect (progn ,@body)
       (delete-directory dir t))))

(defun techo-scan-test-put (file text)
  "Make FILE hold TEXT, its directory too."
  (make-directory (file-name-directory file) t)
  (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil file nil 'silent)))

(ert-deftest techo-scan-test-a-tree-on-disk-is-listed-and-read ()
  "The two readers, through the listing: links, a loop, a pipe, a file gone."
  (techo-scan-test-in-tree
    (let ((tree (concat dir "tree/")))
      (techo-scan-test-put (concat tree "note.org") (techo-scan-test-note techo-scan-test-a))
      (techo-scan-test-put (concat tree "sub/two.org") (techo-scan-test-note techo-scan-test-b))
      (techo-scan-test-put (concat dir "outside.org") "x\n")
      (make-symbolic-link (concat dir "outside.org") (concat tree "l.org"))
      (make-symbolic-link (concat tree "note.org") (concat tree "alias.org"))
      (make-symbolic-link tree (concat tree "sub/up"))
      (make-symbolic-link "loop.org" (concat tree "loop.org"))
      (make-symbolic-link "nowhere.org" (concat tree "gone.org"))
      (call-process "mkfifo" nil nil nil (concat tree "pipe.org"))
      (let ((listing (techo-scan-listing (lambda (name) (techo-scan-read-directory (techo-scan-file-name tree name))))))
        (should (equal (mapcar #'car (plist-get listing :files)) '("l.org" "note.org" "sub/two.org")))
        (should (equal (plist-get listing :skipped)
                       '(("alias.org" . same-file) ("gone.org" . dangling) ("loop.org" . dangling)
                         ("pipe.org" . special) ("sub/up/" . same-file))))
        (should-not (plist-get listing :unlisted)))
      (should (equal (techo-scan-read-bytes (concat tree "note.org"))
                     (techo-scan-test-note techo-scan-test-a)))
      (should-not (multibyte-string-p (techo-scan-read-bytes (concat tree "note.org"))))
      (should-not (techo-scan-read-bytes (concat tree "none.org")))
      (should-error (techo-scan-read-directory (concat tree "none/")) :type 'file-error))))

(ert-deftest techo-scan-test-the-facts-now-see-what-is-there ()
  "A dangling link, a buffer never saved, one through a linked directory."
  (techo-scan-test-in-tree
    (let ((tree (concat dir "tree/")) (buffers nil))
      (make-directory tree)
      (make-symbolic-link tree (concat dir "other"))
      (make-symbolic-link "nowhere" (concat tree "gone.org"))
      (unwind-protect
          (progn
            (push (find-file-noselect (concat tree "typed.org")) buffers)
            (push (find-file-noselect (concat dir "other/linked.org")) buffers)
            (dolist (directory (list tree (concat dir "other")))
              (let ((facts (techo-scan-name-facts-now directory (list (concat tree "sent.org")))))
                (should (equal (mapcar (lambda (name) (techo-scan-name-taken name facts))
                                       '("gone.org" "typed.org" "linked.org" "sent.org" "free.org"))
                               '(there visited visited named nil))))))
        (mapc #'kill-buffer buffers)))))

(defun techo-scan-test-taken-now (directory name &optional named)
  "Return why NAME in DIRECTORY is taken as things stand now, NAMED as given."
  (techo-scan-name-taken-now name (techo-scan-name-facts-now directory named)))

(ert-deftest techo-scan-test-unsaved-work-kept-elsewhere-takes-the-name ()
  "An auto-save file and a lock that Emacs was told to put in another place."
  (techo-scan-test-in-tree
    (let* ((auto-save-file-name-transforms `((".*" ,(concat dir "saves/") t)))
           (lock-file-name-transforms `((".*" ,(concat dir "locks/") t)))
           (tree (concat dir "tree/")) (file (concat tree "a.org")))
      (dolist (name '("saves" "locks" "tree")) (make-directory (concat dir name)))
      (should-not (techo-scan-test-taken-now tree "a.org"))
      (make-symbolic-link "me@host.1:1" (make-lock-file-name file))
      (should (eq (techo-scan-test-taken-now tree "a.org") 'lock))
      (delete-file (make-lock-file-name file))
      (techo-scan-test-put (with-temp-buffer (let ((buffer-file-name file)) (make-auto-save-file-name))) "x")
      (should (eq (techo-scan-test-taken-now tree "a.org") 'auto-save))
      ;; The listing's own conditions are asked by the same predicate.
      (techo-scan-test-put (concat tree "b.org") "x")
      (should (eq (techo-scan-test-taken-now tree "b.org") 'there)))))

(ert-deftest techo-scan-test-a-backup-kept-elsewhere-takes-the-name ()
  "Where `backup-directory-alist' puts it, plain or numbered; nothing is made.
In one directory for all, or in one beside the file."
  (techo-scan-test-in-tree
    (let ((tree (concat dir "tree/")))
      (make-directory tree)
      (dolist (backups (list (concat dir "backups") "old"))
        (let* ((backup-directory-alist `(("." . ,backups)))
               (where (file-name-as-directory (expand-file-name backups tree)))
               (name (lambda (file) (concat where (if (equal backups "old") file
                                                    (string-replace "/" "!" (concat tree file)))))))
          (should-not (techo-scan-test-taken-now tree "a.org"))
          (should-not (file-exists-p where))
          (techo-scan-test-put (funcall name "a.org~") "x")
          (techo-scan-test-put (funcall name "b.org.~3~") "x")
          (techo-scan-test-put (funcall name "c.org_archive~") "x")
          (should (equal (mapcar (lambda (file) (techo-scan-test-taken-now tree file))
                                 '("a.org" "b.org" "c.org" "d.org" "a.or"))
                         '(backup backup backup nil nil))))))))

(ert-deftest techo-scan-test-what-is-kept-elsewhere-is-known-by-any-name ()
  "Emacs names it by the name the file was visited by, a link's or the true one.
The tree may be named by the other: both ways round, for each of the three.
One of a file of that name in another directory is no reason."
  (techo-scan-test-in-tree
    (let* ((real (concat dir "real/")) (alias (concat dir "alias/")) (other (concat dir "other/"))
           (backup-directory-alist `(("." . ,(concat dir "backups"))))
           (auto-save-file-name-transforms `((".*" ,(concat dir "saves/") t)))
           (lock-file-name-transforms `((".*" ,(concat dir "locks/") t))))
      (dolist (name '("real" "other" "backups" "saves" "locks")) (make-directory (concat dir name)))
      (make-symbolic-link real (directory-file-name alias))
      (pcase-dolist (`(,why . ,kept)
                     (list (cons 'backup #'make-backup-file-name)
                           (cons 'backup (lambda (file) (concat (substring (make-backup-file-name file) 0 -1)
                                                                ".~2~")))
                           (cons 'auto-save (lambda (file) (with-temp-buffer
                                                             (let ((buffer-file-name file))
                                                               (make-auto-save-file-name)))))
                           (cons 'lock #'make-lock-file-name)))
        (pcase-dolist (`(,visited ,asked ,answer)
                       `((,real ,alias ,why) (,alias ,real ,why) (,real ,real ,why) (,alias ,alias ,why)
                         (,other ,real nil) (,other ,alias nil)))
          (let ((file (funcall kept (concat visited "a.org"))))
            (techo-scan-test-put file "x")
            (ert-info ((format "%s by %s, asked by %s" why visited asked))
              (should (equal (list (techo-scan-test-taken-now asked "a.org")
                                   (techo-scan-test-taken-now asked "b.org"))
                             (list answer nil))))
            (delete-file file)))))))

(ert-deftest techo-scan-test-what-is-kept-elsewhere-is-asked-under-both-names ()
  "A setting may be for one name of the directory alone, a link's or the true one.
Then only the question by that name says where the backup is."
  (techo-scan-test-in-tree
    (let ((real (concat dir "real/")) (alias (concat dir "alias/")))
      (make-directory real)
      (make-symbolic-link real (directory-file-name alias))
      (dolist (visited (list real alias))
        (let* ((backup-directory-alist `((,(concat "\\`" (regexp-quote visited)) . ,(concat dir "backups"))))
               (file (make-backup-file-name (concat visited "a.org"))))
          (techo-scan-test-put file "x")
          (ert-info (visited)
            (should (equal (mapcar (lambda (name) (techo-scan-test-taken-now alias name)) '("a.org" "b.org"))
                           '(backup nil))))
          (delete-file file))))))

(ert-deftest techo-scan-test-a-record-by-another-name-of-the-directory-counts ()
  "A record may name its file through a link, as a buffer may."
  (techo-scan-test-in-tree
    (make-directory (concat dir "real"))
    (make-symbolic-link (concat dir "real") (concat dir "alias"))
    (should (eq (techo-scan-test-taken-now (concat dir "real") "gone.org" (list (concat dir "alias/gone.org")))
                'named))))

(ert-deftest techo-scan-test-a-buffer-through-a-link-loop-stops-nothing ()
  "Its true name cannot be told, so the name it has counts as it is."
  (techo-scan-test-in-tree
    (make-symbolic-link "l2" (concat dir "l1"))
    (make-symbolic-link "l1" (concat dir "l2"))
    (with-temp-buffer
      (setq buffer-file-name (concat dir "l1/x.org"))
      (unwind-protect (should-not (techo-scan-test-taken-now dir "x.org"))
        (setq buffer-file-name nil)))))

(ert-deftest techo-scan-test-a-folder-named-tilde-is-not-home ()
  "The tree's own folder `~' is read, never the person's home directory."
  (techo-scan-test-in-tree
    (let* ((tree (concat dir "tree/")) (home (concat dir "home/"))
           (process-environment (cons (concat "HOME=" home) process-environment)))
      (techo-scan-test-put (concat tree "~/n.org") (techo-scan-test-note techo-scan-test-a))
      (make-symbolic-link "../~/n.org" (concat tree "~/~l.org"))
      (techo-scan-test-put (concat home "private.org") (techo-scan-test-note techo-scan-test-b))
      (should (equal (techo-scan-file-name (directory-file-name tree) "~/n.org") (concat tree "~/n.org")))
      (let* ((listing (techo-scan-listing
                       (lambda (name) (techo-scan-read-directory (techo-scan-file-name tree name)))))
             (files (mapcar #'car (plist-get listing :files))))
        (should (equal files '("~/n.org")))
        (should (equal (plist-get listing :skipped) '(("~/~l.org" . same-file))))
        (should (equal (techo-scan-read-bytes (techo-scan-file-name tree (car files)))
                       (techo-scan-test-note techo-scan-test-a)))))))

(ert-deftest techo-scan-test-a-target-that-cannot-be-looked-at-is-not-dangling ()
  "A link into a directory that may not be searched: nobody knows what is there."
  (techo-scan-test-in-tree
    (let ((tree (concat dir "tree/")) (far (concat dir "far")))
      (techo-scan-test-put (concat far "/n.org") (techo-scan-test-note techo-scan-test-a))
      (make-directory tree)
      (make-symbolic-link (concat far "/n.org") (concat tree "n.org"))
      (set-file-modes far 0)
      (unwind-protect
          (progn
            ;; Root may look anywhere: nothing is shown then.
            (skip-unless (condition-case nil (ignore (file-attributes (concat far "/n.org"))) (file-error t)))
            (let ((listing (techo-scan-listing
                            (lambda (name) (techo-scan-read-directory (techo-scan-file-name tree name))))))
              (should (equal (plist-get listing :unlisted) '(("n.org" . not-seen))))
              (should-not (plist-get listing :skipped))))
        (set-file-modes far #o755)))))

(ert-deftest techo-scan-test-a-file-that-cannot-be-read-is-not-empty ()
  "A file gone or shut since the listing holds everything, by its name."
  (techo-scan-test-in-tree
    (let ((piece (techo-scan-file "gone.org" (techo-scan-read-bytes (concat dir "gone.org")))))
      (should (equal (techo-scan-test-verdict (techo-scan-result piece) techo-scan-test-a)
                     '(unread "gone.org"))))))

(provide 'techo-scan-test)

;;; techo-scan-test.el ends here
