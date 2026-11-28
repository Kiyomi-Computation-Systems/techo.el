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

(defun techo-tag-normalization-batch (input output)
  "Compare candidate output for JSON strings in INPUT, writing JSON to OUTPUT."
  (let* ((data (with-temp-buffer
                 (insert-file-contents input) (json-parse-string (buffer-string))))
         (results (vconcat (mapcar (lambda (s)
                                    (let ((v (techo-tag-normalize-candidate s)))
                                      (if (eq v 'invalid) ["invalid" ""] (vector "ok" v)))) data)))
         (safe-results (vconcat (mapcar (lambda (s)
                                         (let ((v (techo-tag-preview-safe s)))
                                           (cond ((eq v 'invalid) ["invalid" ""])
                                                 ((eq v 'unverified) ["unverified" ""])
                                                 (t (vector "ok" v))))) data))))
    (with-temp-file output
      (let ((coding-system-for-write 'utf-8))
        (insert (decode-coding-string
                 (json-serialize `((runtime . ,emacs-version) (results . ,results)
                                   (safe_results . ,safe-results))) 'utf-8))))))

(provide 'techo-tag-normalization-probe)
;;; tag-normalize.el ends here
