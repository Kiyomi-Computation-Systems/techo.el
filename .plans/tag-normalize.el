;;; tag-normalize.el --- Candidate tag rule for comparison -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'ucs-normalize)

(defun techo-tag-candidate-category (c)
  (get-char-code-property c 'general-category))

(defun techo-tag-candidate-invisible-p (c)
  (or (memq c '(#xad #x34f #x61c #x3164 #xfeff #xffa0 #x2800 #x16fe4 #x1d159))
      (cl-some (lambda (r) (<= (car r) c (cdr r)))
               '((#x115f . #x1160) (#x17b4 . #x17b5) (#x180b . #x180f)
                 (#x200b . #x200f) (#x202a . #x202e) (#x2060 . #x206f)
                 (#xfe00 . #xfe0f) (#xfff0 . #xfffb) (#x1bca0 . #x1bca3)
                 (#x1d173 . #x1d17a) (#xe0000 . #xe0fff) (#x13430 . #x1343f)))))

(defun techo-tag-candidate-shown-p (c)
  (not (or (< c #x20) (<= #x7f c #x9f) (<= #x2028 c #x2029)
           (<= #xfdd0 c #xfdef) (= (logand c #xfffe) #xfffe)
           (<= #xe000 c #xf8ff) (<= #xf0000 c #xffffd) (<= #x100000 c #x10fffd)
           (eq (techo-tag-candidate-category c) 'Cn)
           (techo-tag-candidate-invisible-p c))))

(defun techo-tag-normalize-candidate (raw)
  "Candidate Techo rule. It is not a trusted Unicode compatibility claim."
  (if (or (not (stringp raw)) (> (length raw) 256)
          (cl-some (lambda (c) (eq (techo-tag-candidate-category c) 'Cn)) raw))
      'invalid
    (let* ((folded (ucs-normalize-NFKC-string (downcase (ucs-normalize-NFKC-string raw))))
           (dashes (apply #'string
                          (mapcar (lambda (c) (if (or (<= #x2010 c #x2015) (= c #x2212)) ?- c)) folded)))
           (trimmed (string-trim dashes "[ \u1680]+" "[ \u1680]+"))
           (tag (replace-regexp-in-string "[ \u1680]+" "-" trimmed)))
      (if (and (<= 1 (length tag) 64)
               (not (memq (techo-tag-candidate-category (aref tag 0)) '(Mn Mc Me)))
               (cl-every #'techo-tag-candidate-shown-p tag))
          tag
        'invalid))))

(defun techo-tag-preview-safe (raw)
  "Prove only ASCII input here; preserve non-ASCII input for server judgment."
  (if (and (stringp raw) (cl-every (lambda (c) (< c 128)) raw))
      (if (or (> (length raw) 256) (cl-some (lambda (c) (or (< c 32) (= c 127))) raw))
          'invalid
        (let* ((lower (apply #'string (mapcar (lambda (c) (if (<= ?A c ?Z) (+ c 32) c)) raw)))
               (tag (replace-regexp-in-string " +" "-" (string-trim lower " +" " +"))))
          (if (<= 1 (length tag) 64) tag 'invalid)))
    'unverified))

(defun techo-tag-preview-with-known (raw known)
  "Reuse an exact word in canonical server data KNOWN; otherwise prove ASCII.
KNOWN must come from an agreed server representation, never from local edits."
  (if (member raw known) raw (techo-tag-preview-safe raw)))

;;; Provably refused (slice 0g)
;;
;; Techo refuses a tag holding any of these, by lists its source writes out
;; code point by code point (src/techo/chars.sls:32-38, 78-98 and 103-107
;; at the pin: what this build does). Folding maps each to itself, or to
;; another listed one (U+3164 and U+FFA0 to U+1160), and none composes with
;; a neighbour: a raw word holding one is refused whatever it folds to. The
;; guide names the classes ("Tags": a control character, a line break, an
;; invisible character from a fixed list, a private-use character) and
;; warns that a later Techo may accept what this one refuses ("What can go
;; wrong with a node"); see tags.md, "Proven, refused, unproven".
;; check-tag-normalization.py holds these lists to the server's own.

(defconst techo-tag-refused-lists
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
  "Code points Techo refuses in a tag, by class: each a list of (FIRST . LAST).")

(defconst techo-tag-space-chars
  '(#x20 #xa0 #x1680 #x2000 #x2001 #x2002 #x2003 #x2004 #x2005 #x2006 #x2007 #x2008
         #x2009 #x200a #x202f #x205f #x3000)
  "What Techo trims from a tag's ends (src/techo/chars.sls:59-63 at the pin).
Folding leaves each one a space, so a word of only these is refused.")

(defun techo-tag-refused-char (c)
  "Return the class of the list that refuses character C in a tag, or nil."
  (car (cl-find-if (lambda (class)
                     (cl-some (lambda (range) (<= (car range) c (cdr range))) (cdr class)))
                   techo-tag-refused-lists)))

(defun techo-tag--word (raw)
  "Signal `wrong-type-argument' unless RAW is a word: a string of characters.
A unibyte string holding a byte above 127 is bytes, not characters."
  (cond ((not (stringp raw)) (signal 'wrong-type-argument (list 'stringp raw)))
        ((and (not (multibyte-string-p raw)) (cl-find-if (lambda (b) (> b 127)) raw))
         (signal 'wrong-type-argument (list 'multibyte-string-p raw)))))

(defun techo-tag-refusal (raw)
  "Return why Techo refuses RAW, one tag as typed, whatever it folds to.
Nil when this client cannot prove a refusal: the server still judges
the word.  Otherwise a plist: :reason `too-long' (over 256 characters
as typed), `blank' (empty, or only spaces), or the class of the first
refused character, with :char and :index.  RAW must be a word, see
`techo-tag--word'."
  (techo-tag--word raw)
  (cond ((> (length raw) 256) (list :reason 'too-long))
        ((cl-every (lambda (c) (memq c techo-tag-space-chars)) raw) (list :reason 'blank))
        (t (cl-loop for c across raw
                    for i from 0
                    for class = (techo-tag-refused-char c)
                    when class return (list :reason class :char c :index i)))))

(defun techo-tag-strip-fe0f (raw)
  "Return RAW without U+FE0F when the classifier refuses it no more, else nil.
Emacs's emoji picker inserts U+FE0F, which Techo refuses.  A tag editor
shows the result beside RAW and takes it only when the person accepts:
the strip is never silent."
  (techo-tag--word raw)
  (when (cl-position #xfe0f raw)
    (let ((stripped (string-replace "\uFE0F" "" raw)))
      (unless (eq (car (techo-tag-classify stripped nil)) 'refused) stripped))))

(defun techo-tag-classify (raw known)
  "Classify RAW, one tag as typed, against KNOWN, stored tags from the server.
Return (proven . STORED), (refused . WHY) or (unproven . RAW).  A word
equal to a stored tag is proven first: Techo stores a stored tag as
itself, and a tag a later server stored is taken even where this client
would refuse it.  WHY is `techo-tag-refusal's plist; an ASCII word whose
stored form is over 64 characters has :reason `stored-too-long'.  RAW
must be a word, see `techo-tag--word'."
  (techo-tag--word raw)
  (let ((preview (techo-tag-preview-with-known raw known)))
    (cond ((stringp preview) (cons 'proven preview))
          ((eq preview 'invalid)
           (cons 'refused (or (techo-tag-refusal raw) (list :reason 'stored-too-long))))
          ((techo-tag-refusal raw) (cons 'refused (techo-tag-refusal raw)))
          (t (cons 'unproven raw)))))

(defun techo-tag-refused-ranges ()
  "Scan every code point but the surrogates; return what refuses each.
An alist from each class of `techo-tag-refused-lists', and `space' for
`techo-tag-space-chars', to its runs, each a vector [FIRST LAST]."
  (let ((runs (mapcar (lambda (class) (list (car class))) techo-tag-refused-lists))
        (spaces (list 'space)))
    (dolist (c (number-sequence 0 #x10ffff))
      (unless (<= #xd800 c #xdfff)
        (let ((class (techo-tag-refused-char c)))
          (dolist (entry (cons spaces runs))
            (when (if (eq (car entry) 'space) (memq c techo-tag-space-chars) (eq class (car entry)))
              (let ((last (cadr entry)))
                (if (and last (= (aref last 1) (1- c)))
                    (aset last 1 c)
                  (setcdr entry (cons (vector c c) (cdr entry))))))))))
    (mapcar (lambda (entry) (cons (car entry) (vconcat (reverse (cdr entry))))) (cons spaces runs))))

(defun techo-tag-normalization-batch (input output)
  "Compare candidate output for JSON strings in INPUT, writing JSON to OUTPUT."
  ;; The scan of every code point takes seconds compiled, not half a minute.
  (byte-compile 'techo-tag-refused-char)
  (byte-compile 'techo-tag-refused-ranges)
  (let* ((data (with-temp-buffer
                 (insert-file-contents input) (json-parse-string (buffer-string))))
         (results (vconcat (mapcar (lambda (s)
                                    (let ((v (techo-tag-normalize-candidate s)))
                                      (if (eq v 'invalid) ["invalid" ""] (vector "ok" v)))) data)))
         (safe-results (vconcat (mapcar (lambda (s)
                                         (let ((v (techo-tag-preview-safe s)))
                                           (cond ((eq v 'invalid) ["invalid" ""])
                                                 ((eq v 'unverified) ["unverified" ""])
                                                 (t (vector "ok" v))))) data)))
         (refusals (vconcat (mapcar (lambda (s)
                                      (let ((why (techo-tag-refusal s)))
                                        (if why (symbol-name (plist-get why :reason)) :null)))
                                    data))))
    (with-temp-file output
      (let ((coding-system-for-write 'utf-8))
        (insert (decode-coding-string
                 (json-serialize `((runtime . ,emacs-version) (results . ,results)
                                   (safe_results . ,safe-results) (refusals . ,refusals)
                                   (refused_ranges . ,(techo-tag-refused-ranges))))
                 'utf-8))))))

(provide 'techo-tag-normalization-probe)
;;; tag-normalize.el ends here
