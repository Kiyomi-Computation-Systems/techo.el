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

(ert-deftest techo-tags-safe-ascii-preview ()
  (should (equal (techo-tag-preview-safe " Work  Space ") "work-space")))

(ert-deftest techo-tags-safe-unicode-preview-unverified ()
  (should (equal (mapcar #'techo-tag-preview-safe '("日本" "A\u0897" "\u1680Σ"))
                 '(unverified unverified unverified))))

(ert-deftest techo-tags-safe-ascii-refuses-control ()
  (should (equal (techo-tag-preview-safe "a\tb") 'invalid)))

(ert-deftest techo-tags-safe-ascii-independent-of-buffer-case-table ()
  (let ((table (copy-case-table (standard-case-table))))
    (set-case-syntax-pair ?A ?z table)
    (with-case-table table
      (should (equal (techo-tag-preview-safe "A") "a")))))

(ert-deftest techo-tags-known-words-and-new-ascii-provable ()
  (should (equal (mapcar (lambda (s) (techo-tag-preview-with-known s '("日本" "σ")))
                        '("日本" "σ" "Work Space"))
                 '("日本" "σ" "work-space"))))

(ert-deftest techo-tags-unproved-word-not-trusted-by-known-data ()
  (should (equal (techo-tag-preview-with-known "\u1680Σ" '("日本")) 'unverified)))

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
