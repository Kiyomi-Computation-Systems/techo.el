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
;; And the command that renames or removes a tag across the account
;; (slice M4a6): its record, and `techo-tags-bulk-step', which takes one
;; event on it.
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

;;;; The bulk command: a tag renamed or removed across the account (slice M4a6)

;; The design is tags.md's, "The bulk command"; its model is
;; `.plans/check-tag-bulk.py'.  One command is one record, and
;; `techo-tags-bulk-step' takes one event on it: the record as it was,
;; an event and its data in; the next record and what the shell is to do
;; out.  The shell keeps the record in the store, sends the call, reads
;; the answer and tells the person; nothing here does.
;;
;; The record, a plist of plain data:
;;
;;   :kind      `rename' or `remove'
;;   :from :to  the names, as typed, sent so on every call; `:to' nil
;;              for a removal
;;   :seq       its place in the queue of steps, the client's step counter,
;;              which the shell moves on as for a step: no two commands
;;              share one, and it is the command's name to an answer
;;   :phase     one of `techo-tags-bulk-phases'
;;   :token     the live call's, while calling; else nil
;;   :tokens    the calls made so far; a call's token is its number
;;   :sends     the calls since the person last resumed
;;   :budget    the most `:sends' may be
;;   :owed      a carrier landed while this call was out: its answer
;;              cannot finish the loop
;;   :taken     a live call was answered 200: the server takes the names,
;;              and the saves here were rewritten in that commit
;;   :changed :left      the last counts, shown and never summed
;;   :status :code       the last answer that did not count, else nil
;;   :why       why it is stalled or refused, a symbol
;;   :unanswered  some call sent got no answer that rules out its running
;;              later: none came, or one that is not Techo's word
;;   :carriers  the IDs of the requests still watched, once finished
;;   :finishes  how often the loop finished: each sweep finishes it again
;;   :goal      how far the feed must come, by a page asked since then
;;   :fed       it has come that far
;;
;; An event, and its data, a plist:
;;
;;   issue      :kind :from :to :seq; :count, the nodes the account's
;;              tags show for `:from', nil when not known; :typed,
;;              the person sends a refused `:to' as typed.  RECORD is nil
;;   dispatch   :work, as `techo-tags-bulk-barrier' takes it: a chance
;;              to send; :earlier, the command that goes before this
;;              one, `techo-tags-bulk-earlier''s, or nil; and :syncing,
;;              non-nil while a sync is due, when no call goes
;;   answer     :command and :token, the call's; :answer,
;;              `techo-tags-bulk-answer''s, a timeout too; :synced, the
;;              mark the client is synced to NOW, not when the call went;
;;              :syncing, non-nil while a sync is due; :requests, every
;;              request of ours recorded now and not settled, frozen or
;;              given up, (RID TAGS) each
;;   restart    the store was opened again
;;   resume     the person's; and cancel, the person's
;;   settled    :rid :tags, a request of ours whose fate is known; and
;;              :applied, whether it landed.  Every command takes it
;;   feed       a page taken: :command, the record's `:seq', and :asked,
;;              its `:finishes', both when the page was asked for;
;;              :latest, its `latest.seq'; :through, how far the feed is
;;              taken now; :mark, the page's; :synced and :syncing, as
;;              for an answer
;;
;; The shell's duties, which the core cannot see to:
;;
;; - No `dispatch' while the client-wide wait is on: time offline would
;;   spend the budget.
;; - `:latest' and `:through' are of one database.  After a restore the
;;   feed's place is the new database's, never the old one's.
;;
;; `issue', `answer' and `settled' also take :known, stored tags, and
;; :forms, (RAW . STORED), which prove words.
;;
;; What the shell is to do, a list, in the commit of the record or after:
;;
;;   (call :command :token :method :path :object :mark last-sync)   send
;;              it, :command and :token to come back with its answer: with
;;              the mark of the last sync, no `If-Match', and no request
;;              ID, which the guide refuses here
;;   (rewrite)  in this commit: the server took the names
;;              (`techo-tags-bulk-rewritten')
;;   (wait)     let the client-wide wait pass before the next dispatch
;;   (poll restored)     sync with the restored database before it
;;   (poll finished)     ask the feed what changed
;;   (tell WHAT . MORE)  the person (`techo-tags-bulk-words')
;;   (ended)    drop the record

(define-error 'techo-tags-bulk-error "Techo bulk tag command error")

(defconst techo-tags-bulk-phases
  '(waiting ready calling stalled finished refused cancelled)
  "The phases of a bulk command.")

(defconst techo-tags-bulk-budget-least 50
  "The fewest calls a command may make between the person's resumes (A2).")

(defconst techo-tags-bulk-call-most 500
  "The most nodes one call changes, by the guide; it may change fewer.")

(defun techo-tags-bulk--put (record &rest pairs)
  "Return a copy of RECORD with PAIRS, KEY VALUE..., put in it.  Pure."
  (let ((out (copy-sequence record)))
    (while pairs
      (setq out (plist-put out (pop pairs) (pop pairs))))
    out))

(defun techo-tags-bulk--given (data key)
  "Return KEY of DATA, an event's; signal when DATA does not have it.
What was left out is not nothing: no request, or no work, is said.
Pure."
  (if (plist-member data key)
      (plist-get data key)
    (signal 'techo-tags-bulk-error (list 'not-given key))))

(defun techo-tags-bulk--did (record &rest effects)
  "Return a step: the next RECORD, and EFFECTS, what the shell is to do.  Pure."
  (list :record record :effects effects))

(defun techo-tags-bulk-budget (count)
  "Return the budget of a command on COUNT nodes, between resumes (A2).
COUNT nil is not known.  Twice what it asks for, and never fewer than
`techo-tags-bulk-budget-least'.  Pure."
  (max techo-tags-bulk-budget-least
       (* 2 (ceiling (or count 0) techo-tags-bulk-call-most))))

;;; Words and the old name

(defun techo-tags-bulk--proof (known forms)
  "Return FORMS, (RAW . STORED) each, with KNOWN, stored tags, as themselves.
Pure."
  (append (mapcar (lambda (tag) (cons tag tag)) known) forms))

(defun techo-tags-bulk--may-be-p (word name proof)
  "Return non-nil unless WORD and NAME are proven to be two tags.
PROOF is `techo-tags-bulk--proof''s.  Pure."
  (let ((stored (mapcar #'cdr proof)))
    (or (techo-tags--stored-alike-p word name proof)
        (not (eq (car (techo-tags-classify word stored proof)) 'proven))
        (not (eq (car (techo-tags-classify name stored proof)) 'proven)))))

(defun techo-tags-bulk-carrier-p (record tags &optional known forms)
  "Return non-nil when a request with TAGS may carry RECORD's old name.
TAGS are its raw words, a vector, or nil or `:keep' when it sends none.
A word not proven to be another tag may be stored as the old name, so
it carries it: a needless call is cheaper than the name left behind.
KNOWN are stored tags, FORMS (RAW . STORED), which prove words.  Pure."
  (let ((proof (techo-tags-bulk--proof known forms)))
    (and (vectorp tags)
         (seq-some (lambda (word) (techo-tags-bulk--may-be-p word (plist-get record :from) proof))
                   tags))))

(defun techo-tags-bulk-rewritten (record tags base &optional known forms)
  "Return TAGS, a save's raw words, with RECORD's old name replaced, or nil.
The new name, as typed, goes in its place, or nothing for a removal.
Only a word proven to be the old name is replaced, and only where BASE,
the node's stored tags or nil for a create, lacks it: one BASE has is
the server's to change.  Nil when nothing is replaced.  KNOWN and FORMS
prove words.  For a save once `:taken', never for a request already
frozen.  Pure."
  (let* ((from (plist-get record :from)) (proof (techo-tags-bulk--proof known forms))
         (old-p (lambda (word) (techo-tags--stored-alike-p word from proof))))
    (when (and (vectorp tags) (seq-some old-p tags) (not (seq-some old-p base)))
      (if (eq (plist-get record :kind) 'remove)
          (vconcat (seq-remove old-p tags))
        (vconcat (seq-uniq (mapcar (lambda (word)
                                     (if (funcall old-p word) (plist-get record :to) word))
                                   tags)
                           #'equal))))))

(defun techo-tags-bulk-mark (record &optional known forms)
  "Return the mark for a save to follow RECORD, a command with a live 200.
\(:seq :kind :from :to :forms): all that `techo-tags-bulk-rewritten' reads.
FORMS are cut to those that prove a word the old name, KNOWN among
them, so the mark says the same once RECORD is gone and the proof has
changed.  Pure; slice M4a8."
  (let* ((proof (techo-tags-bulk--proof known forms)) (from (plist-get record :from))
         (stored (techo-tags-classify from (mapcar #'cdr proof) proof)))
    (list :seq (plist-get record :seq) :kind (plist-get record :kind)
          :from from :to (plist-get record :to)
          :forms (and (eq (car stored) 'proven)
                      (seq-uniq (seq-filter (lambda (form) (equal (cdr form) (cdr stored)))
                                            proof))))))

(defun techo-tags-bulk-marked (marks tags base &optional ack)
  "Return TAGS, a save's, with every rename set on it followed; or nil.
MARKS are `techo-tags-bulk-mark''s, applied all at once in the order
set.  BASE and TAGS as `techo-tags-bulk-rewritten' takes them; ACK is
what the server took TAGS as, as `techo-tags-stored' takes it: a word
it covers is there already, and is not added.  Nil when they change
nothing in all, as a rename and its reverse do: MARKS are then of no
more use.  Pure; slice M4a8."
  (when (and marks (vectorp tags))
    (let ((new tags) (sent (techo-tags-stored tags (append base nil) ack)))
      (dolist (mark marks)
        (cl-flet ((made (tags) (techo-tags-bulk-rewritten mark (vconcat tags) base nil
                                                          (plist-get mark :forms))))
          (when-let* ((stored (made sent)) (raw (made new)))
            (setq sent stored new raw))))
      (and (not (equal new tags)) new))))

;;; The barrier

(defun techo-tags-bulk-barrier (record work)
  "Return the ID of a node of WORK that RECORD's first call waits for, or nil.
WORK has one entry for each node with steps not yet answered: (:id ID
:seq SEQ :state STATE :eligible BOOL), SEQ the place in the queue of
its first such step, STATE as the queue's table names it, and
`:eligible', read for `idle' alone, whether a step of it may go with
nothing the person does.  A node holds the call when that step was
queued before the command and it can still move: a request or a
recovery's read is out, or it is eligible.  One refused, in review or
stalled holds nothing.  An entry without a field read here stops the
step.  Pure."
  (cl-loop for node in work
           for id = (or (techo-tags-bulk--given node :id)
                        (signal 'techo-tags-bulk-error (list 'not-given :id)))
           for seq = (techo-tags-bulk--given node :seq)
           for state = (techo-tags-bulk--given node :state)
           for moves = (pcase state
                         ((or 'out 'read 'look) t)
                         ('idle (techo-tags-bulk--given node :eligible))
                         ((or 'none 'refused 'review 'stalled 'watch 'dead 'purged 'stopped) nil)
                         (_ (signal 'techo-tags-bulk-error (list 'no-such-state state))))
           unless (natnump seq) do (signal 'techo-tags-bulk-error (list 'no-such-seq seq))
           when (and moves (< seq (plist-get record :seq)))
           return id))

(defun techo-tags-bulk-earlier (record records)
  "Return the first of RECORDS, all the commands, RECORD must wait for, or nil.
One issued before it that may call again: not ended, refused or
cancelled.  Its sweep, come after RECORD's calls, could give back the
name RECORD took off.  Pure."
  (car (sort (seq-filter (lambda (other)
                           (and (< (plist-get other :seq) (plist-get record :seq))
                                (not (memq (plist-get other :phase) '(refused cancelled)))
                                (not (techo-tags-bulk-ended-p other))))
                         records)
             (lambda (a b) (< (plist-get a :seq) (plist-get b :seq))))))

;;; An answer

(defun techo-tags-bulk-answer (kind status json shown)
  "Return the answer to a call of KIND, `rename' or `remove', decoded.
STATUS is its HTTP status, nil for no answer at all; JSON its body, as
an alist, or anything else; SHOWN the restore mark it shows, or nil.
Return (:outcome WHAT :status STATUS :code CODE :mark SHOWN :may-run
MAY :changed N :left N), WHAT one of

- `counted', a 200 with its counts;
- `again', no answer, a 200 that counts nothing, any 5xx or a 429: the
  call may have run, and the same one is safe to send again;
- `restored', a 412 `restored';
- `refused', a 400 or a 413;
- `unauthorized', a 401;
- `no-route', a 404 or a 405, a Techo without these routes;
- `unexpected', any other.

A 4xx without a code is not Techo's word (the guide, \"Errors\"): it is
`unexpected', which the person may resume from, never `refused'.  MAY
is non-nil unless the answer rules out that the call runs later.
Whether the answer counts at all is the step's to say, by the mark the
client is synced to when it is taken.  Pure."
  (let* ((json (and (consp json) json))
         (code (let ((code (alist-get 'code json)))
                 (and (stringp code) (not (string-empty-p code)) code)))
         (changed (alist-get (if (eq kind 'remove) 'removed 'renamed) json))
         (left (alist-get 'left json))
         (outcome
          (cond ((null status) 'again)
                ((eql status 200) (if (and (natnump changed) (natnump left)) 'counted 'again))
                ((or (= status 429) (<= 500 status 599)) 'again)
                ((eql status 401) 'unauthorized)
                ((and code (memql status '(400 413))) 'refused)
                ((and code (memql status '(404 405))) 'no-route)
                ((and (eql status 412) (equal code "restored")) 'restored)
                (t 'unexpected))))
    (append (list :outcome outcome :status status :code code :mark shown
                  :may-run (not (or (eq outcome 'counted)
                                    (and code (or (<= 400 status 499) (= status 503))))))
            (and (eq outcome 'counted) (list :changed changed :left left)))))

;;; The step

(defun techo-tags-bulk--issue (data)
  "Take the person's command, DATA the event's: its record, or why there is none.
Pure."
  (let* ((kind (plist-get data :kind)) (from (plist-get data :from))
         (to (and (eq kind 'rename) (plist-get data :to)))
         (seq (techo-tags-bulk--given data :seq))
         (proof (techo-tags-bulk--proof (plist-get data :known) (plist-get data :forms)))
         (names (if (eq kind 'rename) (list from to) (list from)))
         (unsendable (progn (mapc #'techo-tags--check-word names)
                            (seq-find (lambda (name) (not (techo-tags-askable-p name))) names)))
         (refused (and to (not (plist-get data :typed))
                       (techo-tags-refused-word (vector to) (mapcar #'car proof)))))
    (cond
     (unsendable
      (techo-tags-bulk--did nil (list 'tell 'not-issued :reason 'unsendable :word unsendable)))
     (refused
      (techo-tags-bulk--did nil (list 'tell 'not-issued :reason 'refused-word :refused refused)))
     ((and to (techo-tags--stored-alike-p from to proof))
      (techo-tags-bulk--did nil (list 'tell 'not-issued :reason 'same-tag)))
     (t (techo-tags-bulk--did
         (list :kind kind :from from :to to :seq seq :phase 'waiting :token nil :tokens 0 :sends 0
               :budget (techo-tags-bulk-budget (plist-get data :count))
               :owed nil :taken nil :changed nil :left nil :status nil :code nil :why nil :unanswered nil
               :carriers nil :finishes 0 :goal nil :fed nil))))))

(defun techo-tags-bulk--dispatch (record data)
  "Take a chance to send RECORD's next call, DATA the event's.
Each waits for the command before it, `:earlier', and for a sync that is
due; only the first for the work queued before it.  Pure."
  (let ((phase (plist-get record :phase)))
    (cond
     ((or (not (memq phase '(waiting ready)))
          (techo-tags-bulk--given data :syncing)
          (techo-tags-bulk--given data :earlier)
          (and (eq phase 'waiting)
               (techo-tags-bulk-barrier record (techo-tags-bulk--given data :work))))
      (techo-tags-bulk--did record))
     ((>= (plist-get record :sends) (plist-get record :budget))
      (techo-tags-bulk--did (techo-tags-bulk--put record :phase 'stalled :why 'budget)
                            '(tell stalled)))
     (t
      (let ((token (1+ (plist-get record :tokens))) (from (plist-get record :from)))
        (techo-tags-bulk--did
         ;; It runs after every landing known by now, so it owes no sweep.
         (techo-tags-bulk--put record :phase 'calling :token token :tokens token :owed nil
                               :sends (1+ (plist-get record :sends)))
         (append (list 'call :command (plist-get record :seq) :token token :method "POST")
                 (if (eq (plist-get record :kind) 'remove)
                     (list :path "/v1/tags/remove" :object `((tag . ,from)))
                   (list :path "/v1/tags/rename"
                         :object `((from . ,from) (to . ,(plist-get record :to)))))
                 (list :mark 'last-sync))))))))

(defun techo-tags-bulk--counted (record answer data)
  "Take ANSWER, a live 200 with its counts, on RECORD, DATA the event's.
Finished only with none left and no sweep owed.  Pure."
  (let* ((rewrite (and (not (plist-get record :taken)) '((rewrite))))
         (left (plist-get answer :left))
         (more (or (> left 0) (plist-get record :owed)))
         (record (techo-tags-bulk--put record :token nil :owed nil :taken t :status nil :code nil
                                       :changed (plist-get answer :changed) :left left)))
    (if more
        (apply #'techo-tags-bulk--did (techo-tags-bulk--put record :phase 'ready) rewrite)
      (let ((carriers (seq-filter (lambda (request)
                                    (techo-tags-bulk-carrier-p record (cadr request)
                                                               (plist-get data :known)
                                                               (plist-get data :forms)))
                                  (techo-tags-bulk--given data :requests))))
        (apply #'techo-tags-bulk--did
               (techo-tags-bulk--put record :phase 'finished :carriers (mapcar #'car carriers)
                                     :finishes (1+ (plist-get record :finishes))
                                     :goal nil :fed nil)
               (append rewrite '((tell finished) (poll finished))))))))

(defun techo-tags-bulk--set-aside-p (mark data)
  "Return non-nil when an answer of MARK, taken with DATA, settles nothing.
A sync is due, or MARK is not the one the client is synced to now: a
database since replaced may have made it.  Pure."
  (let ((synced (techo-tags-bulk--given data :synced)))
    (or (techo-tags-bulk--given data :syncing)
        (and mark synced (not (equal mark synced))))))

(defun techo-tags-bulk--answered (record data)
  "Take the answer in DATA, the event's, on RECORD.
Only its own live call's moves it: a retired call's says nothing of the
calls after it, and another command's nothing at all.  Pure."
  (if (not (and (eql (techo-tags-bulk--given data :command) (plist-get record :seq))
                (eq (plist-get record :phase) 'calling)
                (eql (techo-tags-bulk--given data :token) (plist-get record :token))))
      (techo-tags-bulk--did record)
    (let* ((answer (techo-tags-bulk--given data :answer)) (status (plist-get answer :status))
           (outcome (if (techo-tags-bulk--set-aside-p (plist-get answer :mark) data) 'restored
                      (plist-get answer :outcome)))
           (record (if (plist-get answer :may-run) (techo-tags-bulk--put record :unanswered t)
                     record))
           (said (list :token nil :status status :code (plist-get answer :code))))
      (cl-flet ((next (phase why effect)
                  (techo-tags-bulk--did
                   (apply #'techo-tags-bulk--put record :phase phase :why why said) effect)))
        (pcase-exhaustive outcome
          ('counted (techo-tags-bulk--counted record answer data))
          ('again (next 'ready nil '(wait)))
          ('restored (next 'ready nil '(poll restored)))
          ('refused (next 'refused (if (eql status 413) 'too-large 'refused) '(tell refused)))
          ((or 'unauthorized 'no-route 'unexpected) (next 'stalled outcome '(tell stalled))))))))

(defun techo-tags-bulk-ended-p (record)
  "Return non-nil when RECORD may be dropped: finished, with nothing to watch.
Every carrier's request is settled, and the feed is past the last call.
A refused or a cancelled one is never ended here: it does nothing more,
and is the shell's to drop once the person was told.  Pure."
  (and (eq (plist-get record :phase) 'finished)
       (null (plist-get record :carriers))
       (plist-get record :fed)))

(defun techo-tags-bulk--watched (record)
  "Return the step to RECORD, finished, with its end when it has come.  Pure."
  (if (techo-tags-bulk-ended-p record)
      (techo-tags-bulk--did record '(ended))
    (techo-tags-bulk--did record)))

(defun techo-tags-bulk--settled (record data)
  "Take on RECORD that a request of ours has its fate known, DATA the event's.
A carrier's landing owes one more call, unless one is still to go: the
call out may have run before it, and a finished loop calls again.  A
request made after the loop finished is no carrier.  Pure."
  (let ((rid (techo-tags-bulk--given data :rid)) (applied (techo-tags-bulk--given data :applied))
        (carriers (plist-get record :carriers)))
    (pcase (plist-get record :phase)
      ((and 'calling
            (guard (and applied (techo-tags-bulk-carrier-p
                                 record (techo-tags-bulk--given data :tags)
                                 (plist-get data :known) (plist-get data :forms)))))
       (techo-tags-bulk--did (if (plist-get record :owed) record
                               (techo-tags-bulk--put record :owed t))))
      ((and 'finished (guard (member rid carriers)))
       (let ((record (techo-tags-bulk--put record :carriers (remove rid carriers))))
         (if applied
             (techo-tags-bulk--did (techo-tags-bulk--put record :phase 'ready))
           (techo-tags-bulk--watched record))))
      (_ (techo-tags-bulk--did record)))))

(defun techo-tags-bulk--feed (record data)
  "Take a page of the feed on RECORD, DATA the event's.
A page asked for another command, or before the loop last finished,
proves nothing; nor does one of a database the client is not synced to,
or whose end is behind the feed's place, which is then another's.  The
goal is the least `latest.seq' of those asked since: each saw every
change of the last call, and a restored database has an end of its own.
Pure."
  (if (not (and (eql (techo-tags-bulk--given data :command) (plist-get record :seq))
                (eq (plist-get record :phase) 'finished) (not (plist-get record :fed))
                (eql (techo-tags-bulk--given data :asked) (plist-get record :finishes))
                (equal (techo-tags-bulk--given data :mark) (techo-tags-bulk--given data :synced))
                (not (techo-tags-bulk--given data :syncing))
                (<= (techo-tags-bulk--given data :through) (techo-tags-bulk--given data :latest))))
      (techo-tags-bulk--did record)
    (let* ((latest (plist-get data :latest))
           (goal (min latest (or (plist-get record :goal) latest))))
      (techo-tags-bulk--watched
       (techo-tags-bulk--put record :goal goal :fed (>= (plist-get data :through) goal))))))

(defun techo-tags-bulk-step (record event &optional data)
  "Take EVENT, with DATA, a plist, on RECORD, a bulk command's, or nil for `issue'.
Return (:record NEXT :effects EFFECTS); RECORD itself when nothing
changed.  The record, the events and the effects are described above,
at the head of this section.  Pure."
  (unless (eq (null record) (eq event 'issue))
    (signal 'techo-tags-bulk-error (list 'no-such-step event)))
  (let ((phase (plist-get record :phase)))
    (pcase event
      ('issue (techo-tags-bulk--issue data))
      ('dispatch (techo-tags-bulk--dispatch record data))
      ('answer (techo-tags-bulk--answered record data))
      ;; The call out is retired, and called again; the count stays.
      ('restart (techo-tags-bulk--did
                 (if (eq phase 'calling)
                     (techo-tags-bulk--put record :phase 'ready :token nil :unanswered t)
                   record)))
      ('resume (if (eq phase 'stalled)
                   (techo-tags-bulk--did
                    (techo-tags-bulk--put record :phase 'ready :sends 0 :why nil))
                 (techo-tags-bulk--did record '(tell not-stalled))))
      ('cancel (if (memq phase '(refused cancelled))
                   (techo-tags-bulk--did record '(tell not-cancellable))
                 (techo-tags-bulk--did
                  (techo-tags-bulk--put record :phase 'cancelled :token nil :why nil
                                        :unanswered (or (eq phase 'calling)
                                                        (plist-get record :unanswered)))
                  '(tell cancelled))))
      ('settled (techo-tags-bulk--settled record data))
      ('feed (techo-tags-bulk--feed record data))
      (_ (signal 'techo-tags-bulk-error (list 'no-such-event event))))))

;;; In words

(defun techo-tags-bulk--name-words (record)
  "Return what RECORD does, in words.  Pure."
  (if (eq (plist-get record :kind) 'remove)
      (format "Removing the tag \"%s\"" (techo-tags-shown (plist-get record :from)))
    (format "Renaming the tag \"%s\" to \"%s\"" (techo-tags-shown (plist-get record :from))
            (techo-tags-shown (plist-get record :to)))))

(defun techo-tags-bulk--earlier-words (earlier)
  "Return what a command that waits for EARLIER, the one before it, waits for.
And the way out, where EARLIER may never end by itself.  Pure."
  (format "waiting for an earlier command to end (%s)%s" (techo-tags-bulk--name-words earlier)
          (cond ((eq (plist-get earlier :phase) 'stalled) ", which is stopped: resume or cancel that one")
                ((and (eq (plist-get earlier :phase) 'finished) (plist-get earlier :carriers))
                 ", which waits to learn if an edit sent before it was saved: cancel that one to \
go on without knowing")
                (t ""))))

(defun techo-tags-bulk--phase-words (record earlier)
  "Return where RECORD stands, in words; EARLIER the command it waits for.
Pure."
  (let ((said (string-join (delq nil (list (and (plist-get record :status)
                                                (number-to-string (plist-get record :status)))
                                           (plist-get record :code)))
                           " "))
        (left (plist-get record :left))
        (late (if (plist-get record :unanswered) "; a call already sent may still change nodes" "")))
    (pcase-exhaustive (plist-get record :phase)
      ((and (or 'waiting 'ready) (guard earlier)) (techo-tags-bulk--earlier-words earlier))
      ('waiting "waiting for the edits made before it")
      ((or 'ready 'calling)
       (if left (format "under way, %d node%s left" left (if (= left 1) "" "s")) "under way"))
      ('finished "done; Techo says no node is left with it")
      ('refused (concat (format "Techo refused it (%s); nothing more is sent" said) late
                        (and (plist-get record :taken)
                             "; what was changed before that stays changed, on the server and here")))
      ('cancelled
       (concat "cancelled: nothing more is sent" late
               "; what was changed already stays changed, on the server and here"))
      ('stalled
       (pcase-exhaustive (plist-get record :why)
         ('budget (format "stopped after %d calls%s%s; resume it to go on" (plist-get record :sends)
                          (if left (format ", %d left" left) "")
                          (if (equal said "") "" (format " (the last answer was %s)" said))))
         ('unauthorized (format "stopped (%s): log in, then resume it" said))
         ('no-route (format "stopped (%s): this Techo cannot do it; resume it to try again" said))
         ('unexpected (format "stopped (the answer was %s); resume it to try again" said)))))))

(defun techo-tags-bulk-words (record &optional tell earlier)
  "Return what the person is told of RECORD, in words.
TELL is the step's (tell WHAT . MORE); nil for where RECORD stands, and
then EARLIER is `techo-tags-bulk-earlier''s.  RECORD is nil for a
command not issued.  Pure."
  (pcase tell
    (`(tell not-issued . ,more)
     (concat (pcase-exhaustive (plist-get more :reason)
               ('same-tag "The two names are one tag to Techo")
               ('refused-word (concat "Techo would refuse the new name: "
                                      (techo-tags-refused-words (plist-get more :refused))))
               ('unsendable (format "\"%s\" cannot be sent as a tag"
                                    (techo-tags-shown (plist-get more :word)))))
             "; nothing was sent"))
    ('(tell not-stalled) "It is not stopped, so there is nothing to resume")
    ('(tell not-cancellable) "It has ended already")
    (_ (format "%s: %s" (techo-tags-bulk--name-words record)
               (techo-tags-bulk--phase-words record earlier)))))

(provide 'techo-tags)

;;; techo-tags.el ends here
