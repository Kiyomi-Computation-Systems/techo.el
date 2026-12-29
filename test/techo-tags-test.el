;;; techo-tags-test.el --- Tests for techo-tags.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The tag core (`techo-tags.el', slice M4a1).  Its parts:
;;
;; - the classifier: twins of the prototype's specs
;;   (`.plans/check-org-tags.el', slice 0g), its lists held to the
;;   server's, as `.plans/tag-normalization-results.json' records them;
;; - the merge: twins of the tag half of the model's named `reconcile'
;;   cases (`.plans/check-tag-nodes.py');
;; - the merge over a small universe, every base, local and remote set
;;   under every form the server could store an unproven word as, as the
;;   model's own spec has it.
;;
;; And the bulk command's record and step (slice M4a6): twins of the
;; model's named specs, each answer decoded from its shape on the wire,
;; and every event in every state.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)
(require 'subr-x)
(require 'ucs-normalize)

(eval-and-compile
  (defconst techo-tags-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-tags
         (eval-when-compile (expand-file-name "../techo-tags.el"
                                              techo-tags-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-tags-test-directory)))

;;;; The ASCII preview

(ert-deftest techo-tags-test-preview-folds-ascii ()
  "Case, end spaces and runs of spaces fold; hyphens and marks stay."
  (should (equal (mapcar #'techo-tags-preview
                         '(" Work  Space " "-work-" "- work -" "---" "a--b" "a - b" "c++" "a:b"))
                 '("work-space" "-work-" "--work--" "---" "a--b" "a---b" "c++" "a:b"))))

(ert-deftest techo-tags-test-preview-proves-only-ascii ()
  "A word with any character past U+007E is left unproven, never folded here."
  (should (equal (mapcar #'techo-tags-preview
                         (list (string ?A 126 ?B) (string ?a 127 ?b) (string ?a #x80 ?b)
                               (string ?a #xa0 ?b) "À" "é" "日本" "\u1680Σ" "Workê"))
                 '("a~b" invalid unproven unproven unproven unproven unproven unproven
                   unproven))))

(ert-deftest techo-tags-test-preview-refuses-every-ascii-control ()
  "Each ASCII control refuses the word, wherever it is; an empty word too."
  (should (equal (cl-remove-if (lambda (c)
                                 (equal (mapcar #'techo-tags-preview
                                                (list (string ?a c ?b) (string c ?a) (string ?a c)))
                                        '(invalid invalid invalid)))
                               (append (number-sequence 0 31) '(127)))
                 nil))
  (should (equal (mapcar #'techo-tags-preview '("" " " "   " " a "))
                 '(invalid invalid invalid "a"))))

(ert-deftest techo-tags-test-preview-limits ()
  "At most 256 characters as typed, and 64 as stored."
  (should (equal (mapcar #'techo-tags-preview
                         (list (concat " " (make-string 64 ?W) " ") (make-string 65 ?W)
                               (concat (make-string 252 ?\s) "work")
                               (concat (make-string 253 ?\s) "work")))
                 (list (make-string 64 ?w) 'invalid "work" 'invalid))))

(ert-deftest techo-tags-test-preview-ignores-the-buffers-case-table ()
  "The buffer's case table changes nothing: the rule is the server's."
  (let ((table (copy-case-table (standard-case-table))))
    (set-case-syntax-pair ?A ?z table)
    (with-case-table table
      (should (equal (techo-tags-preview "A") "a")))))

;;;; Provably refused

;; The server's lists written out again, from src/techo/chars.sls at the
;; pin, not read from the module's constant.
(defconst techo-tags-test-edges
  '((control #x0 #x1f) (control #x7f #x9f) (line-break #x2028 #x2029)
    (noncharacter #xfdd0 #xfdef) (noncharacter #xfffe #xffff) (noncharacter #x10fffe #x10ffff)
    (invisible #xad #xad) (invisible #x34f #x34f) (invisible #x61c #x61c) (invisible #x115f #x1160)
    (invisible #x17b4 #x17b5) (invisible #x180b #x180f) (invisible #x200b #x200f)
    (invisible #x202a #x202e) (invisible #x2060 #x206f) (invisible #x3164 #x3164)
    (invisible #xfe00 #xfe0f) (invisible #xfeff #xfeff) (invisible #xffa0 #xffa0)
    (invisible #xfff0 #xfffb) (invisible #x1bca0 #x1bca3) (invisible #x1d173 #x1d17a)
    (invisible #xe0000 #xe0fff) (invisible #x13430 #x1343f) (invisible #x2800 #x2800)
    (invisible #x16fe4 #x16fe4) (invisible #x1d159 #x1d159)
    (private-use #xe000 #xf8ff) (private-use #xf0000 #xffffd) (private-use #x100000 #x10fffd))
  "Each run of the server's refused lists, as (CLASS FIRST LAST).")

(ert-deftest techo-tags-test-refused-list-edges ()
  "Each run's ends are refused as its class, the code point beyond only as its own.
The last two code points of every plane are noncharacters."
  (let* ((planes (mapcar (lambda (p) (list 'noncharacter (+ (* p #x10000) #xfffe)
                                           (+ (* p #x10000) #xffff)))
                         (number-sequence 0 16)))
         (runs (append techo-tags-test-edges planes))
         (class-of (lambda (c) (car (cl-find-if (lambda (run) (<= (nth 1 run) c (nth 2 run)))
                                                runs)))))
    (pcase-dolist (`(,class ,first ,last) runs)
      (dolist (c (list first last))
        (should (equal (list c (techo-tags-refused-char c)) (list c class))))
      (dolist (c (list (1- first) (1+ last)))
        (unless (or (< c 0) (<= #xd800 c #xdfff) (> c #x10ffff))
          (should (equal (list c (techo-tags-refused-char c))
                         (list c (funcall class-of c)))))))))

(ert-deftest techo-tags-test-refused-anywhere-in-the-word ()
  "A refusal names the class, the character and where it is."
  (dolist (c '(#x0 #x9f #x2028 #xfdd0 #x10ffff #xad #xfe0f #xe01ef #xe000 #x10fffd #x2800))
    (let ((class (techo-tags-refused-char c)))
      (should class)
      (dolist (case (list (list (string c) 0) (list (string ?a c) 1) (list (string c ?a) 0)
                          (list (string ?日 ?本 c ?b) 2)))
        (should (equal (techo-tags-refusal (car case))
                       (list :reason class :char c :index (cadr case))))))))

(ert-deftest techo-tags-test-refused-blank-and-too-long ()
  "Only the server's spaces is blank; over 256 characters as typed is too long."
  (should (equal (mapcar #'techo-tags-refusal
                         (list "" " " "\u3000\u00A0\u1680" "\u2000\u200A\u202F\u205F"
                               "a\u3000" "\u3000a" "-"
                               (make-string 256 ?日) (make-string 257 ?日)))
                 '((:reason blank) (:reason blank) (:reason blank) (:reason blank)
                   nil nil nil nil (:reason too-long)))))

(ert-deftest techo-tags-test-refused-claims-nothing-it-cannot-prove ()
  "What only the server's Unicode tables or its folding refuse is left to it."
  (should (equal (mapcar #'techo-tags-refusal
                         '("日本" "\u2764" "c++" "#\u20E3" "e\u0301" "Straße" "\u0301" "\u0378"))
                 '(nil nil nil nil nil nil nil nil))))

(defun techo-tags-test-runs (spans)
  "Return SPANS of code points, sorted and joined, as conses (FIRST . LAST).
Each is (FIRST . LAST), (FIRST LAST) or one code point."
  (let ((out nil))
    (dolist (r (sort (mapcar (lambda (r) (cond ((atom r) (cons r r))
                                               ((consp (cdr r)) (cons (car r) (cadr r)))
                                               (t (cons (car r) (cdr r)))))
                             spans)
                     (lambda (a b) (< (car a) (car b)))))
      (if (and out (<= (car r) (1+ (cdar out))))
          (setcdr (car out) (max (cdar out) (cdr r)))
        (push r out)))
    (nreverse out)))

(ert-deftest techo-tags-test-refused-lists-match-the-recorded-server ()
  "The module's lists are the server's, as the host probe recorded them.
`.plans/tag-normalization-results.json' holds them as read from the
server's (techo chars) at the pin (`make check-tag-normalization')."
  (let* ((record (with-temp-buffer
                   (insert-file-contents
                    (expand-file-name "../.plans/tag-normalization-results.json"
                                      techo-tags-test-directory))
                   (json-parse-buffer :object-type 'alist :array-type 'list)))
         (server (alist-get 'server_ranges record))
         (ours (lambda (&rest classes)
                 (techo-tags-test-runs
                  (apply #'append (mapcar (lambda (c) (alist-get c techo-tags-refused-lists))
                                          classes))))))
    (should server)
    (should (equal (mapcar #'car techo-tags-refused-lists)
                   '(control line-break noncharacter invisible private-use)))
    (should (equal (list (funcall ours 'control 'line-break 'noncharacter)
                         (funcall ours 'invisible) (funcall ours 'private-use)
                         (techo-tags-test-runs techo-tags-space-chars))
                   (mapcar (lambda (k) (techo-tags-test-runs (alist-get k server)))
                           '(not_allowed invisible private_use space))))))

(defun techo-tags-test-escapes ()
  "Return what could take a refused code point out of a folded word, or nil.
By Emacs's Unicode data: a canonical decomposition holding one, which
composing would undo; a Hangul jamo that composes; a fold (NFKC,
downcase, NFKC) that leaves the lists."
  (let ((table (make-char-table 'techo-tags-test)) (escapes nil))
    (pcase-dolist (`(,_ . ,ranges) techo-tags-refused-lists)
      (dolist (range ranges) (set-char-table-range table range t)))
    (dotimes (c #x110000)
      (unless (<= #xd800 c #xdfff)
        (let ((d (get-char-code-property c 'decomposition)))
          (when (and (consp d) (integerp (car d)) (not (equal d (list c))))
            (dolist (x d)
              (when (aref table x) (push (list 'in-decomposition-of c x) escapes)))))
        (when (aref table c)
          (when (or (<= #x1100 c #x1112) (<= #x1161 c #x1175) (<= #x11a8 c #x11c2))
            (push (list 'composing-jamo c) escapes))
          (unless (and (equal (get-char-code-property c 'decomposition) (list c))
                       (eq (downcase c) c))
            (let ((f (ucs-normalize-NFKC-string
                      (downcase (ucs-normalize-NFKC-string (string c))))))
              (unless (and (> (length f) 0) (cl-every (lambda (x) (aref table x)) f))
                (push (list 'folds c f) escapes)))))))
    escapes))

(ert-deftest techo-tags-test-refused-characters-survive-folding ()
  "Folding frees no refused character, so its word is refused whatever it folds to."
  (should techo-tags-refused-lists)
  (should-not (techo-tags-test-escapes)))

;;;; The strip and the classes

(ert-deftest techo-tags-test-strip-offers-only-what-is-refused-no-more ()
  "U+FE0F goes, every one, when the rest is a word the classifier takes.
A joiner, U+FE0E, 65 letters, a control or a space alone offer nothing;
nor does a word with no U+FE0F."
  (should (equal (mapcar #'techo-tags-strip-fe0f
                         (list "\u2764\uFE0F" "#\uFE0F\u20E3" "\u2764\uFE0F\u2764\uFE0F"
                               "\uFE0F" "work" "\u2764" "a\uFE0F\u200Bb" "\u2764\uFE0F\uFE0E"
                               "\U0001F468\u200D\U0001F469" "a\tb\uFE0F" " \uFE0F"
                               (concat (make-string 65 ?a) "\uFE0F")))
                 '("\u2764" "#\u20E3" "\u2764\u2764" nil nil nil nil nil nil nil nil nil))))

(ert-deftest techo-tags-test-classify-stored-first-then-refused ()
  "A stored tag is proven, even one the lists refuse; then the lists; else unproven."
  (should (equal (list (techo-tags-classify "\u2764\uFE0F" '("\u2764\uFE0F"))
                       (techo-tags-classify "\u2764\uFE0F" nil)
                       (techo-tags-classify "日本" '("日本"))
                       (techo-tags-classify "日本" nil)
                       (techo-tags-classify " Work " nil)
                       (techo-tags-classify (make-string 65 ?a) nil)
                       (techo-tags-classify "a\tb" nil))
                 '((proven . "\u2764\uFE0F")
                   (refused :reason invisible :char #xfe0f :index 1)
                   (proven . "日本") (unproven . "日本") (proven . "work")
                   (refused :reason stored-too-long)
                   (refused :reason control :char 9 :index 1)))))

(ert-deftest techo-tags-test-known-words-match-exactly ()
  "A stored tag proves its own spelling only: a capital sigma is no small one."
  (should (equal (list (techo-tags-classify "Work" '("work"))
                       (techo-tags-classify "\u03A3" '("\u03C3")))
                 '((proven . "work") (unproven . "\u03A3")))))

(ert-deftest techo-tags-test-only-words-are-judged ()
  "No string, or a string of bytes, is no word; a unibyte ASCII string is one."
  (dolist (judge (list #'techo-tags-refusal (lambda (w) (techo-tags-classify w nil))
                       #'techo-tags-strip-fe0f))
    (dolist (bad (list nil 5 (encode-coding-string "日本" 'utf-8)))
      (should-error (funcall judge bad) :type 'wrong-type-argument)))
  (should (equal (techo-tags-classify (string-to-unibyte "Work") nil) '(proven . "work"))))

;;;; A node's refused word, and its mark (slice M4a3)

(ert-deftest techo-tags-test-the-first-refused-word-is-named ()
  "The first word of a node's tags the lists refuse, with its character and class.
Not one merely unproven, a lone accent among them; not a word taken
already, by the server or for the person's mark; and no word of a file
with no tags line."
  (dolist (case '((["work" "a\u200Bb" "a\tb"] nil (:word "a\u200Bb" :reason invisible :char #x200b))
                  (["work" "a\u200Bb" "a\tb"] ("a\u200Bb") (:word "a\tb" :reason control :char 9))
                  (["work" "a\u200Bb" "a\tb"] ("a\tb" "a\u200Bb") nil)
                  (["" "work"] nil (:word "" :reason blank))
                  (["\u0301" "日本" "\u0378"] nil nil)
                  (:keep nil nil) ([] nil nil)))
    (should (equal (list case (techo-tags-refused-word (nth 0 case) (nth 1 case)))
                   (list case (nth 2 case)))))
  (should (equal (techo-tags-refused-word (vector (make-string 65 ?a)) nil)
                 (list :word (make-string 65 ?a) :reason 'stored-too-long))))

(ert-deftest techo-tags-test-a-mark-lives-as-long-as-its-word ()
  "A mark is made on a word the tags hold, once, and goes when the word leaves.
A file with no tags line holds no word.  A word back later has none."
  (let ((marks (techo-tags-marked nil "a\tb" ["a\tb" "work"])))
    (should (equal marks '("a\tb")))
    (should (equal (techo-tags-marked marks "a\tb" ["a\tb"]) '("a\tb")))
    (should-not (techo-tags-marked nil "a\tb" ["work"]))
    (should-not (techo-tags-marked nil "a\tb" :keep))
    (should (equal (techo-tags-marks-kept marks ["work" "a\tb" "new"]) '("a\tb")))
    (dolist (gone '(["work"] [] :keep ["A\tb"]))
      (should-not (techo-tags-marks-kept marks gone)))))

(ert-deftest techo-tags-test-a-word-is-replaced-in-place-once ()
  "A word stripped takes its place in the list, and is not listed twice."
  (should (equal (techo-tags-replaced ["b" "\u2764\uFE0F" "a"] "\u2764\uFE0F" "\u2764")
                 ["b" "\u2764" "a"]))
  (should (equal (techo-tags-replaced ["\u2764" "\u2764\uFE0F" "a"] "\u2764\uFE0F" "\u2764")
                 ["\u2764" "a"])))

(ert-deftest techo-tags-test-what-cannot-be-seen-is-shown ()
  "A refused character of a word is shown by its code point, any other as it is."
  (should (equal (mapcar #'techo-tags-shown (list "a\u200Bb" "a\tb" "日本" ""))
                 '("a<U+200B>b" "a<U+0009>b" "日本" ""))))

;;;; Stored forms

(ert-deftest techo-tags-test-stored-is-the-form-as-far-as-proven ()
  "Each proven word is its stored form, once; any other stays as typed.
A stored tag proves its own word; an acknowledgment proves its own raw
set, in any order, and no other."
  (should (equal (techo-tags-stored ["Work" "work" "日本" "a\u200Bb"] nil)
                 ["a\u200Bb" "work" "日本"]))
  (should (equal (techo-tags-stored ["É" "X"] nil '(["X" "É"] . ["x" "é"])) ["x" "é"]))
  (should (equal (techo-tags-stored ["É"] nil '(["X" "É"] . ["x" "é"])) ["É"])))

;;;; The merge by name: twins of the model's named cases

(defun techo-tags-test-many (from to)
  "Return the tags t00, t01 and so on, numbered FROM up to but not TO."
  (mapcar (lambda (n) (format "t%02d" n)) (number-sequence from (1- to))))

(ert-deftest techo-tags-test-merge-rule-1-an-omitted-line-is-kept-omitted ()
  "No tags line: nothing to merge, whatever the server did, the base unknown too.
Never an empty list, which would clear the server's."
  (should (equal (techo-tags-merge ["work"] :keep ["office" "work"]) '(:tags :keep)))
  (should (equal (techo-tags-merge ["work"] :keep []) '(:tags :keep)))
  (should (equal (techo-tags-merge nil :keep ["office"]) '(:tags :keep))))

(ert-deftest techo-tags-test-merge-rule-2-no-base-is-reviewed ()
  "With the base's tags unknown there is no merge."
  (should (equal (techo-tags-merge nil ["work"] ["office"]) '(:review no-base))))

(ert-deftest techo-tags-test-merge-rule-3-by-name ()
  "Every word proven: a base name either side took off goes, any addition stays."
  (pcase-dolist (`(,base ,local ,remote ,want)
                 '((["work"] ["work"] ["office"] ["office"])
                   (["work"] ["home"] ["work"] ["home"])
                   (["work"] ["work" "mine"] ["work" "theirs"] ["mine" "theirs" "work"])
                   (["a" "b" "c"] ["a" "b"] ["b" "c"] ["b"])
                   (["work"] ["home"] ["office"] ["home" "office"])
                   (["work"] ["WORK" "Work Space"] ["work"] ["work" "work-space"])
                   (["work"] ["WORK"] [] [])
                   (["work"] [] ["office" "work"] ["office"])
                   ([] [] [] [])))
    (should (equal (list base local remote (techo-tags-merge base local remote))
                   (list base local remote (list :tags want))))))

(ert-deftest techo-tags-test-merge-an-acknowledgment-proves-its-own-set-only ()
  "The acknowledged raw set is its stored one; with a word taken off it proves nothing."
  (let ((ack '(["É" "work"] . ["work" "é"])))
    (should (equal (techo-tags-merge ["work" "é"] ["É" "work"] ["é"] ack) '(:tags ["é"])))
    (should (equal (techo-tags-merge ["work" "é"] ["É"] ["work" "é"] ack) '(:tags ["É"])))
    (should (equal (techo-tags-merge ["work" "é"] ["É"] ["é"] ack) '(:review unproven "É")))))

(ert-deftest techo-tags-test-merge-rule-4-an-unproven-word-goes-as-typed ()
  "The server took no base name off: proven words as stored, once, the rest as typed."
  (should (equal (techo-tags-merge ["work"] ["work" "日本"] ["work"]) '(:tags ["work" "日本"])))
  (should (equal (techo-tags-merge ["work"] ["work" "日本"] ["office" "work"])
                 '(:tags ["office" "work" "日本"])))
  (should (equal (techo-tags-merge ["work"] ["WORK" "日本"] ["work"]) '(:tags ["work" "日本"])))
  ;; A word taken off here stays off.
  (should (equal (techo-tags-merge ["work"] ["日本"] ["office" "work"])
                 '(:tags ["office" "日本"])))
  ;; A word the lists refuse is unproven too: the server judges it.
  (should (equal (techo-tags-merge ["work"] ["work" "\u2764\uFE0F"] ["office" "work"])
                 '(:tags ["office" "work" "\u2764\uFE0F"]))))

(ert-deftest techo-tags-test-merge-rule-5-an-unproven-word-against-a-removal ()
  "The server took a base name off, which the word may be stored as: a review.
It names the words.  A stored tag the client knows proves the word, and
then nothing is asked."
  (let ((base ["office" "work"]) (local ["office" "work" "日本"]))
    (should (equal (techo-tags-merge base local ["work"]) '(:review unproven "日本")))
    (should (equal (techo-tags-merge base local ["work" "日本"]) '(:tags ["work" "日本"])))
    (should (equal (techo-tags-merge base local ["work"] nil ["日本"])
                   '(:tags ["work" "日本"])))))

(ert-deftest techo-tags-test-merge-over-fifty-is-reviewed-never-cut ()
  "Fifty go; fifty-one are reviewed, by rule 3 and by rule 4, counted as sent."
  (let* ((tags (techo-tags-test-many 0 51)) (some (vconcat (seq-take tags 25))))
    (should (equal (techo-tags-merge [] some (vconcat (seq-subseq tags 25 50)))
                   (list :tags (vconcat (seq-take tags 50)))))
    (should (equal (techo-tags-merge [] some (vconcat (seq-drop tags 25)))
                   '(:review too-many 51)))
    (let ((base (vconcat (seq-take tags 49))))
      (should (equal (techo-tags-merge base (vconcat base ["日本"]) base)
                     (list :tags (vconcat base ["日本"]))))
      (should (equal (techo-tags-merge base (vconcat base ["日本"]) (vconcat (seq-take tags 50)))
                     '(:review too-many 51))))
    ;; WORK and work go as one stored form: 50 entries sent, not 51.
    (let ((base (vconcat (seq-take tags 47) ["work"])))
      (should (equal (techo-tags-merge base (vconcat (seq-take tags 47) ["WORK" "work" "日本"])
                                       (vconcat base ["t47"]))
                     (list :tags (vconcat (seq-take tags 48) ["work" "日本"])))))))

;;;; The merge over a small universe

;; Every set is a bit mask over the stored names below; `é' and `nihon'
;; are forms the server could give an unproven word that no side holds.
(defconst techo-tags-test-names '("office" "work" "日本" "é" "nihon")
  "Every stored name of the small universe, a mask's bits in this order.")

(defun techo-tags-test-mask (words folding)
  "Return the mask of WORDS, a sequence, each stored as in FOLDING, an alist."
  (seq-reduce (lambda (mask word)
                (logior mask (ash 1 (seq-position techo-tags-test-names
                                                  (alist-get word folding word nil #'equal)))))
              words 0))

(defun techo-tags-test-subsets (list)
  "Return every subset of LIST."
  (if (null list) (list nil)
    (let ((rest (techo-tags-test-subsets (cdr list))))
      (append rest (mapcar (lambda (s) (cons (car list) s)) rest)))))

(defun techo-tags-test-truth (base local remote)
  "Return the per-name merge of the masks BASE, LOCAL and REMOTE.
A base name stays only where both sides keep it; any addition stays."
  (logior (logand base local remote) (logand (logior local remote) (lognot base))))

(ert-deftest techo-tags-test-merge-is-sound-and-precise-over-small-sets ()
  "Every base and remote over three names, every local set over five words.
Two of the words, `É' and `日本', the client cannot prove.  Sound: a
merge, folded, is the per-name result under every folding the server
could give them.  Precise: it reviews only where no list of words the
client could send folds to that result under every folding."
  (let* ((names '("office" "work" "日本")) (raws '("work" "WORK" "office" "É" "日本"))
         (sendable (techo-tags-test-subsets '("work" "WORK" "office" "É" "日本" "é" "nihon")))
         (masks (make-hash-table :test #'equal)) (merges 0) (reviews 0) (wrong nil))
    (dolist (base (techo-tags-test-subsets names))
      (dolist (remote (techo-tags-test-subsets names))
        (let ((foldings
               (cl-loop for e in (append names '("é"))
                        append (cl-loop for n in (if (or (member "日本" base) (member "日本" remote))
                                                     '("日本")
                                                   (append names '("nihon")))
                                        collect `(("WORK" . "work") ("É" . ,e) ("日本" . ,n))))))
          (dolist (local (techo-tags-test-subsets raws))
            (let* ((merge (techo-tags-merge (vconcat base) (vconcat local) (vconcat remote)))
                   (stored (lambda (words) (techo-tags-test-mask words nil)))
                   (truths (mapcar (lambda (f)
                                     (techo-tags-test-truth (funcall stored base)
                                                            (techo-tags-test-mask local f)
                                                            (funcall stored remote)))
                                   foldings)))
              (if (vectorp (plist-get merge :tags))
                  (progn
                    (setq merges (1+ merges))
                    (unless (equal truths
                                   (mapcar (lambda (f)
                                             (techo-tags-test-mask (plist-get merge :tags) f))
                                           foldings))
                      (push (list 'unsound base local remote merge) wrong)))
                (setq reviews (1+ reviews))
                (let ((needless
                       (cl-some (lambda (i)
                                  (and (cl-every
                                        (lambda (f truth)
                                          (= truth
                                             (aref (or (gethash f masks)
                                                       (puthash f (vconcat
                                                                   (mapcar
                                                                    (lambda (s)
                                                                      (techo-tags-test-mask s f))
                                                                    sendable))
                                                                masks))
                                                   i)))
                                        foldings truths)
                                       (list (nth i sendable))))
                                (number-sequence 0 (1- (length sendable))))))
                  (when needless
                    (push (list 'needless base local remote needless) wrong)))))))))
    (should-not (seq-take wrong 3))
    (should (= (+ merges reviews) 2048))
    (should (> merges 0))
    (should (> reviews 0))))

;;;; Asking the server for stored forms (slice M4a4)

(defun techo-tags-test-bytes (words)
  "Return how many bytes the request that asks about WORDS takes."
  (string-bytes (json-serialize (techo-tags-ask-object words))))

(ert-deftest techo-tags-test-batches-keep-the-count-and-the-order ()
  "At most 50 words go in a request, every word once, in order."
  (let ((words (append (techo-tags-test-many 0 101) nil)))
    (should (equal (mapcar #'length (techo-tags-batches words)) '(50 50 1)))
    (should (equal (apply #'append (techo-tags-batches words)) words))
    (should-not (techo-tags-batches nil))))

(ert-deftest techo-tags-test-batches-keep-the-bytes ()
  "A request takes at most 16 KiB as encoded, and as many words as fit.
Characters of four bytes, and those JSON escapes to six, count as sent."
  (dolist (char '(#x20000 #x1))
    (let* ((words (mapcar (lambda (n) (concat (make-string 250 char) (format "%02d" n)))
                          (number-sequence 0 39)))
           (batches (techo-tags-batches words)))
      (should (equal (apply #'append batches) words))
      (should (> (length batches) 1))
      (cl-loop for (batch next) on batches
               do (should (<= (techo-tags-test-bytes batch) 16384))
               when next
               do (should (> (techo-tags-test-bytes (append batch (list (car next)))) 16384)))))
  ;; Exactly 16 KiB goes in one: 11 bytes around, 2 quotes and a comma a word.
  (let* ((words (append (make-list 49 (make-string 256 ?é)) nil))
         (full (mapcar (lambda (n) (concat (string (+ #x100 n)) (make-string 162 ?é)))
                       (number-sequence 0 48)))
         (left (- 16384 (techo-tags-test-bytes full) 3))
         (exact (append full (list (make-string left ?x)))))
    (should (> (length (techo-tags-batches words)) 1))
    (should (<= 1 left 256))
    (should (= (techo-tags-test-bytes exact) 16384))
    (should (equal (techo-tags-batches exact) (list exact)))
    (should (= (length (techo-tags-batches (append full (list (make-string (1+ left) ?x))))) 2))))

(ert-deftest techo-tags-test-a-word-that-would-spoil-its-request-is-not-asked ()
  "One over 256 characters, or holding half a surrogate pair or a raw byte."
  (should (equal (mapcar (lambda (word) (and (techo-tags-askable-p word) t))
                         (list "日本" (make-string 256 ?é) (make-string 257 ?é) "a\tb"
                               (string ?a #xd800) (string #xdfff) (string #x3fff80)))
                 '(t t nil t nil nil nil))))

(ert-deftest techo-tags-test-an-answer-is-matched-word-by-word-or-not-at-all ()
  "Each word has the entry of its place; a null is none.
An answer not a list, of another length, or with an entry that is
neither text nor null, is no answer."
  (should (equal (techo-tags-answered '("É" "日本" "\u0301") ["é" "日本" :null])
                 '(("É" . "é") ("日本" . "日本") ("\u0301"))))
  (dolist (stored (list nil :null "é" ["é"] ["é" "日本" "x" "y"] ["é" "日本" 3] ["é" "日本" :false]
                        ["é" "日本" ["x"]] '("é" "日本" "x") []))
    (should-not (techo-tags-answered '("É" "日本" "\u0301") stored))))

(ert-deftest techo-tags-test-stored-forms-are-kept-and-nulls-are-not ()
  "Newest first, a word once, 1,000 at most: the oldest go."
  (should (equal (techo-tags-forms-kept '(("É" . "é") ("日本" . "日本"))
                                        '(("\u0301") ("Ü" . "ü") ("日本" . "日本")))
                 '(("Ü" . "ü") ("日本" . "日本") ("É" . "é"))))
  (let* ((forms (mapcar (lambda (n) (cons (format "é%d" n) "x")) (number-sequence 1 1000)))
         (kept (techo-tags-forms-kept forms '(("Ü" . "ü")))))
    (should (equal (list (length kept) (car kept) (car (last kept)))
                   '(1000 ("Ü" . "ü") ("é999" . "x"))))))

(ert-deftest techo-tags-test-unproven-words-are-those-the-merge-would-review ()
  "Not the proven, by any proof; a file with no tags line has none."
  (should (equal (techo-tags-unproven ["Work" "日本" "É" "Ü" "ß"] ["日本"] nil '(("É" . "é")))
                 '("Ü" "ß")))
  (should-not (techo-tags-unproven ["É"] ["é"] '(["É"] . ["é"])))
  (should-not (techo-tags-unproven :keep ["é"])))

(ert-deftest techo-tags-test-learnt-words-are-those-asked-for ()
  "A word's kept form, or a tag of the account's list, stored as itself."
  (should (equal (techo-tags-learnt '("É" "日本" "ß") '(("É" . "é") ("Ü" . "ü"))
                                    '(("日本" . 3) ("work" . 1000)))
                 '(("É" . "é") ("日本" . "日本")))))

(ert-deftest techo-tags-test-merge-a-kept-form-proves-its-word ()
  "Rule 5's case with the word's stored form known: merged by name.
The word stays when it is another name, and goes when it is the one
the server took off.  A form for another word proves nothing."
  (let ((base ["office" "é"]))
    (should (equal (techo-tags-merge base ["office" "é" "日本"] ["é"] nil nil '(("日本" . "日本")))
                   '(:tags ["é" "日本"])))
    (should (equal (techo-tags-merge base ["office" "É"] ["office"] nil nil '(("É" . "é")))
                   '(:tags ["office"])))
    (should (equal (techo-tags-merge base ["office" "É"] ["office"] nil nil '(("Ü" . "ü")))
                   '(:review unproven "É")))))

(ert-deftest techo-tags-test-a-page-of-tags-is-whole-or-none ()
  "Each item a tag and its count, and `next' a tag or null."
  (should (equal (techo-tags-page '((items . [((tag . "a") (count . 1000)) ((tag . "日本") (count . 1))])
                                    (next . "日本")))
                 '(:tags (("a" . 1000) ("日本" . 1)) :next "日本")))
  (should (equal (techo-tags-page '((items . []) (next . :null))) '(:tags nil :next nil)))
  (dolist (json (list nil '((next . :null)) '((items . "a") (next . :null)) '((items . []))
                      '((items . []) (next . 3)) '((items . []) (next . ""))
                      '((items . [((tag . "a"))]) (next . :null))
                      '((items . [((tag . 1) (count . 1))]) (next . :null))
                      '((items . ["a"]) (next . :null))))
    (should-not (techo-tags-page json))))

(ert-deftest techo-tags-test-candidates-join-the-account-and-the-nodes-here ()
  "Each tag once, sorted, with its count where the server gave one."
  (should (equal (techo-tags-candidates '(("work" . 1000) ("errands" . 2)) '(["日本" "work"] ["a"]))
                 '(("a") ("errands" . 2) ("work" . 1000) ("日本"))))
  (should-not (techo-tags-candidates nil nil)))

;;;; The tag editor's decisions (slice M4a5)

(ert-deftest techo-tags-test-a-chosen-tag-goes-out-or-in ()
  "A tag held is taken out, any other added last; every other word stays as typed.
One stored as the same tag is the same: `Work' takes `work' out."
  (pcase-dolist (`(,tags ,word ,forms ,want)
                 '(([] "a" nil (:tags ["a"] :in "a"))
                   (["b" "a"] "c" nil (:tags ["b" "a" "c"] :in "c"))
                   (["b" "a"] "b" nil (:tags ["a"] :out ("b")))
                   (["Work" "a" "work"] "work" nil (:tags ["a"] :out ("Work" "work")))
                   (["work space"] "Work-Space" nil (:tags [] :out ("work space")))
                   (["é"] "É" nil (:tags ["é" "É"] :in "É"))
                   (["é"] "É" (("É" . "é")) (:tags [] :out ("é")))
                   ;; Two refused words are the same only as typed.
                   (["a\tb"] "a\tc" nil (:tags ["a\tb" "a\tc"] :in "a\tc"))
                   (["a\tb"] "a\tb" nil (:tags [] :out ("a\tb")))))
    (should (equal (list tags word (techo-tags-toggled tags word forms))
                   (list tags word want)))))

(ert-deftest techo-tags-test-what-is-offered-for-a-refused-word ()
  "The strip only where one mends the word, `drop' only for a word the node has.
A word longer than a file's line may hold cannot be kept as typed."
  (let ((heart "\u2764\uFE0F") (long (make-string 257 ?a)))
    (pcase-dolist (`(,word ,held ,want)
                   `((,heart nil ((strip . "\u2764") (typed) (leave)))
                     (,heart t ((strip . "\u2764") (typed) (drop) (leave)))
                     ("a\tb" nil ((typed) (leave)))
                     ("a\tb" t ((typed) (drop) (leave)))
                     ("a\t\uFE0F" nil ((typed) (leave)))
                     (,long nil ((leave)))))
      (should (equal (list word held (techo-tags-refused-offer word held))
                     (list word held want))))))

(ert-deftest techo-tags-test-whose-tags-the-key-sets ()
  "T5's table: a file node's before its first heading, a node's own heading.
Anywhere else, an unmanaged heading, one inside a node, or no node at
all, the key is Org's."
  (pcase-dolist (`(,shape ,heading ,node ,want)
                 '((file nil nil techo) (file 90 nil org)
                   (headings nil nil org) (headings 90 nil org)
                   (headings 90 90 techo) (headings 120 90 org)
                   (nil nil nil org) (nil 90 90 org)))
    (should (equal (list shape heading node (techo-tags-key-command shape heading node))
                   (list shape heading node want)))))

;;;; The bulk command (slice M4a6)

;; Twins of the bulk tag command's named specs, over the record and its
;; step alone: what the model's server, wire and node writes do is given
;; here as the events they bring the client.  The table of which test is
;; whose twin, and the specs with none, is in `.plans/tags.md', "The
;; core in Elisp (M4a6)".

(defconst techo-tags-test-mark "00000000000000a0"
  "The mark the client is synced to in these tests.")

(defun techo-tags-test-bulk-issue (&optional kind &rest data)
  "Return the record of a command of KIND issued: `rename', or `remove'.
The names are `old' and `New', its place in the queue 5.  DATA is more
of the event's data."
  (plist-get (techo-tags-bulk-step
              nil 'issue (append data (list :kind (or kind 'rename) :from "old"
                                            :to (and (not (eq kind 'remove)) "New") :seq 5)))
             :record))

(defun techo-tags-test-bulk-answer (kind status &optional code left mark)
  "Return an answer to a call of KIND, decoded: STATUS with CODE, or LEFT left.
MARK is the one it shows, by default the one synced to."
  (techo-tags-bulk-answer
   kind status
   (cond (code `((type . "about:blank") (status . ,status) (code . ,code)))
         (left `((,(if (eq kind 'remove) 'removed 'renamed) . 1) (left . ,left))))
   (or mark techo-tags-test-mark)))

(defun techo-tags-test-bulk-event (record event)
  "Return EVENT, in the short form used here, as (NAME . DATA) for RECORD.
`dispatch', with no work queued; (left N TOKEN REQUESTS), a 200;
\(status N CODE TOKEN), any other answer, N nil for none; TOKEN by
default the live call's.  Any other is as the step takes it.  What it
leaves out is as the quiet case has it: no earlier command, no work, no
sync due, the mark synced to, and RECORD's own call or page."
  (let ((event
         (pcase event
           (`(left ,left . ,more)
            (list 'answer :token (or (car more) (plist-get record :token)) :requests (cadr more)
                  :answer (techo-tags-test-bulk-answer (plist-get record :kind) 200 nil left)))
           (`(status ,status . ,more)
            (list 'answer :token (or (cadr more) (plist-get record :token)) :requests nil
                  :answer (techo-tags-test-bulk-answer (plist-get record :kind) status
                                                       (car more))))
           ((pred symbolp) (list event))
           (_ event))))
    ;; The first of a key counts, so these are only defaults.
    (append event (list :work nil :earlier nil :command (plist-get record :seq)
                        :synced techo-tags-test-mark :syncing nil :mark techo-tags-test-mark))))

(defun techo-tags-test-bulk-take (record &rest events)
  "Take EVENTS on RECORD in turn; return the last step, (:record R :effects E)."
  (let ((step (list :record record :effects nil)))
    (dolist (event events step)
      (let ((event (techo-tags-test-bulk-event (plist-get step :record) event)))
        (setq step (techo-tags-bulk-step (plist-get step :record) (car event) (cdr event)))))))

(defun techo-tags-test-bulk-go (record &rest events)
  "Take EVENTS on RECORD in turn; return the record they leave."
  (plist-get (apply #'techo-tags-test-bulk-take record events) :record))

(defun techo-tags-test-bulk-calls (record &rest events)
  "Take EVENTS on RECORD in turn; return every call they send, in order."
  (cl-loop for event in events
           for step = (techo-tags-test-bulk-take record event)
           do (setq record (plist-get step :record))
           append (seq-filter (lambda (effect) (eq (car effect) 'call))
                              (plist-get step :effects))))

(defun techo-tags-test-bulk-see (record &rest keys)
  "Return RECORD's values of KEYS, in order."
  (mapcar (lambda (key) (plist-get record key)) keys))

(defun techo-tags-test-bulk-landed (rid tags)
  "Return the event of our request RID, carrying TAGS, applied."
  (list 'settled :rid rid :tags tags :applied t))

;;; Issue, the names and the rewrite

(ert-deftest techo-tags-test-bulk-issue-freezes-the-raw-names ()
  "The names are kept as given, nothing is sent, and no save is rewritten yet."
  (let ((step (techo-tags-bulk-step nil 'issue '(:kind rename :from "old" :to "New" :seq 5))))
    (should (equal (techo-tags-test-bulk-see (plist-get step :record)
                                             :kind :from :to :phase :sends :taken)
                   '(rename "old" "New" waiting 0 nil)))
    (should-not (plist-get step :effects)))
  (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-issue 'remove) :kind :from :to)
                 '(remove "old" nil))))

(ert-deftest techo-tags-test-bulk-first-live-200-rewrites-saves-not-requests ()
  "The first live 200 has the saves rewritten, once, and names no request."
  (let* ((called (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch))
         (first (techo-tags-test-bulk-take called '(left 1)))
         (second (techo-tags-test-bulk-take (plist-get first :record) 'dispatch '(left 1))))
    (should (equal (plist-get first :effects) '((rewrite))))
    (should (plist-get (plist-get first :record) :taken))
    (should-not (plist-get second :effects)))
  (should (equal (techo-tags-bulk-rewritten (techo-tags-test-bulk-issue) ["old"] nil) ["New"]))
  (should (equal (techo-tags-bulk-rewritten (techo-tags-test-bulk-issue 'remove) ["old"] nil) [])))

(ert-deftest techo-tags-test-bulk-refused-command-rewrites-nothing ()
  "A 400 has no save rewritten, and a request that lands later owes no call."
  (let ((step (techo-tags-test-bulk-take (techo-tags-test-bulk-issue) 'dispatch
                                         '(status 400 "invalid_request"))))
    (should (equal (plist-get step :effects) '((tell refused))))
    (should-not (plist-get (plist-get step :record) :taken))
    (should (equal (plist-get (techo-tags-test-bulk-go
                               (plist-get step :record) (techo-tags-test-bulk-landed "y2" ["old"]))
                              :phase)
                   'refused))))

(ert-deftest techo-tags-test-bulk-rewrite-takes-only-an-added-proven-word ()
  "A word proven to be `from' that the base lacks is replaced; no other is.
One the base has is left to the server's change; a word that is only
unproven is the person's, and stays."
  (let ((rename (techo-tags-test-bulk-issue)) (nihon (string #x65e5 #x672c)))
    (pcase-dolist (`(,tags ,base ,known ,forms ,want)
                   `((["a" "OLD" "b"] ["a"] nil nil ["a" "New" "b"])
                     (["Old" " old "] [] nil nil ["New"])
                     (["old"] ["old"] nil nil nil)
                     (["OLD" "b"] ["old"] nil nil nil)
                     (["b"] [] nil nil nil)
                     ([,nihon] [] nil nil nil)
                     ([,nihon] [] nil ((,nihon . "old")) ["New"])
                     ([,nihon] [] (,nihon) nil nil)
                     (["old" "New"] [] nil nil ["New"])
                     (:keep ["a"] nil nil nil)))
      (should (equal (list tags base (techo-tags-bulk-rewritten rename tags base known forms))
                     (list tags base want))))))

(ert-deftest techo-tags-test-bulk-names-not-issued ()
  "Two names proven one tag, a refused `to' and what JSON cannot hold stop here.
Names that may be one tag, unproven, go: the server judges them."
  (let ((wide (string #xff2f #xff4c #xff44)) (hidden (string ?a #x200b)))
    (cl-flet ((issue (&rest data)
                (let ((step (techo-tags-bulk-step
                             nil 'issue (append data '(:kind rename :from "old" :to "New" :seq 1)))))
                  (or (and (plist-get step :record) 'issued)
                      (plist-get (cddr (car (plist-get step :effects))) :reason)))))
      (should (equal (list (issue) (issue :to "Old ") (issue :to "old") (issue :to wide)
                           (issue :to wide :forms `((,wide . "old")))
                           (issue :to hidden) (issue :to hidden :typed t)
                           (issue :to hidden :known (list hidden)) (issue :to " ")
                           (issue :to (string ?a #xd800)) (issue :from (make-string 257 ?a))
                           (issue :kind 'remove :to nil))
                     '(issued same-tag same-tag issued same-tag refused-word issued issued
                              refused-word unsendable unsendable issued))))
    (should-error (techo-tags-bulk-step nil 'issue '(:kind rename :from "old" :to "New"))
                  :type 'techo-tags-bulk-error)))

;;; The barrier

(ert-deftest techo-tags-test-bulk-first-call-waits-for-a-step-queued-before ()
  "A step queued before the command that can still move holds its first call."
  (let ((record (techo-tags-test-bulk-issue)))
    (dolist (state '(out read look))
      (let ((step (techo-tags-test-bulk-take
                   record `(dispatch :work ((:id "x" :seq 4 :state ,state))))))
        (should (eq (plist-get step :record) record))
        (should-not (plist-get step :effects))))
    (should (equal (techo-tags-bulk-barrier record '((:id "x" :seq 4 :state idle :eligible t))) "x"))
    (should (equal (techo-tags-test-bulk-calls record 'dispatch)
                   '((call :command 5 :token 1 :method "POST" :path "/v1/tags/rename"
                           :object ((from . "old") (to . "New")) :mark last-sync))))
    ;; What is queued has to be said: absent is not none.
    (should-error (techo-tags-bulk-step record 'dispatch '(:earlier nil :syncing nil))
                  :type 'techo-tags-bulk-error)))

(ert-deftest techo-tags-test-bulk-no-call-while-a-sync-is-due ()
  "No call goes, the first or a later one, while a sync is due.
Nor when that is not said.  It would go with a mark the server refuses, and be counted."
  (let ((waiting (techo-tags-test-bulk-issue)))
    (dolist (record (list waiting (techo-tags-test-bulk-go waiting 'dispatch '(left 1))))
      (let ((step (techo-tags-test-bulk-take record '(dispatch :syncing t))))
        (should (eq (plist-get step :record) record))
        (should-not (plist-get step :effects)))
      (should (= (length (techo-tags-test-bulk-calls record 'dispatch)) 1))
      (should-error (techo-tags-bulk-step record 'dispatch '(:work nil :earlier nil))
                    :type 'techo-tags-bulk-error))))

(ert-deftest techo-tags-test-bulk-only-the-first-call-waits ()
  "Once the loop started, a step that can move holds no call."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                         '(status 503 "unavailable"))))
    (should (equal (length (techo-tags-test-bulk-calls
                            record '(dispatch :work ((:id "y" :seq 4 :state out)))))
                   1))))

(ert-deftest techo-tags-test-bulk-loop-does-not-wait-for-a-blocked-step ()
  "A step refused, in review, stalled, or waiting on another holds nothing."
  (should-not
   (techo-tags-bulk-barrier
    (techo-tags-test-bulk-issue)
    '((:id "a" :seq 1 :state refused) (:id "b" :seq 1 :state review) (:id "c" :seq 1 :state stalled)
      (:id "d" :seq 1 :state idle :eligible nil) (:id "e" :seq 1 :state dead)
      (:id "f" :seq 1 :state stopped))))
  (should-error (techo-tags-bulk-barrier (techo-tags-test-bulk-issue) '((:id "a" :seq 1 :state odd)))
                :type 'techo-tags-bulk-error))

(ert-deftest techo-tags-test-bulk-steps-queued-after-do-not-hold ()
  "A step queued after the command does not hold its first call."
  (should-not (techo-tags-bulk-barrier
               (techo-tags-test-bulk-issue)
               '((:id "y" :seq 5 :state out) (:id "z" :seq 6 :state idle :eligible t)))))

(ert-deftest techo-tags-test-bulk-incomplete-work-stops-the-step ()
  "An entry that lacks a field the barrier reads never lets a call go."
  (let ((record (techo-tags-test-bulk-issue)))
    (dolist (entry '((:seq 1 :state out) (:id nil :seq 1 :state out) (:id "x" :state out)
                     (:id "x" :seq nil :state out) (:id "x" :seq 1) (:id "x" :seq 1 :state idle)
                     (:id "x" :state refused)))
      (should-error (techo-tags-test-bulk-take record (list 'dispatch :work (list entry)))
                    :type 'techo-tags-bulk-error))))

(ert-deftest techo-tags-test-bulk-one-command-at-a-time ()
  "No call goes, the first or a later one, while an earlier command may call.
One that finished may still, for a carrier.  Ended, refused or
cancelled, it holds nothing, and the shell has to say which."
  (cl-flet ((issue (from to seq)
              (plist-get (techo-tags-bulk-step
                          nil 'issue (list :kind 'rename :from from :to to :seq seq))
                         :record)))
    (let* ((first (issue "a" "b" 3)) (second (issue "b" "a" 7)) (third (issue "a" "c" 9))
           (finished (techo-tags-test-bulk-go first 'dispatch '(left 0 nil (("x1" ["a"])))))
           (ended (techo-tags-test-bulk-go finished '(settled :rid "x1" :tags ["a"] :applied nil)
                                           '(feed :asked 1 :latest 9 :through 9))))
      (dolist (record (list second (techo-tags-test-bulk-go second 'dispatch '(left 1))))
        (let ((step (techo-tags-test-bulk-take record (list 'dispatch :earlier finished))))
          (should (eq (plist-get step :record) record))
          (should-not (plist-get step :effects)))
        (should-error (techo-tags-bulk-step record 'dispatch '(:work nil :syncing nil))
                      :type 'techo-tags-bulk-error))
      (dolist (one (list first (techo-tags-test-bulk-go first 'dispatch) finished
                         (techo-tags-test-bulk-go first 'dispatch '(status 404 "not_found"))))
        (should (eq (techo-tags-bulk-earlier third (list third second one)) one)))
      (dolist (one (list ended (techo-tags-test-bulk-go finished 'cancel)
                         (techo-tags-test-bulk-go first 'dispatch '(status 400 "invalid_request"))))
        (should-not (techo-tags-bulk-earlier second (list second one third))))
      ;; What the held one waits for, and the way out.
      (let ((words (techo-tags-bulk-words second nil finished)))
        (should (string-match-p "an earlier command.*\"a\" to \"b\".*cancel that one" words))
        (should-not (string-match-p "the edits made before it" words)))
      ;; Its sweep under way, it waits for no edit to be known, though it watches one.
      (let ((sweeping (techo-tags-test-bulk-go
                       first 'dispatch '(left 0 nil (("x1" ["a"]) ("x2" ["a"])))
                       (techo-tags-test-bulk-landed "x1" ["a"]))))
        (should (equal (techo-tags-test-bulk-see sweeping :phase :carriers) '(ready ("x2"))))
        (should-not (string-match-p "to learn if" (techo-tags-bulk-words second nil sweeping)))
        (should (string-match-p "to learn if" (techo-tags-bulk-words second nil finished)))))))

;;; The loop

(ert-deftest techo-tags-test-bulk-every-call-sends-the-frozen-names ()
  "Each call has the names as issued and a new token, whatever came between.
It names no request ID and no `If-Match': the guide refuses both."
  (let ((calls (techo-tags-test-bulk-calls
                (techo-tags-bulk--put (techo-tags-test-bulk-issue) :budget 3)
                'dispatch '(status nil) 'dispatch 'restart 'dispatch '(status nil) 'dispatch
                'resume 'dispatch)))
    (should (equal calls
                   (mapcar (lambda (token)
                             `(call :command 5 :token ,token :method "POST" :path "/v1/tags/rename"
                                    :object ((from . "old") (to . "New")) :mark last-sync))
                           '(1 2 3 4))))))

(ert-deftest techo-tags-test-bulk-lost-reply-is-a-call-sent-again ()
  "No answer: the same call goes again, after a wait, and its answer can finish."
  (let ((step (techo-tags-test-bulk-take (techo-tags-test-bulk-issue) 'dispatch '(status nil))))
    (should (equal (plist-get step :effects) '((wait))))
    (should (equal (techo-tags-test-bulk-see
                    (techo-tags-test-bulk-go (plist-get step :record) 'dispatch '(left 0))
                    :phase :sends)
                   '(finished 2)))))

(ert-deftest techo-tags-test-bulk-growing-left-keeps-calling ()
  "A `left' that grows from 1 to 2 is called on; the counts are never summed."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 1)
                                         'dispatch '(left 2))))
    (should (equal (techo-tags-test-bulk-see record :phase :changed :left) '(ready 1 2)))
    (should (equal (techo-tags-test-bulk-see
                    (techo-tags-test-bulk-go record 'dispatch '(left 1) 'dispatch '(left 0))
                    :phase :sends)
                   '(finished 4)))))

(ert-deftest techo-tags-test-bulk-left-zero-from-a-retired-call-finishes-nothing ()
  "Only the live call's answer moves the record."
  (let* ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(status nil)
                                          'dispatch))
         (step (techo-tags-test-bulk-take record '(left 0 1))))
    (should (eq (plist-get step :record) record))
    (should (equal (techo-tags-test-bulk-see record :phase :token) '(calling 2)))
    (should-not (plist-get step :effects))))

(ert-deftest techo-tags-test-bulk-removal-calls-until-none-is-left ()
  "A removal sends the one name to its own route till `left' is 0."
  (let ((record (techo-tags-test-bulk-issue 'remove)))
    (should (equal (techo-tags-test-bulk-calls record 'dispatch '(left 1) 'dispatch '(left 0)
                                               'dispatch)
                   (mapcar (lambda (token)
                             `(call :command 5 :token ,token :method "POST" :path "/v1/tags/remove"
                                    :object ((tag . "old")) :mark last-sync))
                           '(1 2))))))

(ert-deftest techo-tags-test-bulk-late-copy-changes-nothing-here ()
  "The answer to a first copy, come after the end, changes no record."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(status nil)
                                         'dispatch '(left 1) 'dispatch '(left 0))))
    (should (eq (plist-get record :phase) 'finished))
    (should (eq (techo-tags-test-bulk-go record '(left 0 1)) record))))

(ert-deftest techo-tags-test-bulk-each-command-drains-to-its-end ()
  "Answered in turn, a rename and a removal finish, and a refused one is refused."
  (dolist (case '((rename finished) (remove finished) (rename refused)))
    (let ((record (techo-tags-test-bulk-issue (car case))) (lefts '(2 1 0)))
      (dotimes (_ 6)
        (setq record (techo-tags-test-bulk-go record 'dispatch))
        (when (eq (plist-get record :phase) 'calling)
          (setq record (techo-tags-test-bulk-go
                        record (if (eq (cadr case) 'refused) '(status 400 "invalid_request")
                                 (list 'left (pop lefts)))))))
      (should (eq (plist-get record :phase) (cadr case))))))

;;; Carriers and the sweep

(ert-deftest techo-tags-test-bulk-carrier-while-a-call-is-out-owes-the-sweep ()
  "A carrier's landing learnt while a call is out: its `left' 0 cannot finish."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                         (techo-tags-test-bulk-landed "x1" ["old"]))))
    (should (plist-get record :owed))
    (setq record (techo-tags-test-bulk-go record '(left 0)))
    (should (equal (techo-tags-test-bulk-see record :phase :owed) '(ready nil)))
    (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-go record 'dispatch '(left 0))
                                             :phase :sends)
                   '(finished 2)))))

(ert-deftest techo-tags-test-bulk-call-sent-after-a-carrier-is-the-sweep ()
  "A call sent once the landing is known owes nothing: it is the sweep."
  (should (equal (techo-tags-test-bulk-see
                  (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                           (techo-tags-test-bulk-landed "x1" ["old"])
                                           '(status nil) 'dispatch '(left 0))
                  :phase :sends)
                 '(finished 2)))
  ;; Known between two calls, it owes nothing either.
  (should (equal (techo-tags-test-bulk-see
                  (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 1)
                                           (techo-tags-test-bulk-landed "x1" ["old"])
                                           'dispatch '(left 0))
                  :phase :sends)
                 '(finished 2))))

(ert-deftest techo-tags-test-bulk-carrier-learnt-after-the-end-owes-the-sweep ()
  "A carrier watched since the loop finished lands: one more call goes."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                         '(left 0 nil (("x1" ["old"]) ("z1" ["b"]) ("m1" nil))))))
    (should (equal (techo-tags-test-bulk-see record :phase :carriers) '(finished ("x1"))))
    (setq record (techo-tags-test-bulk-go record (techo-tags-test-bulk-landed "x1" ["old"])))
    (should (eq (plist-get record :phase) 'ready))
    (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-go record 'dispatch '(left 0))
                                             :phase :sends)
                   '(finished 2)))))

(ert-deftest techo-tags-test-bulk-retry-while-the-old-copy-is-out ()
  "Both requests of one step are watched; whichever landed owes the sweep."
  (dolist (landed '("x1" "x2"))
    (let ((record (techo-tags-test-bulk-go
                   (techo-tags-test-bulk-issue) 'dispatch
                   '(left 0 nil (("x1" ["old"]) ("x2" ["old"]))))))
      (should (equal (plist-get record :carriers) '("x1" "x2")))
      (setq record (techo-tags-test-bulk-go record (techo-tags-test-bulk-landed landed ["old"])))
      (should (equal (techo-tags-test-bulk-see record :phase :carriers)
                     (list 'ready (remove landed '("x1" "x2"))))))))

(ert-deftest techo-tags-test-bulk-retry-before-the-first-200-is-a-carrier ()
  "A request frozen while the loop ran, from a save not yet rewritten, is one."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 1)
                                         'dispatch '(left 0 nil (("y2" ["old"]))))))
    (should (equal (techo-tags-test-bulk-see record :phase :carriers) '(finished ("y2"))))
    (should (eq (plist-get (techo-tags-test-bulk-go
                            record (techo-tags-test-bulk-landed "y2" ["old"]))
                           :phase)
                'ready))))

(ert-deftest techo-tags-test-bulk-retry-after-the-end-is-no-carrier ()
  "A request frozen after the loop finished owes nothing.
From a rewritten save it holds the new name; one that holds the old is
the person's new word, and goes as typed."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 0))))
    (dolist (tags '(["New"] ["old"]))
      (let ((step (techo-tags-test-bulk-take record (techo-tags-test-bulk-landed "y2" tags))))
        (should (eq (plist-get step :record) record))
        (should-not (plist-get step :effects))))))

(ert-deftest techo-tags-test-bulk-what-carries-the-old-name ()
  "A word that is `from', or may be stored as it, carries it; no tags carry none."
  (let ((record (techo-tags-test-bulk-issue)) (nihon (string #x65e5 #x672c)))
    (pcase-dolist (`(,tags ,known ,forms ,want)
                   `((["old"] nil nil t) (["a" " OLD"] nil nil t) (["a" "New"] nil nil nil)
                     ([] nil nil nil) (nil nil nil nil) (:keep nil nil nil)
                     ([,nihon] nil nil t) ([,nihon] (,nihon) nil nil)
                     ([,nihon] nil ((,nihon . "x")) nil) ([,nihon] nil ((,nihon . "old")) t)))
      (should (equal (list tags (and (techo-tags-bulk-carrier-p record tags known forms) t))
                     (list tags want))))))

(ert-deftest techo-tags-test-bulk-marks-keep-their-own-proof ()
  "A mark replaces what its command would, with no list but its own.
Not a word the base has, or the server took.  Two are taken in order,
and a rename with its reverse asks for nothing."
  (let* ((nihon (string #x65e5 #x672c)) (forms `((,nihon . "old") ("x" . "y")))
         (rename (techo-tags-test-bulk-issue))
         (mark (techo-tags-bulk-mark rename '("a" "old") forms))
         (back (techo-tags-bulk-mark '(:seq 9 :kind rename :from "New" :to "old") nil nil)))
    (should (equal (plist-get mark :forms) `(("old" . "old") (,nihon . "old"))))
    (pcase-dolist (`(,marks ,tags ,base ,ack ,want)
                   `(((,mark) [,nihon "x"] nil nil ["New" "x"])
                     ((,mark) ["x"] nil nil nil)
                     ((,mark) [,nihon] ["old"] nil nil)
                     ((,mark) :keep nil nil nil)
                     ((,mark ,back) [,nihon] nil nil ["old"])
                     ((,mark ,back) ["old"] nil nil nil)
                     ((,mark) [,nihon "b"] ["b" "c"] ([,nihon "b"] . ("b" "c")) nil)))
      (should (equal (list tags base (techo-tags-bulk-marked marks tags base ack))
                     (list tags base want))))))

(ert-deftest techo-tags-test-bulk-carrier-that-did-not-apply-owes-nothing ()
  "A watched carrier refused for good is settled, and brings no call."
  (let ((record (techo-tags-test-bulk-go
                 (techo-tags-test-bulk-issue) 'dispatch '(left 0 nil (("x1" ["old"])))
                 '(settled :rid "x1" :tags ["old"] :applied nil))))
    (should (equal (techo-tags-test-bulk-see record :phase :carriers) '(finished nil))))
  (should-not (plist-get (techo-tags-test-bulk-go
                          (techo-tags-test-bulk-issue) 'dispatch
                          '(settled :rid "x1" :tags ["old"] :applied nil))
                         :owed)))

(ert-deftest techo-tags-test-bulk-finish-needs-the-requests ()
  "An answer that would finish says which requests are recorded, or stops."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch)))
    (should-error (techo-tags-bulk-step
                   record 'answer
                   (list :command 5 :token 1 :synced techo-tags-test-mark :syncing nil
                         :answer (techo-tags-test-bulk-answer 'rename 200 nil 0)))
                  :type 'techo-tags-bulk-error)))

(ert-deftest techo-tags-test-bulk-old-name-not-proven-may-be-any-word ()
  "While the old name itself is not proven, no word is proven to be another."
  (let ((wide (string #xff4f #xff4c #xff44)))
    (let ((record (plist-get (techo-tags-bulk-step
                              nil 'issue (list :kind 'rename :from wide :to "New" :seq 5))
                             :record)))
      (should (techo-tags-bulk-carrier-p record ["old"]))
      (should-not (techo-tags-bulk-carrier-p record ["b"] nil `((,wide . "old"))))
      (should (techo-tags-bulk-carrier-p record ["old"] nil `((,wide . "old")))))))

(ert-deftest techo-tags-test-bulk-sweep-finishes-with-carriers-of-its-own ()
  "The loop finishes again after a sweep, watching what is recorded then."
  (let ((record (techo-tags-test-bulk-go
                 (techo-tags-test-bulk-issue) 'dispatch '(left 0 nil (("x1" ["old"]) ("x2" ["old"])))
                 (techo-tags-test-bulk-landed "x1" ["old"]) 'dispatch
                 '(left 0 nil (("x2" ["old"]) ("y1" ["old"]) ("z1" ["b"]))))))
    (should (equal (techo-tags-test-bulk-see record :phase :carriers :finishes)
                   '(finished ("x2" "y1") 2)))
    (should (eq (plist-get (techo-tags-test-bulk-go
                            record (techo-tags-test-bulk-landed "y1" ["old"]))
                           :phase)
                'ready))))

(ert-deftest techo-tags-test-bulk-carrier-landing-while-stalled ()
  "It owes nothing of its own: the call after the resume runs after it."
  (let ((stalled (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                          '(status 404 "not_found"))))
    (should (eq (techo-tags-test-bulk-go stalled (techo-tags-test-bulk-landed "x1" ["old"]))
                stalled))
    (should (equal (techo-tags-test-bulk-see
                    (techo-tags-test-bulk-go stalled (techo-tags-test-bulk-landed "x1" ["old"])
                                             'resume 'dispatch '(left 0))
                    :phase :sends)
                   '(finished 1)))))

(ert-deftest techo-tags-test-bulk-carrier-landing-while-the-sweep-is-stalled ()
  "The second of two carriers lands on a stalled sweep: only a resume calls.
x1's landing owed the sweep, whose 401 stopped it; x2 is still watched."
  (let ((stalled (techo-tags-test-bulk-go
                  (techo-tags-test-bulk-issue) 'dispatch
                  '(left 0 nil (("x1" ["old"]) ("x2" ["old"])))
                  (techo-tags-test-bulk-landed "x1" ["old"]) 'dispatch
                  '(status 401 "unauthorized"))))
    (should (equal (techo-tags-test-bulk-see stalled :phase :why :carriers)
                   '(stalled unauthorized ("x2"))))
    (let ((record (techo-tags-test-bulk-go stalled (techo-tags-test-bulk-landed "x2" ["old"]))))
      (should (equal (techo-tags-test-bulk-see record :phase :why) '(stalled unauthorized)))
      (should-not (techo-tags-test-bulk-calls record 'dispatch))
      (should (= (length (techo-tags-test-bulk-calls record 'resume 'dispatch)) 1)))))

(ert-deftest techo-tags-test-bulk-second-landing-changes-nothing ()
  "One sweep is owed for any number of carriers: the record is the same one."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                         (techo-tags-test-bulk-landed "x1" ["old"]))))
    (should (eq (techo-tags-test-bulk-go record (techo-tags-test-bulk-landed "x2" ["old"]))
                record))))

;;; The budget, a restart, a resume and a cancel

(ert-deftest techo-tags-test-bulk-budget-stalls-until-a-resume ()
  "The budget spent, no call goes till the person resumes; a restart is none."
  (let* ((record (techo-tags-bulk--put (techo-tags-test-bulk-issue) :budget 3))
         (spent (techo-tags-test-bulk-go record 'dispatch '(status nil) 'dispatch '(status nil)
                                         'dispatch '(left 7)))
         (step (techo-tags-test-bulk-take spent 'dispatch))
         (stalled (plist-get step :record)))
    (should (equal (techo-tags-test-bulk-see spent :phase :sends) '(ready 3)))
    (should (equal (plist-get step :effects) '((tell stalled))))
    (should (equal (techo-tags-test-bulk-see stalled :phase :why :sends :left) '(stalled budget 3 7)))
    (should-not (techo-tags-test-bulk-calls stalled 'dispatch 'restart 'dispatch))
    (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-go stalled 'restart)
                                             :phase :why :sends)
                   '(stalled budget 3)))
    (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-go stalled 'resume 'dispatch)
                                             :phase :why :sends)
                   '(calling nil 1)))))

(ert-deftest techo-tags-test-bulk-budget-is-fifty-or-twice-the-need ()
  "50 calls, or twice what the count asks for at 500 a call (A2)."
  (should (equal (mapcar #'techo-tags-bulk-budget '(nil 0 1 1000 12500 12501 100000))
                 '(50 50 50 50 50 52 400)))
  (should (equal (plist-get (techo-tags-test-bulk-issue 'rename :count 12501) :budget) 52)))

(ert-deftest techo-tags-test-bulk-503-keeps-the-count ()
  "A 503 waits and calls again; the call it answered is counted."
  (let ((step (techo-tags-test-bulk-take (techo-tags-test-bulk-issue) 'dispatch
                                         '(status 503 "unavailable"))))
    (should (equal (plist-get step :effects) '((wait))))
    (should (equal (techo-tags-test-bulk-see (plist-get step :record) :phase :sends) '(ready 1)))
    (should (equal (plist-get (techo-tags-test-bulk-go (plist-get step :record) 'dispatch) :sends)
                   2))))

(ert-deftest techo-tags-test-bulk-resume-is-from-a-stall-only ()
  "A resume anywhere else changes nothing, the count neither, and says so."
  (let ((waiting (techo-tags-test-bulk-issue)))
    (dolist (record (list waiting
                          (techo-tags-test-bulk-go waiting 'dispatch '(status 503 "unavailable"))
                          (techo-tags-test-bulk-go waiting 'dispatch)
                          (techo-tags-test-bulk-go waiting 'dispatch '(left 0))
                          (techo-tags-test-bulk-go waiting 'cancel)))
      (let ((step (techo-tags-test-bulk-take record 'resume)))
        (should (eq (plist-get step :record) record))
        (should (equal (plist-get step :effects) '((tell not-stalled))))))))

(ert-deftest techo-tags-test-bulk-restart-keeps-the-record-and-the-count ()
  "A call out at a restart is retired and called again; the count stands."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch 'restart)))
    (should (equal (techo-tags-test-bulk-see record :phase :sends :from :to :token)
                   '(ready 1 "old" "New" nil)))
    (setq record (techo-tags-test-bulk-go record 'dispatch))
    (should (equal (techo-tags-test-bulk-see record :phase :sends :token) '(calling 2 2)))
    (should (eq (techo-tags-test-bulk-go record '(left 0 1)) record)))
  (dolist (events '(nil (dispatch (left 1)) (dispatch (left 0 nil (("x1" ["old"])))) (cancel)
                        (dispatch (status 400 "invalid_request"))))
    (let ((record (apply #'techo-tags-test-bulk-go (techo-tags-test-bulk-issue) events)))
      (should (equal (techo-tags-test-bulk-go record 'restart) record)))))

(ert-deftest techo-tags-test-bulk-400-refuses-and-nothing-more-is-sent ()
  "A 400 of Techo's ends the command, its status and code kept."
  (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                         '(status 400 "invalid_request"))))
    (should (equal (techo-tags-test-bulk-see record :phase :why :status :code)
                   '(refused refused 400 "invalid_request")))
    (should-not (techo-tags-test-bulk-calls record 'dispatch 'restart 'dispatch 'resume 'dispatch
                                            'cancel 'dispatch))
    (should (eq (plist-get (techo-tags-test-bulk-go record 'cancel) :phase) 'refused))))

(ert-deftest techo-tags-test-bulk-401-or-404-stalls-until-resumed ()
  "Neither is called again till the person resumes."
  (pcase-dolist (`(,status ,code ,why) '((401 "unauthorized" unauthorized) (404 "not_found" no-route)))
    (let* ((step (techo-tags-test-bulk-take (techo-tags-test-bulk-issue) 'dispatch
                                            (list 'status status code)))
           (record (plist-get step :record)))
      (should (equal (plist-get step :effects) '((tell stalled))))
      (should (equal (techo-tags-test-bulk-see record :phase :why :status) (list 'stalled why status)))
      (should-not (techo-tags-test-bulk-calls record 'dispatch 'restart 'dispatch))
      (should (equal (techo-tags-test-bulk-see (techo-tags-test-bulk-go record 'resume)
                                               :phase :sends :why)
                     '(ready 0 nil))))))

(ert-deftest techo-tags-test-bulk-500-and-503-both-call-again ()
  "A 500 may have run and a 503 did not: neither rewrites, both call again."
  (dolist (event '((status 500 "internal") (status 503 "unavailable")))
    (let ((record (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch event)))
      (should (equal (techo-tags-test-bulk-see record :phase :taken) '(ready nil)))
      (should (= (length (techo-tags-test-bulk-calls record 'dispatch)) 1)))))

(ert-deftest techo-tags-test-bulk-cancel-sends-nothing-more ()
  "Cancelled at any point, no call goes; one that is out may still land."
  (dolist (events '(nil (dispatch) (dispatch (left 1)) (dispatch (left 0 nil (("x1" ["old"]))))
                        (dispatch (status 404 "not_found"))))
    (let* ((before (apply #'techo-tags-test-bulk-go (techo-tags-test-bulk-issue) events))
           (step (techo-tags-test-bulk-take before 'cancel)) (record (plist-get step :record)))
      (should (equal (plist-get step :effects) '((tell cancelled))))
      (should (equal (techo-tags-test-bulk-see record :phase :unanswered)
                     (list 'cancelled (eq (plist-get before :phase) 'calling))))
      (should-not (techo-tags-test-bulk-calls
                   record 'dispatch '(left 1 1) 'dispatch 'restart 'dispatch 'resume 'dispatch
                   (techo-tags-test-bulk-landed "x1" ["old"]) 'dispatch))
      ;; The late answer rewrites nothing, and a second cancel is told so.
      (should (eq (techo-tags-test-bulk-go record '(left 1 1)) record))
      (should (equal (plist-get (techo-tags-test-bulk-take record 'cancel) :effects)
                     '((tell not-cancellable)))))))

;;; The restore mark

(ert-deftest techo-tags-test-bulk-call-carries-the-last-sync-s-mark ()
  "Each call says it goes with the mark of the last sync, the shell's to put."
  (should (equal (mapcar (lambda (call) (plist-get (cdr call) :mark))
                         (techo-tags-test-bulk-calls (techo-tags-test-bulk-issue)
                                                     'dispatch '(left 1) 'dispatch))
                 '(last-sync last-sync))))

(ert-deftest techo-tags-test-bulk-restored-answer-calls-again ()
  "A 412 `restored', or an answer of another mark, settles nothing: sync, call.
The 412 needs no mark to say so: a proxy may have stripped it."
  (dolist (answer (list (techo-tags-test-bulk-answer 'rename 412 "restored" nil "00000000000000b1")
                        (techo-tags-bulk-answer 'rename 412 '((code . "restored")) nil)
                        (techo-tags-test-bulk-answer 'rename 200 nil 0 "00000000000000b1")
                        (techo-tags-test-bulk-answer 'rename 400 "invalid_request" nil
                                                     "00000000000000b1")))
    (let* ((step (techo-tags-test-bulk-take
                  (techo-tags-test-bulk-issue) 'dispatch
                  (list 'answer :token 1 :requests nil :answer answer)))
           (record (plist-get step :record)))
      (should (equal (plist-get step :effects) '((poll restored))))
      (should (equal (techo-tags-test-bulk-see record :phase :taken :sends) '(ready nil 1)))
      (should (eq (plist-get (techo-tags-test-bulk-go record 'dispatch '(left 0)) :phase)
                  'finished)))))

(ert-deftest techo-tags-test-bulk-answer-with-no-mark-is-judged-as-before ()
  "An answer that shows no mark is judged by its status."
  (should (equal (techo-tags-bulk-answer 'rename 200 '((renamed . 1) (left . 0)) nil)
                 '(:outcome counted :status 200 :code nil :mark nil :may-run nil
                            :changed 1 :left 0)))
  (should (eq (plist-get (techo-tags-test-bulk-go
                          (techo-tags-test-bulk-issue) 'dispatch
                          (list 'answer :token 1 :requests nil
                                :answer (techo-tags-bulk-answer
                                         'rename 200 '((renamed . 1) (left . 0)) nil)))
                         :phase)
              'finished)))

(ert-deftest techo-tags-test-bulk-answer-is-judged-by-the-mark-synced-to-now ()
  "An answer of a database since replaced settles nothing, though it was asked.
The call went with the old mark, and the client synced to a restored
database before its `left' 0 came.  Nor does any answer while a sync is
due, whatever mark it shows."
  (let ((called (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch)))
    (dolist (now '((:synced "00000000000000b1") (:syncing t)))
      (pcase-dolist (`(,status ,code ,left) '((200 nil 0) (400 "invalid_request" nil)))
        (let ((step (techo-tags-test-bulk-take
                     called (append (list 'answer :token 1 :requests nil :answer
                                          (techo-tags-test-bulk-answer 'rename status code left))
                                    now))))
          (should (equal (plist-get step :effects) '((poll restored))))
          (should (equal (techo-tags-test-bulk-see (plist-get step :record) :phase :taken :sends)
                         '(ready nil 1))))))
    ;; Both have to be said.
    (dolist (key '(:synced :syncing))
      (let ((data (cdr (techo-tags-test-bulk-event called '(left 0)))))
        (should-error (techo-tags-bulk-step
                       called 'answer (cl-loop for (name value) on data by #'cddr
                                               unless (eq name key) append (list name value)))
                      :type 'techo-tags-bulk-error)))))

(ert-deftest techo-tags-test-bulk-answer-moves-only-its-own-command ()
  "A late answer to an earlier command's call 1 is not this one's call 1."
  (let ((called (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch)))
    (pcase-dolist (`(,status ,code ,left) '((200 nil 0) (400 "invalid_request" nil)))
      (let ((step (techo-tags-test-bulk-take
                   called (list 'answer :command 4 :token 1 :requests nil :answer
                                (techo-tags-test-bulk-answer 'rename status code left)))))
        (should (eq (plist-get step :record) called))
        (should-not (plist-get step :effects))))))

;;; The answers, each from its shape on the wire

(defun techo-tags-test-bulk-wire (kind bytes)
  "Return the answer in BYTES, a raw response to a call of KIND, decoded."
  (let ((answer (techo-http-parse-response (encode-coding-string bytes 'utf-8))))
    (techo-tags-bulk-answer kind (plist-get answer :status) (techo-http-json answer)
                            (techo-http-mark answer))))

(defun techo-tags-test-bulk-problem (status title code &rest headers)
  "Return a raw response: a problem of STATUS, TITLE and CODE, with HEADERS.
The body is the guide's, \"Errors\"."
  (concat (format "HTTP/1.1 %d %s\r\n" status title)
          (mapconcat (lambda (header) (concat header "\r\n")) headers "")
          "Content-Type: application/problem+json\r\n\r\n"
          (format "{\"type\":\"about:blank\",\"title\":\"%s\",\"status\":%d,\"code\":\"%s\",\
\"detail\":\"A plain sentence.\"}" title status code)))

(defun techo-tags-test-bulk-row (answer &optional synced)
  "Return what becomes of a command calling at ANSWER, decoded.
SYNCED is the mark synced to, when it is not these tests' own.
\(OUTCOME PHASE WHY EFFECTS CALLED), CALLED whether a dispatch then calls."
  (let* ((step (techo-tags-test-bulk-take (techo-tags-test-bulk-issue) 'dispatch
                                          (list 'answer :token 1 :requests nil :answer answer
                                                :synced (or synced techo-tags-test-mark))))
         (record (plist-get step :record)))
    (list (plist-get answer :outcome) (plist-get record :phase) (plist-get record :why)
          (plist-get step :effects)
          (and (techo-tags-test-bulk-calls record 'dispatch) t))))

(ert-deftest techo-tags-test-bulk-answer-rows-from-the-guide ()
  "Each status's row.  Shapes from the guide, not from a trace.
Which of them show a mark is the guide's too, \"The restore mark\"."
  (let ((mark (concat "Techo-Mark: " techo-tags-test-mark)))
    (pcase-dolist
        (`(,bytes . ,want)
         `((,(concat "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n" mark
                     "\r\n\r\n{\"renamed\":500,\"left\":700}")
            counted ready nil ((rewrite)) t)
           (,(concat "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n" mark
                     "\r\n\r\n{\"renamed\":0,\"left\":0}")
            counted finished nil ((rewrite) (tell finished) (poll finished)) nil)
           (,(techo-tags-test-bulk-problem 400 "Bad Request" "invalid_request")
            refused refused refused ((tell refused)) nil)
           (,(techo-tags-test-bulk-problem 401 "Unauthorized" "unauthorized"
                                           "WWW-Authenticate: Bearer")
            unauthorized stalled unauthorized ((tell stalled)) nil)
           (,(techo-tags-test-bulk-problem 404 "Not Found" "not_found" mark)
            no-route stalled no-route ((tell stalled)) nil)
           (,(techo-tags-test-bulk-problem 405 "Method Not Allowed" "method_not_allowed" "Allow: GET")
            no-route stalled no-route ((tell stalled)) nil)
           (,(techo-tags-test-bulk-problem 409 "Conflict" "wrong_state" mark)
            unexpected stalled unexpected ((tell stalled)) nil)
           (,(techo-tags-test-bulk-problem 412 "Precondition Failed" "restored"
                                           "Techo-Mark: 00000000000000b1")
            restored ready nil ((poll restored)) t)
           (,(techo-tags-test-bulk-problem 413 "Content Too Large" "payload_too_large")
            refused refused too-large ((tell refused)) nil)
           (,(techo-tags-test-bulk-problem 415 "Unsupported Media Type" "unsupported_media_type")
            unexpected stalled unexpected ((tell stalled)) nil)
           (,(techo-tags-test-bulk-problem 500 "Internal Server Error" "internal")
            again ready nil ((wait)) t)
           (,(techo-tags-test-bulk-problem 503 "Service Unavailable" "unavailable" "Retry-After: 2")
            again ready nil ((wait)) t)
           (,(techo-tags-test-bulk-problem 504 "Gateway Timeout" "timeout")
            again ready nil ((wait)) t)))
      (let ((status (substring bytes 9 12)))
        (should (equal (cons status (techo-tags-test-bulk-row (techo-tags-test-bulk-wire 'rename bytes)))
                       (cons status want))))))
  (should (equal (techo-tags-test-bulk-wire
                  'remove "HTTP/1.1 200 OK\r\n\r\n{\"removed\":12,\"left\":0}")
                 '(:outcome counted :status 200 :code nil :mark nil :may-run nil
                            :changed 12 :left 0))))

(ert-deftest techo-tags-test-bulk-answers-that-are-not-techo-s ()
  "A 4xx without a code is not Techo's (the guide): it never ends a command.
An empty code is none.  Nor does a 200 that does not count, a 429 or a
5xx, a proxy's too: the call goes again."
  (pcase-dolist
      (`(,bytes . ,want)
       '(("HTTP/1.1 400 Bad Request\r\n\r\n<html>" unexpected stalled)
         ("HTTP/1.1 413 Too Large\r\n\r\n" unexpected stalled)
         ("HTTP/1.1 404 Not Found\r\n\r\n[]" unexpected stalled)
         ("HTTP/1.1 412 Precondition Failed\r\n\r\n" unexpected stalled)
         ("HTTP/1.1 400 Bad Request\r\n\r\n{\"code\":\"\"}" unexpected stalled)
         ("HTTP/1.1 302 Found\r\n\r\n" unexpected stalled)
         ("HTTP/1.1 502 Bad Gateway\r\n\r\n" again ready)
         ("HTTP/1.1 599 Odd\r\n\r\n" again ready)
         ("HTTP/1.1 429 Too Many Requests\r\n\r\n" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n<html>" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n{\"left\":0}" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n{\"removed\":1,\"left\":0}" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n{\"renamed\":1,\"left\":-1}" again ready)
         ("HTTP/1.1 200 OK\r\n\r\n{\"renamed\":1,\"left\":null}" again ready)))
    (should (equal (cons bytes (seq-take (techo-tags-test-bulk-row
                                          (techo-tags-test-bulk-wire 'rename bytes))
                                         2))
                   (cons bytes want)))))

(defun techo-tags-test-bulk-traced (file)
  "Return the refusals in FILE, a server's exported trace: (SENT ANSWER) each.
SENT is the mark the request that got ANSWER, an alist, was sent with."
  (let ((out nil))
    (dolist (run (append (alist-get 'runs (with-temp-buffer
                                            (insert-file-contents
                                             (expand-file-name
                                              (concat "../.plans/request-traces/" file)
                                              techo-tags-test-directory))
                                            (json-parse-buffer :object-type 'alist :null-object nil)))
                         nil))
      (dolist (trace (append (alist-get 'traces run) nil))
        (dolist (step (append (alist-get 'steps trace) nil))
          (let ((answer (alist-get 'answer step)))
            (when (and (equal (alist-get 'step step) "arrive") answer
                       (<= 400 (alist-get 'status answer)))
              (cl-pushnew (list (alist-get 'mark step) answer) out :test #'equal))))))
    (nreverse out)))

(ert-deftest techo-tags-test-bulk-answer-rows-from-the-traces ()
  "Refusals the server's exported traces hold, taken as answers to a call.
The traces have no tag command: these are a node's and a link's
requests, their status, code and mark as this build gave them."
  (let ((rows nil))
    (dolist (file '("restore-clients.json" "own.json"))
      (pcase-dolist (`(,sent ,answer) (techo-tags-test-bulk-traced file))
        (let ((status (alist-get 'status answer)) (code (alist-get 'code answer)))
          (cl-pushnew
           (cons status
                 (cons code
                       (seq-take (techo-tags-test-bulk-row
                                  (techo-tags-bulk-answer 'rename status answer
                                                          (alist-get 'mark answer))
                                  sent)
                                 3)))
           rows :test #'equal))))
    (should (equal (sort rows (lambda (a b) (string< (format "%S" a) (format "%S" b))))
                   '((404 "not_found" no-route stalled no-route)
                     (409 "invalid_parent" unexpected stalled unexpected)
                     (412 "precondition_failed" unexpected stalled unexpected)
                     (412 "restored" restored ready nil))))))

;;; The record's end

(ert-deftest techo-tags-test-bulk-record-ends-with-carriers-settled-and-the-feed-past ()
  "Both are needed, in either order; only then may the record go."
  (let ((finished (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch
                                           '(left 0 nil (("x1" ["old"]) ("x2" ["old"])))))
        (fed '(feed :asked 1 :latest 30 :through 30))
        (refused (lambda (rid) (list 'settled :rid rid :tags ["old"] :applied nil))))
    (should-not (techo-tags-bulk-ended-p finished))
    (dolist (events (list (list fed (funcall refused "x1") (funcall refused "x2"))
                          (list (funcall refused "x1") (funcall refused "x2") fed)
                          (list (funcall refused "x1") fed (funcall refused "x2"))))
      (let ((record finished))
        (cl-loop for (event . more) on events
                 for step = (techo-tags-test-bulk-take record event)
                 do (setq record (plist-get step :record))
                 (should (equal (plist-get step :effects) (and (null more) '((ended)))))
                 (should (eq (and (techo-tags-bulk-ended-p record) t) (null more))))))
    ;; A landing ends nothing: the sweep is owed, and the feed is asked again after it.
    (let ((record (techo-tags-test-bulk-go finished fed (funcall refused "x1")
                                           (techo-tags-test-bulk-landed "x2" ["old"]))))
      (should-not (techo-tags-bulk-ended-p record))
      (setq record (techo-tags-test-bulk-go record 'dispatch '(left 0)))
      (should-not (techo-tags-bulk-ended-p (techo-tags-test-bulk-go record fed)))
      (should (techo-tags-bulk-ended-p
               (techo-tags-test-bulk-go record '(feed :asked 2 :latest 31 :through 31)))))))

(ert-deftest techo-tags-test-bulk-feed-is-past-only-by-a-page-asked-after-the-end ()
  "A page asked before the last answer proves nothing, however far it goes.
A page that is not the last sets how far the feed must come."
  (let ((finished (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 0))))
    (should (eq (techo-tags-test-bulk-go finished '(feed :asked 0 :latest 30 :through 30)) finished))
    (let ((record (techo-tags-test-bulk-go finished '(feed :asked 1 :latest 30 :through 12))))
      (should-not (techo-tags-bulk-ended-p record))
      (should-not (techo-tags-bulk-ended-p
                   (techo-tags-test-bulk-go record '(feed :asked 1 :latest 40 :through 29))))
      ;; The account moved on to 40 meanwhile: 30 is still far enough.
      (should (techo-tags-bulk-ended-p
               (techo-tags-test-bulk-go record '(feed :asked 1 :latest 40 :through 30))))
      ;; A database restored since, its feed shorter: its own end is.
      (should (techo-tags-bulk-ended-p
               (techo-tags-test-bulk-go record '(feed :asked 1 :latest 9 :through 9))))))
  (dolist (events '((dispatch) (dispatch (left 1)) (cancel)))
    (let ((record (apply #'techo-tags-test-bulk-go (techo-tags-test-bulk-issue) events)))
      (should (eq (techo-tags-test-bulk-go record '(feed :asked 0 :latest 9 :through 9)) record)))))

(ert-deftest techo-tags-test-bulk-feed-page-of-another-command-or-database ()
  "Neither ends the record.
Not a page asked for the command before it, nor one of a database not
synced to, nor a place past the page's own end."
  (let ((finished (techo-tags-test-bulk-go (techo-tags-test-bulk-issue) 'dispatch '(left 0))))
    (dolist (more '((:command 4) (:mark "00000000000000b1") (:synced "00000000000000b1")
                    (:syncing t) (:through 30)))
      (should (eq (techo-tags-test-bulk-go
                   finished (append '(feed) more '(:asked 1 :latest 9 :through 9)))
                  finished)))
    (should (techo-tags-bulk-ended-p
             (techo-tags-test-bulk-go finished '(feed :asked 1 :latest 9 :through 9))))))

;;; Every event in every state

(defun techo-tags-test-bulk-check (before event after)
  "Hold the step from BEFORE by EVENT, as taken, to AFTER: the model's `check'."
  (let* ((record (plist-get after :record)) (effects (plist-get after :effects))
         (call (cdr (assq 'call effects))) (name (car event)) (data (cdr event))
         (was (plist-get before :phase)) (is (plist-get record :phase))
         (live (and (eq name 'answer) (eq was 'calling)
                    (eql (plist-get data :token) (plist-get before :token))))
         (answer (plist-get data :answer)))
    (when (and (eq name 'settled) (eq was 'calling) (plist-get data :applied))
      (should (plist-get record :owed)))
    (when (and (eq is 'finished) (eq name 'answer) live)
      (should (equal (plist-get record :carriers) (mapcar #'car (plist-get data :requests)))))
    (dolist (key '(:kind :from :to :seq :budget))
      (should (equal (plist-get record key) (plist-get before key))))
    (should (<= (plist-get record :sends) (plist-get record :budget)))
    (should (eq (eq is 'calling) (and (plist-get record :token) t)))
    (when call
      (should (memq was '(waiting ready)))
      (should (eq is 'calling))
      (should (equal (plist-get call :object) '((from . "old") (to . "New"))))
      (should (= (plist-get call :token) (plist-get record :token)
                 (1+ (plist-get before :tokens))))
      (should (= (plist-get record :sends) (1+ (plist-get before :sends)))))
    (when (and (eq is 'calling) (not (eq was 'calling))) (should call))
    (when (< (plist-get record :sends) (plist-get before :sends))
      (should (and (eq name 'resume) (eq was 'stalled) (zerop (plist-get record :sends)))))
    (when (eq name 'restart)
      (should (eq is (if (eq was 'calling) 'ready was)))
      (should (= (plist-get record :sends) (plist-get before :sends))))
    (when (and (eq name 'answer) (not live))
      (should (and (eq record before) (null effects))))
    (should (eq (and (assq 'rewrite effects) t)
                (and (plist-get record :taken) (not (plist-get before :taken)))))
    (when (assq 'rewrite effects)
      (should (and live (eq (plist-get answer :outcome) 'counted))))
    (when (and (eq is 'finished) (not (eq was 'finished)))
      (should (and live (eq (plist-get answer :outcome) 'counted) (eql (plist-get answer :left) 0)
                   (not (plist-get before :owed)))))
    (when (memq was '(refused cancelled)) (should (and (eq is was) (not call))))
    (when (and (eq is 'refused) (not (eq was 'refused)))
      (should (and live (memql (plist-get answer :status) '(400 413)) (plist-get answer :code))))
    (when (eq is 'stalled) (should (plist-get record :why)))
    (when (assq 'ended effects)
      (should (and (eq is 'finished) (null (plist-get record :carriers)) (plist-get record :fed))))))

(ert-deftest techo-tags-test-bulk-every-event-in-every-state ()
  "The model's safety checks, over every event in every state three calls reach."
  (let* ((start (techo-tags-bulk--put (techo-tags-test-bulk-issue) :budget 3))
         (seen (make-hash-table :test #'equal)) (queue (list start)) (phases nil)
         (events `(dispatch (dispatch :work ((:id "x" :seq 1 :state out))) restart resume cancel
                            (left 0) (left 0 nil (("x1" ["old"]))) (left 2) (status nil)
                            (status 400 "invalid_request") (status 400) (status 502) (status 401 "unauthorized")
                            (status 404 "not_found") (status 412 "restored") (status 503 "unavailable")
                            ,(techo-tags-test-bulk-landed "x1" ["old"])
                            (settled :rid "x1" :tags ["old"] :applied nil)
                            (feed :asked 1 :latest 9 :through 9) (feed :asked 2 :latest 9 :through 5))))
    (puthash start t seen)
    (while queue
      (let ((record (pop queue)))
        (cl-pushnew (plist-get record :phase) phases)
        ;; Every call made so far may be answered, the live one or not.
        (dolist (event (append (cl-loop for token from 1 to (plist-get record :tokens)
                                        collect `(left 0 ,token) collect `(left 1 ,token))
                               events))
          (let* ((event (techo-tags-test-bulk-event record event))
                 (step (techo-tags-bulk-step record (car event) (cdr event)))
                 (after (plist-get step :record)))
            (techo-tags-test-bulk-check record event step)
            (unless (or (gethash after seen) (> (plist-get after :tokens) 3))
              (puthash after t seen)
              (push after queue))))))
    (should (seq-set-equal-p phases techo-tags-bulk-phases))
    (should (> (hash-table-count seen) 500))))

(ert-deftest techo-tags-test-bulk-an-unknown-event-stops ()
  "An event the step does not know is an error, never passed over."
  (should-error (techo-tags-bulk-step (techo-tags-test-bulk-issue) 'finish nil)
                :type 'techo-tags-bulk-error)
  (should-error (techo-tags-bulk-step nil 'dispatch '(:work nil)) :type 'techo-tags-bulk-error))

(ert-deftest techo-tags-test-bulk-words ()
  "The person is told what each end means: this test holds the words."
  (let ((record (techo-tags-test-bulk-issue)))
    (cl-flet ((words (&rest events)
                (let ((step (apply #'techo-tags-test-bulk-take record events)))
                  (techo-tags-bulk-words (plist-get step :record)
                                         (assq 'tell (plist-get step :effects))))))
      (should (equal (words 'dispatch '(left 0))
                     "Renaming the tag \"old\" to \"New\": done; Techo says no node is left with it"))
      (should (equal (words 'dispatch '(left 3))
                     "Renaming the tag \"old\" to \"New\": under way, 3 nodes left"))
      (should (string-match-p "refused it (400 invalid_request)"
                              (words 'dispatch '(status 400 "invalid_request"))))
      (should (string-match-p "(401 unauthorized): log in, then resume it"
                              (words 'dispatch '(status 401 "unauthorized"))))
      (should (string-match-p "a call already sent may still change nodes.*stays changed"
                              (words 'dispatch 'cancel)))
      ;; A call with no answer, or none of Techo's, may run yet; one answered may not.
      (dolist (events '((dispatch (status nil) cancel) (dispatch restart cancel)
                        (dispatch (status 504 "timeout") dispatch (left 1) cancel)
                        (dispatch (status 400) cancel)))
        (should (string-match-p "a call already sent may still" (apply #'words events))))
      (dolist (events '((cancel) (dispatch (left 1) cancel) (dispatch (status 503 "unavailable") cancel)
                        (dispatch (status 404 "not_found") cancel)))
        (should-not (string-match-p "already sent" (apply #'words events))))
      (should (string-match-p "refused it.*stays changed"
                              (words 'dispatch '(left 3) 'dispatch '(status 400 "invalid_request"))))
      (should-not (string-match-p "stays changed"
                                  (words 'dispatch '(status 400 "invalid_request"))))
      (let ((record (techo-tags-bulk--put record :budget 2)))
        (should (equal (techo-tags-bulk-words
                        (techo-tags-test-bulk-go record 'dispatch '(left 7) 'dispatch
                                                 '(status 503 "unavailable") 'dispatch))
                       "Renaming the tag \"old\" to \"New\": stopped after 2 calls, 7 left \
(the last answer was 503 unavailable); resume it to go on")))
      (should (equal (words 'resume) "It is not stopped, so there is nothing to resume"))
      (should (equal (words 'dispatch '(left 0) 'cancel 'cancel) "It has ended already")))
    (should (equal (techo-tags-bulk-words nil '(tell not-issued :reason same-tag))
                   "The two names are one tag to Techo; nothing was sent"))
    (should (equal (techo-tags-bulk-words
                    nil (list 'tell 'not-issued :reason 'refused-word
                              :refused (techo-tags-refused-word [" "] nil)))
                   "Techo would refuse the new name: its tag \" \" is empty, or only spaces; \
nothing was sent"))))

(provide 'techo-tags-test)

;;; techo-tags-test.el ends here
