;;; techo-outside.el --- What a change made outside Emacs is -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; The rules for files that another program may change: another editor,
;; git, a sync tool (slice M5 G2).  Pure functions of names, texts and
;; values: no file is read, no store, no request.
;;
;; - Names: which files a scan reads and which it skips
;;   (`techo-outside-skip-p'), and the file a sync tool's conflict copy
;;   is a copy of (`techo-outside-conflict-copy-base').
;; - Git's conflict markers (`techo-outside-conflict-markers-p').
;; - A file's status, and what it says beside the one last taken
;;   (`techo-outside-status', `techo-outside-file-change').
;; - A changed node: an edit, an older version put back, or the agreed
;;   one put back under an unsent edit (`techo-outside-classify').
;; - Many changes at once: which go, which wait for the person
;;   (`techo-outside-plan').
;;
;; Nothing calls them yet.  They are ported from the prototype
;; `.plans/local-boundary.el'; the reasons are in
;; `.plans/local-boundary.md', L7, L8 and J4.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;;;; File names

(defconst techo-outside-conflict-copy-patterns
  (let ((date "[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}")
        (stamp "[0-9]\\{8\\}-[0-9]\\{6\\}")
        ;; Words in a parenthesis, one parenthesis more inside them at most.
        (words "\\(?:[^()]\\|([^()]*)\\)*")
        (extension "\\(\\(?:\\.[^.]*\\)?\\)\\'"))
    `((syncthing . ,(concat "\\.sync-conflict-" stamp "-[0-9A-Z]\\{7\\}" extension))
      (dropbox . ,(concat " (\\(?:"
                          "\\(?:" words " \\)?conflicted copy " date "\\(?: " words "\\)?"
                          "\\|" words "['’]s? conflicted copy"
                          "\\|\\(?:Case\\|Selective Sync\\) Conflict\\(?: [0-9]+\\)?"
                          "\\))" extension))
      (owncloud . ,(concat "_conflict-" stamp extension))))
  "What a sync tool puts in the name of its copy of a file in conflict.
It stands just before the extension, which is each pattern's one group.
Syncthing: NAME.sync-conflict-YYYYMMDD-HHMMSS-DEVICE.EXT.  Dropbox:
NAME (WHO's conflicted copy YYYY-MM-DD).EXT, the date left out or more
after it, and (Case Conflict) and (Selective Sync Conflict), numbered or
not; Nextcloud's NAME (conflicted copy DATE TIME).EXT matches it too.
Older ownCloud: NAME_conflict-DATE-TIME.EXT.  From each tool's
documentation, not run here.  Only a tool's whole form counts, its
letters' case too: a person may write of a conflict in a title.  A copy
missed is read, and its ID in two files is found.")

(defun techo-outside-archive-source (name)
  "Return the Org file whose archive file NAME is, or nil.
NAME is a name with no directory.  Org puts the subtrees archived from
NOTE.org in NOTE.org_archive, its default.  Case counts."
  (let ((case-fold-search nil))
    (and (string-match "\\`\\(.+\\.org\\)_archive\\'" name)
         (match-string 1 name))))

(defun techo-outside-skip-reason (name)
  "Return why a scan skips the file NAME, a name with no directory, or nil.
`lock' for an Emacs lock link (.#NAME); `dot' for any other dot file, a
worker's temporary file among them; `auto-save' (#NAME#); `backup'
\(NAME~ and NAME.~N~); the sync tool, a key of
`techo-outside-conflict-copy-patterns', for its conflict copy; `not-org'
for anything that is neither NAME.org nor an Org file's archive file
\(`techo-outside-archive-source').  Case counts."
  (let ((case-fold-search nil))
    (cond ((string-prefix-p ".#" name) 'lock)
          ((string-prefix-p "." name) 'dot)
          ((and (string-prefix-p "#" name) (string-suffix-p "#" name)) 'auto-save)
          ((string-suffix-p "~" name) 'backup)
          ((cl-loop for (tool . pattern) in techo-outside-conflict-copy-patterns
                    thereis (and (string-match-p pattern name) tool)))
          ((not (or (string-suffix-p ".org" name) (techo-outside-archive-source name)))
           'not-org))))

(defun techo-outside-skip-p (name)
  "Return non-nil when a scan skips the file NAME, a name with no directory.
The one rule for the scan, and for a name Techo gives a file it makes: a
file under a name that is skipped would never be seen again.

A name can mislead, so a caller that scans keeps two rules.  A file
already enrolled is never skipped by its name.  A file skipped as a
conflict copy (`techo-outside-conflict-copy-base') is always listed to
the person: it may hold the only copy of an edit, or be a file of their
own."
  (and (techo-outside-skip-reason name) t))

(defun techo-outside-conflict-copy-base (name)
  "Return the name of the file NAME is a sync tool's conflict copy of, or nil.
NAME has no directory; the file is beside it.  Nil when NAME is no
conflict copy (`techo-outside-skip-reason'), a lock or a backup of one
among them.  A copy of a copy is the first file's."
  (let ((case-fold-search nil) (base nil) (tool nil))
    (while (setq tool (assq (techo-outside-skip-reason (or base name))
                            techo-outside-conflict-copy-patterns))
      (setq base (replace-regexp-in-string (cdr tool) "\\1" (or base name) t)))
    base))

;;;; Git's conflict markers

(defun techo-outside-conflict-markers-p (text)
  "Return non-nil when TEXT has a merge conflict as git writes one.
Its three markers at line starts, in order, in a block too; the lines
may end in a carriage return.  TEXT is the whole file's, never one
heading's: the markers may stand in different headings, each of them
then plain text."
  (let ((case-fold-search nil))
    (and (string-match "^<<<<<<<\\(?: \\|\r?$\\)" text)
         (string-match "^=======\r?$" text (match-end 0))
         (string-match "^>>>>>>>\\(?: \\|\r?$\\)" text (match-end 0))
         t)))

;;;; A file's status

(defun techo-outside-status (attributes)
  "Return a file's status from its ATTRIBUTES, to compare with `equal'; or nil.
ATTRIBUTES is as `file-attributes' gives it, of the file itself, not of
a link to it.  (SIZE MODIFIED CHANGED IDENTIFIER): its size, its
modification and status-change times, and its inode and device.  A
write that puts the modification time back still moves the status-change
time; a file put in its place has another inode.  Where a system gives
another meaning to one of them, or a device's number changes between
mounts, the cost is a hash, for an unequal status says only to look
\(`techo-outside-file-change')."
  (and attributes
       (list (file-attribute-size attributes)
             (time-convert (file-attribute-modification-time attributes) 'list)
             (time-convert (file-attribute-status-change-time attributes) 'list)
             (file-attribute-file-identifier attributes))))

(defun techo-outside-file-change (taken status hash)
  "Return how a file stands to what was last TAKEN of it.
TAKEN is (STATUS . HASH), or nil for a file never taken
\(`techo-store-file-status').  STATUS is the file's now
\(`techo-outside-status'), nil when it is gone.  HASH is a function of
no argument that returns the hash of its bytes now; it is called only
when the two statuses differ.  Nil for no change, `new', `missing',
`touched' when the status moved and the bytes are the same, or
`changed'."
  (cond ((null status) (and taken 'missing))
        ((null taken) 'new)
        ((equal status (car taken)) nil)
        ((equal (funcall hash) (cdr taken)) 'touched)
        (t 'changed)))

;;;; A changed node

(defun techo-outside-classify (image base taken history)
  "Return how a node's IMAGE stands to what was agreed and taken; each a hash.
BASE is the hash of the image agreed now, nil for a node never agreed.
TAKEN is that of the text last taken from the file, by a save or a pass;
nil when none was since BASE, which is then the last.  HISTORY is the
images agreed before, ((REVISION . HASH) ...), BASE among them or not
\(`techo-store-image-history').

`unchanged' when IMAGE is the last taken.  `reset' when it is BASE and
another was taken since: the file was put back to the agreed text under
an edit not sent yet, which is then in the store alone; the caller
keeps that text for the person and sends nothing.  (rollback REVISION)
when it is an older agreed image: a backup or a git restore, which sent
would overwrite newer text.  Else `edited'.

Three rules bind the caller.  Whenever the answer is not `unchanged'
and TAKEN is an edit not sent, that text is added to the kept texts in
the same transaction, before the caller acts on the class: for
`edited' and a rollback as for `reset'.  The commit that changes a
record's agreed base clears TAKEN or sets it anew: an old TAKEN would
answer `unchanged' for that old version put back.  And sending
nothing does not take back a request already out: its request and
its ID stay until it is answered."
  (let ((older (rassoc image history)))
    (cond ((equal image (or taken base)) 'unchanged)
          ((equal image base) 'reset)
          (older (list 'rollback (car older)))
          (t 'edited))))

;;;; Many changes at once

(defconst techo-outside-most 20
  "How many nodes changed outside Emacs are sent without asking.
Those put back to an older version or to the agreed one count too,
though they are not sent.
Counted since the last quiet pass (`techo-outside-plan'); a product
choice (`.plans/local-boundary.md', J4).")

(defun techo-outside-plan (nodes window &optional partial most)
  "Return what to do with NODES, changed outside Emacs, found in one pass.
Each of NODES is (ID IMAGE BASE TAKEN HISTORY), as
`techo-outside-classify' takes them, one per heading, BASE nil for a new
node.  WINDOW is what the last call returned, nil at first.  MOST is
`techo-outside-most' unless given.

PARTIAL non-nil says the pass did not judge every file: it looked at
some only, or it set aside any file whose status had moved, be it for a
second look, for a buffer not saved or for conflict markers.  The caller
must say so: what was set aside may be the rest of one large change.

Return (:send IDS :review ((ID . REVISION) ...) :reset IDS :held IDS
:window WINDOW).  An older version put back is for review, and the
agreed one put back under an unsent edit is a reset; neither is ever
sent.  The changed nodes, edited, new, put back or reset, are counted
since the last quiet pass, each once: a sync tool brings many files over
many passes.  While the count is over MOST, every edited node found is
held; at MOST they still go.  A node held stays held, in later passes
too, whatever the count is then, till the person says to send it
\(`techo-outside-release'), or it is found unchanged, put back or reset;
one a pass does not find is held still.  `:held' is all of them.

The prototype, `techo-lb-external-plan', does not count those put back.
Here they count, for a branch switch is to send nothing until asked: it
puts most nodes back, and the few it leaves with text never agreed here
would go by themselves.

A pass is quiet when it is not PARTIAL and found no change not found
before: the count begins again.  One held, put back or reset, and left
so, is found by every pass and is no new change.

WINDOW is a plain list, kept by the caller in the store, in the same
transaction that takes the nodes it says to send.  Kept later, a kill
between forgets that they were counted; forgotten at a restart, 20 left
of a hold would be sent."
  (let ((most (or most techo-outside-most))
        (seen (make-hash-table :test #'equal))
        (held (make-hash-table :test #'equal))
        (back (make-hash-table :test #'equal))
        (found (make-hash-table :test #'equal))
        (edited nil) (review nil) (reset nil) (fresh nil) (send nil))
    (pcase-dolist (`(,id . ,image) (plist-get window :seen)) (puthash id image seen))
    (pcase-dolist (`(,id . ,image) (plist-get window :held)) (puthash id image held))
    (pcase-dolist (`(,id . ,image) (plist-get window :back)) (puthash id image back))
    (pcase-dolist (`(,id ,image ,base ,taken ,history) nodes)
      (let ((class (techo-outside-classify image base taken history)))
        (unless (or (eq class 'unchanged)
                    (equal image (gethash id seen))
                    (equal image (gethash id held))
                    (equal image (gethash id back)))
          (setq fresh t)
          (puthash id image seen))
        (pcase class
          ('edited
           (remhash id back)
           (push (cons id image) edited))
          (`(rollback ,revision)
           (remhash id held)
           (puthash id image back)
           (puthash id t found)
           (push (cons id revision) review))
          ('reset
           (remhash id held)
           (puthash id image back)
           (puthash id t found)
           (push id reset))
          (_ (remhash id held)
             (remhash id back)))))
    ;; One a whole pass did not find put back waits no more.
    (unless partial
      (dolist (id (hash-table-keys back))
        (unless (gethash id found) (remhash id back))))
    (let ((over (> (hash-table-count seen) most)))
      (pcase-dolist (`(,id . ,image) (nreverse edited))
        (if (or over (gethash id held))
            (puthash id image held)
          (push id send))))
    (unless (or fresh partial) (clrhash seen))
    (list :send (nreverse send) :review (nreverse review) :reset (nreverse reset)
          :held (mapcar #'car (techo-outside--alist held))
          :window (list :seen (techo-outside--alist seen) :held (techo-outside--alist held)
                        :back (techo-outside--alist back)))))

(defun techo-outside--alist (table)
  "Return TABLE's entries as ((KEY . VALUE) ...), in the order first put."
  (let ((entries nil))
    (maphash (lambda (key value) (push (cons key value) entries)) table)
    (nreverse entries)))

(defun techo-outside-release (window ids)
  "Return WINDOW with the nodes IDS held no more: the person said to send them.
The caller takes them itself, not through the next plan: one it did not
take is found again, and held again while the count is over.  WINDOW is
not changed."
  (list :seen (plist-get window :seen)
        :held (seq-remove (lambda (entry) (member (car entry) ids)) (plist-get window :held))
        :back (plist-get window :back)))

(provide 'techo-outside)

;;; techo-outside.el ends here
