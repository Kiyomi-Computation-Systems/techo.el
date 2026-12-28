;;; techo-tags-test.el --- Tests for techo-tags.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The tag core (`techo-tags.el', slice M4a1).  Three parts:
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

(provide 'techo-tags-test)

;;; techo-tags-test.el ends here
