;;; techo-http-test.el --- Tests for techo-http.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The transports' pure parts: reading a raw HTTP answer, building a
;; request, and the configuration curl reads from its standard input.
;; Neither transport talks to a server here: the container has no curl
;; and no Techo.  `make check-e2e' runs both against a real server.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-http-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-http
         (eval-when-compile
           (expand-file-name "../techo-http.el" techo-http-test-directory)))

(defconst techo-http-test-answer
  (concat "HTTP/1.1 100 Continue\r\n\r\n"
          "HTTP/1.1 201 Created\r\n"
          "Content-Type: application/json\r\n"
          "ETag: \"1\"\r\n"
          "Techo-Request-Id: 5f0c2f6e-8f0a-4c56-9d3b-2a1e7b9c4d10\r\n"
          "\r\n"
          (encode-coding-string "{\"title\":\"日本\",\"tags\":[],\"parent\":null}"
                                'utf-8))
  "A raw answer as curl prints it: an interim answer, then the answer.")

(ert-deftest techo-http-test-reads-an-answer ()
  "Status, headers by lower-case name, and the body decoded as UTF-8."
  (let ((answer (techo-http-parse-response techo-http-test-answer)))
    (should (eql (plist-get answer :status) 201))
    (should (equal (techo-http-header answer "etag") "\"1\""))
    (should (equal (techo-http-header answer "Techo-Request-Id")
                   "5f0c2f6e-8f0a-4c56-9d3b-2a1e7b9c4d10"))
    (should (equal (plist-get answer :body)
                   "{\"title\":\"日本\",\"tags\":[],\"parent\":null}"))
    (should (equal (techo-http-json answer)
                   '((title . "日本") (tags . []) (parent . :null))))))

(ert-deftest techo-http-test-reads-headers-as-url-el-leaves-them ()
  "The CR url.el takes off each header line; the blank line is LF LF."
  (let ((answer (techo-http-parse-response
                 (concat
                  "HTTP/1.1 401 Unauthorized\nWWW-Authenticate: Bearer\n"
                  "Content-Type: application/problem+json\n\n"
                  "{\"code\":\"invalid_credentials\"}\n\nnot a header\n"))))
    (should (eql (plist-get answer :status) 401))
    (should (equal (techo-http-header answer "www-authenticate") "Bearer"))
    (should (equal (plist-get answer :body)
                   "{\"code\":\"invalid_credentials\"}\n\nnot a header\n"))))

(ert-deftest techo-http-test-refuses-what-is-no-answer ()
  "No status line, or no end of the headers, is no answer."
  (should (eq (plist-get (techo-http-parse-response "garbage") :error)
              'malformed))
  (should
   (eq (plist-get (techo-http-parse-response "HTTP/1.1 200 OK\r\nA: b\r\n")
                  :error) 'malformed))
  (should (equal (techo-http-json '(:status 204 :headers nil :body "")) nil))
  (should (eq (techo-http-json '(:status 200 :headers nil :body "{"))
              :invalid)))

(ert-deftest techo-http-test-builds-a-request ()
  "A JSON body is UTF-8 bytes, and the content type goes with it."
  (let ((request (techo-http-make-request "PUT" "http://127.0.0.1:1/v1/nodes/x"
                                          '(("If-Match" . "\"2\""))
                                          '((title . "日本") (tags . ["a"])))))
    (should (equal (plist-get request :method) "PUT"))
    (should (equal (plist-get request :headers)
                   '(("If-Match" . "\"2\"")
                     ("Content-Type" . "application/json"))))
    (should-not (multibyte-string-p (plist-get request :body)))
    (should (equal (decode-coding-string (plist-get request :body) 'utf-8)
                   "{\"title\":\"日本\",\"tags\":[\"a\"]}")))
  (should (equal (techo-http-make-request "GET" "http://h/v1/account" nil nil)
                 '(:method "GET" :url "http://h/v1/account" :headers nil
                           :body nil))))

(ert-deftest techo-http-test-writes-curl-a-config ()
  "Every value is quoted; quotes, backslashes and line breaks are escaped."
  (let ((config (techo-http-curl-config
                 (list :method "PUT" :url "http://127.0.0.1:9/v1/nodes/x"
                       :headers '(("Authorization" . "Bearer k"))
                       :body (encode-coding-string
                              "{\"b\":\"a\\\\n\\\"\tz\r\n\v日\"}" 'utf-8)))))
    (should-not (multibyte-string-p config))
    (should
     (equal
      (decode-coding-string config 'utf-8)
      (concat
       "url = \"http://127.0.0.1:9/v1/nodes/x\"\n"
       "request = \"PUT\"\n"
       (format "max-time = %d\n" techo-http-timeout)
       "header = \"Expect:\"\n"
       "header = \"Authorization: Bearer k\"\n"
       "data-raw = \"{\\\"b\\\":\\\"a\\\\\\\\n\\\\\\\"\\tz\\r\\n\\v日\\\"}\"\n")))))

(ert-deftest techo-http-test-reads-the-restore-mark ()
  "An answer's mark is its `Techo-Mark': 16 lower-case hex digits, else none."
  (cl-flet ((mark (&rest headers)
              (techo-http-mark (list :status 200 :headers headers :body ""))))
    (should (equal (mark '("techo-mark" . "3f9a1c0be77d2a54")) "3f9a1c0be77d2a54"))
    (should (equal (techo-http-mark
                    (techo-http-parse-response
                     "HTTP/1.1 404 Not Found\r\nTecho-Mark: 0000000000000001\r\n\r\n"))
                   "0000000000000001"))
    (dolist (bad '("3F9A1C0BE77D2A54" "3f9a1c0be77d2a5" "3f9a1c0be77d2a545"
                   "3f9a1c0be77d2a5g" " 3f9a1c0be77d2a54" "3f9a1c0be77d2a54\n0" ""))
      (should-not (mark (cons "techo-mark" bad))))
    (should-not (mark))
    (should-not (techo-http-mark '(:error timeout)))))

(ert-deftest techo-http-test-sends-the-mark-the-caller-gives ()
  "A write carries `Techo-Mark' when the caller gives one, and none without."
  (let ((request (techo-http-make-request "PUT" "http://h/v1/nodes/x"
                                          '(("If-Match" . "\"2\"")) '((title . "t")))))
    (should (equal (techo-http-with-mark request "3f9a1c0be77d2a54")
                   (plist-put (copy-sequence request) :headers
                              '(("If-Match" . "\"2\"")
                                ("Content-Type" . "application/json")
                                ("Techo-Mark" . "3f9a1c0be77d2a54")))))
    (should (equal (techo-http-with-mark request nil) request))
    (should (equal (plist-get request :headers)
                   '(("If-Match" . "\"2\"") ("Content-Type" . "application/json"))))
    (should (string-search "header = \"Techo-Mark: 3f9a1c0be77d2a54\"\n"
                           (techo-http-curl-config
                            (techo-http-with-mark request "3f9a1c0be77d2a54"))))))

(ert-deftest techo-http-test-knows-a-restored-refusal ()
  "A 412 whose code is `restored' is a restored refusal; no other answer is."
  (cl-flet ((answer (status code)
              (list :status status :headers nil
                    :body (json-serialize `((code . ,code))))))
    (should (techo-http-restored-p (answer 412 "restored")))
    (should-not (techo-http-restored-p (answer 412 "precondition_failed")))
    (should-not (techo-http-restored-p (answer 409 "restored")))
    (should-not (techo-http-restored-p '(:status 412 :headers nil :body "")))
    (should-not (techo-http-restored-p '(:error timeout)))))

(ert-deftest techo-http-test-sends-through-the-chosen-transport ()
  "`techo-http-send' hands the request to `techo-http-transport' and the answer back."
  (let* ((seen nil) (got nil)
         (techo-http-transport (lambda (request callback)
                                 (setq seen request)
                                 (funcall callback
                                          '(:status 200 :headers nil
                                                    :body "")))))
    (techo-http-send '(:method "GET" :url "u")
                     (lambda (answer) (setq got answer)))
    (should (equal seen '(:method "GET" :url "u")))
    (should (equal got '(:status 200 :headers nil :body "")))))

;;;; The unibyte rule, url-debug, redaction, and curl's -q

(defconst techo-http-test-key
  (alist-get 'key (json-parse-string
                   "{\"key\":\"techo_0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\"}"
                   :object-type 'alist))
  "A key as a login's JSON gives it: multibyte, though ASCII.")

(defconst techo-http-test-text
  (concat "café 日本語 " (string #x1F600) " e" (string #x301) "\n")
  "Latin, CJK, an emoji and a combining sequence.")

(ert-deftest techo-http-test-sendable-is-unibyte-or-refused ()
  "URL and headers become unibyte ASCII; a header that is not ASCII is refused."
  (should (multibyte-string-p techo-http-test-key))
  (let ((sendable (techo-http-sendable
                   (techo-http-make-request
                    "PUT" (concat "http://127.0.0.1:1/v1/nodes/" (string-to-multibyte "x"))
                    (list (cons "Authorization" (concat "Bearer " techo-http-test-key)))
                    `((body . ,techo-http-test-text))))))
    (should-not (multibyte-string-p (plist-get sendable :url)))
    (should-not (cl-some (lambda (h) (or (multibyte-string-p (car h))
                                         (multibyte-string-p (cdr h))))
                         (plist-get sendable :headers)))
    (should (equal (plist-get sendable :body)
                   (json-serialize `((body . ,techo-http-test-text))))))
  (should (equal (techo-http-sendable
                  (techo-http-make-request "GET" "http://h/x" '(("X-Name" . "café")) nil))
                 '(:error refused :detail "a header is not ASCII"))))

(defvar techo-http-test-heard nil
  "The raw requests the loopback server heard, oldest first.")

(defun techo-http-test-listen (answer)
  "Start a loopback HTTP server, its connections kept open; return its port.
ANSWER, called with a raw request, gives the answer's bytes, or nil
to answer never."
  (let ((server
         (make-network-process
          :name "techo-http-test" :server t :host "127.0.0.1" :service t
          :family 'ipv4 :coding 'binary :noquery t
          :filter
          (lambda (connection chunk)
            (let ((data (concat (or (process-get connection :data) "") chunk)))
              (process-put connection :data data)
              (when (string-match "\r\n\r\n" data)
                (let* ((end (match-end 0))
                       (length (if (string-match "Content-Length: \\([0-9]+\\)" data)
                                   (string-to-number (match-string 1 data))
                                 0)))
                  (when (>= (length data) (+ end length))
                    (let ((request (substring data 0 (+ end length))))
                      (process-put connection :data (substring data (+ end length)))
                      (setq techo-http-test-heard
                            (append techo-http-test-heard (list request)))
                      (let ((reply (funcall answer request)))
                        (when reply (process-send-string connection reply))))))))))))
    (process-contact server :service)))

(defun techo-http-test-ok (_request)
  "Answer any request 200, with a small JSON body."
  (concat "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n"
          "Content-Length: 11\r\n\r\n{\"ok\":true}"))

(defun techo-http-test-call (transport request &optional seconds)
  "Send REQUEST by TRANSPORT and wait SECONDS at most; return the answer or nil."
  (let ((got nil) (deadline (+ (float-time) (or seconds 10))))
    (funcall transport request (lambda (answer) (setq got answer)))
    (while (and (not got) (< (float-time) deadline))
      (accept-process-output nil 0.02))
    got))

(ert-deftest techo-http-test-url-sends-text-that-is-not-ascii ()
  "Url.el sends a body of every script, with a JSON-born key, fresh and kept."
  (let* ((techo-http-test-heard nil)
         (port (techo-http-test-listen #'techo-http-test-ok))
         (request (techo-http-make-request
                   "PUT" (format "http://127.0.0.1:%d/v1/nodes/x" port)
                   (list (cons "Authorization" (concat "Bearer " techo-http-test-key)))
                   `((title . ,techo-http-test-text) (body . ,techo-http-test-text))))
         (bytes (encode-coding-string
                 (json-serialize `((title . ,techo-http-test-text)
                                   (body . ,techo-http-test-text)))
                 'utf-8)))
    (dotimes (_ 2)
      (should (eql (plist-get (techo-http-test-call #'techo-http-url-transport request)
                              :status)
                   200)))
    (should (= (length techo-http-test-heard) 2))
    (dolist (heard techo-http-test-heard)
      (should (string-suffix-p bytes heard))
      (should (string-search (concat "Bearer " techo-http-test-key) heard)))))

(ert-deftest techo-http-test-url-carries-the-mark-both-ways ()
  "Url.el sends the caller's `Techo-Mark' and reads the one an answer shows."
  (let* ((techo-http-test-heard nil)
         (port (techo-http-test-listen
                (lambda (_)
                  (concat "HTTP/1.1 412 Precondition Failed\r\n"
                          "Techo-Mark: 00000000000000a2\r\n"
                          "Content-Type: application/problem+json\r\n"
                          "Content-Length: 19\r\n\r\n{\"code\":\"restored\"}"))))
         (answer (techo-http-test-call
                  #'techo-http-url-transport
                  (techo-http-with-mark
                   (techo-http-make-request
                    "PUT" (format "http://127.0.0.1:%d/v1/nodes/x" port)
                    '(("If-Match" . "\"1\"")) '((title . "t")))
                   (string-to-multibyte "00000000000000a1")))))
    (should (string-search "Techo-Mark: 00000000000000a1\r\n" (car techo-http-test-heard)))
    (should (equal (techo-http-mark answer) "00000000000000a2"))
    (should (techo-http-restored-p answer))))

(ert-deftest techo-http-test-url-refuses-while-url-debug-is-on ()
  "With the variable `url-debug' on nothing is sent; the answer says why."
  (let* ((techo-http-test-heard nil)
         (port (techo-http-test-listen #'techo-http-test-ok))
         (url-debug t)
         (answer (techo-http-test-call
                  #'techo-http-url-transport
                  (techo-http-make-request
                   "GET" (format "http://127.0.0.1:%d/v1/account" port)
                   (list (cons "Authorization" (concat "Bearer " techo-http-test-key)))
                   nil)
                  3)))
    (should (eq (plist-get answer :error) 'refused))
    (should (string-search "url-debug" (plist-get answer :detail)))
    (should-not techo-http-test-heard)))

(ert-deftest techo-http-test-url-closes-a-request-with-no-answer ()
  "A server that never answers: after `techo-http-timeout' the answer is a timeout."
  (let* ((techo-http-test-heard nil)
         (port (techo-http-test-listen #'ignore))
         (techo-http-timeout 1)
         (start (float-time))
         (answer (techo-http-test-call
                  #'techo-http-url-transport
                  (techo-http-make-request
                   "GET" (format "http://127.0.0.1:%d/v1/account" port) nil nil)
                  5)))
    (should (equal answer '(:error timeout)))
    (should (< (- (float-time) start) 3))))

(ert-deftest techo-http-test-url-follows-no-redirect ()
  "A 3xx is the answer: url.el sends nothing to where its `Location' points.
Followed, a 301, 307 or 308 would send the body again, a login's
password or a Note's text, to any host it names."
  (dolist (status '(301 302 303 307 308))
    (let* ((techo-http-test-heard nil) (elsewhere nil)
           (other (techo-http-test-listen
                   (lambda (request) (push request elsewhere) (techo-http-test-ok request))))
           (port (techo-http-test-listen
                  (lambda (_)
                    (format (concat "HTTP/1.1 %d Moved\r\n"
                                    "Location: http://127.0.0.1:%d/v1/login\r\n"
                                    "Content-Length: 0\r\n\r\n")
                            status other))))
           (answer (techo-http-test-call
                    #'techo-http-url-transport
                    (techo-http-make-request
                     "POST" (format "http://127.0.0.1:%d/v1/login" port) nil
                     '((password . "a password of mine"))))))
      ;; Time for a request that follows the answer to arrive.
      (accept-process-output nil 0.2)
      (should (equal (list status (plist-get answer :status)
                           (length techo-http-test-heard) elsewhere)
                     (list status status 1 nil))))))

(ert-deftest techo-http-test-url-follows-no-redirect-answered-mid-body ()
  "A 3xx that comes while the body is still being written is the answer too.
On a connection url.el reuses, it writes a large body before
`url-retrieve' returns, taking answers meanwhile: a proxy that
redirects on the headers alone answers then.  Followed, the body would
go to the host the `Location' names."
  (let* ((elsewhere 0)
         (other (process-contact
                 (make-network-process
                  :name "techo-http-test-elsewhere" :server t :host "127.0.0.1"
                  :service t :family 'ipv4 :coding 'binary :noquery t
                  :filter (lambda (_ chunk) (setq elsewhere (+ elsewhere (length chunk)))))
                 :service))
         (port (process-contact
                (make-network-process
                 :name "techo-http-test-early" :server t :host "127.0.0.1"
                 :service t :family 'ipv4 :coding 'binary :noquery t
                 :filter
                 (lambda (connection chunk)
                   (unless (process-get connection :redirected)
                     (let ((data (concat (or (process-get connection :data) "") chunk)))
                       (cond ((not (string-match "\r\n\r\n" data))
                              (process-put connection :data data))
                             ((string-prefix-p "GET" data)
                              (process-put connection :data (substring data (match-end 0)))
                              (process-send-string
                               connection "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok"))
                             ;; A PUT: redirected once its headers are in.
                             (t (process-put connection :redirected t)
                                (process-send-string
                                 connection
                                 (format (concat "HTTP/1.1 307 Moved\r\n"
                                                 "Location: http://127.0.0.1:%d/v1/nodes/x\r\n"
                                                 "Content-Length: 0\r\n\r\n")
                                         other))))))))
                :service))
         (url (format "http://127.0.0.1:%d/v1/nodes/x" port)))
    ;; First a GET, so the PUT goes on the connection it leaves open.
    (should (eql (plist-get (techo-http-test-call #'techo-http-url-transport
                                                  (techo-http-make-request "GET" url nil nil))
                            :status)
                 200))
    (let ((answer (techo-http-test-call
                   #'techo-http-url-transport
                   ;; More than the loopback socket takes at once.
                   (list :method "PUT" :url url :headers nil
                         :body (make-string (* 8 1024 1024) ?a))
                   5)))
      (accept-process-output nil 0.2)
      (should (equal (list (plist-get answer :status) elsewhere) '(307 0))))))

(defun techo-http-test-program (body)
  "Write an executable sh script running BODY in a temporary file; return it."
  (let ((file (make-temp-file "techo-fake-curl")))
    (with-temp-file file
      (insert "#!" (executable-find "sh") "\n" body "\n"))
    (set-file-modes file #o700)
    file))

(ert-deftest techo-http-test-curl-reads-no-curlrc ()
  "The first argument to curl is -q, so no ~/.curlrc is read."
  (should (equal (seq-take (techo-http-curl-command) 2)
                 (list techo-http-curl-program "-q")))
  (let* ((args (make-temp-file "techo-curl-args"))
         (techo-http-curl-program
          (techo-http-test-program (format "printf '%%s\\n' \"$@\" > %s\nexit 7" args))))
    (unwind-protect
        (progn
          (techo-http-test-call #'techo-http-curl-transport
                                (techo-http-make-request "GET" "http://127.0.0.1:1/x" nil nil))
          (should (equal (car (split-string (with-temp-buffer (insert-file-contents args)
                                                              (buffer-string))
                                            "\n"))
                         "-q")))
      (delete-file techo-http-curl-program)
      (delete-file args))))

(ert-deftest techo-http-test-curl-neither-globs-nor-follows ()
  "Curl is told not to glob the URL, and never to follow a redirect.
Globbed, a URL with {a,b} or [1-2] in it is two requests, each with the
key and the body; a redirect followed sends the body to any host."
  (let ((command (techo-http-curl-command))
        (config (decode-coding-string
                 (techo-http-curl-config
                  (techo-http-make-request "POST" "http://127.0.0.1:1/{a,b}/[1-2]" nil
                                           '((password . "a password of mine"))))
                 'utf-8)))
    (should (member "--globoff" command))
    (should-not (cl-some (lambda (word)
                           (or (member word '("--location" "--location-trusted"))
                               (string-match-p "\\`-[^-]*L" word)))
                         command))
    (should-not (string-match-p "^\\(?:location\\|globoff\\)" config))
    (should (string-search "url = \"http://127.0.0.1:1/{a,b}/[1-2]\"\n" config)))
  (let* ((args (make-temp-file "techo-curl-args"))
         (techo-http-curl-program
          (techo-http-test-program (format "printf '%%s\\n' \"$@\" > %s\nexit 7" args))))
    (unwind-protect
        (progn
          (techo-http-test-call #'techo-http-curl-transport
                                (techo-http-make-request "GET" "http://127.0.0.1:1/{a,b}" nil nil))
          (should (member "--globoff"
                          (split-string (with-temp-buffer (insert-file-contents args)
                                                          (buffer-string))
                                        "\n"))))
      (delete-file techo-http-curl-program)
      (delete-file args))))

(ert-deftest techo-http-test-only-curl-s-own-5-6-and-7-prove-the-server-not-reached ()
  "R7 (slice M4c2): not reached is curl's own exit 5, 6 or 7, and nothing else.
Another exit may come after the request went; so may a signal, whose
number can be 7 too.  A failed connection of url.el's proves nothing.
The proof needs a curl told neither to retry nor to follow."
  (let ((request (techo-http-make-request "POST" "http://127.0.0.1:1/x" nil '((a . "b")))))
    (dolist (case '(("exit 5" 5 t) ("exit 6" 6 t) ("exit 7" 7 t)
                    ("exit 28" 28 nil) ("exit 35" 35 nil) ("exit 52" 52 nil) ("exit 56" 56 nil)
                    ("kill -7 $$" nil nil) ("kill -6 $$" nil nil)))
      (let ((techo-http-curl-program
             (techo-http-test-program (concat "cat > /dev/null\n" (car case)))))
        (unwind-protect
            (let ((answer (techo-http-test-call #'techo-http-curl-transport request)))
              (should (equal (list (car case) (plist-get answer :error) (plist-get answer :exit)
                                   (and (techo-http-not-reached-p answer) t))
                             (list (car case) 'curl (nth 1 case) (nth 2 case)))))
          (delete-file techo-http-curl-program))))
    (let ((refused (techo-http-test-call #'techo-http-url-transport request)))
      (should (equal (list (plist-get refused :error) (techo-http-not-reached-p refused))
                     '(no-answer nil)))))
  (dolist (answer '((:error curl :detail "exit 7: ") (:error no-answer :exit 7) (:error timeout)
                    (:error not-sent) (:error refused) (:status 200) (:status 502)))
    (should (equal (list answer (techo-http-not-reached-p answer)) (list answer nil))))
  (should-not (seq-some (lambda (word) (string-match-p "retry\\|location" word))
                        (append (techo-http-curl-command)
                                (split-string (techo-http-curl-config
                                               (techo-http-make-request
                                                "GET" "http://127.0.0.1:1/x" nil nil))
                                              "\n")))))

(ert-deftest techo-http-test-no-failure-carries-the-key ()
  "Forced failures on both transports: no detail holds the key or the body.
Not even curl's own error lines, when they quote the body or the bare key."
  (let* ((request (techo-http-make-request
                   "PUT" "http://127.0.0.1:1/v1/nodes/x"
                   (list (cons "Authorization" (concat "Bearer " techo-http-test-key)))
                   '((password . "a password of mine"))))
         (techo-http-curl-program (techo-http-test-program "cat 1>&2\nexit 7"))
         (quoting (techo-http-test-program
                   (format "cat > /dev/null\nprintf 'curl: (7) %%s\\n' '%s' '%s' 1>&2\nexit 7"
                           (plist-get request :body) techo-http-test-key)))
         (answers
          (unwind-protect
              (list (techo-http-test-call #'techo-http-url-transport request)
                    (techo-http-test-call #'techo-http-curl-transport request)
                    (let ((techo-http-curl-program "/no/such/curl"))
                      (techo-http-test-call #'techo-http-curl-transport request))
                    (techo-http-test-call
                     #'techo-http-url-transport
                     (techo-http-make-request
                      "GET" "http://127.0.0.1:1/x"
                      (list (cons "Authorization" (concat "Bearer " techo-http-test-key))
                            (cons "X-Name" "café"))
                      nil))
                    (let ((techo-http-curl-program quoting))
                      (techo-http-test-call #'techo-http-curl-transport request)))
            (delete-file techo-http-curl-program)
            (delete-file quoting))))
    (should (equal (mapcar (lambda (a) (plist-get a :error)) answers)
                   '(no-answer curl not-sent refused curl)))
    (should (equal (plist-get (nth 1 answers) :detail) "exit 7: "))
    (should (equal (plist-get (nth 4 answers) :detail)
                   "exit 7: curl: (7) [redacted]; curl: (7) [redacted]"))
    (dolist (text (cons (with-current-buffer (messages-buffer) (buffer-string))
                        (mapcar (lambda (a) (format "%S" a)) answers)))
      (should-not (string-search techo-http-test-key text))
      (should-not (string-search "a password of mine" text)))))

(provide 'techo-http-test)

;;; techo-http-test.el ends here
