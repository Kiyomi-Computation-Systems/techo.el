;;; techo-http.el --- Techo.el's HTTP transports -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; One small interface, `techo-http-send', in front of two transports
;; slice 0k measures against each other: Emacs's own url.el
;; (`techo-http-url-transport') and a curl subprocess
;; (`techo-http-curl-transport').  Both return at once and call back
;; later: neither blocks Emacs while it waits.
;;
;; A request is a plist (:method :url :headers :body): the URL and the
;; headers ASCII, the body a unibyte string of UTF-8 bytes or nil.  An
;; answer is (:status N :headers ALIST :body TEXT), the header names in
;; lower case and the body decoded as UTF-8; or (:error WHAT :detail
;; TEXT) when no HTTP answer came.  WHAT `refused' means the transport
;; would not send the request at all.  The callback is called once.
;;
;; The key is in the headers, the password in a login's body: nothing
;; here logs a request, and every :detail is redacted of the request's
;; header values and body before it leaves (`techo-http--redact').
;;
;; The restore mark: an answer's `Techo-Mark', 16 lower-case hex digits,
;; is its mark (`techo-http-mark'); a write carries the one its caller
;; gives (`techo-http-with-mark'); a 412 whose code is `restored' is a
;; refusal of a mark that is not the database's (`techo-http-restored-p').

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defgroup techo nil
  "Sync Org notes with a Techo server."
  :group 'outlines
  :prefix "techo-")

(defcustom techo-http-transport #'techo-http-url-transport
  "The function that sends a request: it takes REQUEST and CALLBACK.
`techo-http-url-transport' uses Emacs's own url.el;
`techo-http-curl-transport' runs the curl program."
  :type '(choice (const :tag "url.el" techo-http-url-transport)
                 (const :tag "curl" techo-http-curl-transport)
                 function)
  :group 'techo)

(defcustom techo-http-timeout 30
  "Seconds a request may wait for its answer before it is a fault."
  :type 'natnum
  :group 'techo)

(defcustom techo-http-curl-program "curl"
  "The curl executable `techo-http-curl-transport' runs."
  :type 'string
  :group 'techo)

(defun techo-http-send (request callback)
  "Send REQUEST through `techo-http-transport'; call CALLBACK with its answer."
  (funcall techo-http-transport request callback))

(defun techo-http-make-request (method url headers object)
  "Return a request: METHOD to URL with HEADERS, an alist.
OBJECT, when non-nil, is the JSON body: it goes as UTF-8 bytes, with
its content type."
  (list :method method :url url
        :headers (if object
                     (append headers '(("Content-Type" . "application/json")))
                   headers)
        :body (and object (json-serialize object))))

;;;; What may be sent

(defun techo-http--ascii-p (string)
  "Return non-nil when STRING has ASCII characters only."
  (not (string-match-p "[^\0-\177]" string)))

(defun techo-http--unibyte (string)
  "Return the ASCII STRING as a unibyte string."
  (encode-coding-string string 'us-ascii))

(defun techo-http-sendable (request)
  "Return REQUEST with a unibyte URL and headers, or a refusal.
A refusal is (:error refused :detail WHY): a URL or a header that is
not ASCII, or a body that is not unibyte bytes.  url.el joins every
part of a request into one string, and one multibyte part makes it
refuse the whole request with an error that quotes it, the key
included."
  (let ((url (plist-get request :url))
        (headers (plist-get request :headers))
        (body (plist-get request :body)))
    (cond ((not (and (stringp url) (techo-http--ascii-p url)))
           '(:error refused :detail "the URL is not ASCII"))
          ((cl-some (lambda (h) (not (and (techo-http--ascii-p (car h))
                                          (techo-http--ascii-p (cdr h)))))
                    headers)
           '(:error refused :detail "a header is not ASCII"))
          ((and body (multibyte-string-p body))
           '(:error refused :detail "the body is not UTF-8 bytes"))
          (t (list :method (techo-http--unibyte (plist-get request :method))
                   :url (techo-http--unibyte url)
                   :headers (mapcar (lambda (h)
                                      (cons (techo-http--unibyte (car h))
                                            (techo-http--unibyte (cdr h))))
                                    headers)
                   :body body)))))

(defun techo-http--redact (text request)
  "Return TEXT with every header value and the body of REQUEST taken out."
  (let ((text (if (stringp text) text (format "%S" text))))
    (dolist (secret (cons (plist-get request :body)
                          (mapcar #'cdr (plist-get request :headers))))
      (when (and (stringp secret) (> (length secret) 3))
        (let ((secret (if (multibyte-string-p secret) secret
                        (decode-coding-string secret 'utf-8))))
          (setq text (string-replace secret "[redacted]" text)))))
    (dolist (word (split-string (or (cdr (assoc "Authorization"
                                                (plist-get request :headers)))
                                    "")))
      (when (> (length word) 3)
        (setq text (string-replace word "[redacted]" text))))
    text))

(defun techo-http--later (callback answer)
  "Call CALLBACK with ANSWER from a timer, as a transport answers."
  (run-at-time 0 nil callback answer))

;;;; Answers

(defun techo-http--headers (lines)
  "Return the header LINES as an alist, each name in lower case."
  (cl-loop for line in lines
           when (string-match "\\`\\([^:]+\\):[ \t]*\\(.*?\\)[ \t\r]*\\'" line)
           collect (cons (downcase (match-string 1 line))
                         (match-string 2 line))))

(defun techo-http-parse-response (bytes)
  "Return the answer in BYTES, a raw HTTP/1.x response, as a plist.
An interim 1xx answer before it is skipped.  Header lines may end in
CR LF, as curl prints them, or in LF alone, as url.el leaves them
\(`url-http-clean-headers').  Return (:error malformed) when BYTES hold
no status line or no end of the headers."
  (let ((start 0) (answer nil))
    (while (not answer)
      (let* ((end (string-match "\r?\n\r?\n" bytes start))
             (body (and end (match-end 0)))
             (head (and end (substring bytes start end)))
             (status (and head
                          (string-match "\\`HTTP/[0-9.]+ \\([0-9]\\{3\\}\\)"
                                        head)
                          (string-to-number (match-string 1 head)))))
        (cond ((null status) (setq answer '(:error malformed)))
              ((and (<= 100 status 199) (/= status 101)) (setq start body))
              (t (setq answer
                       (list :status status
                             :headers (techo-http--headers
                                       (cdr (split-string head "\r?\n")))
                             :body (decode-coding-string
                                    (substring bytes body) 'utf-8)))))))
    answer))

(defun techo-http-header (answer name)
  "Return the value of header NAME in ANSWER, or nil."
  (cdr (assoc (downcase name) (plist-get answer :headers))))

(defun techo-http-json (answer)
  "Return ANSWER's body read as JSON: objects as alists, null as :null.
Return nil for an empty body and :invalid for one that is not JSON."
  (let ((body (plist-get answer :body)))
    (if (or (null body) (equal body ""))
        nil
      (condition-case nil
          (json-parse-string body :object-type 'alist :null-object :null
                             :false-object :false)
        (json-error :invalid)))))

;;;; A server not reached (slice M4c2)

(defun techo-http-not-reached-p (answer)
  "Return non-nil when ANSWER proves that no request left for the server.
Only curl's own exit 5, 6 or 7 does: the proxy or the host not
resolved, or no connection made.  The transport gives that as
\(:error curl :exit N), N an integer: `:exit' is there only when curl
exited by itself, for a curl killed by signal N has the number N too,
and may have sent the request first.  So `:detail' is never read here.
So curl exited by itself with 5, 6 or 7, and no request of this call
was taken by a server.  The proof rests on what
`techo-http-curl-command' and `techo-http-curl-config' leave out: curl
is told neither to retry nor to follow a redirect, reads no ~/.curlrc,
and gets one URL.
Nil for any other ANSWER: another exit; an `:exit' that is absent; one
from url.el, whose failed connection proves nothing, for url.el can
send a request again by itself after a connection it reused closes; and
an HTTP answer.  Pure."
  (and (eq (plist-get answer :error) 'curl)
       (memql (plist-get answer :exit) '(5 6 7))
       t))

;;;; The restore mark

(defun techo-http-mark (answer)
  "Return the restore mark of ANSWER, or nil when there is none.
The guide's `Techo-Mark' is 16 lower-case hex digits; anything else is
no mark."
  (let ((mark (techo-http-header answer "techo-mark"))
        (case-fold-search nil))
    (and (stringp mark) (string-match-p "\\`[0-9a-f]\\{16\\}\\'" mark) mark)))

(defun techo-http-with-mark (request mark)
  "Return REQUEST carrying MARK as its `Techo-Mark'; REQUEST itself for none."
  (if mark
      (plist-put (copy-sequence request) :headers
                 (append (plist-get request :headers)
                         (list (cons "Techo-Mark" mark))))
    request))

(defun techo-http-restored-p (answer)
  "Return non-nil when ANSWER is a 412 whose code is `restored'.
The guide: a write whose mark is not the database's; nothing was
written."
  (and (eql (plist-get answer :status) 412)
       (let ((json (techo-http-json answer)))
         (and (consp json) (equal (alist-get 'code json) "restored")))))

;;;; url.el

(defvar url-request-method)
(defvar url-request-extra-headers)
(defvar url-request-data)
(defvar url-request-noninteractive)
(defvar url-max-redirections)
(defvar url-debug)
(declare-function url-retrieve "url"
                  (url callback &optional cbargs silent inhibit-cookies))
(declare-function url-auth-registered "url-auth" (scheme))
(declare-function url-register-auth-scheme "url-auth"
                  (type &optional function rating))

(defun techo-http--url-no-bearer (&rest _)
  "Answer url.el's call for Bearer credentials: there are none.
Techo answers every 401 with `WWW-Authenticate: Bearer'.  To a request
with no Authorization header (the login), url.el looks the scheme up,
finds none registered, and never calls the request's callback."
  nil)

(defun techo-http--raw-buffer-bytes ()
  "Return the current buffer's text as raw bytes."
  (let ((text (buffer-substring-no-properties (point-min) (point-max))))
    (if (multibyte-string-p text)
        (encode-coding-string text 'raw-text-unix)
      text)))

(defun techo-http--url-answer (status request)
  "Return the answer in the current url.el buffer.
STATUS is url.el's plist; REQUEST the request, for redaction."
  (if (save-excursion (goto-char (point-min)) (looking-at-p "HTTP/"))
      (techo-http-parse-response (techo-http--raw-buffer-bytes))
    (list :error 'no-answer
          :detail (techo-http--redact (plist-get status :error) request))))

(defun techo-http--url-close (buffer)
  "Close url.el's request in BUFFER, its connection and the buffer.
url.el's sentinel is set aside first: on a connection it reused, its
end-of-document sentinel sends the request again, in the same buffer,
when the connection ends with no answer, and killing the buffer would
then ask the person whether to kill that new process (slice M3b1's
round trip met both).  The buffer is killed asking nothing."
  (when (buffer-live-p buffer)
    (let ((process (get-buffer-process buffer)))
      (when process
        (set-process-sentinel process #'ignore)
        (delete-process process)))
    (let ((kill-buffer-query-functions nil))
      (kill-buffer buffer))))

(defun techo-http-url-transport (request callback)
  "Send REQUEST with url.el's `url-retrieve'; call CALLBACK with the answer.
Refused, never sent: a request with a part that is not ASCII
\(`techo-http-sendable'), and any request while the variable
`url-debug' is on, since url.el then writes every request, the key and
a login's password included, into its debug buffer.
`url-request-noninteractive' is bound, so url.el never asks for a user
name or password, and the Bearer scheme is registered with no
credentials (`techo-http--url-no-bearer'), so a 401 reaches CALLBACK.
No redirect is followed: a 3xx reaches CALLBACK as its status.
Followed, url.el would send the body again, a login's password or a
Note's text, to whatever host the answer's `Location' names.  A
request with no answer after `techo-http-timeout' seconds is closed
and answered (:error timeout)."
  (require 'url)
  (require 'url-auth)
  (unless (url-auth-registered "bearer")
    (url-register-auth-scheme "bearer" #'techo-http--url-no-bearer 1))
  (let* ((answered nil) (timer nil) (buffer nil)
         (sendable (techo-http-sendable request))
         (finish (lambda (answer)
                   (unless answered
                     (setq answered t)
                     (when timer (cancel-timer timer))
                     (funcall callback answer)))))
    (cond
     ((bound-and-true-p url-debug)
      (techo-http--later finish
                         '(:error refused :detail "url-debug is on: url.el \
would write the key and any password into *URL-DEBUG*; turn it off")))
     ((plist-get sendable :error) (techo-http--later finish sendable))
     (t
      (condition-case problem
          (let ((url-request-method (plist-get sendable :method))
                (url-request-extra-headers (plist-get sendable :headers))
                (url-request-data (plist-get sendable :body))
                (url-request-noninteractive t)
                ;; For an answer taken while the request is still being
                ;; written, on a connection url.el reuses.
                (url-max-redirections 0))
            (setq buffer
                  (url-retrieve (plist-get sendable :url)
                                (lambda (status)
                                  (let ((answer (techo-http--url-answer
                                                 status request)))
                                    (kill-buffer (current-buffer))
                                    (funcall finish answer)))
                                nil t t))
            ;; url.el reads the limit in the request's buffer when the
            ;; answer comes, after this `let' has ended.
            (when (buffer-live-p buffer)
              (with-current-buffer buffer (setq-local url-max-redirections 0)))
            ;; Answer first: closing runs url.el's sentinel, which would
            ;; call back with an empty buffer.
            (setq timer (run-at-time techo-http-timeout nil
                                     (lambda ()
                                       (funcall finish '(:error timeout))
                                       (techo-http--url-close buffer)))))
        (error (techo-http--later
                finish (list :error 'not-sent
                             :detail (techo-http--redact
                                      (error-message-string problem)
                                      request)))))))))

;;;; curl

(defun techo-http--curl-quote (string)
  "Return STRING quoted as a value in a curl configuration file."
  (concat "\""
          (replace-regexp-in-string
           "[\\\"\t\r\n\v]"
           (lambda (char)
             (pcase char
               ("\\" "\\\\") ("\"" "\\\"") ("\t" "\\t") ("\r" "\\r")
               ("\n" "\\n") (_ "\\v")))
           string t t)
          "\""))

(defun techo-http-curl-config (request)
  "Return REQUEST as a curl configuration, unibyte, for curl's standard input.
The key and the body go to curl this way, never on its command line,
where any user of the machine could read them.  `Expect:' stops curl
waiting for a 100 Continue before a large body."
  (let ((config
         (concat "url = " (techo-http--curl-quote (plist-get request :url)) "\n"
                 "request = " (techo-http--curl-quote (plist-get request :method))
                 "\n"
                 (format "max-time = %d\n" techo-http-timeout)
                 "header = \"Expect:\"\n"
                 (mapconcat (lambda (header)
                              (concat "header = "
                                      (techo-http--curl-quote
                                       (concat (car header) ": " (cdr header)))
                                      "\n"))
                            (plist-get request :headers) ""))))
    (concat (encode-coding-string config 'utf-8)
            (if (plist-get request :body)
                (concat "data-raw = "
                        (techo-http--curl-quote (plist-get request :body)) "\n")
              ""))))

(defun techo-http--curl-said (stderr)
  "Return curl's own error lines in STDERR, `curl: (N) ...', and nothing else.
Anything else a program prints there could be the request it read."
  (string-join (seq-filter (lambda (line) (string-prefix-p "curl: (" line))
                           (split-string (decode-coding-string stderr 'utf-8)
                                         "\n"))
               "; "))

(defun techo-http-curl-command ()
  "Return the curl command line: `-q' first, so no ~/.curlrc is read.
`--globoff' makes {a,b} and [1-2] in the URL the characters they are,
never a request for each, every one with the key and the body.  No
`--location': a redirect is not followed, and a 3xx is the answer."
  (list techo-http-curl-program "-q" "--silent" "--show-error" "--include"
        "--globoff" "--config" "-"))

(defun techo-http-curl-transport (request callback)
  "Send REQUEST with a curl subprocess; call CALLBACK once with the answer.
curl reads the request from its standard input and prints the answer
with its headers; Emacs is not blocked while it runs.  `-q' comes
first, so a ~/.curlrc cannot add a proxy, a header or anything else.
A request with a part that is not ASCII is refused, as for url.el.
A curl that fails answers (:error curl :detail TEXT), with `:exit', its
exit status, only when it exited by itself and no signal ended it."
  (let* ((out nil) (err nil) (answered nil) (timer nil)
         (sendable (techo-http-sendable request))
         (finish (lambda (answer)
                   (unless answered
                     (setq answered t)
                     (when timer (cancel-timer timer))
                     (funcall callback answer))))
         (stderr nil) (process nil))
    (if (plist-get sendable :error)
        (techo-http--later finish sendable)
      (setq stderr (make-pipe-process
                    :name "techo-curl-stderr" :buffer nil :noquery t
                    :coding 'binary :filter (lambda (_ s) (push s err))
                    :sentinel #'ignore))
      (setq process
            (condition-case problem
                (make-process
                 :name "techo-curl" :buffer nil :noquery t
                 :connection-type 'pipe :coding 'binary
                 :command (techo-http-curl-command)
                 :stderr stderr
                 :filter (lambda (_ s) (push s out))
                 :sentinel
                 (lambda (process _event)
                   (when (memq (process-status process) '(exit signal))
                     (accept-process-output stderr 0)
                     (delete-process stderr)
                     (funcall
                      finish
                      (if (and (eq (process-status process) 'exit)
                               (zerop (process-exit-status process)))
                          (techo-http-parse-response
                           (apply #'concat (nreverse out)))
                        (append
                         (list :error 'curl
                               :detail (techo-http--redact
                                        (format "exit %s: %s"
                                                (process-exit-status process)
                                                (techo-http--curl-said
                                                 (apply #'concat (nreverse err))))
                                        sendable))
                         ;; A signal's number is not an exit status.
                         (and (eq (process-status process) 'exit)
                              (list :exit (process-exit-status process)))))))))
              (error (delete-process stderr)
                     (techo-http--later
                      finish (list :error 'not-sent
                                   :detail (techo-http--redact
                                            (error-message-string problem)
                                            sendable)))
                     nil)))
      (when process
        (setq timer (run-at-time (+ techo-http-timeout 5) nil
                                 (lambda ()
                                   (when (process-live-p process)
                                     (delete-process process)))))
        (process-send-string process (techo-http-curl-config sendable))
        (process-send-eof process)))))

(provide 'techo-http)

;;; techo-http.el ends here
