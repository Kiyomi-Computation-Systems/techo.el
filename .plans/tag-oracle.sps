#!r6rs
;; Import the actual sibling libraries, not a copy of their rules.
;; Writes, for check-tag-normalization.py:
;;   results    each corpus string's stored form, or invalid
;;   refold     each stored form folded again: a stored tag must be a fixed point
;;   ranges     the code points the server's written-out lists answer true of
;;   contexts   each refused code point in folding contexts: none may be taken
;;   blanks     every one or two of the server's spaces, and "": none may be taken
(import (rnrs) (techo tags) (techo chars) (jsonparse easy)
        (only (chezscheme) scheme-version))

(define (result v) (if (eq? v 'invalid) (vector "invalid" "") (vector "ok" v)))

;; runs : (Char -> Boolean) -> (Vectorof (Vector Natural Natural))
;; The runs of code points, surrogates aside, that PRED is true of.
(define (runs pred)
  (let loop ((n 0) (acc '()) (start #f))
    (define (close) (if start (cons (vector start (- n 1)) acc) acc))
    (cond ((> n #x10FFFF) (list->vector (reverse (close))))
          ((<= #xD800 n #xDFFF) (loop (+ n 1) (close) #f))
          ((pred (integer->char n)) (loop (+ n 1) acc (or start n)))
          (else (loop (+ n 1) (close) #f)))))

(define (refused? c)
  (or (not (allowed-char? c #f)) (invisible-char? c) (private-use-char? c)))

;; contexts : Char -> (Listof String)
;; C alone, among letters, between a letter and a combining mark, between
;; two Hangul jamo that compose, beside a capital, and between spaces.
(define (contexts c)
  (list (string c) (string #\a c #\b) (string c #\a) (string #\a c) (string #\e c #\x301)
        (string #\x1100 c #\x1161) (string #\A c) (string #\space c #\space)))

(define (code-points s) (list->vector (map char->integer (string->list s))))

;; taken : (Listof String) -> (Values Natural (Listof String))
;; How many of STRINGS normalise-tag takes, and the first ten taken.
(define (taken strings)
  (let loop ((l strings) (n 0) (examples '()))
    (cond ((null? l) (values n (reverse examples)))
          ((eq? (normalise-tag (car l)) 'invalid) (loop (cdr l) n examples))
          (else (loop (cdr l) (+ n 1) (if (< n 10) (cons (car l) examples) examples))))))

(let* ((args (command-line))
       (input (list-ref args 1))
       (output (list-ref args 2))
       (values* (call-with-input-file input
                  (lambda (p) (string->json (get-string-all p)))))
       (results (vector-map (lambda (s) (result (normalise-tag s))) values*))
       (refold (vector-map (lambda (r)
                             (if (string=? (vector-ref r 0) "ok")
                                 (result (normalise-tag (vector-ref r 1)))
                                 (vector "" "")))
                           results))
       (refused (let loop ((n #x10FFFF) (acc '()))
                  (cond ((< n 0) acc)
                        ((<= #xD800 n #xDFFF) (loop (- n 1) acc))
                        ((refused? (integer->char n)) (loop (- n 1) (cons (integer->char n) acc)))
                        (else (loop (- n 1) acc)))))
       (spaces (let loop ((n #x10FFFF) (acc '()))
                 (cond ((< n 0) acc)
                       ((<= #xD800 n #xDFFF) (loop (- n 1) acc))
                       ((space-char? (integer->char n)) (loop (- n 1) (cons (integer->char n) acc)))
                       (else (loop (- n 1) acc)))))
       (context-strings (apply append (map contexts refused)))
       (blank-strings (cons "" (append (map string spaces)
                                       (apply append (map (lambda (a) (map (lambda (b) (string a b)) spaces))
                                                          spaces))))))
  (let-values (((context-n context-examples) (taken context-strings))
               ((blank-n blank-examples) (taken blank-strings)))
    (call-with-output-file output
      (lambda (p)
        (display (json->string
                  (list (cons "runtime" (scheme-version))
                        (cons "results" results)
                        (cons "refold" refold)
                        (cons "ranges" (list (cons "not_allowed" (runs (lambda (c) (not (allowed-char? c #f)))))
                                             (cons "invisible" (runs invisible-char?))
                                             (cons "private_use" (runs private-use-char?))
                                             (cons "space" (runs space-char?))))
                        (cons "contexts_checked" (length context-strings))
                        (cons "contexts_taken" context-n)
                        (cons "contexts_examples" (list->vector (map code-points context-examples)))
                        (cons "blanks_checked" (length blank-strings))
                        (cons "blanks_taken" blank-n)
                        (cons "blanks_examples" (list->vector (map code-points blank-examples)))))
                 p)))))
