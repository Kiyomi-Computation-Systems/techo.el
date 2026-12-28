;;; techo-tags.el --- Techo's tags: what a word is, and the merge by name -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; The tag core (slice M4a1, `.plans/tags.md'): pure functions of words,
;; with no buffer, no store and no request.
;;
;; Techo folds a tag as it stores it: `Work Space' is kept as
;; `work-space'.  Emacs's Unicode data is not the server's, so this file
;; folds only what it can prove, and says which of three each word is
;; (`techo-tags-classify'):
;;
;; - proven: its stored form is known.  It is a stored tag already, or
;;   ASCII, whose rule is short (`techo-tags-preview');
;; - refused: it holds a character the server refuses whatever the word
;;   folds to, or it is blank or too long (`techo-tags-refusal');
;; - unproven: anything else, `日本' among them.  The server judges it.
;;
;; A refused word holds its node's save, unless the person marks it to
;; be sent as typed (`techo-tags-refused-word', slice M4a3).
;;
;; `techo-tags-merge' merges a node's tags by name after both sides
;; changed them, and asks for a person only where an unproven word
;; could decide the result, or where the result is over the server's
;; limit.
;;
;; The server can say what a word is stored as (slice M4a4): the words
;; to ask go in batches (`techo-tags-batches'), an answer is taken whole
;; or not at all (`techo-tags-answered'), and a stored form it gave
;; proves its word from then on (`techo-tags-forms-kept').
;;
;; The tag editor's decisions are here too (slice M4a5): a chosen tag
;; goes in or out (`techo-tags-toggled'), what is offered for a refused
;; word, and whose tags Org's key sets at a place.
;;
;; The classifier is from the prototype `.plans/tag-normalize.el'; the
;; merge is the tag half of the model's `reconcile'
;; (`.plans/tag_model.py').  Both sides of the port, and where it
;; differs, are in `.plans/one-note.md', "The tag core (M4a1)".

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;;;; The server's limits

(defconst techo-tags-most 50
  "The most tags a node may carry, as sent.")

(defconst techo-tags-typed-most 256
  "The most characters a tag may hold, as sent.")

(defconst techo-tags-stored-most 64
  "The most characters a tag may hold, as stored.")

;;;; What the server refuses whatever a word folds to

(defconst techo-tags-refused-lists
  `((control (#x0 . #x1f) (#x7f . #x9f))
    (line-break (#x2028 . #x2029))
    (noncharacter (#xfdd0 . #xfdef)
                  ,@(mapcar (lambda (plane)
                              (cons (+ (* plane #x10000) #xfffe) (+ (* plane #x10000) #xffff)))
                            (number-sequence 0 16)))
    (invisible (#xad . #xad) (#x34f . #x34f) (#x61c . #x61c) (#x115f . #x1160)
               (#x17b4 . #x17b5) (#x180b . #x180f) (#x200b . #x200f) (#x202a . #x202e)
               (#x2060 . #x206f) (#x3164 . #x3164) (#xfe00 . #xfe0f) (#xfeff . #xfeff)
               (#xffa0 . #xffa0) (#xfff0 . #xfff8) (#x1bca0 . #x1bca3) (#x1d173 . #x1d17a)
               (#xe0000 . #xe0fff)
               ;; Format characters that are no default-ignorable code point.
               (#xfff9 . #xfffb) (#x13430 . #x1343f)
               ;; Characters that look blank.
               (#x2800 . #x2800) (#x16fe4 . #x16fe4) (#x1d159 . #x1d159))
    (private-use (#xe000 . #xf8ff) (#xf0000 . #xffffd) (#x100000 . #x10fffd)))
  "The code points Techo refuses in a tag, by class: each a list of (FIRST . LAST).
What the server's build at the pin does: the guide names the classes,
not the code points (\"Tags\"), and says a later Techo may accept what
this one refuses.  Folding maps each to itself or to another listed
one.  `.plans/tag-normalization-results.json' records the server's.")

(defconst techo-tags-space-chars
  '(#x20 #xa0 #x1680 #x2000 #x2001 #x2002 #x2003 #x2004 #x2005 #x2006 #x2007 #x2008
         #x2009 #x200a #x202f #x205f #x3000)
  "What Techo trims from a tag's ends, by its build at the pin.
Folding leaves each one a space, so a word of only these is refused.")

(defun techo-tags-refused-char (char)
  "Return the class of the list that refuses CHAR in a tag, or nil.  Pure."
  (car (cl-find-if (lambda (class)
                     (cl-some (lambda (range) (<= (car range) char (cdr range))) (cdr class)))
                   techo-tags-refused-lists)))

(defun techo-tags--check-word (raw)
  "Signal `wrong-type-argument' unless RAW is a word: a string of characters.
A unibyte string holding a byte above 127 is bytes, not characters."
  (cond ((not (stringp raw)) (signal 'wrong-type-argument (list 'stringp raw)))
        ((and (not (multibyte-string-p raw)) (cl-find-if (lambda (byte) (> byte 127)) raw))
         (signal 'wrong-type-argument (list 'multibyte-string-p raw)))))

(defun techo-tags-refusal (raw)
  "Return why Techo refuses RAW, one tag as typed, whatever it folds to; or nil.
Nil claims nothing: the server may still refuse the word.  Otherwise a
plist: `:reason' `too-long' (as typed), `blank' (empty, or only
spaces), or the class of the first refused character, with `:char' and
`:index'.  Pure."
  (techo-tags--check-word raw)
  (cond ((> (length raw) techo-tags-typed-most) (list :reason 'too-long))
        ((cl-every (lambda (char) (memq char techo-tags-space-chars)) raw) (list :reason 'blank))
        (t (cl-loop for char across raw
                    for index from 0
                    for class = (techo-tags-refused-char char)
                    when class return (list :reason class :char char :index index)))))

;;;; What a word is

(defun techo-tags-preview (raw)
  "Return the stored form of RAW, one tag as typed, where it is ASCII.
`invalid' when it is ASCII and Techo refuses it; `unproven' when it is
not ASCII.  The rule for ASCII is written out, by no buffer's case
table: lower case, no spaces at the ends, each run of spaces a hyphen.
Pure."
  (cond ((cl-some (lambda (char) (> char 127)) raw) 'unproven)
        ((or (> (length raw) techo-tags-typed-most)
             (cl-some (lambda (char) (or (< char 32) (= char 127))) raw))
         'invalid)
        (t (let* ((lower (apply #'string (mapcar (lambda (char)
                                                   (if (<= ?A char ?Z) (+ char 32) char))
                                                 raw)))
                  (tag (replace-regexp-in-string " +" "-" (string-trim lower " +" " +"))))
             (if (<= 1 (length tag) techo-tags-stored-most) tag 'invalid)))))

(defun techo-tags-classify (raw known &optional forms)
  "Classify RAW, one tag as typed, by KNOWN, a list of stored tags.
FORMS, an alist (RAW . STORED), is what the server said it stores words
as (`techo-tags-forms-kept'): it proves each of its words.
Return (proven . STORED), (refused . WHY) or (unproven . RAW).  A word
equal to a stored tag is proven before the lists are asked: Techo
stores a stored tag as itself (the guide, \"Tags\"), and a later one may
have taken what the lists refuse.  WHY is `techo-tags-refusal''s
plist; an ASCII word whose stored form is too long has the `:reason'
`stored-too-long'.  Pure."
  (techo-tags--check-word raw)
  (if-let* ((proof (if (member raw known) (cons raw raw) (assoc raw forms))))
      (cons 'proven (cdr proof))
    (let ((preview (techo-tags-preview raw)) (why (techo-tags-refusal raw)))
      (cond ((stringp preview) (cons 'proven preview))
            (why (cons 'refused why))
            ((eq preview 'invalid) (list 'refused :reason 'stored-too-long))
            (t (cons 'unproven raw))))))

(defun techo-tags-strip-fe0f (raw)
  "Return RAW without U+FE0F when the rest is a word not refused, else nil.
Emacs's emoji picker inserts U+FE0F, which Techo refuses.  Only an
offer: the person takes it or not, and nothing strips a tag silently.
Pure."
  (techo-tags--check-word raw)
  (when (seq-contains-p raw #xfe0f #'eq)
    (let ((stripped (string-replace "\uFE0F" "" raw)))
      (unless (eq (car (techo-tags-classify stripped nil)) 'refused) stripped))))

;;;; A node's refused word, and its mark (slice M4a3)

;; The lists never decide alone (tags.md, G1): a word they refuse holds
;; its node's save, and the person may send it as typed all the same.
;; That is a mark on that word of that node, kept in its record: a list
;; of words, `techo-tags-marked', which each save cuts down to the words
;; the tags still hold, `techo-tags-marks-kept'.

(defun techo-tags-refused-word (tags taken)
  "Return the first of TAGS the server provably refuses, or nil.
TAGS is a vector of raw words, or `:keep' for a file with no tags
line, which holds none.  TAKEN is a list of words the lists do not
judge: tags the server stored, words it took as typed, and those the
person marked to send as typed.  A word merely unproven is not
refused: the server judges it.  (:word WORD :reason REASON), and
`:char' for a character, as `techo-tags-refusal' names them.  Pure."
  (cl-loop for word across (if (vectorp tags) tags [])
           for (class . why) = (techo-tags-classify word taken)
           when (eq class 'refused)
           return (append (list :word word :reason (plist-get why :reason))
                          (and (plist-get why :char) (list :char (plist-get why :char))))))

(defun techo-tags-marks-kept (sent tags)
  "Return those of SENT, words marked to go as typed, that TAGS still hold.
TAGS as `techo-tags-refused-word' takes them.  A mark goes with its
word: typed again later, the word is judged again.  Pure."
  (and (vectorp tags) (seq-filter (lambda (word) (seq-contains-p tags word #'equal)) sent)))

(defun techo-tags-marked (sent word tags)
  "Return SENT, words marked to go as typed, with WORD too, if TAGS hold it.
Pure."
  (techo-tags-marks-kept (if (member word sent) sent (append sent (list word))) tags))

(defun techo-tags-replaced (tags old new)
  "Return TAGS, a vector, with NEW in the place of the word OLD, listed once.
Every other word stays as typed, in its place.  Pure."
  (vconcat (seq-uniq (mapcar (lambda (word) (if (equal word old) new word)) tags) #'equal)))

(defun techo-tags-shown (word)
  "Return WORD with each character the lists refuse as its code point: <U+200B>.
Most of them cannot be seen.  Pure."
  (mapconcat (lambda (char)
               (if (techo-tags-refused-char char) (format "<U+%04X>" char) (string char)))
             word ""))

(defun techo-tags-refused-words (refused)
  "Return why REFUSED, as `techo-tags-refused-word' gives it, is, in words.
The word, and the character and its class, or what else it is.  Pure."
  (let ((reason (plist-get refused :reason)) (char (plist-get refused :char)))
    (format "its tag \"%s\" %s" (techo-tags-shown (plist-get refused :word))
            (pcase reason
              ('blank "is empty, or only spaces")
              ('too-long (format "is more than %d characters" techo-tags-typed-most))
              ('stored-too-long (format "is more than %d characters once stored"
                                        techo-tags-stored-most))
              (_ (format "holds U+%04X, %s" char
                         (pcase reason
                           ('control "a control character")
                           ('line-break "a line or paragraph separator")
                           ('noncharacter "which is no character")
                           ('invisible "an invisible character")
                           ('private-use "a private-use character"))))))))

;;;; A node's tags, and the merge

(defun techo-tags--set (words)
  "Return WORDS, a list, sorted and without duplicates, as a vector.  Pure."
  (vconcat (sort (delete-dups (copy-sequence words)) #'string<)))

(defun techo-tags--judged (tags known ack &optional forms)
  "Return each of TAGS, raw words, as `techo-tags-classify' judges it by KNOWN.
ACK, (RAW . STORED), is an acknowledgment: when TAGS are RAW as a set,
they are STORED's words, all proven.  It proves no other set, for it
does not say which word is stored as which.  FORMS as
`techo-tags-classify' takes them.  Pure."
  (if (and ack (equal (techo-tags--set (append tags nil))
                      (techo-tags--set (append (car ack) nil))))
      (mapcar (lambda (tag) (cons 'proven tag)) (cdr ack))
    (mapcar (lambda (tag)
              (let ((judged (techo-tags-classify tag known forms)))
                ;; The lists hold nothing back here: the server judges
                ;; a word they refuse, as one that is not proven.
                (if (eq (car judged) 'proven) judged (cons 'unproven tag))))
            tags)))

(defun techo-tags-stored (tags known &optional ack)
  "Return TAGS, a vector of raw words, as stored, as far as that is proven.
A vector, sorted, without duplicates: each proven word is its stored
form, any other as typed.  KNOWN is a list of the server's stored
tags; ACK an acknowledgment (`techo-tags--judged').  Pure."
  (techo-tags--set (mapcar #'cdr (techo-tags--judged tags known ack))))

(defun techo-tags-merge (base local remote &optional ack known forms)
  "Merge a node's tags by name: LOCAL and REMOTE, both made from BASE.
BASE and REMOTE are vectors of stored tags, BASE nil when it is not
known.  LOCAL is a vector of raw words, or `:keep' when the file has no
tags line.  ACK is the acknowledgment of raw words the server stored
\(RAW . STORED).  KNOWN is a sequence of other stored tags of the
account.  FORMS is an alist (RAW . STORED) of what the server said it
stores words as (slice M4a4), which proves them: a word whose form is
known is merged by rule 3.  The rules are tags.md's, \"When a tag
difference goes to review\", as the model's `reconcile':

1. LOCAL `:keep': (:tags :keep).  The server keeps its own.
2. BASE not known: (:review no-base).
3. Every word of LOCAL proven: (:tags TAGS), a base name gone where
   either side took it off, and every addition of either side.
4. A word not proven, and REMOTE holds every base name: (:tags TAGS),
   LOCAL's words, the proven as stored and the rest as typed, with
   REMOTE's additions.  It is the merge by name whatever the server
   stores those words as.
5. A word not proven, and REMOTE took a base name off: (:review
   unproven WORD...).  A word may be stored as that name, and then it
   decides whether the name comes back.

More than `techo-tags-most' tags to send are (:review too-many COUNT),
never cut.  TAGS is a sorted vector.  Pure."
  (cond
   ((eq local :keep) (list :tags :keep))
   ((null base) (list :review 'no-base))
   (t
    (let* ((judged (techo-tags--judged local (append base remote known nil) ack forms))
           (words (mapcar #'cdr judged))
           (unproven (mapcar #'cdr (seq-remove (lambda (j) (eq (car j) 'proven)) judged)))
           (removed (seq-difference base remote))
           (added (seq-difference remote base)))
      (if (and unproven removed)
          (cons :review (cons 'unproven unproven))
        ;; Rules 3 and 4: with a word not proven, `removed' is empty.
        (let ((tags (techo-tags--set (append (seq-difference words removed) added))))
          (if (> (length tags) techo-tags-most)
              (list :review 'too-many (length tags))
            (list :tags tags))))))))

;;;; Asking the server (slice M4a4)

;; The guide, "Ask what a tag would be stored as": a request holds at
;; most 50 words and 16 KiB; `stored' has one entry for each word, in
;; order, its stored form or a null; a stored form may be kept for as
;; long as one likes, a null holds only for now.

(defconst techo-tags-ask-most 50
  "The most words one request may ask about.")

(defconst techo-tags-ask-bytes-most 16384
  "The most bytes the body of a request that asks may take: the guide's 16 KiB.")

(defconst techo-tags-forms-most 1000
  "The most stored forms kept, the oldest dropped first (decision A5).")

(defun techo-tags-unproven (tags known &optional ack forms)
  "Return the words of TAGS whose stored form is not proven, a list.
TAGS as `techo-tags-refused-word' takes them; KNOWN a sequence of
stored tags, ACK an acknowledgment and FORMS as `techo-tags-merge'
takes them.  Pure."
  (and (vectorp tags)
       (mapcar #'cdr (seq-remove (lambda (judged) (eq (car judged) 'proven))
                                 (techo-tags--judged tags (append known nil) ack forms)))))

(defun techo-tags-askable-p (word)
  "Return non-nil when the server can be asked for the stored form of WORD.
Not a word too long to be a tag, nor one JSON cannot hold: half a
surrogate pair, or a raw byte, refuses the whole request, the other
words' too.  Pure."
  (and (<= (length word) techo-tags-typed-most)
       (cl-every (lambda (char) (and (<= char #x10ffff) (not (<= #xd800 char #xdfff)))) word)))

(defun techo-tags-ask-object (words)
  "Return the JSON object that asks what WORDS, a list, are stored as.  Pure."
  `((tags . ,(vconcat words))))

(defun techo-tags-batches (words)
  "Return WORDS, a list, cut into the lists each request asks about, in order.
Each request is within `techo-tags-ask-most' words and
`techo-tags-ask-bytes-most' bytes as encoded.  Each word is one that
can be asked (`techo-tags-askable-p'), so it fits a request.  Pure."
  (let ((empty (string-bytes (json-serialize (techo-tags-ask-object nil))))
        (batches nil) (batch nil) (bytes 0))
    (dolist (word words)
      ;; Its JSON, and the comma after it.
      (let ((size (1+ (string-bytes (json-serialize word)))))
        (when (and batch (or (>= (length batch) techo-tags-ask-most)
                             (> (+ empty bytes size -1) techo-tags-ask-bytes-most)))
          (push (nreverse batch) batches)
          (setq batch nil bytes 0))
        (push word batch)
        (setq bytes (+ bytes size))))
    (when batch (push (nreverse batch) batches))
    (nreverse batches)))

(defun techo-tags-answered (words stored)
  "Return STORED, the server's answer about WORDS, a list, matched to them.
An alist (WORD . FORM), FORM nil for a null: the server would refuse
the word now.  Nil, no answer at all, unless STORED is a vector of one
entry for each word, each text or `:null'.  Pure."
  (and (vectorp stored) (= (length stored) (length words))
       (cl-every (lambda (form) (or (stringp form) (eq form :null))) stored)
       (cl-mapcar (lambda (word form) (cons word (and (stringp form) form)))
                  words (append stored nil))))

(defun techo-tags-forms-kept (forms answered)
  "Return FORMS, an alist (RAW . STORED), with ANSWERED's stored forms first.
ANSWERED as `techo-tags-answered' gives it: a word with no form is not
kept.  A word is there once, and at most `techo-tags-forms-most' are,
the oldest dropped.  Pure."
  (let ((new (seq-filter #'cdr answered)))
    (seq-take (append new (seq-remove (lambda (form) (assoc (car form) new)) forms))
              techo-tags-forms-most)))

(defun techo-tags-learnt (words forms account)
  "Return the stored form the server showed of WORDS, a list: (RAW . STORED)...
FORMS are the stored forms it gave.  ACCOUNT is the account's tags as
last read, (TAG . COUNT) each: a word in it is a stored tag, and that
is stored as itself.  Any other word is left out.  Pure."
  (delq nil (mapcar (lambda (word)
                      (or (assoc word forms) (and (assoc word account) (cons word word))))
                    words)))

(defun techo-tags-page (json)
  "Return JSON, a page of the account's tags, as (:tags TAGS :next NEXT), or nil.
TAGS is ((TAG . COUNT) ...), a count of 1000 meaning 1,000 or more;
NEXT the tag to read after, nil on the last page.  Nil when JSON is no
such page, whichever part is not.  Pure."
  (let ((items (alist-get 'items json)) (next (alist-get 'next json)))
    (and (vectorp items)
         (or (eq next :null) (and (stringp next) (not (string-empty-p next))))
         (cl-every (lambda (item)
                     (and (consp item) (stringp (alist-get 'tag item))
                          (natnump (alist-get 'count item))))
                   items)
         (list :tags (mapcar (lambda (item) (cons (alist-get 'tag item) (alist-get 'count item)))
                             items)
               :next (and (stringp next) next)))))

(defun techo-tags-candidates (account held)
  "Return the tags to offer a person, each once, sorted: a list (TAG . COUNT).
ACCOUNT is the account's as last read, (TAG . COUNT) each; HELD a list
of the stored tags, vectors, of the nodes held here.  COUNT is nil for
a tag only a node here shows.  A hint: any tag may be typed.  Pure."
  (let ((tags (copy-sequence account)) (seen (make-hash-table :test #'equal)))
    (dolist (tag account) (puthash (car tag) t seen))
    (dolist (tag (apply #'append (mapcar (lambda (some) (append some nil)) held)))
      (unless (gethash tag seen)
        (puthash tag t seen)
        (push (list tag) tags)))
    (sort tags (lambda (a b) (string< (car a) (car b))))))

;;;; The tag editor's decisions (slice M4a5)

(defun techo-tags--stored-alike-p (a b forms)
  "Return non-nil when A and B, raw words, are one tag, as far as is proven.
The same word, or two whose stored forms are known and equal.  FORMS
as `techo-tags-classify' takes them.  Pure."
  (or (equal a b)
      ;; A stored form is stored as itself.
      (let* ((stored (mapcar #'cdr forms))
             (x (techo-tags-classify a stored forms)) (y (techo-tags-classify b stored forms)))
        (and (eq (car x) 'proven) (eq (car y) 'proven) (equal (cdr x) (cdr y))))))

(defun techo-tags-toggled (tags word &optional forms)
  "Return TAGS, a vector of raw words, with WORD, one a person chose, out or in.
\(:tags NEW :out WORDS) when TAGS hold it, WORDS each that is the same
tag: `Work' is `work'.  Else (:tags NEW :in WORD), WORD last.  Every
other word stays as typed, in its place.  FORMS, an alist (RAW .
STORED), proves more words.  Pure."
  (let ((out (seq-filter (lambda (tag) (techo-tags--stored-alike-p tag word forms)) tags)))
    (if out
        (list :tags (vconcat (seq-remove (lambda (tag) (member tag out)) tags)) :out out)
      (list :tags (vconcat tags (list word)) :in word))))

(defun techo-tags-refused-offer (word held)
  "Return what a person is offered for WORD, one Techo refuses: a list of ways.
\(strip . STRIPPED), WORD without U+FE0F, only where that mends it;
\(typed), keep it as typed, unless no file's line may hold it, for it
is too long; (drop), take it out, only when HELD, the node has it; and
\(leave), change nothing.  Pure."
  (let ((stripped (techo-tags-strip-fe0f word)))
    `(,@(and stripped (list (cons 'strip stripped)))
      ,@(and (<= (length word) techo-tags-typed-most) '((typed)))
      ,@(and held '((drop)))
      (leave))))

(defun techo-tags-key-command (shape heading node)
  "Return whose tags the tags key is for at a place, `techo' or `org' (T5).
SHAPE is its file's: `file', one node, `headings', a node for each
managed heading, or nil, not synced.  HEADING is where the innermost
heading around the place starts, nil before the first; NODE where the
innermost managed one does, nil outside every one.  Techo's are a
file's before its first heading, and a managed heading's own; a
heading inside a node is that node's prose.  Pure."
  (pcase shape
    ('file (if heading 'org 'techo))
    ('headings (if (and heading (eql heading node)) 'techo 'org))
    (_ 'org)))

(provide 'techo-tags)

;;; techo-tags.el ends here
