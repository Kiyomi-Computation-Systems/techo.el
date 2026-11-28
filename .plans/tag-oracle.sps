#!r6rs
;; Import the actual sibling library, not a copy of its normalization rule.
(import (rnrs) (techo tags) (jsonparse easy)
        (only (chezscheme) scheme-version))
(let* ((args (command-line))
       (input (list-ref args 1))
       (output (list-ref args 2))
       (values (call-with-input-file input
                 (lambda (p) (string->json (get-string-all p)))))
       (results (vector-map
                 (lambda (s)
                   (let ((v (normalise-tag s)))
                     (if (eq? v 'invalid) (vector "invalid" "") (vector "ok" v))))
                 values)))
  (call-with-output-file output
    (lambda (p)
      (display (json->string (list (cons "runtime" (scheme-version))
                                  (cons "results" results))) p))))
