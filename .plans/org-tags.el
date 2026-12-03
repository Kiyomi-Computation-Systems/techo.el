;;; org-tags.el --- Org metadata boundary prototype -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'org)

(defun techo-org-tags-decode (text)
  "Read a raw JSON tag array TEXT without normalizing its strings."
  (condition-case nil
      (let ((value (json-parse-string text)))
        (if (and (vectorp value) (cl-every #'stringp value)
                 (<= (length value) 50)
                 (cl-every (lambda (s) (<= (length s) 256)) value))
            (list :status 'present :tags value)
          (list :status 'invalid)))
    (json-error (list :status 'invalid))))

(defun techo-org-tags-read ()
  "Read only the current node's direct drawer, preserving field presence."
  (save-excursion
    (let ((block (org-get-property-block)) (case-fold-search t) values continuation)
      (if (not block)
          (progn
            (if (org-before-first-heading-p)
                (progn (goto-char (point-min))
                       ;; Org reads a file drawer after comment lines (L15).
                       (while (looking-at-p "[ \t]*#\\(?:[ \t].*\\)?$") (forward-line 1)))
              (org-back-to-heading t) (forward-line 1)
              (while (looking-at-p org-planning-line-re) (forward-line 1)))
            (if (looking-at-p "[ \t]*:PROPERTIES:[ \t]*$")
                (list :status 'invalid)
              (list :status 'absent)))
        (goto-char (car block))
        (while (re-search-forward "^[ \t]*:TECHO_TAGS\\(+\\)?:[ \t]*\\(.*\\)$" (cdr block) t)
          (when (match-string 1) (setq continuation t))
          (push (match-string-no-properties 2) values))
        (cond ((or continuation (> (length values) 1)) (list :status 'invalid))
              ((null values) (list :status 'absent))
              (t (techo-org-tags-decode (car values))))))))

(defun techo-org-tags-encode (tags)
  "Encode the raw vector TAGS as JSON text for a multibyte Org buffer."
  (unless (and (vectorp tags) (cl-every #'stringp tags)
               (<= (length tags) 50)
               (cl-every (lambda (s) (<= (length s) 256)) tags))
    (error "Invalid tag array"))
  (decode-coding-string (json-serialize tags) 'utf-8))

(defun techo-org-tags-node-text ()
  "Return the full file node or current heading subtree as plain text."
  (save-excursion
    (if (org-before-first-heading-p)
        (buffer-substring-no-properties (point-min) (point-max))
      (org-back-to-heading t)
      (buffer-substring-no-properties (point) (save-excursion (org-end-of-subtree t t))))))

(defun techo-org-tags-positions (id)
  "Find direct ID matches in the current widened buffer, including its file node."
  (save-excursion
    (let (positions)
      (goto-char (point-min))
      (when (and (org-before-first-heading-p) (equal (org-entry-get nil "ID" nil t) id))
        (push (point) positions))
      (org-map-entries
       (lambda ()
         (when (equal (org-entry-get nil "ID" nil t) id)
           (push (line-beginning-position) positions))))
      positions)))

(defun techo-org-tags-write (id expected tags)
  "Apply TAGS only to the unique ID whose full text equals EXPECTED.
Defer a modified buffer. This changes the buffer only; the shell must save
it and acknowledge the confirmed disk write in SQLite separately."
  (if (buffer-modified-p)
      'deferred
    (save-excursion
      (save-restriction
        (widen)
        (let ((positions (techo-org-tags-positions id)))
          (if (/= (length positions) 1)
              'review
            (goto-char (car positions))
            (cond ((not (equal expected (techo-org-tags-node-text))) 'review)
                  ((eq (plist-get (techo-org-tags-read) :status) 'invalid) 'invalid)
                  (t (let ((json (techo-org-tags-encode tags)))
                       (atomic-change-group (org-entry-put nil "TECHO_TAGS" json))
                       'written)))))))))

(provide 'techo-org-tags-probe)
;;; org-tags.el ends here
