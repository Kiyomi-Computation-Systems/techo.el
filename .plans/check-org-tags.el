;;; check-org-tags.el --- Org tag boundary specifications -*- lexical-binding: t; -*-

(require 'ert)
(load (expand-file-name "org-tags.el" (file-name-directory (or load-file-name buffer-file-name))) nil t)
(load (expand-file-name "tag-normalize.el" (file-name-directory (or load-file-name buffer-file-name))) nil t)
(load (expand-file-name "probe-task-promotion.el" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro techo-org-test-buffer (text &rest body)
  (declare (indent 1))
  `(with-temp-buffer
     (org-mode)
     (insert ,text)
     (goto-char (point-min))
     (set-buffer-modified-p nil)
     ,@body))

(defun techo-org-test-read (text)
  "Read the tag field at the start of an Org buffer holding TEXT."
  (techo-org-test-buffer text (techo-org-tags-read)))

(ert-deftest techo-tags-direct-property-only ()
  (techo-org-test-buffer "* Parent\n:PROPERTIES:\n:TECHO_TAGS: [\"parent\"]\n:END:\n** Child\n"
    (re-search-forward "^\\*\\* Child")
    (should (equal (techo-org-tags-read) '(:status absent)))))

(ert-deftest techo-tags-duplicate-property-invalid ()
  (techo-org-test-buffer ":PROPERTIES:\n:TECHO_TAGS: [\"one\"]\n:TECHO_TAGS: [\"two\"]\n:END:\n"
    (should (equal (techo-org-tags-read) '(:status invalid)))))

(ert-deftest techo-tags-continuation-invalid ()
  (techo-org-test-buffer ":PROPERTIES:\n:TECHO_TAGS+: [\"two\"]\n:END:\n"
    (should (equal (techo-org-tags-read) '(:status invalid)))))

(ert-deftest techo-tags-unicode-file-read-is-pure ()
  (techo-org-test-buffer ":PROPERTIES:\n:TECHO_TAGS: [\"c++\",\"a:b\",\"日本\",\"❤\"]\n:END:\n#+title: Note\n"
    (let ((before (buffer-string)) (at (point)))
      (should (equal (list (techo-org-tags-read) (buffer-string) (point) (buffer-modified-p))
                     (list '(:status present :tags ["c++" "a:b" "日本" "❤"]) before at nil))))))

(ert-deftest techo-tags-empty-is-present ()
  (techo-org-test-buffer ":PROPERTIES:\n:TECHO_TAGS: []\n:END:\n"
    (should (equal (techo-org-tags-read) '(:status present :tags [])))))

(ert-deftest techo-tags-json-escaping-round-trip ()
  (let ((tags ["quote\"backslash\\" "a:b" "日本"]))
    (should (equal (techo-org-tags-decode (techo-org-tags-encode tags))
                   (list :status 'present :tags tags)))))

(ert-deftest techo-tags-native-labels-are-not-node-tags ()
  (techo-org-test-buffer "#+FILETAGS: :file:\n* Task :native:\n:PROPERTIES:\n:ID: task\n:END:\n"
    (re-search-forward "^\\* Task")
    (should (equal (techo-org-tags-read) '(:status absent)))))

(ert-deftest techo-tags-unterminated-drawer-invalid ()
  (techo-org-test-buffer ":PROPERTIES:\n:TECHO_TAGS: [\"work\"]\n#+title: Broken\n"
    (should (equal (techo-org-tags-read) '(:status invalid)))))

(ert-deftest techo-tags-property-key-any-case ()
  (should (equal (mapcar #'techo-org-test-read
                         '(":PROPERTIES:\n:TECHO_TAGS: [\"a\"]\n:END:\n"
                           ":PROPERTIES:\n:techo_tags: [\"a\"]\n:END:\n"
                           ":PROPERTIES:\n:TECHO_TAGS: [\"a\"]\n:techo_tags: [\"b\"]\n:END:\n"))
                 '((:status present :tags ["a"]) (:status present :tags ["a"]) (:status invalid)))))

(ert-deftest techo-tags-unterminated-heading-drawer-invalid ()
  (should (equal (mapcar #'techo-org-test-read
                         '("* Task\n:PROPERTIES:\n:TECHO_TAGS: [\"work\"]\n:END:\n"
                           "* Task\n:PROPERTIES:\n:TECHO_TAGS: [\"work\"]\nProse.\n"
                           "* Task\nProse.\n"))
                 '((:status present :tags ["work"]) (:status invalid) (:status absent)))))

(ert-deftest techo-tags-drawer-after-planning-line ()
  (let ((heading "* TODO Task\nSCHEDULED: <2026-12-01 Tue> DEADLINE: <2026-12-04 Fri>\n"))
    (should (equal (mapcar (lambda (rest) (techo-org-test-read (concat heading rest)))
                           '(":PROPERTIES:\n:TECHO_TAGS: [\"work\"]\n:END:\n"
                             ":PROPERTIES:\n:TECHO_TAGS: [\"work\"]\nProse.\n"
                             "Prose.\n"))
                   '((:status present :tags ["work"]) (:status invalid) (:status absent))))))

(ert-deftest techo-tags-indented-unterminated-drawer-invalid ()
  (should (equal (mapcar #'techo-org-test-read
                         '("  :PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\n#+title: Broken\n"
                           "\t:PROPERTIES:\n\t:TECHO_TAGS: [\"work\"]\n#+title: Broken\n"
                           ":PROPERTIES:  \n:TECHO_TAGS: [\"work\"]\n#+title: Broken\n"
                           ":properties:\n:TECHO_TAGS: [\"work\"]\n#+title: Broken\n"
                           "* Task\n  :PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\nProse.\n"
                           "* TODO Task\n  SCHEDULED: <2026-12-01 Tue>\n  :PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\nProse.\n"
                           "* Task\n  :PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\n  :END:\n"
                           "* Task\n  Prose about :PROPERTIES: drawers.\n"))
                 '((:status invalid) (:status invalid) (:status invalid) (:status invalid)
                   (:status invalid) (:status invalid) (:status present :tags ["work"]) (:status absent)))))

(ert-deftest techo-tags-indented-property-lines ()
  (should (equal (mapcar #'techo-org-test-read
                         '("* Task\n  :PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\n  :END:\n"
                           "* Task\n\t:PROPERTIES:\n\t:TECHO_TAGS: [\"work\"]\n\t:END:\n"
                           ":PROPERTIES:\n  :TECHO_TAGS: [\"work\"]\n:END:\n"
                           ":PROPERTIES:\n  :TECHO_TAGS: [\"a\"]\n:TECHO_TAGS: [\"b\"]\n:END:\n"
                           ":PROPERTIES:\n:TECHO_TAGS: [\"a\"]\n\t:TECHO_TAGS+: [\"b\"]\n:END:\n"
                           "* Task\n  :PROPERTIES:\n  :TECHO_TAGS: broken\n  :END:\n"))
                 '((:status present :tags ["work"]) (:status present :tags ["work"])
                   (:status present :tags ["work"]) (:status invalid) (:status invalid) (:status invalid)))))

(ert-deftest techo-tags-invalid-json-shapes ()
  (dolist (text '("null" "false" "{}" "\"work\"" "[1]" "[] true" "[" "nil"))
    (should (equal (techo-org-tags-decode text) '(:status invalid)))))

(ert-deftest techo-tags-fifty-raw-members-accepted ()
  (let ((tags (make-vector 50 "work")))
    (should (equal (techo-org-tags-decode (techo-org-tags-encode tags))
                   (list :status 'present :tags tags)))))

(ert-deftest techo-tags-fifty-one-raw-members-refused ()
  (let ((json (decode-coding-string (json-serialize (make-vector 51 "work")) 'utf-8)))
    (should (equal (techo-org-tags-decode json) '(:status invalid)))))

(ert-deftest techo-tags-raw-length-cap ()
  (let ((json (decode-coding-string (json-serialize (vector (make-string 257 ?a))) 'utf-8)))
    (should (equal (techo-org-tags-decode json) '(:status invalid)))))

(ert-deftest techo-tags-raw-limit-accepted-before-folding ()
  (let* ((tags (vector (concat (make-string 252 ?\s) "work")))
         (actual (condition-case err
                     (techo-org-tags-decode (techo-org-tags-encode tags))
                   (error (list 'unexpected-refusal (error-message-string err))))))
    (should (equal actual (list :status 'present :tags tags)))))

(defconst techo-org-test-heading
  "* TODO First :native:\n:PROPERTIES:\n:ID: first\n:TECHO_TAGS: [\"old\"]\n:CLIENT: Maya\n:END:\nProse.\n** Local checklist\n- [ ] Paper\n")
(defconst techo-org-test-sibling
  "* TODO Second :keep:\n:PROPERTIES:\n:ID: second\n:TECHO_TAGS: [\"sibling\"]\n:END:\nUnrelated.\n")

(ert-deftest techo-tags-write-preserves-siblings-and-prose ()
  (techo-org-test-buffer (concat techo-org-test-heading techo-org-test-sibling)
    (let* ((expected (techo-org-tags-node-text))
           (result (techo-org-tags-write "first" expected ["c++" "日本" "❤"]))
           (wanted (concat (string-replace "[\"old\"]" "[\"c++\",\"日本\",\"❤\"]" techo-org-test-heading)
                           techo-org-test-sibling)))
      (should (equal (list result (buffer-string)) (list 'written wanted))))))

(ert-deftest techo-tags-write-file-property ()
  (techo-org-test-buffer ":PROPERTIES:\n:ID: file\n:TECHO_TAGS: [\"old\"]\n:END:\n#+title: Note\n* Body\nProse\n"
    (let ((before (buffer-string)))
      (should (equal (list (techo-org-tags-write "file" before []) (buffer-string))
                     (list 'written (string-replace "[\"old\"]" "[]" before)))))))

(ert-deftest techo-tags-write-defers-modified-buffer ()
  (techo-org-test-buffer techo-org-test-heading
    (let ((expected (techo-org-tags-node-text)))
      (goto-char (point-max)) (insert "Unsaved.\n")
      (let ((before (buffer-string)))
        (should (equal (list (techo-org-tags-write "first" expected ["remote"]) (buffer-string))
                       (list 'deferred before)))))))

(ert-deftest techo-tags-write-refuses-stale-node ()
  (techo-org-test-buffer techo-org-test-heading
    (let ((expected (techo-org-tags-node-text)))
      (goto-char (point-max)) (insert "Saved elsewhere.\n") (set-buffer-modified-p nil)
      (let ((before (buffer-string)))
        (should (equal (list (techo-org-tags-write "first" expected ["remote"]) (buffer-string))
                       (list 'review before)))))))

(ert-deftest techo-tags-write-refuses-duplicate-id ()
  (techo-org-test-buffer (concat techo-org-test-heading techo-org-test-heading)
    (let ((expected (techo-org-tags-node-text)) (before (buffer-string)))
      (should (equal (list (techo-org-tags-write "first" expected ["remote"]) (buffer-string))
                     (list 'review before))))))

(ert-deftest techo-tags-write-refuses-invalid-property ()
  (techo-org-test-buffer (string-replace "[\"old\"]" "broken" techo-org-test-heading)
    (let ((before (buffer-string)))
      (should (equal (list (techo-org-tags-write "first" (techo-org-tags-node-text) ["remote"])
                          (buffer-string)) (list 'invalid before))))))

(ert-deftest techo-tags-write-rejects-invalid-array-without-edit ()
  (techo-org-test-buffer techo-org-test-heading
    (let* ((before (buffer-string))
           (result (condition-case err
                       (techo-org-tags-write "first" (techo-org-tags-node-text) [1])
                     (error (list 'refused (error-message-string err))))))
      (should (equal (list result (buffer-string))
                     (list '(refused "Invalid tag array") before))))))

(ert-deftest techo-tags-write-refuses-missing-id ()
  (techo-org-test-buffer techo-org-test-heading
    (let ((before (buffer-string)))
      (should (equal (list (techo-org-tags-write "missing" (techo-org-tags-node-text) ["remote"])
                          (buffer-string)) (list 'review before))))))

(defun techo-org-test-write (text tags)
  "Write TAGS to node first, at the start of an Org buffer holding TEXT.
Return the outcome, whether the text changed, and the field read back."
  (techo-org-test-buffer text
    (list (condition-case err (techo-org-tags-write "first" (techo-org-tags-node-text) tags)
            (error (list 'refused (error-message-string err))))
          (if (equal (buffer-string) text) 'unchanged 'changed)
          (progn (goto-char (point-min)) (techo-org-tags-read)))))

(defun techo-org-test-tags (n)
  "Return a vector of N distinct tags."
  (vconcat (mapcar (lambda (i) (format "t%d" i)) (number-sequence 1 n))))

(ert-deftest techo-tags-write-member-count-cap ()
  (let ((refused '((refused "Invalid tag array") unchanged (:status present :tags ["old"]))))
    (should (equal (mapcar (lambda (tags) (techo-org-test-write techo-org-test-heading tags))
                           (list (techo-org-test-tags 50) (techo-org-test-tags 51)
                                 (techo-org-test-tags 52) (make-vector 51 "work")))
                   (list `(written changed (:status present :tags ,(techo-org-test-tags 50)))
                         refused refused refused)))))

(ert-deftest techo-tags-write-member-length-cap ()
  (let ((refused '((refused "Invalid tag array") unchanged (:status present :tags ["old"])))
        (ascii (make-string 256 ?a))
        (wide (make-string 256 ?日)))
    (should (equal (mapcar (lambda (tags) (techo-org-test-write techo-org-test-heading tags))
                           (list (vector ascii) (vector "work" wide)
                                 (vector (make-string 257 ?a)) (vector "work" (make-string 257 ?a))
                                 (vector (make-string 257 ?日))))
                   (list `(written changed (:status present :tags ,(vector ascii)))
                         `(written changed (:status present :tags ,(vector "work" wide)))
                         refused refused refused)))))

(ert-deftest techo-tags-write-indented-drawer ()
  (let ((org-adapt-indentation t)
        (node "* Task\n  :PROPERTIES:\n  :ID: first\n  :TECHO_TAGS: %s\n  :END:\nProse.\n"))
    (should (equal (mapcar (lambda (value)
                             (techo-org-test-buffer (format node value)
                               (list (techo-org-tags-write "first" (techo-org-tags-node-text) ["new"])
                                     (buffer-string) (techo-org-tags-read))))
                           '("[\"old\"]" "broken"))
                   (list (list 'written (format node "[\"new\"]") '(:status present :tags ["new"]))
                         (list 'invalid (format node "broken") '(:status invalid)))))))

(ert-deftest techo-tags-write-through-narrowing ()
  (techo-org-test-buffer (concat techo-org-test-heading techo-org-test-sibling)
    (let ((expected (techo-org-tags-node-text)))
      (search-forward "Unrelated.")
      (goto-char (match-beginning 0))
      (org-narrow-to-subtree)
      (let ((view (buffer-string)))
        (should (equal (list (techo-org-tags-write "first" expected ["new" "more"])
                             (buffer-string) (looking-at-p "Unrelated"))
                       (list 'written view t)))
        (widen)
        (should (equal (buffer-string)
                       (concat (string-replace "[\"old\"]" "[\"new\",\"more\"]" techo-org-test-heading)
                               techo-org-test-sibling))))))
  (techo-org-test-buffer (concat techo-org-test-heading techo-org-test-heading)
    (let ((expected (techo-org-tags-node-text)) (before (buffer-string)))
      (org-narrow-to-subtree)
      (should (equal (list (techo-org-tags-write "first" expected ["new"]) (progn (widen) (buffer-string)))
                     (list 'review before)))))
  (techo-org-test-buffer ":PROPERTIES:\n:ID: file\n:TECHO_TAGS: [\"old\"]\n:END:\n#+title: Note\n* Body\nProse\n"
    (let ((before (buffer-string)))
      (re-search-forward "^\\* Body")
      (org-narrow-to-subtree)
      (should (equal (list (techo-org-tags-write "file" before ["new"]) (progn (widen) (buffer-string)))
                     (list 'written (string-replace "[\"old\"]" "[\"new\"]" before)))))))

(defun techo-org-test-interrupted-write (text n)
  "Write to node first in TEXT; signal an error after the Nth buffer change.
Return the outcome, the text, the field read back and the changes seen."
  (techo-org-test-buffer text
    (let ((expected (techo-org-tags-node-text)) (changes 0))
      (add-hook 'after-change-functions
                (lambda (&rest _)
                  (when (= (setq changes (1+ changes)) n) (error "Interrupted")))
                nil t)
      (list (condition-case err (techo-org-tags-write "first" expected ["new"])
              (error (error-message-string err)))
            (buffer-string) (techo-org-tags-read) changes))))

(ert-deftest techo-tags-write-interrupted-changes-nothing ()
  (dolist (text (list techo-org-test-heading
                      (string-replace ":TECHO_TAGS: [\"old\"]\n" "" techo-org-test-heading)))
    (let ((field (techo-org-test-read text))
          (changes (nth 3 (techo-org-test-interrupted-write text 0))))
      (should (< 1 changes))
      (dotimes (i changes)
        (should (equal (butlast (techo-org-test-interrupted-write text (1+ i)))
                       (list "Interrupted" text field)))))))

(ert-deftest techo-tags-safe-ascii-preview ()
  (should (equal (techo-tag-preview-safe " Work  Space ") "work-space")))

(ert-deftest techo-tags-safe-unicode-preview-unverified ()
  (should (equal (mapcar #'techo-tag-preview-safe '("日本" "A\u0897" "\u1680Σ"))
                 '(unverified unverified unverified))))

(ert-deftest techo-tags-safe-ascii-refuses-control ()
  (should (equal (techo-tag-preview-safe "a\tb") 'invalid)))

(ert-deftest techo-tags-safe-ascii-refuses-delete ()
  (should (equal (mapcar #'techo-tag-preview-safe (list (string ?a ?~ ?b) (string ?a 127 ?b)))
                 '("a~b" invalid))))

(ert-deftest techo-tags-safe-ascii-folded-length-cap ()
  (should (equal (mapcar #'techo-tag-preview-safe
                         (list (concat " " (make-string 64 ?W) " ")
                               (concat " " (make-string 65 ?W) " ")))
                 (list (make-string 64 ?w) 'invalid))))

(ert-deftest techo-tags-safe-ascii-raw-length-cap ()
  (should (equal (mapcar #'techo-tag-preview-safe
                         (list (concat (make-string 252 ?\s) "work")
                               (concat (make-string 253 ?\s) "work")))
                 '("work" invalid))))

(ert-deftest techo-tags-safe-ascii-independent-of-buffer-case-table ()
  (let ((table (copy-case-table (standard-case-table))))
    (set-case-syntax-pair ?A ?z table)
    (with-case-table table
      (should (equal (techo-tag-preview-safe "A") "a")))))

(ert-deftest techo-tags-safe-ascii-refuses-empty ()
  (should (equal (mapcar #'techo-tag-preview-safe '("" " " "   " "a" " a " "A"))
                 '(invalid invalid invalid "a" "a" "a"))))

(ert-deftest techo-tags-safe-ascii-refuses-every-control ()
  (should (equal (cl-remove-if (lambda (c)
                                 (equal (mapcar #'techo-tag-preview-safe
                                                (list (string ?a c ?b) (string c ?a) (string ?a c)))
                                        '(invalid invalid invalid)))
                               (append (number-sequence 0 31) '(127)))
                 nil))
  (should (equal (mapcar #'techo-tag-preview-safe (list (string ?a 32 ?b) (string ?a 33 ?b) (string ?a 126 ?b)))
                 '("a-b" "a!b" "a~b"))))

(ert-deftest techo-tags-safe-preview-proves-only-ascii ()
  (should (equal (mapcar #'techo-tag-preview-safe
                         (list (string ?A 126 ?B) (string ?a 127 ?b) (string ?a #x80 ?b) (string ?a #x9f ?b)
                               (string ?a #xa0 ?b) "À" "é" "ÿ" "Ā" "Workê"))
                 '("a~b" invalid unverified unverified unverified unverified unverified unverified
                   unverified unverified))))

(ert-deftest techo-tags-safe-ascii-hyphens-not-trimmed ()
  (should (equal (mapcar #'techo-tag-preview-safe '("-work-" " -work- " "- work -" "-work" "work-" "-" "---"))
                 '("-work-" "-work-" "--work--" "-work" "work-" "-" "---"))))

(ert-deftest techo-tags-safe-ascii-only-spaces-collapse ()
  (should (equal (mapcar #'techo-tag-preview-safe '("a--b" "a---b" "a - b" "a-b" "a  b"))
                 '("a--b" "a---b" "a---b" "a-b" "a-b"))))

(ert-deftest techo-tags-known-words-and-new-ascii-provable ()
  (should (equal (mapcar (lambda (s) (techo-tag-preview-with-known s '("日本" "σ")))
                        '("日本" "σ" "Work Space"))
                 '("日本" "σ" "work-space"))))

(ert-deftest techo-tags-unproved-word-not-trusted-by-known-data ()
  (should (equal (techo-tag-preview-with-known "\u1680Σ" '("日本")) 'unverified)))

(ert-deftest techo-tags-candidate-agrees-on-ascii ()
  (let ((inputs (list (make-string 64 ?W) (make-string 65 ?W) (concat " " (make-string 64 ?W) " ")
                      (concat (make-string 252 ?\s) "work") (concat (make-string 253 ?\s) "work")
                      "" "   " "a\tb" (string ?a 127 ?b) " Work  Space " "-work-" "a - b" "c++" "a:b"))
        (expected (list (make-string 64 ?w) 'invalid (make-string 64 ?w) "work" 'invalid
                        'invalid 'invalid 'invalid 'invalid "work-space" "-work-" "a---b" "c++" "a:b")))
    (should (equal (mapcar #'techo-tag-preview-safe inputs) expected))
    (should (equal (mapcar (lambda (s)
                             (condition-case err (techo-tag-normalize-candidate s)
                               (error (list 'raised (car err)))))
                           inputs)
                   expected))))

(defun techo-org-probe-observe (thunk)
  "Turn a failed protocol check into a distinct value for an ERT assertion."
  (condition-case err (progn (funcall thunk) 'confirmed)
    (error (list 'probe-failed (error-message-string err)))))

(ert-deftest techo-tags-crash-tag-only-save ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'tags-only 'after-save)))
                 'confirmed)))

(ert-deftest techo-tags-crash-omitted-to-empty ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'omit-clear 'after-save)))
                 'confirmed)))

(ert-deftest techo-tags-crash-frozen-tags-preserved ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'existing 'after-commit)))
                 'confirmed)))

(ert-deftest techo-tags-crash-base-pinned ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'existing 'after-save)))
                 'confirmed)))

(ert-deftest techo-tags-crash-normalization-ack-preserved ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'normalized 'after-commit)))
                 'confirmed)))

(ert-deftest techo-tags-crash-superseded-ack-retired ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'superseded 'after-save)))
                 'confirmed)))

(ert-deftest techo-tags-crash-transaction-rolls-back ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'existing 'before-commit)))
                 'confirmed)))

(ert-deftest techo-tags-crash-absent-is-not-empty ()
  (should (equal (techo-org-probe-observe (lambda () (techo-probe-case 'absent 'after-commit)))
                 'confirmed)))

(ert-deftest techo-tags-promotion-keeps-direct-server-tags ()
  (should (equal (techo-org-probe-observe (lambda () (techo-promo-case 'task-saved)))
                 'confirmed)))

(ert-deftest techo-tags-promotion-does-not-inherit-server-tags ()
  (should (equal (techo-org-probe-observe #'techo-promo-absent-tags-case) 'confirmed)))

;;; check-org-tags.el ends here
