;;; techo-outside-test.el --- Tests for techo-outside.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The rules for changes made outside Emacs (`techo-outside.el', slice
;; M5 G2): twins of the prototype's specs (`.plans/check-local-boundary.el',
;; L7 and L8), and what production adds: the file a conflict copy
;; belongs to, and the bulk plan's window over several passes (P18).
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-outside-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-outside
         (eval-when-compile (expand-file-name "../techo-outside.el"
                                              techo-outside-test-directory)))

;;;; File names

(defconst techo-outside-test-names
  '(("note.org") ("#note.org") ("note (copy).org") ("conflict.org") ("note.org_archive")
    ("a.sync-conflict.org") ("日本.org")
    (".#note.org" . lock) (".techo-alive-x" . dot) (".techo-write-Ab3" . dot) (".org" . dot)
    (".syncthing.note.org.tmp" . dot) ("#note.org#" . auto-save)
    ("note.org~" . backup) ("note.org.~3~" . backup)
    ("note.sync-conflict-20261129-101500-ABCDEFG.org" . syncthing)
    ("note (Maya's conflicted copy 2026-11-29).org" . dropbox)
    ("note (conflicted copy 2026-11-29 101500).org" . dropbox)
    ("note (Case Conflict).org" . dropbox) ("note (Selective Sync Conflict).org" . dropbox)
    ("note (Case Conflict 2).org" . dropbox) ("note (Ann's conflicted copy).org" . dropbox)
    ("note (Ann’s conflicted copy 2026-11-29 (1)).org" . dropbox)
    ("note (Maya (work)'s conflicted copy 2026-11-29).org" . dropbox)
    ("note (Case Conflict).org_archive" . dropbox)
    ("note_conflict-20261129-101500.org" . owncloud)
    ("Smith (case conflict).org") ("Divorce (legal case conflict rules).org")
    ("Divorce (Case Conflict rules).org") ("How to resolve a (conflicted copy).org")
    ("Fix (a conflicted copy).org") ("note (Case Conflict) again.org")
    ("note (Ann's conflicted copy 2026-11-29) read.org")
    ("trip_conflict-20261129-101500 notes.org")
    ("trip.sync-conflict-20261129-101500-ABCDEFG notes.org")
    ("notes.txt_archive" . not-org) ("notes.txt" . not-org) ("~syncthing~note.org.tmp" . not-org)
    ("NOTE.ORG" . not-org))
  "Names, each with the reason a scan skips it, or nil.")

(ert-deftest techo-outside-test-a-scan-skips-what-is-no-note ()
  "Locks, backups, auto-saves, temporary files and conflict copies are skipped.
Each with its reason.  An Org file's archive file is read; a copy under
a name no tool documents is read too, and its ID in two files tells.
A person's own name that only speaks of a conflict is read: the tool's
words count whole, just before the extension."
  (should (equal (mapcar (lambda (each) (cons (car each) (techo-outside-skip-reason (car each))))
                         techo-outside-test-names)
                 techo-outside-test-names))
  (should (equal (mapcar #'techo-outside-archive-source
                         '("note.org_archive" "note.org" "notes.txt_archive" "org_archive"
                           "NOTE.ORG_ARCHIVE"))
                 '("note.org" nil nil nil nil))))

(ert-deftest techo-outside-test-a-name-made-from-a-title-may-be-skipped ()
  "The one predicate agrees with the reasons, for the scan and for a new name.
A Note titled as a conflict copy is named would be written and never
seen again, whatever the letters' case where it is searched."
  (dolist (case-fold-search '(nil t))
    (should (equal (mapcar (lambda (each) (techo-outside-skip-p (car each)))
                           techo-outside-test-names)
                   (mapcar (lambda (each) (and (cdr each) t)) techo-outside-test-names)))
    (should (techo-outside-skip-p "Plan (Ann's conflicted copy).org"))
    (should-not (techo-outside-skip-p "Plan (case conflict).org"))))

(ert-deftest techo-outside-test-a-conflict-copy-belongs-to-the-file-beside-it ()
  "A conflict copy's base is its name without what the tool put in.
A copy of a copy is the first file's.  A lock or a backup of a copy is
no copy, nor is a name like one."
  (should (equal (mapcar #'techo-outside-conflict-copy-base
                         '("note.sync-conflict-20261129-101500-ABCDEFG.org"
                           "note (Maya's conflicted copy 2026-11-29).org"
                           "note (old) (Case Conflict).org"
                           "note (old) (Maya (work)'s conflicted copy 2026-11-29).org"
                           "note_conflict-20261129-101500.org"
                           "note.sync-conflict-20261129-101500-ABCDEFG.org_archive"
                           "note (Case Conflict).sync-conflict-20261129-101500-ABCDEFG.org"
                           "note_conflict-20261129-101500_conflict-20261130-101500.org"
                           ".#note.sync-conflict-20261129-101500-ABCDEFG.org"
                           "note (Case Conflict).org~" "note (copy).org" "note.org"))
                 '("note.org" "note.org" "note (old).org" "note (old).org" "note.org" "note.org_archive"
                   "note.org"
                   "note.org" nil nil nil nil))))

;;;; Git's conflict markers

(ert-deftest techo-outside-test-conflict-markers-only-in-gits-order ()
  "The three markers at line starts, in git's order, are a conflict.
Out of order, or not at a line's start, they are text.  In an example
block they are markers still: git knows no blocks."
  (should (equal (mapcar #'techo-outside-conflict-markers-p
                         '("<<<<<<< HEAD\na\n=======\nb\n>>>>>>> phone\n"
                           "x\n<<<<<<< HEAD\na\n||||||| base\no\n=======\nb\n>>>>>>> phone"
                           "<<<<<<< HEAD\r\na\r\n=======\r\nb\r\n>>>>>>> phone\r\n"
                           "#+begin_example\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> x\n#+end_example\n"
                           "=======\n<<<<<<< a\n>>>>>>> b\n"
                           "<<<<<<< a\n>>>>>>> b\n=======\n"
                           "a\n=======\nb\n"
                           " <<<<<<< HEAD\na\n=======\nb\n>>>>>>> phone\n"
                           "<<<<<<<< a\n=======\n>>>>>>>> b\n"
                           ""))
                 '(t t t t nil nil nil nil nil nil))))

;;;; A file's status

(ert-deftest techo-outside-test-a-status-tells-a-file-rewritten-or-replaced ()
  "The same file has one status; any of its five parts moved gives another.
A time in another of Emacs's forms is the same time.  A file that is
gone has none."
  (let* ((attributes (lambda (&rest changes)
                       (let ((made (list nil 1 1000 1000 '(26000 9) '(26000 1 2 3) '(26000 4 5 6)
                                         12 "-rw-r--r--" t 99 7)))
                         (cl-loop for (n value) on changes by #'cddr do (setf (nth n made) value))
                         made)))
         (status (techo-outside-status (funcall attributes))))
    (should status)
    (should (equal status (car (read-from-string (prin1-to-string status)))))
    (should (equal status (techo-outside-status
                           (funcall attributes 1 2 4 '(27000 0) 8 "-rw-------"
                                    5 (time-convert '(26000 1 2 3) t)))))
    (dolist (change '((7 13) (5 (26000 1 2 4)) (6 (26000 4 5 7)) (10 98) (11 8)))
      (should-not (equal status (techo-outside-status (apply attributes change)))))
    (should-not (techo-outside-status nil))))

(ert-deftest techo-outside-test-a-file-is-hashed-only-when-its-status-moved ()
  "Status first, then the bytes: the same bytes are touched, others changed.
A file never taken is new, one gone is missing; neither is hashed."
  (let* ((hashed 0) (hash (lambda () (cl-incf hashed) "h1"))
         (change (lambda (taken status)
                   (setq hashed 0)
                   (let ((got (techo-outside-file-change taken status hash))) (list got hashed)))))
    (should (equal (list (funcall change '((1) . "h1") '(1))
                         (funcall change '((1) . "h1") '(2))
                         (funcall change '((1) . "h0") '(2))
                         (funcall change nil '(1))
                         (funcall change '((1) . "h1") nil)
                         (funcall change nil nil))
                   '((nil 0) (touched 1) (changed 1) (new 0) (missing 0) (nil 0))))))

;;;; A changed node

(ert-deftest techo-outside-test-an-older-agreed-image-is-a-rollback ()
  "An image agreed before, and not the one agreed now, is a rollback.
Sent, it would overwrite newer text.  The base is in the history too:
put back to itself it is unchanged.  A node never agreed is an edit."
  (let ((history '((8 . "h8") (7 . "h7") (6 . "h6"))))
    (should (equal (list (techo-outside-classify "h8" "h8" nil history)
                         (techo-outside-classify "h7" "h8" nil history)
                         (techo-outside-classify "h6" "h8" nil (cdr history))
                         (techo-outside-classify "hx" "h8" nil history)
                         (techo-outside-classify "h7" "h7" nil '((7 . "h7")))
                         (techo-outside-classify "hx" nil nil nil))
                   '(unchanged (rollback 7) (rollback 6) edited unchanged edited)))))

(ert-deftest techo-outside-test-the-agreed-text-over-an-unsent-edit-is-a-reset ()
  "A file is unchanged when it holds the text last taken, not the agreed one.
An edit taken and not sent yet is the last; the agreed text put back
under it is a reset, or the edit would be lost unsaid.  An older image
under it is a rollback, other text an edit, and the unsent text itself
unchanged, one equal to an older image too."
  (let ((history '((8 . "h8") (7 . "h7"))))
    (should (equal (list (techo-outside-classify "hu" "h8" "hu" history)
                         (techo-outside-classify "h8" "h8" "hu" history)
                         (techo-outside-classify "h7" "h8" "hu" history)
                         (techo-outside-classify "hx" "h8" "hu" history)
                         (techo-outside-classify "h7" "h8" "h7" history)
                         (techo-outside-classify "h8" "h8" "h8" history)
                         (techo-outside-classify "hu" nil "hu" nil)
                         (techo-outside-classify "hx" nil "hu" nil))
                   '(unchanged reset (rollback 7) edited unchanged unchanged unchanged edited)))))

;;;; Many changes at once

(defun techo-outside-test-edits (from to &optional image)
  "Return the edited nodes numbered FROM to TO, each with IMAGE or \"new\"."
  (cl-loop for i from from to to
           collect (list (format "n%03d" i) (or image "new") (format "b%d" i) nil nil)))

(defun techo-outside-test-ids (from to)
  "Return the IDs of `techo-outside-test-edits' of FROM to TO."
  (mapcar #'car (techo-outside-test-edits from to)))

(defun techo-outside-test-passes (&rest passes)
  "Plan PASSES in turn, each NODES or (partial . NODES); return what each does.
Each as (SEND HELD REVIEW), the window handed from one to the next
printed and read, as a store keeps it."
  (let ((window nil))
    (mapcar (lambda (pass)
              (let* ((partial (eq (car pass) 'partial))
                     (plan (techo-outside-plan (if partial (cdr pass) pass) window partial)))
                (setq window (car (read-from-string (prin1-to-string (plist-get plan :window)))))
                (list (plist-get plan :send) (plist-get plan :held) (plist-get plan :review))))
            passes)))

(ert-deftest techo-outside-test-more-than-twenty-at-once-are-held ()
  "Twenty changed nodes go; of twenty-one, none.
A rollback is counted, and goes to review either way; a new node is
counted, an unchanged one is not."
  (let ((more '(("r" "old" "base" nil ((3 . "old"))) ("s" "base" "base" nil nil))))
    (should (equal (list (techo-outside-test-passes
                          (append (techo-outside-test-edits 1 19) more))
                         (techo-outside-test-passes
                          (append (techo-outside-test-edits 1 21) more))
                         (techo-outside-test-passes
                          (append (techo-outside-test-edits 1 20) '(("z" "new" nil nil nil)))))
                   `(((,(techo-outside-test-ids 1 19) nil (("r" . 3))))
                     ((nil ,(techo-outside-test-ids 1 21) (("r" . 3))))
                     ((nil (,@(techo-outside-test-ids 1 20) "z") nil)))))
    (should (equal (plist-get (techo-outside-plan (techo-outside-test-edits 1 3) nil nil 2) :held)
                   (techo-outside-test-ids 1 3)))))

(defun techo-outside-test-backs (from to)
  "Return the nodes numbered FROM to TO, each put back to revision 3."
  (cl-loop for i from from to to
           collect (list (format "r%03d" i) "old" "base" nil '((3 . "old")))))

(defun techo-outside-test-reviews (from to)
  "Return what the plan reviews of `techo-outside-test-backs' of FROM to TO."
  (mapcar (lambda (node) (cons (car node) 3)) (techo-outside-test-backs from to)))

(ert-deftest techo-outside-test-a-branch-switch-sends-nothing ()
  "Nodes put back count toward the twenty: the few edits among them are held.
A branch switch puts most notes back to older versions and changes some
to text never agreed here; none of it goes until asked."
  (should (equal (techo-outside-test-passes (append (techo-outside-test-backs 1 285)
                                                    (techo-outside-test-edits 1 15)))
                 `((nil ,(techo-outside-test-ids 1 15) ,(techo-outside-test-reviews 1 285))))))

(ert-deftest techo-outside-test-twenty-with-those-put-back-still-go ()
  "Five put back and fifteen edits are twenty: the edits go.  A sixth holds them."
  (should (equal (mapcar (lambda (n)
                           (car (techo-outside-test-passes
                                 (append (techo-outside-test-backs 1 n)
                                         (techo-outside-test-edits 1 15)))))
                         '(5 6))
                 `((,(techo-outside-test-ids 1 15) nil ,(techo-outside-test-reviews 1 5))
                   (nil ,(techo-outside-test-ids 1 15) ,(techo-outside-test-reviews 1 6))))))

(ert-deftest techo-outside-test-many-put-back-alone-close-the-count ()
  "Twenty-one put back are all for review, and none is held or sent.
The count is over then: an edit found by the next pass is held."
  (should (equal (techo-outside-test-passes
                  (techo-outside-test-backs 1 21)
                  (append (techo-outside-test-backs 1 21) (techo-outside-test-edits 1 1)))
                 `((nil nil ,(techo-outside-test-reviews 1 21))
                   (nil ,(techo-outside-test-ids 1 1) ,(techo-outside-test-reviews 1 21))))))

(ert-deftest techo-outside-test-a-review-left-waiting-is-counted-once ()
  "Nodes put back that wait in review do not hold each later small change.
Every pass finds them again.  After a quiet one an edit goes, in each
pass that follows; the person's release forgets none of them."
  (let* ((backs (techo-outside-test-backs 1 21)) (reviews (techo-outside-test-reviews 1 21))
         (and-edit (lambda (n) (append backs (techo-outside-test-edits n n)))))
    (should (equal (techo-outside-test-passes
                    backs backs backs '(partial) (funcall and-edit 1) (funcall and-edit 2))
                   `((nil nil ,reviews) (nil nil ,reviews) (nil nil ,reviews) (nil nil nil)
                     (("n001") nil ,reviews) (("n002") nil ,reviews))))
    (let ((window nil))
      (dotimes (_ 2) (setq window (plist-get (techo-outside-plan backs window) :window)))
      (should (equal (plist-get (techo-outside-plan (funcall and-edit 1)
                                                    (techo-outside-release window '("x")))
                                :send)
                     '("n001"))))))

(ert-deftest techo-outside-test-many-small-passes-are-counted-together ()
  "A sync tool's files over many passes are one change: the count goes on.
The first twenty go, all after them are held, until a pass of every file
finds nothing new.  Then a small change goes again.  A pass of some
files only, a visit's, ends no count."
  (let ((ids #'techo-outside-test-ids) (edits #'techo-outside-test-edits))
    (should (equal (techo-outside-test-passes
                    (funcall edits 1 15) (funcall edits 16 20) (funcall edits 21 22))
                   `((,(funcall ids 1 15) nil nil) (,(funcall ids 16 20) nil nil)
                     (nil ,(funcall ids 21 22) nil))))
    (should (equal (techo-outside-test-passes
                    (funcall edits 1 15) nil (funcall edits 16 25))
                   `((,(funcall ids 1 15) nil nil) (nil nil nil) (,(funcall ids 16 25) nil nil))))
    (should (equal (techo-outside-test-passes
                    (funcall edits 1 15) '(partial) (funcall edits 16 25))
                   `((,(funcall ids 1 15) nil nil) (nil nil nil) (nil ,(funcall ids 16 25) nil))))))

(ert-deftest techo-outside-test-a-pass-that-set-a-file-aside-is-not-quiet ()
  "Twenty go; a pass that found nothing but set files aside frees no more.
Those files moved and were not judged yet, a sync tool still at work:
the next twenty are more than twenty with the first.  A pass that set
none aside is quiet, and they go."
  (let ((ids #'techo-outside-test-ids) (edits #'techo-outside-test-edits))
    (should (equal (mapcar (lambda (between)
                             (nth 2 (techo-outside-test-passes
                                     (funcall edits 1 20) between (funcall edits 21 40))))
                           '((partial) nil))
                   `((nil ,(funcall ids 21 40) nil) (,(funcall ids 21 40) nil nil))))))

(defun techo-outside-test-resets (from to)
  "Return the nodes numbered FROM to TO, each reset under an unsent edit."
  (cl-loop for i from from to to collect (list (format "u%03d" i) "base" "base" "unsent" nil)))

(ert-deftest techo-outside-test-a-reset-is-named-and-never-sent ()
  "A node put back to the agreed text under an unsent edit is named apart.
Not sent, held or reviewed; counted as any change, so nineteen edits go
with one and twenty are held.  Left unhandled it is found by every pass
and is no new change; a node held that is reset is held no more."
  (let* ((edits #'techo-outside-test-edits) (ids #'techo-outside-test-ids)
         (reset (techo-outside-test-resets 1 1))
         (plans (mapcar (lambda (n) (techo-outside-plan (append reset (funcall edits 1 n)) nil))
                        '(19 20))))
    (should (equal (mapcar (lambda (plan)
                             (list (plist-get plan :send) (plist-get plan :held)
                                   (plist-get plan :reset) (plist-get plan :review)))
                           plans)
                   `((,(funcall ids 1 19) nil ("u001") nil) (nil ,(funcall ids 1 20) ("u001") nil))))
    (let ((all (techo-outside-test-resets 1 21)))
      (should (equal (techo-outside-test-passes all all (append all (funcall edits 1 1)))
                     `((nil nil nil) (nil nil nil) (("n001") nil nil)))))
    (should (equal (plist-get (techo-outside-plan '(("n001" "b1" "b1" "unsent" nil))
                                                  (plist-get (nth 1 plans) :window))
                              :held)
                   (funcall ids 2 20)))))

(ert-deftest techo-outside-test-a-node-changed-twice-is-counted-once ()
  "One node changed in each of many passes is one node, and each change is sent."
  (should (equal (techo-outside-plan
                  (techo-outside-test-edits 1 1 "i30")
                  (list :seen (mapcar (lambda (id) (cons id "new")) (techo-outside-test-ids 1 20))))
                 (list :send '("n001") :review nil :reset nil :held nil
                       :window (list :seen (cons '("n001" . "i30")
                                                 (mapcar (lambda (id) (cons id "new"))
                                                         (techo-outside-test-ids 2 20)))
                                     :held nil :back nil)))))

(ert-deftest techo-outside-test-a-node-held-waits-for-the-person ()
  "A held node is not sent because later passes are quiet or find fewer.
Twenty-one held, then all but three saved by hand: the three still
wait.  A new small change beside them goes: what is held is counted
once.  One that changed again is held still; one put back, or back at
its base, is held no more."
  (let* ((edits #'techo-outside-test-edits) (ids #'techo-outside-test-ids)
         (all (funcall edits 1 21))
         (base (mapcar (lambda (node) (list (car node) (nth 2 node) (nth 2 node) nil nil))
                       (funcall edits 4 21))))
    (should (equal (techo-outside-test-passes
                    all all
                    (append all (funcall edits 60 61))
                    (append (funcall edits 1 3) base)
                    (append (funcall edits 1 3) (funcall edits 50 51))
                    (append (funcall edits 1 1 "newer") (funcall edits 2 3))
                    '(("n001" "old" "b1" nil ((2 . "old"))))
                    nil)
                   `((nil ,(funcall ids 1 21) nil)
                     (nil ,(funcall ids 1 21) nil)
                     (,(funcall ids 60 61) ,(funcall ids 1 21) nil)
                     (nil ,(funcall ids 1 3) nil)
                     (,(funcall ids 50 51) ,(funcall ids 1 3) nil)
                     (nil ,(funcall ids 1 3) nil)
                     (nil ,(funcall ids 2 3) (("n001" . 2)))
                     (nil ,(funcall ids 2 3) nil))))))

(ert-deftest techo-outside-test-the-person-sends-what-is-held ()
  "What the person says to send is held no more, and the rest is.
One not taken then is found again: held while the count is over."
  (let* ((nodes (techo-outside-test-edits 1 21))
         (window (plist-get (techo-outside-plan nodes nil) :window))
         (after (techo-outside-release window (techo-outside-test-ids 1 19))))
    (should (equal (mapcar #'car (plist-get after :held)) (techo-outside-test-ids 20 21)))
    (should (= (length (plist-get window :held)) 21))
    (should (equal (plist-get (techo-outside-plan nil after) :held)
                   (techo-outside-test-ids 20 21)))
    (should-not (plist-get (techo-outside-plan nodes after) :send))))

(provide 'techo-outside-test)

;;; techo-outside-test.el ends here
