;;; techo-sync-test.el --- Tests for techo-sync.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The shell with a fake transport: each request it makes waits on the
;; fake's wire until a spec answers it, so every step is the spec's to
;; see; a login, which waits for its answers, is answered from a script
;; by timers.  The pure parts are asked directly: an answer's event,
;; the facts, the effects and their request count, a page's checks and
;; what the feed does with an item.  `make check-e2e' runs the same
;; shell against a real server.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-sync-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-sync-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-sync-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-sync-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-sync-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-sync-test-directory)))

;;;; The fake wire

(defvar techo-sync-test-wire nil
  "Requests the shell made and nobody answered yet, oldest first.
Each is (REQUEST . CALLBACK).")

(defvar techo-sync-test-script nil
  "Answers the fake gives by itself, from a timer, oldest first.
Each is a function of the request; while there are any, a request does
not wait on the wire.")

(defvar techo-sync-test-sent nil
  "Every request the fake took, oldest first.")

(defun techo-sync-test-transport (request callback)
  "The fake transport: answer REQUEST from the script, or keep it and CALLBACK."
  (setq techo-sync-test-sent (append techo-sync-test-sent (list request)))
  (if techo-sync-test-script
      (run-at-time 0 nil callback (funcall (pop techo-sync-test-script) request))
    (setq techo-sync-test-wire
          (append techo-sync-test-wire (list (cons request callback))))))

(defun techo-sync-test-request ()
  "Return the oldest request on the wire, or fail."
  (or (car (car techo-sync-test-wire)) (ert-fail "no request on the wire")))

(defun techo-sync-test-header (request name)
  "Return header NAME of REQUEST."
  (cdr (assoc name (plist-get request :headers))))

(defun techo-sync-test-body (request)
  "Return REQUEST's JSON body as an alist."
  (json-parse-string (decode-coding-string (plist-get request :body) 'utf-8)
                     :object-type 'alist))

(defun techo-sync-test-answer (status &optional json echo &rest headers)
  "Return an answer of STATUS with the JSON body.
ECHO is the request ID it carries back; HEADERS are more (NAME . VALUE)
pairs."
  (list :status status
        :headers (append (and echo (list (cons "techo-request-id" echo)))
                         headers)
        :body (if json (decode-coding-string (json-serialize json) 'utf-8) "")))

(defun techo-sync-test-reply (answer)
  "Answer the oldest request on the wire with ANSWER; return that request.
With ANSWER a function, call it with the request to make the answer."
  (let* ((entry (or (pop techo-sync-test-wire)
                    (ert-fail "no request to answer")))
         (answer (if (functionp answer) (funcall answer (car entry)) answer)))
    (funcall (cdr entry) answer)
    (car entry)))

(defun techo-sync-test-echoed (status json)
  "Return a function answering a request with STATUS, JSON and its own ID."
  (lambda (request)
    (techo-sync-test-answer status json
                            (techo-sync-test-header request "Techo-Request-Id"))))

(defun techo-sync-test-node (id revision &rest fields)
  "Return node ID at REVISION as the server sends one.
FIELDS, an alist, change it."
  ;; A copy: `setf' on the backquoted list's constant entries would
  ;; change them for every later call.
  (let ((node (copy-tree `((id . ,id) (kind . "note") (state . "active")
                           (parent . :null) (title . "Shopping")
                           (body . "* apples\n") (content_type . "text/org")
                           (props . ,(make-hash-table)) (tags . [])
                           (revision . ,revision) (created . 1)
                           (updated . ,revision)))))
    (dolist (field (car fields) node)
      (setf (alist-get (car field) node) (cdr field)))))

(defconst techo-sync-test-id "019ae000-0000-7000-8000-000000000001"
  "The Note's ID in these specs.")

(defun techo-sync-test-text (&optional title body tags)
  "Return the Note file's text with TITLE, BODY and TAGS, a JSON array's text."
  (concat ":PROPERTIES:\n:ID: " techo-sync-test-id "\n:TECHO_KIND: note\n"
          (if tags (concat ":TECHO_TAGS: " tags "\n") "")
          ":TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: "
          (or title "Shopping") "\n"
          (or body "* apples\n")))

(defmacro techo-sync-test-session (&rest body)
  "Run BODY in a fresh, signed-in session with the fake transport.
In a temporary directory, removed after.  The store is in memory, and
its client synced to the mark `techo-sync-test-m0' already.  The specs
of a client that holds no mark put `techo-store-fresh-sync' back.  No
client-wide wait (`techo-sync-backoff-most' nil), so a spec's wire is
each Note's own; the specs of that wait turn it on
\(`techo-sync-test-down').  No poll timer (`techo-sync-poll-interval'
nil), so the specs poll by hand and a login arms none; the specs of the
poll arm it (`techo-sync-test-poll-every')."
  (declare (indent 0) (debug t))
  `(let ((default-directory
          (file-name-as-directory (make-temp-file "techo-sync-test" t)))
         (techo-http-transport #'techo-sync-test-transport)
         (techo-note-sync-function #'ignore)
         ;; Between commands, however the specs are run.
         (this-command nil)
         (techo-sync-server "http://techo.test")
         (techo-sync-allow-plain-http t)
         (techo-data-directory nil)
         (techo-sync-backoff 0)
         (techo-sync-backoff-most nil)
         (techo-sync-poll-interval nil)
         (techo-http-timeout 1)
         (techo-sync-test-wire nil)
         (techo-sync-test-script nil)
         (techo-sync-test-sent nil))
     (techo-sync-reset)
     ;; No key sequence under way, however the specs are run (M2c3).
     (clear-this-command-keys t)
     (techo-sync--open)
     (setq techo-sync--key "techo_k"
           techo-sync--key-server techo-sync-server)
     (techo-store-set-field techo-sync--store :cursor "c0")
     (techo-store-set-field techo-sync--store :seq 0)
     (techo-store-put-sync techo-sync--store
                           (list :synced techo-sync-test-m0 :left nil :suspect nil
                                 :sends 0 :round 0 :stalled nil))
     (unwind-protect (progn ,@body)
       (techo-sync-reset)
       (delete-directory default-directory t))))

(defun techo-sync-test-key-again ()
  "Hold a key again, as after a login: a 401 ended the session's key."
  (setq techo-sync--key "techo_k" techo-sync--key-server techo-sync-server))

(defun techo-sync-test-save (text &optional file)
  "Write TEXT to the Note's FILE, n.org by default; hand the save to the shell."
  (let ((coding-system-for-write 'utf-8-unix))
    (write-region text nil (or file "n.org") nil 'silent))
  (techo-sync-saved (or file "n.org")))

(defun techo-sync-test-created (&optional tags)
  "Save a new Note, with TAGS, and answer its create.  Return the create."
  (techo-sync-test-save (techo-sync-test-text nil nil tags))
  (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                      techo-sync-test-id 1))))

(defun techo-sync-test-said (regexp text)
  "Return non-nil when TEXT, a message or nil, matches REGEXP."
  (and (stringp text) (string-match-p regexp text)))

(defun techo-sync-test-record ()
  "Return the Note's record."
  (techo-sync-record techo-sync-test-id))

(defun techo-sync-test-bytes (file)
  "Return FILE's bytes decoded from UTF-8."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (decode-coding-string (buffer-string) 'utf-8)))

(defun techo-sync-test-page (revision snapshot &optional seq latest fields)
  "Return a page whose one item, SEQ, has the Note at REVISION and SNAPSHOT.
LATEST is its latest seq; FIELDS, an alist, change the item's node."
  (let ((node (copy-tree `((id . ,techo-sync-test-id) (state . "active")
                           (parent . :null) (title . "Shopping")
                           (content_type . "text/org") (tags . [])
                           (revision . ,revision) (snapshot . ,snapshot)))))
    (dolist (field fields)
      (setf (alist-get (car field) node) (cdr field)))
    (techo-sync-test-answer
     200 `((items . [((seq . ,(or seq 1)) (op . "update") (id . ,techo-sync-test-id)
                      (revision . ,revision) (node . ,node))])
           (cursor . "c1") (latest . ((seq . ,(or latest seq 1))))))))

(defun techo-sync-test-puts ()
  "Return the PUTs waiting on the wire."
  (seq-filter (lambda (e) (equal (plist-get (car e) :method) "PUT"))
              techo-sync-test-wire))

;;;; The restore mark

(defconst techo-sync-test-m0 "00000000000000a0"
  "A restore mark: the database's before a restore.")

(defconst techo-sync-test-m1 "00000000000000a1"
  "Another restore mark: the database's after a restore.")

(defconst techo-sync-test-latest "http://techo.test/v1/changes/latest"
  "The URL of the sync's own read.")

(defun techo-sync-test-marked (mark answer)
  "Return ANSWER showing MARK as its `Techo-Mark'.
ANSWER may be a function of the request, as `techo-sync-test-reply'
takes; the result is then one too."
  (if (functionp answer)
      (lambda (request) (techo-sync-test-marked mark (funcall answer request)))
    (plist-put (copy-sequence answer) :headers
               (cons (cons "techo-mark" mark) (plist-get answer :headers)))))

(defun techo-sync-test-synced (mark &optional left)
  "Set the session's sync record to MARK synced, LEFT the mark list left behind."
  (techo-store-put-sync techo-sync--store
                        (thread-first (techo-store-sync techo-sync--store)
                                      (plist-put :synced mark)
                                      (plist-put :left left))))

(defun techo-sync-test-sync (key)
  "Return KEY of the session's sync record."
  (plist-get (techo-store-sync techo-sync--store) key))

(defun techo-sync-test-urls ()
  "Return the URLs of the requests waiting on the wire, oldest first."
  (mapcar (lambda (e) (plist-get (car e) :url)) techo-sync-test-wire))

(defun techo-sync-test-logged (regexp)
  "Return the newest log text matching REGEXP, or nil."
  (nth 2 (seq-find (lambda (l) (techo-sync-test-said regexp (nth 2 l)))
                   techo-sync-log)))

(defun techo-sync-test-read-mark (mark)
  "Answer the sync's own read, the oldest request on the wire, showing MARK.
MARK nil shows none."
  (let ((read (techo-sync-test-reply
               (let ((answer (techo-sync-test-answer 200 '((cursor . "z") (seq . 7)))))
                 (if mark (techo-sync-test-marked mark answer) answer)))))
    (should (equal (plist-get read :url) techo-sync-test-latest))
    read))

(defun techo-sync-test-node-url ()
  "Return the URL of the Note's node."
  (concat "http://techo.test/v1/nodes/" techo-sync-test-id))

;;;; Pure parts

(ert-deftest techo-sync-test-answers-become-events ()
  "Each answer is the event its status and code name, or none.
An answer to a create or a PUT is Techo's word only with the request
ID it carried echoed back: without the echo, or with another ID's, it
is a `fault', a 401 aside.  So is a lookup's 404 whose code is not
`unknown_request'."
  (cl-flet ((event (machine kind status &optional code replayed echo)
              (techo-sync-answer-event
               machine kind
               (apply #'techo-sync-test-answer status (and code `((code . ,code)))
                      (pcase echo ('none nil) ('other "r2") (_ "r1"))
                      (and replayed '(("techo-replayed" . "true"))))
               "r1")))
    (should (equal (list (event 'create 'create 201) (event 'create 'create 200 nil t)
                         (event 'create 'create 412) (event 'create 'create 400)
                         (event 'create 'create 409 "request_id_reused")
                         (event 'create 'create 409 "invalid_parent")
                         (event 'create 'create 413) (event 'create 'create 401)
                         (event 'create 'create 503) (event 'create 'create 500)
                         (event 'create 'create 504) (event 'create 'create 404)
                         (event 'create 'create 412 "restored"))
                   '(created replayed precondition-failed refused request-id-reused
                             refused too-large unauthorized fault fault fault
                             not-found restored)))
    (should (equal (list (event 'upload 'put 200) (event 'upload 'put 200 nil t)
                         (event 'upload 'put 409 "request_id_reused")
                         (event 'upload 'put 409 "wrong_state")
                         (event 'upload 'put 201) (event 'upload 'put 415)
                         (event 'upload 'put 428))
                   '(applied replayed request-id-reused refused nil nil nil)))
    ;; Not Techo's word: an answer with no echo, or another ID's, a 401
    ;; aside, whatever it says.
    (should (equal (list (event 'create 'create 201 nil nil 'none)
                         (event 'create 'create 200 nil t 'none)
                         (event 'upload 'put 200 nil nil 'none)
                         (event 'upload 'put 200 nil t 'other)
                         (event 'create 'create 412 "precondition_failed" nil 'none)
                         (event 'upload 'put 412 "restored" nil 'none)
                         (event 'create 'create 400 nil nil 'none)
                         (event 'upload 'put 409 "request_id_reused" nil 'none)
                         (event 'upload 'put 404 "not_found" nil 'none)
                         (event 'upload 'put 415 nil nil 'none)
                         (event 'upload 'put 401 nil nil 'none)
                         (event 'upload 'put 401 nil nil 'other))
                   '(fault fault fault fault fault fault fault fault fault fault
                           unauthorized unauthorized)))
    ;; A 413 without the echo: past a size limit, the server's or a proxy's.  No
    ;; event: the Note stops on it (`techo-sync--note-answer').
    (should (equal (list (event 'create 'create 413 "payload_too_large" nil 'none)
                         (event 'upload 'put 413 nil nil 'other))
                   '(nil nil)))
    (should (eq (techo-sync-answer-event 'create 'create (techo-sync-test-answer 201 nil "r1"))
                'fault))
    (should (equal (list (event 'create 'lookup 404 "unknown_request" nil 'none)
                         (event 'upload 'lookup 404 "unknown_request" nil 'none)
                         (event 'create 'lookup 404 "not_found" nil 'none)
                         (event 'upload 'lookup 404 nil nil 'none)
                         (event 'create 'lookup 200 nil nil 'none)
                         (event 'upload 'lookup 503 nil nil 'none)
                         (event 'upload 'lookup 401 nil nil 'none)
                         (event 'upload 'get 404 "not_found" nil 'none)
                         (event 'upload 'get 200 nil nil 'none))
                   '(not-so-far not-so-far fault fault found fault unauthorized
                                not-found head)))
    (should (equal (list (techo-sync-answer-event 'create 'create '(:error timeout))
                         (techo-sync-answer-event 'upload 'put '(:error curl))
                         (techo-sync-answer-event 'upload 'put
                                                  '(:error refused :detail "x")))
                   '(restart recover nil)))))

(ert-deftest techo-sync-test-an-answer-not-techos-may-have-applied ()
  "A write's answer that is not Techo's word may have applied.
What the server did is not known, as after a 500 or a 504.  A 503 did
not apply, and a lookup or a read changes nothing."
  (cl-flet ((applied (event status kind)
              (and (techo-sync--may-have-applied-p
                    event (techo-sync-test-answer status) kind)
                   t)))
    (should (equal (list (applied 'fault 201 'create) (applied 'fault 200 'put)
                         (applied 'fault 412 'put) (applied 'fault 500 'put)
                         (applied 'fault 504 'create) (applied 'fault 503 'create)
                         (applied 'fault 404 'lookup) (applied 'fault 503 'lookup)
                         (applied 'fault 500 'lookup) (applied 'created 201 'create)
                         (applied 'refused 400 'put))
                   '(t t t t t nil nil nil t nil nil)))
    (should-not (techo-sync--may-have-applied-p 'restart '(:error timeout) 'create))))

(ert-deftest techo-sync-test-facts-of-a-create-answer ()
  "Live, echo, own, and tags acknowledged only when the server stored them otherwise."
  (let* ((save (list :title "t" :body "b\n" :tags ["Work"] :props nil))
         (record (list :machine 'create :state 'creating :frozen save :save save
                       :rid "r1" :live 7 :sends 2))
         (sync (list :synced techo-sync-test-m0))
         (answer (lambda (tags)
                   (techo-sync-test-answer
                    201 (techo-sync-test-node techo-sync-test-id 1 `((tags . ,tags)))
                    "r1"))))
    (should (equal (techo-sync-facts record 'created
                                     (list :answer (funcall answer ["work"])
                                           :token 7 :rid-sent "r1" :sync sync))
                   '(live echo holds-frozen budget-left tags-acknowledged own
                          parent-intended)))
    (should-not (memq 'tags-acknowledged
                      (techo-sync-facts record 'created
                                        (list :answer (funcall answer ["Work"])
                                              :token 7 :rid-sent "r1" :sync sync))))
    (should-not (memq 'live (techo-sync-facts record 'created
                                              (list :answer (funcall answer ["Work"])
                                                    :token 6 :rid-sent "r1" :sync sync))))
    (should-not (memq 'echo (techo-sync-facts record 'created
                                              (list :answer (funcall answer ["Work"])
                                                    :token 7 :rid-sent "r2" :sync sync))))))

(ert-deftest techo-sync-test-facts-of-a-dispatch ()
  "A sync due, the budget and the upload's pending save, as the export computes them."
  (let ((context (list :sync (list :synced techo-sync-test-m0))))
    (should-not (techo-sync-facts '(:machine create :state queued) 'dispatch context))
    ;; A client that holds no mark has a sync due: its first create waits.
    (should (equal (techo-sync-facts '(:machine create :state queued) 'dispatch
                                     (list :sync (copy-sequence techo-store-fresh-sync)))
                   '(syncing)))
    ;; Every request of a frozen create counts against the attempt budget,
    ;; in every state: its sends and its reads (the models' `issue').
    (dolist (state '(creating checking))
      (should (equal (techo-sync-facts (list :machine 'create :state state
                                             :frozen '(:body "b") :sends 3)
                                       'dispatch context)
                     '(frozen)))
      (should (equal (techo-sync-facts (list :machine 'create :state state
                                             :frozen '(:body "b") :sends 4)
                                       'dispatch context)
                     '(frozen budget-spent))))
    (let ((record (list :machine 'upload :state 'idle
                        :save '(:body "new\n" :title "t" :tags :keep)
                        :agreed '(:body "old\n" :title "t" :tags :keep)
                        :base-mark techo-sync-test-m0)))
      (should (equal (techo-sync-facts record 'dispatch context) '(pending)))
      (should-not (techo-sync-facts (plist-put (copy-sequence record) :save
                                               '(:body "old\n" :title "t" :tags :keep))
                                    'dispatch context)))))

(ert-deftest techo-sync-test-the-syncs-facts-come-from-the-record-and-the-answer ()
  "An answer's facts for the sync, and its own read's, as the export computes them."
  (let ((synced (list :synced techo-sync-test-m0 :left '("00000000000000a9")
                      :suspect nil :round 3))
        (fresh (copy-sequence techo-store-fresh-sync)))
    (cl-flet ((shows (mark &optional status)
                (techo-sync-test-marked mark (techo-sync-test-answer (or status 200)))))
      (should (equal (techo-sync-sync-answer-facts synced (shows techo-sync-test-m1) nil)
                     '(mark-new)))
      (should (equal (techo-sync-sync-answer-facts synced (shows "00000000000000a9") nil)
                     '(mark-old)))
      (should-not (techo-sync-sync-answer-facts synced (shows techo-sync-test-m0) nil))
      (should-not (techo-sync-sync-answer-facts synced (techo-sync-test-answer 200) nil))
      (should (equal (techo-sync-sync-answer-facts fresh (shows techo-sync-test-m0) nil)
                     '(mark-new)))
      (should (equal (techo-sync-sync-answer-facts synced (techo-sync-test-answer 412) t)
                     '(unmarked-restored)))
      (should (equal (techo-sync-sync-read-facts synced (techo-sync-test-answer 401) 3)
                     '(unauthorized)))
      (should (equal (techo-sync-sync-read-facts synced (techo-sync-test-answer 200) 3)
                     '(mark-none)))
      (should (equal (techo-sync-sync-read-facts synced (shows techo-sync-test-m1 503) 3)
                     '(mark-none)))
      (should (equal (techo-sync-sync-read-facts synced '(:error timeout) 3) '(mark-none)))
      (should (equal (techo-sync-sync-read-facts synced (shows techo-sync-test-m1) 2)
                     '(other-round)))
      (should (equal (techo-sync-sync-read-facts fresh (shows techo-sync-test-m1) 1)
                     '(mark-first)))
      (should (equal (techo-sync-sync-read-facts synced (shows techo-sync-test-m0) 3)
                     '(mark-same)))
      (should-not (techo-sync-sync-read-facts synced (shows techo-sync-test-m1) 3)))
    ;; The marks left: the one shown and the one synced to, less the read's own.
    (should (equal (techo-sync-marks-left (plist-put (copy-sequence synced) :suspect
                                                     techo-sync-test-m1)
                                          techo-sync-test-m1)
                   (list techo-sync-test-m0 "00000000000000a9")))
    (should (equal (techo-sync-marks-left (plist-put (copy-sequence synced) :suspect
                                                     techo-sync-test-m1)
                                          techo-sync-test-m0)
                   (list techo-sync-test-m1 "00000000000000a9")))
    (should (equal (techo-sync-marks-left (plist-put (copy-sequence fresh) :suspect :unshown)
                                          techo-sync-test-m0)
                   nil))))

(ert-deftest techo-sync-test-the-syncs-dispatch-facts-come-from-its-count ()
  "The sync's own read about to go: its budget is spent at the models' count."
  (let ((budget techo-sync-attempt-budget))
    (should-not (techo-sync-sync-dispatch-facts (list :sends (1- budget))))
    (should (equal (techo-sync-sync-dispatch-facts (list :sends budget)) '(budget-spent)))
    (should (equal (techo-sync-sync-dispatch-facts (list :sends (1+ budget)))
                   '(budget-spent)))
    (should-not (techo-sync-sync-dispatch-facts (copy-sequence techo-store-fresh-sync)))
    (should-not (techo-sync-sync-dispatch-facts (list :synced techo-sync-test-m0)))))

(ert-deftest techo-sync-test-the-sync-on-keys-no-named-trace-reaches ()
  "Hold two of the sync's steps the models reach and no named trace does.
The explorations meet them (sync-explored.json); the trace replay takes
named traces only (M1d3a's review).  A 401 to the sync's read after a
stall for want of an answer makes the stall a 401's, so the person is
told to log in, not to resume.  An answer showing the mark the sync is
due on shows a new mark, not one left behind."
  (should (equal (plist-get (techo-sync-sync-effects
                             (list :synced techo-sync-test-m0 :suspect techo-sync-test-m1
                                   :stalled "unanswered")
                             'mark-read '(set-sync-stalled) nil)
                            :stalled)
                 "401"))
  (should (equal (techo-sync-sync-answer-facts
                  (list :synced techo-sync-test-m0 :suspect techo-sync-test-m1)
                  (techo-sync-test-marked techo-sync-test-m1
                                          (techo-sync-test-answer 200 nil))
                  nil)
                 '(mark-new))))

(ert-deftest techo-sync-test-mark-facts-of-a-note ()
  "A Note's mark facts, from its record, the sync record and the answer alone."
  (let* ((synced (list :synced techo-sync-test-m1 :left (list techo-sync-test-m0)))
         (due (list :synced techo-sync-test-m1 :suspect "00000000000000a2"))
         (save '(:body "b\n" :title "t" :tags :keep))
         (base '(:revision 1 :body "a\n" :title "t" :tags [] :state "active"))
         (upload (list :machine 'upload :state 'waiting :live 3 :save save :base base
                       :base-mark techo-sync-test-m0 :sends 1
                       :attempt (list :value save :rid "r1" :if-match 1
                                      :mark techo-sync-test-m0 :was base))))
    (cl-flet ((facts (record sync event answer)
                (techo-sync-facts record event
                                  (list :answer answer :token 3 :rid-sent "r1"
                                        :sync sync))))
      (let ((restored (techo-sync-test-answer 412 '((code . "restored")) "r1")))
        (should (equal (facts upload synced 'restored restored)
                       '(base-mark-stale live echo holds-attempt mark-none)))
        (should (memq 'mark-old (facts upload synced 'restored
                                       (techo-sync-test-marked techo-sync-test-m0 restored))))
        (should (memq 'syncing (facts upload due 'restored restored))))
      (should (equal (techo-sync-facts '(:machine create :state queued)
                                       'dispatch (list :sync due))
                     '(syncing))))))

(ert-deftest techo-sync-test-counts-requests-as-the-models-do ()
  "A freeze or a resume starts the count, and each send adds one.
A step that sends none retires it."
  (cl-flet ((count (sends effects &optional event)
              (plist-get (car (techo-sync-apply-effects
                               (list :sends sends :save '(:body "b")
                                     :base '(:revision 1))
                               effects (list :event event :rid-new "r")))
                         :sends)))
    (should (= (count 3 '(set-frozen write-request-count send-create)) 1))
    (should (= (count 3 '(set-attempt write-request-count send-put)) 1))
    (should (= (count 1 '(clear-result write-request-count send-create)) 2))
    (should (= (count 3 '(clear-result write-request-count send-get) 'resume) 1))
    (should (= (count 3 '(clear-frozen write-request-count)) 0))
    (should (= (count 3 '(clear-result)) 3))))

(ert-deftest techo-sync-test-effects-write-their-fields ()
  "An attempt freezes the save, its bytes' hash and a new ID against the base;
its copies carry the mark the base was read in (rule 2).  The record is
copied, never changed in place."
  (let* ((record (list :save '(:body "b\n") :hash "h" :base '(:revision 4)
                       :base-mark techo-sync-test-m0 :ids '("r0")))
         (result (techo-sync-apply-effects
                  record '(set-attempt write-request-ids write-request-count send-put)
                  (list :event 'dispatch :rid-new "r1"
                        :sync (list :synced techo-sync-test-m1)))))
    (should (equal (plist-get (car result) :attempt)
                   (list :value '(:body "b\n") :rid "r1" :if-match 4 :hash "h"
                         :mark techo-sync-test-m0 :was '(:revision 4))))
    (should (equal (plist-get (car result) :ids) '("r0" "r1")))
    (should (equal (nth 1 result) '(send-put)))
    (should (equal record (list :save '(:body "b\n") :hash "h" :base '(:revision 4)
                                :base-mark techo-sync-test-m0 :ids '("r0")))))
  (should-error (techo-sync-apply-effects nil '(drop-record) nil)
                :type 'techo-sync-outside-slice)
  (should-error (techo-sync-apply-effects nil '(write-given-up) '(:event head))
                :type 'techo-sync-outside-slice))

(ert-deftest techo-sync-test-a-tag-save-keeps-the-acknowledgment-only-if-kept ()
  "A tag save's `set-tag-ack' keeps the acknowledgment held only with `ack-kept'.
The models' `save_tags' keeps it for the same raw tags as a set; with
no `ack-kept', a step no model makes, the value is beyond the slice."
  (let ((record (list :tag-ack '(["Work" "Home"] . ["home" "work"])
                      :save '(:tags ["Home" "Work"]))))
    (should (equal (plist-get (car (techo-sync-apply-effects
                                    record '(set-tag-ack)
                                    '(:event save-tags :facts (ack-kept))))
                              :tag-ack)
                   '(["Work" "Home"] . ["home" "work"])))
    (should-error (techo-sync-apply-effects record '(set-tag-ack)
                                            '(:event save-tags :facts nil))
                  :type 'techo-sync-outside-slice)))

(ert-deftest techo-sync-test-values-only-for-our-own-live-answer ()
  "Base, outcome and given-up IDs come only from our own live answer.
Any other answer's step is beyond the slice."
  (let ((record (list :frozen '(:body "b\n") :frozen-hash "h" :save '(:body "b\n")))
        (context (lambda (facts)
                   (list :event 'created :facts facts :rid-sent "r"
                         :answer (techo-sync-test-answer
                                  201 (techo-sync-test-node techo-sync-test-id 1))))))
    (should (equal (plist-get (car (techo-sync-apply-effects
                                    record '(set-base write-given-up set-outcome)
                                    (funcall context '(own live))))
                              :agreed-hash)
                   "h"))
    (dolist (facts '((own) (live) nil))
      (should-error (techo-sync-apply-effects record '(set-base)
                                              (funcall context facts))
                    :type 'techo-sync-outside-slice))
    (should-error (techo-sync-apply-effects record '(write-given-up)
                                            (funcall context '(live)))
                  :type 'techo-sync-outside-slice)))

(ert-deftest techo-sync-test-holds-compares-every-sent-field ()
  "A save still holds what was sent only when body, title, props and tags agree."
  (let ((sent '(:body "b\n" :title "t" :props nil :tags ["a" "b"])))
    (should (techo-sync--holds '(:body "b\n" :title "t" :props nil :tags ["b" "a"])
                               sent))
    (should-not (techo-sync--holds '(:body "b\n" :title "u" :props nil :tags ["a" "b"])
                                   sent))
    (should-not (techo-sync--holds '(:body "c\n" :title "t" :props nil :tags ["a" "b"])
                                   sent))
    (should-not (techo-sync--holds '(:body "b\n" :title "t" :props ((at . "2026-12-01"))
                                           :tags ["a" "b"])
                                   sent))
    (should-not (techo-sync--holds '(:body "b\n" :title "t" :props nil :tags ["a"])
                                   sent))))

(ert-deftest techo-sync-test-a-local-edit-is-against-the-agreement ()
  "Pending is the file's projection against the one last agreed.
Tags compare as sets; what the server keeps unnormalised is no edit."
  (let ((record (list :save '(:body "x\n" :title "t" :tags ["b" "a"])
                      :agreed '(:body "x\n" :title "t" :tags ["a" "b"])
                      :base '(:revision 2 :body "x" :title "t " :tags ["a" "b"]))))
    (should-not (techo-sync-pending-p record))
    (should (techo-sync-pending-p (plist-put (copy-sequence record) :save
                                             '(:body "y\n" :title "t" :tags ["a" "b"]))))
    (should (techo-sync-pending-p (plist-put (copy-sequence record) :agreed nil)))))

(ert-deftest techo-sync-test-makes-uuids ()
  "Version 7 carries the time first; version 4 is random; both have the variant."
  (let ((v7 (techo-sync-uuid #x0193a5c09000)) (v4 (techo-sync-uuid)))
    (should (techo-note-v7-p v7))
    (should (string-prefix-p "0193a5c0-9000-7" v7))
    (should (string-match-p "\\`[0-9a-f]\\{8\\}-[0-9a-f]\\{4\\}-4[0-9a-f]\\{3\\}-[89ab][0-9a-f]\\{3\\}-[0-9a-f]\\{12\\}\\'"
                            v4))
    (should-not (equal v4 (techo-sync-uuid)))))

(ert-deftest techo-sync-test-checks-a-page ()
  "A page's cursor, its seqs in order up to latest, and each item's own node."
  (cl-flet ((page (cursor latest &rest items)
              `((items . ,(vconcat items)) (cursor . ,cursor)
                (latest . ((seq . ,latest)))))
            (item (seq &optional id node)
              `((seq . ,seq) (op . "update") (id . ,(or id "a"))
                (node . ,(or node `((id . ,(or id "a")) (revision . 1)
                                    (snapshot . 1)))))))
    (should-not (techo-sync-page-problem (page "c" 3 (item 2) (item 3)) 1))
    (should-not (techo-sync-page-problem (page "c" 3 (item 2 "a" :null)) nil))
    (should (techo-sync-page-problem (page nil 3) 1))
    (should (techo-sync-page-problem (page "" 3) 1))
    (should-not (techo-sync-page-problem
                 (page (make-string techo-sync-cursor-bound ?a) 3) 3))
    (should (techo-sync-page-problem
             (page (make-string (1+ techo-sync-cursor-bound) ?a) 3) 3))
    (should (techo-sync-page-problem (page "c" 3 (item 3)) 1))
    (should (techo-sync-page-problem (page "c" 3 (item 2) (item 4)) 1))
    (should (techo-sync-page-problem (page "c" 3 (item 4)) 3))
    (should (techo-sync-page-problem (page "c" 3 (item 2 "a" '((id . "b")))) 1))
    (should (techo-sync-caught-up-p (page "c" 3)))
    (should (techo-sync-caught-up-p (page "c" 3 (item 2) (item 3))))
    (should-not (techo-sync-caught-up-p (page "c" 4 (item 2) (item 3))))))

(ert-deftest techo-sync-test-an-item-whose-node-contradicts-itself-is-refused ()
  "An item's node shows a snapshot from 1 to its revision, and is not older.
A node that shows no snapshot, or a null one, is not refused: its body
is read (`techo-sync-test-a-node-that-shows-no-snapshot-is-read')."
  (cl-flet ((page (&rest items)
              `((items . ,(vconcat items)) (cursor . "c") (latest . ((seq . 2)))))
            (item (revision node)
              `((seq . 2) (op . "update") (id . "a") (revision . ,revision)
                (node . ,(cons '(id . "a") node)))))
    (dolist (node '(((revision . 2) (snapshot . 1)) ((revision . 2) (snapshot . 2))
                    ((revision . 2)) ((revision . 2) (snapshot . :null))))
      (should-not (techo-sync-page-problem (page (item 2 node)) 1)))
    (dolist (node '(((revision . 2) (snapshot . 0)) ((revision . 2) (snapshot . 3))
                    ((revision . 2) (snapshot . "1")) ((snapshot . 1))))
      (should (techo-sync-page-problem (page (item 2 node)) 1)))
    (should (techo-sync-page-problem (page (item 3 '((revision . 2) (snapshot . 1)))) 1))))

(ert-deftest techo-sync-test-an-item-with-no-node-object-is-refused ()
  "An item's `node' is an object or null: absent, or anything else, refused.
Never read as a node deleted on the server."
  (cl-flet ((page (members)
              `((items . [((seq . 2) (op . "update") (id . "a") (revision . 2)
                           ,@members)])
                (cursor . "c") (latest . ((seq . 2))))))
    (should-not (techo-sync-page-problem (page '((node . :null))) 1))
    (should-not (techo-sync-page-problem
                 (page '((node . ((id . "a") (revision . 2) (snapshot . 2))))) 1))
    (dolist (members '(() ((node . "a")) ((node . 2)) ((node . ["a"])) ((node . :false))))
      (should (string-match-p "node" (or (techo-sync-page-problem (page members) 1) ""))))))

(ert-deftest techo-sync-test-an-empty-page-below-its-latest-is-refused ()
  "An empty page is at its latest: below the seq it was asked after, refused.
With that seq not known, nothing says it is below."
  (let ((page '((items . []) (cursor . "c") (latest . ((seq . 3))))))
    (should (techo-sync-page-problem page 1))
    (should-not (techo-sync-page-problem page 3))
    (should-not (techo-sync-page-problem page nil))))

(ert-deftest techo-sync-test-a-page-gives-the-position-to-keep ()
  "A page of items gives its cursor and its last seq; an empty one keeps both.
An empty page gives back the cursor it was asked after, so the cursor
stored stays; with none stored, the page's is kept."
  (cl-flet ((page (cursor &rest seqs)
              `((items . ,(vconcat (mapcar (lambda (s) `((seq . ,s))) seqs)))
                (cursor . ,cursor) (latest . ((seq . 9))))))
    (should (equal (techo-sync-page-position (page "c3" 2 3) "c1" 1) '("c3" . 3)))
    (should (equal (techo-sync-page-position (page "c3" 2 3) nil nil) '("c3" . 3)))
    (should (equal (techo-sync-page-position (page "c9") "c1" 1) '("c1" . 1)))
    (should (equal (techo-sync-page-position (page "c9") nil 0) '("c9" . 0)))
    (should (equal (techo-sync-page-position (page "c9") nil nil) '("c9")))))

(ert-deftest techo-sync-test-what-the-feed-does-with-an-item ()
  "Skip what is not ours, held, a link or gone; apply to a clean Note.
A Note that cannot take the item is behind, a deleted node marks its
Note gone, a node alive brings a gone Note back, and an op the guide
does not list is the node changed.  A node that shows no snapshot is
read."
  (let* ((base '(:revision 3 :state "active" :parent nil :body "b\n" :title "t"
                           :tags []))
         (clean (list :machine 'upload :state 'idle :base base
                      :save '(:body "b\n" :title "t" :tags [])
                      :agreed '(:body "b\n" :title "t" :tags [])))
         (gone (plist-put (copy-sequence clean) :gone "deleted"))
         (item (lambda (op revision snapshot &optional node)
                 `((op . ,op) (id . "a")
                   (node . ,(or node `((id . "a") (state . "active") (parent . :null)
                                       (revision . ,revision)
                                       (snapshot . ,snapshot))))))))
    (should (eq (car (techo-sync-item-action (funcall item "update" 4 4) nil)) 'skip))
    (should (equal (techo-sync-item-action (funcall item "update" 3 3) clean)
                   '(skip . "held")))
    (should (equal (techo-sync-item-action (funcall item "update" 4 4) clean)
                   '(apply . t)))
    (should (equal (techo-sync-item-action (funcall item "tags" 4 3) clean) '(apply)))
    (should (equal (techo-sync-item-action (funcall item "frobnicate" 4 4) clean)
                   '(apply . t)))
    (should (equal (techo-sync-item-action (funcall item "frobnicate" 3 3) clean)
                   '(skip . "held")))
    (should (eq (car (techo-sync-item-action (funcall item "frobnicate" 4 4) gone))
                'back))
    (dolist (node '(((id . "a") (state . "active") (parent . :null) (revision . 4))
                    ((id . "a") (state . "active") (parent . :null) (revision . 4)
                     (snapshot . :null))))
      (should (equal (techo-sync-item-action (funcall item "tags" 4 nil node) clean)
                     '(apply . t))))
    (should (eq (car (techo-sync-item-action (funcall item "purge" 5 3 :null) clean))
                'gone))
    (should (equal (techo-sync-item-action (funcall item "purge" 5 3 :null) gone)
                   '(skip . "gone on the server")))
    (dolist (alive (list (funcall item "update" 5 5) (funcall item "link" 5 5)))
      (should (eq (car (techo-sync-item-action alive gone)) 'back)))
    (dolist (op '("link" "unlink"))
      (should (eq (car (techo-sync-item-action (funcall item op 4 4) clean)) 'skip)))
    (should (equal (techo-sync-item-action (funcall item "update" 4 4)
                                           (plist-put (copy-sequence clean) :stopped "x"))
                   '(behind . "the Note is stopped")))
    (should (equal (techo-sync-item-action (funcall item "update" 3 3)
                                           (plist-put (copy-sequence clean) :stopped "x"))
                   '(skip . "held")))
    (should (equal (techo-sync-item-action (funcall item "update" 4 4)
                                           (plist-put (copy-sequence clean) :conflict "m"))
                   '(behind . "the Note's ID is in two files")))
    (dolist (edited (list (plist-put (copy-sequence clean) :save
                                     '(:body "mine\n" :title "t" :tags []))
                          (plist-put (copy-sequence clean) :in-flight 9)
                          (plist-put (copy-sequence clean) :state 'refused)))
      (should (eq (car (techo-sync-item-action (funcall item "update" 4 4) edited))
                  'behind)))
    ;; A trash is taken as any change, no read (M2d1); an archive is not.
    (should (equal (techo-sync-item-action
                    (funcall item "trash" 4 3 '((id . "a") (state . "trashed")
                                                (parent . :null) (revision . 4)
                                                (snapshot . 3)))
                    clean)
                   '(apply)))
    (should (equal (techo-sync-item-action
                    (funcall item "archive" 4 3 '((id . "a") (state . "archived")
                                                  (parent . :null) (revision . 4)
                                                  (snapshot . 3)))
                    clean)
                   '(behind . "the Note was archive on the server; that is not in this \
slice")))
    ;; A trash that meets a local edit is behind, saying so; any other hold
    ;; in its own words.
    (dolist (held (list (cons (plist-put (copy-sequence clean) :state 'refused)
                              "the Note was trashed on the server while it holds an edit \
not sent: kept here")
                        (cons (plist-put (copy-sequence clean) :stopped "x")
                              "the Note is stopped")))
      (should (equal (techo-sync-item-action
                      (funcall item "trash" 4 3 '((id . "a") (state . "trashed")
                                                  (parent . :null) (revision . 4)
                                                  (snapshot . 3)))
                      (car held))
                     (cons 'behind (cdr held)))))))

;;;; The local trash (M2d1): the pure parts

(ert-deftest techo-sync-test-state-takeable-trash-and-untrash-not-archive-or-move ()
  "A trash or an untrash is taken as any change; an archive or a move is not.
The same state and parent is taken too."
  (cl-flet ((takes (was now &optional parent)
              (and (techo-sync-state-takeable-p (list :state was :parent nil)
                                                (list :state now :parent parent))
                   t)))
    (should (equal (list (takes "active" "active") (takes "active" "trashed")
                         (takes "trashed" "active") (takes "trashed" "trashed"))
                   '(t t t t)))
    (should (equal (list (takes "active" "archived") (takes "archived" "trashed")
                         (takes "archived" "active") (takes "active" "active" "p")
                         (takes "active" "trashed" "p"))
                   '(nil nil nil nil nil)))))

(defun techo-sync-test-at-rest (&rest changes)
  "Return a clean upload record at rest on an active base.
CHANGES, a plist, change it."
  (let ((record (list :id "a" :file "/n/n.org" :machine 'upload :state 'idle
                      :base '(:revision 3 :state "active" :parent nil)
                      :save '(:body "b\n" :title "t" :tags [])
                      :agreed '(:body "b\n" :title "t" :tags []) :agreed-hash "h3")))
    (cl-loop for (key value) on changes by #'cddr
             do (setq record (plist-put record key value)))
    record))

(defconst techo-sync-test-trashed-base '(:revision 4 :state "trashed" :parent nil)
  "A base the server trashed.")

(ert-deftest techo-sync-test-move-owed-trash-when-away-and-not-in-the-trash ()
  "A Note trashed or purged on the server, its text not in its trash, owes a trash.
At rest, its node active, and in the trash and trashed, it owes nothing."
  (should (eq (techo-sync-move-owed (techo-sync-test-at-rest :base techo-sync-test-trashed-base))
              'trash))
  (should (eq (techo-sync-move-owed (techo-sync-test-at-rest :gone "deleted" :purged t)) 'trash))
  (should-not (techo-sync-move-owed (techo-sync-test-at-rest)))
  (should-not (techo-sync-move-owed (techo-sync-test-at-rest :gone "a 404")))
  (dolist (away (list (techo-sync-test-at-rest :base techo-sync-test-trashed-base)
                      (techo-sync-test-at-rest :purged t :gone "deleted")))
    (should-not (techo-sync-move-owed (plist-put away :trash '(:from "/n/n.org"))))))

(ert-deftest techo-sync-test-move-owed-none-while-the-note-holds-itself ()
  "A Note that holds itself owes no trash; its file stays where it is.
A local edit, a request out, a review, a stop or a second file."
  (dolist (hold '((:save (:body "mine\n" :title "t" :tags [])) (:state refused)
                  (:in-flight 7) (:review (:words "w")) (:stopped "x") (:conflict "/n/m.org")))
    (dolist (away '((:base (:revision 4 :state "trashed" :parent nil)) (:purged t)))
      (should-not (techo-sync-move-owed
                   (apply #'techo-sync-test-at-rest (append hold away)))))))

(ert-deftest techo-sync-test-move-owed-none-while-to-settle ()
  "A Note to read again since the feed started again owes no trash yet."
  (should-not (techo-sync-move-owed
               (techo-sync-test-at-rest :base techo-sync-test-trashed-base :settle t)))
  (should-not (techo-sync-move-owed
               (techo-sync-test-at-rest :base techo-sync-test-trashed-base :settle 'read))))

(ert-deftest techo-sync-test-move-owed-none-while-an-intent-stands ()
  "A write or a move not acknowledged holds a move either way: recovery is first."
  (should-not (techo-sync-move-owed (techo-sync-test-at-rest :base techo-sync-test-trashed-base
                                                             :intent '(:before "a"))))
  (should-not (techo-sync-move-owed (techo-sync-test-at-rest :trash '(:from "/n/n.org")
                                                             :intent '(:move trash)))))

(ert-deftest techo-sync-test-move-owed-untrash-when-in-the-trash-and-not-away ()
  "In the trash, its node active and not purged: a move back is owed.
A local edit does not hold it: the trash file sends nothing."
  (should (eq (techo-sync-move-owed (techo-sync-test-at-rest :trash '(:from "/n/n.org")))
              'untrash))
  (should (eq (techo-sync-move-owed (techo-sync-test-at-rest :trash '(:from "/n/n.org")
                                                             :stopped "x"))
              'untrash))
  (should-not (techo-sync-move-owed (techo-sync-test-at-rest :trash '(:from "/n/n.org")
                                                             :purged t :gone "deleted"))))

(ert-deftest techo-sync-test-trash-name-beside-the-file ()
  "The trash file is NAME_trash beside the file, as Org's `_archive'."
  (should (equal (techo-sync-trash-name "/n/todo.org" "id" #'ignore) "/n/todo.org_trash"))
  (should (equal (techo-sync-trash-names "/n/todo" "id") '("/n/todo_trash" "/n/todo-id_trash"))))

(ert-deftest techo-sync-test-trash-name-takes-the-id-when-taken ()
  "A taken trash name takes the Note's ID after the file's base."
  (should (equal (techo-sync-trash-name "/n/todo.org" "id"
                                        (lambda (name) (equal name "/n/todo.org_trash")))
                 "/n/todo-id.org_trash")))

(ert-deftest techo-sync-test-trash-name-none-when-both-are-taken ()
  "Both trash names taken: none, and the move waits."
  (should-not (techo-sync-trash-name "/n/todo.org" "id" #'always)))

(defun techo-sync-test-move-facts (&rest changes)
  "Return the facts of a trash that nothing stops: n.org to n.org_trash in /n/.
CHANGES, a plist, change them."
  (let ((facts (list :direction 'trash :event "was trashed on the server" :name "n.org"
                     :from "/n/n.org" :to "/n/n.org_trash"
                     :names '("/n/n.org_trash" "/n/n-a.org_trash")
                     :shown "/n/n.org_trash" :dir t :where "/n/" :exists t :buffers nil
                     :auto-save nil :links 1 :writable t :hash "h3" :agreed "h3" :taken nil)))
    (cl-loop for (key value) on changes by #'cddr
             do (setq facts (plist-put facts key value)))
    facts))

(defun techo-sync-test-back-facts (&rest changes)
  "Return the facts of a move back that nothing stops: n.org_trash to n.org.
CHANGES, a plist, change them."
  (apply #'techo-sync-test-move-facts
         (append changes (list :direction 'untrash :event "is on the server again"
                               :from "/n/n.org_trash" :to "/n/n.org" :shown "/n/n.org"))))

(ert-deftest techo-sync-test-move-problem-none ()
  "A trash, a purge or an untrash nothing holds moves."
  (should-not (techo-sync-move-problem (techo-sync-test-move-facts)))
  (should-not (techo-sync-move-problem
               (techo-sync-test-move-facts :event "was purged on the server")))
  (should-not (techo-sync-move-problem (techo-sync-test-back-facts))))

(ert-deftest techo-sync-test-move-problem-a-directory-gone ()
  "A directory not there (unmounted?) holds the move, which goes once it is back."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :dir nil :exists nil))
                 "n.org was trashed on the server, but /n/ is not there (unmounted?): it \
moves once that is back")))

(ert-deftest techo-sync-test-move-problem-the-file-gone ()
  "A file gone from disk: nothing moves."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :exists nil))
                 "n.org was trashed on the server, but n.org is gone from disk: nothing moves"))
  (should (equal (techo-sync-move-problem (techo-sync-test-back-facts :exists nil))
                 "n.org is on the server again, but n.org_trash is gone from disk: nothing \
moves")))

(ert-deftest techo-sync-test-move-problem-both-trash-names-taken ()
  "Both trash names taken hold the move, naming both."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :to nil :shown nil))
                 "n.org was trashed on the server, but n.org_trash and n-a.org_trash are \
both taken: move one away, then poll again")))

(ert-deftest techo-sync-test-move-problem-a-buffer-on-either-name ()
  "A buffer that visits the file, or its new name, holds the move, and is named."
  (should (equal (techo-sync-move-problem
                  (techo-sync-test-move-facts :buffers '(("n.org<2>" . "/n/n.org"))))
                 "n.org was trashed on the server: n.org is open in buffer n.org<2>: close \
it, then poll, and n.org moves to /n/n.org_trash"))
  (should (equal (techo-sync-move-problem
                  (techo-sync-test-back-facts :buffers '(("n.org" . "/n/n.org"))))
                 "n.org is on the server again: n.org is open in buffer n.org: close it, \
then poll, and n.org_trash moves to /n/n.org")))

(ert-deftest techo-sync-test-move-problem-a-newer-auto-save ()
  "An auto-save file newer than the file holds the move (J10)."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :auto-save "/n/#n.org#"))
                 "n.org was trashed on the server: n.org has unsaved work in its auto-save \
file, /n/#n.org#: recover it with M-x recover-file, or delete the auto-save file, then \
poll again")))

(ert-deftest techo-sync-test-move-problem-a-second-name ()
  "A second name, a hard link, holds the move, which would leave it behind."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :links 2))
                 "n.org was trashed on the server: n.org has a second name, a hard link, \
which a move would leave behind: remove the other name, then poll again")))

(ert-deftest techo-sync-test-move-problem-a-read-only-directory ()
  "A read-only directory holds the move, which makes a new name there."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :writable nil))
                 "n.org was trashed on the server: n.org is in a read-only directory, where \
a move makes a new name: make the directory writable, then poll again")))

(ert-deftest techo-sync-test-move-problem-bytes-not-those-agreed ()
  "Bytes not those agreed stop the move: an edit not sent, or a trash edited.
Each direction says so in its own words, and the way out; a purge's
words say the text is kept and why it cannot be sent."
  (should (equal (techo-sync-move-problem (techo-sync-test-move-facts :hash "h4"))
                 "n.org was trashed on the server while it holds an edit not sent: kept \
here"))
  (should (equal (techo-sync-move-problem
                  (techo-sync-test-move-facts :hash nil :event "was purged on the server"))
                 "n.org was purged on the server: it holds an edit not sent; its text is \
kept here, and Techo cannot send it, since the Note no longer exists on the server"))
  (should (equal (techo-sync-move-problem (techo-sync-test-back-facts :hash "h4"))
                 "n.org is on the server again: n.org_trash, where its text is kept, \
changed on disk since it was trashed: put back what it held and poll again, or forget \
the Note with M-x techo-sync-forget in its buffer")))

(ert-deftest techo-sync-test-move-problem-a-taken-name-is-never-overwritten ()
  "A move back onto a name taken waits, never overwriting; the words say by what.
Another file; another Note's file, which renaming stops syncing; a
file holding this same Note; a name another Note's record holds."
  (dolist (case '((file "n.org is on the server again, but another file is at n.org: move \
it away, then poll again, and n.org_trash moves back")
                  (note "n.org is on the server again, but n.org is the file of another \
Note Techo syncs: rename it, which stops syncing it, or forget that Note, then poll \
again, and n.org_trash moves back")
                  (same "n.org is on the server again, but n.org holds this same Note \
already, saved there since its trash: keep one of n.org and n.org_trash and remove the \
other, then poll again")
                  (claimed "n.org is on the server again, but another Note Techo syncs \
names n.org: forget that Note, then poll again, and n.org_trash moves back")))
    (should (equal (list (car case)
                         (techo-sync-move-problem (techo-sync-test-back-facts :taken (car case))))
                   case))))

(ert-deftest techo-sync-test-move-recovery-finishes-one-file ()
  "Both names on one file, as a kill between the two steps leaves it: finished."
  (should (eq (techo-sync-move-recovery '(:from t :to t :same t)) 'finish)))

(ert-deftest techo-sync-test-move-recovery-acknowledges-the-new-name-alone ()
  "Only the new name there: it moved, acknowledged whatever its bytes."
  (should (eq (techo-sync-move-recovery '(:to t)) 'acknowledge)))

(ert-deftest techo-sync-test-move-recovery-retires-the-old-name-alone ()
  "Only the old name there: it never moved, retired, owed again."
  (should (eq (techo-sync-move-recovery '(:from t)) 'retire)))

(ert-deftest techo-sync-test-move-recovery-keeps-an-intent-with-nothing-there ()
  "Neither name there, their directory there or not (unmounted?): the intent stays."
  (should (eq (techo-sync-move-recovery nil) 'absent)))

(ert-deftest techo-sync-test-move-recovery-keeps-an-intent-with-two-files ()
  "Both names there as two different files: the intent stays, nothing deleted.
Never dropped, whatever the bytes at either name."
  (should (eq (techo-sync-move-recovery '(:from t :to t)) 'both)))

(ert-deftest techo-sync-test-a-note-behind-is-settled-by-its-base ()
  "The highest revision known to wait is kept, with the newest words.
So is the highest read that showed a cause only a read sees, which no
read is asked for again (`:tried').  A base at that revision or past
it settles it, and none is added where none was.  A Note gone on the
server is not behind."
  (should (equal (techo-sync-behind-after nil 2 "a") '(:revision 2 :why "a")))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a") 2 "b")
                 '(:revision 3 :why "b")))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a") nil "b")
                 '(:revision 3 :why "b")))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a") 4 "b")
                 '(:revision 4 :why "b")))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a") 4 "b" 4)
                 '(:revision 4 :why "b" :tried 4)))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a" :tried 3) 4 "b")
                 '(:revision 4 :why "b" :tried 3)))
  (should (equal (techo-sync-behind-after '(:revision 3 :why "a") nil "b" 5)
                 '(:revision 5 :why "b" :tried 5)))
  (should (techo-sync-catch-up-p '(:behind (:revision 3 :why "a" :tried 2))))
  (should-not (techo-sync-catch-up-p '(:behind (:revision 3 :why "a" :tried 3))))
  (should-not (techo-sync-catch-up-p '(:behind (:revision 3 :why "a") :gone "deleted")))
  (cl-flet ((settled (base)
              (plist-get (techo-sync-behind-settled
                          (list :base (list :revision base)
                                :behind (list :revision 3 :why "a")))
                         :behind)))
    (should (equal (mapcar #'settled '(2 3 4)) '((:revision 3 :why "a") nil nil))))
  (should (equal (techo-sync-behind-settled (list :base '(:revision 4)))
                 (list :base '(:revision 4))))
  (should (equal (techo-sync-behind-settled (list :behind '(:revision 1 :why "a")))
                 (list :behind '(:revision 1 :why "a"))))
  (should (techo-sync-behind-p '(:behind (:revision 2 :why "a"))))
  (should-not (techo-sync-behind-p '(:behind (:revision 2 :why "a") :gone "deleted")))
  (should-not (techo-sync-behind-p '(:base (:revision 2)))))

;;;; Starting again (M2a2): the pure parts

(defconst techo-sync-test-settle-base
  '(:id "a" :kind "note" :state "active" :parent nil :title "t" :body "b\n"
        :content-type "text/org" :props nil :tags [] :revision 3 :snapshot 3 :updated 3)
  "The base of a Note read again since the feed started again: revision 3.")

(defun techo-sync-test-settling (&rest changes)
  "Return a clean upload record at rest on revision 3, read under m0, to settle.
CHANGES, a plist, change it."
  (let ((record (list :id "a" :file "/notes/n.org" :machine 'upload :state 'idle
                      :base techo-sync-test-settle-base :base-mark "m0" :settle t
                      :save '(:body "b\n" :title "t" :tags [])
                      :agreed '(:body "b\n" :title "t" :tags []) :agreed-hash "h3")))
    (cl-loop for (key value) on changes by #'cddr
             do (setq record (plist-put record key value)))
    record))

(defun techo-sync-test-settle-node (&rest edits)
  "Return a read of the base node: the base, with the plist EDITS."
  (let ((node (copy-sequence techo-sync-test-settle-base)))
    (cl-loop for (key value) on edits by #'cddr do (setq node (plist-put node key value)))
    node))

(ert-deftest techo-sync-test-what-a-read-settles-after-starting-again ()
  "A Note read again since the feed started again: as it was, its base stands.
A read that is the base as it was, everything a read shows, is
confirmed under either mark the read showed.  A base read under that
mark and a newer revision is the ordinary feed case.  A read whose
answer showed no mark settles nothing.  Any other means the base's
revision is not the server's: a local edit, or a file whose bytes are
not those last agreed, puts the Note in review; with neither, the read
is taken, and the person told the revision lost."
  (let ((clean (techo-sync-test-settling)))
    (dolist (synced '("m0" "m1"))
      (should (equal (list synced (techo-sync-settle-outcome
                                   clean (techo-sync-test-settle-node) synced "h3"))
                     (list synced '(confirmed)))))
    ;; The same revision with another body, or another tag, is not as it was.
    (dolist (node (list (techo-sync-test-settle-node :body "theirs\n")
                        (techo-sync-test-settle-node :tags ["x"])
                        (techo-sync-test-settle-node :state "archived")))
      (dolist (synced '("m0" "m1"))
        (should (equal (list synced (car (techo-sync-settle-outcome clean node synced "h3")))
                       (list synced 'taken)))))
    (let ((newer (techo-sync-test-settle-node :revision 4 :body "theirs\n")))
      (should (equal (techo-sync-settle-outcome clean newer "m0" "h3") '(apply)))
      ;; A newer revision under another mark is no newer: revisions are used again.
      (should (eq (car (techo-sync-settle-outcome clean newer "m1" "h3")) 'taken))
      (should (eq (car (techo-sync-settle-outcome (plist-put (copy-sequence clean) :base-mark nil)
                                                  newer "m1" "h3"))
                  'taken)))
    ;; An answer that shows no mark settles nothing, as it was or not.
    (dolist (node (list (techo-sync-test-settle-node)
                        (techo-sync-test-settle-node :revision 1 :body "theirs\n")))
      (let ((unmarked (techo-sync-settle-outcome clean node nil "h3")))
        (should (eq (car unmarked) 'unmarked))
        (should (techo-sync-test-said "\\`n\\.org: its read showed no restore mark" (cdr unmarked)))))
    (let ((older (techo-sync-test-settle-node :revision 1 :body "theirs\n")))
      ;; With no edit: taken, saying what is lost.
      (let ((taken (techo-sync-settle-outcome clean older "m1" "h3")))
        (should (eq (car taken) 'taken))
        (should (techo-sync-test-said "\\`n\\.org: .*revision 3.*revision 1" (cdr taken))))
      ;; A file not read (gone, or a write not acknowledged) is no evidence of an edit.
      (should (eq (car (techo-sync-settle-outcome clean older "m1" nil)) 'taken))
      ;; A local edit, or a file changed since its agreement: review.
      (dolist (edited (list (techo-sync-test-settling :save '(:body "mine\n" :title "t" :tags []))
                            (techo-sync-test-settling :state 'refused)))
        (let ((review (techo-sync-settle-outcome edited older "m1" "h3")))
          (should (eq (car review) 'review))
          (should (equal (plist-get (cdr review) :revision) 1))
          (should (techo-sync-test-said "local edit" (plist-get (cdr review) :words)))))
      (let ((review (techo-sync-settle-outcome clean older "m1" "h-other")))
        (should (eq (car review) 'review))
        (should (techo-sync-test-said "changed" (plist-get (cdr review) :words)))))))

(ert-deftest techo-sync-test-an-item-of-a-note-to-settle-is-read-again ()
  "An item of a Note to settle is read again, never held or applied.
A node puts it behind, to be read again, even below its base, whose
revision is no longer the server's; a null node marks it gone, before a
gone Note's check."
  (let ((settle (techo-sync-test-settling))
        (item (lambda (revision &optional node)
                `((op . "update") (id . "a")
                  (node . ,(or node `((id . "a") (state . "active") (parent . :null)
                                      (revision . ,revision) (snapshot . ,revision))))))))
    (dolist (record (list settle (plist-put (copy-sequence settle) :gone "deleted")))
      (dolist (revision '(2 3 4))
        (should (equal (list revision (techo-sync-item-action (funcall item revision) record))
                       (list revision '(behind . "read again since the feed started again")))))
      (should (eq (car (techo-sync-item-action (funcall item 5 :null) record)) 'gone)))))

(ert-deftest techo-sync-test-a-note-to-settle-is-read-at-a-poll ()
  "Each poll reads a Note to settle, gone or not, till a read settles it.
One whose write was held after its read is read again too, though a
read showed a cause only a read sees."
  (should (techo-sync-catch-up-p '(:settle t)))
  (should (techo-sync-catch-up-p '(:settle t :gone "deleted")))
  (should (techo-sync-catch-up-p '(:settle t :behind (:revision 2 :why "a" :tried 2))))
  (should (techo-sync-catch-up-p '(:settle read :behind (:revision 2 :why "a"))))
  (should (techo-sync-catch-up-p '(:settle read :behind (:revision 2 :why "a" :tried 2))))
  (should-not (techo-sync-catch-up-p '(:behind (:revision 2 :why "a" :tried 2)))))

;;;; Resolving a review (M2b2): the pure parts

(ert-deftest techo-sync-test-a-review-keeps-the-version-it-was-decided-on ()
  "A review keeps the node its read showed and the mark that answer showed.
For a local edit and for a file changed on disk.  Its words name its
two ways out, resolve and resolve with a prefix.  The review's kind,
node and mark are what `techo-sync-review-of' gives; a review an
earlier build kept has no node, and a Note not in review no review."
  (let ((older (techo-sync-test-settle-node :revision 1 :body "theirs\n")))
    (dolist (case (list (list (techo-sync-test-settling :save '(:body "mine\n" :title "t" :tags []))
                              "h3")
                        (list (techo-sync-test-settling) "h-other")))
      (let ((review (cdr (techo-sync-settle-outcome (car case) older "m1" (cadr case)))))
        (should (equal (list (plist-get review :revision) (plist-get review :node)
                             (plist-get review :mark))
                       (list 1 older "m1")))
        (should (techo-sync-test-said "nothing is sent or written: M-x techo-sync-resolve keeps \
the file and sends it on top of the server's version; C-u M-x techo-sync-resolve takes the \
server's version into the file\\'"
                                      (plist-get review :words)))))
    (should (equal (techo-sync-review-of
                    (techo-sync-test-settling :review (list :revision 1 :words "w" :node older
                                                            :mark "m1")))
                   (list :kind 'restored :node older :mark "m1")))
    (should (equal (techo-sync-review-of (techo-sync-test-settling :review '(:revision 1 :words "w")))
                   '(:kind restored :node nil :mark nil)))
    (should-not (techo-sync-review-of (techo-sync-test-settling)))))

;;;; Decide after a final 412 (M2b3): the pure parts

(defconst techo-sync-test-decide-base
  '(:id "a" :kind "note" :state "active" :parent nil :title "t" :body "a\nb\nc\nd\ne\n"
        :content-type "text/org" :props nil :tags ["x"] :revision 3)
  "The base a 412's Decide merges from: revision 3, the revision expected.")

(defun techo-sync-test-decide-save (&rest changes)
  "Return the latest save: the base's text, title and tags.
The plist CHANGES change it."
  (let ((save (list :id "a" :kind "note" :title "t" :body "a\nb\nc\nd\ne\n"
                    :content-type "text/org" :tags ["x"] :props nil)))
    (cl-loop for (key value) on changes by #'cddr do (setq save (plist-put save key value)))
    save))

(defun techo-sync-test-decide-head (&rest changes)
  "Return the head: the base at revision 4.
The plist CHANGES change it."
  (let ((head (plist-put (copy-sequence techo-sync-test-decide-base) :revision 4)))
    (cl-loop for (key value) on changes by #'cddr do (setq head (plist-put head key value)))
    head))

(defun techo-sync-test-decide (save head &optional ack)
  "Return Decide's judgement of SAVE against HEAD from the base, with ACK."
  (techo-sync-decide techo-sync-test-decide-base save head ack))

(ert-deftest techo-sync-test-decide-a-head-not-past-the-base-is-a-fault ()
  "A head at or below the revision expected is no answer to decide on: a fault.
A 412 says the server held a revision past it."
  (dolist (revision '(3 2))
    (should (equal (techo-sync-test-decide (techo-sync-test-decide-save :body "mine\n")
                                           (techo-sync-test-decide-head :revision revision
                                                                        :body "theirs\n"))
                   '(:fact fault))))
  (should-not (eq (plist-get (techo-sync-test-decide (techo-sync-test-decide-save)
                                                     (techo-sync-test-decide-head))
                             :fact)
                  'fault)))

(ert-deftest techo-sync-test-decide-a-change-of-life-is-handed-off ()
  "A head of another state or parent is `life-changed', whatever the content."
  (dolist (head (list (techo-sync-test-decide-head :state "archived")
                      (techo-sync-test-decide-head :state "trashed" :body "theirs\n")
                      (techo-sync-test-decide-head
                       :parent "019ae000-0000-7000-8000-0000000000f0")))
    (should (equal (techo-sync-test-decide (techo-sync-test-decide-save :body "mine\n") head)
                   '(:fact life-changed)))))

(ert-deftest techo-sync-test-decide-what-the-server-holds-already-is-kept ()
  "A head holding what was sent, or nothing new, keeps the save: `merge-kept'.
The same change on both sides; a head that changed nothing but its
revision; a save that omits its tags while the head's changed."
  (let ((mine (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n" :title "T2" :tags ["x" "y"])))
    (dolist (head (list (techo-sync-test-decide-head :body "a\nB\nc\nd\ne\n" :title "T2"
                                                     :tags ["y" "x"])
                        (techo-sync-test-decide-head)))
      (should (equal (techo-sync-test-decide mine head) (list :fact 'merge-kept :merged mine)))))
  (let ((omitted (techo-sync-test-decide-save :body "mine\n" :tags :keep)))
    (should (equal (techo-sync-test-decide omitted (techo-sync-test-decide-head :tags ["z"]))
                   (list :fact 'merge-kept :merged omitted)))))

(ert-deftest techo-sync-test-decide-separate-lines-merge ()
  "Separate lines changed on each side merge: `merge-changes', the merged save.
The merged save is the latest save with the merged body, title and
tags; its hunks name each side's change.  A title or tags changed on
one side only are taken from that side: the head's stored tags, or the
save's raw ones."
  (let ((merged (techo-sync-test-decide (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                                        (techo-sync-test-decide-head :body "a\nb\nc\nD\ne\n"
                                                                     :title "Theirs"
                                                                     :tags ["x" "z"]))))
    (should (equal merged
                   (list :fact 'merge-changes
                         :merged (techo-sync-test-decide-save :body "a\nB\nc\nD\ne\n"
                                                              :title "Theirs" :tags ["x" "z"])
                         :hunks '((local 1 2) (remote 3 4))))))
  ;; Only the head changed the body; the save changed the title and its tags.
  (should (equal (techo-sync-test-decide (techo-sync-test-decide-save :title "Mine" :tags ["w"])
                                         (techo-sync-test-decide-head :body "theirs\n"))
                 (list :fact 'merge-changes
                       :merged (techo-sync-test-decide-save :body "theirs\n" :title "Mine"
                                                            :tags ["w"])
                       :hunks nil)))
  ;; Raw tags an acknowledgment names are the stored ones: not a change of the save's.
  (should (equal (plist-get (plist-get (techo-sync-test-decide
                                        (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n"
                                                                     :tags ["X"])
                                        (techo-sync-test-decide-head :tags ["x" "z"])
                                        '(["X"] . ["x"]))
                                       :merged)
                            :tags)
                 ["x" "z"])))

(ert-deftest techo-sync-test-decide-what-both-sides-changed-is-reviewed ()
  "Both sides changing the same lines, the title or the tags: `merge-conflict'.
Its reason names what: `prose', `title' or `tags', in that order.  A
body whose merge is too large to make is reviewed as `prose'."
  (cl-flet ((reason (save head) (let ((d (techo-sync-test-decide save head)))
                                  (list (plist-get d :fact) (plist-get d :reason)))))
    (should (equal (reason (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                           (techo-sync-test-decide-head :body "a\nb2\nc\nd\ne\n"))
                   '(merge-conflict prose)))
    (should (equal (reason (techo-sync-test-decide-save :title "Mine")
                           (techo-sync-test-decide-head :title "Theirs"))
                   '(merge-conflict title)))
    (should (equal (reason (techo-sync-test-decide-save :tags ["x" "m"])
                           (techo-sync-test-decide-head :tags ["x" "t"]))
                   '(merge-conflict tags)))
    (should (equal (reason (techo-sync-test-decide-save :tags ["x" "m"] :title "Mine")
                           (techo-sync-test-decide-head :tags ["t"] :title "Theirs"))
                   '(merge-conflict tags)))
    (should (equal (reason (techo-sync-test-decide-save :body "mine\n" :tags ["m"])
                           (techo-sync-test-decide-head :body "theirs\n" :tags ["t"]))
                   '(merge-conflict prose)))
    (let ((techo-note-merge-cells 3))
      (should (equal (techo-sync-test-decide (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                                             (techo-sync-test-decide-head
                                              :body "a\nb\nc\nD\ne\n"))
                     '(:fact merge-conflict :reason prose :too-large 4))))))

(ert-deftest techo-sync-test-a-resolved-412-review-drops-its-request ()
  "Resolving a review a 412's Decide made drops the request the 412 refused.
At rest in `idle', no request is held: the next dispatch freezes a new
one.  The review's reason is its kind."
  (let* ((record (techo-sync-test-in-review
                  :state 'review :attempt '(:rid "r1" :if-match 2) :outcome '("r1" . never)
                  :review (list :reason 'prose :revision 1 :words "w"
                                :node (techo-sync-test-parsed-node 1) :mark "m1")))
         (resolved (techo-sync-resolved record (techo-sync-test-text nil "* mine\n"))))
    (should (eq (plist-get (techo-sync-review-of record) :kind) 'prose))
    (should (equal (list (plist-get resolved :state) (plist-get resolved :attempt)
                         (plist-get resolved :review))
                   '(idle nil nil)))))

(defun techo-sync-test-checking-412 (&rest changes)
  "Return an upload record in `checking' after its PUT's 412, its head unread.
Its base is `techo-sync-test-decide-base'; its request sent the base's
text with \"sent\" as body, and its save has \"mine\".  The plist
CHANGES change it."
  (let ((record (list :id "a" :file "/n/n.org" :machine 'upload :state 'checking
                      :base techo-sync-test-decide-base :base-mark techo-sync-test-m0
                      :save (techo-sync-test-decide-save :body "mine\n")
                      :attempt (list :value (techo-sync-test-decide-save :body "sent\n")
                                     :rid "r1" :if-match 3 :mark techo-sync-test-m0
                                     :was techo-sync-test-decide-base)
                      :outcome '("r1" . never) :sends 2 :live 7)))
    (cl-loop for (key value) on changes by #'cddr
             do (setq record (plist-put record key value)))
    record))

(defun techo-sync-test-head-context (head)
  "Return the context of HEAD's read, answered live, the mark synced to m0."
  (list :answer (techo-sync-test-answer 200 head) :token 7 :kind 'get
        :sync (list :synced techo-sync-test-m0 :left nil)))

(ert-deftest techo-sync-test-decide-keeps-a-refusal-that-stands ()
  "Decide keeping the save keeps a refusal the save still holds: `refused'.
The refused request, which did not land, is still the save, and not
the head: it stands, and the Note rests in `refused' on the head, the
refusal as it was.  A save that is not the refused request frees it."
  (let* ((refused (list :value (techo-sync-test-decide-save :body "mine\n") :rid "r0"))
         (head (techo-sync-test-node "a" 4 '((body . "a\nb\nc\nd\ne\n") (title . "t")
                                             (tags . ["x"]))))
         (record (techo-sync-test-checking-412 :refused refused))
         (context (techo-sync-test-head-context head)))
    (should (equal (seq-filter (lambda (f) (memq f '(merge-kept refusal-stands)))
                               (techo-sync-facts record 'head context))
                   '(merge-kept refusal-stands)))
    (let ((taken (plist-get (techo-sync--take record 'head context) :record)))
      (should (equal (list (plist-get taken :state) (plist-get taken :refused)
                           (plist-get (plist-get taken :base) :revision))
                     (list 'refused refused 4))))
    (should-not (memq 'refusal-stands
                      (techo-sync-facts (techo-sync-test-checking-412
                                         :refused (plist-put (copy-sequence refused) :value
                                                             (techo-sync-test-decide-save
                                                              :body "other\n")))
                                        'head context)))))

(ert-deftest techo-sync-test-a-held-head-is-for-a-person ()
  "A held request's head, its request settled some other way, is not merged.
After a restore a hold that reaches Decide is for a person (the owner's
decision 3): `merge-conflict', whatever the merge would be.  In
`checking' no row takes it (the models merge there, from a given-up
write of ours read back, which this slice never reads), so the Note
stops, and nothing changes."
  (let* ((head (techo-sync-test-node "a" 4 '((body . "theirs\n") (title . "t") (tags . ["x"]))))
         (record (techo-sync-test-checking-412 :held t :outcome '("g" . 4)))
         (facts (techo-sync-facts record 'head (techo-sync-test-head-context head))))
    (should (memq 'merge-conflict facts))
    (should-not (seq-intersection facts '(merge-kept merge-changes life-changed undecided)))
    (should (techo-sync-test-said "no row for state `checking' and event `head'"
                                  (plist-get (techo-sync--take
                                              record 'head (techo-sync-test-head-context head))
                                             :stop)))))

(defun techo-sync-test-parsed-node (revision &optional body)
  "Return the Note's node at REVISION, with BODY, parsed as the shell does."
  (techo-sync--node (techo-sync--json (techo-sync-test-answer
                                       200 (techo-sync-test-node techo-sync-test-id revision
                                                                 (and body `((body . ,body))))))))

(defun techo-sync-test-in-review (&rest changes)
  "Return n.org's record in review: its read showed the backup's revision 1.
It rests on revision 2, \"* one\", read under m0, refused with a
request given up, its last save and its agreement \"* one\"; to settle
again since, and behind.  The review's node is revision 1, \"* apples\",
read under m1.  CHANGES, a plist, change it."
  (let* ((one (techo-sync-test-text nil "* one\n"))
         (value (plist-get (techo-note-project one) :value))
         (record (list :id techo-sync-test-id :file "/n/n.org" :machine 'upload
                       :state 'refused :base (techo-sync-test-parsed-node 2 "* one\n")
                       :base-mark "m0" :save value :agreed value
                       :agreed-hash (techo-sync-test-hash one) :hash (techo-sync-test-hash one)
                       :sends 0 :generation 2 :tag-ack '(["a"] . ["a"])
                       :given-up '((:rid "g" :if-match 2 :landed nil)) :kept '((:rid "g"))
                       :refused (list :value value :rid "g") :refusal-code "invalid"
                       :head (techo-sync-test-parsed-node 1) :result 'refused
                       :review (list :revision 1 :words "w"
                                     :node (techo-sync-test-parsed-node 1) :mark "m1")
                       :settle t :behind '(:revision 3 :why "the Note is in review: w"))))
    (cl-loop for (key value) on changes by #'cddr
             do (setq record (plist-put record key value)))
    record))

(ert-deftest techo-sync-test-resolved-rests-on-the-reviews-version ()
  "Keeping the file rests the Note on the review's node, the file's text to send.
Its base is the node, under the mark the review's read showed; its
agreement what that node means for the file; its save and hash the
file's.  The review goes, and with it the Note's given-up requests,
refusal, head, result and wait: at rest in `idle'.  It stays to settle:
a later start again put the review's node in doubt.  A revision the
feed left waiting past that node still waits, in words that no longer
say the Note is in review; one the node holds waits no more.  Its tag
acknowledgment, count and generation stay; the record given is not
changed.  A file with other text has a local edit: one holding the
old base's text too, for the base moved.  One holding the node's text
has none."
  (should-not (plist-get (techo-sync-resolved (techo-sync-test-in-review
                                               :behind '(:revision 1 :why "the Note is in review"))
                                              (techo-sync-test-text nil "* mine\n"))
                         :behind))
  (let* ((record (techo-sync-test-in-review :waiting '(:event dispatch :facts nil :why "w")))
         (before (copy-tree record))
         (node (techo-sync-test-parsed-node 1)))
    (dolist (case `((,(techo-sync-test-text nil "* mine\n") t)
                    (,(techo-sync-test-text nil "* one\n") t)
                    (,(techo-sync-test-text nil "* apples\n" "[]") nil)))
      (let* ((text (car case)) (resolved (techo-sync-resolved record text))
             (injected (plist-get (techo-note-inject text (techo-sync--node-value node)) :text)))
        (should (equal record before))
        (should (equal (list (plist-get resolved :state) (plist-get resolved :base)
                             (plist-get resolved :base-mark)
                             (plist-get resolved :agreed)
                             (plist-get resolved :agreed-hash)
                             (plist-get resolved :save) (plist-get resolved :hash))
                       (list 'idle node "m1"
                             (plist-get (techo-note-project injected) :value)
                             (techo-sync-test-hash injected)
                             (plist-get (techo-note-project text) :value)
                             (techo-sync-test-hash text))))
        (should (equal (plist-get (plist-get resolved :agreed) :body) "* apples\n"))
        (should (equal (mapcar (lambda (key) (plist-get resolved key))
                               '(:review :given-up :kept :refused :refusal-code :head :result
                                         :waiting))
                       (make-list 8 nil)))
        (should (equal (list (plist-get resolved :settle) (plist-get resolved :behind))
                       '(t (:revision 3 :why "its review was resolved, and the next poll \
reads it"))))
        (should (equal (mapcar (lambda (key) (plist-get resolved key))
                               '(:id :file :machine :tag-ack :sends :generation))
                       (mapcar (lambda (key) (plist-get record key))
                               '(:id :file :machine :tag-ack :sends :generation))))
        (should (equal (list (car case) (techo-sync-pending-p resolved))
                       (list (car case) (cadr case))))))))

(ert-deftest techo-sync-test-what-a-resolve-refuses ()
  "A resolve is refused, saying why: the first cause of the Note's own.
Not in review, or a review an earlier build kept with no node; stopped,
or its ID in two files; a request out or owed; keeping the file, a
buffer's unsaved edits; a file that cannot be read, is not valid text,
or is no Note the slice syncs; keeping the file, a file past a limit
of the server's, which would never be sent (M3a1); taking the
server's version, one not Org, which no Org file holds (M3a1); a
server version the file cannot hold.  Taking the server's version, a
buffer's unsaved edits are not the command's to refuse: they hold its
write.  A TECHO_AT, or a review's version not Org, is no refusal to
keep the file (M3a1): keeping sends it, as text/org."
  (let* ((record (techo-sync-test-in-review))
         (read (list :text (techo-sync-test-text nil "* mine\n") :hash "h"))
         (other (list :text (string-replace techo-sync-test-id
                                            "019ae000-0000-7000-8000-000000000002"
                                            (techo-sync-test-text nil "* mine\n"))
                      :hash "h"))
         (at (list :text (string-replace ":END:" ":TECHO_AT: 2026-12-01\n:END:"
                                         (techo-sync-test-text nil "* mine\n"))
                   :hash "h"))
         (markdown (techo-sync-test-in-review
                    :review (list :revision 1 :words "w" :mark "m1"
                                  :node (plist-put (techo-sync-test-parsed-node 1)
                                                   :content-type "text/markdown")))))
    (should-not (techo-sync-resolve-problem record read))
    (should-not (techo-sync-resolve-problem record read t t))
    (should-not (techo-sync-resolve-problem record at t))
    (should-not (techo-sync-resolve-problem record at))
    (should-not (techo-sync-resolve-problem markdown read))
    (should (equal (techo-sync-resolve-problem markdown read t)
                   "the server's version of n.org is text/markdown, not Org, which Techo does not \
write into an Org file: keep the file instead, with M-x techo-sync-resolve, which sends it as \
text/org"))
    (should (equal (techo-sync-resolve-problem
                    record (list :text (techo-sync-test-text (make-string 1001 ?x) "* mine\n")
                                 :hash "h"))
                   "n.org cannot be resolved keeping the file: its title is 1001 characters, more \
than the server's 1000; bring it within that limit and save, then resolve"))
    (should-not (techo-sync-resolve-problem
                 record (list :text (techo-sync-test-text (make-string 1001 ?x) "* mine\n")
                              :hash "h")
                 t))
    (dolist (case `((,(techo-sync-test-in-review :review nil) ,read t nil
                     "\\`n\\.org is not in review: there is nothing to resolve\\'")
                    (,(techo-sync-test-in-review :review '(:revision 1 :words "w")) ,read nil nil
                     "\\`n\\.org's review was kept by an earlier build")
                    (,(techo-sync-test-in-review :stopped "s") ,read t nil
                     "\\`n\\.org cannot be resolved now: the Note is stopped\\'")
                    (,(techo-sync-test-in-review :conflict "/n/m.org") ,read nil nil
                     "\\`n\\.org cannot be resolved now: the Note's ID is in two files\\'")
                    (,(techo-sync-test-in-review :in-flight 3) ,read t nil
                     "\\`n\\.org has a request out")
                    (,(techo-sync-test-in-review :owed 'put) ,read nil nil
                     "\\`n\\.org has a request out")
                    (,record ,read nil t "\\`n\\.org has unsaved edits in a buffer: save first")
                    (,record nil t nil "\\`n\\.org cannot be read")
                    (,record (:refused file-encoding :detail crlf) t nil
                     "\\`n\\.org is not valid text (file-encoding crlf)")
                    (,record (:text "* no drawer\n" :hash "h") nil nil
                     "\\`n\\.org is not a Note this slice can sync (not-managed)")
                    (,record ,other t nil "\\`the server's version cannot be written into \
n\\.org (identity-mismatch")))
      (let ((problem (apply #'techo-sync-resolve-problem (seq-take case 4))))
        (should (equal (list (nth 4 case) (and (techo-sync-test-said (nth 4 case) problem) t))
                       (list (nth 4 case) t)))))))

(defconst techo-sync-test-shell-events
  '((create capture save dispatch restart resume restore-learned created replayed
            precondition-failed refused too-large fault unauthorized not-found
            head found not-so-far request-id-reused restored)
    (upload save save-title save-tags dispatch recover resume restore-learned
            applied replayed precondition-failed refused too-large
            request-id-reused fault unauthorized not-found head found not-so-far
            restored apply))
  "Every event the shell feeds each machine.
An upload's `apply' since M2b3: a merge written into its file.")

(ert-deftest techo-sync-test-every-reachable-row-is-handled ()
  "Every row the shell can take is one it can work out.
In a state it carries on from, or reads in for the restore mark, for
an event it feeds, for `restore-learned' in any state (every Note
takes it) and for `resume' in `stalled', a row reads only facts the
shell computes and writes only effects it handles."
  (dolist (machine (list techo-machine-create techo-machine-upload))
    (let* ((name (plist-get machine :name))
           (states (append (alist-get name techo-sync--continues)
                           (alist-get name techo-sync--mark-reads)))
           (events (alist-get name techo-sync-test-shell-events))
           (facts (alist-get name techo-sync-computed-facts))
           (taken 0))
      (dolist (row (plist-get machine :rows))
        (when (and (memq (nth 1 row) events)
                   (or (memq (nth 0 row) states) (eq (nth 1 row) 'restore-learned)
                       (equal (list (nth 0 row) (nth 1 row)) '(stalled resume))))
          (cl-incf taken)
          (dolist (literal (nth 2 row))
            (let ((fact (if (consp literal) (cadr literal) literal)))
              (should (equal (list name (nth 0 row) (nth 1 row) fact)
                             (list name (nth 0 row) (nth 1 row)
                                   (car (memq fact facts)))))))
          (dolist (effect (nth 4 row))
            (should (equal (list name (nth 0 row) (nth 1 row) effect)
                           (list name (nth 0 row) (nth 1 row)
                                 (car (memq effect
                                            techo-sync-handled-effects))))))))
      (should (> taken 100)))))

;;;; The shell, through the fake wire

(ert-deftest techo-sync-test-a-save-creates ()
  "The first save of a client synced to a mark creates the Note at once.
The create carries `If-None-Match: *', its own request ID and the mark
synced to."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"errands\"]"))
    (let* ((create (techo-sync-test-request))
           (rid (techo-sync-test-header create "Techo-Request-Id")))
      (should (equal (plist-get create :url)
                     (concat "http://techo.test/v1/nodes/" techo-sync-test-id)))
      (should (equal (techo-sync-test-header create "If-None-Match") "*"))
      (should (equal (techo-sync-test-header create "Techo-Mark") techo-sync-test-m0))
      (should (equal (techo-sync-test-header create "Authorization") "Bearer techo_k"))
      (should (equal rid (plist-get (techo-sync-test-record) :rid)))
      (should (equal (techo-sync-test-body create)
                     '((kind . "note") (title . "Shopping") (body . "* apples\n")
                       (content_type . "text/org") (props) (tags . ["errands"]))))
      (techo-sync-test-reply (techo-sync-test-echoed
                              201 (techo-sync-test-node techo-sync-test-id 1
                                                        '((tags . ["errands"])))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :machine) (plist-get record :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :ids))
                       (list 'upload 'idle 1 (list rid))))
        (should (equal (plist-get (car techo-sync-requests) :echo) t))
        (should (equal (techo-store-fields techo-sync--store) '(:cursor "c0" :seq 0)))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-later-save-replaces ()
  "A changed body goes with `If-Match' the base's revision and a new request ID."
  (techo-sync-test-session
    (let* ((create (techo-sync-test-created))
           (rid (techo-sync-test-header create "Techo-Request-Id")))
      (techo-sync-test-save (techo-sync-test-text "Errands" "* pears\n"))
      (let ((put (techo-sync-test-request)))
        (should (equal (plist-get put :method) "PUT"))
        (should (equal (techo-sync-test-header put "If-Match") "\"1\""))
        (should-not (equal (techo-sync-test-header put "Techo-Request-Id") rid))
        (should (equal (techo-sync-test-body put)
                       '((title . "Errands") (body . "* pears\n")
                         (content_type . "text/org")))))
      (techo-sync-test-reply (techo-sync-test-echoed
                              200 (techo-sync-test-node
                                   techo-sync-test-id 2
                                   '((title . "Errands") (body . "* pears\n")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :attempt) (plist-get record :sends)
                             (plist-get record :in-flight))
                       '(idle 2 nil 0 nil)))
        (should-not (techo-sync-pending-p record))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-412-reads-the-head ()
  "A final 412 takes the step to checking and reads the head; nothing stops.
The request is known never to land.  A save while the read is out is
kept, and sends nothing."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           (plist-get record :outcome) (techo-sync-test-urls)
                           (plist-get (techo-sync-test-request) :method))
                     (list 'checking nil (cons (plist-get (plist-get record :attempt) :rid) 'never)
                           (list (techo-sync-test-node-url)) "GET"))))
    (techo-sync-test-save (techo-sync-test-text nil "* more\n"))
    (should (= 1 (length techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-refusal-waits-for-a-save-that-differs ()
  "A 400 rests the Note in refused, its ID given up.
Only a differing save sends again."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text "bad"))
    (let ((refused (techo-sync-test-reply (techo-sync-test-echoed
                                           400 '((code . "invalid_request"))))))
      (should (equal (plist-get (techo-sync-test-record) :state) 'refused))
      (should (equal (mapcar (lambda (g) (plist-get g :rid))
                             (plist-get (techo-sync-test-record) :given-up))
                     (list (techo-sync-test-header refused "Techo-Request-Id"))))
      (should (techo-sync-test-said "refused the save: 400 invalid_request"
                                    (nth 2 (car techo-sync-log))))
      (techo-sync-test-save (techo-sync-test-text "bad"))
      (should-not techo-sync-test-wire)
      (techo-sync-test-save (techo-sync-test-text "good"))
      (let ((again (techo-sync-test-request)))
        (should-not (equal (techo-sync-test-header again "Techo-Request-Id")
                           (techo-sync-test-header refused "Techo-Request-Id")))
        (techo-sync-test-reply (techo-sync-test-echoed
                                200 (techo-sync-test-node techo-sync-test-id 2
                                                          '((title . "good")))))
        (should-not (plist-get (techo-sync-test-record) :given-up))
        (should (eq (plist-get (techo-sync-test-record) :state) 'idle))))))

(ert-deftest techo-sync-test-a-given-up-requests-record-goes-with-its-id ()
  "A given-up request is kept, as sent, only while its ID is given up.
Three refused saves keep three; the save that applies drops their IDs,
and their records with them (the models' `Client'), so the record does
not grow.  A lookup that settles one ID drops that record alone."
  (techo-sync-test-session
    (techo-sync-test-created)
    (dolist (n '(1 2 3))
      (techo-sync-test-save (techo-sync-test-text nil (format "* huge %d\n" n)))
      (techo-sync-test-reply (techo-sync-test-echoed 413 '((code . "payload_too_large"))))
      (should (equal (mapcar (lambda (k) (plist-get k :rid))
                             (plist-get (techo-sync-test-record) :kept))
                     (mapcar (lambda (g) (plist-get g :rid))
                             (plist-get (techo-sync-test-record) :given-up))))
      (should (= (length (plist-get (techo-sync-test-record) :kept)) n)))
    (techo-sync-test-save (techo-sync-test-text nil "* small\n"))
    (techo-sync-test-reply (techo-sync-test-echoed
                            200 (techo-sync-test-node techo-sync-test-id 2
                                                      '((body . "* small\n")))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'idle))
    (should-not (plist-get (techo-sync-test-record) :given-up))
    (should-not (plist-get (techo-sync-test-record) :kept)))
  (should (equal (plist-get (car (techo-sync-apply-effects
                                  (list :machine 'upload
                                        :given-up '((:rid "g1" :landed nil)
                                                    (:rid "g2" :landed nil))
                                        :kept '((:rid "g1") (:rid "g2")))
                                  '(write-given-up)
                                  (list :event 'not-so-far :facts '(live) :rid-sent "g1")))
                            :kept)
                 '((:rid "g2")))))

(ert-deftest techo-sync-test-no-transition-stops-and-changes-nothing ()
  "A 409 request_id_reused to a create has no row, and stops the Note.
The stop names state and event; the record is otherwise as it was."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (let ((before (techo-sync-test-record)))
      (techo-sync-test-reply (techo-sync-test-echoed 409 '((code . "request_id_reused"))))
      (let ((after (techo-sync-test-record)))
        (should (techo-sync-test-said
                 "no row for state `creating' and event `request-id-reused'"
                 (plist-get after :stopped)))
        (should (equal (thread-first (copy-sequence after)
                                     (plist-put :stopped nil) (plist-put :in-flight nil))
                       (thread-first before
                                     (plist-put :stopped nil) (plist-put :in-flight nil))))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-step-it-cannot-finish-changes-nothing ()
  "A row whose values the slice cannot work out stops the Note.
Its record is as it was."
  (techo-sync-test-session
    (let ((record (list :id techo-sync-test-id :file (expand-file-name "n.org")
                        :machine 'upload :state 'waiting
                        :live 5 :in-flight 5 :sends 1
                        :save '(:body "b\n" :title "t" :tags :keep)
                        :base '(:revision 1 :body "a\n" :title "t" :tags [])
                        :base-mark techo-sync-test-m0
                        :attempt '(:value (:body "b\n" :title "t" :tags :keep)
                                          :rid "r2" :if-match 1)
                        :given-up '((:rid "r1" :if-match 1 :landed 2)))))
      (techo-store-put-record techo-sync--store techo-sync-test-id record)
      (techo-sync--step techo-sync-test-id 'refused
                        (list :answer (techo-sync-test-answer
                                       400 '((code . "invalid_request")) "r2")
                              :token 5 :rid-sent "r2"))
      (let ((after (techo-sync-test-record)))
        (should (techo-sync-test-said "this slice cannot compute"
                                      (plist-get after :stopped)))
        (should (equal (plist-put (copy-sequence after) :stopped nil)
                       (plist-put record :stopped nil)))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-fact-no-model-computes-for-the-event-stops ()
  "A fact the shell computes for an event that no model computes for it stops.
The tables name, for each event, exactly the facts the models compute
for it; one outside them is a slip of the shell, and no row could
judge it.  Nothing is changed."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((before (techo-sync-test-record))
          (real (symbol-function 'techo-sync-facts)))
      (cl-letf (((symbol-function 'techo-sync-facts)
                 (lambda (record event &optional context)
                   (if (eq event 'save)
                       (cons 'pending (funcall real record event context))
                     (funcall real record event context)))))
        (techo-sync-test-save (techo-sync-test-text nil "* changed\n")))
      (let ((after (techo-sync-test-record)))
        (should (techo-sync-test-said
                 "no model has met `save' with `pending'.*nothing was changed"
                 (plist-get after :stopped)))
        (should (equal (plist-get after :save) (plist-get before :save)))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-save-is-taken-whole-or-not-at-all ()
  "A save is taken whole or not at all.
In a table with no row for its second event, neither is taken; the
record and the server are as they were."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((techo-machine-upload
           (plist-put (copy-sequence techo-machine-upload) :rows
                      (seq-remove (lambda (row) (and (eq (nth 0 row) 'idle)
                                                     (eq (nth 1 row) 'save-title)))
                                  (plist-get techo-machine-upload :rows))))
          (before (techo-sync-test-record))
          (server (copy-sequence (techo-store-fields techo-sync--store))))
      (techo-sync-test-save (techo-sync-test-text "New" "* changed\n"))
      (let ((after (techo-sync-test-record)))
        (should (techo-sync-test-said "no row for state `idle' and event `save-title'"
                                      (plist-get after :stopped)))
        (should (equal (plist-get after :save) (plist-get before :save)))
        (should (equal (plist-get after :generation) (plist-get before :generation)))
        (should (equal (techo-store-fields techo-sync--store) server))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-an-unknown-answer-stops ()
  "An answer no event names stops the Note with its status.
A 415 that carries the request ID back: Techo's, and no row's."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 415 '((code . "unsupported_media_type"))))
    (should (techo-sync-test-said "no event for: 415"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-a-create-answer-not-techos-is-a-fault ()
  "An answer to a create that does not carry its request ID back is a fault.
It is not Techo's word (a proxy's, say): a refusal, a 201, a 412 or a
409 without the echo, or with another ID's, settles nothing.  The same
create goes again, with the same ID, within its budget, as after a 500;
then the Note stalls, saying that its answers came without the echo.
Nothing is given up or refused, and no node is taken as made.  Resumed,
its creates are lost: the stall then says no answer came."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
          (answers (list (techo-sync-test-answer 400 '((code . "invalid_request")))
                         (techo-sync-test-answer 201 (techo-sync-test-node
                                                      techo-sync-test-id 1))
                         (techo-sync-test-answer 412 '((code . "precondition_failed")) "r9")
                         (techo-sync-test-answer 409 '((code . "request_id_reused")))))
          (sent nil))
      (dolist (answer answers)
        (let ((create (techo-sync-test-request)))
          (push (techo-sync-test-header create "Techo-Request-Id") sent)
          (techo-sync-test-reply answer)
          (techo-sync-push)))
      (let ((record (techo-sync-test-record)))
        (should (equal (list sent (plist-get record :machine) (plist-get record :state)
                             (plist-get record :stage) (plist-get record :sends)
                             (plist-get record :may-have-landed) (plist-get record :refused)
                             (plist-get record :given-up) (plist-get record :stopped)
                             techo-sync-test-wire)
                       (list (make-list 4 rid) 'create 'stalled 'creating 4 t nil nil
                             "4 answers came without the request-ID echo (a proxy's?), and \
none was taken; resume to try again"
                             nil))))
      (techo-sync-resume "n.org")
      (dotimes (_ techo-sync-attempt-budget)
        (when techo-sync-test-wire
          (techo-sync-test-reply '(:error timeout))
          (techo-sync-push)))
      (should (equal (plist-get (techo-sync-test-record) :stopped)
                     "the create got no answer after 4 requests; resume to try again")))))

(ert-deftest techo-sync-test-a-413-without-the-echo-stops-the-note ()
  "A 413 that does not carry the request ID back stops the Note, once.
A request past the server's size limit is answered with no echo (the
guide, \"The echo\"), as a proxy's limit would be: it is not taken as
Techo's refusal, nor sent again as if it might have landed.  The Note
stops, saying so; nothing is given up and nothing is in doubt.  A
create's and a PUT's alike."
  (dolist (put '(nil t))
    (techo-sync-test-session
      (when put (techo-sync-test-created))
      (techo-sync-test-save (techo-sync-test-text nil (and put "* huge\n")))
      (let ((sends (plist-get (techo-sync-test-record) :sends)))
        (techo-sync-test-reply (techo-sync-test-answer 413 '((code . "payload_too_large"))))
        (techo-sync-push)
        (let ((record (techo-sync-test-record)))
          (should (equal (list put (plist-get record :sends) (plist-get record :may-have-landed)
                               (plist-get record :given-up) (plist-get record :refused)
                               techo-sync-test-wire)
                         (list put sends nil nil nil nil)))
          (should (techo-sync-test-said
                   "\\`the server, or a proxy before it, refused the request as too large"
                   (plist-get record :stopped))))))))

(ert-deftest techo-sync-test-a-put-answer-not-techos-is-a-fault ()
  "An answer to a PUT that does not carry its request ID back is a fault.
A 200 or a 404 without the echo settles nothing: the same PUT goes
again, with the same ID, and its echoed 200 is taken."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* pears\n"))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
          (node (techo-sync-test-node techo-sync-test-id 2 '((body . "* pears\n")))))
      (techo-sync-test-reply (techo-sync-test-answer 200 node))
      (techo-sync-push)
      (should (equal (list (plist-get (techo-sync-test-record) :state)
                           (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                     '(waiting 1)))
      (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id") rid))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
      (techo-sync-push)
      (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id") rid))
      (techo-sync-test-reply (techo-sync-test-echoed 200 node))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :stopped) techo-sync-test-wire)
                       '(idle 2 nil nil)))))))

(ert-deftest techo-sync-test-a-refused-transport-stops-without-the-key ()
  "A request the transport refuses stops the Note with the transport's reason;
no log or message holds the key."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply '(:error refused :detail "a header is not ASCII"))
    (should (techo-sync-test-said "a header is not ASCII"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (should-not (string-search "techo_k" (format "%S %S %S" techo-sync-log
                                                 techo-sync-requests
                                                 (techo-sync-test-record))))))

(ert-deftest techo-sync-test-no-answer-sends-the-same-create-again ()
  "A create with no answer may have landed: the same request goes again.
It keeps its ID."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (let ((first (techo-sync-test-reply '(:error timeout))))
      (should (plist-get (techo-sync-test-record) :may-have-landed))
      (let ((second (techo-sync-test-request)))
        (should (equal (techo-sync-test-header second "Techo-Request-Id")
                       (techo-sync-test-header first "Techo-Request-Id")))
        (should (equal (plist-get second :body) (plist-get first :body)))
        (should (= (plist-get (techo-sync-test-record) :sends) 2))))))

(defun techo-sync-test-lose-all ()
  "Lose each request on the wire with a timeout, one by one; return them.
Twice the attempt budget at most, so a Note that never stalls ends too."
  (let ((lost nil))
    (dotimes (_ (* 2 techo-sync-attempt-budget))
      (when techo-sync-test-wire
        (push (techo-sync-test-reply '(:error timeout)) lost)))
    (nreverse lost)))

(defun techo-sync-test-stall (requests)
  "Return the Note's stall after REQUESTS, the requests it lost.
Their count, methods and request IDs; its state, stage, request count
and stop; the wire; whether the shell is busy."
  (let ((record (techo-sync-test-record)))
    (list (length requests)
          (seq-uniq (mapcar (lambda (r) (plist-get r :method)) requests))
          (length (seq-uniq (mapcar (lambda (r) (techo-sync-test-header r "Techo-Request-Id"))
                                    requests)))
          (plist-get record :state) (plist-get record :stage) (plist-get record :sends)
          (plist-get record :stopped) techo-sync-test-wire (techo-sync-busy-p))))

(ert-deftest techo-sync-test-a-create-with-no-answer-stalls-at-the-budget ()
  "A create with no answer goes again until its budget is spent, then stalls.
The budget, 4, counts every request of the frozen create (the models'
`issue').  The Note stalls, saying how many requests went, and sends
nothing more.  A resume sends the same create again from a new count:
four more, then it stalls again.  A lost answer is a timeout or a
request the transport could not send."
  (let ((stalled '("the create got no answer after 4 requests; resume to try again"
                   nil nil)))
    (dolist (lost '((:error timeout) (:error not-sent :detail "Connection refused")))
      (techo-sync-test-session
        (cl-flet ((lose-all ()
                    (let ((sent nil))
                      (dotimes (_ (* 2 techo-sync-attempt-budget))
                        (when techo-sync-test-wire
                          (push (techo-sync-test-reply lost) sent)))
                      (nreverse sent))))
          (techo-sync-test-save (techo-sync-test-text))
          (let ((creates (lose-all)))
            (should (equal (techo-sync-test-stall creates)
                           (append '(4 ("PUT") 1 stalled creating 4) stalled)))
            (should (techo-sync-test-said "n.org: the create got no answer after 4 requests"
                                          (techo-sync-test-logged "no answer")))
            (techo-sync-resume "n.org")
            (let ((again (techo-sync-test-request)))
              (should (equal (list (plist-get again :method)
                                   (techo-sync-test-header again "Techo-Request-Id")
                                   (plist-get (techo-sync-test-record) :sends))
                             (list "PUT" (techo-sync-test-header (car creates)
                                                                 "Techo-Request-Id")
                                   1))))
            (should (equal (techo-sync-test-stall (lose-all))
                           (append '(4 ("PUT") 1 stalled creating 4) stalled)))))))))

(ert-deftest techo-sync-test-a-resume-gives-a-waiting-create-a-new-budget ()
  "A resume sends a create that waits or stopped with its budget spent.
The Note waits or stops, having spent its budget.  The person's resume
starts a new budget, as it does for a stalled Note, so the create goes;
without that every dispatch after met the spent budget and waited
again, for good.  Two cases M1d2's review met with no row, each with a
spec's table: the create refused 503 four times, with no row for the
last 503: it stops.  And four creates lost, with no row to stall the
dispatch after: it waits."
  (cl-flet ((resumed ()
              (let ((record (techo-sync-test-record)))
                (should (equal (list (plist-get record :state) (plist-get record :sends)
                                     (and (or (plist-get record :waiting)
                                              (plist-get record :stopped))
                                          t)
                                     (techo-sync-test-urls))
                               '(creating 4 t nil))))
              (techo-sync-resume "n.org")
              (should (equal (list (plist-get (techo-sync-test-request) :method)
                                   (plist-get (techo-sync-test-record) :sends)
                                   (plist-get (techo-sync-test-record) :waiting)
                                   (plist-get (techo-sync-test-record) :stopped))
                             '("PUT" 1 nil nil)))))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text))
      (dotimes (_ 3)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (let ((techo-machine-create
             (techo-sync-test-table-without techo-machine-create 'creating 'fault)))
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
        (should (plist-get (techo-sync-test-record) :stopped))
        (resumed)))
    (techo-sync-test-session
      (let ((techo-machine-create
             (techo-sync-test-table-without techo-machine-create 'creating 'dispatch
                                            'budget-spent)))
        (techo-sync-test-save (techo-sync-test-text))
        (dotimes (_ 4) (techo-sync-test-reply '(:error timeout)))
        (should (plist-get (techo-sync-test-record) :waiting))
        (resumed)))))

;; M1d3b2: four combinations M1d2's review met where no row took the
;; client's own event, each a named run of the create model since.  The
;; shell does there what the model does.

(ert-deftest techo-sync-test-a-create-refused-at-its-budget-stalls ()
  "A create refused 503 four times stalls, then is resumed.
A 503 is not applied: the create stays to be sent again, nothing in
doubt, as the create model does.  Its budget is spent, so the dispatch
after stalls.  A resume sends the same create."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (dotimes (_ 3)
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (let ((create (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
          (record (techo-sync-test-record)))
      (should (equal (list (plist-get create :method) (plist-get record :state)
                           (plist-get record :stage) (plist-get record :sends)
                           (plist-get record :may-have-landed)
                           (plist-get record :waiting) (plist-get record :stopped)
                           (techo-sync-test-urls))
                     '("PUT" stalled creating 4 nil nil
                       "its budget of 4 requests is spent; resume to try again" nil)))
      (techo-sync-resume "n.org")
      (let ((again (techo-sync-test-request)))
        (should (equal (list (plist-get again :method)
                             (techo-sync-test-header again "Techo-Request-Id")
                             (plist-get (techo-sync-test-record) :sends))
                       (list "PUT" (techo-sync-test-header create "Techo-Request-Id") 1)))))))

(ert-deftest techo-sync-test-a-create-resent-waits-longer-each-time ()
  "Each resend of a create with no answer waits twice as long, a minute at most.
Nothing goes before the wait is over.  The wait counts the requests of
the create's budget: 10, 20 and 40 seconds before the second, third
and fourth create, then a minute before the Note stalls."
  (should (equal (let ((techo-sync-backoff 1.0))
                   (mapcar #'techo-sync--backoff-delay '(1 2 3 4 7 8 9)))
                 '(1.0 2.0 4.0 8.0 60 60 60)))
  (cl-flet ((waits (creates)
              ;; Lose CREATES creates; return the wait set after each.  Each
              ;; wait holds the create back; then it is over, and a push
              ;; sends what is due.
              (let ((waits nil))
                (dotimes (_ creates)
                  (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
                  (techo-sync-test-reply '(:error timeout))
                  (techo-sync-push)
                  (should-not techo-sync-test-wire)
                  (push (round (- (plist-get (techo-sync-test-record) :retry-at) (float-time)))
                        waits)
                  (techo-store-put-record techo-sync--store techo-sync-test-id
                                          (plist-put (techo-sync-test-record) :retry-at
                                                     (float-time)))
                  (techo-sync-push))
                (nreverse waits))))
    (unwind-protect
        (techo-sync-test-session
          (let ((techo-sync-backoff 10))
            (techo-sync-test-save (techo-sync-test-text))
            (should (equal (waits 4) '(10 20 40 60)))
            (should (equal (list (plist-get (techo-sync-test-record) :state)
                                 techo-sync-test-wire)
                           '(stalled nil)))))
      ;; No backoff's timer outlives the spec.
      (cancel-function-timers #'techo-sync--pump-timer))))

(defconst techo-sync-test-other-id "019ae000-0000-7000-8000-000000000002"
  "A second Note's ID, after `techo-sync-test-id' in the store's order.")

(defun techo-sync-test-other-text ()
  "Return the second Note's file text: the Note's, under the other ID."
  (string-replace techo-sync-test-id techo-sync-test-other-id (techo-sync-test-text)))

(ert-deftest techo-sync-test-two-new-notes-are-created ()
  "Two new Notes: each is created, one node each.
Every answer shows the mark synced to.  The first saved goes first.  A
client that holds no mark has a sync due: both Notes wait for its one
read, then each create goes, in the store's order, carrying the mark
that read showed."
  (dolist (fresh '(nil t))
    (techo-sync-test-session
      (when fresh
        (techo-store-put-sync techo-sync--store (copy-sequence techo-store-fresh-sync)))
      (cl-flet ((marked (answer) (techo-sync-test-marked techo-sync-test-m0 answer)))
        (techo-sync-test-save (techo-sync-test-other-text) "o.org")
        (techo-sync-test-save (techo-sync-test-text) "n.org")
        (when fresh
          (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
          (techo-sync-test-read-mark techo-sync-test-m0))
        (dolist (id (if fresh (list techo-sync-test-id techo-sync-test-other-id)
                      (list techo-sync-test-other-id techo-sync-test-id)))
          (let ((record (techo-sync-record id)) (create (techo-sync-test-request)))
            (should (equal (list (plist-get create :method) (plist-get create :url)
                                 (techo-sync-test-header create "If-None-Match")
                                 (techo-sync-test-header create "Techo-Mark")
                                 (plist-get record :state) (plist-get record :stopped))
                           (list "PUT" (concat "http://techo.test/v1/nodes/" id) "*"
                                 techo-sync-test-m0 'creating nil)))
            (techo-sync-test-reply (marked (techo-sync-test-echoed
                                            201 (techo-sync-test-node id 1))))))
        (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
          (let ((record (techo-sync-record id)))
            (should (equal (list id (plist-get record :machine) (plist-get record :state)
                                 (plist-get (plist-get record :base) :revision)
                                 (plist-get record :stopped))
                           (list id 'upload 'idle 1 nil)))))
        (should (equal (mapcar (lambda (r) (plist-get r :method)) techo-sync-test-sent)
                       (if fresh '("GET" "PUT" "PUT") '("PUT" "PUT"))))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next ()
  "A Note whose turn sends nothing leaves the wire to the next, in that pump.
The Note, first in the store's order, loses its creates until its
budget is spent: the dispatch after stalls it and sends nothing.  The
other Note's create goes then, with nothing else to set the pump going;
with no other Note, a page of the feed asked for meanwhile."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-save (techo-sync-test-other-text) "o.org")
    (dotimes (_ techo-sync-attempt-budget)
      (techo-sync-test-reply '(:error timeout)))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (plist-get (techo-sync-record techo-sync-test-other-id) :state)
                         (length techo-sync-test-wire))
                   '(stalled creating 1)))
    (should (equal (plist-get (techo-sync-test-request) :url)
                   (concat "http://techo.test/v1/nodes/" techo-sync-test-other-id))))
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-poll)
    (dotimes (_ techo-sync-attempt-budget)
      (techo-sync-test-reply '(:error timeout)))
    (should (equal (list (plist-get (techo-sync-test-record) :state) (length techo-sync-test-wire))
                   '(stalled 1)))
    (should (string-search "/v1/changes?after=c0" (plist-get (techo-sync-test-request) :url)))))

;;;; An event of the client's own with no row: the Note waits (M1a4)

(defun techo-sync-test-without (key plist)
  "Return PLIST without KEY."
  (cl-loop for (k v) on plist by #'cddr unless (eq k key) append (list k v)))

(defun techo-sync-test-table-without (machine state event &optional fact)
  "Return MACHINE's table with no row for STATE and EVENT.
With FACT, only the rows whose guard holds FACT go.  A spec's table, to
show what the shell does where no row takes a step."
  (plist-put (copy-sequence machine) :rows
             (seq-remove (lambda (row) (and (eq (nth 0 row) state) (eq (nth 1 row) event)
                                            (or (null fact) (memq fact (nth 2 row)))))
                         (plist-get machine :rows))))

(defun techo-sync-test-waits ()
  "Return the waits the person was told of, newest first."
  (mapcar (lambda (l) (nth 2 l)) (seq-filter (lambda (l) (eq (nth 1 l) 'wait)) techo-sync-log)))

(defun techo-sync-test-waiting (&optional key id)
  "Return KEY of the Note's wait, or of node ID's; without KEY, the wait."
  (let ((waiting (plist-get (techo-sync-record (or id techo-sync-test-id)) :waiting)))
    (if key (plist-get waiting key) waiting)))

(ert-deftest techo-sync-test-a-send-with-no-row-waits-and-sends-nothing ()
  "A Note whose dispatch has no row waits: it is not stopped, and sends nothing.
A spec's create table with no row for a queued Note's dispatch.  The
record changes only by its mark, which names the event and the facts
it was judged on; the shell is not busy; the person is told once, with
the way on.  A pump with the facts as they were asks nothing again.
Owed a request meanwhile, it sends nothing.  New facts, which no row
takes either (a spec's stand-in fact no model computes): it is tried,
and waits again on them, quietly.  A resume tries it now: it waits
again, and says so."
  (techo-sync-test-session
    (let ((techo-machine-create
           (techo-sync-test-table-without techo-machine-create 'queued 'dispatch))
          (real (symbol-function 'techo-sync-facts))
          (before nil) (after nil) (log nil))
      (let ((techo-sync--key nil))
        (techo-sync-test-save (techo-sync-test-text)))
      (setq before (techo-sync-test-record))
      (techo-sync-push)
      (setq after (techo-sync-test-record) log techo-sync-log)
      (should (equal (techo-sync-test-without :waiting after) before))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (plist-get after :stopped) techo-sync-test-sent (techo-sync-busy-p))
                     '(dispatch nil nil nil nil)))
      (should (equal (techo-sync-test-waits)
                     (list (concat "n.org waits: the create table has no row for state `queued' \
and event `dispatch' nil.  Nothing was sent; it is tried again when something changes, and \
M-x techo-sync-resume tries it now"))))
      (techo-sync-push)
      (techo-sync-push)
      (should (equal (list techo-sync-log (techo-sync-test-record) techo-sync-test-sent)
                     (list log after nil)))
      (techo-sync--event (lambda () (techo-sync--owe techo-sync-test-id 'create)))
      (techo-sync-push)
      (should (equal (list techo-sync-test-sent (techo-sync-busy-p)) '(nil nil)))
      (techo-store-put-record techo-sync--store techo-sync-test-id after)
      (cl-letf (((symbol-function 'techo-sync-facts)
                 (lambda (record event &optional context)
                   (let ((facts (funcall real record event context)))
                     (if (eq event 'dispatch) (cons 'pending facts) facts)))))
        (techo-sync-push))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (length (techo-sync-test-waits))
                           (and (techo-sync-test-said "\\`n.org waits: no model has met"
                                                      (nth 2 (car techo-sync-log)))
                                (nth 1 (car techo-sync-log)))
                           techo-sync-test-sent)
                     '(dispatch (pending) 1 step nil)))
      (techo-sync-resume "n.org")
      (should (equal (list (length (techo-sync-test-waits))
                           (and (techo-sync-test-said "\\`n.org waits: the create table"
                                                      (car (techo-sync-test-waits)))
                                t)
                           (plist-get (techo-sync-test-record) :state) (techo-sync-test-waiting :event)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-sent
                           (techo-sync-busy-p))
                     '(2 t queued dispatch nil nil nil))))))

(ert-deftest techo-sync-test-an-answer-with-no-row-still-stops ()
  "An answer from the server that no row takes stops the Note; it does not wait.
A 409 `request_id_reused' to a create.  No wait is marked or told, and
the next pump asks the table nothing."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-echoed 409 '((code . "request_id_reused"))))
    (let ((record (techo-sync-test-record)) (log techo-sync-log))
      (should (equal (list (and (techo-sync-test-said "no row for state `creating' and event \
`request-id-reused'" (plist-get record :stopped))
                                t)
                           (plist-get record :waiting) (techo-sync-test-waits))
                     '(t nil nil)))
      (techo-sync-push)
      (should (equal (list techo-sync-log (techo-sync-test-record) techo-sync-test-wire)
                     (list log record nil))))))

(ert-deftest techo-sync-test-a-note-behind-a-waiting-note-is-sent ()
  "A waiting Note leaves the wire to the Note behind it, in the same pump.
The Note, first in the store's order, computes for its dispatch a fact
no model computes for that event, a spec's stand-in for facts no model
met: no row could judge it, so it waits.  The other Note's create goes."
  (techo-sync-test-session
    (let ((real (symbol-function 'techo-sync-facts)))
      (cl-letf (((symbol-function 'techo-sync-facts)
                 (lambda (record event &optional context)
                   (let ((facts (funcall real record event context)))
                     (if (and (eq event 'dispatch)
                              (equal (plist-get record :id) techo-sync-test-id))
                         (cons 'pending facts)
                       facts)))))
        (let ((techo-sync--key nil))
          (techo-sync-test-save (techo-sync-test-text))
          (techo-sync-test-save (techo-sync-test-other-text) "o.org"))
        (techo-sync-push)
        (should (equal (list (plist-get (techo-sync-test-record) :state)
                             (plist-get (techo-sync-test-record) :stopped)
                             (techo-sync-test-waiting :event)
                             (and (techo-sync-test-said
                                   "\\`no model has met `dispatch' with `pending'"
                                   (techo-sync-test-waiting :why))
                                  t)
                             (plist-get (techo-sync-record techo-sync-test-other-id) :state)
                             (length techo-sync-test-wire))
                       '(queued nil dispatch t creating 1)))
        (should (equal (plist-get (techo-sync-test-request) :url)
                       (concat "http://techo.test/v1/nodes/" techo-sync-test-other-id)))))))

(ert-deftest techo-sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change ()
  "A lost answer no row takes waits, and is taken once its facts change.
The create's timeout is `restart'; a spec's stand-in fact, which no
model computes for it, leaves no row to judge it: the Note waits, its
request no longer out, its record otherwise as it was.  Once the facts
are the models' again, the next pump takes the same `restart', as the
answer to the same request, and in the same pump the Note's turn sends
the create again, the same ID."
  (techo-sync-test-session
    (let ((real (symbol-function 'techo-sync-facts)) (before nil) (rid nil))
      (techo-sync-test-save (techo-sync-test-text))
      (setq before (techo-sync-test-record)
            rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
      (cl-letf (((symbol-function 'techo-sync-facts)
                 (lambda (record event &optional context)
                   (let ((facts (funcall real record event context)))
                     (if (eq event 'restart) (cons 'pending facts) facts)))))
        (techo-sync-test-reply '(:error timeout)))
      (should (equal (techo-sync-test-without :waiting (techo-sync-test-record))
                     (plist-put (copy-sequence before) :in-flight nil)))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-wire
                           (techo-sync-busy-p) (length (techo-sync-test-waits)))
                     '(restart (pending frozen) nil nil nil 1)))
      (techo-sync-push)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :waiting)
                             (plist-get record :may-have-landed) (plist-get record :sends)
                             (plist-get record :stopped))
                       '(creating nil t 2 nil))))
      (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")
                     rid)))))

(ert-deftest techo-sync-test-a-waiting-note-is-judged-with-the-sync-record-of-now ()
  "A waiting Note's facts are worked out with the sync record as it is now.
A PUT's lost answer, `recover', meets a spec's upload table with no row
for it: the Note waits, keeping the answer's context but not the sync
record it was judged with.  Once the mark synced to moves on (a restore
synced since), its base is stale, its facts change, and it is tried
again on them."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((techo-machine-upload
           (techo-sync-test-table-without techo-machine-upload 'waiting 'recover)))
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply '(:error timeout))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (plist-member (techo-sync-test-waiting :context) :sync))
                     '(recover (frozen) nil)))
      (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
      (techo-sync-push)
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           techo-sync-test-wire)
                     '(recover (base-mark-stale frozen) nil))))))

(defun techo-sync-test-second-restore ()
  "Learn a restore to a third mark through the feed's first answer; pump after.
The feed's page, or its `latest' when it starts again, shows the mark;
then the feed starts again (`techo-sync-test-feed-starts-again')."
  (let ((mark "00000000000000a2")
        (page (techo-sync-test-answer 200 '((items . []) (cursor . "c0")
                                            (latest . ((seq . 0)))))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked mark page))
    (techo-sync-test-read-mark mark)
    (techo-sync-test-feed-starts-again mark)
    (techo-sync-push)))

(ert-deftest techo-sync-test-a-step-taken-while-waiting-ends-the-wait ()
  "A waiting Note that another event moves on waits no more: what it owes goes.
With the tables as they are.  A restore is learnt through the feed,
and the Note's read, as the feed starts again, answers 404: gone, it
keeps its base from before the restore.  Its write from that base is
refused 401 and stops; resumed, its `dispatch' has no row and it
waits.  A second restore takes it to `checking', owing a read of its
node: the read is sent."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-feed-page)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (techo-sync-test-feed-starts-again
     techo-sync-test-m1
     (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-answer 404 '((code . "not_found")))))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (and (plist-get (techo-sync-test-record) :gone) t)
                         (plist-get (techo-sync-test-record) :base-mark) techo-sync-test-wire)
                   (list nil t techo-sync-test-m0 nil)))
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (techo-sync-test-key-again)
    (techo-sync-resume "n.org")
    (should (equal (list (plist-get (plist-get (techo-sync-test-record) :waiting) :event)
                         techo-sync-test-wire)
                   '(dispatch nil)))
    (techo-sync-test-second-restore)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :waiting)
                           (plist-get record :stopped) (plist-get record :owed)
                           (mapcar (lambda (entry) (plist-get (car entry) :method))
                                   techo-sync-test-wire))
                     '(checking nil nil nil ("GET")))))))

(ert-deftest techo-sync-test-a-wait-does-not-outlive-its-state ()
  "A Note moved to another state while it waits takes what is due there.
With the tables as they are.  A held create loses its fourth request, a
lookup, and waits.  A second restore takes it to `checking'; there its
budget is spent, and it stalls and says to resume."
  (techo-sync-test-session
    (techo-sync-test-held t)
    (dotimes (_ 6)
      (when techo-sync-test-wire
        (if (string-search "/v1/requests/" (car (techo-sync-test-urls)))
            (techo-sync-test-reply '(:error timeout))
          (techo-sync-test-reply
           (techo-sync-test-marked techo-sync-test-m1
                                   (techo-sync-test-answer 404 '((code . "not_found"))))))))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (plist-get (plist-get (techo-sync-test-record) :waiting) :event))
                   '(looking restart)))
    (techo-sync-test-second-restore)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :waiting)
                           techo-sync-test-wire)
                     '(stalled nil nil)))
      (should (techo-sync-test-said "its budget of 4 requests is spent; resume to read"
                                    (plist-get record :stopped))))))

(ert-deftest techo-sync-test-faults-resend-until-the-budget ()
  "503s resend the same PUT; once the budget is spent the Note stalls and stops."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (let ((rids nil))
      (dotimes (_ 4)
        (push (techo-sync-test-header
               (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
               "Techo-Request-Id")
              rids))
      (should (= (length (delete-dups rids)) 1))
      (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
      (should (techo-sync-test-said "no answer after 4 requests"
                                    (plist-get (techo-sync-test-record) :stopped)))
      (should-not techo-sync-test-wire))))

(ert-deftest techo-sync-test-a-401-stalls-and-says-log-in ()
  "A refused key stalls the Note and asks for a login."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should (techo-sync-test-said "refused the key (401)"
                                  (plist-get (techo-sync-test-record) :stopped)))))

(ert-deftest techo-sync-test-an-echo-on-a-401-is-read-for-nothing ()
  "A 401 that carries the request ID back stalls as any 401 does.
The guide: read nothing from an echo on a 401."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 401 '((code . "unauthorized"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
    (should (techo-sync-test-said "refused the key (401)"
                                  (plist-get (techo-sync-test-record) :stopped))))
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-echoed 401 '((code . "unauthorized"))))
    (should (techo-sync-test-said "refused the key (401)"
                                  (plist-get (techo-sync-test-record) :stopped)))))

(ert-deftest techo-sync-test-folded-tags-are-acknowledged ()
  "Raw tags the server stored in another form are acknowledged: no needless replace."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\"]"))
    (techo-sync-test-reply (techo-sync-test-echoed
                            201 (techo-sync-test-node techo-sync-test-id 1
                                                      '((tags . ["work"])))))
    (should (equal (plist-get (techo-sync-test-record) :tag-ack) '(["Work"] . ["work"])))
    (should-not (techo-sync-pending-p (techo-sync-test-record)))
    (should-not techo-sync-test-wire)))

(defconst techo-sync-test-ack '(["Work" "Home"] . ["home" "work"])
  "The acknowledgment of the raw tags `Work', `Home', stored folded.")

(defun techo-sync-test-handed-off (&optional mark)
  "Create the Note with the tags `Work', `Home', which the server folds.
MARK: the 201 shows it.  The upload record takes the Note with the
acknowledgment."
  (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\",\"Home\"]"))
  (let ((answer (techo-sync-test-echoed
                 201 (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"]))))))
    (techo-sync-test-reply (if mark (techo-sync-test-marked mark answer) answer)))
  (let ((record (techo-sync-test-record)))
    (should (eq (plist-get record :machine) 'upload))
    (should (equal (plist-get record :tag-ack) techo-sync-test-ack))))

(defun techo-sync-test-reorder (body state)
  "Save the Note with BODY and the tags reordered, `Home', `Work'.
The save is taken in STATE, and keeps the acknowledgment."
  (techo-sync-test-save (techo-sync-test-text nil body "[\"Home\",\"Work\"]"))
  (let ((record (techo-sync-test-record)))
    (should-not (plist-get record :stopped))
    (should (eq (plist-get record :state) state))
    (should (equal (plist-get record :tag-ack) techo-sync-test-ack))
    (should (equal (plist-get (plist-get record :save) :tags) ["Home" "Work"]))))

(defun techo-sync-test-acknowledged (ack)
  "Fail unless the Note is at rest with ACK and sends nothing."
  (let ((record (techo-sync-test-record)))
    (should-not (plist-get record :stopped))
    (should (eq (plist-get record :state) 'idle))
    (should (equal (plist-get record :tag-ack) ack))
    (should-not (techo-sync-pending-p record)))
  (should-not techo-sync-test-wire))

(defun techo-sync-test-reordered (revision echo)
  "Reorder the Note's tags `Work', `Home', then edit its body.
REVISION is the base's; ECHO non-nil answers the edit's PUT with the
echo.  The reorder is taken and keeps the acknowledgment, sending
nothing; the edit sends the tags in their new order, and its 200
acknowledges that order."
  (techo-sync-test-reorder "* apples\n" 'idle)
  (should-not techo-sync-test-wire)
  (techo-sync-test-sends-the-new-order revision echo))

(defun techo-sync-test-sends-the-new-order (revision echo)
  "Edit the Note's body, keeping the tags' new order, and answer its PUT.
REVISION is the base's; ECHO non-nil answers with the echo.  The PUT
carries the tags in their new order, and its 200 acknowledges them."
  ;; A later edit that keeps the new order: it stopped as the reorder did.
  (techo-sync-test-save (techo-sync-test-text nil "* pears\n" "[\"Home\",\"Work\"]"))
  (let* ((put (techo-sync-test-request)) (body (techo-sync-test-body put)))
    (should (equal (plist-get put :method) "PUT"))
    (should (equal (techo-sync-test-header put "If-Match") (format "\"%d\"" revision)))
    (should (equal (alist-get 'tags body) ["Home" "Work"]))
    (should (equal (alist-get 'body body) "* pears\n")))
  (let ((node (techo-sync-test-node techo-sync-test-id (1+ revision)
                                    '((tags . ["home" "work"]) (body . "* pears\n")))))
    (techo-sync-test-reply (if echo (techo-sync-test-echoed 200 node)
                             (techo-sync-test-answer 200 node))))
  (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"])))

(ert-deftest techo-sync-test-a-reorder-keeps-a-puts-acknowledgment ()
  "A save that only reorders tags a PUT's 200 acknowledged keeps it.
As the models' `save_tags' keeps it for the same raw tags as a set:
the step's `set-tag-ack' writes the acknowledgment held."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\",\"Home\"]"))
    (techo-sync-test-reply (techo-sync-test-echoed
                            200 (techo-sync-test-node techo-sync-test-id 2
                                                      '((tags . ["home" "work"])))))
    (techo-sync-test-reordered 2 t)))

(ert-deftest techo-sync-test-a-reorder-keeps-the-creates-acknowledgment ()
  "A save that only reorders tags the create's 201 acknowledged keeps it.
The hand-off carries the acknowledgment (note-create.md); the upload
model's runs from the hand-off take the
save (check-tag-nodes.py, `test_upload_reorder_after_the_hand_off_*').
It stopped the Note, and every later edit that kept the new order."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-reordered 1 t)))

(ert-deftest techo-sync-test-a-reorder-while-a-put-is-out ()
  "A reorder while the PUT is out is taken, the acknowledgment kept.
The PUT's 200 then acknowledges the raw tags it sent, which the latest
save holds as a set: the reorder is no edit, and nothing more is sent;
the next edit's PUT carries the new order.  The upload model's
`test_upload_reorder_while_a_put_is_out_keeps_the_acknowledgment'
\(check-tag-nodes.py)."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (should (equal (alist-get 'tags (techo-sync-test-body (techo-sync-test-request)))
                   ["Work" "Home"]))
    (techo-sync-test-reorder "* one\n" 'waiting)
    (techo-sync-test-reply (techo-sync-test-echoed
                            200 (techo-sync-test-node techo-sync-test-id 2
                                                      '((tags . ["home" "work"])
                                                        (body . "* one\n")))))
    (techo-sync-test-acknowledged techo-sync-test-ack)
    (techo-sync-test-sends-the-new-order 2 t)))

(ert-deftest techo-sync-test-a-reorder-while-refused ()
  "A reorder while Refused is taken, the acknowledgment kept.
The refused request still holds the latest save, its tags as a set, so
the Note stays Refused and sends nothing; an edit that differs is sent
with the new order.  The upload model's `test_upload_reorder_while_\
refused_keeps_the_acknowledgment' (check-tag-nodes.py)."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (techo-sync-test-reply (techo-sync-test-echoed 413 '((code . "payload_too_large"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'refused))
    (techo-sync-test-reorder "* one\n" 'refused)
    (should-not techo-sync-test-wire)
    (techo-sync-test-sends-the-new-order 1 t)))

(defun techo-sync-test-reorder-in-a-hold (state)
  "Reorder the Note's tags while its PUT is held after a restore, in STATE.
In `checking' its node's read is out, in `looking' its lookup.  The
hold goes on: the held PUT goes again with its frozen tags, `Work',
`Home', under the new mark, and its 200 acknowledges them; the next
edit's PUT carries the new order."
  (techo-sync-test-synced techo-sync-test-m0)
  (techo-sync-test-handed-off techo-sync-test-m0)
  (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
  (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
        (as-it-was (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1 (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (when (eq state 'looking)
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-answer 200 as-it-was))))
    (should (plist-get (techo-sync-test-record) :held))
    (techo-sync-test-reorder "* one\n" state)
    (when (eq state 'checking)
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-answer 200 as-it-was))))
    (should (string-search "/v1/requests/" (car (techo-sync-test-urls))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 404 '((code . "unknown_request")))))
    (let ((put (techo-sync-test-request)))
      (should (equal (list (techo-sync-test-header put "Techo-Request-Id")
                           (techo-sync-test-header put "Techo-Mark")
                           (alist-get 'tags (techo-sync-test-body put)))
                     (list rid techo-sync-test-m1 ["Work" "Home"]))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed
                             200 (techo-sync-test-node techo-sync-test-id 2
                                                       '((tags . ["home" "work"])
                                                         (body . "* one\n"))))))
    (should-not (plist-get (techo-sync-test-record) :held))
    (techo-sync-test-acknowledged techo-sync-test-ack)
    (techo-sync-test-sends-the-new-order 2 t)))

(ert-deftest techo-sync-test-a-reorder-while-held-reading-the-node ()
  "A reorder while a held PUT's node is read again is taken, the ack kept.
The upload model's `test_upload_reorder_while_held_reading_the_node_\
keeps_the_acknowledgment' (check-tag-nodes.py)."
  (techo-sync-test-session
    (techo-sync-test-reorder-in-a-hold 'checking)))

(ert-deftest techo-sync-test-a-reorder-while-held-looking ()
  "A reorder while a held PUT's lookup is out is taken, the acknowledgment kept.
The upload model's `test_upload_reorder_while_held_looking_keeps_the_\
acknowledgment' (check-tag-nodes.py)."
  (techo-sync-test-session
    (techo-sync-test-reorder-in-a-hold 'looking)))

(defun techo-sync-test-feed-page ()
  "Return the feed's empty page."
  (techo-sync-test-answer 200 '((items . []) (cursor . "c0") (latest . ((seq . 0))))))

(defun techo-sync-test-other-node ()
  "Return the second Note's node at revision 1."
  (techo-sync-test-node techo-sync-test-other-id 1))

(defun techo-sync-test-feed-starts-again (mark &optional read)
  "Answer the feed's start again after a restore to MARK, its Notes unread.
Its `latest' and its page are answered; the read of a Note to settle
gets a 503, so that Note rests on the base it had, still to settle, and
the page is asked.  READ, when given, answers that read instead.
Requests of a Note's own are left on the wire."
  (dotimes (_ 3)
    (let ((url (car (techo-sync-test-urls))))
      (cond ((null url))
            ((equal url techo-sync-test-latest)
             (techo-sync-test-reply (techo-sync-test-marked
                                     mark (techo-sync-test-latest-answer "c0" 0))))
            ((and (equal url (techo-sync-test-node-url))
                  (plist-get (techo-sync-test-record) :settle))
             (techo-sync-test-reply (or read (techo-sync-test-answer
                                              503 '((code . "unavailable"))))))
            ((string-search "/v1/changes?" url)
             (techo-sync-test-reply (techo-sync-test-marked mark (techo-sync-test-feed-page))))))))

(defun techo-sync-test-restore-learnt (how)
  "Learn a restore, the mark m1, while the Note rests on a base read at m0.
HOW is `feed', the feed's page showing it, or `note', a second Note's
create answered showing it; that create is held and goes on.  The feed
starts again; the Note's read gets no answer, so its base stays the
one read at m0 (`techo-sync-test-feed-starts-again')."
  (cl-flet ((m1 (answer) (techo-sync-test-marked techo-sync-test-m1 answer)))
    (pcase how
      ('feed
       (techo-sync-poll)
       (techo-sync-test-reply (m1 (techo-sync-test-feed-page)))
       (techo-sync-test-read-mark techo-sync-test-m1)
       (techo-sync-test-feed-starts-again techo-sync-test-m1))
      ('note
       (techo-sync-test-save (techo-sync-test-other-text) "o.org")
       (techo-sync-test-reply (m1 (techo-sync-test-echoed 201 (techo-sync-test-other-node))))
       (techo-sync-test-read-mark techo-sync-test-m1)
       ;; The second Note's create is held: no node, as before it; its
       ;; lookup; the create again.
       (techo-sync-test-reply (m1 (techo-sync-test-answer 404 '((code . "not_found")))))
       (techo-sync-test-reply (m1 (techo-sync-test-answer 404 '((code . "unknown_request")))))
       (techo-sync-test-reply (m1 (techo-sync-test-echoed 201 (techo-sync-test-other-node)))))))
  (should-not techo-sync-test-wire)
  (let ((record (techo-sync-test-record)))
    (should (equal (list (plist-get record :state) (plist-get record :stopped)
                         (plist-get record :base-mark) (techo-sync-test-sync :synced))
                   (list 'idle nil techo-sync-test-m0 techo-sync-test-m1)))))

(defun techo-sync-test-put-after-its-read (as-it-was tags body)
  "Poll: read the Note to settle, then answer its waiting edit's PUT.
AS-IT-WAS is its base's node: the read, under m1 after `latest' when
the feed has no cursor, shows it, and confirms the base under m1.  No
PUT goes before that read; then the edit's PUT carries m1, TAGS and
BODY, and its 200 lands.  The feed's page is then answered."
  (let ((sent (length techo-sync-test-sent)))
    (techo-sync-poll)
    (when (equal (techo-sync-test-urls) (list techo-sync-test-latest))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                     (techo-sync-test-latest-answer "c5" 5))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (should-not (seq-filter (lambda (r) (equal (plist-get r :method) "PUT"))
                            (nthcdr sent techo-sync-test-sent))))
  (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                 (techo-sync-test-answer 200 as-it-was)))
  (let* ((revision (alist-get 'revision as-it-was)) (put (techo-sync-test-request))
         (sent (techo-sync-test-body put)))
    (should (equal (list (plist-get put :method) (techo-sync-test-header put "Techo-Mark")
                         (techo-sync-test-header put "If-Match")
                         (alist-get 'tags sent) (alist-get 'body sent))
                   (list "PUT" techo-sync-test-m1 (format "\"%d\"" revision) tags body)))
    (techo-sync-test-reply
     (techo-sync-test-marked techo-sync-test-m1
                             (techo-sync-test-echoed
                              200 (techo-sync-test-node techo-sync-test-id (1+ revision)
                                                        `((tags . ["home" "work"])
                                                          (body . ,body)))))))
  (when (string-search "/v1/changes?" (or (car (techo-sync-test-urls)) ""))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-feed-page)))))

(ert-deftest techo-sync-test-a-reorder-after-a-restore-learnt-at-rest ()
  "A reorder at rest, the base read before a restore learnt since, is taken.
The restore learnt from the feed, or from a second Note's answer; the
base the hand-off's, or a PUT's after it.  The next edit waits for
the Note's read, which confirms its base under the new mark; its PUT
then carries that mark and the new order, lands, and its 200
acknowledges the new order.  Since M2a2 no PUT goes from a base read
before the restore, as in the upload model's
`test_upload_reorder_at_rest_after_a_restore_learnt'."
  (dolist (case '((feed nil) (note nil) (feed put)))
    (techo-sync-test-session
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-handed-off techo-sync-test-m0)
      (let ((base (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))))
        (when (cadr case)
          (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
          (setq base (techo-sync-test-node techo-sync-test-id 2
                                           '((tags . ["home" "work"]) (body . "* one\n"))))
          (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                         (techo-sync-test-echoed 200 base))))
        (techo-sync-test-restore-learnt (car case))
        (techo-sync-test-reorder (alist-get 'body base) 'idle)
        (should-not techo-sync-test-wire)
        (techo-sync-test-save (techo-sync-test-text nil "* pears\n" "[\"Home\",\"Work\"]"))
        (should-not techo-sync-test-wire)
        (techo-sync-test-put-after-its-read base ["Home" "Work"] "* pears\n")
        (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))))))

(ert-deftest techo-sync-test-an-edit-and-a-reorder-wait-for-the-read-after-a-restore ()
  "An edit, then a reorder, after a restore learnt: both wait for the Note's read.
The read confirms the base under the new mark; the PUT then carries
the latest save, its tags in their new order, and its 200
acknowledges them; the next edit's PUT carries the new order too.
Until M2a2 the edit's PUT went at once, under the mark before the
restore, as in the upload model's
`test_upload_reorder_while_a_put_is_out_after_a_restore_learnt'."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-handed-off techo-sync-test-m0)
    (techo-sync-test-restore-learnt 'feed)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (should-not techo-sync-test-wire)
    (techo-sync-test-reorder "* one\n" 'idle)
    (techo-sync-test-put-after-its-read
     (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
     ["Home" "Work"] "* one\n")
    (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))
    (techo-sync-test-sends-the-new-order 2 t)))

(ert-deftest techo-sync-test-a-body-and-a-reorder-in-one-save-after-a-restore ()
  "A save of a new body and the tags reordered, after a restore, is taken whole.
It waits for the Note's read, which confirms the base under the new
mark; its PUT then carries that mark and the new order, lands, and its
200 acknowledges the new order."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-handed-off techo-sync-test-m0)
    (techo-sync-test-restore-learnt 'feed)
    (techo-sync-test-reorder "* one\n" 'idle)
    (should-not techo-sync-test-wire)
    (techo-sync-test-put-after-its-read
     (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
     ["Home" "Work"] "* one\n")
    (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))))

;;;; Live, saves during requests, and stops

(ert-deftest techo-sync-test-a-second-save-while-creating-is-kept ()
  "Two quick saves of a new Note: the second is kept while the create is out.
It reaches the server once the create is answered."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-save (techo-sync-test-text nil "* apples\n* more\n"))
    (should-not (plist-get (techo-sync-test-record) :stopped))
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-id 1)))
    (let ((put (techo-sync-test-request)))
      (should (equal (alist-get 'body (techo-sync-test-body put)) "* apples\n* more\n"))
      (should (equal (techo-sync-test-header put "If-Match") "\"1\"")))))

(ert-deftest techo-sync-test-a-save-while-creating-keeps-the-answer-live ()
  "A save while the create is out leaves its token, so the 201 is taken.
The 201, with a folded tag, creates the Note; its newer save goes next."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\"]"))
    (let ((live (plist-get (techo-sync-test-record) :live)))
      (techo-sync-test-save (techo-sync-test-text nil "* changed\n" "[\"Work\"]"))
      (should (eql (plist-get (techo-sync-test-record) :live) live)))
    (techo-sync-test-reply (techo-sync-test-echoed
                            201 (techo-sync-test-node techo-sync-test-id 1
                                                      '((tags . ["work"])))))
    (let ((record (techo-sync-test-record)))
      (should-not (plist-get record :stopped))
      (should (eq (plist-get record :machine) 'upload))
      (should (equal (plist-get record :tag-ack) '(["Work"] . ["work"]))))
    (should (equal (alist-get 'body (techo-sync-test-body (techo-sync-test-request)))
                   "* changed\n"))))

(ert-deftest techo-sync-test-a-save-while-a-put-is-out-then-503 ()
  "A save while a PUT is out, then 503s: the same PUT goes again, live.
Once the budget is spent the Note stalls."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((first (techo-sync-test-request)))
      (techo-sync-test-save (techo-sync-test-text nil "* two\n"))
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
      (should-not (plist-get (techo-sync-test-record) :stopped))
      (should (equal (plist-get (techo-sync-test-request) :body) (plist-get first :body)))
      (dotimes (_ 3)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
      (should-not techo-sync-test-wire))))

(ert-deftest techo-sync-test-a-title-save-while-a-put-is-out ()
  "A title and body change while a PUT is out are both kept.
The 200 that lands moves the base; then the newer save goes."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-save (techo-sync-test-text "New title" "* two\n"))
    (should-not (plist-get (techo-sync-test-record) :stopped))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id 2
                                                        '((body . "* one\n")))))
    (should (= 2 (plist-get (plist-get (techo-sync-test-record) :base) :revision)))
    (let ((put (techo-sync-test-request)))
      (should (equal (techo-sync-test-header put "If-Match") "\"2\""))
      (should (equal (techo-sync-test-body put)
                     '((title . "New title") (body . "* two\n")
                       (content_type . "text/org")))))))

(defun techo-sync-test-stop-by-another-id (&optional text)
  "Save n.org naming another ID in its drawer: its Note stops, nothing sent.
TEXT is what n.org holds but the ID, its bytes now by default."
  (techo-sync-test-save (string-replace techo-sync-test-id "019ae000-0000-7000-8000-0000000000ff"
                                        (or text (techo-sync-test-bytes "n.org"))))
  (should (equal (plist-get (techo-sync-test-record) :stopped)
                 "the file's ID changed; it was not sent")))

(ert-deftest techo-sync-test-an-answer-to-a-stopped-note-is-settled ()
  "A Note stopped while its PUT is out: the 200 still moves its base."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-stop-by-another-id (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id 2
                                                        '((body . "* one\n")))))
    (let ((record (techo-sync-test-record)))
      (should (= 2 (plist-get (plist-get record :base) :revision)))
      (should (plist-get record :stopped))
      (should-not techo-sync-test-wire))))

(ert-deftest techo-sync-test-a-handler-error-stops-the-note-to-resume ()
  "An answer the shell chokes on stops its Note and clears the request.
The person can resume it; an answer with no revision is not taken."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id :null)))
    (should (techo-sync-test-said "has no revision"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (should (= 1 (plist-get (plist-get (techo-sync-test-record) :base) :revision)))
    (techo-sync-resume "n.org")
    (cl-letf (((symbol-function 'techo-sync-facts)
               (lambda (&rest _) (error "Something unexpected"))))
      (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                          techo-sync-test-id 2))))
    (let ((record (techo-sync-test-record)))
      (should (techo-sync-test-said "an error in the shell: Something unexpected"
                                    (plist-get record :stopped)))
      (should-not (plist-get record :in-flight))
      (should-not (techo-sync-busy-p))
      (should-not techo-sync-test-wire))
    (techo-sync-resume "n.org")
    (should-not (plist-get (techo-sync-test-record) :stopped))
    (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))))

(ert-deftest techo-sync-test-a-copy-of-a-note-blocks-both ()
  "A second file with the same ID blocks both, and the message names both.
The original's record is kept; once the copy goes, the original syncs."
  (techo-sync-test-session
    (techo-sync-test-created)
    (copy-file "n.org" "m.org")
    (let ((before (techo-sync-test-record)))
      (techo-sync-saved "m.org")
      (let ((after (techo-sync-test-record)))
        (should (equal (plist-put (copy-sequence after) :conflict nil)
                       (plist-put before :conflict nil)))
        (should (equal (plist-get after :conflict) (file-truename "m.org")))
        (should (techo-sync-test-said "n.org and m.org hold the same ID"
                                      (nth 2 (car techo-sync-log))))))
    (techo-sync-test-save (techo-sync-test-text nil "* blocked\n"))
    (should-not techo-sync-test-wire)
    (delete-file "m.org")
    (techo-sync-test-save (techo-sync-test-text nil "* free\n"))
    (should-not (plist-get (techo-sync-test-record) :conflict))
    (should (equal (alist-get 'body (techo-sync-test-body (techo-sync-test-request)))
                   "* free\n"))))

(ert-deftest techo-sync-test-a-moved-note-keeps-its-record ()
  "A Note whose file moved keeps its record under the new name."
  (techo-sync-test-session
    (techo-sync-test-created)
    (rename-file "n.org" "moved.org")
    (techo-sync-test-save (techo-sync-test-text nil "* moved\n") "moved.org")
    (let ((record (techo-sync-test-record)))
      (should (equal (plist-get record :file) (file-truename "moved.org")))
      (should (eq (plist-get record :machine) 'upload))
      (should (equal (techo-sync-test-header (techo-sync-test-request) "If-Match")
                     "\"1\"")))))

;;;; The restore mark, through the fake wire

(ert-deftest techo-sync-test-no-put-goes-without-a-mark ()
  "A PUT whose base holds no restore mark is never sent: the Note stops.
A client that keeps marks never sends a write without one (rule 2).  A
record an earlier build left with no mark on its base meets its next
save: nothing goes, and the stop says to enrol the Note again.  A
resume sends nothing either: no row takes its send, and it waits."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :base-mark nil))
    (techo-sync-test-save (techo-sync-test-text nil "* pears\n"))
    (should-not techo-sync-test-wire)
    (should (techo-sync-test-said "its base holds no restore mark.*enrol it again"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (techo-sync-resume "n.org")
    (should-not techo-sync-test-wire)
    (should (eq (techo-sync-test-waiting :event) 'dispatch))))

(ert-deftest techo-sync-test-no-create-goes-without-a-mark ()
  "A create is never sent while no restore mark is held: the Note stops.
The sync record of a client that holds no mark reads as due, so a
create never meets this; here it is read as an earlier build kept it,
with no sync due, and the create the dispatch picks is not sent."
  (techo-sync-test-session
    (techo-store-put-sync techo-sync--store
                          '(:synced nil :left nil :suspect nil :sends 0 :round 0 :stalled nil))
    (cl-letf (((symbol-function 'techo-store-sync-due) #'identity))
      (techo-sync-test-save (techo-sync-test-text))
      (should-not techo-sync-test-wire)
      (should (techo-sync-test-said "no restore mark is held"
                                    (plist-get (techo-sync-test-record) :stopped))))))

(ert-deftest techo-sync-test-writes-carry-the-mark ()
  "A create carries the mark synced to, a replace its base's; reads carry none.
A client that holds no mark sends no write before the sync's own read
shows one: its first save sends that read alone, and its create then
carries the mark the read showed."
  (techo-sync-test-session
    (techo-store-put-sync techo-sync--store (copy-sequence techo-store-fresh-sync))
    (techo-sync-test-save (techo-sync-test-text))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (should-not (techo-sync-test-header (techo-sync-test-request) "Techo-Mark"))
    (should (eq (plist-get (techo-sync-test-record) :state) 'queued))
    (techo-sync-test-read-mark techo-sync-test-m0)
    (let ((create (techo-sync-test-request)))
      (should (equal (list (plist-get create :method)
                           (techo-sync-test-header create "Techo-Mark"))
                     (list "PUT" techo-sync-test-m0)))))
  (techo-sync-test-session
    (let ((create (techo-sync-test-created)))
      (should (equal (techo-sync-test-header create "Techo-Mark") techo-sync-test-m0)))
    (should (equal (plist-get (techo-sync-test-record) :base-mark) techo-sync-test-m0))
    (techo-sync-test-save (techo-sync-test-text nil "* pears\n"))
    (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Mark")
                   techo-sync-test-m0))
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1 (techo-sync-test-echoed
                                                412 '((code . "restored")))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (should-not (techo-sync-test-header (techo-sync-test-request) "Techo-Mark"))))

(ert-deftest techo-sync-test-the-first-mark-comes-from-the-syncs-own-read ()
  "A client that holds no mark has a sync due, and its own read gives the mark.
A new store's sync is due from the start, a round begun: the first
save waits, and nothing goes but the sync's read.  The mark held is the
one that read shows.  The cursor is untouched, and the work goes on by
itself: the create, with that mark."
  (techo-sync-test-session
    (techo-store-put-sync techo-sync--store (copy-sequence techo-store-fresh-sync))
    (techo-sync-test-save (techo-sync-test-text))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (techo-sync-test-sync :suspect) (techo-sync-test-sync :round)
                         (techo-sync-test-sync :synced) (techo-sync-test-urls))
                   (list 'queued :unshown 1 nil (list techo-sync-test-latest))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (list (techo-sync-test-sync :synced) (techo-sync-test-sync :left)
                         (techo-sync-test-sync :suspect))
                   (list techo-sync-test-m1 nil nil)))
    (should (equal (techo-sync-field :cursor) "c0"))
    (let ((create (techo-sync-test-request)))
      (should (equal (list (plist-get create :url)
                           (techo-sync-test-header create "Techo-Mark"))
                     (list (techo-sync-test-node-url) techo-sync-test-m1))))))

(ert-deftest techo-sync-test-nothing-is-sent-while-the-sync-is-due ()
  "An answer showing another mark settles nothing: only the sync's read goes.
A save and a poll meanwhile wait.  The read shows the mark synced to:
the answer was late, its mark is left, and the request goes again."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((put (techo-sync-test-request)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node techo-sync-test-id 2
                                                         '((body . "* one\n"))))))
      (should (= 1 (plist-get (plist-get (techo-sync-test-record) :base) :revision)))
      (should (eq (plist-get (techo-sync-test-record) :state) 'waiting))
      (techo-sync-test-save (techo-sync-test-text nil "* two\n"))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (techo-sync-test-read-mark techo-sync-test-m0)
      (should (equal (list (techo-sync-test-sync :synced) (techo-sync-test-sync :left))
                     (list techo-sync-test-m0 (list techo-sync-test-m1))))
      (let ((again (techo-sync-test-request)))
        (should (equal (techo-sync-test-header again "Techo-Request-Id")
                       (techo-sync-test-header put "Techo-Request-Id")))
        (should (equal (techo-sync-test-header again "Techo-Mark") techo-sync-test-m0))))))

(ert-deftest techo-sync-test-no-answer-settles-while-the-sync-is-due ()
  "While a sync is due an answer settles nothing, though it shows the mark synced to."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    ;; Another answer, of another request, brought the sync while this PUT was out.
    (techo-store-put-sync techo-sync--store
                          (thread-first (techo-store-sync techo-sync--store)
                                        (plist-put :suspect techo-sync-test-m1)
                                        (plist-put :round 1)))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m0
                            (techo-sync-test-echoed
                             200 (techo-sync-test-node techo-sync-test-id 2
                                                       '((body . "* one\n"))))))
    (let ((record (techo-sync-test-record)))
      (should (= 1 (plist-get (plist-get record :base) :revision)))
      (should (eq (plist-get record :state) 'waiting))
      (should-not (plist-get record :stopped)))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-second-restores-refusal-holds-nothing-before-its-sync ()
  "A refusal showing a mark never met brings a sync first, whatever the base.
Here the base is from before the last sync, and the refusal shows a
third mark: nothing is held until the sync's own read decides."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            "00000000000000a2"
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (should (equal (techo-sync-test-sync :suspect) "00000000000000a2"))
    (should-not (plist-get (techo-sync-test-record) :held))
    (should (eq (plist-get (techo-sync-test-record) :state) 'waiting))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-restored-refusal-stripped-of-its-mark-brings-a-sync ()
  "A 412 `restored' showing no mark brings a sync.
The copy carried the mark synced to, and a proxy stripped the
answer's: a sign of a restore with no mark to read."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "restored"))))
    (should (eq (techo-sync-test-sync :suspect) :unshown))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (list (techo-sync-test-sync :synced) (techo-sync-test-sync :left))
                   (list techo-sync-test-m1 (list techo-sync-test-m0))))
    (should (plist-get (techo-sync-test-record) :held))))

(ert-deftest techo-sync-test-a-stalled-note-held-at-a-restore-resumes-with-its-read ()
  "A Note stalled at a restore is held, its stall now to read its node.
Its resume reads the node, not the PUT again."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (dotimes (_ 4)
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer
                             200 '((items . []) (cursor . "c0") (latest . ((seq . 0)))))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stage)
                           (plist-get record :held))
                     '(stalled checking t))))
    (should-not (techo-sync-test-puts))
    ;; The feed, set aside while the sync was due, goes first: it starts
    ;; again, its `latest' then its page.
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-feed-starts-again techo-sync-test-m1)
    (should-not techo-sync-test-wire)
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (should (equal (plist-get (techo-sync-test-request) :method) "GET"))))

(ert-deftest techo-sync-test-a-stopped-note-takes-the-restore-and-sends-nothing ()
  "A stopped Note takes the restore: held, its node's read owed till resumed.
Stopped while its PUT is out, it takes the PUT's 412 and sends
nothing: in `checking', its head unread."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-stand-in-stop)
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'checking))
    (should-not techo-sync-test-wire)
    (should (plist-get (techo-sync-test-record) :stopped))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer
                             200 '((items . []) (cursor . "c0") (latest . ((seq . 0)))))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (let ((record (techo-sync-test-record)))
      (should (plist-get record :held))
      (should (eq (plist-get record :owed) 'get))
      (should (plist-get record :stopped)))
    (cl-flet ((reads () (seq-filter (lambda (r) (and (equal (plist-get r :method) "GET")
                                                       (equal (plist-get r :url)
                                                              (techo-sync-test-node-url))))
                                    techo-sync-test-sent)))
      (should-not (reads))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (techo-sync-test-feed-starts-again techo-sync-test-m1)
      (should-not (reads))
      (should-not techo-sync-test-wire)
      (techo-sync-resume "n.org")
      (should (reads)))))

(ert-deftest techo-sync-test-backoffs-of-the-mark ()
  "A dropped answer's request, and a sync's read that decided nothing, wait.
Each goes again after the shell's backoff, not at once."
  (techo-sync-test-session
    (let ((techo-sync-backoff 30))
      (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m0
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node techo-sync-test-id 2))))
      (should-not techo-sync-test-wire)
      (should (> (plist-get (techo-sync-test-record) :retry-at) (+ (float-time) 20)))))
  (techo-sync-test-session
    (let ((techo-sync-backoff 30))
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-read-mark nil)
      (should-not techo-sync-test-wire)
      (should (techo-sync-busy-p))
      (should (> (techo-sync-test-sync :retry-at) (+ (float-time) 20))))))

(ert-deftest techo-sync-test-an-answer-the-mark-sets-aside-never-reaches-the-table ()
  "An answer showing another mark is set aside before the Note's table.
Whatever rows the table has, even none for that answer, the Note
waits for the sync, not stopped."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((techo-machine-upload
           (plist-put (copy-sequence techo-machine-upload) :rows
                      (seq-remove (lambda (row) (and (eq (nth 0 row) 'waiting)
                                                     (eq (nth 1 row) 'applied)))
                                  (plist-get techo-machine-upload :rows)))))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node techo-sync-test-id 2
                                                         '((body . "* one\n")))))))
    (let ((record (techo-sync-test-record)))
      (should-not (plist-get record :stopped))
      (should (= 1 (plist-get (plist-get record :base) :revision))))
    (should (equal (techo-sync-test-sync :suspect) techo-sync-test-m1))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-resume-asked-meanwhile-is-kept ()
  "A resume while the sync is due leaves the stall and sends nothing.
Once the sync decides, the request goes by itself."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")))
      (dotimes (_ 4)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer
                               200 '((items . []) (cursor . "c0") (latest . ((seq . 0)))))))
      (should (techo-sync-test-sync :suspect))
      (techo-sync-resume "n.org")
      (should (eq (plist-get (techo-sync-test-record) :state) 'waiting))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (techo-sync-test-read-mark techo-sync-test-m0)
      (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")
                     rid)))))

(ert-deftest techo-sync-test-the-sync-stalls-after-four-reads-with-no-mark ()
  "Four reads that show no mark stall the sync, for the person to resume.
Nothing is sent meanwhile; a resume reads again, and a read showing
another mark is a restore."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (dotimes (_ 4) (techo-sync-test-read-mark nil))
    (should-not techo-sync-test-wire)
    (should (equal (techo-sync-test-sync :stalled) "unanswered"))
    (should (techo-sync-test-logged
             "no answer to the sync's read showed the restore mark"))
    (should-not (techo-sync-busy-p))
    (techo-sync-test-save (techo-sync-test-text nil "* y\n"))
    (should-not techo-sync-test-wire)
    (should (equal (list (plist-get (techo-sync-test-record) :stopped)
                         (plist-get (techo-sync-test-record) :waiting))
                   '(nil nil)))
    (techo-sync-resume "n.org")
    (should-not (techo-sync-test-sync :stalled))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-sync :synced) techo-sync-test-m1))
    (should (plist-get (techo-sync-test-record) :held))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))

(ert-deftest techo-sync-test-a-401-to-the-syncs-read-stalls-it ()
  "A 401 to the sync's read stalls the sync at once: log in again."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should (equal (techo-sync-test-sync :stalled) "401"))
    (should (techo-sync-test-logged "log in again"))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-a-read-of-an-earlier-round-decides-nothing ()
  "A sync read sent for an earlier round decides nothing."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    ;; Another sync fell due while this read was out.
    (techo-store-put-sync techo-sync--store
                          (plist-put (techo-store-sync techo-sync--store) :round 2))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-sync :synced) techo-sync-test-m0))
    (should (techo-sync-test-sync :suspect))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-sync :synced) techo-sync-test-m1))))

(ert-deftest techo-sync-test-a-restore-holds-reads-looks-up-and-sends-again ()
  "After a restore the request is held, its node read and its ID looked up.
On the node as it was, `unknown_request' sends it again unchanged, its
ID, with the new mark."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let* ((put (techo-sync-test-request))
           (rid (techo-sync-test-header put "Techo-Request-Id")))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-read-mark techo-sync-test-m1)
      (should (plist-get (techo-sync-test-record) :held))
      (let ((get (techo-sync-test-reply
                  (techo-sync-test-marked
                   techo-sync-test-m1
                   (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1))))))
        (should (equal (list (plist-get get :method) (plist-get get :url))
                       (list "GET" (techo-sync-test-node-url)))))
      (let ((lookup (techo-sync-test-reply
                     (techo-sync-test-marked
                      techo-sync-test-m1
                      (techo-sync-test-answer 404 '((code . "unknown_request")))))))
        (should (equal (plist-get lookup :url)
                       (concat "http://techo.test/v1/requests/" rid))))
      (let ((again (techo-sync-test-request)))
        (should (equal (techo-sync-test-header again "Techo-Request-Id") rid))
        (should (equal (plist-get again :body) (plist-get put :body)))
        (should (equal (techo-sync-test-header again "If-Match") "\"1\""))
        (should (equal (techo-sync-test-header again "Techo-Mark") techo-sync-test-m1)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node techo-sync-test-id 2
                                                         '((body . "* one\n"))))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :base-mark) (plist-get record :held))
                       (list 'idle 2 techo-sync-test-m1 nil)))))))

(ert-deftest techo-sync-test-a-base-read-before-the-sync-is-held-at-its-refusal ()
  "A write from a base read before the last sync carries that base's mark.
Its `412 restored', showing the mark synced to, brings no sync: the
request is held, its node read again and its ID looked up, and on the
node as it was it goes again with the mark synced to."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let* ((put (techo-sync-test-request))
           (rid (techo-sync-test-header put "Techo-Request-Id")))
      (should (equal (techo-sync-test-header put "Techo-Mark") techo-sync-test-m0))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (should-not (techo-sync-test-sync :suspect))
      (should (plist-get (techo-sync-test-record) :held))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer
                               200 (techo-sync-test-node techo-sync-test-id 1))))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer 404 '((code . "unknown_request")))))
      (let ((again (techo-sync-test-request)))
        (should (equal (techo-sync-test-header again "Techo-Request-Id") rid))
        (should (equal (techo-sync-test-header again "Techo-Mark") techo-sync-test-m1))))))

(ert-deftest techo-sync-test-a-node-not-as-it-was-is-not-sent-again ()
  "Other text at the same revision is not the node as it was: nothing goes.
The Note is in review, `restored', for the person to decide (M2b5)."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer
                             200 (techo-sync-test-node techo-sync-test-id 1
                                                       '((body . "* theirs\n"))))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 404 '((code . "unknown_request")))))
    (should-not techo-sync-test-wire)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           (plist-get (techo-sync-review-of record) :kind))
                     '(review nil restored))))))

(defun techo-sync-test-held-put ()
  "Hold the Note's PUT after a restore and answer its node's read and lookup.
The read answers with the result of `techo-sync-test-head', the
lookup `unknown_request'."
  (techo-sync-test-synced techo-sync-test-m0)
  (techo-sync-test-created)
  (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m1
                          (techo-sync-test-echoed 412 '((code . "restored")))))
  (techo-sync-test-read-mark techo-sync-test-m1)
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m1
                          (techo-sync-test-answer 200 (techo-sync-test-head))))
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m1
                          (techo-sync-test-answer 404 '((code . "unknown_request"))))))

(defvar techo-sync-test-change nil
  "The fields, an alist, the node read after the restore has changed.")

(defun techo-sync-test-head ()
  "Return the Note's node at revision 1 with `techo-sync-test-change'."
  (techo-sync-test-node techo-sync-test-id 1 techo-sync-test-change))

(ert-deftest techo-sync-test-the-node-as-it-was-is-everything-a-read-shows ()
  "Any field a read shows, changed at the same revision, is not the node as it was.
Kind, content type, state, parent, tags, props, title or body: the
request is not sent again.  Unchanged, it is."
  (dolist (change '(((kind . "task")) ((content_type . "text/markdown"))
                    ((state . "archived"))
                    ((parent . "019ae000-0000-7000-8000-0000000000ff"))
                    ((tags . ["errands"])) ((props . ((at . "2026-12-01"))))
                    ((title . "Theirs")) ((body . "* theirs\n")) nil))
    (techo-sync-test-session
      (let ((techo-sync-test-change change))
        (techo-sync-test-held-put))
      (if change
          (should (equal (list change (techo-sync-test-puts)
                               (plist-get (techo-sync-review-of (techo-sync-test-record)) :kind))
                         (list change nil 'restored)))
        (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))))))

(defun techo-sync-test-found (rid revision node)
  "Return a lookup's 200 for RID: its change at REVISION, the node now NODE."
  (techo-sync-test-answer 200 `((seq . 9) (op . "update") (id . ,techo-sync-test-id)
                                (revision . ,revision) (created . 1) (request . ,rid)
                                (node . ,node))))

(ert-deftest techo-sync-test-a-held-write-the-backup-kept-stops-truthfully ()
  "Rule 5: a held write's lookup finds it landed, the backup kept it.
Reading that revision back is M2b's: the Note stops saying so, and a
resume says the same, never \"no answer\".  A PUT whose answer was
lost has spent its budget by then (the PUT twice, the read, the
lookup) and stalls there, as the table says; a create (its first copy
refused 503, then one lost) goes to read revision 1, which this slice
does not send."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let* ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
           (two (techo-sync-test-node techo-sync-test-id 2 '((body . "* one\n")))))
      (techo-sync-test-reply '(:error timeout))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-read-mark techo-sync-test-m1)
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-answer 200 two)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-found rid 2 two)))
      (dotimes (_ 2)
        (let ((stop (plist-get (techo-sync-test-record) :stopped)))
          (should (techo-sync-test-said "landed at revision 2.*not in this slice" stop))
          (should-not (techo-sync-test-said "no answer\\|nil" stop)))
        (should-not techo-sync-test-wire)
        (techo-sync-resume "n.org"))))
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
          (one (techo-sync-test-node techo-sync-test-id 1)))
      (techo-sync-test-reply '(:error timeout))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-read-mark techo-sync-test-m1)
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-answer 200 one)))
      ;; Its budget spent by the read, it stalls before the lookup; resumed,
      ;; the hold starts again from its read (M1r4):
      (techo-sync-resume "n.org")
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-answer 200 one)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-found rid 1 one)))
      (dotimes (_ 2)
        (let ((stop (plist-get (techo-sync-test-record) :stopped)))
          (should (techo-sync-test-said "landed at revision 1.*not in this slice" stop))
          (should-not (techo-sync-test-said "no answer\\|nil" stop)))
        (should-not techo-sync-test-wire)
        (techo-sync-resume "n.org")))))

(ert-deftest techo-sync-test-a-held-create-whose-budget-was-spent-says-so ()
  "A held create whose budget was spent before the restore says it is spent.
The create refused 503, then lost twice; the fourth request meets the
restore.  It stalls at its first read, before sending it, and a resume
reads its node."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
    (dotimes (_ 2) (techo-sync-test-reply '(:error timeout)))
    (should (= (plist-get (techo-sync-test-record) :sends) 4))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (let ((record (techo-sync-test-record)))
      (should (eq (plist-get record :state) 'stalled))
      (should (techo-sync-test-said "budget of 4 requests is spent; resume to read its node again"
                                    (plist-get record :stopped)))
      (should-not (techo-sync-test-said "no answer" (plist-get record :stopped))))
    (should-not techo-sync-test-wire)
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))

(ert-deftest techo-sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop ()
  "Resuming a held, stopped Note while the sync is stalled resumes the sync.
The Note keeps its own stop and its reason.  Its hold's node read was
answered 400, which no event names: a 5xx or a 429 is a fault, read
again (slice M2c2)."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (techo-sync-test-reply (techo-sync-test-answer 400 '((code . "invalid_request"))))
    (let ((stop (plist-get (techo-sync-test-record) :stopped)))
      (should (plist-get (techo-sync-test-record) :held))
      (should (techo-sync-test-said "no event for: 400" stop))
      (techo-store-put-sync techo-sync--store
                            (thread-first (techo-store-sync techo-sync--store)
                                          (plist-put :suspect "00000000000000a2")
                                          (plist-put :round 2)
                                          (plist-put :stalled "unanswered")))
      (techo-sync-resume "n.org")
      (should-not (techo-sync-test-sync :stalled))
      (should (equal (plist-get (techo-sync-test-record) :stopped) stop))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest))))))

(ert-deftest techo-sync-test-a-restore-holds-every-note-with-a-request-out ()
  "Two Notes with requests out at a restore, one stalled, one waiting: both are held."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (let ((other "019ae000-0000-7000-8000-000000000002"))
      (techo-sync-test-save (string-replace techo-sync-test-id other
                                            (techo-sync-test-text "Other"))
                            "m.org")
      (techo-sync-test-reply (techo-sync-test-echoed
                              201 (techo-sync-test-node other 1 '((title . "Other")))))
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (dotimes (_ 4)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
      (techo-sync-test-save (string-replace techo-sync-test-id other
                                            (techo-sync-test-text "Other" "* two\n"))
                            "m.org")
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-read-mark techo-sync-test-m1)
      (should (equal (list (plist-get (techo-sync-test-record) :held)
                           (plist-get (techo-sync-record other) :held))
                     '(t t))))))

(ert-deftest techo-sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync ()
  "A create keeps no mark per copy: its 412 `restored' showing none brings a sync."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "restored"))))
    (should (eq (techo-sync-test-sync :suspect) :unshown))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-held-lookup-asks-the-given-up-ids-first ()
  "The give-up rule before rule 5: an unsettled given-up ID is asked first.
It is asked before the own.
One an earlier build left `unknown' (an `unknown_request' to a copy
sent with no mark) is not settled: it is asked again."
  (should (equal (techo-sync--asking '(:machine upload :attempt (:rid "own")
                                                :given-up ((:rid "g1" :landed 2)
                                                           (:rid "g2" :landed nil))))
                 "g2"))
  (should (equal (techo-sync--asking '(:machine upload :attempt (:rid "own")
                                                :given-up ((:rid "g1" :landed unknown))))
                 "g1"))
  (should (equal (techo-sync--asking '(:machine upload :attempt (:rid "own")
                                                :given-up ((:rid "g1" :landed 2))))
                 "own"))
  ;; The give-up rule's settle: the one left `unknown' is still to ask,
  ;; never landed.
  (should (equal (techo-sync--settle-facts '(:machine upload :attempt (:rid "own"))
                                           '((:rid "g1" :landed unknown)) nil)
                 '(given-up-open)))
  (should (equal (techo-sync--asking '(:machine create :rid "own"
                                                :given-up ((:rid "c1" :landed nil))))
                 "c1")))

(ert-deftest techo-sync-test-a-restore-asks-every-given-up-id-anew ()
  "What the replaced database said of a given-up ID is forgotten at a restore."
  (dolist (context (list '(:event restore-learned)
                         '(:event restored :facts (base-mark-stale))))
    (should (equal (plist-get (car (techo-sync-apply-effects
                                    '(:given-up ((:rid "g1" :landed 2)
                                                 (:rid "g2" :landed unknown)))
                                    '(write-given-up) context))
                              :given-up)
                   '((:rid "g1" :landed nil) (:rid "g2" :landed nil))))))

(defun techo-sync-test-upload-save ()
  "Return the latest save of the upload specs below: a Note value."
  (list :id techo-sync-test-id :kind "note" :title "Shopping" :body "* apples\n"
        :content-type "text/org" :tags ["work"] :props nil))

(ert-deftest techo-sync-test-own-replay-past-its-revision-at-the-budget-is-spent ()
  "Our own live replay, the node written since the revision it names, budget spent.
The copy is read back next, so the spent budget is a fact: `budget-spent'.
No named trace of the models reaches it; their explorations do."
  (let* ((answer (techo-sync-test-answer
                  200 `((revision . 8) (node . ,(techo-sync-test-node techo-sync-test-id 9)))
                  "r1" '("techo-replayed" . "true")))
         (record (list :id techo-sync-test-id :machine 'upload :state 'waiting :sends 4 :live 5
                       :save (techo-sync-test-upload-save)
                       :base (list :revision 7 :tags ["work"] :body "* apples\n"
                                   :title "Shopping")
                       :attempt (list :value (techo-sync-test-upload-save) :rid "r1"
                                      :if-match 7))))
    (should (memq 'budget-spent
                  (techo-sync-facts record 'replayed
                                    (list :answer answer :token 5 :rid-sent "r1"))))))

(ert-deftest techo-sync-test-a-412-stall-resumes-with-the-heads-read ()
  "An upload that stalls at a 412 resumes with the read of the head.
No named trace of the models reaches it; their explorations do."
  (should (eq (techo-sync--stage '(:machine upload) 'precondition-failed 'waiting nil)
              'checking)))

(ert-deftest techo-sync-test-unknown-request-drops-a-given-up-id ()
  "A given-up ID's `unknown_request' is final: it never lands, and is dropped.
Every copy carried a mark (rule 2), whatever was synced since: the give-up rule
settles it, a create's or a PUT's, and the others stay to be asked in
turn.  One an earlier build left `unknown' is dropped the same way."
  (let ((left (list :synced techo-sync-test-m1 :left (list techo-sync-test-m0))))
    (cl-flet ((rest (record)
                (techo-sync--given-up record (list :event 'not-so-far :facts '(live)
                                                   :rid-sent "g1" :sync left))))
      (should (equal (rest '(:machine create
                                      :given-up ((:rid "g1" :landed nil) (:rid "g2" :landed nil))))
                     '((:rid "g2" :landed nil))))
      (should-not (rest '(:machine upload :given-up ((:rid "g1" :if-match 1 :landed nil)))))
      (should-not (rest '(:machine upload :given-up ((:rid "g1" :landed unknown))))))
    (let ((facts (techo-sync-facts
                  (list :machine 'upload :state 'looking :live 3
                        :attempt '(:rid "own" :value (:body "b\n")) :sends 1
                        :given-up '((:rid "g1" :landed nil))
                        :kept (list (list :rid "g1" :mark nil)))
                  'not-so-far
                  (list :answer (techo-sync-test-answer 404 '((code . "unknown_request")))
                        :token 3 :rid-sent "g1" :sync left))))
      (should (equal (list (and (memq 'asked facts) t) (and (memq 'given-up-none facts) t)
                           (and (memq 'given-up-open facts) t))
                     '(t t nil))))))

(ert-deftest techo-sync-test-an-answer-showing-a-mark-left-behind-is-dropped ()
  "A late answer of the database a restore replaced settles nothing.
It brings no sync either; the request goes again."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m0
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node techo-sync-test-id 2
                                                         '((body . "* one\n"))))))
      (should (= 1 (plist-get (plist-get (techo-sync-test-record) :base) :revision)))
      (should-not (techo-sync-test-sync :suspect))
      (should-not (plist-get (techo-sync-test-record) :stopped))
      (let ((again (techo-sync-test-request)))
        (should (equal (techo-sync-test-header again "Techo-Request-Id") rid))
        (should (equal (techo-sync-test-header again "Techo-Mark") techo-sync-test-m1))))))

(ert-deftest techo-sync-test-every-note-takes-the-restore ()
  "Several Notes share one sync: a restore reaches each.
A request out is held and its node read; a Note at rest is unchanged
but for its mark to be read again once the feed starts again
\(`:settle')."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (let ((other "019ae000-0000-7000-8000-000000000002"))
      (techo-sync-test-save (string-replace techo-sync-test-id other
                                            (techo-sync-test-text "Other"))
                            "m.org")
      (techo-sync-test-reply (techo-sync-test-echoed
                              201 (techo-sync-test-node other 1 '((title . "Other")))))
      (should (eq (plist-get (techo-sync-record other) :state) 'idle))
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (let ((before (techo-sync-record other)))
        (techo-sync-test-read-mark techo-sync-test-m1)
        (should (equal (techo-sync-record other) (append before '(:settle t)))))
      (should (plist-get (techo-sync-test-record) :held))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))))))

(ert-deftest techo-sync-test-a-held-create-goes-again-with-the-new-mark ()
  "A create out at a restore is held, its node read, its ID looked up.
No node and `unknown_request': the same create again, its ID, with the
new mark.  That is the fourth request of its budget, and it goes at
once.  After a first copy refused 503 the hold's answered reads spent
the budget: the Note stalls, saying so, and a resume sends it."
  (dolist (refused '(nil t))
    (techo-sync-test-session
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-save (techo-sync-test-text))
      (when refused
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (let* ((create (techo-sync-test-request))
             (rid (techo-sync-test-header create "Techo-Request-Id")))
        (techo-sync-test-reply (techo-sync-test-marked
                                techo-sync-test-m1
                                (techo-sync-test-echoed 412 '((code . "restored")))))
        (techo-sync-test-read-mark techo-sync-test-m1)
        (should (plist-get (techo-sync-test-record) :held))
        (techo-sync-test-reply (techo-sync-test-marked
                                techo-sync-test-m1
                                (techo-sync-test-answer 404 '((code . "not_found")))))
        (let ((lookup (techo-sync-test-reply
                       (techo-sync-test-marked
                        techo-sync-test-m1
                        (techo-sync-test-answer 404 '((code . "unknown_request")))))))
          (should (equal (plist-get lookup :url) (concat "http://techo.test/v1/requests/" rid))))
        (when refused
          (let ((record (techo-sync-test-record)))
            (should (equal (list (plist-get record :state) (plist-get record :stage)
                                 (plist-get record :sends) (plist-get record :stopped)
                                 techo-sync-test-wire)
                           '(stalled creating 4
                                     "its budget of 4 requests is spent; resume to try again"
                                     nil))))
          (techo-sync-resume "n.org"))
        (let ((again (techo-sync-test-request)))
          (should (equal (techo-sync-test-header again "Techo-Request-Id") rid))
          (should (equal (techo-sync-test-header again "If-None-Match") "*"))
          (should (equal (plist-get again :body) (plist-get create :body)))
          (should (equal (techo-sync-test-header again "Techo-Mark") techo-sync-test-m1)))
        (techo-sync-test-reply (techo-sync-test-marked
                                techo-sync-test-m1
                                (techo-sync-test-echoed 201 (techo-sync-test-node
                                                             techo-sync-test-id 1))))
        (should (equal (list (plist-get (techo-sync-test-record) :machine)
                             (plist-get (techo-sync-test-record) :base-mark))
                       (list 'upload techo-sync-test-m1)))))))

;;;; A hold met by anything but its own answers (M1r4)

(defun techo-sync-test-held (&optional create)
  "Hold the Note's PUT after a restore, or with CREATE its create.
A create's first copy is refused 503, so the restore meets its second
request.  Its node's read is on the wire.  Return the held request's
ID."
  (techo-sync-test-synced techo-sync-test-m0)
  (if create
      (progn (techo-sync-test-save (techo-sync-test-text))
             (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n")))
  (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (plist-get (techo-sync-test-record) :held))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    rid))

(defun techo-sync-test-hold-goes-on (rid &optional create mark)
  "Answer the rest of a hold, the node as it was, under MARK (the second).
The held request RID must go again with MARK and land; CREATE: a held
create, with no node.  A stall on the way must say so and is resumed.
Return the requests the hold sent, oldest first, as (METHOD PATH)."
  (let ((mark (or mark techo-sync-test-m1)) (sent nil) (landed nil))
    (dotimes (_ 12)
      (unless landed
        (let ((record (techo-sync-test-record)))
          (when (plist-get record :stopped)
            ;; Only a stall, for the person to see and resume: never a dead end.
            ;; Every answer here was taken, so its budget is spent, not unanswered.
            (should (eq (plist-get record :state) 'stalled))
            (should (techo-sync-test-said "budget of 4 requests is spent; resume"
                                          (plist-get record :stopped)))
            (techo-sync-resume "n.org")))
        (when techo-sync-test-wire
          (let* ((request (techo-sync-test-request))
                 (path (url-filename (url-generic-parse-url (plist-get request :url)))))
            (push (list (plist-get request :method)
                        (replace-regexp-in-string "[0-9a-f-]\\{36\\}" "ID" path))
                  sent)
            (techo-sync-test-reply
             (techo-sync-test-marked
              mark
              (cond ((equal (plist-get request :method) "PUT")
                     (setq landed request)
                     (techo-sync-test-echoed
                      (if create 201 200)
                      (techo-sync-test-node techo-sync-test-id (if create 1 2)
                                            (and (not create) '((body . "* one\n"))))))
                    ((string-search "/v1/requests/" path)
                     (techo-sync-test-answer 404 '((code . "unknown_request"))))
                    (create (techo-sync-test-answer 404 '((code . "not_found"))))
                    (t (techo-sync-test-answer
                        200 (techo-sync-test-node techo-sync-test-id 1))))))))))
    (should landed)
    (should (equal (techo-sync-test-header landed "Techo-Request-Id") rid))
    (should (equal (techo-sync-test-header landed "Techo-Mark") mark))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :machine) (plist-get record :held)
                           (plist-get record :stopped))
                     '(upload nil nil)))
      ;; At rest, or sending a save made during the hold.
      (should (memq (plist-get record :state) '(idle waiting))))
    (reverse sent)))

(defun techo-sync-test-a-hold-p (sent)
  "Return non-nil when SENT, a hold's requests, start again from its read.
The node first; only reads of it and lookups, as often as a stall's
resume starts the hold again; last the lookup and the request again."
  (and (equal (car sent) '("GET" "/v1/nodes/ID"))
       (equal (last sent 2) '(("GET" "/v1/requests/ID") ("PUT" "/v1/nodes/ID")))
       (cl-every (lambda (s) (member s '(("GET" "/v1/nodes/ID") ("GET" "/v1/requests/ID"))))
                 (butlast sent))))

(ert-deftest techo-sync-test-a-lookups-plain-404-is-a-fault ()
  "A lookup's 404 whose code is not `unknown_request' is not Techo's answer.
A proxy's 404, with another code or none, says nothing of the ID: it is
a fault, and the hold starts again from its read, as after a 503; the
held request is not taken as never landed.  The hold then goes on to
its end: the request again, as it was, under the new mark."
  (dolist (plain (list (techo-sync-test-answer 404 '((code . "not_found")))
                       (techo-sync-test-answer 404)))
    (techo-sync-test-session
      (let ((rid (techo-sync-test-held)))
        (cl-flet ((m1 (answer) (techo-sync-test-marked techo-sync-test-m1 answer)))
          (techo-sync-test-reply (m1 (techo-sync-test-answer
                                      200 (techo-sync-test-node techo-sync-test-id 1))))
          (should (equal (techo-sync-test-urls)
                         (list (concat "http://techo.test/v1/requests/" rid))))
          (techo-sync-test-reply (m1 plain))
          (let ((record (techo-sync-test-record)))
            (should (equal (list (plist-get record :held) (plist-get record :outcome)
                                 (plist-get record :stopped) (techo-sync-test-urls))
                           (list t nil nil (list (techo-sync-test-node-url))))))
          (techo-sync-test-hold-goes-on rid))))))

(ert-deftest techo-sync-test-a-timeout-in-the-hold-reads-the-node-again ()
  "A hold's read or lookup that gets no answer leaves the Note held.
The hold starts again from its read, the node read again and then its
lookup, and the request goes again: an upload's read, its lookup, a
create's read."
  (dolist (case '((upload nil) (upload lookup) (create nil)))
    (techo-sync-test-session
      (let ((rid (techo-sync-test-held (eq (car case) 'create))))
        (when (cadr case)
          (techo-sync-test-reply (techo-sync-test-marked
                                  techo-sync-test-m1
                                  (techo-sync-test-answer
                                   200 (techo-sync-test-node techo-sync-test-id 1))))
          (should (string-search "/v1/requests/" (car (techo-sync-test-urls)))))
        (techo-sync-test-reply '(:error timeout))
        (should (plist-get (techo-sync-test-record) :held))
        (should-not (plist-get (techo-sync-test-record) :stopped))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (should (techo-sync-test-a-hold-p
                 (techo-sync-test-hold-goes-on rid (eq (car case) 'create))))))))

(ert-deftest techo-sync-test-a-5xx-in-the-hold-reads-the-node-again ()
  "A 5xx to a hold's read or lookup leaves the Note held; the node is read again."
  (dolist (case '((upload nil 503) (upload lookup 500) (create nil 504)))
    (techo-sync-test-session
      (let ((rid (techo-sync-test-held (eq (car case) 'create))))
        (when (cadr case)
          (techo-sync-test-reply (techo-sync-test-marked
                                  techo-sync-test-m1
                                  (techo-sync-test-answer
                                   200 (techo-sync-test-node techo-sync-test-id 1)))))
        (techo-sync-test-reply (techo-sync-test-answer (nth 2 case) '((code . "unavailable"))))
        (should (plist-get (techo-sync-test-record) :held))
        (should-not (plist-get (techo-sync-test-record) :stopped))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (should (techo-sync-test-a-hold-p
                 (techo-sync-test-hold-goes-on rid (eq (car case) 'create))))))))

(ert-deftest techo-sync-test-a-save-in-the-hold-is-kept-and-sent-after-it ()
  "The person saves while the hold reads: the save is taken, nothing more is sent.
The held request goes again as it was, then the save after it."
  (dolist (create '(nil t))
    (techo-sync-test-session
      (let ((rid (techo-sync-test-held create)))
        (techo-sync-test-save (techo-sync-test-text "Shopping" "* one\n* more\n"))
        (should (plist-get (techo-sync-test-record) :held))
        (should-not (plist-get (techo-sync-test-record) :stopped))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid create)))
        ;; The save, after the hold: a new request, its own ID, the saved body.
        (let ((put (techo-sync-test-request)))
          (should (equal (plist-get put :method) "PUT"))
          (should-not (equal (techo-sync-test-header put "Techo-Request-Id") rid))
          (should (equal (alist-get 'body (techo-sync-test-body put)) "* one\n* more\n")))))))

(ert-deftest techo-sync-test-a-late-answer-in-the-hold-reads-the-node-again ()
  "A hold's read answered by the database a restore replaced settles nothing.
After the backoff the node is read again, and the hold goes on."
  (techo-sync-test-session
    (let ((rid (techo-sync-test-held)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m0
                              (techo-sync-test-answer 200 (techo-sync-test-node
                                                           techo-sync-test-id 2))))
      (should (plist-get (techo-sync-test-record) :held))
      (should-not (plist-get (techo-sync-test-record) :stopped))
      (techo-sync--pump)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid))))))

(ert-deftest techo-sync-test-a-resume-in-the-hold-reads-the-node-again ()
  "A held upload stopped mid-hold, then resumed, reads its node again.
Its budget spent by the hold's reads, it stalls, saying so; a 401 to
its lookup stalls it to log in again; either resume reads the node.
Stopped by the shell, a resume reads it as the timer's retry would."
  (techo-sync-test-session
    (let ((rid (techo-sync-test-held)))
      ;; The PUT and the hold's read spent two of the four; two reads more.
      (dotimes (_ 3)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :held))
                       '(stalled t)))
        (should (techo-sync-test-said "no answer after 4 requests" (plist-get record :stopped))))
      (should-not techo-sync-test-wire)
      (techo-sync-resume "n.org")
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid)))))
  (techo-sync-test-session
    (let ((rid (techo-sync-test-held)))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer 200 (techo-sync-test-node
                                                           techo-sync-test-id 1))))
      (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
      (should (techo-sync-test-said "log in again" (plist-get (techo-sync-test-record) :stopped)))
      (techo-sync-test-key-again)
      (techo-sync-resume "n.org")
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid)))))
  ;; Stopped by the shell mid-hold: it takes its read's answer and sends
  ;; nothing; a resume goes as the timer's retry does, from the read.
  (techo-sync-test-session
    (let ((rid (techo-sync-test-held)))
      (techo-sync--stop techo-sync-test-id "an error in the shell")
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer 200 (techo-sync-test-node
                                                           techo-sync-test-id 1))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'looking))
      (should-not techo-sync-test-wire)
      (dotimes (_ 2) (techo-sync-resume "n.org"))
      (should-not (plist-get (techo-sync-test-record) :stopped))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid))))))

(ert-deftest techo-sync-test-a-second-restore-in-the-hold-holds-it-again ()
  "A second restore during a hold holds the Note again, from its read.
The guide's rule 3: every read of one sync shows the same mark; if two
differ, start the sync again.  A held Note's read shows a third mark:
set aside, a sync falls due, and its read, a restore, holds the Note
again under the new mark, from its read; the hold goes on."
  (techo-sync-test-session
    (let ((rid (techo-sync-test-held)) (m2 "00000000000000a2"))
      (techo-sync-test-reply (techo-sync-test-marked
                              m2 (techo-sync-test-answer 200 (techo-sync-test-node
                                                              techo-sync-test-id 1))))
      (should (equal (techo-sync-test-sync :suspect) m2))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (techo-sync-test-read-mark m2)
      (should (equal (list (techo-sync-test-sync :synced) (techo-sync-test-sync :left))
                     (list m2 (list techo-sync-test-m0 techo-sync-test-m1))))
      (should (plist-get (techo-sync-test-record) :held))
      (should-not (plist-get (techo-sync-test-record) :stopped))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (techo-sync-test-a-hold-p (techo-sync-test-hold-goes-on rid nil m2))))))

(ert-deftest techo-sync-test-a-feed-page-waits-for-the-sync ()
  "A page showing another mark is not applied: the feed waits for the sync.
The file and the cursor stay; once the sync decides, the page is asked
again."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                     (techo-sync-test-page 2 2)))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (should (equal (techo-sync-test-bytes "n.org") bytes))
      (should (equal (techo-sync-field :cursor) "c0"))
      (should-not (techo-sync-feed-stop))
      (techo-sync-test-read-mark techo-sync-test-m0)
      (should (string-search "/v1/changes?after=c0" (plist-get (techo-sync-test-request)
                                                               :url)))))
  ;; A page of the database a restore replaced stops the feed, once.
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                   (techo-sync-test-page 2 2)))
    (should (techo-sync-test-said "replaced" (techo-sync-feed-stop)))
    (should (equal (techo-sync-field :cursor) "c0"))
    (should-not techo-sync-test-wire)))

;;;; The feed

(ert-deftest techo-sync-test-polls-a-remote-edit-into-the-closed-file ()
  "A newer revision of a clean, closed Note is read and written.
Then the cursor moves."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (let ((page (techo-sync-test-request)))
      (should (equal (plist-get page :url)
                     "http://techo.test/v1/changes?after=c0&limit=50"))
      (techo-sync-test-reply (techo-sync-test-page 2 2)))
    (let ((read (techo-sync-test-reply
                 (techo-sync-test-answer
                  200 (techo-sync-test-node techo-sync-test-id 2
                                            '((title . "Errands") (body . "* bread\n")))))))
      (should (equal (plist-get read :url)
                     (concat "http://techo.test/v1/nodes/" techo-sync-test-id))))
    (should (equal (techo-sync-test-bytes "n.org")
                   (concat ":PROPERTIES:\n:ID: " techo-sync-test-id "\n:TECHO_KIND: note\n"
                           ":TECHO_CONTENT_TYPE: text/org\n:TECHO_TAGS: []\n:END:\n"
                           "#+title: Errands\n* bread\n")))
    (should (= (plist-get (plist-get (techo-sync-test-record) :base) :revision) 2))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)) '("c1" 1)))
    (should-not (techo-sync-pending-p (techo-sync-test-record)))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-a-remote-body-without-a-newline-sends-nothing ()
  "A server value that only normalises differently sends nothing back.
A body with no final newline and a title with spaces at its ends are
written in Org's form."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 2 2))
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (techo-sync-test-node
                                 techo-sync-test-id 2
                                 '((title . " Errands ") (body . "* apples\n* pears")))))
    (should (string-suffix-p "#+title: Errands\n* apples\n* pears\n"
                             (techo-sync-test-bytes "n.org")))
    (should-not (techo-sync-pending-p (techo-sync-test-record)))
    (should-not (techo-sync-test-puts))
    ;; Saved again unchanged: still nothing to send.
    (techo-sync-test-save (techo-sync-test-bytes "n.org"))
    (should-not (techo-sync-test-puts))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-any-error-in-a-page-stops-the-feed-once ()
  "An error the feed does not expect stops it once; nothing loops."
  (techo-sync-test-session
    (techo-sync-test-created)
    (cl-letf (((symbol-function 'techo-note-inject)
               (lambda (&rest _) (error "Something unexpected"))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      ;; A new body, so the read goes the write's way (M2d1: a read that
      ;; changes nothing but the revision writes nothing).
      (techo-sync-test-reply (techo-sync-test-read-answer)))
    (should (techo-sync-test-said "Something unexpected" (techo-sync-feed-stop)))
    (should (= 1 (cl-count-if (lambda (l) (techo-sync-test-said "the feed stopped"
                                                                (nth 2 l)))
                              techo-sync-log)))
    (should-not techo-sync-test-wire)
    (should-not (techo-sync-busy-p))))

(ert-deftest techo-sync-test-a-failed-write-moves-no-base ()
  "A write refused before its rename (a hard link) leaves the Note behind.
Neither base nor agreement moves.  Its intent stays till the next poll,
which finds the file as it was and retires it (L4), then reads the
Note again.  Since M1c2 a hard link holds the Note back before the
write; that check is stubbed to find nothing, so the write's own
refusal is what holds it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (add-name-to-file "n.org" "other-name.org")
    (let ((before (techo-sync-test-record)))
      (cl-letf (((symbol-function 'techo-note-blocked) #'ignore))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (techo-sync-test-reply (techo-sync-test-answer
                                200 (techo-sync-test-node techo-sync-test-id 2
                                                          '((body . "* bread\n"))))))
      (should (techo-sync-test-said "\\`the write of n.org failed"
                                    (techo-sync-test-behind :why)))
      (should-not (techo-sync-feed-stop))
      (should (equal (techo-sync-test-without
                      :behind (techo-sync-test-without :intent (techo-sync-test-record)))
                     before))
      (should (plist-get (techo-sync-test-record) :intent))
      (delete-file "other-name.org")
      (techo-sync-poll)
      (should (equal (techo-sync-test-without :behind (techo-sync-test-record))
                     (append before '(:intent nil))))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))))))

;;;; Write intents (M1c1)

(defun techo-sync-test-read-answer ()
  "Return the answer to the node read: the Note at revision 2, its body new."
  (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2
                                                    '((body . "* bread\n")))))

(defun techo-sync-test-hash (text)
  "Return the hash of TEXT's UTF-8 bytes, as in a record."
  (secure-hash 'sha256 (encode-coding-string text 'utf-8-unix)))

(defun techo-sync-test-synced-paths ()
  "Return what a sync of the Note's file and its directory is handed."
  (let ((file (file-truename "n.org")))
    (list file (file-name-directory file))))

(ert-deftest techo-sync-test-a-write-is-intended-in-a-commit-before-it ()
  "The worker's write is intended in a commit of its own, before it.
At the write, the record holds the intent: the file's hash as read,
which is the hash agreed, the hash of the bytes written, and the node
that becomes the base.  The acknowledgement clears it, and agrees the
bytes written."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-synced techo-sync-test-m0)
    (let ((before (techo-sync-test-record)) (seen nil)
          (real (symbol-function 'techo-note-write)))
      ;; The stub records; the spec asserts after (the feed keeps every error).
      (cl-letf (((symbol-function 'techo-note-write)
                 (lambda (file text &optional expected)
                   (push (list (plist-get (techo-sync-test-record) :intent)
                               (plist-get (techo-note-read file) :hash)
                               (techo-sync-test-hash text))
                         seen)
                   (funcall real file text expected))))
        (techo-sync-poll)
        (techo-sync-test-reply
         (techo-sync-test-marked techo-sync-test-m0 (techo-sync-test-page 2 2)))
        (techo-sync-test-reply
         (techo-sync-test-marked techo-sync-test-m0 (techo-sync-test-read-answer))))
      (should (= (length seen) 1))
      (let ((intent (nth 0 (car seen))) (after (techo-sync-test-record)))
        (should (equal (list (plist-get intent :before) (nth 1 (car seen))
                             (plist-get intent :after)
                             (plist-get (plist-get intent :node) :revision)
                             (plist-get (plist-get intent :node) :body)
                             (plist-get intent :mark))
                       (list (plist-get before :agreed-hash) (plist-get before :agreed-hash)
                             (nth 2 (car seen)) 2 "* bread\n"
                             techo-sync-test-m0)))
        (should (equal (list (plist-get after :intent) (plist-get after :agreed-hash)
                             (plist-get after :hash) (plist-get after :base))
                       (list nil (plist-get intent :after) (plist-get intent :after)
                             (plist-get intent :node))))
        (should (equal (plist-get intent :after)
                       (techo-sync-test-hash (techo-sync-test-bytes "n.org"))))))))

(ert-deftest techo-sync-test-a-failed-sync-after-the-rename-is-not-agreed ()
  "A sync that fails after the rename leaves the write intended, not agreed.
The file holds the server's text; the base and the agreement stay, and
the Note is behind, saying so; the cursor moves on.  The next poll
syncs the file and its directory and acknowledges the write before
anything is asked, which settles the Note: no read of it comes before
the page."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((before (techo-sync-test-record)) (synced nil)
          (keys '(:base :base-mark :save :agreed :hash :agreed-hash)))
      (let ((techo-note-sync-function
             (lambda (_) (signal 'techo-note-write-failed '(sync)))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (techo-sync-test-reply (techo-sync-test-read-answer)))
      (should (string-search "bread" (techo-sync-test-bytes "n.org")))
      (should (equal (mapcar (lambda (key) (plist-get (techo-sync-test-record) key)) keys)
                     (mapcar (lambda (key) (plist-get before key)) keys)))
      (should (equal (plist-get (plist-get (techo-sync-test-record) :intent) :after)
                     (techo-sync-test-hash (techo-sync-test-bytes "n.org"))))
      (should (equal (techo-sync-test-behind)
                     '(:revision 2 :why "n.org holds the server's version, but its sync \
failed: the next poll tries again")))
      (should (equal (list (techo-sync-feed-stop) (techo-sync-field :cursor)) '(nil "c1")))
      (should-not techo-sync-test-wire)
      (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
        (techo-sync-poll)
        (should (equal synced (list (techo-sync-test-synced-paths))))
        (let ((record (techo-sync-test-record)))
          (should (equal (list (plist-get record :intent)
                               (plist-get (plist-get record :base) :revision)
                               (plist-get record :agreed-hash)
                               (plist-get record :behind))
                         (list nil 2 (techo-sync-test-hash (techo-sync-test-bytes "n.org"))
                               nil))))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c1"))))
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (should-not (techo-sync-feed-stop))
        (should (equal (techo-sync-field :cursor) "c1"))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-one-notes-recovery-failing-leaves-the-others ()
  "One Note's recovery that fails is logged; the next Note's is still decided.
The Note, first in the store's order, cannot be read: its intent stays.
The other Note's intent, its file as it was, is retired."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-other-text) "o.org")
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-other-id 1)))
    (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
      (let ((record (techo-sync-record id)))
        (techo-store-put-record techo-sync--store id
                                (plist-put record :intent
                                           (list :before (plist-get record :agreed-hash)
                                                 :after "0" :node nil)))))
    (let ((real (symbol-function 'techo-note-read)) (escaped nil))
      (cl-letf (((symbol-function 'techo-note-read)
                 (lambda (file)
                   (if (equal (file-name-nondirectory file) "n.org")
                       (error "Unreadable")
                     (funcall real file)))))
        (setq escaped (condition-case problem (progn (techo-sync-poll) nil)
                        (error problem))))
      (should (equal (list escaped
                           (and (plist-get (techo-sync-test-record) :intent) t)
                           (plist-get (techo-sync-record techo-sync-test-other-id) :intent))
                     '(nil t nil)))
      (should (techo-sync-test-logged "\\`n\\.org: the write of the server's version into \
it was not decided: Unreadable")))))

(ert-deftest techo-sync-test-a-poll-during-a-page-is-kept ()
  "A poll while the feed reads a node is kept for when the page ends.
The page goes on and its cursor is kept."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 2 2))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (techo-sync-test-node techo-sync-test-id 2
                                                      '((body . "* bread\n")))))
    (should (equal (techo-sync-field :cursor) "c1"))
    (should (string-search "/v1/changes?after=c1" (plist-get (techo-sync-test-request)
                                                            :url)))))

;;;; Starting again (M2a2): the shell

(defun techo-sync-test-expired ()
  "Return the page's answer to a cursor no longer good: a 410 `cursor_expired'."
  (techo-sync-test-answer 410 '((code . "cursor_expired"))))

(defun techo-sync-test-latest-answer (cursor &optional seq)
  "Return the feed's end as `latest' answers: CURSOR at SEQ, 7 by default."
  (techo-sync-test-answer 200 `((cursor . ,cursor) (seq . ,(or seq 7)))))

(defun techo-sync-test-m0-node (revision &optional body)
  "Return the answer to the Note's read under m0: REVISION, with BODY."
  (techo-sync-test-marked techo-sync-test-m0
                          (techo-sync-test-answer
                           200 (techo-sync-test-node techo-sync-test-id revision
                                                     (and body `((body . ,body)))))))

(defun techo-sync-test-kinds-to-settle ()
  "Put a record of each kind in the store beside n.org, at rest on revision 1.
Each is n.org's record with the changes of its kind, and an ID of its
own after n.org's.  Return an alist of (KIND . ID)."
  (let ((template (techo-sync-test-record)) (made nil) (n 9))
    (dolist (kind `((gone :gone "deleted") (stopped :stopped "a stand-in stop")
                    (refused :state refused :given-up ((:rid "g" :landed nil)))
                    (review :review (:revision 1 :words "a stand-in review"))
                    (out :state waiting :attempt (:rid "r") :in-flight 7)
                    (create :machine create :state creating :in-flight 8)))
      (let ((id (format "019ae000-0000-7000-8000-0000000000%02d" (cl-incf n)))
            (record (copy-sequence template)))
        (cl-loop for (key value) on (cdr kind) by #'cddr
                 do (setq record (plist-put record key value)))
        (techo-store-put-record techo-sync--store id (plist-put record :id id))
        (push (cons (car kind) id) made)))
    (nreverse made)))

(ert-deftest techo-sync-test-starting-again-marks-each-note-at-rest-to-settle ()
  "A 410 starts again: one commit, no cursor, each Note at rest to settle.
Every upload record with no write out gets `:settle' and loses
`:behind' (a read's `:tried' with it): at rest, gone, stopped, refused
or in review.  A gone or stopped mark stays for its read to decide.  A
record with a write out, and a create, are not touched.  Then the feed
asks `latest'."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :behind
                                       '(:revision 2 :why "a stand-in" :tried 2)))
    (let* ((kinds (techo-sync-test-kinds-to-settle))
           (before (mapcar (lambda (id) (cons id (techo-sync-record id)))
                           (techo-store-ids techo-sync--store))))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))
      (techo-sync-test-reply (techo-sync-test-expired))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq) (techo-sync-feed-stop))
                     '(nil nil nil)))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (should (equal (plist-get (techo-sync-test-record) :behind) nil))
      (dolist (entry before)
        (let* ((id (car entry)) (kind (or (car (rassoc id kinds)) 'at-rest))
               (was (cdr entry))
               (settled (plist-put (if (plist-member was :behind)
                                       (plist-put (copy-sequence was) :behind nil)
                                     (copy-sequence was))
                                   :settle t)))
          (should (equal (list kind (techo-sync-record id))
                         (list kind (if (memq kind '(out create)) was settled)))))))))

(ert-deftest techo-sync-test-a-start-again-cut-short-changes-nothing ()
  "Starting again is one commit: cut short, it leaves the cursor and records.
An error writing the fourth record stops the feed, saying so."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-kinds-to-settle)
    (let ((before (mapcar #'techo-sync-record (techo-store-ids techo-sync--store)))
          (real (symbol-function 'techo-store-put-record)) (puts 0))
      (techo-sync-poll)
      (cl-letf (((symbol-function 'techo-store-put-record)
                 (lambda (store id record)
                   (when (= (cl-incf puts) 4) (error "A stand-in failure"))
                   (funcall real store id record))))
        (techo-sync-test-reply (techo-sync-test-expired)))
      (should (= puts 4))
      (should (techo-sync-test-said "A stand-in failure" (techo-sync-feed-stop)))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)
                           (mapcar #'techo-sync-record (techo-store-ids techo-sync--store)))
                     (list "c0" 0 before))))))

(defun techo-sync-test-sent-urls ()
  "Return the URLs of every request the fake took, oldest first, its query dropped."
  (mapcar (lambda (r) (car (split-string (plist-get r :url) "&"))) techo-sync-test-sent))

(ert-deftest techo-sync-test-a-410-starts-again-latest-the-reads-then-the-page ()
  "A 410 starts the feed again: `latest', each Note's read, then the page.
The cursor `latest' gives is kept, in an event, with no seq; the Note
as it was is confirmed, its file unchanged; the page is asked after
that cursor, and the feed goes on."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-expired))
      (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
      (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)) '("c5" nil)))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-m0-node 1))
      (should-not (plist-get (techo-sync-test-record) :settle))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
      (techo-sync-test-reply (techo-sync-test-empty-page 5))
      (should (equal (techo-sync-test-sent-urls)
                     (list (concat "http://techo.test/v1/nodes/" techo-sync-test-id)
                           "http://techo.test/v1/changes?after=c0" techo-sync-test-latest
                           (techo-sync-test-node-url) "http://techo.test/v1/changes?after=c5")))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-feed-stop) techo-sync-test-wire
                           (techo-sync-test-bytes "n.org") (techo-sync-busy-p))
                     (list "c5" nil nil bytes nil))))))

(ert-deftest techo-sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed ()
  "A 410 to the first page from the cursor `latest' gave, same mark, stops.
The feed does not start again in a loop: `latest' is asked once, and
the cursor it gave stays."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (techo-sync-test-reply (techo-sync-test-expired))
    (should (techo-sync-test-said "\\`410 cursor_expired" (techo-sync-feed-stop)))
    (should (equal (list (techo-sync-field :cursor) techo-sync-test-wire
                         (seq-count (lambda (url) (equal url techo-sync-test-latest))
                                    (techo-sync-test-sent-urls)))
                   '("c5" nil 1)))))

(ert-deftest techo-sync-test-a-note-changed-since-takes-it-as-the-feed-would ()
  "After a 410 under the same mark, a newer revision is applied as an item's.
Written, the Note is settled.  With unsaved edits in a buffer, it is
behind at that revision as the feed leaves a Note, and settled: no
longer read again as since the feed started again."
  (dolist (open '(nil t))
    (techo-sync-test-session
      (techo-sync-test-created)
      (let ((buffer (and open (techo-sync-test-edited "n.org"))))
        (unwind-protect
            (progn
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-expired))
              (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
              (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                   (techo-sync-test-read-answer))))
          (when buffer (techo-sync-test-kill buffer))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list open (plist-get record :settle)
                             (plist-get (plist-get record :base) :revision)
                             (techo-sync-test-behind :revision)
                             (and (string-search "bread" (techo-sync-test-bytes "n.org")) t))
                       (list open nil (if open 1 2) (and open 2) (not open))))))))

(ert-deftest techo-sync-test-a-restore-shown-by-latest-starts-again-once-more ()
  "A `latest' that shows another mark is set aside: the sync learns the restore.
The feed starts again once more, its `latest' asked again; the Note is
read under the new mark, and confirmed."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c5" 5)))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-test-sync :suspect))
                   (list nil techo-sync-test-m1)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c6" 6)))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c6"))))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (plist-get (techo-sync-test-record) :base-mark))
                   (list nil techo-sync-test-m1)))))

(defun techo-sync-test-restore-due ()
  "Make the sync due on the mark m1, as an answer showing it would; read it."
  (techo-store-put-sync techo-sync--store
                        (thread-first (techo-store-sync techo-sync--store)
                                      (plist-put :suspect techo-sync-test-m1)
                                      (plist-put :round 1)))
  (techo-sync-push)
  (should (equal (techo-sync-test-urls) (list techo-sync-test-latest))))

(ert-deftest techo-sync-test-a-restore-learnt-starts-the-feed-again ()
  "A restore the sync learns starts the feed again, in the sync's own event.
The old cursor is never sent again, though a server would answer it:
the next poll asks `latest' first, then reads the Note, then the page."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-restore-due)
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)
                         (plist-get (techo-sync-test-record) :settle) techo-sync-test-wire)
                   '(nil nil t nil)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c5")))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (should-not (member "http://techo.test/v1/changes?after=c0" (techo-sync-test-sent-urls)))))

(ert-deftest techo-sync-test-a-410-showing-a-new-mark-starts-again-once ()
  "A 410 showing another mark is set aside: the sync's read, then one start again.
The sync learns the restore; the feed asks `latest' once, reads the
Note, and asks the page after the new cursor."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-expired)))
    (should (equal (techo-sync-field :cursor) "c0"))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c5")))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 7)))
    (should (equal (cdr (techo-sync-test-sent-urls))
                   (list "http://techo.test/v1/changes?after=c0" techo-sync-test-latest
                         techo-sync-test-latest (techo-sync-test-node-url)
                         "http://techo.test/v1/changes?after=c5")))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq) (techo-sync-feed-stop)
                         techo-sync-test-wire (plist-get (techo-sync-test-record) :base-mark)
                         (plist-get (techo-sync-test-record) :settle))
                   (list "c5" nil nil nil techo-sync-test-m1 nil)))))

(defun techo-sync-test-settled-by (answer &optional before)
  "Start the feed again after a restore to m1; answer the Note's read with ANSWER.
The Note was created, then replaced: it rests on revision 2, its body
\"* one\", read under m0.  BEFORE, when given, is called before the
poll.  The page after the new cursor, c5, is then on the wire."
  (techo-sync-test-created)
  (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
  (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                      techo-sync-test-id 2 '((body . "* one\n")))))
  (techo-sync-test-restore-due)
  (techo-sync-test-read-mark techo-sync-test-m1)
  (when before (funcall before))
  (techo-sync-poll)
  (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                 (techo-sync-test-latest-answer "c5" 5)))
  (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
  (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 answer))
  (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5")))))

(defun techo-sync-test-backup-node ()
  "Return the Note as the backup has it: revision 1, its first body."
  (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1)))

(ert-deftest techo-sync-test-a-note-as-it-was-is-confirmed-and-sends-the-new-mark ()
  "A Note whose read is its base as it was is confirmed: nothing is written.
Its base stands, now read under the new mark, so its next PUT carries
that mark and is not held."
  (techo-sync-test-session
    (let ((bytes nil))
      (techo-sync-test-settled-by (techo-sync-test-answer 200 (techo-sync-test-node
                                                               techo-sync-test-id 2
                                                               '((body . "* one\n"))))
                                  (lambda () (setq bytes (techo-sync-test-bytes "n.org"))))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 5)))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :settle)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :base-mark) (plist-get record :review))
                       (list bytes nil 2 techo-sync-test-m1 nil))))
      (techo-sync-test-save (techo-sync-test-text nil "* two\n"))
      (let ((put (techo-sync-test-request)))
        (should (equal (list (plist-get put :method) (techo-sync-test-header put "Techo-Mark")
                             (techo-sync-test-header put "If-Match"))
                       (list "PUT" techo-sync-test-m1 "\"2\"")))))))

(ert-deftest techo-sync-test-a-note-the-restore-changed-with-no-edit-is-taken ()
  "A Note the restore took back, with no local edit, takes the server's version.
Its file holds the backup's text, its base that revision under the new
mark, and the person is told the revision lost, once."
  (techo-sync-test-session
    (techo-sync-test-settled-by (techo-sync-test-backup-node))
    (let ((record (techo-sync-test-record)))
      (should (string-suffix-p "#+title: Shopping\n* apples\n" (techo-sync-test-bytes "n.org")))
      (should (equal (list (plist-get record :settle) (plist-get (plist-get record :base) :revision)
                           (plist-get record :base-mark) (plist-get record :review)
                           (techo-sync-pending-p record))
                     (list nil 1 techo-sync-test-m1 nil nil)))
      (should (= 1 (techo-sync-test-told "\\`n\\.org: the server no longer holds revision 2, \
which the Note held; its file now holds the server's revision 1\\'"))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 5)))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-a-note-the-restore-changed-with-an-edit-is-in-review ()
  "A Note the restore took back, its file changed, is in review: no write.
The file keeps its bytes, and the person is told.  Its items fall
behind, saying so.  A save is taken into the record and sends nothing;
a resume repeats the reason, carries nothing on, and sends nothing."
  (techo-sync-test-session
    (let ((theirs (techo-sync-test-text nil "* theirs\n")))
      (techo-sync-test-settled-by (techo-sync-test-backup-node)
                                  (lambda () (with-temp-file "n.org" (insert theirs))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :settle)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :base-mark)
                             (plist-get (plist-get record :review) :revision))
                       (list theirs nil 2 techo-sync-test-m0 1)))
        (should (= 1 (techo-sync-test-told "\\`n\\.org is in review: n\\.org changed on disk \
since revision 2"))))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-items (techo-sync-test-item 6 techo-sync-test-id 3))))
      (should (techo-sync-test-said "\\`the Note is in review: " (techo-sync-test-behind :why)))
      (should (techo-sync-test-said "\\`in review, revision 1: " (techo-sync-behind "n.org")))
      (should-not techo-sync-test-wire)
      (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
      (should (equal (list techo-sync-test-wire
                           (plist-get (plist-get (techo-sync-test-record) :save) :body))
                     '(nil "* mine\n")))
      (techo-sync-resume "n.org")
      (should (plist-get (techo-sync-test-record) :review))
      (should (techo-sync-test-logged "\\`n\\.org stays in review: n\\.org changed on disk"))
      (should-not techo-sync-test-wire)
      (should-not (techo-sync-busy-p)))))

(ert-deftest techo-sync-test-a-note-whose-read-answers-404-is-gone-and-settled ()
  "A Note made after the backup reads a 404: gone on the server, settled, its file kept."
  (techo-sync-test-session
    (let ((bytes nil))
      (techo-sync-test-settled-by (techo-sync-test-answer 404 '((code . "not_found")))
                                  (lambda () (setq bytes (techo-sync-test-bytes "n.org"))))
      (should (equal (list (plist-get (techo-sync-test-record) :settle)
                           (and (techo-sync-test-said "404" (plist-get (techo-sync-test-record) :gone))
                                t)
                           (techo-sync-test-bytes "n.org"))
                     (list nil t bytes))))))

(ert-deftest techo-sync-test-a-note-to-take-whose-write-is-held-is-read-again ()
  "A read to take whose write is held leaves the Note behind, still to settle.
With unsaved edits in a buffer, n.org keeps its file, its revision
waiting, and the person is told it is not yet taken.  The next poll
reads it again, while the buffer is open: held again.  Closed, the
next poll reads it again and takes it."
  (techo-sync-test-session
    (let ((buffer nil))
      (unwind-protect
          (progn
            (techo-sync-test-settled-by (techo-sync-test-backup-node)
                                        (lambda () (setq buffer (techo-sync-test-edited "n.org"))))
            (should (equal (list (plist-get (techo-sync-test-record) :settle)
                                 (techo-sync-test-behind :revision)
                                 (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                           '(read 1 2)))
            (should (techo-sync-test-said "\\`read again since the feed started again, not yet \
taken: n\\.org has unsaved edits in a buffer" (techo-sync-behind "n.org")))
            (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                           (techo-sync-test-empty-page 5)))
            (techo-sync-poll)
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
            (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                           (techo-sync-test-backup-node)))
            (should (equal (list (plist-get (techo-sync-test-record) :settle)
                                 (techo-sync-test-urls))
                           (list 'read (list (techo-sync-test-page-url "c5")))))
            (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                           (techo-sync-test-empty-page 5))))
        (techo-sync-test-kill buffer))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-backup-node)))
      (should (string-suffix-p "* apples\n" (techo-sync-test-bytes "n.org")))
      (should (equal (list (plist-get (techo-sync-test-record) :settle) (techo-sync-test-behind)
                           (plist-get (techo-sync-test-record) :base-mark))
                     (list nil nil techo-sync-test-m1))))))

(ert-deftest techo-sync-test-a-settle-take-goes-into-an-open-buffer ()
  "A Note the restore took back, open in one unmodified buffer, takes it there too.
The file and the buffer hold the backup's text, the buffer not
modified, marked saved, with nothing to undo; the Note is settled
under the new mark."
  (techo-sync-test-session
    (let ((buffer nil))
      (unwind-protect
          (progn
            (techo-sync-test-settled-by (techo-sync-test-backup-node)
                                        (lambda () (setq buffer (find-file-noselect "n.org"))))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state "* apples\n") '(t t nil t nil))))
            (should (equal (list (plist-get (techo-sync-test-record) :settle)
                                 (techo-sync-test-behind)
                                 (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                                 (plist-get (techo-sync-test-record) :base-mark))
                           (list nil nil 1 techo-sync-test-m1))))
        (when buffer (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-a-stopped-note-to-settle-is-read-once-resumed ()
  "A stopped Note to settle is not read: it falls behind, its read owed.
Resumed, the next poll reads it, though its file changed on disk: a
confirmation needs no write, and its base stands."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-stand-in-stop)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (should (equal (techo-sync-behind "n.org")
                   "to read again since the feed started again: the Note is stopped"))
    (techo-sync-test-reply (techo-sync-test-empty-page 5))
    (let ((theirs (techo-sync-test-text nil "* theirs\n")))
      (with-temp-file "n.org" (insert theirs))
      (techo-sync-resume "n.org")
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-m0-node 1))
      (should (equal (list (plist-get (techo-sync-test-record) :settle)
                           (plist-get (techo-sync-test-record) :review)
                           (techo-sync-test-bytes "n.org"))
                     (list nil nil theirs))))))

;; Round 2 of M2a2 (the review): a write from a base in doubt waits for
;; its read; a write not acknowledged holds the read; the loop guard
;; stays; a read showing no mark settles nothing.

(ert-deftest techo-sync-test-a-note-to-settle-sends-its-edit-only-after-its-read ()
  "A Note to settle sends no write before its read settles it.
Its save, made while `latest' is out, waits; the read goes first, and
shows the base as it was: confirmed.  Then the PUT goes, under the mark
the read showed."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (should-not (techo-sync-test-puts))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (let ((put (techo-sync-test-request)))
      (should (equal (list (plist-get put :method) (techo-sync-test-header put "If-Match")
                           (techo-sync-test-header put "Techo-Mark")
                           (alist-get 'body (techo-sync-test-body put))
                           (plist-get (techo-sync-test-record) :settle))
                     (list "PUT" "\"1\"" techo-sync-test-m0 "* mine\n" nil))))))

(ert-deftest techo-sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read ()
  "A Note to take, its write held, sends no edit: its next read reviews it.
After a 410 under the same mark, the read shows other text at the
Note's revision (a database put back by hand): to take, but the file
has unsaved edits in a buffer.  Closed, a save sends nothing.  The
next poll reads the Note again, though it has a local edit, and puts
it in review: nothing is sent, and the file keeps the edit."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-expired))
            (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
            (techo-sync-test-reply (techo-sync-test-m0-node 1 "* theirs\n"))
            (should (eq (plist-get (techo-sync-test-record) :settle) 'read))
            (techo-sync-test-reply (techo-sync-test-empty-page 5)))
        (techo-sync-test-kill buffer)))
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (should-not techo-sync-test-wire)
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-m0-node 1 "* theirs\n"))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :settle)
                           (plist-get (plist-get record :review) :revision)
                           (techo-sync-test-urls))
                     (list nil 1 (list (techo-sync-test-page-url "c5")))))
      (should (string-suffix-p "* mine\n" (techo-sync-test-bytes "n.org")))
      (should-not (techo-sync-test-puts)))))

(ert-deftest techo-sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged ()
  "A Note to settle is not read while a write into its file is not acknowledged.
The write, of a node read under m0, waits on a directory sync that
failed.  A restore learnt, the feed starts again and passes over the
Note's read, saying why.  The next poll acknowledges the write first,
its base that node under m0, and the Note is still to settle: its read
then takes the backup's version."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2 1 2))
      (techo-sync-test-reply (techo-sync-test-read-answer)))
    (should (plist-get (techo-sync-test-record) :intent))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 2)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c5" 5)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (should (eq (plist-get (techo-sync-test-record) :settle) t))
    (should (techo-sync-test-said "not acknowledged yet" (techo-sync-test-behind :why)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 5)))
    (techo-sync-poll)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :intent) (plist-get (plist-get record :base) :revision)
                           (plist-get record :base-mark) (plist-get record :settle))
                     (list nil 2 techo-sync-test-m0 t))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-backup-node)))
    (should (string-suffix-p "* apples\n" (techo-sync-test-bytes "n.org")))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :settle) (plist-get (plist-get record :base) :revision)
                           (plist-get record :base-mark))
                     (list nil 1 techo-sync-test-m1))))))

(ert-deftest techo-sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again ()
  "A write its recovery acknowledges under a mark no longer synced is read again.
The write's node was read under m0, the client is synced to m1 since,
and the Note is not marked to settle.  The recovery makes that node
the base, under m0, and marks the Note to settle: the poll reads it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((text (techo-sync-test-text nil "* bread\n")) (record (techo-sync-test-record)))
      (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil "n.org" nil 'silent))
      (techo-store-put-record
       techo-sync--store techo-sync-test-id
       (plist-put record :intent
                  (list :before (plist-get record :agreed-hash) :after (techo-sync-test-hash text)
                        :node (techo-sync--node (techo-sync-test-node techo-sync-test-id 2
                                                                      '((body . "* bread\n"))))
                        :mark techo-sync-test-m0))))
    (techo-sync-test-synced techo-sync-test-m1 (list techo-sync-test-m0))
    (techo-sync-poll)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :intent) (plist-get (plist-get record :base) :revision)
                           (plist-get record :base-mark) (plist-get record :settle))
                     (list nil 2 techo-sync-test-m0 t))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))

(ert-deftest techo-sync-test-the-loop-guard-stays-till-a-page-is-applied ()
  "The loop guard's stop keeps the cursor `latest' gave: the timer's polls stop.
Over three ticks `latest' is asked once and the Note read once: each
410 to that cursor stops the feed again, with no start again, and the
words say how to start it.  A poll the person runs starts it again, in
M2c3: the guard keeps the timer from a loop, not the person."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-poll-every 60)
    (techo-sync-test-tick)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (techo-sync-test-reply (techo-sync-test-expired))
    (dotimes (_ 2)
      (should (equal (techo-sync-feed-stop)
                     "410 cursor_expired to the cursor the server just gave, its mark \
unchanged: the feed stops rather than start again in a loop; run M-x techo-sync-poll to \
start again"))
      (techo-sync-test-tick)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
      (techo-sync-test-reply (techo-sync-test-expired)))
    (should (techo-sync-test-said "\\`410 cursor_expired to the cursor" (techo-sync-feed-stop)))
    (should (equal (list (seq-count (lambda (url) (equal url techo-sync-test-latest))
                                    (techo-sync-test-sent-urls))
                         (seq-count (lambda (url) (equal url (techo-sync-test-node-url)))
                                    (techo-sync-test-sent-urls))
                         (techo-sync-field :cursor) techo-sync-test-wire)
                   ;; The create's PUT has the node's URL too.
                   '(1 2 "c5" nil)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (techo-sync-test-reply (techo-sync-test-expired))
    (should (equal (list (techo-sync-feed-stop) (techo-sync-test-urls))
                   (list nil (list techo-sync-test-latest))))))

(ert-deftest techo-sync-test-a-refused-note-to-settle-is-read-and-in-review ()
  "A Note to settle with a local edit, refused, is read all the same: in review.
A local edit holds no read: only a stop, two files or a write not
acknowledged do.  The state is put by hand: a stand-in for a refusal."
  (techo-sync-test-session
    (techo-sync-test-settled-by (techo-sync-test-backup-node)
                                (lambda ()
                                  (techo-store-put-record
                                   techo-sync--store techo-sync-test-id
                                   (plist-put (techo-sync-test-record) :state 'refused))))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (plist-get (plist-get (techo-sync-test-record) :review) :revision))
                   '(nil 1)))))

(ert-deftest techo-sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more ()
  "A Note gone and to settle whose read shows its base as it was is gone no more.
Its read decides the mark: the node is on the server."
  (techo-sync-test-session
    (techo-sync-test-settled-by (techo-sync-test-answer 200 (techo-sync-test-node
                                                             techo-sync-test-id 2
                                                             '((body . "* one\n"))))
                                (lambda ()
                                  (techo-store-put-record
                                   techo-sync--store techo-sync-test-id
                                   (plist-put (techo-sync-test-record) :gone "deleted"))))
    (should (equal (list (plist-get (techo-sync-test-record) :gone)
                         (plist-get (techo-sync-test-record) :settle)
                         (plist-get (techo-sync-test-record) :base-mark))
                   (list nil nil techo-sync-test-m1)))))

(ert-deftest techo-sync-test-a-latest-with-no-cursor-ends-the-feeds-turn ()
  "A `latest' answered 503 ends the feed's turn: nothing more till a poll.
The cursor stays none, and the feed is not stopped; the next poll asks
`latest' again."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
    (should (equal (list techo-sync-test-wire (techo-sync-busy-p) (techo-sync-feed-stop)
                         (techo-sync-field :cursor))
                   '(nil nil nil nil)))
    (should (techo-sync-test-logged "\\`the feed's start got no cursor (503 unavailable)"))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-settle-read-showing-no-mark-settles-nothing ()
  "A read to settle whose answer shows no mark settles nothing.
A proxy may strip the mark.
As it was or not, the Note stays to settle, its base, its mark and its
file as they were, and the person is told; the page is asked."
  (dolist (node (list (techo-sync-test-node techo-sync-test-id 1)
                      (techo-sync-test-node techo-sync-test-id 1 '((body . "* theirs\n")))))
    (techo-sync-test-session
      (techo-sync-test-created)
      (let ((before (techo-sync-test-record)) (bytes (techo-sync-test-bytes "n.org")))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-expired))
        (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
        (techo-sync-test-reply (techo-sync-test-answer 200 node))
        (should (equal (list (techo-sync-test-urls) (techo-sync-test-bytes "n.org")
                             (techo-sync-test-without :settle (techo-sync-test-record))
                             (plist-get (techo-sync-test-record) :settle))
                       (list (list (techo-sync-test-page-url "c5")) bytes before t)))
        (should (= 1 (techo-sync-test-told "\\`n\\.org: its read showed no restore mark")))))))

(ert-deftest techo-sync-test-a-note-whose-read-is-unanswered-is-read-at-the-next-poll ()
  "A read the server did not answer keeps the Note to settle: the page is asked.
The next poll, its cursor kept, reads the Note before the page."
  (dolist (answer (list (techo-sync-test-answer 503 '((code . "unavailable"))) '(:error timeout)))
    (techo-sync-test-session
      (techo-sync-test-settled-by answer)
      (should (eq (plist-get (techo-sync-test-record) :settle) t))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 5)))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-backup-node)))
      (should (equal (list (plist-get (techo-sync-test-record) :settle) (techo-sync-test-urls))
                     (list nil (list (techo-sync-test-page-url "c5"))))))))

(ert-deftest techo-sync-test-pages-until-caught-up ()
  "An empty page keeps the cursor; a page short of latest asks again."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer
                            200 '((items . []) (cursor . "c0") (latest . ((seq . 0))))))
    (should (equal (techo-sync-field :cursor) "c0"))
    (should-not techo-sync-test-wire)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 1 1 1 2))
    (should (equal (techo-sync-field :cursor) "c1"))
    (should (string-search "after=c1" (plist-get (techo-sync-test-request) :url)))))

;;;; Resolving a review (M2b2): the shell

(defun techo-sync-test-reviewed ()
  "Put n.org in review, its file changed on disk to \"* theirs\", unsaved.
The Note rests on revision 2, \"* one\", under m0; a restore to m1
gives back revision 1, \"* apples\", which the review keeps.  The page
after c5 is answered, empty.  Return the file's text."
  (let ((theirs (techo-sync-test-text nil "* theirs\n")))
    (techo-sync-test-settled-by (techo-sync-test-backup-node)
                                (lambda () (with-temp-file "n.org" (insert theirs))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 5)))
    (should (eql (plist-get (plist-get (techo-sync-test-record) :review) :revision) 1))
    theirs))

(ert-deftest techo-sync-test-keep-mine-sends-the-file-on-the-reviews-version ()
  "Resolving a review sends the file as it is on disk, on the review's version.
One PUT, `If-Match' the revision the review's read showed, under the
mark it showed, the file's body: not the last save's, for the file
changed after it.  The file is not changed.  Answered, the Note rests
on the server's new revision with nothing to send, and is behind
nothing; the person was told once."
  (techo-sync-test-session
    (let ((theirs (techo-sync-test-reviewed)))
      (should (techo-sync-test-said "techo-sync-resolve" (techo-sync-behind "n.org")))
      (techo-sync-resolve "n.org")
      (let ((put (techo-sync-test-request)))
        (should (equal (list (length techo-sync-test-wire) (plist-get put :method)
                             (techo-sync-test-header put "If-Match")
                             (techo-sync-test-header put "Techo-Mark")
                             (alist-get 'body (techo-sync-test-body put))
                             (techo-sync-test-bytes "n.org"))
                       (list 1 "PUT" "\"1\"" techo-sync-test-m1 "* theirs\n" theirs))))
      (should (= 1 (techo-sync-test-told "\\`n\\.org is resolved, keeping the file: it is sent \
on top of the server's revision 1\\'")))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 200 (techo-sync-test-node
                                                           techo-sync-test-id 2
                                                           '((body . "* theirs\n"))))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get (plist-get record :base) :revision)
                             (plist-get record :base-mark) (plist-get record :review)
                             (techo-sync-pending-p record) (plist-get record :agreed-hash)
                             techo-sync-test-wire (techo-sync-behind "n.org")
                             (techo-sync-test-bytes "n.org"))
                       (list 'idle 2 techo-sync-test-m1 nil nil (techo-sync-test-hash theirs)
                             nil nil theirs)))))))

(ert-deftest techo-sync-test-keep-mine-is-one-commit-with-its-dispatch ()
  "Keeping the file commits with the dispatch it falls due, or not at all.
An error after the record is resolved, in the same event, leaves the
review as it was, and sends nothing."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (let ((before (techo-sync-test-record)))
      (should (equal (cl-letf (((symbol-function 'techo-sync--pump)
                                (lambda () (error "A stand-in failure"))))
                       (condition-case problem (progn (techo-sync-resolve "n.org") nil)
                         (error (cadr problem))))
                     "A stand-in failure"))
      (should (equal (list (techo-sync-test-record) techo-sync-test-wire) (list before nil))))))

(ert-deftest techo-sync-test-take-theirs-writes-the-reviews-version ()
  "Resolving a review with a prefix takes its version into the file and the buffer.
Run as a command, with the file open in one unmodified buffer: both
hold the version the review's read showed, the buffer not modified,
marked saved, nothing to undo; nothing is sent.  The Note rests on
that version under the mark its read showed, its review ended, with
nothing to send and behind nothing."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (let ((this-command 'techo-sync-resolve)) (techo-sync-resolve "n.org" t))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state "* apples\n") '(t t nil t nil))))
            (should (= 1 (techo-sync-test-told "\\`n\\.org is resolved, taking the server's \
revision 1 into the file; nothing is sent\\'")))
            (let ((record (techo-sync-test-record)))
              (should (equal (list (plist-get record :review) (plist-get record :state)
                                   (plist-get (plist-get record :base) :revision)
                                   (plist-get record :base-mark) (techo-sync-pending-p record)
                                   (plist-get record :intent) (plist-get record :agreed-hash)
                                   techo-sync-test-wire (techo-sync-busy-p)
                                   (techo-sync-behind "n.org"))
                             (list nil 'idle 1 techo-sync-test-m1 nil nil
                                   (techo-sync-test-hash (techo-sync-test-bytes "n.org"))
                                   nil nil nil)))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-take-theirs-held-keeps-the-review ()
  "Taking the review's version is held as a feed write is: the review stays.
With unsaved edits in a buffer, neither the file nor the buffer takes
it, no write is intended, nothing is sent, and the person is told why
and how to try again."
  (techo-sync-test-session
    (let* ((theirs (techo-sync-test-reviewed)) (buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-resolve "n.org" t)
            (should (equal (list (techo-sync-test-bytes "n.org")
                                 (with-current-buffer buffer (buffer-modified-p))
                                 (plist-get (plist-get (techo-sync-test-record) :review) :revision)
                                 (plist-get (techo-sync-test-record) :intent) techo-sync-test-wire)
                           (list theirs t 1 nil nil)))
            (should (= 1 (techo-sync-test-told "\\`n\\.org stays in review, the server's \
revision 1 not taken: n\\.org has unsaved edits in a buffer.*C-u M-x techo-sync-resolve tries \
again\\'"))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-resolve-refused-changes-nothing ()
  "A resolve refused changes nothing, sends nothing, and says why.
A Note at rest, not in review.  In review: kept with unsaved edits in
its buffer; with a request out, or stopped, either way; its file not
valid text, either way.  A file not synced."
  (dolist (case '(at-rest unsaved out stopped crlf not-synced))
    (dolist (theirs (if (memq case '(out stopped crlf)) '(nil t) '(nil)))
      (techo-sync-test-session
        (let ((buffer nil) (file "n.org"))
          (pcase case
            ('at-rest (techo-sync-test-created))
            ('not-synced (techo-sync-test-created)
                         (setq file "m.org")
                         (write-region "#+title: M\n" nil file nil 'silent))
            (_ (techo-sync-test-reviewed)))
          (pcase case
            ('unsaved (setq buffer (techo-sync-test-edited "n.org")))
            ('out (techo-store-put-record techo-sync--store techo-sync-test-id
                                          (plist-put (techo-sync-test-record) :in-flight 9)))
            ('stopped (techo-sync-test-stand-in-stop))
            ('crlf (let ((coding-system-for-write 'utf-8-dos))
                     (write-region (techo-sync-test-text nil "* theirs\n") nil "n.org" nil
                                   'silent))))
          (unwind-protect
              (let ((record (techo-sync-test-record)) (bytes (techo-sync-test-bytes "n.org"))
                    (log techo-sync-log))
                (techo-sync-resolve file theirs)
                (should (equal (list case theirs (techo-sync-test-record)
                                     (techo-sync-test-bytes "n.org") techo-sync-test-wire)
                               (list case theirs record bytes nil)))
                (should (equal (list case theirs
                                     (and (techo-sync-test-said
                                           (pcase case
                                             ('at-rest "\\`n\\.org is not in review")
                                             ('unsaved "\\`n\\.org has unsaved edits in a buffer: \
save first")
                                             ('out "\\`n\\.org has a request out")
                                             ('stopped "\\`n\\.org cannot be resolved now: the Note \
is stopped")
                                             ('crlf "\\`n\\.org is not valid text (file-encoding \
crlf)")
                                             ('not-synced "\\`m\\.org is not synced"))
                                           (nth 2 (car techo-sync-log)))
                                          t)
                                     (length techo-sync-log))
                               (list case theirs t (1+ (length log))))))
            (when buffer (techo-sync-test-kill buffer))))))))

(ert-deftest techo-sync-test-take-theirs-after-a-later-restore-keeps-its-mark ()
  "A Note in review meets a later restore: marked to settle, its review kept.
Its version taken then rests on that version under the mark its read
showed, not the one synced to now, and the Note stays to settle: its
next read decides again."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (let ((m2 "00000000000000a2"))
      (techo-store-put-sync techo-sync--store
                            (thread-first (techo-store-sync techo-sync--store)
                                          (plist-put :suspect m2) (plist-put :round 1)))
      (techo-sync-push)
      (techo-sync-test-read-mark m2)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :settle)
                             (plist-get (plist-get record :review) :mark))
                       (list t techo-sync-test-m1))))
      (techo-sync-resolve "n.org" t)
      (let ((record (techo-sync-test-record)))
        (should (string-suffix-p "* apples\n" (techo-sync-test-bytes "n.org")))
        (should (equal (list (plist-get record :review) (plist-get record :base-mark)
                             (plist-get record :settle) (techo-sync-test-sync :synced))
                       (list nil techo-sync-test-m1 t m2)))))))

(ert-deftest techo-sync-test-a-resolved-note-starts-again-as-any-note ()
  "A resolved Note is an ordinary one at the next start again.
Kept, its write answered: a 410 marks it to settle, and its read, its
base as it was, confirms it.  And a Note in review whose read after a
later start again shows its base as it was is confirmed too: the
confirmation lifts the review."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (techo-sync-resolve "n.org")
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-echoed 200 (techo-sync-test-node
                                                         techo-sync-test-id 2
                                                         '((body . "* theirs\n"))))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-expired)))
    (should (eq (plist-get (techo-sync-test-record) :settle) t))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c6" 6)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-answer
                                                    200 (techo-sync-test-node
                                                         techo-sync-test-id 2
                                                         '((body . "* theirs\n"))))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :settle) (plist-get record :review)
                           (plist-get (plist-get record :base) :revision)
                           (techo-sync-test-urls))
                     (list nil nil 2 (list (techo-sync-test-page-url "c6")))))))
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-expired)))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (and (plist-get (techo-sync-test-record) :review) t))
                   '(t t)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c6" 6)))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-answer
                                                    200 (techo-sync-test-node
                                                         techo-sync-test-id 2
                                                         '((body . "* one\n"))))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :settle) (plist-get record :review)
                           (plist-get record :base-mark))
                     (list nil nil techo-sync-test-m1))))))

;; Round 2 of M2b2 (the review): a revision waiting past the review's is
;; read after a resolve; keeping the file refuses a TECHO_AT it would
;; never send; a stopped Note in review is resumed; keeping the file after
;; a later restore waits for the Note's read; a take inside another
;; command is held.

(defun techo-sync-test-newer-in-review ()
  "Answer a page with n.org, in review, at revision 3: it falls behind."
  (techo-sync-poll)
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m1
                          (techo-sync-test-items (techo-sync-test-item 6 techo-sync-test-id 3))))
  (should (eql (techo-sync-test-behind :revision) 3)))

(defun techo-sync-test-reads-revision-3 ()
  "Poll: n.org's waiting revision 3 is read and written into its file."
  (techo-sync-poll)
  (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m1
                          (techo-sync-test-answer 200 (techo-sync-test-node
                                                       techo-sync-test-id 3
                                                       '((body . "* three\n"))))))
  (should (string-suffix-p "* three\n" (techo-sync-test-bytes "n.org")))
  (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                       (techo-sync-behind "n.org"))
                 '(3 nil))))

(ert-deftest techo-sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision ()
  "Keeping a file that holds the review's version sends nothing; a newer one waits.
The feed showed revision 3 while the Note was in review.  Resolved,
nothing is to send, and revision 3 still waits, in words that no
longer say the Note is in review; the next poll reads it and writes it."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (techo-sync-test-text nil "* apples\n" "[]") nil "n.org" nil 'silent))
    (techo-sync-test-newer-in-review)
    (techo-sync-resolve "n.org")
    (should (equal (list techo-sync-test-wire (techo-sync-pending-p (techo-sync-test-record))
                         (techo-sync-behind "n.org"))
                   '(nil nil "revision 3 waits: its review was resolved, and the next poll \
reads it")))
    (should (= 1 (techo-sync-test-told "\\`n\\.org is resolved, keeping the file: it holds \
the server's revision 1 already, so nothing is sent\\'")))
    (techo-sync-test-reads-revision-3)))

(ert-deftest techo-sync-test-take-theirs-with-a-newer-revision-waiting-reads-it-next ()
  "Taking the review's version leaves a newer revision waiting, in fresh words.
The feed showed revision 3 while the Note was in review.  Taken, the
Note says revision 3 waits for the next poll, which reads it and
writes it."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (techo-sync-test-newer-in-review)
    (techo-sync-resolve "n.org" t)
    (should (equal (list (string-suffix-p "* apples\n" (techo-sync-test-bytes "n.org"))
                         (techo-sync-behind "n.org"))
                   '(t "revision 3 waits: its review was resolved, and the next poll reads it")))
    (techo-sync-test-reads-revision-3)))

(ert-deftest techo-sync-test-a-stopped-note-in-review-is-resumed-then-resolved ()
  "A Note in review that a save stopped is resumed: not stopped, still in review.
A save of the file naming another ID stops it; the ID put back and
saved with a TECHO_AT, it stays stopped.  A resume clears the stop,
keeps the review and names its ways out.  Keeping the file then sends
it, TECHO_AT and all, on top of the review's version (M3a1: a TECHO_AT
is sent)."
  (techo-sync-test-session
    (techo-sync-test-reviewed)
    (techo-sync-test-stop-by-another-id (techo-sync-test-text nil "* theirs\n"))
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01" nil "* theirs\n"))
    (should (plist-get (techo-sync-test-record) :stopped))
    (techo-sync-resume "n.org")
    (should (equal (list (plist-get (techo-sync-test-record) :stopped)
                         (plist-get (plist-get (techo-sync-test-record) :review) :revision))
                   '(nil 1)))
    (should (techo-sync-test-said "\\`n\\.org stays in review: .*C-u M-x techo-sync-resolve"
                                  (nth 2 (car techo-sync-log))))
    (techo-sync-resolve "n.org")
    (let ((put (techo-sync-test-request)))
      (should (equal (list (techo-sync-test-header put "If-Match")
                           (alist-get 'body (techo-sync-test-body put))
                           (alist-get 'props (techo-sync-test-body put))
                           (plist-get (techo-sync-test-record) :review))
                     '("\"1\"" "* theirs\n" ((at . "2026-12-01")) nil))))))

(ert-deftest techo-sync-test-keep-mine-after-a-later-restore-waits-for-its-read ()
  "Keeping the file after a later restore sends nothing till the Note's read.
The review's version was read under m1; the client synced to m2 since,
so the Note is to settle, and stays so: no write goes under m1.  Its
read decides: the review's version as it was confirms it, and the file
goes `If-Match' that revision under m2; another version puts the Note
in review again, the file's edit kept, nothing sent."
  (dolist (as-it-was '(t nil))
    (techo-sync-test-session
      (let ((theirs (techo-sync-test-reviewed)) (m2 "00000000000000a2"))
        (techo-store-put-sync techo-sync--store
                              (thread-first (techo-store-sync techo-sync--store)
                                            (plist-put :suspect m2) (plist-put :round 1)))
        (techo-sync-push)
        (techo-sync-test-read-mark m2)
        (techo-sync-resolve "n.org")
        (should (equal (list as-it-was (plist-get (techo-sync-test-record) :settle)
                             (plist-get (techo-sync-test-record) :review) techo-sync-test-wire
                             (techo-sync-pending-p (techo-sync-test-record)))
                       (list as-it-was t nil nil t)))
        (should (= 1 (techo-sync-test-told "\\`n\\.org is resolved, keeping the file: it is \
sent on top of the server's revision 1 once the Note's read since the feed started again \
settles it\\'")))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-marked m2 (techo-sync-test-latest-answer "c7" 7)))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (techo-sync-test-reply (techo-sync-test-marked
                                m2 (techo-sync-test-answer
                                    200 (techo-sync-test-node techo-sync-test-id 1
                                                              (and (not as-it-was)
                                                                   '((body . "* other\n")))))))
        (let ((record (techo-sync-test-record))
              (puts (mapcar (lambda (e)
                              (list (techo-sync-test-header (car e) "If-Match")
                                    (techo-sync-test-header (car e) "Techo-Mark")
                                    (alist-get 'body (techo-sync-test-body (car e)))))
                            (techo-sync-test-puts))))
          (should (equal (list as-it-was (plist-get record :settle) puts
                               (plist-get (plist-get record :review) :mark)
                               (techo-sync-test-bytes "n.org"))
                         (list as-it-was nil
                               (and as-it-was (list (list "\"1\"" m2 "* theirs\n")))
                               (and (not as-it-was) m2) theirs))))))))

(ert-deftest techo-sync-test-take-theirs-inside-another-command-is-held ()
  "Taking the review's version while another command is under way is held.
Called from Lisp inside, say, `query-replace', with the file open in an
unmodified buffer: neither the buffer nor the file changes, the review
stays, and the person is told why."
  (techo-sync-test-session
    (let ((theirs (techo-sync-test-reviewed)) (buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (let ((this-command 'query-replace)) (techo-sync-resolve "n.org" t))
            (should (equal (list (with-current-buffer buffer (buffer-string))
                                 (techo-sync-test-bytes "n.org")
                                 (plist-get (plist-get (techo-sync-test-record) :review) :revision))
                           (list theirs theirs 1)))
            (should (= 1 (techo-sync-test-told "\\`n\\.org stays in review, the server's \
revision 1 not taken: Emacs is in the middle of a command"))))
        (techo-sync-test-kill buffer)))))

;;;; Decide and merge after a final 412 (M2b3): the shell

(defconst techo-sync-test-fruit "* apples\n* pears\n* plums\n* figs\n* limes\n"
  "A body of five lines: the Note's revision 1 in the merge specs.")

(defun techo-sync-test-created-with (body &optional tags)
  "Save a new Note with BODY and TAGS, a JSON array's text; answer its create.
Revision 1 holds BODY, and TAGS as stored.  Return the create."
  (techo-sync-test-save (techo-sync-test-text nil body tags))
  (techo-sync-test-reply
   (techo-sync-test-echoed 201 (techo-sync-test-node
                                techo-sync-test-id 1
                                `((body . ,body)
                                  ,@(and tags `((tags . ,(json-parse-string tags)))))))))

(defun techo-sync-test-refused-412 (body &optional title tags)
  "Save n.org with BODY, TITLE and TAGS; answer the PUT it sends 412.
Return that PUT."
  (techo-sync-test-save (techo-sync-test-text title body tags))
  (let ((put (techo-sync-test-reply
              (techo-sync-test-echoed 412 '((code . "precondition_failed"))))))
    (should (equal (plist-get put :method) "PUT"))
    put))

(defun techo-sync-test-head-read (revision fields)
  "Answer the head's read, the oldest request, with the node at REVISION.
Its body is `techo-sync-test-fruit' and FIELDS, an alist, change it;
the answer shows the mark synced to.
Return the read."
  (let ((read (techo-sync-test-reply
               (techo-sync-test-marked
                techo-sync-test-m0
                (techo-sync-test-answer
                 200 (techo-sync-test-node techo-sync-test-id revision
                                           (cons (cons 'body techo-sync-test-fruit) fields)))))))
    (should (equal (list (plist-get read :method) (plist-get read :url))
                   (list "GET" (techo-sync-test-node-url))))
    read))

(defun techo-sync-test-put-of (request)
  "Return REQUEST, a PUT, as (IF-MATCH MARK BODY): what it sends on top of what."
  (list (techo-sync-test-header request "If-Match") (techo-sync-test-header request "Techo-Mark")
        (alist-get 'body (techo-sync-test-body request))))

(ert-deftest techo-sync-test-separate-lines-merge-and-go-as-a-new-edit ()
  "A 412's head changed other lines: the merge goes to the file, then the server.
The head is read; the file takes both sides' lines; the merge is sent
as a new request, with a new ID, `If-Match' the head's revision, under
the mark its read showed.  Until the server takes it the Note rests on
the head: its agreement is the head's, never the merge's, nor what the
412 refused.  The record keeps the merge's undo record.  Answered, the
Note rests on the merge with nothing to send."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((refused (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"))
           (merged (techo-sync-test-text nil "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (should (equal (techo-sync-test-bytes "n.org") merged))
      (let ((put (techo-sync-test-request)) (record (techo-sync-test-record)))
        (should (equal (list (length techo-sync-test-wire) (plist-get put :method)
                             (techo-sync-test-put-of put))
                       (list 1 "PUT" (list "\"2\"" techo-sync-test-m0
                                           "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))
        (should-not (member (techo-sync-test-header put "Techo-Request-Id")
                            (list (techo-sync-test-header refused "Techo-Request-Id"))))
        (should (equal (list (plist-get record :state) (plist-get (plist-get record :base) :revision)
                             (plist-get record :base-mark)
                             (plist-get (plist-get record :agreed) :body)
                             (plist-get (plist-get record :save) :body) (plist-get record :hash)
                             (plist-get record :intent) (plist-get record :head)
                             (plist-get record :review))
                       (list 'waiting 2 techo-sync-test-m0 "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"
                             "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n" (techo-sync-test-hash merged)
                             nil nil nil)))
        (let ((undo (plist-get record :merge)))
          (should (equal (list (plist-get (plist-get undo :base) :revision)
                               (plist-get (plist-get undo :local) :body)
                               (plist-get (plist-get undo :remote) :body)
                               (plist-get (plist-get undo :merged) :body)
                               (plist-get undo :revision) (plist-get undo :hunks))
                         (list 1 "* APPLES\n* pears\n* plums\n* figs\n* limes\n" "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"
                               "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n" 2 '((local 0 1) (remote 2 3)))))))
      (should (= 1 (techo-sync-test-told "\\`n\\.org: the server's revision 2 is merged into \
the file, which goes to the server as a new edit; M-x techo-sync-undo-merge puts back what \
the file held before the merge\\'")))
      (techo-sync-test-reply (techo-sync-test-echoed
                              200 (techo-sync-test-node techo-sync-test-id 3
                                                        '((body . "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get (plist-get record :base) :revision)
                             (techo-sync-pending-p record) (plist-get record :agreed-hash)
                             techo-sync-test-wire)
                       (list 'idle 3 nil (techo-sync-test-hash merged) nil)))))))

(ert-deftest techo-sync-test-a-merge-lost-on-the-wire-goes-again ()
  "The merge's request whose answer is lost goes again, the same, till answered.
The merge is never taken as agreed on the way: the same ID and body,
`If-Match' the head's revision."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (let ((put (techo-sync-test-reply '(:error timeout))))
      (should (techo-sync-pending-p (techo-sync-test-record)))
      (techo-sync-push)
      (let ((again (techo-sync-test-request)))
        (should (equal (list (techo-sync-test-header again "Techo-Request-Id")
                             (techo-sync-test-put-of again))
                       (list (techo-sync-test-header put "Techo-Request-Id")
                             (techo-sync-test-put-of put))))
        (should (equal (techo-sync-test-put-of again)
                       (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))))))

(ert-deftest techo-sync-test-a-save-the-merge-keeps-goes-on-top-of-the-head ()
  "A head that changed nothing the save holds keeps the save: it goes on top.
The head changed only the tags, which the file omits: the save is the
merge, the file is not written, and the save goes as a new request,
`If-Match' the head's revision.  The Note rests on the head, so the
save is a local edit still to send: never agreed as what was sent."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((refused (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"))
           (mine (techo-sync-test-bytes "n.org")))
      (techo-sync-test-head-read 2 '((tags . ["errands"])))
      (let ((put (techo-sync-test-request)) (record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (length techo-sync-test-wire)
                             (techo-sync-test-put-of put)
                             (assq 'tags (techo-sync-test-body put)))
                       (list mine 1 (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
                             nil)))
        (should-not (equal (techo-sync-test-header put "Techo-Request-Id")
                           (techo-sync-test-header refused "Techo-Request-Id")))
        (should (equal (list (plist-get record :state) (plist-get (plist-get record :base) :revision)
                             (plist-get (plist-get record :agreed) :body) (plist-get record :merge))
                       (list 'waiting 2 techo-sync-test-fruit nil)))))))

(ert-deftest techo-sync-test-the-same-change-on-both-sides-sends-nothing ()
  "A head that holds what was sent: the Note rests on it, with nothing to send.
The file is not written; its bytes are the head's, agreed."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((mine (techo-sync-test-bytes "n.org")))
      (techo-sync-test-head-read 2 '((body . "* APPLES\n* pears\n* plums\n* figs\n* limes\n")))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get (plist-get record :base) :revision)
                             (techo-sync-pending-p record) (plist-get record :agreed-hash)
                             (techo-sync-test-bytes "n.org") techo-sync-test-wire
                             (plist-get record :merge))
                       (list 'idle 2 nil (techo-sync-test-hash mine) mine nil nil)))))))

(ert-deftest techo-sync-test-a-second-412-decides-again ()
  "The merge's request meeting a 412 reads the head again, and merges again.
From the head it was made on: each side's line, then the next
request `If-Match' the newer head."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (techo-sync-test-head-read 3 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* LIMES\n")))
    (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                   (list "\"3\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* LIMES\n")))
    (should (equal (techo-sync-test-bytes "n.org")
                   (techo-sync-test-text nil "* APPLES\n* pears\n* PLUMS\n* figs\n* LIMES\n")))
    (should (equal (plist-get (plist-get (techo-sync-test-record) :merge) :hunks)
                   '((local 0 1) (remote 4 5))))))

(ert-deftest techo-sync-test-the-same-lines-changed-go-to-review ()
  "Both sides changing the same lines put the Note in review: nothing goes.
The review keeps its reason, the head and the mark its read showed;
the person is told once, and a resume repeats it.  Resolving it keeps
the file and sends it on top of the head, as a new request."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((refused (techo-sync-test-refused-412 "* MINE\n* pears\n* plums\n* figs\n* limes\n"))
           (mine (techo-sync-test-bytes "n.org")))
      (techo-sync-test-head-read 2 '((body . "* THEIRS\n* pears\n* plums\n* figs\n* limes\n")))
      (let* ((record (techo-sync-test-record)) (review (plist-get record :review)))
        (should (equal (list (plist-get record :state) (plist-get record :stopped)
                             (plist-get record :result) (techo-sync-test-bytes "n.org")
                             techo-sync-test-wire)
                       (list 'review nil 'prose mine nil)))
        (should (equal (techo-sync-review-of record)
                       (list :kind 'prose :node (techo-sync-test-parsed-node
                                                 2 "* THEIRS\n* pears\n* plums\n* figs\n* limes\n")
                             :mark techo-sync-test-m0)))
        (should (eql (plist-get review :revision) 2))
        (should (techo-sync-test-said "\\`n\\.org and the server's revision 2 changed the same \
lines of revision 1; nothing is sent or written: M-x techo-sync-resolve" (plist-get review :words))))
      (should (= 1 (techo-sync-test-told "\\`n\\.org is in review: ")))
      (techo-sync-resume "n.org")
      (should (= 1 (techo-sync-test-told "\\`n\\.org stays in review: ")))
      (should-not techo-sync-test-wire)
      (techo-sync-resolve "n.org")
      (let ((put (techo-sync-test-request)))
        (should (equal (list (length techo-sync-test-wire) (techo-sync-test-put-of put))
                       (list 1 (list "\"2\"" techo-sync-test-m0 "* MINE\n* pears\n* plums\n* figs\n* limes\n"))))
        (should-not (equal (techo-sync-test-header put "Techo-Request-Id")
                           (techo-sync-test-header refused "Techo-Request-Id"))))
      (techo-sync-test-reply (techo-sync-test-echoed
                              200 (techo-sync-test-node techo-sync-test-id 3
                                                        '((body . "* MINE\n* pears\n* plums\n* figs\n* limes\n")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :review)
                             (plist-get record :attempt) (techo-sync-pending-p record))
                       '(idle nil nil nil)))))))

(ert-deftest techo-sync-test-a-title-or-tags-changed-on-both-sides-go-to-review ()
  "A title, or tags, changed on both sides: in review, saying which."
  (dolist (case `(("title" "Mine" nil ((title . "Theirs") (tags . ["fruit"])))
                  ("tags" nil "[\"mine\"]" ((tags . ["theirs"])))))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit "[\"fruit\"]")
      (techo-sync-test-refused-412 techo-sync-test-fruit (nth 1 case) (or (nth 2 case) "[\"fruit\"]"))
      (techo-sync-test-head-read 2 (nth 3 case))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (car case) (plist-get record :state)
                             (plist-get (techo-sync-review-of record) :kind) techo-sync-test-wire)
                       (list (car case) 'review (intern (car case)) nil)))
        (should (techo-sync-test-said (format "both changed the %s of revision 1" (car case))
                                      (plist-get (plist-get record :review) :words)))))))

(ert-deftest techo-sync-test-a-merge-the-file-cannot-hold-goes-to-review ()
  "A merge the file cannot hold, a title line in the head's body: in review.
Nothing is written; keeping the file sends it on top of the head."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let ((mine (progn (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
                       (techo-sync-test-bytes "n.org"))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* plums\n* figs\n* limes\n#+title: x\n")))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state)
                             (plist-get (techo-sync-review-of record) :kind)
                             (techo-sync-test-bytes "n.org") (plist-get record :intent)
                             techo-sync-test-wire)
                       (list 'review 'prose mine nil nil)))))))

(ert-deftest techo-sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops ()
  "A head in another state or under another parent: a hand-off, which stops.
Nothing is written or sent, and the stop says why; a resume, again."
  (dolist (change '(((state . "archived")) ((parent . "019ae000-0000-7000-8000-0000000000f0"))))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit)
      (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
      (let ((mine (techo-sync-test-bytes "n.org")))
        (techo-sync-test-head-read 2 change)
        (let ((record (techo-sync-test-record)))
          (should (equal (list change (plist-get record :state) (techo-sync-test-bytes "n.org")
                               techo-sync-test-wire)
                         (list change 'handoff mine nil)))
          (should (techo-sync-test-said "archived, trashed or moved on the server while its \
edit was out" (plist-get record :stopped))))
        ;; A resume says so again, with no answer to name.
        (techo-sync-resume "n.org")
        (should (techo-sync-test-said "\\`the Note was archived, trashed or moved"
                                      (plist-get (techo-sync-test-record) :stopped)))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-head-not-past-the-revision-expected-is-read-again ()
  "A head read at or below the revision the 412 refused is a fault: read again.
Nothing is decided on it, and the next read, past it, merges."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-head-read 1 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :sends)
                           (plist-get record :merge) (techo-sync-test-urls))
                     (list 'checking 3 nil (list (techo-sync-test-node-url))))))
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                   (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))))

(ert-deftest techo-sync-test-a-head-read-lost-is-read-again ()
  "The head's read whose answer is lost goes again: `recover'."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-reply '(:error timeout))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (plist-get (techo-sync-test-record) :may-have-landed))
                   '(checking t)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))))

(ert-deftest techo-sync-test-an-open-unmodified-buffer-takes-the-merge ()
  "The Note's one unmodified buffer takes the merge, as it takes a feed write.
Not modified, marked saved, nothing to undo; the merge goes."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")
                             '(t t nil t nil))))
            (should (equal (plist-get (techo-sync-test-request) :method) "PUT")))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-unsaved-edits-hold-the-merge-till-saved ()
  "A buffer's unsaved edits hold the merge: nothing goes, the person is told.
Saved, the merge is made again from the file as it is then, the
saved line in it, and goes."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((mine (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
            (let ((record (techo-sync-test-record)))
              (should (equal (list (plist-get record :state) (techo-sync-test-bytes "n.org")
                                   (plist-get record :intent) techo-sync-test-wire)
                             (list 'merging mine nil nil))))
            (should (= 1 (techo-sync-test-told "\\`n\\.org: the merge of the server's revision 2 \
waits: n\\.org has unsaved edits in a buffer")))
            (techo-sync-push)
            (should-not techo-sync-test-wire)
            (should (= 1 (techo-sync-test-told "the merge of the server's revision 2 waits")))
            (with-current-buffer buffer
              (let ((after-save-hook nil) (make-backup-files nil)) (save-buffer)))
            (let ((pumps (lambda () (seq-count (lambda (timer)
                                                  (eq (timer--function timer)
                                                      #'techo-sync--pump-timer))
                                                timer-list)))
                  (before nil))
              (setq before (funcall pumps))
              (techo-sync-saved "n.org")
              ;; The save asks for a pump once its command is over.
              (should (= (funcall pumps) (1+ before))))
            (should (eq (plist-get (techo-sync-test-record) :state) 'merging))
            (techo-sync-push)
            (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                           (list "\"2\"" techo-sync-test-m0
                                 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n* unsaved\n")))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state "* limes\n* unsaved\n")
                             '(t t nil t nil))))
            (should-not (plist-get (techo-sync-test-record) :apply-held)))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-merge-made-again-that-conflicts-goes-to-review ()
  "A save while the merge waits that changes the head's lines: in review.
The merge is made again from the file as saved; nothing is written or
sent."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
            (techo-sync-test-kill buffer)
            (techo-sync-test-save (techo-sync-test-text nil "* APPLES\n* pears\n* MY PLUMS\n* figs\n* limes\n"))
            (techo-sync-push)
            (let ((record (techo-sync-test-record)))
              (should (equal (list (plist-get record :state)
                                   (plist-get (techo-sync-review-of record) :kind)
                                   (plist-get (plist-get record :review) :revision)
                                   (techo-sync-test-bytes "n.org") techo-sync-test-wire)
                             (list 'review 'prose 2
                                   (techo-sync-test-text nil "* APPLES\n* pears\n* MY PLUMS\n* figs\n* limes\n")
                                   nil))))
            (should (= 1 (techo-sync-test-told "\\`n\\.org is in review: "))))
        (when (buffer-live-p buffer) (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-a-file-that-cannot-take-the-merge-holds-it ()
  "A file blocked, or changed outside Emacs in what a merge cannot take, holds it.
Another ID.  Nothing is written or sent, the person is told why; put
right, the merge goes at the next push.  (A TECHO_AT or a content type
changed since no longer holds it, M3a1: the merge takes the file's.)"
  (dolist (case '(read-only other-id))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit)
      (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
      (let* ((mine (techo-sync-test-bytes "n.org"))
             (held (pcase case
                     ('read-only (set-file-modes "n.org" #o444) mine)
                     (_ (let ((other (string-replace
                                      techo-sync-test-id
                                      "019ae000-0000-7000-8000-0000000000ff" mine)))
                          (with-temp-file "m.org" (insert other))
                          (rename-file "m.org" "n.org" t)
                          other)))))
        (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
        (should (equal (list case (techo-sync-test-bytes "n.org") techo-sync-test-wire
                             (plist-get (techo-sync-test-record) :state))
                       (list case held nil 'merging)))
        (should (techo-sync-test-said (pcase case ('read-only "is read-only")
                                        ('other-id "holds another ID"))
                                      (plist-get (techo-sync-test-record) :apply-held)))
        (pcase case
          ('read-only (set-file-modes "n.org" #o644))
          (_ (with-temp-file "m.org" (insert mine)) (rename-file "m.org" "n.org" t)))
        (techo-sync-push)
        (should (equal (list case (techo-sync-test-put-of (techo-sync-test-request)))
                       (list case (list "\"2\"" techo-sync-test-m0
                                        "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))))))

(ert-deftest techo-sync-test-a-merge-is-made-from-the-file-as-it-is ()
  "The merge is made from the file as it is when written, not the last save.
A line another program added since the save is kept, and sent."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (with-temp-file "m.org"
      (insert (techo-sync-test-text nil "* APPLES\n* pears\n* plums\n* figs\n* limes\n\
* another program's\n")))
    (rename-file "m.org" "n.org" t)
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (let ((body "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n* another program's\n"))
      (should (equal (list (techo-sync-test-bytes "n.org")
                           (techo-sync-test-put-of (techo-sync-test-request)))
                     (list (techo-sync-test-text nil body)
                           (list "\"2\"" techo-sync-test-m0 body)))))))

(ert-deftest techo-sync-test-a-command-under-way-holds-the-merge ()
  "A merge due while a command is under way waits, its file open in a buffer.
Between commands it goes."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((buffer (find-file-noselect "n.org")) (mine (techo-sync-test-bytes "n.org")))
      (unwind-protect
          (progn
            (let ((this-command 'self-insert-command))
              (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n\
* limes\n"))))
            (should (equal (list (techo-sync-test-bytes "n.org") techo-sync-test-wire)
                           (list mine nil)))
            (should (techo-sync-test-said "in the middle of a command"
                                          (plist-get (techo-sync-test-record) :apply-held)))
            (techo-sync-push)
            (should (equal (plist-get (techo-sync-test-request) :method) "PUT")))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-stopped-412-reads-the-head-once-resumed ()
  "A Note stopped in `checking', its head unread, reads it once resumed."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-save (techo-sync-test-text nil "* APPLES\n* pears\n* plums\n* figs\n\
* limes\n"))
    (techo-sync-test-stand-in-stop)
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (should (equal (list (plist-get (techo-sync-test-record) :state) techo-sync-test-wire)
                   '(checking nil)))
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))))

(ert-deftest techo-sync-test-a-merge-whose-sync-failed-is-acknowledged-at-the-poll ()
  "A merge whose directory sync fails keeps its intent; the poll acknowledges it.
The file holds the merge, the Note still merging and nothing sent,
the intent kept; the next poll syncs again, takes `apply' and sends
the merge."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((merged (techo-sync-test-text nil "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (let ((techo-note-sync-function (lambda (_) (error "A stand-in failure"))))
        (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :state)
                             (plist-get (plist-get record :intent) :apply)
                             (plist-get (plist-get record :intent) :after)
                             (plist-get record :merge) techo-sync-test-wire)
                       (list merged 'merging t (techo-sync-test-hash merged) nil nil))))
      (should (techo-sync-test-said "its sync failed"
                                    (plist-get (techo-sync-test-record) :apply-held)))
      (techo-sync-poll)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :intent)
                             (plist-get (plist-get (plist-get record :merge) :merged) :body)
                             (plist-get (plist-get record :agreed) :body))
                       (list 'waiting nil "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"
                             "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"))))
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))))

(ert-deftest techo-sync-test-a-merge-never-written-is-made-again ()
  "A merge's write that fails before its rename leaves the file: it is made again.
Its intent, committed before the write, is retired at the poll, and
the merge is made again and goes."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((mine (techo-sync-test-bytes "n.org")))
      (cl-letf (((symbol-function 'techo-note-write)
                 (lambda (&rest _) (signal 'techo-note-write-failed '(stand-in)))))
        (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :state)
                             (plist-get (plist-get record :intent) :before) techo-sync-test-wire)
                       (list mine 'merging (techo-sync-test-hash mine) nil))))
      (techo-sync-poll)
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (should-not (plist-get (techo-sync-test-record) :intent)))))

(ert-deftest techo-sync-test-a-merge-is-taken-in-one-commit ()
  "Taking the merge is one commit: the step, the save, the undo, the intent gone.
An error after it in the same event leaves the Note merging, its
intent kept and its merge not taken, and stops it; the poll then takes
the merge whole, and a resume sends it."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((after-step (symbol-function 'techo-sync--after-step)))
      (cl-letf (((symbol-function 'techo-sync--after-step)
                 (lambda (id state sends context)
                   (if (eq state 'idle) (error "A stand-in failure")
                     (funcall after-step id state sends context)))))
        (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get (plist-get record :save) :body)
                           (plist-get (plist-get record :intent) :apply) (plist-get record :merge)
                           (plist-get (plist-get record :base) :revision) techo-sync-test-wire)
                     (list 'merging "* APPLES\n* pears\n* plums\n* figs\n* limes\n" t nil 1 nil)))
      (should (techo-sync-test-said "A stand-in failure" (plist-get record :stopped))))
    (techo-sync-poll)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :intent)
                           (plist-get (plist-get record :merge) :revision)
                           (plist-get (plist-get record :save) :body))
                     (list 'idle nil 2 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))
    ;; The poll's page goes, the Note being stopped.
    (techo-sync-test-reply (techo-sync-test-empty-page 0))
    (should-not techo-sync-test-wire)
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                   (list "\"2\"" techo-sync-test-m0 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))))

;;;; Decide after a 412, round two (M2b3): restores, props, odd heads, words

(defun techo-sync-test-restore-by-poll ()
  "Learn a restore by a poll: its page and then the sync's own read show m1.
The client learns a restore."
  (techo-sync-poll)
  (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 (techo-sync-test-empty-page 0)))
  (techo-sync-test-read-mark techo-sync-test-m1))

(defun techo-sync-test-in-412-review ()
  "Put n.org in review after a 412: both sides changed its first line.
Return the file's text."
  (techo-sync-test-created-with techo-sync-test-fruit)
  (techo-sync-test-refused-412 "* MINE\n* pears\n* plums\n* figs\n* limes\n")
  (techo-sync-test-head-read 2 '((body . "* THEIRS\n* pears\n* plums\n* figs\n* limes\n")))
  (should (eq (plist-get (techo-sync-test-record) :state) 'review))
  (techo-sync-test-bytes "n.org"))

(defun techo-sync-test-restore-missed ()
  "Learn a restore whose fan-out fails for n.org: the Note stops, not held."
  (let ((step (symbol-function 'techo-sync--step)))
    (cl-letf (((symbol-function 'techo-sync--step)
               (lambda (id event &rest more)
                 (if (eq event 'restore-learned) (error "A stand-in failure")
                   (apply step id event more)))))
      (techo-sync-test-restore-by-poll)))
  (should (techo-sync-test-said "A stand-in failure" (plist-get (techo-sync-test-record) :stopped))))

(ert-deftest techo-sync-test-a-412-review-ends-at-a-restore ()
  "A restore learnt in a 412's review ends the review: its hold decides afresh.
Its node read as it was and its request never landed, the request
goes again under the new mark and lands; the Note is at rest, in no
review, and a resolve says so."
  (techo-sync-test-session
    (techo-sync-test-in-412-review)
    (techo-sync-test-restore-by-poll)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :held)
                           (plist-get record :review) (techo-sync-test-urls))
                     (list 'checking t nil (list (techo-sync-test-node-url))))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 200 (techo-sync-test-node
                                                         techo-sync-test-id 1
                                                         `((body . ,techo-sync-test-fruit))))))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 404 '((code . "unknown_request")))))
    (let ((put (techo-sync-test-request)))
      (should (equal (techo-sync-test-put-of put)
                     (list "\"1\"" techo-sync-test-m1 "* MINE\n* pears\n* plums\n* figs\n* limes\n")))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed
                               200 (techo-sync-test-node
                                    techo-sync-test-id 2
                                    '((body . "* MINE\n* pears\n* plums\n* figs\n* limes\n")))))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :review)
                           (plist-get record :held) (plist-get record :base-mark)
                           (techo-sync-pending-p record))
                     (list 'idle nil nil techo-sync-test-m1 nil))))
    (techo-sync-resolve "n.org")
    (should (= 1 (techo-sync-test-told "\\`n\\.org is not in review: there is nothing to resolve")))))

(ert-deftest techo-sync-test-a-412-review-that-missed-a-restore-is-not-resolved ()
  "A 412's review decided before a restore the Note did not take is not resolved.
Neither keeping the file nor taking the server's version: nothing is
sent or written, and the person is told why."
  (techo-sync-test-session
    (let ((mine (techo-sync-test-in-412-review)))
      (techo-sync-test-restore-missed)
      (techo-sync-resume "n.org")
      (while techo-sync-test-wire (techo-sync-test-reply (techo-sync-test-marked
                                                          techo-sync-test-m1
                                                          (techo-sync-test-empty-page 0))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'review))
      (dolist (theirs '(nil t))
        (let ((this-command (and theirs 'techo-sync-resolve)))
          (techo-sync-resolve "n.org" theirs))
        (should (equal (list theirs techo-sync-test-wire (techo-sync-test-bytes "n.org")
                             (plist-get (plist-get (techo-sync-test-record) :review) :reason))
                       (list theirs nil mine 'prose))))
      (should (= 2 (techo-sync-test-told "\\`n\\.org's review was decided on a version read \
before the server was restored"))))))

(ert-deftest techo-sync-test-what-a-412-review-refuses ()
  "A 412's review is not resolved under another mark than its read's, nor held.
A review after a start again (`restored') keeps M2b2's rule: its mark
may be an older one, for the Note stays to settle."
  (let* ((review (list :reason 'prose :revision 2 :words "w" :node (techo-sync-test-parsed-node 2)
                       :mark techo-sync-test-m0))
         (record (techo-sync-test-in-review :state 'review :review review))
         (read (list :text (techo-sync-test-text nil "* mine\n") :hash "h")))
    (should-not (techo-sync-resolve-problem record read nil nil techo-sync-test-m0))
    (dolist (case (list (list record techo-sync-test-m1)
                        (list (plist-put (copy-sequence record) :held t) techo-sync-test-m0)))
      (dolist (theirs '(nil t))
        (should (techo-sync-test-said "\\`n\\.org's review was decided on a version read before \
the server was restored"
                                      (techo-sync-resolve-problem (car case) read theirs nil
                                                                  (cadr case))))))
    (should-not (techo-sync-resolve-problem (techo-sync-test-in-review) read nil nil
                                            techo-sync-test-m0))))

(ert-deftest techo-sync-test-a-merge-that-missed-a-restore-stops ()
  "A merge decided before a restore the Note did not take is not made: it stops.
Its head was read under the old mark; nothing is written or sent."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((mine (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
            (techo-sync-test-restore-missed)
            (techo-sync-test-kill buffer)
            (techo-sync-resume "n.org")
            (while techo-sync-test-wire (techo-sync-test-reply (techo-sync-test-marked
                                                                techo-sync-test-m1
                                                                (techo-sync-test-empty-page 0))))
            (techo-sync-push)
            (let ((record (techo-sync-test-record)))
              (should (equal (list (plist-get record :state) (techo-sync-test-bytes "n.org")
                                   techo-sync-test-wire (plist-get record :base-mark))
                             (list 'merging mine nil techo-sync-test-m0)))
              (should (techo-sync-test-said "\\`the server's version the merge was decided on was \
read before the server was restored" (plist-get record :stopped)))))
        (when (buffer-live-p buffer) (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-decide-takes-the-heads-props ()
  "The merge takes the head's TECHO_AT when only the head changed it.
A head that changed nothing but its props is a merge to write, not one
that keeps the save (M3a1: TECHO_AT is merged as one value)."
  (let ((at '((at . "2026-12-01"))))
    (should (equal (plist-get (plist-get (techo-sync-test-decide
                                          (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                                          (techo-sync-test-decide-head :body "a\nb\nc\nD\ne\n"
                                                                       :props at))
                                         :merged)
                              :props)
                   at))
    (should (equal (techo-sync-test-decide (techo-sync-test-decide-save :body "mine\n")
                                           (techo-sync-test-decide-head :props at))
                   (list :fact 'merge-changes
                         :merged (techo-sync-test-decide-save :body "mine\n" :props at)
                         :hunks nil)))))

(ert-deftest techo-sync-test-a-merge-brings-the-servers-techo-at ()
  "The head's TECHO_AT goes into the file with the merge, with lines or alone.
The merge's request then lands, and nothing is left to send."
  (dolist (body (list "* apples\n* pears\n* PLUMS\n* figs\n* limes\n" techo-sync-test-fruit))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit)
      (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
      (techo-sync-test-head-read 2 `((body . ,body) (props . ((at . "2026-12-01")))))
      (should (string-search ":TECHO_AT: 2026-12-01\n" (techo-sync-test-bytes "n.org")))
      (let ((merged (alist-get 'body (techo-sync-test-body (techo-sync-test-request)))))
        (techo-sync-test-reply (techo-sync-test-echoed
                                200 (techo-sync-test-node techo-sync-test-id 3
                                                          `((body . ,merged)
                                                            (props . ((at . "2026-12-01"))))))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (techo-sync-pending-p record)
                             (plist-get (plist-get record :save) :props) techo-sync-test-wire)
                       (list 'idle nil '((at . "2026-12-01")) nil)))))))

(ert-deftest techo-sync-test-a-head-read-with-no-revision-is-read-again ()
  "A head read whose node shows no revision is no answer to decide on: read again."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (assq-delete-all 'revision (techo-sync-test-node
                                                            techo-sync-test-id 2))))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (plist-get (techo-sync-test-record) :stopped) (techo-sync-test-urls))
                   (list 'checking nil (list (techo-sync-test-node-url)))))))

(ert-deftest techo-sync-test-a-head-read-with-no-body-stops-saying-so ()
  "A head read that shows no node, or one with no body or title, stops the Note.
In plain words; nothing is written or sent, and a resume reads it again."
  (dolist (answer (list (techo-sync-test-answer 200)
                        (techo-sync-test-answer 200 (assq-delete-all 'body (techo-sync-test-node
                                                                            techo-sync-test-id 2)))
                        (techo-sync-test-answer 200 (assq-delete-all 'title (techo-sync-test-node
                                                                             techo-sync-test-id 2)))))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit)
      (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
      (let ((mine (techo-sync-test-bytes "n.org")))
        (techo-sync-test-reply answer)
        (let ((record (techo-sync-test-record)))
          (should (equal (list (plist-get record :state) techo-sync-test-wire
                               (techo-sync-test-bytes "n.org"))
                         (list 'checking nil mine)))
          (should (techo-sync-test-said "\\`the server's version read after the 412 came \
without its node, its body or its title: it cannot be merged; nothing was written or sent\\.  \
Resume to read it again\\'" (plist-get record :stopped))))
        (techo-sync-resume "n.org")
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))))

(ert-deftest techo-sync-test-a-create-s-final-412-reads-nothing ()
  "A create's final 412 sends no read: merging a create is not in this slice.
Only a create held after a restore reads its node; an upload reads its
head after a 412."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (should-not techo-sync-test-wire)
    (should (plist-get (techo-sync-test-record) :stopped)))
  (should-not (techo-sync--sendable '(:machine create) 'send-get))
  (should (eq (techo-sync--sendable '(:machine create :held t) 'send-get) 'get))
  (should (eq (techo-sync--sendable '(:machine upload) 'send-get) 'get))
  ;; The give-up rule's lookups: an upload's after its 412 (M2b5); a
  ;; create's only held.
  (should (eq (techo-sync--sendable '(:machine upload) 'send-lookup) 'lookup))
  (should-not (techo-sync--sendable '(:machine create) 'send-lookup))
  (should (eq (techo-sync--sendable '(:machine create :held t) 'send-lookup) 'lookup)))

(ert-deftest techo-sync-test-the-head-reads-budget-spent-says-to-resume ()
  "The head's read failing till its budget is spent stops the Note: resume.
As a stall does: no answer after the budget's requests.  One resume
reads it again."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (dotimes (_ 3) (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (should (equal (list (plist-get (techo-sync-test-record) :stopped) techo-sync-test-wire)
                   (list "the server's version was not read: no answer after 4 requests; \
resume to try again" nil)))
    ;; One resume reads it again, with a new budget (M2b5).
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))

;;;; The give-up rule after a final 412, and a hold not as it was (M2b5)

(defun techo-sync-test-given-up-412 (body &rest titles)
  "Give up a request for each of TITLES, then save BODY and answer its PUT 412.
Each title's save is refused 400, so its request ID is given up; the
save of BODY, under the Note's own title, differs from them all.
Return the requests, the refused ones first, the PUT the 412 refused
last."
  (let ((sent nil))
    (dolist (title titles)
      (techo-sync-test-save (techo-sync-test-text title techo-sync-test-fruit))
      (push (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
            sent)
      (should (eq (plist-get (techo-sync-test-record) :state) 'refused)))
    (push (techo-sync-test-refused-412 body) sent)
    (nreverse sent)))

(defun techo-sync-test-lookup-url (rid)
  "Return the URL of the lookup of the request ID RID."
  (concat "http://techo.test/v1/requests/" rid))

(defun techo-sync-test-rid (request)
  "Return the request ID REQUEST carried."
  (techo-sync-test-header request "Techo-Request-Id"))

(defun techo-sync-test-looked-up (rid answer)
  "Answer the oldest request, the lookup of RID, with ANSWER, showing m0."
  (let ((lookup (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0 answer))))
    (should (equal (list (plist-get lookup :method) (plist-get lookup :url))
                   (list "GET" (techo-sync-test-lookup-url rid))))
    lookup))

(defun techo-sync-test-unknown-request ()
  "Return a lookup's 404 `unknown_request': no change carries the ID, so far."
  (techo-sync-test-answer 404 '((code . "unknown_request"))))

(ert-deftest techo-sync-test-a-412-looks-up-the-id-given-up-before-it-merges ()
  "The give-up rule after a final 412: the head is read, then the lookup.
The ID given up is looked up.
A save refused 400 gave its request ID up; the next save's PUT meets a
412.  The head is read first, then that ID is asked, and nothing is
decided till its lookup says `unknown_request': then the file takes
both sides' lines, and the merge goes as a new request, `If-Match' the
head's revision, under the mark its read showed, with an ID of its
own.  No ID is given up any more."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                               "Bad"))
           (mine (techo-sync-test-bytes "n.org"))
           (given (techo-sync-test-rid (car sent))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (should (equal (list (techo-sync-test-urls) (techo-sync-test-bytes "n.org")
                           (plist-get (techo-sync-test-record) :state))
                     (list (list (techo-sync-test-lookup-url given)) mine 'looking)))
      (techo-sync-test-looked-up given (techo-sync-test-unknown-request))
      (should (equal (techo-sync-test-bytes "n.org")
                     (techo-sync-test-text nil "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (let ((put (techo-sync-test-request)) (record (techo-sync-test-record)))
        (should (equal (list (length techo-sync-test-wire) (techo-sync-test-put-of put))
                       (list 1 (list "\"2\"" techo-sync-test-m0
                                     "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))
        (should-not (member (techo-sync-test-rid put) (mapcar #'techo-sync-test-rid sent)))
        (should (equal (list (plist-get record :given-up) (plist-get record :kept))
                       '(nil nil)))))))

(ert-deftest techo-sync-test-each-id-given-up-is-looked-up-in-turn ()
  "Two IDs given up are asked in turn, and only then is the head decided.
Nothing else goes between: no PUT while one may still land."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                              "Bad" "Worse")))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-looked-up (techo-sync-test-rid (nth 0 sent))
                                 (techo-sync-test-unknown-request))
      (should (equal (list (techo-sync-test-puts) (plist-get (techo-sync-test-record) :state))
                     '(nil looking)))
      (techo-sync-test-looked-up (techo-sync-test-rid (nth 1 sent))
                                 (techo-sync-test-unknown-request))
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"2\"" techo-sync-test-m0
                           "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))))

(ert-deftest techo-sync-test-after-the-lookups-the-head-is-decided ()
  "Once every ID given up never landed, Decide judges the head read before.
The server holding what the save holds already: at rest on the head,
the file's bytes agreed, nothing to send.  The same lines changed: in
review, nothing sent, and a resolve sends the file on top of the
head.  Archived: a hand-off, which stops."
  (dolist (case '((((body . "* APPLES\n* pears\n* plums\n* figs\n* limes\n"))
                   idle nil nil)
                  (((body . "* THEIRS\n* pears\n* plums\n* figs\n* limes\n"))
                   review prose nil)
                  (((state . "archived")) handoff nil t)))
    (techo-sync-test-session
      (techo-sync-test-created-with techo-sync-test-fruit)
      (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                                 "Bad"))
             (mine (techo-sync-test-bytes "n.org")))
        (techo-sync-test-head-read 2 (car case))
        (techo-sync-test-looked-up (techo-sync-test-rid (car sent))
                                   (techo-sync-test-unknown-request))
        (let ((record (techo-sync-test-record)))
          (should (equal (list (car case) (plist-get record :state)
                               (plist-get (techo-sync-review-of record) :kind)
                               (and (plist-get record :stopped) t)
                               (plist-get record :given-up) (techo-sync-test-bytes "n.org")
                               techo-sync-test-wire)
                         (list (car case) (nth 1 case) (nth 2 case) (nth 3 case) nil mine nil)))
          (when (eq (nth 1 case) 'idle)
            ;; The file's bytes are agreed: they hold the head.
            (should (equal (list (plist-get (plist-get record :base) :revision)
                                 (techo-sync-pending-p record) (plist-get record :agreed-hash))
                           (list 2 nil (techo-sync-test-hash mine))))))
        (when (eq (nth 1 case) 'review)
          (techo-sync-resolve "n.org")
          (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                         (list "\"2\"" techo-sync-test-m0
                               "* APPLES\n* pears\n* plums\n* figs\n* limes\n"))))))))

(ert-deftest techo-sync-test-a-given-up-write-found-landed-stops-saying-so ()
  "A lookup that finds the given-up write landed stops the Note, in plain words.
Reading that revision back is beyond M2b: nothing is written or sent,
and a resume says the same."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                               "Bad"))
           (mine (techo-sync-test-bytes "n.org"))
           (given (techo-sync-test-rid (car sent)))
           (two (techo-sync-test-node techo-sync-test-id 2 '((title . "Bad")))))
      (techo-sync-test-head-read 2 '((title . "Bad")))
      (techo-sync-test-looked-up given (techo-sync-test-found given 2 two))
      (dotimes (_ 2)
        (let ((record (techo-sync-test-record)))
          (should (equal (list techo-sync-test-wire (techo-sync-test-bytes "n.org"))
                         (list nil mine)))
          (should (techo-sync-test-said
                   (format "\\`a write given up earlier (request %s) landed at revision 2 after \
all; reading that revision back" (regexp-quote given))
                   (plist-get record :stopped))))
        (techo-sync-resume "n.org")))))

(ert-deftest techo-sync-test-a-lookup-unanswered-is-asked-again-within-the-budget ()
  "A lookup a 5xx, a proxy's 404 or silence answers is asked again, the same.
Within the budget; past it the Note stops, saying which request was not
looked up, and a resume asks it again."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                               "Bad"))
           (given (techo-sync-test-rid (car sent))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-looked-up given (techo-sync-test-answer 404 '((code . "not_found"))))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-lookup-url given))))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) techo-sync-test-wire)
                       (list 'stalled nil)))
        (should (techo-sync-test-said
                 (format "\\`request %s, given up, was not looked up: no answer after 4 \
requests; resume to try again\\'" (regexp-quote given))
                 (plist-get record :stopped))))
      (techo-sync-resume "n.org")
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-lookup-url given))))
      ;; Its answer lost, it goes again.
      (techo-sync-test-reply '(:error timeout))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-lookup-url given))))
      (techo-sync-test-looked-up given (techo-sync-test-unknown-request))
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"2\"" techo-sync-test-m0
                           "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"))))))

(ert-deftest techo-sync-test-a-lookup-unanswered-with-no-row-stops-saying-so ()
  "A lookup's fault no row takes stops the Note in a stall's words: resume.
After a save made while looking, its budget spent; after a lost answer,
within it (no model met either).  One resume asks again, with a new
budget, as a stalled Note's does."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                               "Bad"))
           (given (techo-sync-test-rid (car sent))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-save (techo-sync-test-text nil "* APPLES\n* PEARS\n* plums\n* figs\n* limes\n"))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (should (equal (list (plist-get (techo-sync-test-record) :state)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-wire)
                     (list 'looking (format "request %s, given up, was not looked up: no answer \
after 4 requests; resume to try again" given)
                           nil)))
      (techo-sync-resume "n.org")
      (should (equal (list (techo-sync-test-urls) (plist-get (techo-sync-test-record) :sends))
                     (list (list (techo-sync-test-lookup-url given)) 1)))))
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((sent (techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                                               "Bad"))
           (given (techo-sync-test-rid (car sent))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (techo-sync-resume "n.org")
      (techo-sync-test-reply '(:error timeout))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (should (equal (list (plist-get (techo-sync-test-record) :state)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-wire)
                     (list 'looking (format "request %s, given up, was not looked up: no \
answer; resume to try again" given)
                           nil)))
      (techo-sync-resume "n.org")
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-lookup-url given)))))))

(ert-deftest techo-sync-test-a-head-not-past-an-id-given-up-decides-nothing ()
  "A head not past the revision a given-up request was sent on decides nothing.
The give-up rule: its `unknown_request' is final only when the read shows the
request can no longer apply.  The Note stops before the step, saying
so; a 412's head past it decides."
  (let* ((record (techo-sync-test-checking-412
                  :state 'looking :head (techo-sync-test-decide-head :body "a\nb\nc\nD\ne\n")
                  :save (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                  :given-up '((:rid "g1" :if-match 4 :landed nil))))
         (context (list :answer (techo-sync-test-answer 404 '((code . "unknown_request")))
                        :token 7 :rid-sent "g1" :kind 'lookup
                        :sync (list :synced techo-sync-test-m0 :left nil))))
    (should (techo-sync-test-said "not past revision 4, which a request of this Note was sent on"
                                  (plist-get (techo-sync--take record 'not-so-far context) :stop)))
    (let ((taken (techo-sync--take (plist-put (copy-sequence record) :given-up
                                              '((:rid "g1" :if-match 3 :landed nil)))
                                   'not-so-far context)))
      (should (equal (list (plist-get taken :next) (plist-get taken :stop))
                     '(merging nil))))))

(ert-deftest techo-sync-test-a-hold-not-as-it-was-goes-to-review ()
  "After a restore, a held request never landed, its node not as it was: review.
The owner's decision: a person decides, not a merge.  Nothing is sent
or written; the review, `restored', keeps the node read under the new
mark, and the person is told once.  Keeping the file sends it on top
of that node, as a new request, under the new mark; taking the
server's version writes it into the file, and sends nothing."
  (dolist (theirs '(nil t))
    (techo-sync-test-session
      (let ((techo-sync-test-change '((body . "* theirs\n"))))
        (techo-sync-test-held-put))
      (let* ((record (techo-sync-test-record)) (review (plist-get record :review)))
        (should (equal (list (plist-get record :state) (plist-get record :stopped)
                             (plist-get record :held) (plist-get record :result)
                             (plist-get review :reason) techo-sync-test-wire
                             (techo-sync-test-bytes "n.org"))
                       (list 'review nil nil 'restored nil nil
                             (techo-sync-test-text nil "* one\n"))))
        (should (equal (techo-sync-review-of record)
                       (list :kind 'restored
                             :node (techo-sync-test-parsed-node 1 "* theirs\n")
                             :mark techo-sync-test-m1)))
        (should (techo-sync-test-said "\\`n\\.org held its write on revision 1 back when the \
server was restored, and the server's version is not as it was then (it holds revision 1); \
nothing is sent or written: M-x techo-sync-resolve" (plist-get review :words)))
        (should (= 1 (techo-sync-test-told "\\`n\\.org is in review: n\\.org held its write"))))
      (let ((held (plist-get (plist-get (techo-sync-test-record) :attempt) :rid))
            (this-command (and theirs 'techo-sync-resolve)))
        (techo-sync-resolve "n.org" theirs)
        (if theirs
            (should (equal (list techo-sync-test-wire
                                 (string-suffix-p "\n#+title: Shopping\n* theirs\n"
                                                  (techo-sync-test-bytes "n.org"))
                                 (plist-get (techo-sync-test-record) :review))
                           '(nil t nil)))
          (let ((put (techo-sync-test-request)))
            (should (equal (techo-sync-test-put-of put)
                           (list "\"1\"" techo-sync-test-m1 "* one\n")))
            (should-not (equal (techo-sync-test-rid put) held))))))))

(ert-deftest techo-sync-test-a-hold-s-review-ends-at-another-restore ()
  "A held request's review ends at another restore: the hold starts again.
Its node is read again under the newest mark."
  (techo-sync-test-session
    (let ((techo-sync-test-change '((body . "* theirs\n"))))
      (techo-sync-test-held-put))
    (should (eq (plist-get (techo-sync-test-record) :state) 'review))
    (let ((m2 "00000000000000a2"))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-marked m2 (techo-sync-test-empty-page 0)))
      (techo-sync-test-read-mark m2))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :held)
                           (plist-get record :review) (techo-sync-test-urls))
                     (list 'checking t nil (list (techo-sync-test-node-url))))))))

;;;; M2b5 round 2

(defun techo-sync-test-looking (&rest titles)
  "Give up a request for each of TITLES, meet a 412, and read the head.
The head changed another line than the save's.  The Note is then
looking up the first ID given up.  Return the requests given up."
  (techo-sync-test-created-with techo-sync-test-fruit)
  (let ((sent (apply #'techo-sync-test-given-up-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
                     (or titles '("Bad")))))
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (butlast sent)))

(ert-deftest techo-sync-test-a-restore-learnt-while-looking-holds-the-request ()
  "A restore learnt while the give-up rule's lookups are out holds it.
The request is held: no stop.
The lookup's answer shows a new mark and is set aside; the sync's read
shows the restore.  The upload table has no row for it in `looking'
outside a hold, so the shell takes it as in `checking': the request is
held, and its node read again."
  (techo-sync-test-session
    (techo-sync-test-looking)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-unknown-request)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :held)
                           (plist-get record :head) (plist-get record :stopped)
                           (techo-sync-test-urls))
                     (list 'checking t nil nil (list (techo-sync-test-node-url))))))))

(ert-deftest techo-sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve ()
  "A save in a held request's review is kept, and nothing is sent; no stop.
Its body, title and tags are the latest save.  Then resolve keeps the
file, sending what was saved on the review's version, or takes the
server's version into the file."
  (dolist (theirs '(nil t))
    (techo-sync-test-session
      (let ((techo-sync-test-change '((body . "* theirs\n"))))
        (techo-sync-test-held-put))
      (let ((text (techo-sync-test-text "Mine" "* two\n" "[\"x\"]")))
        (techo-sync-test-save text)
        (let ((record (techo-sync-test-record)))
          (should (equal (list (plist-get record :state) (plist-get record :stopped)
                               (plist-get (techo-sync-review-of record) :kind)
                               (plist-get (plist-get record :save) :body)
                               (plist-get (plist-get record :save) :title)
                               (plist-get (plist-get record :save) :tags)
                               (plist-get record :hash) techo-sync-test-wire)
                         (list 'review nil 'restored "* two\n" "Mine" ["x"]
                               (techo-sync-test-hash text) nil)))))
      (let ((this-command (and theirs 'techo-sync-resolve)))
        (techo-sync-resolve "n.org" theirs))
      (if theirs
          (should (equal (list techo-sync-test-wire
                               (string-suffix-p "\n#+title: Shopping\n* theirs\n"
                                                (techo-sync-test-bytes "n.org"))
                               (plist-get (techo-sync-test-record) :review))
                         '(nil t nil)))
        (let ((put (techo-sync-test-request)))
          (should (equal (list (techo-sync-test-put-of put)
                               (alist-get 'title (techo-sync-test-body put)))
                         (list (list "\"1\"" techo-sync-test-m1 "* two\n") "Mine"))))))))

(ert-deftest techo-sync-test-a-save-in-a-hold-s-review-keeps-an-acknowledgment-it-holds ()
  "A save kept in a held request's review keeps a tag acknowledgment of its tags.
As the review rows do: the same raw tags as a set keep it; others drop it."
  (let ((record (list :machine 'upload :state 'review :generation 3 :tag-ack '(["X"] . ["x"])
                      :save '(:body "a\n" :tags ["X" "y"]))))
    (should (equal (mapcar (lambda (tags)
                             (let ((kept (techo-sync--review-save record (list :body "b\n" :tags tags))))
                               (list (plist-get kept :tag-ack) (plist-get kept :generation)
                                     (plist-get (plist-get kept :save) :body))))
                           '(["y" "X"] ["z"]))
                   '(((["X"] . ["x"]) 4 "b\n") (nil 4 "b\n"))))))

(ert-deftest techo-sync-test-lookups-past-the-budget-say-how-many-are-left ()
  "Three IDs given up, their lookups answered, stall at the budget: words say so.
The stall names how many are still to look up, not an unanswered
request; one resume goes on."
  (techo-sync-test-session
    (let ((given (mapcar #'techo-sync-test-rid (techo-sync-test-looking "Bad" "Worse" "Worst"))))
      (techo-sync-test-looked-up (nth 0 given) (techo-sync-test-unknown-request))
      (techo-sync-test-looked-up (nth 1 given) (techo-sync-test-unknown-request))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :stopped)
                             techo-sync-test-wire)
                       '(stalled "its budget of 4 requests is spent, with 1 request given up \
still to look up; resume to go on" nil))))
      (techo-sync-resume "n.org")
      (techo-sync-test-looked-up (nth 2 given) (techo-sync-test-unknown-request))
      (should (equal (plist-get (techo-sync-test-request) :method) "PUT")))))

(ert-deftest techo-sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up ()
  "A lookup whose last fault is a 404 not Techo's stalls saying it was not looked up."
  (techo-sync-test-session
    (let ((given (techo-sync-test-rid (car (techo-sync-test-looking)))))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (techo-sync-test-looked-up given (techo-sync-test-answer 404 '((code . "not_found"))))
      (should (equal (list (plist-get (techo-sync-test-record) :state)
                           (plist-get (techo-sync-test-record) :stopped))
                     (list 'stalled (format "request %s, given up, was not looked up: no answer \
after 4 requests; resume to try again" given)))))))

(ert-deftest techo-sync-test-a-lookup-stall-names-no-echo-of-the-put ()
  "A PUT's answer without the echo, then its 412, names no echo at a lookup's stall."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-save (techo-sync-test-text "Bad" techo-sync-test-fruit))
    (let ((given (techo-sync-test-rid (techo-sync-test-reply
                                       (techo-sync-test-echoed 400 '((code . "invalid_request")))))))
      (techo-sync-test-save (techo-sync-test-text nil "* APPLES\n* pears\n* plums\n* figs\n* limes\n"))
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2)))
      (should (eql (plist-get (techo-sync-test-record) :unechoed) 1))
      (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
      (techo-sync-test-looked-up given (techo-sync-test-answer 503 '((code . "unavailable"))))
      (should (equal (list (plist-get (techo-sync-test-record) :state)
                           (plist-get (techo-sync-test-record) :stopped))
                     (list 'stalled (format "request %s, given up, was not looked up: no answer \
after 4 requests; resume to try again" given)))))))

(ert-deftest techo-sync-test-a-lookup-with-an-id-pending-merges-nothing ()
  "Decide's merge is made only when its judgement can be used.
Not while a given-up ID is still to look up after the answer; once the
last one is answered, it is."
  (let ((record (techo-sync-test-checking-412
                 :state 'looking :head (techo-sync-test-decide-head :body "a\nb\nc\nD\ne\n")
                 :save (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                 :given-up '((:rid "g1" :if-match 3 :landed nil) (:rid "g2" :if-match 3 :landed nil))))
        (context (list :answer (techo-sync-test-answer 404 '((code . "unknown_request")))
                       :token 7 :rid-sent "g1" :kind 'lookup
                       :sync (list :synced techo-sync-test-m0 :left nil)))
        (decide (symbol-function 'techo-sync-decide)) (made 0))
    (cl-letf (((symbol-function 'techo-sync-decide)
               (lambda (&rest args) (cl-incf made) (apply decide args))))
      (techo-sync-facts record 'not-so-far context)
      (techo-sync-facts record 'fault (plist-put (copy-sequence context) :answer
                                                 (techo-sync-test-answer 503)))
      (should (= made 0))
      (techo-sync-facts (plist-put (copy-sequence record) :given-up
                                   '((:rid "g1" :if-match 3 :landed nil)))
                        'not-so-far context)
      (should (= made 1)))))

(ert-deftest techo-sync-test-a-held-lookup-fault-keeps-the-tables-words ()
  "A held request's given-up lookup, a fault no row takes: the table's words.
The words for the give-up rule's lookup after a 412 are for a Note held by no
restore."
  (let ((record (techo-sync-test-checking-412
                 :state 'looking :held t :outcome nil
                 :given-up '((:rid "g1" :if-match 3 :landed nil)))))
    (should (techo-sync-test-said
             "no row for state `looking' and event `fault'"
             (plist-get (techo-sync--take
                         record 'fault
                         (list :answer (techo-sync-test-answer 503) :token 7 :rid-sent "g1"
                               :kind 'lookup
                               :sync (list :synced techo-sync-test-m1
                                           :left (list techo-sync-test-m0))))
                        :stop)))))

(ert-deftest techo-sync-test-a-hold-s-review-says-a-change-of-life ()
  "A held request's review of a node archived, trashed or moved says so.
And what a resolve then does each way."
  (dolist (case '((((state . "archived")) "archived")
                  (((state . "trashed")) "trashed")
                  (((parent . "019ae000-0000-7000-8000-0000000000ff")) "moved")))
    (techo-sync-test-session
      (let ((techo-sync-test-change (car case)))
        (techo-sync-test-held-put))
      (let ((words (plist-get (plist-get (techo-sync-test-record) :review) :words)))
        (should (equal (list (cadr case)
                             (and (techo-sync-test-said
                              (format "it holds revision 1), %s on the server meanwhile: keeping \
the file is refused, or writes into the %s Note, and taking the server's version leaves the \
Note behind, %s; nothing is sent or written" (cadr case) (cadr case) (cadr case))
                              words)
                                  t))
                       (list (cadr case) t)))))))

(ert-deftest techo-sync-test-a-merge-s-write-held-says-why-in-words ()
  "A merge whose file changed under its write waits, in words, not a signal.
The next poll retires its intent and makes the merge again."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (cl-letf (((symbol-function 'techo-note-write)
               (lambda (file &rest _) (signal 'techo-note-changed-underneath (list file)))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"))))
    (let ((held (plist-get (techo-sync-test-record) :apply-held)))
      (should (equal held "n.org changed while the merge was written: the next poll makes it \
again")))
    (techo-sync-poll)
    (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))))

(ert-deftest techo-sync-test-a-dropped-merge-intent-says-the-merge ()
  "A merge's intent whose file changed since is dropped, its words the merge's.
The merge is then made again from the file as it is."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((techo-note-sync-function (lambda (_) (error "A stand-in failure"))))
      (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"))))
    (should (plist-get (techo-sync-test-record) :intent))
    (with-temp-file "m.org"
      (insert (techo-sync-test-text nil "* APPLES\n* pears\n* plums\n* figs\n* limes\n* other\n")))
    (rename-file "m.org" "n.org" t)
    (techo-sync-poll)
    (should (= 1 (techo-sync-test-told "\\`n\\.org changed after Techo began to write the merge \
into it: that write is dropped\\'")))
    (should (equal (alist-get 'body (techo-sync-test-body (techo-sync-test-request)))
                   "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n* other\n"))))

;;;; Undoing a merge (M2b4)

(defconst techo-sync-test-mine "* APPLES\n* pears\n* plums\n* figs\n* limes\n"
  "The body of n.org's save that meets a 412 in the undo specs.")

(defconst techo-sync-test-theirs "* apples\n* pears\n* PLUMS\n* figs\n* limes\n"
  "The head's body, revision 2, in the undo specs.")

(defconst techo-sync-test-both "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n"
  "The merge of `techo-sync-test-mine' and `techo-sync-test-theirs'.")

(defconst techo-sync-test-first-id "019ae000-0000-7000-8000-000000000000"
  "A Note's ID before `techo-sync-test-id' in the store's order.")

(defun techo-sync-test-first-text (&optional body)
  "Return the text of a.org, whose ID is `techo-sync-test-first-id', with BODY."
  (string-replace techo-sync-test-id techo-sync-test-first-id (techo-sync-test-text nil body)))

(defun techo-sync-test-merged (&optional land)
  "Merge n.org after a 412: its save `techo-sync-test-mine', the head's revision 2.
The file takes the merge, `techo-sync-test-both', which goes on the
wire; LAND answers it, revision 3.  Return the file's text before the
merge."
  (techo-sync-test-created-with techo-sync-test-fruit)
  (techo-sync-test-refused-412 techo-sync-test-mine)
  (let ((mine (techo-sync-test-bytes "n.org")))
    (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
    (should (equal (techo-sync-test-bytes "n.org") (techo-sync-test-text nil techo-sync-test-both)))
    (when land
      (techo-sync-test-reply (techo-sync-test-echoed
                              200 (techo-sync-test-node techo-sync-test-id 3
                                                        `((body . ,techo-sync-test-both)))))
      (should (equal (list (plist-get (techo-sync-test-record) :state) techo-sync-test-wire)
                     '(idle nil))))
    mine))

(defun techo-sync-test-merged-behind-another ()
  "Merge n.org after a 412 while a.org, first in the store's order, is due a PUT.
a.org's save, made while n.org's head read is out, takes the wire once
the merge is in n.org's file, so the merge is not sent.  Return n.org's
text before the merge."
  (techo-sync-test-created-with techo-sync-test-fruit)
  (techo-sync-test-save (techo-sync-test-first-text) "a.org")
  (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                      techo-sync-test-first-id 1)))
  (techo-sync-test-refused-412 techo-sync-test-mine)
  (let ((mine (techo-sync-test-bytes "n.org")))
    (techo-sync-test-save (techo-sync-test-first-text "* mine\n") "a.org")
    (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
    (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-urls)
                         (plist-get (techo-sync-test-record) :state)
                         (techo-sync-pending-p (techo-sync-test-record)))
                   (list (techo-sync-test-text nil techo-sync-test-both)
                         (list (concat "http://techo.test/v1/nodes/" techo-sync-test-first-id))
                         'idle t)))
    mine))

(ert-deftest techo-sync-test-what-an-undo-refuses ()
  "An undo is refused, saying why: the first cause, in plain words.
No merge to undo; the Note stopped; in review; to settle since the
feed started again; not at rest, a request of it out or not settled; a
buffer's unsaved edits; a file that cannot be read, or that no longer
holds the merge.  A Note at rest whose file holds its merge is not
refused."
  (techo-sync-test-session
    (techo-sync-test-merged t)
    (let ((record (techo-sync-test-record)) (read (techo-note-read "n.org"))
          (other (list :text (techo-sync-test-text nil (concat techo-sync-test-both "* more\n"))
                       :hash "h")))
      (should-not (techo-sync-undo-problem record read))
      (dolist (case `((,(plist-put (copy-sequence record) :merge nil) ,read nil
                       "\\`n\\.org has no merge to undo\\'")
                      (,(plist-put (copy-sequence record) :stopped "a stand-in stop") ,read nil
                       "\\`n\\.org's merge cannot be undone now: the Note is stopped\\'")
                      (,(plist-put (copy-sequence record) :review '(:revision 3 :words "w")) ,read nil
                       "\\`n\\.org is in review: resolve it first, with M-x techo-sync-resolve\\'")
                      (,(plist-put (copy-sequence record) :settle t) ,read nil
                       "\\`n\\.org is to be read again since the feed started again: undo once \
that read settles it\\'")
                      (,(plist-put (copy-sequence record) :state 'waiting) ,read nil
                       "\\`n\\.org has a request out or not settled: wait for its answer, then \
undo\\'")
                      (,(plist-put (copy-sequence record) :in-flight 7) ,read nil
                       "\\`n\\.org has a request out or not settled")
                      (,record ,read t
                       "\\`n\\.org has unsaved edits in a buffer: revert them, then undo\\'")
                      (,record nil nil "\\`n\\.org cannot be read: make it readable, then undo\\'")
                      (,record ,other nil
                       "\\`n\\.org changed since the merge, so there is nothing to undo safely\\'")))
        (should (equal (list (nth 3 case)
                             (and (techo-sync-test-said (nth 3 case)
                                                        (techo-sync-undo-problem
                                                         (nth 0 case) (nth 1 case) (nth 2 case)))
                                  t))
                       (list (nth 3 case) t)))))))

(ert-deftest techo-sync-test-an-undo-before-the-merge-is-sent ()
  "An undo before the merge's request goes: the file as before, in review.
The file holds what it held before the merge, the record keeps no
undo, and the review rests on the head, revision 2, under the mark its
read showed.  Nothing is sent, now or once the wire is free.  The
person is told, naming resolve, and so does `techo-sync-behind'.
Resolved keeping the file, the file goes on top of the head; taking
the server's version writes the head into the file, and sends nothing."
  (dolist (theirs '(nil t))
    (techo-sync-test-session
      (let ((mine (techo-sync-test-merged-behind-another)))
        (techo-sync-undo-merge "n.org")
        (let ((record (techo-sync-test-record)))
          (should (equal (list theirs (techo-sync-test-bytes "n.org") (plist-get record :merge)
                               (techo-sync-review-of record) (plist-get record :intent)
                               (plist-get record :state) (length techo-sync-test-wire))
                         (list theirs mine nil
                               (list :kind 'undone
                                     :node (techo-sync-test-parsed-node 2 techo-sync-test-theirs)
                                     :mark techo-sync-test-m0)
                               nil 'idle 1))))
        (should (= 1 (techo-sync-test-told "\\`n\\.org is in review: n\\.org holds again what it \
held before the merge of the server's revision 2; nothing is sent till it is resolved on the \
server's revision 2: M-x techo-sync-resolve keeps the file")))
        (should (techo-sync-test-said "\\`in review, revision 2: .*C-u M-x techo-sync-resolve"
                                      (techo-sync-behind "n.org")))
        (techo-sync-test-reply (techo-sync-test-echoed
                                200 (techo-sync-test-node techo-sync-test-first-id 2
                                                          '((body . "* mine\n")))))
        (techo-sync-push)
        (should-not techo-sync-test-wire)
        (if theirs
            (progn
              (let ((this-command 'techo-sync-resolve)) (techo-sync-resolve "n.org" t))
              (should (equal (list (string-suffix-p techo-sync-test-theirs
                                                    (techo-sync-test-bytes "n.org"))
                                   techo-sync-test-wire (plist-get (techo-sync-test-record) :review)
                                   (techo-sync-pending-p (techo-sync-test-record)))
                             '(t nil nil nil))))
          (techo-sync-resolve "n.org")
          (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                         (list "\"2\"" techo-sync-test-m0 techo-sync-test-mine))))))))

(ert-deftest techo-sync-test-an-undo-after-the-merge-landed ()
  "An undo after the merge landed: the file as before, the review on the merge.
The merge's request answered, revision 3, the record still keeps its
undo.  Undone: the file holds what it held before the merge, the
review rests on revision 3, the merge as the server holds it, and
nothing is sent.  Resolved keeping the file, the file goes on top of
revision 3."
  (techo-sync-test-session
    (let ((mine (techo-sync-test-merged t)))
      (should (eql (plist-get (plist-get (techo-sync-test-record) :merge) :revision) 2))
      (techo-sync-undo-merge "n.org")
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :merge)
                             (plist-get (plist-get (techo-sync-review-of record) :node) :revision)
                             (plist-get (techo-sync-review-of record) :kind) techo-sync-test-wire)
                       (list mine nil 3 'undone nil))))
      (techo-sync-push)
      (should-not techo-sync-test-wire)
      (techo-sync-resolve "n.org")
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"3\"" techo-sync-test-m0 techo-sync-test-mine))))))

(ert-deftest techo-sync-test-an-open-buffer-takes-the-undo ()
  "The Note's one unmodified buffer takes the undo, run as the command.
It holds what the file holds, not modified, marked saved, nothing to
undo.  Called inside another command, the undo is held: neither the
buffer nor the file changes, and the person is told why."
  (techo-sync-test-session
    (let* ((mine (techo-sync-test-merged t)) (merged (techo-sync-test-bytes "n.org"))
           (buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (let ((this-command 'query-replace)) (techo-sync-undo-merge "n.org"))
            (should (equal (list (with-current-buffer buffer (buffer-string))
                                 (techo-sync-test-bytes "n.org")
                                 (plist-get (techo-sync-test-record) :review))
                           (list merged merged nil)))
            (should (= 1 (techo-sync-test-told "\\`n\\.org: the merge was not undone: Emacs is in \
the middle of a command: M-x techo-sync-undo-merge tries again\\'")))
            (let ((this-command 'techo-sync-undo-merge)) (techo-sync-undo-merge "n.org"))
            (should (equal (techo-sync-test-bytes "n.org") mine))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state techo-sync-test-mine)
                             '(t t nil t nil))))
            (should (eq (plist-get (techo-sync-review-of (techo-sync-test-record)) :kind) 'undone)))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-an-undo-refused-changes-nothing ()
  "An undo refused changes nothing, sends nothing, and says why.
Unsaved edits in its buffer; the merge's request on the wire; the file
changed by another program since the merge; a Note with no merge; a
file not synced."
  (dolist (case '(unsaved out changed none not-synced))
    (techo-sync-test-session
      (let ((buffer nil) (file "n.org"))
        (pcase case
          ('out (techo-sync-test-merged))
          ('none (techo-sync-test-created))
          (_ (techo-sync-test-merged t)))
        (pcase case
          ('unsaved (setq buffer (techo-sync-test-edited "n.org")))
          ('changed (with-temp-file "m.org"
                      (insert (techo-sync-test-text nil (concat techo-sync-test-both "* more\n"))))
                    (rename-file "m.org" "n.org" t))
          ('not-synced (setq file "m.org")
                       (write-region "#+title: M\n" nil file nil 'silent)))
        (unwind-protect
            (let ((record (techo-sync-test-record)) (bytes (techo-sync-test-bytes "n.org"))
                  (wire techo-sync-test-wire) (log techo-sync-log))
              (techo-sync-undo-merge file)
              (should (equal (list case (techo-sync-test-record) (techo-sync-test-bytes "n.org")
                                   techo-sync-test-wire)
                             (list case record bytes wire)))
              (should (equal (list case
                                   (and
                                    (techo-sync-test-said
                                     (pcase case
                                       ('unsaved "\\`n\\.org has unsaved edits in a buffer: revert \
them, then undo\\'")
                                       ('out "\\`n\\.org has a request out or not settled")
                                       ('changed "\\`n\\.org changed since the merge")
                                       ('none "\\`n\\.org has no merge to undo\\'")
                                       ('not-synced "\\`m\\.org is not synced: there is no merge to \
undo\\'"))
                                     (nth 2 (car techo-sync-log)))
                                    t)
                                   (length techo-sync-log))
                             (list case t (1+ (length log))))))
          (when buffer (techo-sync-test-kill buffer)))))))

(ert-deftest techo-sync-test-a-save-that-changes-the-body-drops-the-undo ()
  "A save whose Note is not the merge's drops its undo: none is left.
Another body, another title or other tags; the same bytes keep it, and
the undo is then made: a kept undo record can always be undone."
  (dolist (case '(body title tags same))
    (techo-sync-test-session
      (techo-sync-test-merged t)
      (techo-sync-test-save (pcase case
                              ('body (techo-sync-test-text nil (concat techo-sync-test-both
                                                                       "* more\n")))
                              ('title (techo-sync-test-text "Other" techo-sync-test-both))
                              ('tags (techo-sync-test-text nil techo-sync-test-both "[\"x\"]"))
                              ('same (techo-sync-test-text nil techo-sync-test-both))))
      (should (equal (list case (and (plist-get (techo-sync-test-record) :merge) t))
                     (list case (eq case 'same))))
      (if (eq case 'same)
          (progn (techo-sync-undo-merge "n.org")
                 (should (eq (plist-get (techo-sync-review-of (techo-sync-test-record)) :kind)
                             'undone)))
        (techo-sync-undo-merge "n.org")
        (should (techo-sync-test-said "\\`n\\.org has no merge to undo"
                                      (nth 2 (car techo-sync-log))))))))

(ert-deftest techo-sync-test-an-undo-cut-before-its-write-keeps-the-merge ()
  "An undo cut after its intent, before its write, leaves the merge in the file.
Meanwhile the Note is in review, and sends nothing.  The next poll
finds the file as it was: the intent and the review go, the undo
record stays, and the undo can be made again.  The file changed by
another program meanwhile: the write is dropped, and the undo record
with it, and the Note stays in review."
  (dolist (changed '(nil t))
    (techo-sync-test-session
      (let ((mine (techo-sync-test-merged t)) (merged (techo-sync-test-bytes "n.org")))
        (catch 'cut
          (cl-letf (((symbol-function 'techo-note-write) (lambda (&rest _) (throw 'cut nil))))
            (techo-sync-undo-merge "n.org")))
        (let ((record (techo-sync-test-record)))
          (should (equal (list changed (techo-sync-test-bytes "n.org")
                               (plist-get (plist-get record :intent) :undo)
                               (plist-get (techo-sync-review-of record) :kind)
                               (and (plist-get record :merge) t))
                         (list changed merged t 'undone t))))
        (techo-sync-push)
        (should-not techo-sync-test-wire)
        (when changed
          (with-temp-file "m.org"
            (insert (techo-sync-test-text nil (concat techo-sync-test-both "* more\n"))))
          (rename-file "m.org" "n.org" t))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-empty-page 0))
        (let ((record (techo-sync-test-record)))
          (should (equal (list changed (plist-get record :intent) (and (plist-get record :review) t)
                               (and (plist-get record :merge) t) techo-sync-test-wire)
                         (list changed nil changed (not changed) nil))))
        (when changed
          (should (techo-sync-test-said "\\`in review, revision 3: n\\.org changed while Techo was \
undoing its merge, so it holds neither the merge nor what it held before; nothing is sent till it \
is resolved on the server's revision 3: M-x techo-sync-resolve"
                                        (techo-sync-behind "n.org"))))
        (unless changed
          (techo-sync-undo-merge "n.org")
          (should (equal (techo-sync-test-bytes "n.org") mine)))))))

(ert-deftest techo-sync-test-an-undo-cut-after-its-write-is-taken-at-the-poll ()
  "An undo cut after its write, before its acknowledgement, is taken at the poll.
Meanwhile the Note is in review and sends nothing, though its record
still holds the merge as its latest save.  The next poll finds the
file as the write left it: the undo is acknowledged, its record
dropped, the file's text the latest save, and the Note stays in
review; resolved keeping the file, that text goes.  So it is when the
write's directory sync fails."
  (dolist (how '(cut unsynced))
    (techo-sync-test-session
      (let ((mine (techo-sync-test-merged t)) (write (symbol-function 'techo-note-write)))
        (pcase how
          ('cut (catch 'cut
                  (cl-letf (((symbol-function 'techo-note-write)
                             (lambda (&rest args) (apply write args) (throw 'cut nil))))
                    (techo-sync-undo-merge "n.org"))))
          ('unsynced (let ((techo-note-sync-function (lambda (_) (error "A stand-in failure"))))
                       (techo-sync-undo-merge "n.org"))))
        (let ((record (techo-sync-test-record)))
          (should (equal (list how (techo-sync-test-bytes "n.org") (and (plist-get record :intent) t)
                               (plist-get (techo-sync-review-of record) :kind)
                               (plist-get (plist-get record :save) :body))
                         (list how mine t 'undone techo-sync-test-both))))
        (techo-sync-push)
        (should-not techo-sync-test-wire)
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-empty-page 0))
        (let ((record (techo-sync-test-record)))
          (should (equal (list how (plist-get record :intent) (plist-get record :merge)
                               (plist-get (plist-get record :save) :body) (plist-get record :hash)
                               (plist-get (techo-sync-review-of record) :kind) techo-sync-test-wire)
                         (list how nil nil techo-sync-test-mine (techo-sync-test-hash mine) 'undone
                               nil))))
        (techo-sync-resolve "n.org")
        (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                       (list "\"3\"" techo-sync-test-m0 techo-sync-test-mine)))))))

(ert-deftest techo-sync-test-an-undone-review-meets-a-later-restore ()
  "An undone merge's review stays through a later restore; resolved after it.
The Note is to settle, its review kept.  Resolved before its read,
keeping the file is not refused: it waits for the read, which confirms
the base, and the file then goes under the new mark.  Not resolved,
the read confirms the base and the review stays, on the new mark:
nothing is sent till it is resolved, then the file goes under it."
  (dolist (before-read '(t nil))
    (techo-sync-test-session
      (let ((m2 "00000000000000a2"))
        (techo-sync-test-merged t)
        (techo-sync-undo-merge "n.org")
        (techo-store-put-sync techo-sync--store
                              (thread-first (techo-store-sync techo-sync--store)
                                            (plist-put :suspect m2) (plist-put :round 1)))
        (techo-sync-push)
        (techo-sync-test-read-mark m2)
        (should (equal (list before-read (plist-get (techo-sync-test-record) :settle)
                             (plist-get (techo-sync-review-of (techo-sync-test-record)) :kind))
                       (list before-read t 'undone)))
        (when before-read
          (techo-sync-resolve "n.org")
          (should (equal (list (plist-get (techo-sync-test-record) :review) techo-sync-test-wire)
                         '(nil nil))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-marked m2 (techo-sync-test-latest-answer "c7" 7)))
        (techo-sync-test-reply (techo-sync-test-marked
                                m2 (techo-sync-test-answer
                                    200 (techo-sync-test-node techo-sync-test-id 3
                                                              `((body . ,techo-sync-test-both))))))
        (unless before-read
          (let ((record (techo-sync-test-record)))
            (should (equal (list (plist-get record :settle) (techo-sync-review-of record)
                                 (techo-sync-test-puts))
                           (list nil (list :kind 'undone
                                           :node (techo-sync-test-parsed-node 3 techo-sync-test-both)
                                           :mark m2)
                                 nil))))
          (techo-sync-test-reply (techo-sync-test-marked m2 (techo-sync-test-empty-page 7)))
          (techo-sync-resolve "n.org"))
        (should (equal (list before-read (mapcar (lambda (e) (techo-sync-test-put-of (car e)))
                                                 (techo-sync-test-puts)))
                       (list before-read (list (list "\"3\"" m2 techo-sync-test-mine)))))))))

;; Round 2 of M2b4 (the review): a resolve waits for an undo's
;; acknowledgement; a gone Note; two merges in a row; the server's
;; TECHO_AT; a blocked undo.

(ert-deftest techo-sync-test-a-resolve-waits-for-an-undo-not-acknowledged ()
  "An undo whose sync failed is not resolved till the poll acknowledges it.
Either way out is refused, nothing is sent or written, and the person
is told why, in words of the undo.  The poll acknowledges the undo,
the Note still in review, and says so; keeping the file then sends it."
  (techo-sync-test-session
    (let ((mine (techo-sync-test-merged t)))
      (let ((techo-note-sync-function (lambda (_) (error "A stand-in failure"))))
        (techo-sync-undo-merge "n.org"))
      (dolist (theirs '(nil t))
        (let ((record (techo-sync-test-record)))
          (let ((this-command (and theirs 'techo-sync-resolve)))
            (techo-sync-resolve "n.org" theirs))
          (should (equal (list theirs (techo-sync-test-record) (techo-sync-test-bytes "n.org")
                               techo-sync-test-wire)
                         (list theirs record mine nil)))
          (should (equal (list theirs (and (techo-sync-test-said "\
\\`the undo of n\\.org's merge is not acknowledged yet: the next poll decides it\\'"
                                                                 (nth 2 (car techo-sync-log)))
                                           t))
                         (list theirs t)))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-empty-page 0))
      (should (equal (list (plist-get (techo-sync-test-record) :intent)
                           (techo-sync-test-told "\\`n\\.org is in review: n\\.org holds again"))
                     '(nil 1)))
      (techo-sync-resolve "n.org")
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"3\"" techo-sync-test-m0 techo-sync-test-mine))))))

(defun techo-sync-test-gone ()
  "Answer a poll's page that deletes n.org's node: the Note is gone."
  (techo-sync-poll)
  (techo-sync-test-reply (techo-sync-test-items
                          (techo-sync-test-item 1 techo-sync-test-id 4 "delete" :null)))
  (should (plist-get (techo-sync-test-record) :gone)))

(ert-deftest techo-sync-test-a-gone-note-is-not-undone-nor-taken ()
  "A Note whose node is gone on the server: its merge is not undone.
Undone before the node went, its review does not take the server's
version, which the server no longer holds.  Either way nothing changes,
nothing is sent, and the person is told why.  At rest, the purge moved
its file to its local trash, where the record finds it; in review, it
stayed (M2d1)."
  (dolist (undone '(nil t))
    (techo-sync-test-session
      (techo-sync-test-merged t)
      (when undone (techo-sync-undo-merge "n.org"))
      (techo-sync-test-gone)
      (let* ((record (techo-sync-test-record)) (file (plist-get record :file))
             (bytes (techo-sync-test-bytes file)))
        (should (equal (list undone (file-name-nondirectory file))
                       (list undone (if undone "n.org" "n.org_trash"))))
        (if undone
            (let ((this-command 'techo-sync-resolve)) (techo-sync-resolve file t))
          (techo-sync-undo-merge file))
        (should (equal (list undone (techo-sync-test-record) (techo-sync-test-bytes file)
                             techo-sync-test-wire)
                       (list undone record bytes nil)))
        (should (equal (list undone
                             (and (techo-sync-test-said
                                   (if undone
                                       "\\`n\\.org is gone on the server, so there is no server \
version to take: its node was deleted on the server (delete)\\'"
                                     "\\`n\\.org is gone on the server, so its merge cannot be \
undone: its node was deleted on the server (delete)\\'")
                                   (nth 2 (car techo-sync-log)))
                                  t))
                       (list undone t)))))))

(ert-deftest techo-sync-test-an-undo-after-two-merges-reaches-the-saved-text ()
  "The merge's request meets a 412 again and merges again: the undo reaches both.
The second merge's local side is the first merge, so its undo record
keeps the first's: the text saved and the base it was made on.  It
carries the second head and merge, their revision and the second
merge's hunks.  Undone, the file holds the text saved; kept, it goes on
top of the merge the server holds."
  (techo-sync-test-session
    (let ((mine (techo-sync-test-merged)) (both "* APPLES\n* pears\n* PLUMS\n* figs\n* LIMES\n"))
      (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
      (techo-sync-test-head-read 3 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* LIMES\n")))
      (techo-sync-test-reply (techo-sync-test-echoed
                              200 (techo-sync-test-node techo-sync-test-id 4 `((body . ,both)))))
      (let ((undo (plist-get (techo-sync-test-record) :merge)))
        (should (equal (list (plist-get (plist-get undo :base) :revision)
                             (plist-get (plist-get undo :local) :body)
                             (plist-get (plist-get undo :remote) :revision)
                             (plist-get (plist-get undo :merged) :body)
                             (plist-get undo :revision) (plist-get undo :hunks))
                       (list 1 techo-sync-test-mine 3 both 3 '((local 0 1) (remote 4 5))))))
      (techo-sync-undo-merge "n.org")
      (should (equal (techo-sync-test-bytes "n.org") mine))
      (techo-sync-resolve "n.org")
      (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                     (list "\"4\"" techo-sync-test-m0 techo-sync-test-mine))))))

(ert-deftest techo-sync-test-an-undo-puts-back-the-files-own-techo-at ()
  "An undo puts back the file's own TECHO_AT, as it was before the merge.
The merge brought the head's; undone, the file has none again, and
keeping the file sends it on top of the merge the server holds, the
TECHO_AT taken out: props `{}' (M3a1)."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 techo-sync-test-mine)
    (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)
                                   (props . ((at . "2026-12-01")))))
    (techo-sync-test-reply (techo-sync-test-echoed
                            200 (techo-sync-test-node techo-sync-test-id 3
                                                      `((body . ,techo-sync-test-both)
                                                        (props . ((at . "2026-12-01")))))))
    (techo-sync-undo-merge "n.org")
    (should (equal (list (string-search "TECHO_AT" (techo-sync-test-bytes "n.org"))
                         (string-suffix-p techo-sync-test-mine (techo-sync-test-bytes "n.org")))
                   '(nil t)))
    (techo-sync-resolve "n.org")
    (let ((put (techo-sync-test-request)))
      (should (equal (list (techo-sync-test-put-of put) (assq 'props (techo-sync-test-body put)))
                     (list (list "\"3\"" techo-sync-test-m0 techo-sync-test-mine) '(props)))))))

(ert-deftest techo-sync-test-a-blocked-undo-changes-nothing ()
  "A read-only file holds the undo as it holds a feed write: nothing is replaced.
The file keeps the merge, the Note is in no review and keeps its undo
record, nothing is sent, and the person is told to run the undo again
once the file is writable; a poll never does."
  (techo-sync-test-session
    (techo-sync-test-merged t)
    (let ((merged (techo-sync-test-bytes "n.org")))
      (techo-sync-test-blocking 'file-unwritable (lambda () (techo-sync-undo-merge "n.org")))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (plist-get record :review)
                             (and (plist-get record :merge) t) (plist-get record :intent)
                             techo-sync-test-wire)
                       (list merged nil t nil nil))))
      (should (techo-sync-test-said "\\`n\\.org: the merge was not undone: n\\.org is read-only, \
and Techo's write would replace it all the same \\[file-unwritable\\]: make it writable, then run \
M-x techo-sync-undo-merge again\\'" (nth 2 (car techo-sync-log)))))))

;;;; Blocked writes (M1c2)

(defconst techo-sync-test-blocked-words
  '((file-hard-linked . "n.org has a second name, a hard link, and Techo's \
write would leave that name with the old text [file-hard-linked]: remove the \
other name, then poll again")
    (file-owner . "n.org belongs to another user, and Techo's write would make \
it yours [file-owner]: change its owner, then poll again")
    (file-unwritable . "n.org is read-only, and Techo's write would replace it \
all the same [file-unwritable]: make it writable, then poll again")
    (directory-unwritable . "n.org is in a read-only directory, and Techo's \
write needs to make a new file there [directory-unwritable]: make the \
directory writable, then poll again"))
  "What the person is told when each cause blocks the write of n.org.")

(defun techo-sync-test-blocking (reason function)
  "Call FUNCTION while REASON blocks the write of n.org; then take it away.
A hard link, a read-only file and a read-only directory are real.
Another owner is stubbed: `user-uid' answers another user's ID."
  (let ((uid (user-uid)))
    (pcase reason
      ('file-hard-linked (add-name-to-file "n.org" "other-name.org"))
      ('file-unwritable (set-file-modes "n.org" #o444))
      ('directory-unwritable (set-file-modes "." #o555)))
    (unwind-protect
        (cl-letf (((symbol-function 'user-uid)
                   (lambda () (if (eq reason 'file-owner) (1+ uid) uid))))
          (funcall function))
      (pcase reason
        ('file-hard-linked (delete-file "other-name.org"))
        ('file-unwritable (set-file-modes "n.org" #o644))
        ('directory-unwritable (set-file-modes "." #o755))))))

(defun techo-sync-test-held-as (bytes)
  "Return the feed's stop, why the Note is behind, its block and intent, and more.
Then whether n.org's bytes are BYTES, the cursor and the URLs on the
wire."
  (let ((record (techo-sync-test-record)))
    (list (techo-sync-feed-stop) (techo-sync-test-behind :why) (plist-get record :blocked)
          (plist-get record :intent) (equal (techo-sync-test-bytes "n.org") bytes)
          (techo-sync-field :cursor) (techo-sync-test-urls))))

(ert-deftest techo-sync-test-a-blocked-write-holds-its-note-before-the-read ()
  "A write a cause blocks holds its Note back before the node is read.
Nothing is written, no intent is kept, and the record keeps the cause;
the cursor moves on.  The Note is behind in words that name the file,
the cause and its reason.  Each cause is real but another owner
\(`techo-sync-test-blocking')."
  (dolist (reason (mapcar #'car techo-sync-test-blocked-words))
    (techo-sync-test-session
      (techo-sync-test-created)
      (let ((bytes (techo-sync-test-bytes "n.org")))
        (techo-sync-test-blocking
         reason (lambda ()
                  (techo-sync-poll)
                  (techo-sync-test-reply (techo-sync-test-page 2 2))))
        (should (equal (cons reason (techo-sync-test-held-as bytes))
                       (list reason nil
                             (alist-get reason techo-sync-test-blocked-words)
                             reason nil t "c1" nil)))))))

(ert-deftest techo-sync-test-a-block-found-at-the-write-stops-it-before-the-intent ()
  "A cause that comes while the node is read stops the write before its intent.
Nothing is written, no intent is committed, and the record keeps the
cause; the Note is behind.  Each cause is real but another owner."
  (dolist (reason (mapcar #'car techo-sync-test-blocked-words))
    (techo-sync-test-session
      (techo-sync-test-created)
      (let ((bytes (techo-sync-test-bytes "n.org")))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (techo-sync-test-blocking
         reason (lambda () (techo-sync-test-reply (techo-sync-test-read-answer))))
        (should (equal (cons reason (techo-sync-test-held-as bytes))
                       (list reason nil
                             (alist-get reason techo-sync-test-blocked-words)
                             reason nil t "c1" nil)))))))

(ert-deftest techo-sync-test-a-block-is-kept-till-its-cause-is-gone ()
  "A block stays on the record while its cause stands, and goes after.
A poll that finds the same cause keeps the Note behind, reads nothing
for it and writes no record.  Once the cause is gone, the next poll
drops the block before the node is read, and the write goes on.  A
real hard link."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((bytes (techo-sync-test-bytes "n.org")) (puts nil)
          (words (alist-get 'file-hard-linked techo-sync-test-blocked-words)))
      (add-name-to-file "n.org" "other-name.org")
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (should (equal (techo-sync-test-held-as bytes)
                     (list nil words 'file-hard-linked nil t "c1" nil)))
      (advice-add 'techo-store-put-record :before
                  (lambda (_store id _record) (push id puts))
                  '((name . techo-sync-test-puts)))
      (unwind-protect
          (progn (techo-sync-poll)
                 (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c1"))))
                 (techo-sync-test-reply (techo-sync-test-empty-page 1)))
        (advice-remove 'techo-store-put-record 'techo-sync-test-puts))
      (should (equal (cons puts (techo-sync-test-held-as bytes))
                     (list nil nil words 'file-hard-linked nil t "c1" nil)))
      (delete-file "other-name.org")
      (techo-sync-poll)
      (should (equal (list (techo-sync-test-urls)
                           (plist-get (techo-sync-test-record) :blocked))
                     (list (list (techo-sync-test-node-url)) nil)))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (equal (list (techo-sync-feed-stop) (techo-sync-test-behind)
                           (plist-get (plist-get (techo-sync-test-record) :base)
                                      :revision))
                     '(nil nil 2)))
      (should (string-search "bread" (techo-sync-test-bytes "n.org"))))))

(ert-deftest techo-sync-test-an-acknowledged-write-drops-a-block ()
  "The acknowledgement of a write drops a block its record holds.
A write whose directory sync failed keeps its intent.  A block is put
on its record by hand, a stand-in: the feed checks no file that holds
an intent.  The next poll's recovery acknowledges the write and drops
the block."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((techo-note-sync-function
           (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-read-answer)))
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :blocked 'file-owner))
    (techo-sync-poll)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :intent) (plist-get record :blocked)
                           (plist-get (plist-get record :base) :revision))
                     '(nil nil 2))))))

(ert-deftest techo-sync-test-a-newer-auto-save-file-defers-the-write ()
  "An auto-save file newer than the Note's defers the write (J10).
Before the read and again before the intent: the Note is behind,
naming it; nothing is written, and neither an intent nor a block is
kept.  A cause that blocks the write is told first.  Once the auto-save
file is gone, the write goes on.  Real files."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let* ((bytes (techo-sync-test-bytes "n.org"))
           (words (format "n.org has unsaved work in its auto-save file, %s: \
recover it with M-x recover-file, or delete the auto-save file, then poll again"
                          (abbreviate-file-name (expand-file-name "#n.org#")))))
      (cl-flet ((auto-save (seconds)
                  (write-region "unsaved\n" nil "#n.org#" nil 'silent)
                  (set-file-times "#n.org#"
                                  (time-add (file-attribute-modification-time
                                             (file-attributes "n.org"))
                                            seconds))))
        (auto-save 10)
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (should (equal (techo-sync-test-held-as bytes)
                       (list nil words nil nil t "c1" nil)))
        (techo-sync-test-blocking
         'file-hard-linked
         (lambda ()
           (techo-sync-poll)
           (techo-sync-test-reply (techo-sync-test-empty-page 1))))
        (should (equal (techo-sync-test-held-as bytes)
                       (list nil (alist-get 'file-hard-linked
                                            techo-sync-test-blocked-words)
                             'file-hard-linked nil t "c1" nil)))
        (auto-save -10)
        (techo-sync-poll)
        (should (equal (list (techo-sync-test-urls)
                             (plist-get (techo-sync-test-record) :blocked))
                       (list (list (techo-sync-test-node-url)) nil)))
        (auto-save 10)
        (techo-sync-test-reply (techo-sync-test-read-answer))
        (should (equal (techo-sync-test-held-as bytes)
                       (list nil words nil nil t "c1"
                             (list (techo-sync-test-page-url "c1")))))
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (delete-file "#n.org#")
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-read-answer))
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (should (equal (list (techo-sync-feed-stop) (techo-sync-test-behind)
                             (techo-sync-field :cursor) techo-sync-test-wire)
                       '(nil nil "c1" nil)))
        (should (string-search "bread" (techo-sync-test-bytes "n.org")))))))

;;;; A Note that cannot take a change holds only itself (M2a1a)

(defun techo-sync-test-two-notes ()
  "Make two Notes at revision 1: n.org, then o/o.org in a directory of its own.
o.org's ID comes after n.org's in the store's order."
  (techo-sync-test-created)
  (make-directory "o")
  (techo-sync-test-save (techo-sync-test-other-text) "o/o.org")
  (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                      techo-sync-test-other-id 1))))

(defun techo-sync-test-item (seq id revision &optional op fields)
  "Return the feed item SEQ, by OP: node ID at REVISION, its snapshot too.
FIELDS, an alist, change its node; FIELDS :null makes the node null."
  `((seq . ,seq) (op . ,(or op "update")) (id . ,id) (revision . ,revision)
    (node . ,(if (eq fields :null)
                 :null
               (let ((node (copy-tree `((id . ,id) (state . "active") (parent . :null)
                                        (title . "Shopping") (content_type . "text/org")
                                        (tags . []) (revision . ,revision)
                                        (snapshot . ,revision)))))
                 (dolist (field fields node)
                   (setf (alist-get (car field) node) (cdr field))))))))

(defun techo-sync-test-items (&rest items)
  "Return a page of ITEMS; its cursor is \"c\" and its last seq, its latest that seq."
  (let ((last (alist-get 'seq (car (last items)))))
    (techo-sync-test-answer 200 `((items . ,(vconcat items))
                                  (cursor . ,(format "c%d" last))
                                  (latest . ((seq . ,last)))))))

(defun techo-sync-test-both-changed (&optional revision op fields)
  "Return the next page: n.org at REVISION, 2 by default, by OP; then o.org at 2.
FIELDS change n.org's node.  Its seqs follow the stored seq."
  (let ((seq (1+ (techo-sync-field :seq))))
    (techo-sync-test-items
     (techo-sync-test-item seq techo-sync-test-id (or revision 2) op fields)
     (techo-sync-test-item (1+ seq) techo-sync-test-other-id 2))))

(defun techo-sync-test-other-url ()
  "Return the URL of the second Note's node."
  (concat "http://techo.test/v1/nodes/" techo-sync-test-other-id))

(defun techo-sync-test-page-url (cursor)
  "Return the URL of the page after CURSOR."
  (format "http://techo.test/v1/changes?after=%s&limit=50" cursor))

(defun techo-sync-test-other-read ()
  "Return the answer to o.org's node read: revision 2, its body new."
  (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-other-id 2
                                                    '((body . "* bread\n")))))

(defun techo-sync-test-empty-page (seq)
  "Return an empty page, its cursor and its latest at SEQ."
  (techo-sync-test-answer 200 `((items . []) (cursor . ,(format "c%d" seq))
                                (latest . ((seq . ,seq))))))

(defun techo-sync-test-behind (&optional key id)
  "Return the Note's `:behind', or node ID's; with KEY, that key of it."
  (let ((behind (plist-get (techo-sync-record (or id techo-sync-test-id)) :behind)))
    (if key (plist-get behind key) behind)))

(defun techo-sync-test-told (regexp)
  "Return how many lines shown to the person match REGEXP."
  (seq-count (lambda (l) (and (memq (nth 1 l) '(stop wait refused user))
                              (techo-sync-test-said regexp (nth 2 l))))
             techo-sync-log))

(defun techo-sync-test-sync-fails-for-n (paths)
  "Fail a sync of PATHS unless they are o.org's: n.org's sync fails."
  (unless (string-search "/o/" (car paths))
    (signal 'techo-note-write-failed '(sync))))

(cl-defun techo-sync-test-holds-only-itself (words &key page read around revision)
  "Poll a page with a change to each Note, while n.org cannot take its own.
PAGE is the page, `techo-sync-test-both-changed' by default; AROUND,
when given, is called with a function that polls and answers; READ,
when given, answers n.org's node read.  Check that n.org ends behind
at REVISION, 2 by default, in words matching WORDS, its base as it
was; that o.org, after it in the page, takes its change; and that the
cursor moves on, the feed not stopped."
  (let ((base (plist-get (techo-sync-test-record) :base)) (seq nil))
    (funcall (or around #'funcall)
             (lambda ()
               (techo-sync-poll)
               (setq seq (+ 2 (techo-sync-field :seq)))
               (techo-sync-test-reply (or page (techo-sync-test-both-changed revision)))
               (when read
                 (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
                 (techo-sync-test-reply read))
               (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
               (techo-sync-test-reply (techo-sync-test-other-read))))
    (should (equal (techo-sync-test-behind :revision) (or revision 2)))
    (should (techo-sync-test-said words (techo-sync-test-behind :why)))
    (should (equal (plist-get (techo-sync-test-record) :base) base))
    (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
    (should (= 2 (plist-get (plist-get (techo-sync-record techo-sync-test-other-id) :base)
                            :revision)))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)
                         (techo-sync-feed-stop))
                   (list (format "c%d" seq) seq nil)))))

(ert-deftest techo-sync-test-a-stopped-note-holds-only-itself ()
  "A stopped Note does not take its newer revision: only it is held back.
Its record keeps the revision that waits and why; the other Note's
change later in the page is taken, and the cursor moves on."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-stop-by-another-id)
    (techo-sync-test-holds-only-itself "\\`the Note is stopped\\'")))

(ert-deftest techo-sync-test-a-note-in-two-files-holds-only-itself ()
  "A Note whose ID is in two files (J9) is held back alone."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (copy-file "n.org" "m.org")
    (techo-sync-saved "m.org")
    (should (plist-get (techo-sync-test-record) :conflict))
    (techo-sync-test-holds-only-itself "\\`the Note's ID is in two files\\'")))

(ert-deftest techo-sync-test-a-local-edit-holds-only-its-note ()
  "A Note with a local edit not agreed, a refused save, is held back alone."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'refused))
    (techo-sync-test-holds-only-itself
     "`refused' with a local edit or a request not settled")))

(ert-deftest techo-sync-test-an-archive-or-a-move-holds-only-its-note ()
  "A Note archived or moved on the server is held back alone.
Its item's node is in another state, or under another parent."
  (dolist (change '(("archive" (state . "archived"))
                    ("move" (parent . "019ae000-0000-7000-8000-0000000000ff"))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-test-holds-only-itself
       (format "\\`the Note was %s on the server" (car change))
       :page (techo-sync-test-both-changed 2 (car change) (cdr change))))))

(ert-deftest techo-sync-test-a-gone-file-holds-only-its-note ()
  "An enrolled Note whose file is gone is held back alone.
Its words name the restore and the missing list (M2d2).  Once the page
is applied nothing more is asked."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (delete-file "n.org")
    (techo-sync-test-holds-only-itself "\\`the file of an enrolled Note, n\\.org, is gone: M-x \
techo-restore-local-copy brings back the server's version, or forget the Note; M-x \
techo-missing lists every Note whose file is missing\\'")
    (should-not techo-sync-test-wire)
    (should-not (techo-sync-busy-p))))

;;;; An open buffer takes the server's version (M2b1)

(defun techo-sync-test-edited (file)
  "Visit FILE in a buffer and edit it, unsaved: a hold on its Note.
Return the buffer; `techo-sync-test-kill' kills it."
  (let ((buffer (find-file-noselect file)))
    (with-current-buffer buffer
      (save-excursion (goto-char (point-max)) (insert "* unsaved\n")))
    buffer))

(defun techo-sync-test-seeded (file)
  "Visit FILE in a buffer with an edit undone and saved: something to undo.
The file keeps its bytes.  Return the buffer, unmodified."
  (let ((buffer (find-file-noselect file)))
    (with-current-buffer buffer
      (save-excursion (goto-char (point-max)) (insert "x") (delete-char -1))
      (let ((after-save-hook nil) (before-save-hook nil) (make-backup-files nil))
        (save-buffer))
      (should (and buffer-undo-list (not (buffer-modified-p)))))
    buffer))

(defun techo-sync-test-kill (buffer)
  "Kill BUFFER, its edits not saved."
  (with-current-buffer buffer (set-buffer-modified-p nil))
  (kill-buffer buffer))

(defun techo-sync-test-facts (&rest changes)
  "Return the facts of a clean buffer: visiting /n/n.org, holding \"x\\n\".
CHANGES, a plist, change them."
  (let ((facts (list :name "n.org" :file "/n/n.org" :modified nil :multibyte t
                     :read-only nil :text "x\n")))
    (cl-loop for (key value) on changes by #'cddr
             do (setq facts (plist-put facts key value)))
    facts))

(ert-deftest techo-sync-test-buffer-problem-none-or-one-clean ()
  "No buffer, or one clean buffer, keeps nothing out of the file.
Clean: unmodified, writable, text, still naming the file, holding its
text, the same text in another string; Emacs between commands."
  (should-not (techo-sync-buffer-problem "/n/n.org" nil "x\n"))
  (should-not (techo-sync-buffer-problem "/n/n.org" (list (techo-sync-test-facts))
                                         (copy-sequence "x\n"))))

(ert-deftest techo-sync-test-buffer-problem-modified ()
  "A buffer with unsaved edits holds its Note, before anything else is judged.
One of two buffers, or one whose text differs, or met mid-command."
  (dolist (buffers (list (list (techo-sync-test-facts :modified t :text "y\n"))
                         (list (techo-sync-test-facts)
                               (techo-sync-test-facts :modified 'autosaved))))
    (should (equal (techo-sync-buffer-problem "/n/n.org" buffers "x\n" t)
                   "n.org has unsaved edits in a buffer: save or revert them, then \
poll again"))))

(ert-deftest techo-sync-test-buffer-problem-renamed ()
  "A buffer no longer naming the file holds its Note: found by its file's number.
As through a hard link, or after a rename outside Emacs."
  (should (equal (techo-sync-buffer-problem
                  "/n/n.org" (list (techo-sync-test-facts :file "/n/other.org")) "x\n")
                 "n.org is open in a buffer under another name: close it, then poll \
again")))

(ert-deftest techo-sync-test-buffer-problem-two-buffers ()
  "Two clean buffers on one file hold its Note: writing one leaves the other stale."
  (should (equal (techo-sync-buffer-problem
                  "/n/n.org" (list (techo-sync-test-facts) (techo-sync-test-facts)) "x\n")
                 "n.org is open in 2 buffers: close all but one, then poll again")))

(ert-deftest techo-sync-test-buffer-problem-not-text ()
  "A unibyte buffer holds its Note: its text is raw bytes, not the Note's.
As the command `find-file-literally' visits a file of ASCII text."
  (should (equal (techo-sync-buffer-problem
                  "/n/n.org" (list (techo-sync-test-facts :multibyte nil)) "x\n")
                 "n.org is open in a buffer that is not text, as `find-file-literally' \
makes one: close it, then poll again")))

(ert-deftest techo-sync-test-buffer-problem-read-only ()
  "A read-only buffer holds its Note."
  (should (equal (techo-sync-buffer-problem
                  "/n/n.org" (list (techo-sync-test-facts :read-only t)) "x\n")
                 "n.org is open in a read-only buffer: make it writable, or close \
it, then poll again")))

(ert-deftest techo-sync-test-buffer-problem-text-not-the-files ()
  "An unmodified buffer whose text is not the file's holds its Note.
Its modified flag cleared by hand, or the file not readable as text (nil)."
  (dolist (text '("y\n" nil))
    (should (equal (techo-sync-buffer-problem "/n/n.org" (list (techo-sync-test-facts)) text)
                   "n.org is open in a buffer that does not hold the file's text: \
revert it, then poll again"))))

(ert-deftest techo-sync-test-buffer-problem-busy ()
  "Emacs in the middle of a command holds a Note open in a clean buffer.
The buffer may be waiting in that command, as `query-replace' at its
prompt.  A Note open in no buffer is not held by it."
  (should (equal (techo-sync-buffer-problem "/n/n.org" (list (techo-sync-test-facts))
                                            "x\n" t)
                 "Emacs is in the middle of a command: the next poll tries again"))
  (should-not (techo-sync-buffer-problem "/n/n.org" nil "x\n" t)))

(defun techo-sync-test-holds-in-a-buffer (words buffers &rest options)
  "Check that n.org, open in BUFFERS, is held alone, in WORDS.
BUFFERS is a function that opens them and returns them.  n.org's
file, and each buffer's text and modified flag, stay as they were.
OPTIONS go to `techo-sync-test-holds-only-itself'."
  (let* ((bytes (techo-sync-test-bytes "n.org")) (open (funcall buffers))
         (before (mapcar (lambda (b) (with-current-buffer b
                                       (list (buffer-string) (buffer-modified-p))))
                         open)))
    (unwind-protect
        (progn
          (apply #'techo-sync-test-holds-only-itself words options)
          (should (equal (list (techo-sync-test-bytes "n.org")
                               (mapcar (lambda (b) (with-current-buffer b
                                                     (list (buffer-string)
                                                           (buffer-modified-p))))
                                       open))
                         (list bytes before)))
          (should-not (techo-sync-test-behind :tried))
          (should-not techo-sync-test-wire))
      (mapc #'techo-sync-test-kill open))))

(ert-deftest techo-sync-test-a-modified-buffer-holds-only-its-note ()
  "A Note with unsaved edits in a buffer is not written: only it is held back.
Its file and its buffer stay as they were, and the person can ask why
it is behind."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-in-a-buffer
     "\\`n\\.org has unsaved edits in a buffer"
     (lambda () (list (techo-sync-test-edited "n.org"))))
    (should (equal (techo-sync-behind "n.org")
                   "revision 2 waits: n.org has unsaved edits in a buffer: save or \
revert them, then poll again"))
    (should-not (techo-sync-behind "o/o.org"))))

(ert-deftest techo-sync-test-two-buffers-hold-their-note ()
  "Two unmodified buffers on n.org, one through a symbolic link, hold only n.org."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (make-symbolic-link (expand-file-name "n.org") "alias.org")
    (techo-sync-test-holds-in-a-buffer
     "\\`n\\.org is open in 2 buffers"
     (lambda ()
       (list (find-file-noselect "n.org")
             (let ((find-file-existing-other-name nil))
               (find-file-noselect "alias.org" t)))))))

(ert-deftest techo-sync-test-a-literal-buffer-holds-its-note ()
  "A unibyte buffer on n.org, as the command `find-file-literally' makes, holds it.
Its text is the file's, ASCII, but the server's version may not be."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-in-a-buffer
     "\\`n\\.org is open in a buffer that is not text"
     (lambda () (list (find-file-noselect "n.org" nil t))))))

(ert-deftest techo-sync-test-a-read-only-buffer-holds-its-note ()
  "An unmodified buffer on n.org that is read-only holds only n.org."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-in-a-buffer
     "\\`n\\.org is open in a read-only buffer"
     (lambda () (let ((buffer (find-file-noselect "n.org")))
                  (with-current-buffer buffer (read-only-mode 1))
                  (list buffer))))))

(ert-deftest techo-sync-test-a-buffer-unlike-its-file-holds-its-note ()
  "An unmodified buffer whose text is not n.org's holds only n.org.
Its edit is in no file: its modified flag was cleared by hand."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-in-a-buffer
     "\\`n\\.org is open in a buffer that does not hold the file's text"
     (lambda () (let ((buffer (techo-sync-test-edited "n.org")))
                  (with-current-buffer buffer (set-buffer-modified-p nil))
                  (list buffer))))))

(ert-deftest techo-sync-test-a-command-under-way-holds-a-note-open-in-a-buffer ()
  "A Note open in a clean buffer is held while Emacs is in the middle of a command.
The answer to n.org's read comes while a command waits, as
`query-replace' at its prompt, so the buffer is left alone; o.org,
open in no buffer, takes its change.  The next poll, between commands,
writes n.org and its buffer."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-in-a-buffer
     "\\`Emacs is in the middle of a command: the next poll tries again\\'"
     (lambda () (list (find-file-noselect "n.org")))
     :read (techo-sync-test-read-answer)
     :around (lambda (function) (let ((this-command 'query-replace)) (funcall function))))
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state) '(t t nil t nil))))
            (should-not (techo-sync-test-behind)))
        (techo-sync-test-kill buffer)))))

(defun techo-sync-test-buffer-state (&optional body)
  "Return the state of the current buffer, a Note's, after a write.
Whether its text is its file's bytes and ends in BODY (\"* bread\\n\"),
then whether it is modified, marked saved by its file's time, and has
anything to undo."
  (list (equal (buffer-string) (techo-sync-test-bytes (buffer-file-name)))
        (string-suffix-p (or body "* bread\n") (buffer-string))
        (buffer-modified-p) (verify-visited-file-modtime) buffer-undo-list))

(ert-deftest techo-sync-test-an-open-unmodified-buffer-takes-the-remote-change ()
  "A Note open in one unmodified buffer takes the server's version, into both.
The node is read; the buffer takes the text, then the file is written
as for a closed one; the buffer's point is kept, it is not modified,
it has nothing to undo, though an edit was undone and saved before,
and it is marked saved.  No save follows, though the file is enrolled
with the save hook on: nothing is sent, and the Note rests on the new
revision.  o.org's change after it in the page is taken too."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
    (let ((buffer (techo-sync-test-seeded "n.org")) (point nil)
          (after-save-hook (list #'techo-sync--after-save)))
      (unwind-protect
          (progn
            ;; Before the change, which adds a line at the drawer's end.
            (with-current-buffer buffer
              (goto-char (point-min))
              (search-forward ":TECHO_KIND:")
              (setq point (point)))
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-both-changed))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
            (techo-sync-test-reply (techo-sync-test-other-read))
            (with-current-buffer buffer
              (should (equal (cons (point) (techo-sync-test-buffer-state))
                             (list point t t nil t nil)))))
        (techo-sync-test-kill buffer))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get (plist-get record :base) :revision)
                             (plist-get record :state) (techo-sync-pending-p record)
                             (techo-sync-test-behind) (techo-sync-field :cursor)
                             (techo-sync-feed-stop) techo-sync-test-wire
                             (and (string-search "bread" (techo-sync-test-bytes "o/o.org")) t))
                       '(2 idle nil nil "c2" nil nil t)))))))

(ert-deftest techo-sync-test-a-failed-sync-still-refreshes-the-buffer ()
  "A directory sync failed after the rename: the buffer keeps the text anyway.
The file holds the server's version, so the buffer does too, marked
saved from the receipt the failure carries, with nothing to undo; the
Note is behind, its intent kept, till the next poll acknowledges it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((buffer (techo-sync-test-seeded "n.org")))
      (unwind-protect
          (progn
            (let ((techo-note-sync-function
                   (lambda (_) (signal 'techo-note-write-failed '(sync)))))
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-page 2 2))
              (techo-sync-test-reply (techo-sync-test-read-answer)))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state) '(t t nil t nil))))
            (should (techo-sync-test-said "its sync failed" (techo-sync-test-behind :why)))
            (should (plist-get (techo-sync-test-record) :intent))
            (techo-sync-poll)
            (should (equal (list (plist-get (techo-sync-test-record) :intent)
                                 (plist-get (plist-get (techo-sync-test-record) :base)
                                            :revision))
                           '(nil 2))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-buffer-edited-before-its-change-holds-its-note ()
  "A buffer is judged again just before it changes: an edit since holds the Note.
Nothing can edit it between the judgement before the read and the
change, but a stand-in does, as the server's version is made into the
file's text.  Nothing is written and no intent kept; the buffer keeps
the edit, modified, and the Note is behind for it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((buffer (find-file-noselect "n.org")) (real (symbol-function 'techo-note-inject))
          (bytes (techo-sync-test-bytes "n.org")))
      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'techo-note-inject)
                       (lambda (text value)
                         (with-current-buffer buffer
                           (goto-char (point-max))
                           (insert "* typed\n"))
                         (funcall real text value))))
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-page 2 2))
              (techo-sync-test-reply (techo-sync-test-read-answer)))
            (with-current-buffer buffer
              (should (equal (list (buffer-string) (buffer-modified-p))
                             (list (concat (techo-sync-test-text) "* typed\n") t))))
            (should (equal (list (techo-sync-test-bytes "n.org")
                                 (plist-get (techo-sync-test-record) :intent)
                                 (plist-get (plist-get (techo-sync-test-record) :base)
                                            :revision))
                           (list bytes nil 1)))
            (should (techo-sync-test-said "\\`n\\.org has unsaved edits"
                                          (techo-sync-test-behind :why))))
        (techo-sync-test-kill buffer)))))

(defun techo-sync-test-fails (&rest _)
  "Signal an error: a stand-in for a change hook that fails."
  (error "A stand-in hook failure"))

(defvar-local techo-sync-test-added nil
  "Non-nil once `techo-sync-test-adds' added its line in the buffer.")

(defun techo-sync-test-adds (&rest _)
  "Add a line at the end, once: a stand-in for a change hook that edits the buffer.
Once only: the cancelled change's undo runs the hook again."
  (unless techo-sync-test-added
    (setq techo-sync-test-added t)
    (save-excursion (goto-char (point-max)) (insert "* added by a hook\n"))))

(defconst techo-sync-test-src-body "* one\n#+begin_src emacs-lisp\n(a)\n#+end_src\n"
  "A Note's body with a source block.")

(defun techo-sync-test-refusals ()
  "Return each way a buffer will not take the change: (NAME SETUP UNDO).
SETUP is called in the buffer, which visits n.org holding the file's
text, unmodified, and returns what UNDO, called in it after, needs."
  `((org-src ,(lambda ()
                ;; An Org source block edited in its own buffer: Org
                ;; guards the block, and any change of the buffer around it.
                (set-window-buffer nil (current-buffer))
                (goto-char (point-min)) (search-forward "(a)")
                (org-edit-special)
                (prog1 (current-buffer) (goto-char (point-max)) (insert "(typed)")))
             ,(lambda (src) (with-current-buffer src (org-edit-src-abort))))
    ;; On text the change replaces: only the middle that differs is
    ;; changed (M2c3), so read-only text outside it holds nothing.
    (read-only-text ,(lambda ()
                       (let ((inhibit-read-only t))
                         (with-silent-modifications
                           (goto-char (point-min))
                           (search-forward "* one")
                           (put-text-property (match-beginning 0) (point) 'read-only t))))
                    ,(lambda (_)
                       (let ((inhibit-read-only t))
                         (with-silent-modifications
                           (remove-text-properties (point-min) (point-max) '(read-only nil))))))
    (before-change-fails ,(lambda () (add-hook 'before-change-functions
                                               #'techo-sync-test-fails nil t))
                         ,(lambda (_) (remove-hook 'before-change-functions
                                                   #'techo-sync-test-fails t)))
    (after-change-fails ,(lambda () (add-hook 'after-change-functions
                                              #'techo-sync-test-fails nil t))
                        ,(lambda (_) (remove-hook 'after-change-functions
                                                  #'techo-sync-test-fails t)))
    (text-not-the-servers ,(lambda ()
                             (setq techo-sync-test-added nil)
                             (add-hook 'after-change-functions #'techo-sync-test-adds nil t))
                          ,(lambda (_) (remove-hook 'after-change-functions
                                                    #'techo-sync-test-adds t)))))

(ert-deftest techo-sync-test-a-buffer-that-will-not-take-the-change-holds-its-note ()
  "A buffer that will not take the server's version holds its Note, unwritten.
An Org source block edited in its own buffer, read-only text, a change
hook that fails, or one that leaves the buffer's text other than the
version to write.  The change is cancelled before the file is written:
the file, the buffer's text and modified flag, its file's time and the
Note's record stay as they were, no intent is kept, nothing is
acknowledged, and the Note is behind, saying why.  The source block's
own edit stays in its buffer."
  (require 'org-src)
  (dolist (refusal (techo-sync-test-refusals))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text nil techo-sync-test-src-body))
      (techo-sync-test-reply (techo-sync-test-echoed
                              201 (techo-sync-test-node techo-sync-test-id 1
                                                        `((body . ,techo-sync-test-src-body)))))
      (let* ((buffer (find-file-noselect "n.org"))
             (undo (with-current-buffer buffer (funcall (nth 1 refusal))))
             (bytes (techo-sync-test-bytes "n.org")) (record (techo-sync-test-record))
             (state (lambda () (with-current-buffer buffer
                                 (list (car refusal)
                                       (buffer-substring-no-properties (point-min) (point-max))
                                       (buffer-modified-p) (visited-file-modtime)))))
             (was (funcall state)))
        (unwind-protect
            (progn
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-page 2 2))
              (techo-sync-test-reply (techo-sync-test-read-answer))
              (should (equal (list (funcall state) (techo-sync-test-bytes "n.org")
                                   (techo-sync-test-without :behind (techo-sync-test-record)))
                             (list was bytes record)))
              (should (equal (list (car refusal) (techo-sync-test-behind :revision)
                                   (and (techo-sync-test-said "\\`n\\.org: its buffer would \
not take the change: .*; the next poll tries again\\'" (techo-sync-test-behind :why))
                                        t))
                             (list (car refusal) 2 t)))
              (when (eq (car refusal) 'org-src)
                (should (with-current-buffer undo
                          (string-search "(typed)" (buffer-string))))))
          (with-current-buffer buffer (funcall (nth 2 refusal) undo))
          (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-a-failed-write-leaves-the-buffer-as-it-was ()
  "A write refused before its rename cancels the buffer's change.
The hard link that makes the worker refuse is real; the check before
it, which would find it first, is stubbed to find nothing.  The file
and the buffer's text, modified flag, file's time and undo list,
which holds an edit undone and saved, stay as they were; the Note is
behind, its intent kept for the next poll."
  (techo-sync-test-session
    (techo-sync-test-created)
    (add-name-to-file "n.org" "other-name.org")
    (let* ((buffer (techo-sync-test-seeded "n.org")) (bytes (techo-sync-test-bytes "n.org"))
           (state (lambda () (with-current-buffer buffer
                               (list (buffer-string) (buffer-modified-p)
                                     (visited-file-modtime) (copy-tree buffer-undo-list)))))
           (was (funcall state)))
      (unwind-protect
          (cl-letf (((symbol-function 'techo-note-blocked) #'ignore))
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (should (equal (list (funcall state) (techo-sync-test-bytes "n.org"))
                           (list was bytes)))
            (should (techo-sync-test-said "\\`the write of n\\.org failed: "
                                          (techo-sync-test-behind :why)))
            (should (plist-get (techo-sync-test-record) :intent)))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-write-not-acknowledged-holds-only-its-note ()
  "A Note whose last write is not acknowledged is held back alone.
Its directory sync failed, and fails again at the next poll, which
says so: its intent stays.  Its newer revision is held back too."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((techo-note-sync-function #'techo-sync-test-sync-fails-for-n))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (plist-get (techo-sync-test-record) :intent))
      (techo-sync-test-holds-only-itself
       "\\`a write of the server's version into n\\.org is not acknowledged yet: the \
next poll tries again\\'"
       :revision 3)
      (should (plist-get (techo-sync-test-record) :intent))
      (should (techo-sync-test-logged "\\`n\\.org holds the server's version, but its \
sync failed again")))))

(ert-deftest techo-sync-test-a-file-changed-on-disk-holds-only-its-note ()
  "A file another program changed is not written over: only its Note is held back."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (with-temp-file "n.org" (insert (techo-sync-test-text nil "* theirs\n")))
    (techo-sync-test-holds-only-itself "\\`n\\.org changed on disk since its last agreement")
    (should (string-suffix-p "* theirs\n" (techo-sync-test-bytes "n.org")))))

(ert-deftest techo-sync-test-a-blocked-write-holds-only-its-note ()
  "A cause that blocks n.org's write holds back only n.org, before its read.
The record keeps the cause.  A hard link, a read-only file and a
read-only directory are real; another owner is stubbed for n.org
alone, since a stubbed `user-uid' would block o.org too."
  (dolist (reason (mapcar #'car techo-sync-test-blocked-words))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-test-holds-only-itself
       (concat "\\`" (regexp-quote (alist-get reason techo-sync-test-blocked-words)) "\\'")
       :around (if (eq reason 'file-owner)
                   (let ((real (symbol-function 'techo-note-blocked)))
                     (lambda (function)
                       (cl-letf (((symbol-function 'techo-note-blocked)
                                  (lambda (file)
                                    (if (string-suffix-p "/n.org" file) 'file-owner
                                      (funcall real file)))))
                         (funcall function))))
                 (lambda (function) (techo-sync-test-blocking reason function))))
      (should (equal (list reason (plist-get (techo-sync-test-record) :blocked))
                     (list reason reason))))))

(ert-deftest techo-sync-test-a-newer-auto-save-file-holds-only-its-note ()
  "An auto-save file newer than n.org defers its write: only n.org is held back."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (write-region "unsaved\n" nil "#n.org#" nil 'silent)
    (set-file-times "#n.org#" (time-add (file-attribute-modification-time
                                         (file-attributes "n.org"))
                                        10))
    (techo-sync-test-holds-only-itself "\\`n\\.org has unsaved work in its auto-save file")))

(ert-deftest techo-sync-test-a-save-during-the-node-read-holds-only-its-note ()
  "A save made while the feed reads n.org's node is kept and sent.
The file keeps it, n.org is held back with the read's revision
waiting, and o.org's change is taken."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
    (let ((after-save-hook (list #'techo-sync--after-save)))
      (techo-sync-test-holds-only-itself
       "\\`n\\.org was saved while the server's version was read"
       :read (lambda (_request)
               (with-current-buffer (find-file-noselect "n.org")
                 (goto-char (point-max)) (insert "* MY LOCAL LINE\n") (save-buffer)
                 (kill-buffer))
               (techo-sync-test-answer 200 (techo-sync-test-node
                                            techo-sync-test-id 2
                                            '((title . "Errands") (body . "* bread\n")))))))
    (should (string-search "MY LOCAL LINE" (techo-sync-test-bytes "n.org")))
    (should (string-search "MY LOCAL LINE"
                           (alist-get 'body (techo-sync-test-body
                                             (techo-sync-test-request)))))))

(ert-deftest techo-sync-test-a-value-org-cannot-hold-holds-only-its-note ()
  "A server version n.org cannot hold, a title on two lines, holds back only it."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-holds-only-itself
       "\\`the server's version cannot be written into n\\.org: unrepresentable :title"
       :read (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2
                                                               '((title . "two\nlines")))))
      (should (equal (techo-sync-test-bytes "n.org") bytes)))))

(ert-deftest techo-sync-test-a-failed-write-holds-only-its-note ()
  "A write refused before its rename holds back only n.org.
Its intent stays, as before, for the next poll to retire.  The hard
link that makes the worker refuse is real; the check before it,
which would find it first, is stubbed to find nothing."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (add-name-to-file "n.org" "other-name.org")
    (cl-letf (((symbol-function 'techo-note-blocked) #'ignore))
      (techo-sync-test-holds-only-itself "\\`the write of n\\.org failed: "
                                         :read (techo-sync-test-read-answer)))
    (should (plist-get (techo-sync-test-record) :intent))))

(ert-deftest techo-sync-test-a-failed-sync-holds-only-its-note ()
  "A directory sync that fails after n.org's rename holds back only n.org.
The file holds the server's version, nothing is agreed, and the
intent stays."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((techo-note-sync-function #'techo-sync-test-sync-fails-for-n))
      (techo-sync-test-holds-only-itself
       "\\`n\\.org holds the server's version, but its sync failed: the next poll tries \
again\\'"
       :read (techo-sync-test-read-answer)))
    (should (string-search "bread" (techo-sync-test-bytes "n.org")))
    (should (plist-get (techo-sync-test-record) :intent))))

(ert-deftest techo-sync-test-a-failed-node-read-holds-only-its-note ()
  "A node read refused by a 4xx but 401, 404 or 429 holds back only n.org.
The revision that waits is its item's."
  (dolist (answer (list (techo-sync-test-answer 403 '((code . "forbidden")))
                        (techo-sync-test-answer 400 '((code . "invalid_request")))
                        (techo-sync-test-answer 409 '((code . "conflict")))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-test-holds-only-itself
       (format "\\`the read of its node answered %s " (plist-get answer :status))
       :read answer))))

(ert-deftest techo-sync-test-a-deleted-node-marks-its-note-gone ()
  "An item whose node is null marks its Note gone on the server; the feed goes on.
Gone and purged (M2d1): its file is owed a move to its local trash,
which its open buffer holds, and the person is told so once; the
base stays.  Once the buffer is killed, the next poll moves the file.
A later poll does not try the Note again, though it was behind, and
passes over its items that show no node."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((bytes (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (should (techo-sync-test-behind))
            (techo-sync-poll)
            (techo-sync-test-reply
             (techo-sync-test-items
              (techo-sync-test-item 2 techo-sync-test-id 3 "purge" :null)
              (techo-sync-test-item 3 techo-sync-test-other-id 2)))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
            (techo-sync-test-reply (techo-sync-test-other-read)))
        (techo-sync-test-kill buffer))
      (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
      (should (techo-sync-test-said "deleted" (plist-get (techo-sync-test-record) :gone)))
      (should (plist-get (techo-sync-test-record) :purged))
      (should (= 0 (techo-sync-test-told "\\`n\\.org is gone on the server")))
      (should (= 1 (techo-sync-test-told "\\`n\\.org was purged on the server: n\\.org is open \
in buffer n\\.org: close it, then poll, and n\\.org moves to .*n\\.org_trash\\'")))
      (should (techo-sync-test-said "\\`n\\.org was purged on the server: it moves to \
.*n\\.org_trash at the next poll\\'" (techo-sync-behind "n.org")))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-feed-stop)
                           (techo-sync-test-bytes "n.org")
                           (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                     (list "c3" nil bytes 1)))
      ;; Closed now: the poll moves it.  Gone: not tried again, and its
      ;; later items with no node are passed over.
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c3"))))
      (techo-sync-test-reply (techo-sync-test-items
                              (techo-sync-test-item 4 techo-sync-test-id 4 "purge" :null)))
      (should (equal (list (techo-sync-field :cursor) techo-sync-test-wire
                           (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash")
                           (plist-get (techo-sync-test-record) :file))
                     (list "c4" nil nil bytes (file-truename "n.org_trash"))))
      (should (techo-sync-test-said "\\`n\\.org was purged on the server: its text is kept in \
.*n\\.org_trash\\'" (techo-sync-behind "n.org"))))))

(ert-deftest techo-sync-test-a-read-answering-404-marks-its-note-gone ()
  "A 404 to the read of n.org's node marks it gone on the server.
o.org's change after it is taken, and the cursor moves on."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-both-changed))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (techo-sync-test-said "404 not_found" (plist-get (techo-sync-test-record) :gone)))
    (should (= 1 (techo-sync-test-told "\\`n\\.org is gone on the server")))
    (should-not (techo-sync-test-behind))
    (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-feed-stop)) '("c2" nil)))))

;;;; The local trash (M2d1): the shell

(defun techo-sync-test-trash-item (seq revision &optional op fields)
  "Return the item SEQ, by OP, `trash' by default: n.org's node REVISION, trashed.
As the list shows a node, its body unchanged since revision 1 (snapshot
1).  FIELDS, an alist, change it."
  (techo-sync-test-item seq techo-sync-test-id revision (or op "trash")
                        (append `((kind . "note") (state . "trashed") (snapshot . 1)
                                  (props . ,(make-hash-table)))
                                fields)))

(defun techo-sync-test-untrash-item (seq revision)
  "Return the item SEQ, an untrash: n.org's node at REVISION, active again."
  (techo-sync-test-trash-item seq revision "untrash" '((state . "active"))))

(defun techo-sync-test-purge-item (seq revision)
  "Return the item SEQ, a purge of n.org's node at REVISION: no node."
  (techo-sync-test-item seq techo-sync-test-id revision "purge" :null))

(defun techo-sync-test-enrolled-note ()
  "Create n.org, enrolled as a file the person enrolled is.
Its drawer is enrolment's, with no tags line: a write of the server's
version would add one, so its bytes show that nothing is written."
  (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
  (techo-sync-test-created))

(defun techo-sync-test-inode (file)
  "Return FILE's inode and device."
  (file-attribute-file-identifier (file-attributes file)))

(defun techo-sync-test-polled (&rest items)
  "Poll, and answer the page of ITEMS."
  (techo-sync-poll)
  (techo-sync-test-reply (apply #'techo-sync-test-items items)))

(defun techo-sync-test-trashed ()
  "Create n.org, enrolled, and poll a page that trashes it; return its bytes.
The page moves it to its trash."
  (techo-sync-test-enrolled-note)
  (let ((bytes (techo-sync-test-bytes "n.org")))
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash"))
                   (list nil bytes)))
    bytes))

(defun techo-sync-test-bytes-or-nil (file)
  "Return FILE's bytes decoded from UTF-8, or nil when it is not there."
  (and (file-exists-p file) (techo-sync-test-bytes file)))

(defun techo-sync-test-told-once (regexp)
  "Check that exactly one line shown to the person matches REGEXP."
  (should (equal (list regexp (techo-sync-test-told regexp)) (list regexp 1))))

(ert-deftest techo-sync-test-a-trashed-note-moves-to-its-local-trash ()
  "A trash item changes the state alone: nothing is written, the file moves.
To NAME_trash.  Only the page is asked; the file made by enrolment,
with no tags line, moves whole, its bytes and its inode; the base is
the trashed node; the record keeps where the text came from, and the
trash file is not enrolled.  The person is told once, by its name."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")) (sent (length techo-sync-test-sent)))
      (let ((inode (techo-sync-test-inode "n.org")))
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
        (should (equal (techo-sync-test-inode "n.org_trash") inode)))
      (should (equal (mapcar (lambda (r) (plist-get r :url)) (nthcdr sent techo-sync-test-sent))
                     (list (techo-sync-test-page-url "c0"))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash")
                             (plist-get (plist-get record :base) :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :file) (plist-get record :trash)
                             (plist-get record :intent) (techo-sync-field :enrolled)
                             (techo-sync-field :cursor) (techo-sync-feed-stop) techo-sync-test-wire)
                       (list nil bytes "trashed" 2 (file-truename "n.org_trash")
                             (list :from (file-truename "n.org")) nil nil "c1" nil nil))))
      (techo-sync-test-told-once "\\`n\\.org was trashed on the server: its text is in \
.*/n\\.org_trash, and it comes back if untrashed\\'")
      ;; Nothing is owed now: a poll moves nothing more.
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-empty-page 1))
      (should (equal (list (techo-sync-test-bytes "n.org_trash") (file-exists-p "n.org"))
                     (list bytes nil))))))

(ert-deftest techo-sync-test-an-untrashed-note-moves-back ()
  "An untrash item changes the state alone: nothing is written; it moves back.
Byte for byte, its inode kept, the trash file gone; the base active;
the name enrolled again, with the save hook; the person told once.  An
edit of the server's then lands in the file as any does."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (remove-hook 'after-save-hook #'techo-sync--after-save)
      (let ((inode (techo-sync-test-inode "n.org_trash")))
        (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
        (should (equal (techo-sync-test-inode "n.org") inode)))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash")
                             (plist-get (plist-get record :base) :state)
                             (plist-get (plist-get record :base) :revision)
                             (plist-get record :file) (plist-get record :trash)
                             (techo-sync-field :enrolled)
                             (and (memq #'techo-sync--after-save after-save-hook) t))
                       (list bytes nil "active" 3 (file-truename "n.org") nil
                             (list (file-truename "n.org")) t))))
      (techo-sync-test-told-once "\\`n\\.org is on the server again: it is back from \
n\\.org_trash\\'")
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-items (techo-sync-test-item 3 techo-sync-test-id 4)))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (string-search "bread" (techo-sync-test-bytes "n.org"))))))

(ert-deftest techo-sync-test-a-trash-and-untrash-in-one-page-move-nothing ()
  "A trash and an untrash in one page: each item shows the node now, active.
The trash item is taken as the node is, active; the untrash's is held.
Nothing moves."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-trash-item 1 2 nil '((state . "active")
                                                                    (revision . 3)))
                              (techo-sync-test-untrash-item 2 3))
      (should (equal (list (techo-sync-test-bytes-or-nil "n.org") (file-exists-p "n.org_trash")
                           (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                           (plist-get (plist-get (techo-sync-test-record) :base) :state)
                           (techo-sync-field :cursor) techo-sync-test-wire)
                     (list bytes nil 3 "active" "c2" nil))))))

(ert-deftest techo-sync-test-a-purged-note-moves-to-its-local-trash ()
  "A purge of a Note at rest marks it gone and purged, and moves its file.
The base stays; the person is told once, the purge's words, not gone's."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash")
                             (and (plist-get record :gone) t) (plist-get record :purged)
                             (plist-get record :trash) (techo-sync-field :enrolled)
                             (plist-get (plist-get record :base) :revision)
                             (techo-sync-field :cursor) (techo-sync-feed-stop))
                       (list nil bytes t t (list :from (file-truename "n.org")) nil 1 "c1"
                             nil))))
      (techo-sync-test-told-once "\\`n\\.org was purged on the server: its text is kept in \
.*/n\\.org_trash\\'")
      (should (= 0 (techo-sync-test-told "is gone on the server"))))))

(ert-deftest techo-sync-test-a-purge-of-a-note-in-the-trash-moves-nothing ()
  "A purge of a Note whose text is in its trash moves nothing, and says it is kept."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (techo-sync-test-polled (techo-sync-test-purge-item 2 3))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash")
                             (plist-get record :purged) (plist-get record :file)
                             (directory-files "." nil "\\`n"))
                       (list nil bytes t (file-truename "n.org_trash") '("n.org_trash")))))
      (techo-sync-test-told-once "\\`n\\.org was purged on the server: its text is kept in \
.*/n\\.org_trash\\'"))))

(ert-deftest techo-sync-test-a-purged-note-with-an-unsent-edit-stays ()
  "A purge of a Note with an edit not sent: it stays, gone and purged, saying so.
Its file keeps the edit; a later poll moves nothing."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-empty-page 1))
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash")
                           (plist-get (techo-sync-test-record) :purged))
                     (list bytes nil t)))
      (let ((words "\\`n\\.org was purged on the server: it holds an edit not sent; its \
text is kept here, and Techo cannot send it, since the Note no longer exists on the \
server\\'"))
        (techo-sync-test-told-once words)
        (should (techo-sync-test-said words (techo-sync-behind "n.org")))))))

(ert-deftest techo-sync-test-a-file-changed-on-disk-stays-at-a-purge ()
  "A purge of a Note whose file another program changed: it stays, saying so."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (with-temp-file "n.org" (insert (techo-sync-test-text nil "* theirs\n")))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash"))
                     (list bytes nil)))
      (techo-sync-test-told-once "\\`n\\.org was purged on the server: it holds an edit not \
sent; its text is kept here, and Techo cannot send it, since the Note no longer exists \
on the server\\'"))))

(ert-deftest techo-sync-test-a-read-404-moves-nothing ()
  "A read that answers 404 marks the Note gone, never purged: the file stays.
A later poll moves nothing."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-empty-page 1))
      (should (equal (list (and (plist-get (techo-sync-test-record) :gone) t)
                           (plist-get (techo-sync-test-record) :purged)
                           (techo-sync-test-bytes-or-nil "n.org") (file-exists-p "n.org_trash"))
                     (list t nil bytes nil))))))

(ert-deftest techo-sync-test-a-move-waits-for-an-open-buffer ()
  "A Note open in a buffer is trashed: nothing is written, and its move waits.
Nothing is done to the buffer: its text, its modified flag and its undo
history stay, and the file its bytes and its inode, though the file
was made by enrolment, with no tags line.  The words name the buffer,
once, a tick telling nothing again; closed, the next poll moves the
file."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let* ((bytes (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-seeded "n.org"))
           (inode (techo-sync-test-inode "n.org"))
           (undo (buffer-local-value 'buffer-undo-list buffer))
           (words "\\`n\\.org was trashed on the server: n\\.org is open in buffer n\\.org: \
close it, then poll, and n\\.org moves to .*/n\\.org_trash\\'"))
      (unwind-protect
          (progn
            (should undo)
            (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
            (techo-sync--background #'techo-sync--poll)
            (techo-sync-test-reply (techo-sync-test-empty-page 1))
            (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-inode "n.org")
                                 (file-exists-p "n.org_trash")
                                 (plist-get (plist-get (techo-sync-test-record) :base) :state)
                                 (with-current-buffer buffer
                                   (list (buffer-string) (buffer-modified-p) buffer-file-name
                                         (eq buffer-undo-list undo))))
                           (list bytes inode nil "trashed"
                                 (list bytes nil (expand-file-name "n.org") t))))
            (techo-sync-test-told-once words)
            (should (techo-sync-test-said words (techo-sync-behind "n.org"))))
        (kill-buffer buffer))
      (techo-sync-poll)
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash"))
                     (list nil bytes))))))

(ert-deftest techo-sync-test-a-move-waits-for-a-buffer-on-the-target ()
  "A buffer on the name a file moves to holds the move, either way."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((buffer (find-file-noselect "n.org_trash")))
      (unwind-protect
          (progn
            (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
            (should (file-exists-p "n.org"))
            (techo-sync-test-told-once "\\`n\\.org was trashed on the server: n\\.org_trash is \
open in buffer n\\.org_trash: close it, then poll, and n\\.org moves to .*/n\\.org_trash\\'"))
        (kill-buffer buffer)))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-empty-page 1))
    (should (file-exists-p "n.org_trash"))
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
            (should (equal (list (file-exists-p "n.org") (file-exists-p "n.org_trash"))
                           '(nil t)))
            (techo-sync-test-told-once "\\`n\\.org is on the server again: n\\.org is open \
in buffer n\\.org: close it, then poll, and n\\.org_trash moves to .*/n\\.org\\'"))
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-move-waits-for-a-newer-auto-save ()
  "An auto-save file newer than the file holds its move (J10), till it goes.
A purge's: a trash's write is held by it before (J10)."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((auto-save (with-temp-buffer
                       (let ((buffer-file-name (expand-file-name "n.org")))
                         (make-auto-save-file-name)))))
      (write-region "unsaved\n" nil auto-save nil 'silent)
      (set-file-times auto-save (time-add nil 60))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (should (file-exists-p "n.org"))
      (techo-sync-test-told-once "\\`n\\.org was purged on the server: n\\.org has unsaved \
work in its auto-save file, .*: recover it with M-x recover-file, or delete the \
auto-save file, then poll again\\'")
      (delete-file auto-save)
      (techo-sync-poll)
      (should (equal (list (file-exists-p "n.org") (file-exists-p "n.org_trash")) '(nil t))))))

(ert-deftest techo-sync-test-a-move-waits-for-a-second-name-or-a-read-only-directory ()
  "A real hard link, or a read-only directory, holds the move, saying so.
A purge's: a trash's write is held by them before (J3, J7)."
  (dolist (cause '(link directory))
    (techo-sync-test-session
      (techo-sync-test-enrolled-note)
      (if (eq cause 'link) (add-name-to-file "n.org" "other.org")
        (set-file-modes default-directory #o555))
      (unwind-protect
          (progn
            (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
            (should (equal (list cause (file-exists-p "n.org") (file-exists-p "n.org_trash"))
                           (list cause t nil)))
            (techo-sync-test-told-once
             (if (eq cause 'link) "\\`n\\.org was purged on the server: n\\.org has a second \
name, a hard link, which a move would leave behind"
               "\\`n\\.org was purged on the server: n\\.org is in a read-only directory")))
        (set-file-modes default-directory #o755)))))

(ert-deftest techo-sync-test-untrash-never-overwrites-a-file-on-its-name ()
  "A move back onto a name another file took waits, and never overwrites it.
Once that file is gone, the next poll moves the text back."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (write-region "a new file\n" nil "n.org" nil 'silent)
      (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
      (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-bytes "n.org_trash")
                           (plist-get (plist-get (techo-sync-test-record) :base) :state))
                     (list "a new file\n" bytes "active")))
      (techo-sync-test-told-once "\\`n\\.org is on the server again, but another file is at \
n\\.org: move it away, then poll again, and n\\.org_trash moves back\\'")
      (rename-file "n.org" "mine.org")
      (techo-sync-poll)
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash")
                           (techo-sync-test-bytes "mine.org"))
                     (list bytes nil "a new file\n"))))))

(ert-deftest techo-sync-test-a-taken-trash-name-takes-the-id ()
  "A taken trash name takes the Note's ID; both taken, the move waits, naming both.
The file at a taken name is never touched."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org"))
          (second (format "n-%s.org_trash" techo-sync-test-id)))
      (write-region "other\n" nil "n.org_trash" nil 'silent)
      (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes second)
                           (techo-sync-test-bytes "n.org_trash")
                           (plist-get (techo-sync-test-record) :file))
                     (list nil bytes "other\n" (file-truename second))))))
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (write-region "other\n" nil "n.org_trash" nil 'silent)
    (make-symbolic-link "nowhere" (format "n-%s.org_trash" techo-sync-test-id))
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (should (file-exists-p "n.org"))
    (techo-sync-test-told-once (format "\\`n\\.org was trashed on the server, but n\\.org_trash \
and n-%s\\.org_trash are both taken: move one away, then poll again\\'" techo-sync-test-id))))

(ert-deftest techo-sync-test-the-trash-file-is-not-enrolled-and-its-save-sends-nothing ()
  "A save of the trash file is not taken: nothing is sent to a trashed node."
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (let ((record (techo-sync-test-record)) (sent (length techo-sync-test-sent))
          (buffer (find-file-noselect "n.org_trash")))
      (add-hook 'after-save-hook #'techo-sync--after-save)
      (unwind-protect
          (with-current-buffer buffer
            (goto-char (point-max))
            (insert "* by hand\n")
            (let ((make-backup-files nil)) (save-buffer)))
        (kill-buffer buffer)
        (remove-hook 'after-save-hook #'techo-sync--after-save))
      (should (equal (list (techo-sync-field :enrolled) (length techo-sync-test-sent)
                           techo-sync-test-wire (techo-sync-test-record))
                     (list nil sent nil record))))))

(ert-deftest techo-sync-test-an-edited-trash-file-holds-its-untrash-saying-the-way-out ()
  "A trash file edited by hand holds its move back, saying how to get out.
The untrash is taken, writing nothing.  Put back as it was, the next
poll moves it back."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed))
          (words "\\`n\\.org is on the server again: n\\.org_trash, where its text is kept, \
changed on disk since it was trashed: put back what it held and poll again, or forget the \
Note with M-x techo-sync-forget in its buffer\\'"))
      (write-region (concat bytes "* by hand\n") nil "n.org_trash" nil 'silent)
      (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
      (should (equal (list (file-exists-p "n.org")
                           (plist-get (plist-get (techo-sync-test-record) :base) :state))
                     '(nil "active")))
      (techo-sync-test-told-once words)
      (should (techo-sync-test-said words (techo-sync-behind "n.org")))
      (write-region bytes nil "n.org_trash" nil 'silent)
      (techo-sync-poll)
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash"))
                     (list bytes nil))))))

(ert-deftest techo-sync-test-an-edited-trash-file-holds-a-write-into-it-saying-the-way-out ()
  "A trash file edited by hand holds a write of the server's version into it.
An untrash with an edit, read: the words say how to get out, not that
merging is not done."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (write-region (concat bytes "* by hand\n") nil "n.org_trash" nil 'silent)
      (techo-sync-test-polled (techo-sync-test-trash-item 2 3 "untrash"
                                                          '((state . "active") (snapshot . 3))))
      (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :state)
                           techo-sync-test-wire)
                     '("trashed" nil)))
      (should (equal (techo-sync-test-behind :why)
                     "n.org_trash, where the text of n.org is kept, changed on disk since it was \
trashed: put back what it held and poll again, or forget the Note with M-x techo-sync-forget \
in its buffer")))))

(ert-deftest techo-sync-test-a-trashed-note-with-a-local-edit-stays-behind-saying-so ()
  "A trash item for a Note with an edit not sent: behind, its file kept, saying so.
The next poll's judge keeps those words, and `techo-sync-behind' says them."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash")
                           (plist-get (plist-get (techo-sync-test-record) :base) :state)
                           (techo-sync-test-behind :why))
                     (list bytes nil "active" "the Note was trashed on the server while it \
holds an edit not sent: kept here")))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-empty-page 1))
      (should (equal (list (techo-sync-test-behind :why) (techo-sync-behind "n.org")
                           techo-sync-test-wire)
                     (list "the Note was trashed on the server while it holds an edit not sent: \
kept here"
                           "revision 2 waits: the Note was trashed on the server while it holds \
an edit not sent: kept here"
                           nil))))))

(ert-deftest techo-sync-test-a-tags-item-is-written-not-taken-as-state-alone ()
  "An item that changes the tags, its body unchanged, is written, not taken as state."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-sync-test-polled (techo-sync-test-item 1 techo-sync-test-id 2 "tags"
                                                  `((kind . "note") (snapshot . 1)
                                                    (tags . ["home"])
                                                    (props . ,(make-hash-table)))))
    (should (string-search ":TECHO_TAGS: [\"home\"]" (techo-sync-test-bytes "n.org")))))

(ert-deftest techo-sync-test-a-trash-item-waits-for-a-write-not-acknowledged ()
  "A trash while a write into the file is not acknowledged: behind, nothing moved.
The base stays; the words are the write's."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-read-answer)))
    (should (plist-get (techo-sync-test-record) :intent))
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :behind nil))
    (cl-letf (((symbol-function 'techo-sync--recover-intents) #'ignore))
      (techo-sync-test-polled (techo-sync-test-trash-item 2 3)))
    (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :state)
                         (file-exists-p "n.org_trash"))
                   '("active" nil)))
    (should (techo-sync-test-said "\\`a write of the server's version into n\\.org is not \
acknowledged yet" (techo-sync-test-behind :why)))))

(ert-deftest techo-sync-test-a-trash-after-an-archive-settles-the-note-behind ()
  "A Note behind an archive it does not take is settled by a later trash it takes.
Its read showed the archive (`:tried'), so no read goes for it; the
trash, a change of state alone, takes the base past it."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :behind
                                       '(:revision 2 :why "archived" :tried 2)))
    (techo-sync-test-polled (techo-sync-test-trash-item 1 3))
    (should (equal (list (techo-sync-test-behind)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (file-exists-p "n.org_trash"))
                   '(nil 3 t)))))

(ert-deftest techo-sync-test-a-trash-read-at-a-catch-up-writes-nothing ()
  "A Note behind, read and found trashed, its content the base's: nothing written.
Not the file, made by enrolment with no tags line, nor its open buffer,
whose undo history stays; the move waits for the buffer."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :behind
                                       '(:revision 2 :why "a stand-in")))
    (let* ((bytes (techo-sync-test-bytes "n.org")) (inode (techo-sync-test-inode "n.org"))
           (buffer (techo-sync-test-seeded "n.org"))
           (undo (buffer-local-value 'buffer-undo-list buffer)))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
            (techo-sync-test-reply (techo-sync-test-answer
                                    200 (techo-sync-test-node techo-sync-test-id 2
                                                              '((state . "trashed")))))
            (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-inode "n.org")
                                 (plist-get (plist-get (techo-sync-test-record) :base) :state)
                                 (techo-sync-test-behind)
                                 (with-current-buffer buffer
                                   (list (buffer-modified-p) (eq buffer-undo-list undo))))
                           (list bytes inode "trashed" nil '(nil t)))))
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-trash-read-after-the-note-changed-is-not-taken-so ()
  "A trashed node read while the Note took an edit, or a write not acknowledged:
the read goes the write's way, which holds it."
  (dolist (change '(edit intent))
    (techo-sync-test-session
      (techo-sync-test-enrolled-note)
      (techo-store-put-record techo-sync--store techo-sync-test-id
                              (plist-put (techo-sync-test-record) :behind
                                         '(:revision 2 :why "a stand-in")))
      (techo-sync-poll)
      (pcase change
        ('edit (techo-sync-test-save (techo-sync-test-text nil "* mine\n")))
        (_ (techo-store-put-record techo-sync--store techo-sync-test-id
                                   (plist-put (techo-sync-test-record) :intent
                                              '(:before "x" :after "y")))))
      (techo-sync-test-reply (techo-sync-test-answer
                              200 (techo-sync-test-node techo-sync-test-id 2
                                                        '((state . "trashed")))))
      (should (equal (list change
                           (plist-get (plist-get (techo-sync-test-record) :base) :state)
                           (techo-sync-test-behind :revision))
                     (list change "active" 2))))))

(ert-deftest techo-sync-test-commands-find-a-note-in-its-trash-by-its-own-name ()
  "Resume, resolve and undo, by the Note's own name, find it in its trash.
None says it is not synced."
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (let ((file (expand-file-name "n.org")))
      (should-not (condition-case nil (progn (techo-sync-resume file) nil) (user-error t)))
      (techo-sync-resolve file)
      (techo-sync-undo-merge file)
      (should (= 0 (techo-sync-test-told "is not synced"))))))

(ert-deftest techo-sync-test-a-file-put-at-the-old-name-during-the-move-is-kept ()
  "Another program's file put at the old name during the move keeps that name.
Between the new name and the old one's removal: the move stops, both
files stay as they are, and the intent waits, its words naming both."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")) (link (symbol-function 'add-name-to-file)))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (apply link args)
                   (write-region "theirs\n" nil "n.org.new" nil 'silent)
                   (rename-file "n.org.new" "n.org" t))))
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2)))
      (should (equal (list (techo-sync-test-bytes-or-nil "n.org")
                           (techo-sync-test-bytes-or-nil "n.org_trash")
                           (plist-get (plist-get (techo-sync-test-record) :intent) :move))
                     (list "theirs\n" bytes 'trash)))
      (techo-sync-test-told-once "\\`the move of n\\.org to n\\.org_trash is not acknowledged \
yet: n\\.org and n\\.org_trash are both there, as two different files: Techo deletes \
neither; remove the one that is not the Note's, then poll again\\'"))))

(ert-deftest techo-sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash ()
  "A Note trashed while open, then edited and saved: its words say it is trashed.
The trash takes the base, writing nothing; the move waits for the
buffer.  The save goes, and the server refuses it, `wrong_state': the
words say the Note is in the server's trash and its text is kept, not
to change it and save again; `techo-sync-behind' says it is kept."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((buffer (find-file-noselect "n.org")))
      (add-hook 'after-save-hook #'techo-sync--after-save)
      (unwind-protect
          (progn
            (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
            (should (equal (plist-get (plist-get (techo-sync-test-record) :base) :state)
                           "trashed"))
            (with-current-buffer buffer
              (goto-char (point-max))
              (insert "* mine\n")
              (let ((make-backup-files nil)) (save-buffer)))
            (should (equal (techo-sync-test-header (techo-sync-test-request) "If-Match")
                           "\"2\""))
            (techo-sync-test-reply (techo-sync-test-echoed 409 '((code . "wrong_state")))))
        (kill-buffer buffer)
        (remove-hook 'after-save-hook #'techo-sync--after-save))
      (techo-sync-test-told-once "\\`n\\.org is in the server's trash, which refused the \
save: its text is kept here, and nothing can be sent to it while it is trashed\\'")
      (should (= 0 (techo-sync-test-told "Change the Note and save again")))
      (should (equal (techo-sync-behind "n.org")
                     "n.org was trashed on the server while it holds an edit not sent: kept \
here"))
      (techo-sync-poll)
      (should (equal (list (file-exists-p "n.org") (file-exists-p "n.org_trash")) '(t nil))))))

(ert-deftest techo-sync-test-forget-finds-a-note-in-its-trash-by-either-name ()
  "Forgetting a Note in its trash by its trash file's name or its own forgets it.
Its text stays; a later untrash moves nothing.  A file never synced
is said to be so."
  (dolist (name '("n.org_trash" "n.org"))
    (techo-sync-test-session
      (techo-sync-test-trashed)
      (techo-sync-forget (expand-file-name name))
      (should (equal (list name (techo-sync-test-record)) (list name nil)))
      (techo-sync-test-told-once "\\`n\\.org is no longer synced\\'")
      (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
      (should (equal (list name (file-exists-p "n.org") (file-exists-p "n.org_trash"))
                     (list name nil t)))
      (techo-sync-forget (expand-file-name "other.org"))
      (techo-sync-test-told-once "\\`other\\.org was not synced\\'"))))

(ert-deftest techo-sync-test-a-purge-confirmed-after-a-read-404-moves-the-file ()
  "A Note a read's 404 marked gone is purged when the feed shows its node null.
The feed's action stays the model's, the item passed over; the shell
marks it purged, and its file moves to its trash."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
      (should (equal (list (and (plist-get (techo-sync-test-record) :gone) t)
                           (plist-get (techo-sync-test-record) :purged) (file-exists-p "n.org"))
                     '(t nil t)))
      (techo-sync-test-polled (techo-sync-test-purge-item 2 3))
      (should (equal (list (plist-get (techo-sync-test-record) :purged)
                           (file-exists-p "n.org") (techo-sync-test-bytes-or-nil "n.org_trash"))
                     (list t nil bytes)))
      (techo-sync-test-told-once "\\`n\\.org was purged on the server: its text is kept in \
.*/n\\.org_trash\\'"))))

(ert-deftest techo-sync-test-a-trash-name-another-note-holds-is-not-taken-again ()
  "A trash name another Note's record holds is not free, its file gone or not.
A Note purged into n.org_trash, that file deleted; a second Note at
n.org, trashed, takes the name with its ID; the first keeps its own."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
    (delete-file "n.org_trash")
    (techo-sync-test-save (techo-sync-test-other-text) "n.org")
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-other-id 1)))
    (techo-sync-test-polled
     (techo-sync-test-item 2 techo-sync-test-other-id 2 "trash"
                           `((kind . "note") (state . "trashed") (snapshot . 1)
                             (props . ,(make-hash-table)))))
    (let ((second (file-truename (format "n-%s.org_trash" techo-sync-test-other-id))))
      (should (equal (list (plist-get (techo-sync-test-record) :file)
                           (plist-get (techo-sync-record techo-sync-test-other-id) :file)
                           (file-exists-p "n.org") (file-exists-p "n.org_trash")
                           (file-exists-p second))
                     (list (file-truename "n.org_trash") second nil nil t))))))

(ert-deftest techo-sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is ()
  "A move back onto a taken name says what took it, and never overwrites it.
A file holding this same Note; another Note's file; another Note's
record, its file gone."
  (dolist (case '(same note claimed))
    (techo-sync-test-session
      (techo-sync-test-trashed)
      (pcase case
        ('same (copy-file "n.org_trash" "n.org"))
        (_ (techo-sync-test-save (techo-sync-test-other-text) "n.org")
           (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                               techo-sync-test-other-id 1)))
           (when (eq case 'claimed) (delete-file "n.org"))))
      (let ((there (and (file-exists-p "n.org") (techo-sync-test-bytes "n.org"))))
        (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
        (should (equal (list case (techo-sync-test-bytes-or-nil "n.org")
                             (file-exists-p "n.org_trash"))
                       (list case there t))))
      (techo-sync-test-told-once
       (pcase case
         ('same "\\`n\\.org is on the server again, but n\\.org holds this same Note already")
         ('note "\\`n\\.org is on the server again, but n\\.org is the file of another Note")
         (_ "\\`n\\.org is on the server again, but another Note Techo syncs names n\\.org"))))))

(ert-deftest techo-sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work ()
  "A purged Note in review is kept, its words not the review's ways out."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :review
                                       '(:revision 1 :words "resolve it")))
    (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
    (should (file-exists-p "n.org"))
    (techo-sync-test-told-once "\\`n\\.org was purged on the server: it was in review; its \
text is kept here, and Techo cannot send it, since the Note no longer exists on the \
server\\'")))

(ert-deftest techo-sync-test-a-trash-file-gone-from-disk-is-said-so ()
  "A local trash deleted by hand: the words say it is gone, not that it keeps text.
Trashed, then purged, its words say so; on the server again, nothing
moves back, and the words say why."
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (delete-file "n.org_trash")
    (should (techo-sync-test-said "\\`n\\.org was trashed on the server, and .*/n\\.org_trash, \
where its text was kept, is gone from disk\\'" (techo-sync-behind "n.org")))
    (techo-sync-test-polled (techo-sync-test-purge-item 2 3))
    (techo-sync-test-told-once "\\`n\\.org was purged on the server, and .*/n\\.org_trash, \
where its text was kept, is gone from disk\\'"))
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (delete-file "n.org_trash")
    (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
    (should-not (file-exists-p "n.org"))
    (techo-sync-test-told-once "\\`n\\.org is on the server again, but n\\.org_trash is gone \
from disk: nothing moves\\'")))

(ert-deftest techo-sync-test-an-error-deciding-a-move-says-the-move ()
  "An error in a move's recovery is told once, in a move's words, not a write's."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (catch 'techo-sync-test-killed
      (cl-letf (((symbol-function 'techo-note-move)
                 (lambda (&rest _) (throw 'techo-sync-test-killed t))))
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2))))
    (cl-letf (((symbol-function 'techo-sync--recover-move)
               (lambda (&rest _) (error "Something unexpected"))))
      (techo-sync-poll))
    (techo-sync-test-told-once "\\`n\\.org: its move from n\\.org to n\\.org_trash was not \
decided: Something unexpected; the next poll tries again\\'")
    (should (= 0 (techo-sync-test-told "the write of")))))

(ert-deftest techo-sync-test-a-note-reached-through-a-link-moves-its-target ()
  "A Note enrolled through a symbolic link: its file, the link's target, moves.
The text is never out of reach: it moves beside the target, the words
give its whole path, and the link, dangling meanwhile, leads to the
text again once untrashed."
  (techo-sync-test-session
    (make-directory "real")
    (techo-sync-test-save (techo-sync-test-text nil nil "[]") "real/n.org")
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-id 1)))
    (make-symbolic-link (expand-file-name "real/n.org") "n.org")
    (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
      (should (equal (list (file-exists-p "n.org") (file-symlink-p "n.org")
                           (techo-sync-test-bytes "real/n.org_trash"))
                     (list nil (expand-file-name "real/n.org") bytes)))
      (techo-sync-test-told-once (format "\\`n\\.org was trashed on the server: its text is \
in %s, and it comes back if untrashed\\'"
                                         (regexp-quote (abbreviate-file-name
                                                        (file-truename "real/n.org_trash")))))
      (techo-sync-test-polled (techo-sync-test-untrash-item 2 3))
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "real/n.org_trash"))
                     (list bytes nil))))))

(defvar org-agenda-files)
(defvar org-agenda-skip-unavailable-files)
(defvar org-directory)

(ert-deftest techo-sync-test-the-trashed-words-say-org-agenda-files-names-it ()
  "A Note named by name in the variable `org-agenda-files': the words say so.
Org's agenda asks about a file it names that is gone.  Named by its
directory, or with unavailable files skipped, it is not said."
  (dolist (case '(name directory skipped))
    (techo-sync-test-session
      (let ((org-agenda-files (list (if (eq case 'directory) default-directory "n.org")))
            (org-directory default-directory)
            (org-agenda-skip-unavailable-files (eq case 'skipped)))
        (techo-sync-test-enrolled-note)
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
        (should (equal (list case (techo-sync-test-told "; org-agenda-files names .*/n\\.org: \
take it out there, or the agenda asks about it\\'"))
                       (list case (if (eq case 'name) 1 0)))))))
  ;; A remote name in the list is never looked up.
  (techo-sync-test-session
    (let ((org-agenda-files (list "/ssh:host.invalid:/notes/n.org" "n.org"))
          (org-directory default-directory) (org-agenda-skip-unavailable-files nil)
          (asked nil) (truename (symbol-function 'file-truename)))
      (techo-sync-test-enrolled-note)
      (cl-letf (((symbol-function 'file-truename)
                 (lambda (name &rest args)
                   (when (file-remote-p name) (push name asked))
                   (apply truename name args))))
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2)))
      (should (equal (list asked (techo-sync-test-told "; org-agenda-files names "))
                     '(nil 1))))))

(ert-deftest techo-sync-test-the-words-keep-the-persons-file-name ()
  "A Note in its trash is named by its file's name, not the trash file's.
`techo-sync-behind' answers for either name, and the gone words name it
so too."
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (should (equal (techo-sync--name (techo-sync-test-record)) "n.org"))
    (let ((words "\\`n\\.org was trashed on the server: its text is in .*/n\\.org_trash, and \
it comes back if untrashed\\'"))
      (should (techo-sync-test-said words (techo-sync-behind "n.org")))
      (should (techo-sync-test-said words (techo-sync-behind "n.org_trash"))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-items
                            (techo-sync-test-trash-item 2 3 "update" '((snapshot . 3)))))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (should (= 1 (techo-sync-test-told "\\`n\\.org is gone on the server")))))

(ert-deftest techo-sync-test-a-start-again-confirms-a-note-in-the-trash ()
  "After a 410, a Note in its trash is read again: as it was, it stays there.
Nothing is written or moved, and it is settled."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-expired))
      (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m0
                              (techo-sync-test-answer
                               200 (techo-sync-test-node techo-sync-test-id 2
                                                         '((state . "trashed"))))))
      (techo-sync-test-reply (techo-sync-test-empty-page 5))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash")
                           (plist-get (techo-sync-test-record) :settle)
                           (plist-get (plist-get (techo-sync-test-record) :base) :state))
                     (list nil bytes nil "trashed"))))))

(ert-deftest techo-sync-test-a-restore-from-before-the-trash-moves-it-back ()
  "A start again whose read shows the Note active, before its trash: it moves back.
The settle's read is written as any read is, then the file moves back;
the words say the Note is on the server again."
  (techo-sync-test-session
    (techo-sync-test-trashed)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (let ((record (techo-sync-test-record)) (bytes (techo-sync-test-bytes-or-nil "n.org")))
      (should (equal (list (and bytes (techo-sync-test-hash bytes)) (file-exists-p "n.org_trash")
                           (plist-get record :settle) (plist-get (plist-get record :base) :state)
                           (and bytes (string-suffix-p "#+title: Shopping\n* apples\n" bytes) t))
                     (list (plist-get record :agreed-hash) nil nil "active" t))))
    (techo-sync-test-told-once "\\`n\\.org is on the server again: it is back from \
n\\.org_trash\\'")))

(ert-deftest techo-sync-test-a-note-in-the-trash-whose-settle-read-answers-404-stays-purged ()
  "A purged Note in its trash, read again after a 410: a 404 keeps it purged there."
  (techo-sync-test-session
    (let ((bytes (techo-sync-test-trashed)))
      (techo-sync-test-polled (techo-sync-test-purge-item 2 3))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-expired))
      (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                     (techo-sync-test-answer
                                                      404 '((code . "not_found")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :purged) (and (plist-get record :gone) t)
                             (plist-get record :settle) (techo-sync-test-bytes "n.org_trash")
                             (file-exists-p "n.org"))
                       (list t t nil bytes nil)))))))

(ert-deftest techo-sync-test-a-purged-note-read-again-after-a-restore-comes-back ()
  "A Note moved to its trash by a purge, read again after a 410: alive, it is back.
The read settles it: gone and purged no more."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (should (file-exists-p "n.org_trash"))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-expired))
      (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
      (techo-sync-test-reply (techo-sync-test-m0-node 1))
      (should (equal (list (plist-get (techo-sync-test-record) :purged)
                           (plist-get (techo-sync-test-record) :gone))
                     '(nil nil)))
      (techo-sync-poll)
      (should (equal (list (techo-sync-test-bytes "n.org") (file-exists-p "n.org_trash"))
                     (list bytes nil))))))

(ert-deftest techo-sync-test-a-purged-note-shown-alive-comes-back-and-moves-back ()
  "A purged Note in its trash whose node an item shows alive comes back.
Gone and purged no more, its file moves back."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash"))
                     (list nil bytes)))
      (techo-sync-test-polled (techo-sync-test-untrash-item 2 4))
      (should (equal (list (plist-get (techo-sync-test-record) :purged)
                           (plist-get (techo-sync-test-record) :gone)
                           (techo-sync-test-bytes-or-nil "n.org") (file-exists-p "n.org_trash"))
                     (list nil nil bytes nil))))))

(ert-deftest techo-sync-test-a-move-inside-a-transaction-is-refused ()
  "A move is never made inside a store transaction: it signals, and nothing moves."
  (techo-sync-test-session
    (techo-sync-test-enrolled-note)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :purged t))
    (should-error (techo-sync--event
                   (lambda () (techo-sync--move techo-sync-test-id 'trash))))
    (should (equal (list (file-exists-p "n.org") (file-exists-p "n.org_trash")
                         (plist-get (techo-sync-test-record) :intent))
                   '(t nil nil)))))

(ert-deftest techo-sync-test-link-items-are-passed-over ()
  "A `link' or `unlink' item is passed over: no read, no hold, and the feed goes on."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply
     (techo-sync-test-items (techo-sync-test-item 1 techo-sync-test-id 2 "link")
                            (techo-sync-test-item 2 techo-sync-test-id 3 "unlink")
                            (techo-sync-test-item 3 techo-sync-test-other-id 2)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (equal (list (techo-sync-test-behind) (plist-get (techo-sync-test-record) :gone)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (techo-sync-field :cursor) (techo-sync-feed-stop)
                         techo-sync-test-wire)
                   '(nil nil 1 "c3" nil nil)))))

(ert-deftest techo-sync-test-an-op-the-guide-does-not-list-is-the-node-changed ()
  "An item of an op the guide does not list is taken as \"this node changed\".
The Note's node is read and written, the other Note's change after it
is taken too, and the cursor moves on: the feed does not stop."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-both-changed nil "frobnicate"))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (string-search "bread" (techo-sync-test-bytes "n.org")))
    (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
    (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (techo-sync-test-behind) (techo-sync-field :cursor)
                         (techo-sync-feed-stop) techo-sync-test-wire)
                   '(2 nil "c2" nil nil)))))

(ert-deftest techo-sync-test-an-empty-page-leaves-the-stored-cursor ()
  "An empty page gives back the cursor it was asked after; another stays unkept.
The stored cursor and seq stay, whatever cursor the empty page carries."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-poll)
    (let ((cursor (techo-sync-field :cursor)) (seq (techo-sync-field :seq)))
      (should (equal (plist-get (techo-sync-test-request) :url)
                     (techo-sync-test-page-url cursor)))
      (techo-sync-test-reply (techo-sync-test-answer
                              200 `((items . []) (cursor . "c9")
                                    (latest . ((seq . ,seq))))))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)
                           (techo-sync-feed-stop) techo-sync-test-wire)
                     (list cursor seq nil nil))))))

(ert-deftest techo-sync-test-a-node-that-shows-no-snapshot-is-read ()
  "An item whose node shows no snapshot, or a null one, has its node read.
The old body is never agreed at the new revision unread."
  (dolist (snapshot '(none :null))
    (techo-sync-test-session
      (techo-sync-test-created)
      (techo-sync-poll)
      (let ((node `((id . ,techo-sync-test-id) (state . "active") (parent . :null)
                    (title . "Shopping") (content_type . "text/org") (tags . [])
                    (revision . 2))))
        (techo-sync-test-reply
         (techo-sync-test-answer
          200 `((items . [((seq . 1) (op . "update") (id . ,techo-sync-test-id)
                           (revision . 2)
                           (node . ,(if (eq snapshot 'none) node
                                      (append node '((snapshot . :null))))))])
                (cursor . "c1") (latest . ((seq . 1)))))))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (string-search "bread" (techo-sync-test-bytes "n.org")))
      (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                           (techo-sync-field :cursor) (techo-sync-feed-stop))
                     '(2 "c1" nil))))))

(ert-deftest techo-sync-test-what-stops-the-whole-feed-still-does ()
  "A refused page or a malformed one stops the feed.
The cursor stays; no Note is behind, and the other Note's change after
it is not read.  A refusal is a 4xx but a 429: a 5xx or a 429 pauses
the feed (slice M2c2)."
  (dolist (page (list (techo-sync-test-answer 400 '((code . "invalid_request")))
                      (techo-sync-test-items
                       (techo-sync-test-item 2 techo-sync-test-id 2)
                       (techo-sync-test-item 3 techo-sync-test-other-id 2))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-poll)
      (techo-sync-test-reply page)
      (should (techo-sync-feed-stop))
      (should (equal (list (techo-sync-field :cursor) techo-sync-test-wire
                           (techo-sync-test-behind)
                           (techo-sync-test-behind nil techo-sync-test-other-id))
                     '("c0" nil nil nil))))))

(ert-deftest techo-sync-test-a-note-behind-catches-up-at-the-next-poll ()
  "Its cause gone, the next poll reads a Note behind before it asks the page.
The read is written as a feed item's is, and the Note is no longer
behind; then the page is asked, after the cursor that moved on.  A
poll after that asks the page first."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (string-search "bread" (techo-sync-test-bytes "n.org")))
    (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (techo-sync-test-behind) (techo-sync-behind "n.org"))
                   '(2 nil nil)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
    (techo-sync-test-reply (techo-sync-test-empty-page 2))
    (should-not techo-sync-test-wire)
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))))

(ert-deftest techo-sync-test-a-poll-kept-during-a-page-catches-up-before-its-page ()
  "A poll during a page is kept: after the page, a Note behind is read first.
Then the page is asked."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed))
                 (should (techo-sync-test-behind)))
        (techo-sync-test-kill buffer)))
    ;; o.org's read is out: the poll is kept.
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (list (techo-sync-test-behind) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-page-url "c2")))))))

(ert-deftest techo-sync-test-a-note-no-longer-behind-at-its-turn-is-not-read ()
  "A Note the poll judged ready but no longer behind at its turn is not read.
Forgotten while another Note's read is out; or caught up, between a
poll kept during a page and its turn after it, by the page itself."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((n (techo-sync-test-edited "n.org")) (o (techo-sync-test-edited "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (techo-sync-test-kill n)
        (techo-sync-test-kill o)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-forget "o/o.org")
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2")))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (should (techo-sync-test-behind))
            (techo-sync-poll)
            (techo-sync-test-reply
             (techo-sync-test-items (techo-sync-test-item 2 techo-sync-test-other-id 2)
                                    (techo-sync-test-item 3 techo-sync-test-id 3)))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url)))))
        (techo-sync-test-kill buffer)))
    ;; A poll kept during the page judges n.org ready; the page then
    ;; takes its item and catches it up.
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (techo-sync-test-node techo-sync-test-id 3
                                                      '((body . "* bread\n")))))
    (should (equal (list (techo-sync-test-behind) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-page-url "c3")))))))

(ert-deftest techo-sync-test-a-catch-up-that-fails-holds-only-its-note ()
  "A Note behind that still cannot take its revision stays behind, in fresh words.
The other Notes behind are tried, and the page is asked.  A cause found
before the read reads nothing; a read that fails leaves the Note for
the next poll.  The person is told when the words change, not each time."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((n (techo-sync-test-edited "n.org")) (o (techo-sync-test-edited "o/o.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-both-changed))
            (should (equal (list (techo-sync-test-behind :revision)
                                 (techo-sync-test-behind :revision techo-sync-test-other-id)
                                 techo-sync-test-wire)
                           '(2 2 nil)))
            (techo-sync-test-kill o)
            (techo-sync-poll)
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
            (techo-sync-test-reply (techo-sync-test-other-read))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
            (techo-sync-test-reply (techo-sync-test-empty-page 2))
            (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
            (should-not (techo-sync-test-behind nil techo-sync-test-other-id))
            (should (techo-sync-test-said "unsaved edits" (techo-sync-test-behind :why)))
            (should (= 1 (techo-sync-test-told "\\`n\\.org is behind the server"))))
        (techo-sync-test-kill n)
        (when (buffer-live-p o) (techo-sync-test-kill o))))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-answer 403 '((code . "forbidden"))))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
    (should (equal (techo-sync-test-behind :revision) 2))
    (should (techo-sync-test-said "answered 403" (techo-sync-test-behind :why)))
    (should (= 2 (techo-sync-test-told "\\`n\\.org is behind the server")))))

(ert-deftest techo-sync-test-a-notes-own-write-settles-behind-once-caught-up ()
  "A Note's own write that lands at the revision waiting, or past it, settles it.
One that lands short of it does not.  An upload's PUT, and a create's
hand-off, which carries a revision waiting past its own.  `:behind' is
put on by hand: a stand-in for a page shown while the request was out."
  (cl-flet ((behind (revision)
              (techo-store-put-record
               techo-sync--store techo-sync-test-id
               (plist-put (techo-sync-test-record) :behind
                          (list :revision revision :why "a stand-in")))))
    (techo-sync-test-session
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (behind 3)
      (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((body . "* one\n")))))
      (should (equal (techo-sync-test-behind :revision) 3))
      (techo-sync-test-save (techo-sync-test-text nil "* two\n"))
      (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                          techo-sync-test-id 3
                                                          '((body . "* two\n")))))
      (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                           (techo-sync-test-behind))
                     '(3 nil))))
    (dolist (revision '(1 2))
      (techo-sync-test-session
        (techo-sync-test-save (techo-sync-test-text))
        (behind revision)
        (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                            techo-sync-test-id 1)))
        (should (equal (list revision (plist-get (techo-sync-test-record) :machine)
                             (techo-sync-test-behind :revision))
                       (list revision 'upload (and (= revision 2) 2))))))))

;;;; Round two of M2a1a: a Note back, a read once, errors, pauses, late holds

(defun techo-sync-test-stand-in-stop ()
  "Stop the Note by hand, its file as agreed: a stand-in for any stop."
  (techo-sync--event (lambda () (techo-sync--stop techo-sync-test-id "a stand-in stop"))))

(defun techo-sync-test-other-put-out ()
  "Save a local edit to o.org; its PUT stays out on the wire."
  (techo-sync-test-save (string-replace "* apples\n" "* mine\n" (techo-sync-test-other-text))
                        "o/o.org")
  (should (equal (plist-get (techo-sync-test-request) :method) "PUT")))

(defun techo-sync-test-other-put-answer ()
  "Return the answer to o.org's PUT: revision 3, its body as saved."
  (techo-sync-test-echoed 200 (techo-sync-test-node techo-sync-test-other-id 3
                                                    '((body . "* mine\n")))))

(ert-deftest techo-sync-test-a-gone-note-whose-node-shows-alive-comes-back ()
  "A later item that shows a gone Note's node alive brings it back.
Its record is gone no more, the person is told once, and the item is
taken as any Note's is: here read and written."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-both-changed))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (plist-get (techo-sync-test-record) :gone))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
    (techo-sync-test-reply (techo-sync-test-items (techo-sync-test-item 3 techo-sync-test-id 3)))
    (should (equal (list (plist-get (techo-sync-test-record) :gone) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-node-url)))))
    (should (= 1 (techo-sync-test-told "\\`n\\.org is on the server again")))
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (techo-sync-test-node techo-sync-test-id 3
                                                      '((body . "* bread\n")))))
    (should (string-search "bread" (techo-sync-test-bytes "n.org")))
    (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (techo-sync-field :cursor) (techo-sync-feed-stop))
                   '(3 "c3" nil)))))

(ert-deftest techo-sync-test-an-archived-note-is-read-once-per-revision ()
  "A Note archived on the server is read once for the revision that waits.
The read shows it archived: nothing is written and the base stays.  The
read is kept (`:tried'), so later polls neither read nor judge it again,
and its words stay; a later item at a newer revision lets one read
more."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-only-itself
     "\\`the Note was archive on the server"
     :page (techo-sync-test-both-changed 2 "archive" '((state . "archived"))))
    (let ((bytes (techo-sync-test-bytes "n.org")) (reads 0))
      (cl-flet ((polls (revision)
                  (setq reads 0)
                  (dotimes (_ 3)
                    (techo-sync-poll)
                    (when (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))
                      (cl-incf reads)
                      (techo-sync-test-reply
                       (techo-sync-test-answer
                        200 (techo-sync-test-node techo-sync-test-id revision
                                                  '((state . "archived")
                                                    (body . "* archived text\n"))))))
                    (should (equal (techo-sync-test-urls)
                                   (list (techo-sync-test-page-url
                                          (format "c%d" (techo-sync-field :seq))))))
                    (techo-sync-test-reply (techo-sync-test-empty-page
                                            (techo-sync-field :seq))))))
        (polls 2)
        (should (equal (list reads (techo-sync-test-behind :tried)
                             (techo-sync-test-bytes "n.org")
                             (plist-get (plist-get (techo-sync-test-record) :base) :state))
                       (list 1 2 bytes "active")))
        (should (techo-sync-test-said "archived or moved"
                                      (techo-sync-test-behind :why)))
        ;; Nor judged again: a file cause that comes meanwhile leaves the
        ;; read's words.
        (let ((buffer (techo-sync-test-edited "n.org")))
          (unwind-protect
              (progn
                (techo-sync-poll)
                (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
                (techo-sync-test-reply (techo-sync-test-empty-page 2))
                (should (techo-sync-test-said "archived or moved"
                                              (techo-sync-test-behind :why))))
            (techo-sync-test-kill buffer)))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-items
                                (techo-sync-test-item 3 techo-sync-test-id 3 "update"
                                                      '((state . "archived")))))
        (polls 3)
        (should (equal (list reads (techo-sync-test-behind :revision)
                             (techo-sync-test-behind :tried) (techo-sync-test-bytes "n.org"))
                       (list 1 3 3 bytes)))))))

(ert-deftest techo-sync-test-a-value-org-cannot-hold-is-read-once-per-revision ()
  "A server version n.org cannot hold, shown by a read, is not read again.
The page's own read keeps its revision (`:tried'): the polls after it
read nothing for n.org."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((two-lines (techo-sync-test-answer 200 (techo-sync-test-node
                                                  techo-sync-test-id 2
                                                  '((title . "two\nlines")))))
          (reads 0))
      (techo-sync-test-holds-only-itself "cannot be written into n\\.org" :read two-lines)
      (should (equal (techo-sync-test-behind :tried) 2))
      (dotimes (_ 3)
        (techo-sync-poll)
        (when (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))
          (cl-incf reads)
          (techo-sync-test-reply two-lines))
        (techo-sync-test-reply (techo-sync-test-empty-page 2)))
      (should (= reads 0)))))

(ert-deftest techo-sync-test-an-error-judging-a-note-holds-only-that-note ()
  "An error while a poll judges a Note behind leaves only that Note behind.
Its words name the error; the other Note behind is read and the page
asked, and the feed is not stopped.  The error is stubbed."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((n (techo-sync-test-edited "n.org")) (o (techo-sync-test-edited "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (techo-sync-test-kill n)
        (techo-sync-test-kill o)))
    (let ((real (symbol-function 'techo-note-buffers)))
      (cl-letf (((symbol-function 'techo-note-buffers)
                 (lambda (file)
                   (if (string-suffix-p "/n.org" file) (error "Something unexpected")
                     (funcall real file)))))
        (techo-sync-poll)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
    (should (techo-sync-test-said "\\`it could not be judged: Something unexpected"
                                  (techo-sync-test-behind :why)))
    (should (equal (list (techo-sync-feed-stop) (techo-sync-test-behind nil techo-sync-test-other-id))
                   '(nil nil)))))

(ert-deftest techo-sync-test-an-unreadable-file-holds-only-its-note ()
  "A Note whose file cannot be read is held back alone, at its item and at a poll.
A real file mode."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (set-file-modes "n.org" #o000)
    (unwind-protect
        (progn
          (techo-sync-test-holds-only-itself "\\`n\\.org cannot be read")
          (techo-sync-poll)
          (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
          (should (techo-sync-test-said "\\`n\\.org cannot be read" (techo-sync-test-behind :why)))
          (should-not (techo-sync-feed-stop)))
      (set-file-modes "n.org" #o644))))

(ert-deftest techo-sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed ()
  "No answer, a 401, a 429 or a 5xx to a node read ends the feed's turn.
The Note does not fall behind, the page's cursor is not kept, nothing
more is asked, and one line says so; the next poll asks the page
again.  After a 401 the key is gone, and the line says to log in.  A
catch-up read's leaves the Note behind as it was, and the page is
asked; a catch-up read's 401 pauses the feed as a page read's does."
  (dolist (answer (list '(:error timeout)
                        (techo-sync-test-answer 401 '((code . "unauthorized")))
                        (techo-sync-test-answer 429 '((code . "rate_limited")))
                        (techo-sync-test-answer 500 '((code . "internal")))
                        (techo-sync-test-answer 503 '((code . "unavailable")))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-both-changed))
      (techo-sync-test-reply answer)
      (should (equal (list (plist-get answer :status) techo-sync-test-wire
                           (techo-sync-field :cursor) (techo-sync-test-behind)
                           (techo-sync-test-behind nil techo-sync-test-other-id)
                           (techo-sync-feed-stop) (techo-sync-busy-p))
                     (list (plist-get answer :status) nil "c0" nil nil nil nil)))
      (should (= 1 (techo-sync-test-told
                    "\\`the read of n\\.org got no answer the feed can take")))
      (if (eql (plist-get answer :status) 401)
          (should (and (null techo-sync--key)
                       (techo-sync-test-logged "(401 unauthorized): log in again")))
        (techo-sync-poll)
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0")))))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (let ((behind (techo-sync-test-behind)))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable"))))
      (should (equal (list (techo-sync-test-urls) (techo-sync-test-behind)
                           (techo-sync-field :cursor))
                     (list (list (techo-sync-test-page-url "c2")) behind "c2")))
      (should (= 1 (techo-sync-test-told
                    "\\`the catch-up read of n\\.org got no answer the feed can take")))
      (techo-sync-test-reply (techo-sync-test-empty-page 2))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
      (should (equal (list techo-sync-test-wire (techo-sync-test-behind)) (list nil behind)))
      (should (techo-sync-test-logged "\\`the read of n\\.org got no answer the feed can \
take (401 unauthorized): log in again")))))

(ert-deftest techo-sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page ()
  "A catch-up read answered 500 at every poll does not keep the page unasked.
That Note stays behind as it was, the other Note behind is not read
in that poll, and the page brings that other Note its change."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((n (techo-sync-test-edited "n.org")) (o (techo-sync-test-edited "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (techo-sync-test-kill n)
        (techo-sync-test-kill o)))
    (let ((behind (techo-sync-test-behind)))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
      (techo-sync-test-reply (techo-sync-test-items
                              (techo-sync-test-item 3 techo-sync-test-other-id 3)))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
      (techo-sync-test-reply (techo-sync-test-answer
                              200 (techo-sync-test-node techo-sync-test-other-id 3
                                                        '((body . "* bread\n")))))
      (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
      (should (equal (list (techo-sync-test-behind nil techo-sync-test-other-id)
                           (techo-sync-test-behind) (techo-sync-field :cursor)
                           techo-sync-test-wire)
                     (list nil behind "c3" nil)))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c3")))))))

(ert-deftest techo-sync-test-a-poll-during-a-catch-up-read-reads-the-note-once ()
  "A poll while a Note's catch-up read is out does not read it again.
The read shows it archived, a cause only a read sees: the Note the new
poll judged ready is passed over, and the page is asked."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-holds-only-itself
     "\\`the Note was archive on the server"
     :page (techo-sync-test-both-changed 2 "archive" '((state . "archived"))))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer
                            200 (techo-sync-test-node techo-sync-test-id 2
                                                      '((state . "archived")))))
    (should (equal (list (techo-sync-test-behind :tried) (techo-sync-test-urls))
                   (list 2 (list (techo-sync-test-page-url "c2")))))))

(ert-deftest techo-sync-test-a-gone-note-back-is-taken-as-no-longer-gone ()
  "A gone Note shown alive by an item it holds, or by a link item, is not read.
It comes back, and the item is taken as for a Note not gone: held, or
passed over."
  (dolist (item (list (techo-sync-test-item 1 techo-sync-test-id 1)
                      (techo-sync-test-item 1 techo-sync-test-id 2 "link")))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-store-put-record techo-sync--store techo-sync-test-id
                              (plist-put (techo-sync-test-record) :gone "deleted"))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-items item))
      (should (equal (list (alist-get 'op item) (plist-get (techo-sync-test-record) :gone)
                           techo-sync-test-wire (techo-sync-field :cursor))
                     (list (alist-get 'op item) nil nil "c1"))))))

(ert-deftest techo-sync-test-a-note-falls-behind-at-its-nodes-revision ()
  "A Note held by its own record falls behind at its item's node's revision.
The node is as it is now, past the item's own revision."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-stand-in-stop)
    (techo-sync-poll)
    (let ((item (techo-sync-test-item 1 techo-sync-test-id 3)))
      (setf (alist-get 'revision item) 2)
      (techo-sync-test-reply (techo-sync-test-items item)))
    (should (equal (techo-sync-test-behind) '(:revision 3 :why "the Note is stopped")))))

(ert-deftest techo-sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read ()
  "A Note behind, stopped or in two files, is told so as the poll judges it.
It is neither read nor written.  Another Note's request is out at the
poll, so the words are the judge's, before any turn on the wire."
  (dolist (hold '(stopped copied))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (let ((buffer (techo-sync-test-edited "n.org")))
        (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
          (techo-sync-test-kill buffer)))
      (let ((bytes (techo-sync-test-bytes "n.org")))
        (if (eq hold 'stopped)
            (techo-sync-test-stand-in-stop)
          (copy-file "n.org" "m.org")
          (techo-sync-saved "m.org"))
        (techo-sync-test-other-put-out)
        (techo-sync-poll)
        (should (equal (list hold (techo-sync-test-behind :why))
                       (list hold (if (eq hold 'stopped) "the Note is stopped"
                                    "the Note's ID is in two files"))))
        (techo-sync-test-reply (techo-sync-test-other-put-answer))
        (should (equal (list hold (techo-sync-test-urls) (techo-sync-test-bytes "n.org"))
                       (list hold (list (techo-sync-test-page-url "c2")) bytes)))))))

(ert-deftest techo-sync-test-a-note-whose-copy-is-gone-catches-up-at-the-poll ()
  "A Note behind while its ID was in two files catches up once the copy is gone.
The poll settles the conflict as it judges the Note, and reads it."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (copy-file "n.org" "m.org")
    (techo-sync-saved "m.org")
    (techo-sync-test-holds-only-itself "\\`the Note's ID is in two files\\'")
    (delete-file "m.org")
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (list (plist-get (techo-sync-test-record) :conflict) (techo-sync-test-behind)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                   '(nil nil 2)))))

(ert-deftest techo-sync-test-a-note-copied-after-it-was-judged-is-not-read ()
  "A Note judged ready that is in two files by its turn falls behind, unread.
Another Note's request is out when the poll judges it; a copy of its
file is saved meanwhile.  A copy saved and removed again by then
holds nothing: its conflict is settled, and the Note read."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (techo-sync-test-other-put-out)
    (techo-sync-poll)
    (copy-file "n.org" "m.org")
    (techo-sync-saved "m.org")
    (delete-file "m.org")
    (techo-sync-test-reply (techo-sync-test-other-put-answer))
    (should (equal (list (techo-sync-test-urls) (plist-get (techo-sync-test-record) :conflict))
                   (list (list (techo-sync-test-node-url)) nil))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-other-put-out)
      (techo-sync-poll)
      (copy-file "n.org" "m.org")
      (techo-sync-saved "m.org")
      (techo-sync-test-reply (techo-sync-test-other-put-answer))
      (should (equal (list (techo-sync-test-urls) (techo-sync-test-behind :why)
                           (techo-sync-test-bytes "n.org"))
                     (list (list (techo-sync-test-page-url "c2"))
                           "the Note's ID is in two files" bytes))))))

(ert-deftest techo-sync-test-a-note-stopped-or-copied-during-its-read-is-not-written ()
  "A Note in two files, or stopped, while its node is read falls behind, unwritten.
A catch-up read, then the page; a page's read, then the next item."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (copy-file "n.org" "m.org")
      (techo-sync-saved "m.org")
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (equal (list (techo-sync-test-behind :why) (techo-sync-test-bytes "n.org")
                           (techo-sync-test-urls))
                     (list "the Note's ID is in two files" bytes
                           (list (techo-sync-test-page-url "c2")))))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (techo-sync-test-holds-only-itself
       "\\`the Note is stopped\\'"
       :read (lambda (_request)
               (techo-sync-test-stand-in-stop)
               (techo-sync-test-read-answer)))
      (should (equal (techo-sync-test-bytes "n.org") bytes)))))

(ert-deftest techo-sync-test-a-note-forgotten-while-its-read-is-out-is-passed-over ()
  "A Note forgotten while the feed reads its node is passed over; the feed goes on.
A catch-up read, then the page; a page's read, then the next item."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "unsaved edits")
        (techo-sync-test-kill buffer)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-forget "n.org")
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (list (techo-sync-feed-stop) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-page-url "c2"))))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-both-changed))
    (techo-sync-forget "n.org")
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (list (techo-sync-feed-stop) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-other-url)))))
    (techo-sync-test-reply (techo-sync-test-other-read))
    (should (equal (techo-sync-field :cursor) "c2"))))

;;;; Login, enrolment and the session

(defun techo-sync-test-login-script (key-id key)
  "Return the answers to a login of KEY-ID and KEY, the account, the feed's end."
  (list (lambda (_) (techo-sync-test-answer 201 `((id . ,key-id) (key . ,key))))
        (lambda (_) (techo-sync-test-answer
                     200 '((id . "0193a5c0-7b1e-7000-8000-0123456789ab"))))
        (lambda (_) (techo-sync-test-answer 200 '((cursor . "c9") (seq . 9))))))

(defconst techo-sync-test-key
  "techo_0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  "A key in a login's answer.")

(ert-deftest techo-sync-test-logs-in-and-keeps-the-key-out-of-logs ()
  "Login, account, the feed's end; the key goes to auth-source only.
It is stored under its ID, from the command, and nowhere else."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (techo-store-set-field techo-sync--store :cursor nil)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t)
          (techo-sync-test-script (techo-sync-test-login-script
                                   "0193a5c0-8000-7000-8000-000000000001"
                                   techo-sync-test-key))
          (searches 0))
      (cl-letf (((symbol-function 'auth-source-forget-all-cached)
                 (lambda () (ert-fail "every cached secret forgotten"))))
        (advice-add 'auth-source-search :before (lambda (&rest _) (cl-incf searches))
                    '((name . techo-sync-test)))
        (unwind-protect
            (progn
              (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
              (let ((done searches))
                (accept-process-output nil 0.1)
                (should (= searches done))))
          (advice-remove 'auth-source-search 'techo-sync-test)))
      (should (equal (mapcar (lambda (r) (url-filename (url-generic-parse-url
                                                        (plist-get r :url))))
                             techo-sync-test-sent)
                     '("/v1/login" "/v1/account" "/v1/changes/latest")))
      (should-not (techo-sync-test-header (car techo-sync-test-sent) "Authorization"))
      (should (equal (techo-sync-test-header (nth 1 techo-sync-test-sent) "Authorization")
                     (concat "Bearer " techo-sync-test-key)))
      (should (equal (techo-sync--key-read "techo.test" "80")
                     (cons "0193a5c0-8000-7000-8000-000000000001" techo-sync-test-key)))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)) '("c9" 9)))
      (should-not (string-search techo-sync-test-key
                                 (format "%S %S %S" techo-sync-log techo-sync-requests
                                         (with-current-buffer (messages-buffer)
                                           (buffer-string))))))))

(ert-deftest techo-sync-test-a-later-session-uses-the-stored-key ()
  "With a key in auth-source, a login asks only whose it is: no new key.
The store names the key, as the login that made it left it.  The key
is held for the address it signed in to, so it stays held."
  (techo-sync-test-session
    (setq techo-sync--key nil techo-sync--key-server nil)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-store-set-field techo-sync--store :key-id "0193a5c0-8000-7000-8000-000000000001")
      (techo-sync--key-save "techo.test" "80" "0193a5c0-8000-7000-8000-000000000001"
                            techo-sync-test-key)
      (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
        (should (eq (techo-sync-login) 'signed-in)))
      (should (equal (mapcar (lambda (r) (url-filename (url-generic-parse-url
                                                        (plist-get r :url))))
                             techo-sync-test-sent)
                     '("/v1/account")))
      (should (equal techo-sync--key techo-sync-test-key)))))

(ert-deftest techo-sync-test-a-refused-stored-key-logs-in-again ()
  "A stored key the server refuses: a login makes a new one."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-store-set-field techo-sync--store :key-id "0193a5c0-8000-7000-8000-000000000001")
      (techo-sync--key-save "techo.test" "80" "0193a5c0-8000-7000-8000-000000000001"
                            "techo_old")
      (let ((techo-sync-test-script
             (append
              (list (lambda (_) (techo-sync-test-answer 401 '((code . "unauthorized")))))
              (seq-take (techo-sync-test-login-script
                         "0193a5c0-8000-7000-8000-000000000002" techo-sync-test-key)
                        2)
              (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
      ;; Decision I12: the refused key is revoked with the new one.
      (should (equal (techo-sync-test-paths)
                     '("/v1/account" "/v1/login" "/v1/account"
                       "/v1/keys/0193a5c0-8000-7000-8000-000000000001/revoke")))
      (should (equal (techo-sync-test-header (nth 3 techo-sync-test-sent) "Authorization")
                     (concat "Bearer " techo-sync-test-key)))
      (should-not (techo-sync-field :revoke))
      (should (equal techo-sync--key techo-sync-test-key)))))

(ert-deftest techo-sync-test-a-wrong-password-is-told ()
  "A 401 invalid_credentials ends the login as `credentials', and stores no key."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 401 '((code . "invalid_credentials")))))))
      (should (eq (techo-sync-login "ada@example.com" "wrong") 'credentials))
      (should-not (file-exists-p "authinfo"))
      (should-not techo-sync--key))))

(defconst techo-sync-test-other-account "0193a5c0-7b1e-7000-8000-00000000000b"
  "Another account than the login script's.")

(defun techo-sync-test-paths ()
  "Return the path of every request sent, oldest first."
  (mapcar (lambda (r) (url-filename (url-generic-parse-url (plist-get r :url))))
          techo-sync-test-sent))

(ert-deftest techo-sync-test-plain-http-is-refused-off-loopback ()
  "Decision I9: plain http: only to this machine, unless the person opts in.
A login to such an address sends nothing, the password least of all."
  (should-not (techo-sync-server-problem "https://techo.example.com" nil))
  (dolist (local '("http://127.0.0.1:8080" "http://localhost:8080" "http://[::1]:8080"
                   "http://127.8.9.10"))
    (should-not (techo-sync-server-problem local nil)))
  (dolist (far '("http://techo.example.com" "http://127.0.0.1.example.com"
                 "http://localhost.example.com" "http://1270.0.0.1" "ftp://localhost"))
    (should (stringp (techo-sync-server-problem far nil))))
  (should-not (techo-sync-server-problem "http://techo.example.com" t))
  (should (stringp (techo-sync-server-problem "ftp://techo.example.com" t)))
  (should (stringp (techo-sync-server-problem nil t)))
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let ((techo-sync-allow-plain-http nil)
          (auth-sources (list (expand-file-name "authinfo"))))
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'plain-http))
      (should-not techo-sync-test-sent)
      (should-not techo-sync--key)
      (should (techo-sync-test-logged "plain http")))))

(ert-deftest techo-sync-test-a-login-for-another-account-is-refused ()
  "The store is one account's: a login that answers for another is refused.
Its fresh key is revoked with itself and stored nowhere; the cursor and
the records stay as they were, and nothing of them is sent."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (techo-store-set-field techo-sync--store :account techo-sync-test-other-account)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t)
          (techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer
                              201 `((id . "0193a5c0-8000-7000-8000-000000000001")
                                    (key . ,techo-sync-test-key))))
                 (lambda (_) (techo-sync-test-answer
                              200 '((id . "0193a5c0-7b1e-7000-8000-0123456789ab"))))
                 (lambda (_) (techo-sync-test-answer 200 '((revoked . 1)))))))
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'other-account))
      (should (equal (techo-sync-test-paths)
                     '("/v1/login" "/v1/account"
                       "/v1/keys/0193a5c0-8000-7000-8000-000000000001/revoke")))
      (let ((revoke (nth 2 techo-sync-test-sent)))
        (should (equal (list (plist-get revoke :method) (plist-get revoke :body)
                             (techo-sync-test-header revoke "Authorization"))
                       (list "POST" nil (concat "Bearer " techo-sync-test-key)))))
      (should-not (file-exists-p "authinfo"))
      (should-not techo-sync--key)
      (should (equal (list (techo-sync-field :account) (techo-sync-field :cursor))
                     (list techo-sync-test-other-account "c0")))
      (should (techo-sync-test-logged "another account")))))

(ert-deftest techo-sync-test-a-stored-key-of-another-account-is-not-used ()
  "A stored key that answers for another account than the store's signs nobody in."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (techo-store-set-field techo-sync--store :account techo-sync-test-other-account)
    (techo-store-set-field techo-sync--store :key-id "0193a5c0-8000-7000-8000-000000000001")
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-sync--key-save "techo.test" "80" "0193a5c0-8000-7000-8000-000000000001"
                            techo-sync-test-key)
      (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'other-account)))
      (should (equal (techo-sync-test-paths) '("/v1/account")))
      (should-not techo-sync--key)
      (should (equal (techo-sync-field :account) techo-sync-test-other-account)))))

(ert-deftest techo-sync-test-a-key-that-cannot-be-kept-is-revoked-or-named ()
  "Decision I5: a fresh key that is not kept is revoked with itself.
When auth-source cannot store it, and when the server does not say whose
it is.  If the revoke does not answer, the person is told the key's
name and ID, to revoke it by hand."
  (dolist (case '((not-stored 200) (not-stored 503) (account 200)))
    (techo-sync-test-session
      (setq techo-sync--key nil)
      (let* ((key-id "0193a5c0-8000-7000-8000-000000000001")
             (auth-sources (and (eq (car case) 'account)
                                (list (expand-file-name "authinfo"))))
             (auth-source-save-behavior t)
             (techo-sync-test-script
              (list (lambda (_) (techo-sync-test-answer
                                 201 `((id . ,key-id) (key . ,techo-sync-test-key))))
                    (lambda (_) (if (eq (car case) 'account)
                                    (techo-sync-test-answer 503 '((code . "unavailable")))
                                  (techo-sync-test-answer
                                   200 '((id . "0193a5c0-7b1e-7000-8000-0123456789ab")))))
                    (lambda (_) (techo-sync-test-answer (nth 1 case) '((revoked . 1)))))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") (car case)))
        (should (equal (techo-sync-test-paths)
                       (list "/v1/login" "/v1/account"
                             (format "/v1/keys/%s/revoke" key-id))))
        (should (equal (techo-sync-test-header (nth 2 techo-sync-test-sent) "Authorization")
                       (concat "Bearer " techo-sync-test-key)))
        (should-not techo-sync--key)
        (should-not (file-exists-p "authinfo"))
        (should (eq (not (techo-sync-test-logged (concat "Emacs on .*" key-id ".*still works")))
                    (eql (nth 1 case) 200)))
        ;; Left for revoking before it was to be stored: still so when the
        ;; revoke failed, no more once it answered.
        (should (equal (list case (techo-sync-field :revoke))
                       (list case (and (eq (car case) 'not-stored) (eql (nth 1 case) 503)
                                       (list key-id)))))
        (should-not (string-search techo-sync-test-key (format "%S" techo-sync-log)))))))

;;;; The data directory and the login's wait (M1b3)

(ert-deftest techo-sync-test-login-waits-are-read-strictly ()
  "Only waits still running, and no further off than the guide's 900 s.
Text of any other form holds none, and nothing in it is evaluated."
  (should (equal (techo-sync-login-waits "((\"a:443\" . 1100) (\"b:80\" . 1900))" 1000)
                 '(("a:443" . 1100) ("b:80" . 1900))))
  ;; Passed, at the second itself, and further off than any answer gave.
  (should (equal (techo-sync-login-waits
                  "((\"a:443\" . 999) (\"b:80\" . 1000) (\"c:80\" . 1901) (\"d:80\" . 1001))"
                  1000)
                 '(("d:80" . 1001))))
  (dolist (text '("" "(" "nil" "7" "\"a\"" "((\"a:443\" . 1100.5))" "((a . 1100))"
                  "((\"a:443\" . 1100) . 3)" "((\"a:443\" . 1100) 5)"
                  "#s(hash-table data (a 1))" "((\"a:443\" . #.(+ 1100 0)))"))
    (should-not (condition-case nil (techo-sync-login-waits text 1000)
                  (error 'signalled)))))

(ert-deftest techo-sync-test-retry-after-is-a-whole-number-of-seconds ()
  "A whole number above zero; more than the guide's most is the most.
However many digits it has (slice M2c2's review)."
  (should (eql (techo-sync-retry-after "1") 1))
  (should (eql (techo-sync-retry-after "900") 900))
  (should (eql (techo-sync-retry-after "901") 900))
  (should (eql (techo-sync-retry-after "86400") 900))
  (should (eql (techo-sync-retry-after "1234567890") 900))
  (should (eql (techo-sync-retry-after "99999999999999999999") 900))
  (dolist (value '(nil "" "0" "-5" "1.5" "5 " "soon" "Wed, 09 Dec 2026 10:00:00 GMT"
                       "0000000000"))
    (should-not (techo-sync-retry-after value))))

(ert-deftest techo-sync-test-a-synced-or-remote-data-directory-is-refused ()
  "Remote by its name; synced by a tool's marker in it or above it."
  (let* ((top (file-name-as-directory (make-temp-file "techo-data" t)))
         (data (expand-file-name "a/b/techo" top)))
    (unwind-protect
        (progn
          (make-directory data t)
          (should-not (techo-sync-data-dir-refusal data))
          ;; A directory not made yet is judged by where it would be.
          (should-not (techo-sync-data-dir-refusal (expand-file-name "new" data)))
          (should (eq (condition-case nil
                          (techo-sync-data-dir-refusal "/ssh:host.invalid:/techo")
                        (error 'signalled))
                      'remote))
          (dolist (marker '(".stfolder" ".dropbox"))
            (dolist (at (list data (expand-file-name "a" top)))
              (let ((file (expand-file-name marker at)))
                (write-region "" nil file nil 'silent)
                (should (eq (techo-sync-data-dir-refusal data) 'synced))
                (delete-file file)
                (should-not (techo-sync-data-dir-refusal data))))))
      (delete-directory top t))))

(defun techo-sync-test-429 (retry-after)
  "Return a script of one login refused with 429 and RETRY-AFTER, or no header."
  (list (lambda (_)
          (apply #'techo-sync-test-answer 429 '((code . "rate_limited")) nil
                 (and retry-after (list (cons "retry-after" retry-after)))))))

(ert-deftest techo-sync-test-a-429s-wait-is-kept-across-a-restart ()
  "Rule `login-wait': after a 429, no login until Retry-After has passed.
The wait is in the data directory's file, for this server's address, so
a new session keeps it; the person is told how long.  The file and its
directory are the user's alone."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let* ((techo-data-directory (expand-file-name "data/techo"))
           (file (expand-file-name "login-wait" techo-data-directory))
           (auth-sources (list (expand-file-name "authinfo")))
           (techo-sync-test-script (techo-sync-test-429 "600"))
           (before (truncate (float-time))))
      (should (eq (techo-sync-login "ada@example.com" "wrong") 'rate-limited))
      (should (equal (techo-sync-test-paths) '("/v1/login")))
      (should (techo-sync-test-logged "wait \\(600\\|599\\) seconds"))
      (let ((kept (with-temp-buffer (insert-file-contents file)
                                    (car (read-from-string (buffer-string))))))
        (should (equal (mapcar #'car kept) '("techo.test:80")))
        (should (<= (+ before 600) (cdar kept) (+ (truncate (float-time)) 600))))
      (should (eql (file-modes file) #o600))
      (should (eql (file-modes techo-data-directory) #o700))
      (should (equal (directory-files techo-data-directory nil "\\`[^.]")
                     '("login-wait")))
      ;; The same session, then a new one: nothing is sent.
      (dotimes (_ 2)
        (setq techo-sync-log nil)
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'waiting))
        (should (equal (techo-sync-test-paths) '("/v1/login")))
        (should (techo-sync-test-logged "wait [0-9]+ seconds"))
        (techo-sync-reset))
      ;; Another server's address has no wait.
      (let ((techo-sync-server "http://other.test")
            (techo-sync-test-script (techo-sync-test-429 nil)))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'rate-limited))
        (should (equal (techo-sync-test-paths) '("/v1/login" "/v1/login")))))))

(ert-deftest techo-sync-test-a-wait-that-has-passed-lets-the-login-go ()
  "A wait in the file that has passed, or that no answer gave, stops nothing."
  (dolist (until (list (- (truncate (float-time)) 1)
                       (+ (truncate (float-time)) 5000)))
    (techo-sync-test-session
      (setq techo-sync--key nil)
      (techo-store-set-field techo-sync--store :cursor nil)
      (let* ((techo-data-directory (expand-file-name "data"))
             (auth-sources (list (expand-file-name "authinfo")))
             (auth-source-save-behavior t)
             (techo-sync-test-script (techo-sync-test-login-script
                                      "0193a5c0-8000-7000-8000-000000000001"
                                      techo-sync-test-key)))
        (make-directory techo-data-directory)
        (write-region (format "((\"techo.test:80\" . %d))\n" until) nil
                      (expand-file-name "login-wait" techo-data-directory)
                      nil 'silent)
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))))))

(ert-deftest techo-sync-test-a-wait-with-no-file-holds-for-the-session ()
  "No data directory, a refused one, or one that cannot be written.
The wait still holds until the session ends, and but for no directory
the person is told it is not kept.  A 429 with no wait keeps none."
  (dolist (case '(none synced unwritable))
    (techo-sync-test-session
      (setq techo-sync--key nil)
      (let* ((techo-data-directory
              (pcase case
                ('none nil)
                ('synced (make-directory "synced")
                         (write-region "" nil "synced/.stfolder" nil 'silent)
                         (expand-file-name "synced/techo"))
                ('unwritable (write-region "" nil "plain-file" nil 'silent)
                             (expand-file-name "plain-file/techo"))))
             (auth-sources (list (expand-file-name "authinfo")))
             (techo-sync-test-script (techo-sync-test-429 "30")))
        (should (eq (condition-case nil (techo-sync-login "ada@example.com" "wrong")
                      (error 'signalled))
                    'rate-limited))
        (should (eq (not (techo-sync-test-logged "kept for this session only"))
                    (eq case 'none)))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'waiting))
        (should (equal (techo-sync-test-paths) '("/v1/login")))
        (should-not (file-exists-p "synced/techo"))
        ;; A new session has no file to read: the login goes.  A refused
        ;; directory opens no store: the login is refused, sending nothing.
        (techo-sync-reset)
        (if (eq case 'synced)
            (progn
              (should (eq (techo-sync-login "ada@example.com" "pass word") 'data-dir))
              (should (equal (techo-sync-test-paths) '("/v1/login")))
              (should (techo-sync-test-logged "`techo-data-directory' is under a synced"))
              (should-not (file-exists-p "synced/techo")))
          (let ((techo-sync-test-script (techo-sync-test-429 nil)))
            (should (eq (techo-sync-login "ada@example.com" "pass word") 'rate-limited))
            (should (equal (techo-sync-test-paths) '("/v1/login" "/v1/login")))
            (should (techo-sync-test-logged "Too many login tries: wait, then"))
            ;; No Retry-After, no wait.
            (setq techo-sync-test-script (techo-sync-test-429 "soon"))
            (should (eq (techo-sync-login "ada@example.com" "pass word") 'rate-limited))
            (should (equal (length techo-sync-test-sent) 3))))))))

(ert-deftest techo-sync-test-the-longest-wait-wins-and-other-servers-stay ()
  "A new wait is joined to the file's: other addresses' waits are kept."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let* ((techo-data-directory (expand-file-name "data"))
           (file (expand-file-name "login-wait" techo-data-directory))
           (auth-sources (list (expand-file-name "authinfo")))
           (other (+ (truncate (float-time)) 700))
           (techo-sync-test-script (techo-sync-test-429 "40")))
      (make-directory techo-data-directory)
      (write-region (format "((\"other.test:443\" . %d) (\"gone.test:443\" . 5))\n" other)
                    nil file nil 'silent)
      (should (eq (techo-sync-login "ada@example.com" "wrong") 'rate-limited))
      (let ((kept (with-temp-buffer (insert-file-contents file)
                                    (car (read-from-string (buffer-string))))))
        (should (equal (sort (mapcar #'car kept) #'string<)
                       '("other.test:443" "techo.test:80")))
        (should (eql (cdr (assoc "other.test:443" kept)) other)))
      ;; The file's longer wait wins over this session's shorter one.
      (setq techo-sync--login-waits
            (list (cons "other.test:443" (+ (truncate (float-time)) 10))))
      (should (> (techo-sync--login-wait '("other.test" . "443")) 600)))))

;;;; The key's life (M1b2)

(defconst techo-sync-test-k1 "0193a5c0-8000-7000-8000-000000000001" "A key's ID.")
(defconst techo-sync-test-k2 "0193a5c0-8000-7000-8000-000000000002" "Another key's ID.")

(defun techo-sync-test-keyed (&optional secret)
  "Make the session's key the stored key K1, with SECRET in a netrc file."
  (techo-store-set-field techo-sync--store :key-id techo-sync-test-k1)
  (techo-store-set-field techo-sync--store :account
                         "0193a5c0-7b1e-7000-8000-0123456789ab")
  (when secret
    (setq techo-sync--key secret)
    (techo-sync--key-save "techo.test" "80" techo-sync-test-k1 secret)))

(defun techo-sync-test-authorization (n)
  "Return the Authorization header of the Nth request sent."
  (techo-sync-test-header (nth n techo-sync-test-sent) "Authorization"))

(ert-deftest techo-sync-test-a-401-ends-the-key-for-good ()
  "Decision I12: a key the server refused is forgotten and never sent again.
It is dropped from the store and left for the next key to revoke; the
work is kept and nothing is sent.  The next login does not try it,
though auth-source still holds it: it makes a new key, revokes the old
one with it, and the Note the 401 stalled goes on."
  (dolist (revoke '(200 404 503))
    (techo-sync-test-session
      (let ((auth-sources (list (expand-file-name "authinfo")))
            (auth-source-save-behavior t))
        (techo-sync-test-keyed "techo_old")
        (techo-sync-test-save (techo-sync-test-text))
        (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
        (should-not techo-sync--key)
        (should-not (techo-sync-field :key-id))
        (should (equal (techo-sync-field :revoke) (list techo-sync-test-k1)))
        (should (techo-sync-test-logged "refused the key: log in again"))
        ;; Another Note, not stalled by the 401, sends nothing either.
        (techo-sync-test-save (string-replace techo-sync-test-id
                                              "019ae000-0000-7000-8000-0000000000ff"
                                              (techo-sync-test-text))
                              "m.org")
        (should (equal (length techo-sync-test-sent) 1))
        (should (techo-sync-test-record))
        (setq techo-sync-test-sent nil)
        (let ((techo-sync-test-script
               (append (seq-take (techo-sync-test-login-script techo-sync-test-k2
                                                               techo-sync-test-key)
                                 2)
                       (list (lambda (_) (techo-sync-test-answer revoke))))))
          (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
        (should (equal (seq-take (techo-sync-test-paths) 3)
                       (list "/v1/login" "/v1/account"
                             (format "/v1/keys/%s/revoke" techo-sync-test-k1))))
        (should (equal (techo-sync-test-authorization 2)
                       (concat "Bearer " techo-sync-test-key)))
        (should-not (string-search "techo_old" (format "%S" techo-sync-test-sent)))
        (should (equal (techo-sync-field :revoke)
                       (and (eql revoke 503) (list techo-sync-test-k1))))
        (should (equal (techo-sync-field :key-id) techo-sync-test-k2))
        ;; The Note the 401 stalled is resumed by the login.
        (should-not (plist-get (techo-sync-test-record) :stopped))
        (should (equal (length techo-sync-test-wire) 1))
        (should (equal (techo-sync-test-header (techo-sync-test-request) "Authorization")
                       (concat "Bearer " techo-sync-test-key)))))))

(ert-deftest techo-sync-test-a-login-resumes-a-sync-a-401-stalled ()
  "A sync of the restore mark that a 401 stalled reads again after a login."
  (techo-sync-test-session
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
      (should (equal (techo-sync-test-sync :stalled) "401"))
      (should-not techo-sync--key)
      (let ((techo-sync-test-script
             (seq-take (techo-sync-test-login-script techo-sync-test-k2
                                                     techo-sync-test-key)
                       2)))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
      (should-not (techo-sync-test-sync :stalled))
      (should (equal (plist-get (techo-sync-test-request) :url) techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-key-a-login-replaces-is-revoked ()
  "A key the store held, replaced by a login's new key, is revoked with it.
The store's own key is never revoked by a login."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-sync-test-keyed)
      (let ((techo-sync-test-script
             (append (seq-take (techo-sync-test-login-script techo-sync-test-k2
                                                             techo-sync-test-key)
                               2)
                     (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
      (should (equal (techo-sync-test-paths)
                     (list "/v1/login" "/v1/account"
                           (format "/v1/keys/%s/revoke" techo-sync-test-k1))))
      (should-not (techo-sync-field :revoke))
      ;; A later session: the stored key signs in; nothing is revoked.
      (setq techo-sync--key nil techo-sync--key-server nil techo-sync-test-sent nil)
      ;; Another secret of the store's own key, left over: dropped, not revoked.
      (techo-store-set-field techo-sync--store :revoke
                             (list (concat techo-sync-test-k2 "/9")))
      (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
        (should (eq (techo-sync-login) 'signed-in)))
      (should (equal (techo-sync-test-paths) '("/v1/account")))
      (should-not (techo-sync-field :revoke)))))

(ert-deftest techo-sync-test-a-login-reads-the-stores-own-key ()
  "Of several keys in auth-source for the server, the store's is the one read."
  (techo-sync-test-session
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      ;; The netrc backend puts a new entry first: the other key is the
      ;; one a read for any login would return.
      (techo-sync-test-keyed "techo_mine")
      (techo-sync--key-save "techo.test" "80" techo-sync-test-k2 "techo_other")
      (setq techo-sync--key nil techo-sync--key-server nil)
      (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
        (should (eq (techo-sync-login) 'signed-in)))
      (should (equal (techo-sync-test-authorization 0) "Bearer techo_mine"))
      (should (equal techo-sync--key "techo_mine")))))

(ert-deftest techo-sync-test-a-login-while-signed-in-sends-nothing ()
  "A login while signed in is refused here: the session's key is kept.
Sent with the session's key, a wrong password's 401 would end that key."
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (should (eq (techo-sync-login "ada@example.com" "wrong") 'already))
    (should-not techo-sync-test-sent)
    (should (equal techo-sync--key "techo_k"))
    (should (equal (techo-sync-field :key-id) techo-sync-test-k1))
    (should (techo-sync-test-logged "Already logged in"))))

(ert-deftest techo-sync-test-a-command-waits-for-the-wire-and-holds-it ()
  "A command's request goes after the request out, and before any other.
A Note's request answered 503 meanwhile is owed, and sent after the
command.  A 401 meanwhile ends the key: the command sends nothing.  A
wire that stays taken: the command sends nothing and says so."
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (should (equal (length techo-sync-test-wire) 1))
    (let ((sent (length techo-sync-test-sent)))
      (run-at-time 0 nil (lambda ()
                           (let ((techo-sync-test-script nil))
                             (techo-sync-test-reply
                              (techo-sync-test-answer 503 '((code . "unavailable")))))))
      (let ((techo-sync-test-script
             (list (lambda (_)
                     (techo-sync-test-answer
                      200 `((items . [,(techo-sync-test-key-item techo-sync-test-k1 "laptop")])
                            (next . :null)))))))
        (should (equal (condition-case nil (length (techo-sync-keys)) (error 'error))
                       1)))
      (should (equal (seq-drop (techo-sync-test-paths) sent)
                     (list "/v1/keys" (concat "/v1/nodes/" techo-sync-test-id))))))
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((sent (length techo-sync-test-sent)))
      (run-at-time 0 nil (lambda ()
                           (techo-sync-test-reply
                            (techo-sync-test-answer 401 '((code . "unauthorized"))))))
      (should-not (techo-sync-revoke-key techo-sync-test-k2))
      (should (equal (length techo-sync-test-sent) sent))
      (should-not techo-sync--key)))
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (let ((sent (length techo-sync-test-sent))
          (techo-http-timeout -9.9))
      (should (eq (techo-sync-rotate-key) 'busy))
      (should (equal (length techo-sync-test-sent) sent))
      (should (equal techo-sync--key "techo_k"))
      (should (techo-sync-test-logged "nothing was sent")))))

(ert-deftest techo-sync-test-logout-revokes-the-key-and-keeps-the-work ()
  "Decision I4: logout revokes the key with itself, forgets it, sends no more.
The store drops the key.  A netrc file cannot delete a line, and the
person is told the key is still there.  If the revoke does not answer,
the key is left for the next login's key."
  (dolist (revoke '(200 503))
    (techo-sync-test-session
      (let ((auth-sources (list (expand-file-name "authinfo")))
            (auth-source-save-behavior t))
        (techo-sync-test-keyed "techo_old")
        (let ((techo-sync-test-script
               (list (lambda (_) (techo-sync-test-answer revoke '((revoked . 1)))))))
          (should (eq (techo-sync-logout) 'signed-out)))
        (should (equal (techo-sync-test-paths)
                       (list (format "/v1/keys/%s/revoke" techo-sync-test-k1))))
        (should (equal (techo-sync-test-authorization 0) "Bearer techo_old"))
        (should-not techo-sync--key)
        (should-not (techo-sync-field :key-id))
        (should (equal (techo-sync-field :revoke)
                       (and (eql revoke 503) (list techo-sync-test-k1))))
        (should (eq (not (techo-sync-test-logged "next login revokes it"))
                    (eql revoke 200)))
        (should (techo-sync-test-logged
                 (concat "still in auth-source (login " techo-sync-test-k1)))
        (should-not (string-search "techo_old" (format "%S" techo-sync-log)))
        (techo-sync-test-save (techo-sync-test-text))
        (should (equal (length techo-sync-test-sent) 1))
        (should (techo-sync-test-record))
        (should (equal (length techo-sync-test-sent) 1))
        ;; Signed out: a second logout sends nothing.
        (should (eq (techo-sync-logout) 'not-signed-in))
        (should (equal (length techo-sync-test-sent) 1))
        ;; The next login never reads the key again, revoked or not, though
        ;; the netrc file still holds it: it asks for the password.
        (setq techo-sync-test-sent nil techo-sync-test-wire nil)
        (let ((techo-sync-test-script
               (append (seq-take (techo-sync-test-login-script techo-sync-test-k2
                                                               techo-sync-test-key)
                                 2)
                       (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
          (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
        (should (equal (car (techo-sync-test-paths)) "/v1/login"))
        (should-not (string-search "techo_old" (format "%S" techo-sync-test-sent))))))
  ;; With no entry left behind, nothing is said of one.
  (techo-sync-test-session
    (let ((auth-sources nil))
      (techo-sync-test-keyed)
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1)))))))
        (should (eq (techo-sync-logout) 'signed-out)))
      (should-not (techo-sync-test-logged "still in auth-source")))))

(defun techo-sync-test-key-item (id name)
  "Return a key's fields, as `GET /v1/keys' lists it, for ID and NAME."
  `((id . ,id) (name . ,name) (created . 1795515226123)
    (last_used . :null) (revoked . :null)))

(ert-deftest techo-sync-test-keys-are-listed-page-by-page ()
  "Every page of the account's keys is read, with the session's key.
Nothing else goes on the wire between the pages: a Note saved meanwhile
is sent after."
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (let ((techo-sync-test-script
           (list (lambda (_)
                   (techo-sync-test-save (techo-sync-test-text))
                   (techo-sync-test-answer
                    200 `((items . [,(techo-sync-test-key-item techo-sync-test-k1 "laptop")])
                          (next . ,techo-sync-test-k1))))
                 (lambda (_)
                   (techo-sync-test-answer
                    200 `((items . [,(techo-sync-test-key-item techo-sync-test-k2 "phone")])
                          (next . :null)))))))
      (should (equal (condition-case nil
                         (mapcar (lambda (key) (alist-get 'name key)) (techo-sync-keys))
                       (error 'error))
                     '("laptop" "phone"))))
    (should (equal (seq-take (techo-sync-test-paths) 2)
                   (list "/v1/keys" (concat "/v1/keys?after=" techo-sync-test-k1))))
    (should (equal (techo-sync-test-authorization 1) "Bearer techo_k"))
    (should (equal (length techo-sync-test-sent) 3))
    (with-current-buffer "*Techo keys*"
      (should (string-match-p (concat techo-sync-test-k1 "  laptop.*works  (this Emacs)\n"
                                      techo-sync-test-k2 "  phone.*works\n")
                              (buffer-string))))
    (kill-buffer "*Techo keys*"))
  ;; No answer: said, and nothing listed.
  (techo-sync-test-session
    (let ((techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 503 '((code . "unavailable")))))))
      (should (eq (techo-sync-keys) 'failed))
      (should (techo-sync-test-logged "could not be read")))))

(ert-deftest techo-sync-test-another-key-is-revoked-by-its-id ()
  "Another key of the account is revoked with the session's key.
This Emacs's own key is not: logout does that."
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (should-not (techo-sync-revoke-key techo-sync-test-k1))
    (should-not (techo-sync-revoke-key "nodes/../x"))
    (should-not techo-sync-test-sent)
    (should (techo-sync-test-logged "techo-sync-logout"))
    (dolist (case '((200 . "was revoked") (404 . "has no key") (503 . "could not")))
      (setq techo-sync-test-sent nil)
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer (car case) '((revoked . 1)))))))
        (should (eq (techo-sync-revoke-key techo-sync-test-k2) (eql (car case) 200))))
      (should (equal (techo-sync-test-paths)
                     (list (format "/v1/keys/%s/revoke" techo-sync-test-k2))))
      (should (equal (techo-sync-test-authorization 0) "Bearer techo_k"))
      (should (techo-sync-test-logged (cdr case))))
    (should techo-sync--key)))

(ert-deftest techo-sync-test-a-rotated-key-is-stored-under-a-new-user ()
  "Decision I7: the new secret is held at once and stored as KEY-ID/2.
A netrc file cannot replace a secret.  A later session reads the new
one, never the old."
  (should (equal (techo-sync--next-user "k") "k/2"))
  (should (equal (techo-sync--next-user "k/2") "k/3"))
  (techo-sync-test-session
    (let ((auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t))
      (techo-sync-test-keyed "techo_old")
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer
                                200 `((id . ,techo-sync-test-k1)
                                      (key . ,techo-sync-test-key)))))))
        (should (eq (techo-sync-rotate-key) 'rotated)))
      (should (equal (techo-sync-test-paths)
                     (list (format "/v1/keys/%s/regenerate" techo-sync-test-k1))))
      (should (equal (techo-sync-test-authorization 0) "Bearer techo_old"))
      (should (equal techo-sync--key techo-sync-test-key))
      (should (equal (techo-sync-field :key-user) (concat techo-sync-test-k1 "/2")))
      (should (equal (techo-sync-field :key-id) techo-sync-test-k1))
      (should-not (techo-sync-field :revoke))
      (should-not (string-search techo-sync-test-key (format "%S" techo-sync-log)))
      ;; A later session.
      (setq techo-sync--key nil techo-sync--key-server nil techo-sync-test-sent nil)
      (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
        (should (eq (techo-sync-login) 'signed-in)))
      (should (equal (techo-sync-test-paths) '("/v1/account")))
      (should (equal (techo-sync-test-authorization 0)
                     (concat "Bearer " techo-sync-test-key)))
      (should (equal (techo-sync-field :key-user) (concat techo-sync-test-k1 "/2")))))
  ;; A new secret auth-source cannot store is held for this session.
  (techo-sync-test-session
    (let ((auth-sources nil))
      (techo-sync-test-keyed)
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer
                                200 `((id . ,techo-sync-test-k1)
                                      (key . ,techo-sync-test-key)))))))
        (should (eq (techo-sync-rotate-key) 'not-stored)))
      (should (equal techo-sync--key techo-sync-test-key))
      (should (equal (techo-sync--key-user) techo-sync-test-k1))
      (should (techo-sync-test-logged "could not store it")))))

(ert-deftest techo-sync-test-a-rotation-with-no-answer-tries-the-old-secret ()
  "The guide: if a regenerate's answer never arrives, try the old secret once.
It works: nothing changed.  A 401: the key is gone, as any refused key
is.  No answer again: the key is kept, and a later 401 ends it.  A
refusal of the regenerate itself tries nothing."
  (dolist (case '((200 . unchanged) (401 . signed-out) (503 . unknown)))
    (techo-sync-test-session
      (techo-sync-test-keyed)
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer 504))
                   (lambda (_) (techo-sync-test-answer
                                (car case) '((id . "0193a5c0-7b1e-7000-8000-0123456789ab")))))))
        (should (eq (techo-sync-rotate-key) (cdr case))))
      (should (equal (techo-sync-test-paths)
                     (list (format "/v1/keys/%s/regenerate" techo-sync-test-k1)
                           "/v1/account")))
      (should (equal (techo-sync-test-authorization 1) "Bearer techo_k"))
      (should (equal techo-sync--key (and (not (eql (car case) 401)) "techo_k")))
      (should (equal (techo-sync-field :revoke)
                     (and (eql (car case) 401) (list techo-sync-test-k1))))
      (should (equal (techo-sync-field :key-id)
                     (and (not (eql (car case) 401)) techo-sync-test-k1)))))
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (let ((techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 403 '((code . "forbidden")))))))
      (should (eq (techo-sync-rotate-key) 'refused)))
    (should (equal (length techo-sync-test-sent) 1))
    (should (equal techo-sync--key "techo_k")))
  ;; A 401 to the regenerate itself ends the key; the old secret is not tried.
  (techo-sync-test-session
    (techo-sync-test-keyed)
    (let ((techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 401 '((code . "unauthorized")))))))
      (should (eq (techo-sync-rotate-key) 'signed-out)))
    (should (equal (length techo-sync-test-sent) 1))
    (should-not techo-sync--key))
  ;; Signed out, or with no key ID in the store: nothing is sent.
  (techo-sync-test-session
    (should (eq (techo-sync-rotate-key) 'not-signed-in))
    (should-not techo-sync-test-sent)))

(ert-deftest techo-sync-test-a-changed-server-address-signs-out ()
  "Decision I6: the key never goes to another address than it signed in to.
Change `techo-sync-server' and the next turn sends nothing, drops the
key from memory and says to log in; the work is kept."
  (techo-sync-test-session
    (setq techo-sync-server "http://other.test")
    (techo-sync-test-save (techo-sync-test-text))
    (should-not techo-sync-test-sent)
    (should-not techo-sync--key)
    (should (techo-sync-test-logged "address changed"))
    (should (eq (plist-get (techo-sync-test-record) :state) 'queued)))
  ;; Whatever asks for a send, the key does not ride along.
  (techo-sync-test-session
    (setq techo-sync-server "http://other.test")
    (techo-sync--send (techo-http-make-request "GET" (techo-sync--url "/v1/account") nil nil)
                      "account" #'ignore)
    (should (equal (plist-get (car techo-sync-test-sent) :url)
                   "http://other.test/v1/account"))
    (should-not (techo-sync-test-header (car techo-sync-test-sent) "Authorization"))))

(ert-deftest techo-sync-test-enrolment-adds-a-drawer-and-a-save-sends ()
  "Enrol puts a drawer with a new v7 ID into the buffer; a save sends it.
Forgetting the last Note removes the hook."
  (techo-sync-test-session
    (with-temp-file "p.org" (insert "# head\n#+title: Plain\nWords.\n"))
    (let ((buffer (find-file-noselect "p.org")) (after-save-hook nil))
      (unwind-protect
          (with-current-buffer buffer
            (techo-sync-enrol)
            (should (string-match "\\`# head\n:PROPERTIES:\n:ID: \\([0-9a-f-]\\{36\\}\\)\n:TECHO_KIND: note\n"
                                  (buffer-string)))
            (let ((id (match-string 1 (buffer-string))))
              (should (techo-note-v7-p id))
              (should (memq #'techo-sync--after-save after-save-hook))
              (save-buffer)
              (should (eq (plist-get (techo-sync-record id) :state) 'creating))
              (should (equal (plist-get (techo-sync-test-request) :url)
                             (concat "http://techo.test/v1/nodes/" id)))
              (techo-sync-forget (buffer-file-name))
              (should-not (memq #'techo-sync--after-save after-save-hook))))
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-refused-enrolment-leaves-the-buffer ()
  "A file the slice cannot sync is refused before anything goes into it."
  (techo-sync-test-session
    (with-temp-file "p.org"
      (insert "#+title: Plain\n* Task\n:LOGBOOK:\n"
              "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n"))
    (let ((buffer (find-file-noselect "p.org")) (after-save-hook nil))
      (unwind-protect
          (with-current-buffer buffer
            (should-error (techo-sync-enrol) :type 'user-error)
            (should-not (buffer-modified-p))
            (should-not (techo-sync-field :enrolled))
            (should-not (memq #'techo-sync--after-save after-save-hook)))
        (kill-buffer buffer)))
    (with-temp-buffer
      (should-error (call-interactively #'techo-sync-forget) :type 'user-error))))

(ert-deftest techo-sync-test-the-save-hook-is-cheap ()
  "The hook looks at no remote buffer and calls no `file-truename'.
The hook lets no signal out, so each call is counted, then checked."
  (techo-sync-test-session
    (techo-store-set-field techo-sync--store :enrolled
                           '("/x/enrolled.org" "/ssh:host:/x/enrolled.org"))
    (let ((calls nil))
      (cl-letf (((symbol-function 'file-truename)
                 (lambda (&rest _) (push 'file-truename calls)
                   (ert-fail "file-truename in the save hook")))
                ((symbol-function 'techo-sync-saved)
                 (lambda (&rest _) (push 'saved calls) (ert-fail "a save taken"))))
        (with-temp-buffer
          (setq buffer-file-name "/ssh:host:/x/enrolled.org"
                buffer-file-truename "/ssh:host:/x/enrolled.org")
          (techo-sync--after-save))
        (with-temp-buffer
          (setq buffer-file-name "/x/other.org" buffer-file-truename "/x/other.org")
          (techo-sync--after-save)))
      (should (equal (list calls techo-sync--pending) '(nil nil))))))

(ert-deftest techo-sync-test-the-store-hands-out-copies ()
  "A record taken from the store and changed leaves the store's own as it was.
A record put again replaces it."
  (let ((store (techo-store-open nil)))
    (unwind-protect
        (progn
          (techo-store-put-record store "a" (list :state 'idle :live 1))
          (plist-put (techo-store-record store "a") :state 'changed)
          (should (equal (techo-store-record store "a") '(:state idle :live 1)))
          (techo-store-put-record store "a" (list :state 'waiting :live 2))
          (should (equal (techo-store-record store "a") '(:state waiting :live 2))))
      (techo-store-close store))))

(ert-deftest techo-sync-test-the-store-keeps-one-sync-record ()
  "The client's one sync record starts with a sync due, and is copied both ways.
It holds no mark, so its first write waits for the sync's own read."
  (let ((store (techo-store-open nil)))
    (unwind-protect
        (progn
          (should (equal (techo-store-sync store)
                         '(:synced nil :left nil :suspect :unshown :sends 0 :round 1
                                   :stalled nil)))
          ;; Each read is a copy, the new store's too.
          (plist-put (techo-store-sync store) :round 9)
          (should (eql (plist-get (techo-store-sync store) :round) 1))
          (let ((sync (techo-store-sync store)))
            (techo-store-put-sync store (plist-put sync :synced "00000000000000a0"))
            (plist-put sync :synced "changed")
            (should (equal (plist-get (techo-store-sync store) :synced) "00000000000000a0"))
            (plist-put (techo-store-sync store) :round 9)
            (should (eql (plist-get (techo-store-sync store) :round) 1))))
      (techo-store-close store))))

(ert-deftest techo-sync-test-the-logs-are-bounded ()
  "Each log keeps `techo-sync-log-size' entries.
Six requests answered, the create first: the five puts after it are kept."
  (techo-sync-test-session
    (let ((techo-sync-log-size 5))
      (techo-sync-test-created)
      (dotimes (i 5)
        (let ((title (format "Title %d" i)))
          (techo-sync-test-save (techo-sync-test-text title))
          (techo-sync-test-reply (techo-sync-test-echoed
                                  200 (techo-sync-test-node techo-sync-test-id (+ i 2)
                                                            `((title . ,title)))))))
      (should (equal (list (length techo-sync-test-sent)
                           (mapcar (lambda (r) (plist-get r :method)) techo-sync-requests))
                     (list 6 (make-list 5 "PUT"))))
      (dotimes (i 12) (techo-sync--log 'step "entry %d" i))
      (should (= (length techo-sync-log) 5))
      (should (equal (nth 2 (car techo-sync-log)) "entry 11")))))

(ert-deftest techo-sync-test-the-log-keeps-its-apostrophes-straight ()
  "The log holds its text as written, whatever the quoting style says.
A UTF-8 locale makes variable `text-quoting-style' `curve':
`format-message' then curled the apostrophe of a word, while a text
built with `format' kept it."
  (techo-sync-test-session
    (let ((text-quoting-style 'curve))
      (should (equal (list (techo-sync--log 'step "%s holds the server's version" "n.org")
                           (nth 2 (car techo-sync-log)))
                     (make-list 2 "n.org holds the server's version"))))))

(ert-deftest techo-sync-test-settings-and-commands-are-declared ()
  "Settings are options of the `techo' group; commands are autoloaded.
The longest client-wide wait is five minutes, unless the person sets it."
  (dolist (option '(techo-sync-server techo-sync-page-limit techo-sync-poll-interval
                                      techo-sync-attempt-budget techo-sync-backoff
                                      techo-sync-backoff-most
                                      techo-http-transport techo-http-timeout))
    (should (custom-variable-p option))
    (should (assq option (get 'techo 'custom-group))))
  (should (eql (eval (car (get 'techo-sync-backoff-most 'standard-value)) t) 300))
  ;; The waits are positive numbers of seconds; the most may be nil.
  (require 'wid-edit)
  (cl-flet ((takes (option value)
              (and (widget-apply (widget-convert (get option 'custom-type)) :match value) t)))
    (should (equal (list (takes 'techo-sync-backoff 0.5) (takes 'techo-sync-backoff 0)
                         (takes 'techo-sync-backoff -1) (takes 'techo-sync-backoff nil)
                         (takes 'techo-sync-backoff-most 60) (takes 'techo-sync-backoff-most 0)
                         (takes 'techo-sync-backoff-most nil))
                   '(t nil nil nil t nil t))))
  (let ((source (with-temp-buffer
                  (insert-file-contents
                   (expand-file-name "../techo-sync.el" techo-sync-test-directory))
                  (buffer-string))))
    (dolist (command '(techo-sync-login techo-sync-enrol techo-sync-poll techo-sync-push
                                        techo-sync-forget techo-sync-resume))
      (should (string-search (format ";;;###autoload\n(defun %s " command) source))
      (should (commandp command)))))

;;;; The scope on disk (M1b3b)

(defconst techo-sync-test-account "0193a5c0-7b1e-7000-8000-0123456789ab"
  "The account the login script's `GET /v1/account' answers with.")

(defmacro techo-sync-test-scoped (&rest body)
  "Run BODY with the fake transport and the data directory `data/', unmade.
No store is open and nobody is signed in.  In a temporary directory,
removed after."
  (declare (indent 0) (debug t))
  `(let* ((default-directory
           (file-name-as-directory (make-temp-file "techo-sync-test" t)))
          (techo-http-transport #'techo-sync-test-transport)
          (techo-note-sync-function #'ignore)
          (techo-sync-server "http://techo.test")
          (techo-sync-allow-plain-http t)
          (techo-data-directory (expand-file-name "data/"))
          (techo-sync-backoff 0)
          (techo-sync-backoff-most nil)
          (techo-http-timeout 1)
          (auth-sources (list (expand-file-name "authinfo")))
          (auth-source-save-behavior t)
          (techo-sync-test-wire nil)
          (techo-sync-test-script nil)
          (techo-sync-test-sent nil))
     (techo-sync-reset)
     (unwind-protect (progn ,@body)
       (techo-sync-reset)
       (delete-directory default-directory t))))

(defun techo-sync-test-scope ()
  "Return the scope directory of `techo-sync-test-account'."
  (expand-file-name (concat "scopes/" techo-sync-test-account "/") techo-data-directory))

(defun techo-sync-test-count (regexp)
  "Return how many log entries match REGEXP."
  (seq-count (lambda (l) (techo-sync-test-said regexp (nth 2 l))) techo-sync-log))

(ert-deftest techo-sync-test-the-account-file-is-read-strictly ()
  "DATA/account holds an account ID and one newline, and nothing else.
Missing, there is no scope; anything else is invalid, a file that
cannot be read too.  Only an account ID ever becomes part of a path."
  (let ((id techo-sync-test-account))
    (should (equal (techo-sync-account-text-id (concat id "\n")) id))
    ;; The newline is the file's, not any last character.
    (should-not (techo-sync-account-text-id (concat id "x")))
    (dolist (text (list nil "" "\n" id (concat id "\n\n") (concat id "\nx")
                        (concat " " id "\n") (concat id "\r\n") "../../x\n"
                        (concat "../" id "\n") (concat id "/..\n")))
      (should (equal (list text (techo-sync-account-text-id text)) (list text nil)))))
  (techo-sync-test-scoped
    (make-directory techo-data-directory)
    (let ((file (expand-file-name "account" techo-data-directory)))
      (should (eq (techo-sync--read-account) 'no-scope))
      (dolist (case `((,(concat techo-sync-test-account "\n") (account ,techo-sync-test-account))
                      ("" account-invalid)
                      (,techo-sync-test-account account-invalid)
                      ("../../x\n" account-invalid)
                      (,(concat techo-sync-test-account "\nextra") account-invalid)
                      (,(concat techo-sync-test-account "\n" (make-string 100 ?x))
                       account-invalid)))
        (write-region (car case) nil file nil 'silent)
        (should (equal (list (car case) (techo-sync--read-account)) case)))
      (delete-file file)
      (make-directory file)
      (should (eq (condition-case nil (techo-sync--read-account) (error 'signalled))
                  'account-invalid)))
    (should (equal (techo-sync--scope-directory techo-sync-test-account)
                   (techo-sync-test-scope)))
    (dolist (bad (list "../../x" "" nil (concat techo-sync-test-account "/..")))
      (should (equal (list bad (condition-case nil (techo-sync--scope-directory bad)
                                 (error 'refused)))
                     (list bad 'refused))))))

(ert-deftest techo-sync-test-the-account-is-bound-once ()
  "DATA/account is written once: a bind for another account is refused.
The file is left as it was, the user's alone, and no temporary file
stays.  A bind for the same account again changes nothing.  A file that
cannot be written is `bind-failed', and nothing signals."
  (techo-sync-test-scoped
    (make-directory techo-data-directory)
    (let ((file (expand-file-name "account" techo-data-directory))
          (bound (concat techo-sync-test-account "\n")))
      (should (eq (techo-sync--bind-account techo-sync-test-account) 'bound))
      (should (equal (techo-sync-test-bytes file) bound))
      (should (eql (file-modes file) #o600))
      (should (eq (techo-sync--bind-account techo-sync-test-account) 'bound))
      (should (eq (techo-sync--bind-account techo-sync-test-other-account) 'other-account))
      (should (equal (techo-sync-test-bytes file) bound))
      (should (equal (directory-files techo-data-directory nil "\\`[^.]") '("account"))))
    (write-region "" nil "plain-file" nil 'silent)
    (let ((techo-data-directory (expand-file-name "plain-file/data/")))
      (should (eq (condition-case nil (techo-sync--bind-account techo-sync-test-account)
                    (error 'signalled))
                  'bind-failed)))))

(ert-deftest techo-sync-test-a-first-login-makes-the-scope ()
  "With no scope yet, a login is a password login: no stored key is read.
Nothing is made before `GET /v1/account' answers.  Then the scope's
directory, the user's alone, with its lock and its store, and
DATA/account naming the account; then the key is stored, and the
session signed in under the lock."
  (techo-sync-test-scoped
    (let* ((seen 'unasked)
           (script (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key))
           (techo-sync-test-script
            (list (car script)
                  (lambda (request)
                    (setq seen (and (file-exists-p techo-data-directory)
                                    (directory-files-recursively techo-data-directory "")))
                    (funcall (nth 1 script) request))
                  (nth 2 script))))
      ;; Another account's key for the server: a first login never reads it.
      (techo-sync--key-save "techo.test" "80" techo-sync-test-k2 "techo_other")
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
      ;; The feed's end, then the sync's own read: a new store's sync is due.
      (should (equal (techo-sync-test-paths) '("/v1/login" "/v1/account" "/v1/changes/latest"
                                               "/v1/changes/latest")))
      (should-not (string-search "techo_other" (format "%S" techo-sync-test-sent)))
      (should (equal seen nil))
      (should (eql (file-modes (techo-sync-test-scope)) #o700))
      (should (equal (seq-filter (lambda (name) (member name '("lock.db" "store.db")))
                                 (directory-files (techo-sync-test-scope)))
                     '("lock.db" "store.db")))
      (should (equal (techo-sync-test-bytes (expand-file-name "account" techo-data-directory))
                     (concat techo-sync-test-account "\n")))
      (should (equal (techo-store-file techo-sync--store)
                     (expand-file-name "store.db" (techo-sync-test-scope))))
      (should (techo-store-lock-held-p techo-sync--lock))
      (should (equal (list (techo-sync-field :account) (techo-sync-field :key-id) techo-sync--key)
                     (list techo-sync-test-account techo-sync-test-k1 techo-sync-test-key)))
      (should (equal (techo-sync--key-read "techo.test" "80" techo-sync-test-k1)
                     (cons techo-sync-test-k1 techo-sync-test-key))))))

(ert-deftest techo-sync-test-a-failed-first-login-leaves-no-scope ()
  "A first login that keeps no key leaves no scope open, and settles the key.
A wrong password, or no answer to whose the key is: nothing is made.
DATA/account naming another account by the time the scope is bound
\(another login won): the fresh key is revoked, the file stays as it
is, and what was opened is closed.  A key auth-source cannot store:
the account stays bound, as it was before the key, and nothing is
open.  A scope whose lock file is no database: the error is told, not
signalled, and nothing is bound."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 401 '((code . "invalid_credentials")))))))
      (should (eq (techo-sync-login "ada@example.com" "wrong") 'credentials))
      (should-not (file-exists-p techo-data-directory))))
  (dolist (case '(account other-account not-stored scope-failed))
    (techo-sync-test-scoped
      (when (eq case 'scope-failed)
        (make-directory (techo-sync-test-scope) t)
        (with-temp-file (expand-file-name "lock.db" (techo-sync-test-scope))
          (insert (make-string 4096 ?x))))
      (let* ((file (expand-file-name "account" techo-data-directory))
             (auth-sources (and (not (eq case 'not-stored)) auth-sources))
             (techo-sync-test-script
              (list (lambda (_) (techo-sync-test-answer
                                 201 `((id . ,techo-sync-test-k1) (key . ,techo-sync-test-key))))
                    (lambda (_)
                      (pcase case
                        ('account (techo-sync-test-answer 503 '((code . "unavailable"))))
                        (_ (when (eq case 'other-account)
                             ;; Another login binds the data directory meanwhile.
                             (make-directory techo-data-directory t)
                             (write-region (concat techo-sync-test-other-account "\n") nil
                                           file nil 'silent))
                           (techo-sync-test-answer 200 `((id . ,techo-sync-test-account))))))
                    (lambda (_) (techo-sync-test-answer 200 '((revoked . 1)))))))
        (should (eq (condition-case nil (techo-sync-login "ada@example.com" "pass word")
                      (error 'signalled))
                    case))
        (should (equal (techo-sync-test-paths)
                       (list "/v1/login" "/v1/account"
                             (format "/v1/keys/%s/revoke" techo-sync-test-k1))))
        (should (equal (list techo-sync--store techo-sync--lock techo-sync--key) '(nil nil nil)))
        (should-not (file-exists-p "authinfo"))
        (pcase case
          ('account (should-not (file-exists-p techo-data-directory)))
          ('scope-failed
           (should-not (file-exists-p file))
           (should (techo-sync-test-logged "\\`The account's store could not be opened: "))
           (should (techo-sync-test-logged "\\`Not logged in; nothing was stored")))
          ('other-account
           (should (equal (techo-sync-test-bytes file)
                          (concat techo-sync-test-other-account "\n")))
           (should (techo-sync-test-logged "another account's")))
          (_ (should (equal (techo-sync-test-bytes file)
                            (concat techo-sync-test-account "\n")))))
        (when (memq case '(other-account not-stored))
          ;; Its lock was let go.
          (let ((lock (techo-store-lock-acquire (techo-sync-test-scope))))
            (when lock (techo-store-lock-release lock))
            (should lock)))))))

(ert-deftest techo-sync-test-before-a-first-login-nothing-opens ()
  "With no scope yet, each command sends nothing, makes no file, and says so.
Those that need a store give `no-scope' and say to log in first; those
that need a key say they are not logged in.  The buffer of an enrol is
left as it was."
  (techo-sync-test-scoped
    (with-temp-file "p.org" (insert "#+title: Plain\nWords.\n"))
    (let ((buffer (find-file-noselect "p.org")))
      (unwind-protect
          (with-current-buffer buffer
            (should (equal (list (techo-sync-enrol) (buffer-modified-p)) '(no-scope nil)))
            (should (equal (list (techo-sync-forget (buffer-file-name))
                                 (techo-sync-resume (buffer-file-name))
                                 (techo-sync-push) (techo-sync-poll)
                                 (techo-sync-logout) (techo-sync-keys) (techo-sync-rotate-key)
                                 (techo-sync-revoke-key techo-sync-test-k2))
                           '(no-scope no-scope no-scope no-scope
                                      not-signed-in failed not-signed-in nil))))
        (kill-buffer buffer)))
    (should-not techo-sync-test-sent)
    (should-not (file-exists-p techo-data-directory))
    (should-not techo-sync--store)
    (should (equal (list (techo-sync-test-count "\\`Not logged in: log in first")
                         (techo-sync-test-count "\\`Not logged in\\.\\'"))
                   '(5 4)))))

(ert-deftest techo-sync-test-a-later-session-finds-its-scope-offline ()
  "A later session opens the scope DATA/account names, sending nothing.
Its store holds what the first session left, under the lock."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script (techo-sync-test-login-script techo-sync-test-k1
                                                                techo-sync-test-key)))
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
    (techo-store-set-field techo-sync--store :enrolled '("/x/n.org"))
    (techo-sync-reset)
    (setq techo-sync-test-sent nil)
    (should (equal (condition-case why (techo-sync-field :enrolled)
                     (techo-sync-not-open why))
                   '("/x/n.org")))
    (should (equal (list techo-sync--scope (techo-sync-field :account) techo-sync-test-sent)
                   (list techo-sync-test-account techo-sync-test-account nil)))
    (should (techo-store-lock-held-p techo-sync--lock))))

(ert-deftest techo-sync-test-a-refused-data-directory-opens-nothing ()
  "A data directory that may not be used opens no store: nothing is sent or made.
So does an account file that holds no account ID, and the person is
told its name."
  (techo-sync-test-scoped
    (make-directory "synced")
    (write-region "" nil "synced/.stfolder" nil 'silent)
    (let ((techo-data-directory (expand-file-name "synced/techo/")))
      (should (equal (list (techo-sync-login "ada@example.com" "pass word") (techo-sync-poll))
                     '(data-dir data-dir)))
      (should-not (file-exists-p techo-data-directory))
      (should (= (techo-sync-test-count "is under a synced folder") 2)))
    (let ((techo-data-directory "/ssh:host.invalid:/techo/"))
      (should (eq (techo-sync-poll) 'data-dir))
      (should (techo-sync-test-logged "is remote")))
    (should-not techo-sync-test-sent))
  (techo-sync-test-scoped
    (make-directory techo-data-directory)
    (let ((file (expand-file-name "account" techo-data-directory)))
      (write-region "../../x\n" nil file nil 'silent)
      (should (equal (list (techo-sync-login "ada@example.com" "pass word") (techo-sync-poll))
                     '(account-invalid account-invalid)))
      (should (equal (directory-files techo-data-directory nil "\\`[^.]") '("account")))
      (should (= (techo-sync-test-count (concat (regexp-quote file) " holds no account ID")) 2))
      (should-not techo-sync-test-sent))))

;;;; The scope on disk: the review's fix round (M1b3b)

(defconst techo-sync-test-k3 "0193a5c0-8000-7000-8000-000000000003" "A third key's ID.")

(defmacro techo-sync-test-killed-at-key-save (&rest body)
  "Run BODY, a login; cut it short where it would store the key, as a kill would."
  (declare (indent 0) (debug t))
  `(catch 'techo-sync-test-killed
     (cl-letf (((symbol-function 'techo-sync--key-save)
                (lambda (&rest _) (throw 'techo-sync-test-killed 'killed))))
       ,@body)))

(defun techo-sync-test-restart ()
  "End the session as a restart of Emacs would: nothing in memory stays."
  (techo-sync--close)
  (setq techo-sync-test-sent nil techo-sync-test-wire nil))

(ert-deftest techo-sync-test-a-login-reads-no-key-the-store-does-not-name ()
  "A store that names no key: the login is a password login, and reads no key.
After a first login cut short once DATA/account is bound, after a key
auth-source could not store, and after a logout.  Another account's
key for the same server, in auth-source, is never sent."
  (dolist (case '(killed not-stored logout))
    (techo-sync-test-scoped
      (pcase case
        ('killed
         (let ((techo-sync-test-script
                (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)))
           (techo-sync-test-killed-at-key-save
             (techo-sync-login "ada@example.com" "pass word"))))
        ('not-stored
         (let ((techo-sync-test-script
                (append (seq-take (techo-sync-test-login-script techo-sync-test-k1
                                                                techo-sync-test-key)
                                  2)
                        (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
           (cl-letf (((symbol-function 'techo-sync--key-save) #'ignore))
             (should (eq (techo-sync-login "ada@example.com" "pass word") 'not-stored)))))
        (_
         ;; The sign-in, the sync's own read (a new store's sync is due),
         ;; then the logout's revoke.
         (let ((techo-sync-test-script
                (append (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)
                        (list (lambda (_)
                                (techo-sync-test-marked
                                 techo-sync-test-m0
                                 (techo-sync-test-answer 200 '((cursor . "c9") (seq . 9)))))
                              (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
           (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
           (should (eq (techo-sync-logout) 'signed-out)))))
      (techo-sync-test-restart)
      ;; Another data directory's key for the same server.
      (techo-sync--key-save "techo.test" "80" techo-sync-test-k2 "techo_b_secret")
      ;; Each scripted answer meets its own request: the login, the account,
      ;; then the feed's end where the store keeps no cursor, then the revoke
      ;; of a key left for revoking.  The sync's own read, where one is due,
      ;; stays on the wire.
      (let* ((login (techo-sync-test-login-script techo-sync-test-k3 "techo_k3_secret"))
             (techo-sync-test-script
              (pcase case
                ('killed (append login
                                 (list (lambda (_) (techo-sync-test-answer
                                                    200 '((revoked . 1)))))))
                ('not-stored login)
                (_ (seq-take login 2)))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
        (should-not techo-sync-test-script))
      (should-not (string-search "techo_b_secret" (format "%S" techo-sync-test-sent)))
      (should (equal (list case (techo-sync-test-paths))
                     (list case (pcase case
                                  ;; Then the sync's own read: no mark was ever read.
                                  ('killed (list "/v1/login" "/v1/account" "/v1/changes/latest"
                                                 (format "/v1/keys/%s/revoke" techo-sync-test-k1)
                                                 "/v1/changes/latest"))
                                  ('not-stored '("/v1/login" "/v1/account" "/v1/changes/latest"
                                                 "/v1/changes/latest"))
                                  (_ '("/v1/login" "/v1/account")))))))))

(ert-deftest techo-sync-test-a-new-key-is-left-for-revoking-till-it-signs-in ()
  "A login's new key is left for revoking before it is stored, till it signs in.
Signed in, it is the store's key: not left for revoking, still in
auth-source, and no revoke is sent for it.  Cut short before it is
stored, a first login's key or a later one's is revoked by the next
login's key."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script
           (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key))
          (dropped nil))
      ;; A netrc file cannot delete a line, so a drop is seen when it is tried.
      (advice-add 'techo-sync--key-drop :before (lambda (user) (push user dropped))
                  '((name . techo-sync-test)))
      (unwind-protect
          (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
        (advice-remove 'techo-sync--key-drop 'techo-sync-test))
      (should (equal (list (techo-sync-field :revoke) dropped (techo-sync-test-paths)
                           (techo-sync--key-read "techo.test" "80" techo-sync-test-k1))
                     (list nil nil '("/v1/login" "/v1/account" "/v1/changes/latest"
                                     "/v1/changes/latest")
                           (cons techo-sync-test-k1 techo-sync-test-key))))))
  (dolist (first '(t nil))
    (techo-sync-test-scoped
      (let ((cut (if first techo-sync-test-k1 techo-sync-test-k2)))
        (unless first
          ;; A scope signed in before, whose stored key the server refuses now.
          (let ((techo-sync-test-script
                 (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)))
            (techo-sync-login "ada@example.com" "pass word"))
          (techo-sync-test-restart)
          (setq techo-sync-test-script
                (list (lambda (_) (techo-sync-test-answer 401 '((code . "unauthorized")))))))
        (let ((techo-sync-test-script
               (append techo-sync-test-script
                       (seq-take (techo-sync-test-login-script cut "techo_cut") 2))))
          (should (eq (techo-sync-test-killed-at-key-save
                        (techo-sync-login "ada@example.com" "pass word"))
                      'killed)))
        (techo-sync-test-restart)
        (let ((techo-sync-test-script
               (append (techo-sync-test-login-script techo-sync-test-k3 "techo_k3_secret")
                       (make-list 2 (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
          (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
        (should (equal (list first (and (member (format "/v1/keys/%s/revoke" cut)
                                                (techo-sync-test-paths))
                                        t)
                             (techo-sync-field :revoke))
                       (list first t nil)))))))

(ert-deftest techo-sync-test-a-first-scope-that-does-not-open-says-why ()
  "A first login whose scope does not open tells the person why, once.
Another Emacs holding its lock: the sentence every command gives.  A
lock lost as it opens: the sentence told when it was found, once.
Either way the fresh key is revoked, and nothing is bound."
  (techo-sync-test-scoped
    (let ((held (techo-store-lock-acquire (techo-sync-test-scope)))
          (techo-sync-test-script
           (append (seq-take (techo-sync-test-login-script techo-sync-test-k1
                                                           techo-sync-test-key)
                             2)
                   (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
      (unwind-protect
          (should (eq (techo-sync-login "ada@example.com" "pass word") 'not-owner))
        (techo-store-lock-release held))
      (should (equal (list (techo-sync-test-count "\\`Another Emacs syncs this account: quit \
it, then run the command again\\.\\'")
                           (techo-sync-test-count "\\`nil\\'")
                           (file-exists-p (expand-file-name "account" techo-data-directory)))
                     '(1 0 nil)))
      (should (techo-sync-test-logged "The new key was revoked"))))
  (techo-sync-test-scoped
    (let ((techo-sync-test-script
           (append (seq-take (techo-sync-test-login-script techo-sync-test-k1
                                                           techo-sync-test-key)
                             2)
                   (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
      (cl-letf (((symbol-function 'techo-store-lock-held-p) #'ignore))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'lock-lost)))
      (should (equal (list (techo-sync-test-count "lost the lock")
                           (techo-sync-test-count "\\`nil\\'")
                           (file-exists-p (expand-file-name "account" techo-data-directory))
                           techo-sync--store)
                     '(1 0 nil nil)))
      (should (techo-sync-test-logged "The new key was revoked")))))

(ert-deftest techo-sync-test-a-scope-whose-store-names-no-account-is-its-own ()
  "A scope bound by a first login cut short is still that account's.
Its store names no account yet; a login that answers for another
account is refused all the same, its key revoked, nothing bound anew."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script
           (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)))
      (techo-sync-test-killed-at-key-save (techo-sync-login "ada@example.com" "pass word")))
    (techo-sync-test-restart)
    (let ((techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer
                              201 `((id . ,techo-sync-test-k2) (key . "techo_b_secret"))))
                 (lambda (_) (techo-sync-test-answer
                              200 `((id . ,techo-sync-test-other-account))))
                 (lambda (_) (techo-sync-test-answer 200 '((revoked . 1)))))))
      (should (eq (techo-sync-login "bea@example.com" "pass word") 'other-account)))
    (should (equal (techo-sync-test-paths)
                   (list "/v1/login" "/v1/account"
                         (format "/v1/keys/%s/revoke" techo-sync-test-k2))))
    ;; What is true: the login and its account read went, the work did not.
    (should (techo-sync-test-logged "\\`That key or login is another account's: none \
of this account's work was sent with it\\."))
    (should (equal (list techo-sync--key (techo-sync-field :account) (techo-sync-field :key-id)
                         (techo-sync-test-bytes (expand-file-name "account" techo-data-directory)))
                   (list nil nil nil (concat techo-sync-test-account "\n"))))))

(ert-deftest techo-sync-test-the-save-hook-with-no-store-opens-none ()
  "With no store open, the save hook opens none, takes no lock, keeps nothing.
A scope is on disk, and the file was enrolled in it."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script
           (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)))
      (techo-sync-login "ada@example.com" "pass word"))
    (write-region (techo-sync-test-text) nil "n.org" nil 'silent)
    (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
    (techo-sync-test-restart)
    (with-temp-buffer
      (setq buffer-file-name (expand-file-name "n.org")
            buffer-file-truename (file-truename "n.org"))
      (techo-sync--after-save))
    (should (equal (list techo-sync--store techo-sync--lock techo-sync--pending
                         techo-sync-test-sent)
                   '(nil nil nil nil)))))

(ert-deftest techo-sync-test-a-quit-asked-during-a-save-waits-till-it-is-taken ()
  "A quit asked while the store takes a save does not cut it short.
The save goes on to its end with quits held off, then the quit is
dropped: the file is not left pending, and no quit is left asked."
  (techo-sync-test-session
    (let ((file (expand-file-name "n.org")) (reached nil))
      (write-region (techo-sync-test-text) nil file nil 'silent)
      (techo-store-set-field techo-sync--store :enrolled (list (file-truename file)))
      (cl-letf (((symbol-function 'techo-sync-saved)
                 (lambda (_file)
                   (setq quit-flag t)
                   (setq reached (list 'after 'the 'quit)))))
        (with-temp-buffer
          (setq buffer-file-name file buffer-file-truename (file-truename file))
          (should (equal (condition-case problem (progn (techo-sync--after-save) 'returned)
                           ((debug error quit) problem))
                         'returned))))
      (should (equal (list reached techo-sync--pending quit-flag)
                     '((after the quit) nil nil))))))

;;;; The scope on disk: the second fix round (M1b3b)

(defun techo-sync-test-shown (regexp)
  "Return how many log entries shown to the person match REGEXP."
  (seq-count (lambda (l) (and (memq (nth 1 l) '(stop wait refused user))
                              (techo-sync-test-said regexp (nth 2 l))))
             techo-sync-log))

(ert-deftest techo-sync-test-a-new-key-the-store-cannot-record-is-settled ()
  "A login's new key that cannot be recorded is revoked with itself, or named.
The lock lost while the account was asked, or once the key was stored;
the store unable to commit when the key is left for revoking, or when
it is recorded as the store's.  The login ends with its outcome and one
plain sentence, never a signal.  A key stored is dropped from
auth-source where the backend can; not revoked and still there, its
user is marked dead.  What a first login opened is closed.  No later
login reads the key."
  (dolist (case '(account-lost save-lost record-busy record-busy-revoked leave-busy
                               first-leave-busy))
    (techo-sync-test-scoped
      (unless (eq case 'first-leave-busy)
        ;; A scope signed in and out before: the login below is not its first.
        (let ((techo-sync-test-script
               (append (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)
                       (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
          (techo-sync-login "ada@example.com" "pass word")
          (techo-sync-logout)))
      (setq techo-sync-test-sent nil techo-sync-log nil)
      (let* ((lost nil) (fail 0) (dropped nil)
             (held (symbol-function 'techo-store-lock-held-p))
             (save (symbol-function 'techo-sync--key-save))
             (bind (symbol-function 'techo-sync--bind-account))
             (commit (symbol-function 'sqlite-commit))
             (revoke (if (memq case '(save-lost record-busy)) 503 200))
             (script (techo-sync-test-login-script techo-sync-test-k2 "techo_k2_secret"))
             (techo-sync-test-script
              (list (car script)
                    (lambda (request)
                      (pcase case
                        ('account-lost (setq lost t))
                        ('leave-busy (setq fail 1)))
                      (funcall (nth 1 script) request))
                    (lambda (_) (techo-sync-test-answer revoke '((revoked . 1))))))
             (outcome
              (cl-letf (((symbol-function 'techo-store-lock-held-p)
                         (lambda (lock) (and (not lost) (funcall held lock))))
                        ((symbol-function 'techo-sync--key-save)
                         (lambda (&rest args)
                           (prog1 (apply save args)
                             (pcase case
                               ('save-lost (setq lost t))
                               ('record-busy (setq fail 1))
                               ('record-busy-revoked (setq fail 2))))))
                        ;; A first login's next commit after the bind is the record's.
                        ((symbol-function 'techo-sync--bind-account)
                         (lambda (account)
                           (prog1 (funcall bind account)
                             (when (eq case 'first-leave-busy) (setq fail 1)))))
                        ((symbol-function 'sqlite-commit)
                         (lambda (db) (if (> fail 0) (progn (cl-decf fail) nil)
                                        (funcall commit db)))))
                (advice-add 'techo-sync--key-drop :before (lambda (user) (push user dropped))
                            '((name . techo-sync-test)))
                (unwind-protect
                    (condition-case problem (techo-sync-login "ada@example.com" "pass word")
                      (error (list 'signalled problem)))
                  (advice-remove 'techo-sync--key-drop 'techo-sync-test))))
             (busy (memq case '(record-busy record-busy-revoked leave-busy first-leave-busy))))
        (should (equal (list case outcome) (list case (if busy 'store-failed 'lock-lost))))
        (should (equal (list case (techo-sync-test-paths))
                       (list case (list "/v1/login" "/v1/account"
                                        (format "/v1/keys/%s/revoke" techo-sync-test-k2)))))
        (should (equal (techo-sync-test-authorization 2) "Bearer techo_k2_secret"))
        (should (equal (list case (if busy
                                      (techo-sync-test-shown "\\`The store could not record the new key")
                                    (techo-sync-test-shown "lost the lock"))
                             (techo-sync-test-shown "techo-store\\|transaction\\|\\`nil\\'"))
                       (list case 1 0)))
        (should (equal (list case dropped)
                       (list case (and (memq case '(save-lost record-busy record-busy-revoked))
                                       (list techo-sync-test-k2)))))
        (when (eq case 'record-busy)
          (should (member techo-sync-test-k2 (techo-sync-field :dead))))
        (when (eq case 'first-leave-busy)
          (should-not techo-sync--store))
        ;; A later session reads no key the store does not name.
        (techo-sync-test-restart)
        (let ((techo-sync-test-script
               (append (techo-sync-test-login-script techo-sync-test-k3 "techo_k3_secret")
                       (make-list 3 (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
          (should (equal (list case (techo-sync-login "ada@example.com" "pass word"))
                         (list case 'signed-in))))
        (should (equal (car (techo-sync-test-paths)) "/v1/login"))
        (should-not (string-search "techo_k2_secret" (format "%S" techo-sync-test-sent)))))))

(ert-deftest techo-sync-test-enrolling-a-read-only-buffer-changes-nothing ()
  "A drawer that cannot go into a read-only buffer: nothing is enrolled.
The buffer stays as it was, and the store does not name the file."
  (techo-sync-test-session
    (write-region "#+title: Plain\nWords.\n" nil "p.org" nil 'silent)
    (let ((buffer (find-file-noselect "p.org")))
      (unwind-protect
          (with-current-buffer buffer
            (setq buffer-read-only t)
            (should (eq (car (condition-case problem (techo-sync-enrol) (error problem)))
                        'buffer-read-only))
            (should (equal (list (buffer-string) (buffer-modified-p)
                                 (techo-sync-field :enrolled))
                           '("#+title: Plain\nWords.\n" nil nil))))
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-an-enrolment-whose-lock-is-lost-leaves-the-buffer ()
  "A lock lost before the enrolment's event: nothing goes into the buffer.
The store is open already, and a local trash's claim is judged first
\(slice M2d2); the event finds the lock gone, and the session ends."
  (techo-sync-test-scoped
    (let ((techo-sync-test-script (techo-sync-test-login-script techo-sync-test-k1
                                                                techo-sync-test-key)))
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
    (techo-sync-test-read-mark techo-sync-test-m0)
    (write-region "#+title: Plain\nWords.\n" nil "p.org" nil 'silent)
    (let ((buffer (find-file-noselect "p.org")))
      (unwind-protect
          (with-current-buffer buffer
            (cl-letf (((symbol-function 'techo-store-lock-held-p) #'ignore))
              (should (eq (techo-sync-enrol) 'lock-lost)))
            (should (equal (list (buffer-string) (buffer-modified-p) techo-sync--store)
                           '("#+title: Plain\nWords.\n" nil nil))))
        (kill-buffer buffer)))))

;;;; Write intents across a restart (M1c1)

(defun techo-sync-test-on-disk ()
  "Sign in to a store on disk, then enrol and create the Note.
The feed's end is then seq 9.  The new store's sync is due: its own
read, after the sign-in, shows the mark m0."
  (let ((techo-sync-test-script (techo-sync-test-login-script techo-sync-test-k1
                                                              techo-sync-test-key)))
    (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
  (techo-sync-test-read-mark techo-sync-test-m0)
  (techo-store-set-field techo-sync--store :enrolled (list (file-truename "n.org")))
  (techo-sync-test-created))

(defun techo-sync-test-cut (where)
  "Poll, and cut the worker's write of the server's version short at WHERE.
As a kill would: nothing after it runs.  `write': after the intent's
commit, before the file is written.  `ack': after the file is written,
before the acknowledgement's commit."
  (let ((real (symbol-function 'techo-note-write)))
    (catch 'techo-sync-test-killed
      (cl-letf (((symbol-function 'techo-note-write)
                 (lambda (&rest args)
                   (when (eq where 'ack) (apply real args))
                   (throw 'techo-sync-test-killed where))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2 10))
        (techo-sync-test-reply (techo-sync-test-read-answer))))))

(defun techo-sync-test-reopened ()
  "End the session as a kill would, then open its store again.
Return what the person was told meanwhile."
  (techo-sync-test-restart)
  (setq techo-sync-log nil)
  (condition-case why (techo-sync--open)
    (error (ert-fail (list "the store did not open" why))))
  (mapcar (lambda (l) (nth 2 l))
          (seq-filter (lambda (l) (memq (nth 1 l) '(stop wait refused user)))
                      techo-sync-log)))

(ert-deftest techo-sync-test-a-write-cut-before-the-file-is-retired-at-open ()
  "An intent whose file holds the bytes it held before is retired at the open.
The write never happened: the record is as it was, no line is shown,
and the next page applies the item again."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((before (techo-sync-test-record)) (bytes (techo-sync-test-bytes "n.org")))
      (should (eq (techo-sync-test-cut 'write) 'write))
      (should (plist-get (techo-sync-test-record) :intent))
      (let ((told (techo-sync-test-reopened)))
        (should (equal (list told (techo-sync-test-bytes "n.org") (techo-sync-test-record))
                       (list nil bytes (append before '(:intent nil))))))
      (techo-sync-test-key-again)
      (techo-sync-poll)
      (should (string-search "/v1/changes?after=c9" (plist-get (techo-sync-test-request) :url)))
      (techo-sync-test-reply (techo-sync-test-page 2 2 10))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (string-search "bread" (techo-sync-test-bytes "n.org")))
      (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                           (techo-sync-field :cursor) (techo-sync-feed-stop))
                     '(2 "c1" nil))))))

(ert-deftest techo-sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open ()
  "An intent whose file holds the bytes written is acknowledged at the open.
The file and its directory are synced first; then the record is as the
feed's own acknowledgement leaves it, and no line says the file
changed.  The page asked again skips the item.  A sync that fails at
the open keeps the intent, says so and signals nothing."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (should (eq (techo-sync-test-cut 'ack) 'ack))
    (let ((cut (techo-sync-test-record)) (told nil) (synced nil))
      (let ((techo-note-sync-function
             (lambda (_) (signal 'techo-note-write-failed '(sync)))))
        (setq told (techo-sync-test-reopened)))
      (should (equal (techo-sync-test-record) cut))
      (should (equal (length told) 1))
      (should (techo-sync-test-said "\\`n\\.org holds the server's version, but its sync \
failed again" (car told)))
      ;; The base takes the mark its node was read under, the intent's,
      ;; not the one synced to when the recovery runs.
      (setq cut (plist-put (copy-sequence cut) :intent
                           (plist-put (copy-sequence (plist-get cut :intent))
                                      :mark "the-intents-mark")))
      (techo-store-put-record techo-sync--store techo-sync-test-id cut)
      (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
        (setq told (techo-sync-test-reopened)))
      (let* ((record (techo-sync-test-record))
             (text (techo-sync-test-bytes "n.org"))
             (intent (plist-get cut :intent)))
        (should (equal (list synced told) (list (list (techo-sync-test-synced-paths)) nil)))
        (should (equal (list (plist-get record :intent) (plist-get record :base)
                             (plist-get record :base-mark) (plist-get record :save)
                             (plist-get record :agreed) (plist-get record :hash)
                             (plist-get record :agreed-hash))
                       (list nil (plist-get intent :node)
                             "the-intents-mark"
                             (plist-get (techo-note-project text) :value)
                             (plist-get (techo-note-project text) :value)
                             (plist-get intent :after) (plist-get intent :after))))
        (should (string-search "bread" text)))
      ;; Its node was read under a mark not synced to now: the Note is
      ;; read again (M2a2), and its read, under m0, confirms it.
      (should (eq (plist-get (techo-sync-test-record) :settle) t))
      (techo-sync-test-key-again)
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                     (techo-sync-test-read-answer)))
      (should (equal (list (plist-get (techo-sync-test-record) :settle)
                           (plist-get (techo-sync-test-record) :base-mark))
                     (list nil techo-sync-test-m0)))
      (techo-sync-test-reply (techo-sync-test-page 2 2 10))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-feed-stop) techo-sync-test-wire)
                     '("c1" nil nil))))))

(ert-deftest techo-sync-test-a-write-cut-and-then-changed-is-dropped-at-open ()
  "An intent whose file holds other bytes, or is gone, is dropped at the open.
One line names the file, and the restart's own line does not; the next
page holds the Note back on the change.  A file that differs with no
intent is still named by the restart."
  (dolist (change '(edited gone))
    (techo-sync-test-scoped
      (techo-sync-test-on-disk)
      (should (eq (techo-sync-test-cut 'ack) 'ack))
      (if (eq change 'gone)
          (delete-file "n.org")
        (with-temp-file "n.org" (insert (techo-sync-test-text nil "* theirs\n"))))
      (let ((cut (techo-sync-test-record)) (told (techo-sync-test-reopened)))
        (should (equal (list change told (techo-sync-test-record))
                       (list change
                             (list "n.org changed after Techo began to write the server's \
version into it: that write is dropped")
                             (plist-put (copy-sequence cut) :intent nil)))))
      (techo-sync-test-key-again)
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2 10))
      (should (techo-sync-test-said (if (eq change 'gone) "is gone" "changed on disk")
                                    (techo-sync-test-behind :why)))
      (when (eq change 'edited)
        ;; No intent now: the restart names the file.
        (should (equal (techo-sync-test-reopened)
                       (list "n.org changed since Techo last took it: a save may have \
been cut short when the last session ended.  Save it again to send it")))))))

(ert-deftest techo-sync-test-recovery-writes-nothing-once-the-lock-is-lost ()
  "Recovery checks the scope's lock before it syncs or writes anything.
A lock lost before a poll: the intent is neither synced nor
acknowledged, and the session ends."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((techo-note-sync-function
           (lambda (_) (signal 'techo-note-write-failed '(sync))))
          (synced nil))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2 10))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (plist-get (techo-sync-test-record) :intent))
      (let ((inhibit-file-name-handlers '(techo-store--guard))
            (inhibit-file-name-operation 'delete-file))
        (delete-file (expand-file-name "lock.db" (techo-sync-test-scope))))
      (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
        (should (equal (list (techo-sync-poll) synced techo-sync--store) '(lock-lost nil nil))))
      (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
        (unwind-protect
            (should (plist-get (techo-store-record store techo-sync-test-id) :intent))
          (techo-store-close store))))))

;; From the review of M1c1: recovery synced, and the sweep searched, the
;; directory of the link, where the write had renamed nothing.
(ert-deftest techo-sync-test-recovery-goes-where-a-link-leads ()
  "An enrolled path that became a symbolic link is followed, as the write does.
The recovery syncs the file the link names and that file's directory;
the sweep removes a leftover there."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (should (eq (techo-sync-test-cut 'ack) 'ack))
    (let ((link (file-truename "n.org")) (synced nil))
      (make-directory "sub")
      (rename-file "n.org" "sub/n.org")
      (make-symbolic-link (expand-file-name "sub/n.org") "n.org")
      (write-region "x\n" nil "sub/.techo-write-cut" nil 'silent)
      (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
        (techo-sync-test-reopened))
      (should (equal (plist-get (techo-sync-test-record) :file) link))
      (should (equal synced
                     (list (list (file-truename "sub/n.org")
                                 (file-name-directory (file-truename "sub/n.org"))))))
      (should-not (plist-get (techo-sync-test-record) :intent))
      (should-not (file-exists-p "sub/.techo-write-cut")))))

(ert-deftest techo-sync-test-leftover-temporary-files-are-removed-at-open ()
  "The open removes each regular `.techo-write-' file beside an enrolled Note.
Not a link of that name, nor its target, nor a directory, nor one in
another directory; a remote directory is never looked in.  A file that
cannot be removed, or a directory that cannot be read, is logged, and
the open goes on."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((remote "/ssh:host.invalid:/notes/r.org") (asked nil) (refused nil)
          (real-delete (symbol-function 'delete-file)))
      (techo-store-set-field techo-sync--store :enrolled
                             (list (file-truename "n.org") remote
                                   (expand-file-name "gone-dir/x.org")))
      (make-directory "sub")
      (make-directory ".techo-write-d")
      (dolist (name '(".techo-write-a" ".techo-write-c" "sub/.techo-write-b" "target"))
        (write-region "x\n" nil name nil 'silent))
      (make-symbolic-link (expand-file-name "target") ".techo-write-l")
      (techo-sync-test-restart)
      (advice-add 'directory-files :around
                  (lambda (function dir &rest args)
                    (push dir asked)
                    (if (file-remote-p dir) (error "Asked a remote directory")
                      (apply function dir args)))
                  '((name . techo-sync-test-asked)))
      (unwind-protect
          (cl-letf (((symbol-function 'delete-file)
                     (lambda (file &rest args)
                       (if (string-suffix-p ".techo-write-c" file)
                           (progn (push file refused)
                                  (signal 'file-error (list "Removing" "refused" file)))
                         (apply real-delete file args)))))
            (techo-sync-test-reopened))
        (advice-remove 'directory-files 'techo-sync-test-asked))
      (should techo-sync--store)
      (should (equal (seq-filter #'file-remote-p asked) nil))
      (should (member (expand-file-name "gone-dir/") asked))
      (should (techo-sync-test-logged "gone-dir/ was not searched for leftover temporary \
files: "))
      (should (equal (list (file-exists-p ".techo-write-a") (file-exists-p ".techo-write-c")
                           (file-directory-p ".techo-write-d")
                           (and (file-symlink-p ".techo-write-l") t)
                           (file-exists-p "target") (file-exists-p "sub/.techo-write-b"))
                     '(nil t t t t t)))
      (should (= (length refused) 1))
      (should (techo-sync-test-logged "\\.techo-write-c, left by a write cut short, was \
not removed: ")))))

;;;; Blocked writes across a restart (M1c2)

(ert-deftest techo-sync-test-a-blocked-note-is-named-at-the-open ()
  "A Note whose write a cause blocks is named when its store opens.
One line, in the words it was held back with.  A real hard link."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (add-name-to-file "n.org" "other-name.org")
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 2 2 10))
    (should (eq (plist-get (techo-sync-test-record) :blocked) 'file-hard-linked))
    (should (equal (techo-sync-test-reopened)
                   (list (alist-get 'file-hard-linked
                                    techo-sync-test-blocked-words))))))

(ert-deftest techo-sync-test-a-block-is-kept-only-under-the-lock ()
  "The block's commit checks the scope's lock first: a lock lost keeps none.
The cause is stubbed, and the lock is lost as the cause is found.  The
session ends, and the store's record holds no block."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p)
                 (lambda (lock) (and (not lost) (funcall held lock))))
                ((symbol-function 'techo-note-blocked)
                 (lambda (_) (setq lost t) 'file-owner)))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2 10)))
      (should (equal (list lost techo-sync--store) '(t nil)))
      (techo-sync-test-restart)
      (let ((store (techo-store-open (expand-file-name "store.db"
                                                       (techo-sync-test-scope)))))
        (unwind-protect
            (should-not (plist-get (techo-store-record store techo-sync-test-id)
                                   :blocked))
          (techo-store-close store))))))

;; From the review of M1c2: only the setting of a block was held to the lock.
(ert-deftest techo-sync-test-a-block-is-dropped-only-under-the-lock ()
  "Dropping a kept block checks the scope's lock first too.
The lock is lost as the cause is found gone.  The session ends, and
the store's record still holds the block."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :blocked 'file-owner))
    (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p)
                 (lambda (lock) (and (not lost) (funcall held lock))))
                ((symbol-function 'techo-note-blocked)
                 (lambda (_) (setq lost t) nil)))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2 10)))
      (should (equal (list lost techo-sync--store) '(t nil)))
      (techo-sync-test-restart)
      (let ((store (techo-store-open (expand-file-name "store.db"
                                                       (techo-sync-test-scope)))))
        (unwind-protect
            (should (eq (plist-get (techo-store-record store techo-sync-test-id)
                                   :blocked)
                        'file-owner))
          (techo-store-close store))))))

;;;; A Note behind across a restart (M2a1a)

(ert-deftest techo-sync-test-a-kill-before-the-pages-cursor-loses-no-note-behind ()
  "A kill after a Note fell behind, before the page's cursor, loses nothing.
The record keeps that it is behind; the page, read again from the old
cursor, keeps it so and passes over what it applied; then the cursor
moves on."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (make-directory "o")
    (techo-sync-test-save (techo-sync-test-other-text) "o/o.org")
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-other-id 1)))
    (let ((buffer (techo-sync-test-edited "n.org"))
          (page (techo-sync-test-items (techo-sync-test-item 10 techo-sync-test-id 2)
                                       (techo-sync-test-item 11 techo-sync-test-other-id 2))))
      (unwind-protect
          (progn
            (should (catch 'techo-sync-test-killed
                      (cl-letf (((symbol-function 'techo-sync--page-done)
                                 (lambda () (throw 'techo-sync-test-killed t))))
                        (techo-sync-poll)
                        (techo-sync-test-reply page)
                        (techo-sync-test-reply (techo-sync-test-other-read))
                        nil)))
            (should (equal (list (techo-sync-test-behind :revision) (techo-sync-field :cursor))
                           '(2 "c9")))
            (techo-sync-test-reopened)
            (techo-sync-test-key-again)
            (should (equal (techo-sync-test-behind :revision) 2))
            (techo-sync-poll)
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c9"))))
            (techo-sync-test-reply page)
            (should (equal (list (techo-sync-test-behind :revision) (techo-sync-field :cursor)
                                 (techo-sync-field :seq) techo-sync-test-wire
                                 (plist-get (plist-get (techo-sync-record
                                                        techo-sync-test-other-id)
                                                       :base)
                                            :revision))
                           '(2 "c11" 11 nil 2))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock ()
  "Keeping a Note behind, gone or back checks the scope's lock first.
The lock is lost as the cause is found: a buffer with unsaved edits
\(its lookup stubbed to lose the lock), a node deleted, and a gone
Note's node shown alive.  The session ends, and the store's record is
as it was."
  (dolist (cause '(:behind :gone :back))
    (techo-sync-test-scoped
      (techo-sync-test-on-disk)
      (when (eq cause :back)
        (techo-store-put-record techo-sync--store techo-sync-test-id
                                (plist-put (techo-sync-test-record) :gone "deleted")))
      (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p))
            (action (symbol-function 'techo-sync-item-action))
            (buffers (symbol-function 'techo-note-buffers))
            (edited (techo-sync-test-edited "n.org")))
        (unwind-protect
            (cl-letf (((symbol-function 'techo-store-lock-held-p)
                       (lambda (lock) (and (not lost) (funcall held lock))))
                      ((symbol-function 'techo-note-buffers)
                       (lambda (file) (setq lost t) (funcall buffers file)))
                      ((symbol-function 'techo-sync-item-action)
                       (lambda (item record)
                         (let ((got (funcall action item record)))
                           (when (memq (car got) '(gone back)) (setq lost t))
                           got))))
              (techo-sync-poll)
              (techo-sync-test-reply
               (techo-sync-test-items (techo-sync-test-item 10 techo-sync-test-id 2 nil
                                                            (and (eq cause :gone) :null)))))
          (techo-sync-test-kill edited))
        (should (equal (list cause lost techo-sync--store) (list cause t nil)))
        (techo-sync-test-restart)
        (let ((store (techo-store-open (expand-file-name "store.db"
                                                         (techo-sync-test-scope)))))
          (unwind-protect
              (let ((record (techo-store-record store techo-sync-test-id)))
                (should (equal (list cause (plist-get record :behind) (plist-get record :gone))
                               (list cause nil (and (eq cause :back) "deleted")))))
            (techo-store-close store)))))))

;;;; Starting again across a restart (M2a2)

(ert-deftest techo-sync-test-a-start-again-cut-before-latest-is-taken-up-at-sign-in ()
  "A kill after the start again, before `latest' answers, loses nothing.
The store opened again holds no cursor, and the Note still to settle;
the sign-in takes `latest', and the next poll reads the Note, then
asks the page."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reopened)
    (should (equal (list (techo-sync-field :cursor) (plist-get (techo-sync-test-record) :settle))
                   '(nil t)))
    (let ((techo-sync-test-script (cdr (techo-sync-test-login-script nil nil))))
      (should (eq (techo-sync-login) 'signed-in)))
    (should (equal (list (techo-sync-field :cursor) (techo-sync-field :seq)
                         (plist-get (techo-sync-test-record) :settle))
                   '("c9" 9 t)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (should (equal (list (plist-get (techo-sync-test-record) :settle) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-page-url "c9")))))))

(ert-deftest techo-sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle ()
  "A write cut before its acknowledgement, then a start again: still read.
The write's node was read before the start again.  The recovery at the
next open acknowledges the write, its base that node, but leaves the
Note to settle: its read then confirms it."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (should (eq (techo-sync-test-cut 'ack) 'ack))
    (let ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-test-reopened)
      (techo-sync-test-key-again)
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-expired)))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (and (plist-get (techo-sync-test-record) :intent) t))
                   '(t t)))
    (techo-sync-test-reopened)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :intent) (plist-get (plist-get record :base) :revision)
                           (plist-get record :base-mark) (plist-get record :settle))
                     (list nil 2 techo-sync-test-m0 t))))
    (techo-sync-test-key-again)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-latest-answer "c11" 11))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                   (techo-sync-test-read-answer)))
    (should (equal (list (plist-get (techo-sync-test-record) :settle) (techo-sync-test-urls))
                   (list nil (list (techo-sync-test-page-url "c11")))))))

(defun techo-sync-test-behind-on-disk ()
  "In a store on disk, put the Note behind: unsaved edits in a buffer at a page."
  (techo-sync-test-on-disk)
  (let ((buffer (techo-sync-test-edited "n.org")))
    (unwind-protect
        (progn (techo-sync-poll)
               (techo-sync-test-reply (techo-sync-test-items
                                       (techo-sync-test-item 10 techo-sync-test-id 2))))
      (techo-sync-test-kill buffer)))
  (should (techo-sync-test-behind)))

(ert-deftest techo-sync-test-a-conflict-is-settled-only-under-the-lock ()
  "A poll that finds a Note's copy gone checks the scope's lock before it settles.
The lock is lost before the poll: the session ends, and the store's
record keeps its conflict."
  (techo-sync-test-scoped
    (techo-sync-test-behind-on-disk)
    (copy-file "n.org" "m.org")
    (techo-sync-saved "m.org")
    (should (plist-get (techo-sync-test-record) :conflict))
    (delete-file "m.org")
    (cl-letf (((symbol-function 'techo-store-lock-held-p) #'ignore))
      (techo-sync-poll))
    (should-not techo-sync--store)
    (techo-sync-test-restart)
    (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
      (unwind-protect
          (should (plist-get (techo-store-record store techo-sync-test-id) :conflict))
        (techo-store-close store)))))

(ert-deftest techo-sync-test-a-lock-lost-while-a-poll-judges-ends-the-session ()
  "A lock lost while a poll judges a Note behind ends the session.
No store is opened again for the Note's words."
  (techo-sync-test-scoped
    (techo-sync-test-behind-on-disk)
    (delete-file "n.org")
    (let ((opens 0) (open (symbol-function 'techo-sync--open-scope)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p) #'ignore)
                ((symbol-function 'techo-sync--open-scope)
                 (lambda (account) (cl-incf opens) (funcall open account))))
        (techo-sync-poll))
      (should (equal (list opens techo-sync--store) '(0 nil))))))

;;;; Resolving a review across a restart (M2b2)

(defun techo-sync-test-reviewed-on-disk ()
  "In a store on disk, put n.org in review: its file changed, then a restore.
Created at revision 1 under m0, its file then holds \"* theirs\",
unsaved; the restore to m1 gives back revision 1 with \"* backup\",
which the review keeps.  Return the file's text."
  (techo-sync-test-on-disk)
  (let ((theirs (techo-sync-test-text nil "* theirs\n")))
    (with-temp-file "n.org" (insert theirs))
    (techo-sync-test-restore-due)
    (techo-sync-test-read-mark techo-sync-test-m1)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-latest-answer "c10" 10)))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer 200 (techo-sync-test-node
                                                         techo-sync-test-id 1
                                                         '((body . "* backup\n"))))))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-empty-page 10)))
    (should (eql (plist-get (plist-get (techo-sync-test-record) :review) :revision) 1))
    theirs))

(ert-deftest techo-sync-test-keep-mine-cut-after-its-commit-sends-at-the-next-session ()
  "Keeping the file, cut after its commit, no answer: the next session sends.
The PUT was out.  The store opened again holds the Note resolved, and
the same write goes again, with its request ID, `If-Match' the
review's revision, under its mark, the file's body."
  (techo-sync-test-scoped
    (techo-sync-test-reviewed-on-disk)
    (techo-sync-resolve "n.org")
    (let ((put (techo-sync-test-request)))
      (techo-sync-test-reopened)
      (should-not (plist-get (techo-sync-test-record) :review))
      (techo-sync-test-key-again)
      (techo-sync-push)
      (should (equal (mapcar (lambda (request)
                               (list (plist-get request :method)
                                     (techo-sync-test-header request "If-Match")
                                     (techo-sync-test-header request "Techo-Mark")
                                     (techo-sync-test-header request "Techo-Request-Id")
                                     (alist-get 'body (techo-sync-test-body request))))
                             (list put (techo-sync-test-request)))
                     (make-list 2 (list "PUT" "\"1\"" techo-sync-test-m1
                                        (techo-sync-test-header put "Techo-Request-Id")
                                        "* theirs\n")))))))

(defun techo-sync-test-take-cut (where)
  "Take the review's version into n.org, cut short at WHERE as a kill would.
`write': after the intent's commit, before the file is written.
`ack': after the file is written, before the acknowledgement's commit."
  (let ((real (symbol-function 'techo-note-write)))
    (catch 'techo-sync-test-killed
      (cl-letf (((symbol-function 'techo-note-write)
                 (lambda (&rest args)
                   (when (eq where 'ack) (apply real args))
                   (throw 'techo-sync-test-killed where))))
        (techo-sync-resolve "n.org" t)))))

(ert-deftest techo-sync-test-take-theirs-cut-ends-in-the-review-or-the-take ()
  "Taking the review's version, cut short, ends in the review or in the take.
Cut before the file is written: the next session retires the intent,
and the Note is in review as it was, its file unchanged.  Cut after:
the next session acknowledges the write, the review ended, the Note on
the review's version under its mark and, the client synced to another
mark since, to settle again.  Never the review put back over the
server's version, nor the take without it."
  (dolist (where '(write ack))
    (techo-sync-test-scoped
      (let* ((theirs (techo-sync-test-reviewed-on-disk)) (before (techo-sync-test-record)))
        (should (eq (techo-sync-test-take-cut where) where))
        (should (plist-get (techo-sync-test-record) :intent))
        (when (eq where 'ack)
          (techo-sync-test-synced "00000000000000a2" (list techo-sync-test-m0 techo-sync-test-m1)))
        (techo-sync-test-reopened)
        (let ((record (techo-sync-test-record)))
          (if (eq where 'write)
              (should (equal (list (techo-sync-test-bytes "n.org") record)
                             (list theirs (append before '(:intent nil)))))
            (should (string-suffix-p "* backup\n" (techo-sync-test-bytes "n.org")))
            (should (equal (list (plist-get record :review) (plist-get record :intent)
                                 (plist-get (plist-get record :base) :revision)
                                 (plist-get record :base-mark) (plist-get record :settle)
                                 (techo-sync-pending-p record))
                           (list nil nil 1 techo-sync-test-m1 t nil)))))))))

;;;; Live buffers: 0i's twins, and recovery reads the buffers (M2c1)

(defun techo-sync-test-renamed-over (file text)
  "Put TEXT in FILE, or in the file a link FILE names, by a rename.
As another program replaces a file: a buffer visiting it is asked
nothing."
  (let ((real (file-truename file)) (coding-system-for-write 'utf-8-unix))
    (write-region text nil (concat real ".other") nil 'silent)
    (rename-file (concat real ".other") real t)))

(defun techo-sync-test-stale (file before &optional other)
  "Visit FILE in a buffer with BEFORE in it, unmodified, and leave FILE as it is.
As when FILE was replaced behind the buffer: BEFORE goes into FILE by
a rename, the buffer visits it, and FILE's bytes come back the same
way.  OTHER non-nil: a buffer of its own, though another visits FILE.
Return the buffer; `techo-sync-test-kill' kills it."
  (let ((now (techo-sync-test-bytes file)))
    (techo-sync-test-renamed-over file before)
    (prog1 (let ((find-file-existing-other-name (not other)))
             (find-file-noselect file t))
      (techo-sync-test-renamed-over file now))))

(defun techo-sync-test-written-unsynced (kind &optional body)
  "Write into n.org, its directory sync failing: the intent is kept.
KIND is `plain', the server's version from the feed, revision 2, its
body BODY or \"* bread\"; `merge', a merge after a 412; or `undo', the
undo of a merge that landed.  The file holds the bytes written.
Return what it held before."
  (let ((fails (lambda (_) (error "A stand-in failure"))) (before nil))
    (pcase kind
      ('plain (techo-sync-test-created)
              (setq before (techo-sync-test-bytes "n.org"))
              (let ((techo-note-sync-function fails))
                (techo-sync-poll)
                (techo-sync-test-reply (techo-sync-test-page 2 2))
                (techo-sync-test-reply
                 (if body
                     (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2
                                                                       `((body . ,body))))
                   (techo-sync-test-read-answer)))))
      ('merge (techo-sync-test-created-with techo-sync-test-fruit)
              (techo-sync-test-refused-412 techo-sync-test-mine)
              (setq before (techo-sync-test-bytes "n.org"))
              (let ((techo-note-sync-function fails))
                (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))))
      ('undo (techo-sync-test-merged t)
             (setq before (techo-sync-test-bytes "n.org"))
             (let ((techo-note-sync-function fails))
               (techo-sync-undo-merge "n.org"))))
    (should (equal (list kind (plist-get (plist-get (techo-sync-test-record) :intent) :after))
                   (list kind (techo-sync-test-hash (techo-sync-test-bytes "n.org")))))
    before))

(defun techo-sync-test-polled-past-the-page ()
  "Poll, and answer the page it asks, if any, with no item."
  (techo-sync-poll)
  (let ((page (seq-find (lambda (entry) (string-search "/v1/changes?" (plist-get (car entry) :url)))
                        techo-sync-test-wire)))
    (when page
      (setq techo-sync-test-wire (cons page (delq page techo-sync-test-wire)))
      (techo-sync-test-reply (techo-sync-test-empty-page (or (techo-sync-field :seq) 0))))))

(defun techo-sync-test-acknowledged-as (kind)
  "Check that n.org's write of KIND is taken (`techo-sync-test-written-unsynced').
The intent is gone and the Note behind for nothing; then a server's
version rests on revision 2, a merge goes, and an undo leaves the Note
in review on the text it put back, its merge's undo record gone."
  (let ((record (techo-sync-test-record)))
    (should (equal (list kind (plist-get record :intent) (techo-sync-test-behind))
                   (list kind nil nil)))
    (pcase kind
      ('plain (should (equal (plist-get (plist-get record :base) :revision) 2)))
      ('merge (should (equal (list (plist-get record :state)
                                   (techo-sync-test-put-of (techo-sync-test-request)))
                             (list 'waiting (list "\"2\"" techo-sync-test-m0 techo-sync-test-both)))))
      ('undo (should (equal (list (plist-get record :merge)
                                  (plist-get (techo-sync-review-of record) :kind)
                                  (plist-get (plist-get record :save) :body))
                            (list nil 'undone techo-sync-test-mine)))))))

(defconst techo-sync-test-edited-words
  "n.org has unsaved edits in a buffer: save or revert them, then poll again"
  "What the person is told while unsaved edits on n.org hold a write back.")

(defun techo-sync-test-held-stale (buffer)
  "Return recovery's words for BUFFER, a buffer's name, holding other text."
  (format "n.org is open in buffer %s, which does not hold the file's text: revert it, \
then poll again" buffer))

(defun techo-sync-test-held-edited (buffer)
  "Return recovery's words for BUFFER, a buffer's name, with unsaved edits."
  (format "n.org has unsaved edits in buffer %s: save or revert them, then poll again" buffer))

(ert-deftest techo-sync-test-a-buffer-through-a-link-takes-the-remote-change ()
  "An unmodified buffer on n.org through a link takes the server's version.
It is the file's one buffer, found by truename: the buffer and the file
take the text, the buffer not modified, marked saved, nothing to undo,
and the link stays a link.  As
`techo-in-apply-through-a-link-updates-the-linked-buffer'."
  (techo-sync-test-session
    (techo-sync-test-created)
    (make-symbolic-link (expand-file-name "n.org") "alias.org")
    (let ((buffer (techo-sync-test-seeded "alias.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state) '(t t nil t nil))))
            (should (equal (list (and (file-symlink-p "alias.org") t)
                                 (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                                 (techo-sync-test-behind) techo-sync-test-wire)
                           '(t 2 nil nil))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-an-edited-buffer-through-a-link-holds-every-step ()
  "Unsaved edits in a buffer on n.org through a symbolic link hold every write.
The feed's item, a Note to settle whose read shows other text, a merge
after a 412, the undo of a merge, and the recovery of a write whose
directory sync failed: each finds the buffer by truename, and nothing
is written.  The file keeps its bytes, the buffer its edit, and the
person is told why.  As `techo-in-symlinked-buffer-defers-every-step'."
  (dolist (step '(feed settle merge undo recovery))
    (techo-sync-test-session
      (let* ((buffer nil) (bytes nil)
             (edit (lambda ()
                     (unless (file-symlink-p "alias.org")
                       (make-symbolic-link (expand-file-name "n.org") "alias.org"))
                     (setq bytes (techo-sync-test-bytes "n.org")
                           buffer (techo-sync-test-edited "alias.org")))))
        (unwind-protect
            (progn
              (pcase step
                ('feed (techo-sync-test-created)
                       (funcall edit)
                       (techo-sync-poll)
                       (techo-sync-test-reply (techo-sync-test-page 2 2))
                       (should (techo-sync-test-said "\\`n\\.org has unsaved edits in a buffer"
                                                     (techo-sync-test-behind :why))))
                ('settle (techo-sync-test-settled-by (techo-sync-test-backup-node) edit)
                         (should (techo-sync-test-said "\\`n\\.org has unsaved edits in a buffer"
                                                       (techo-sync-test-behind :why))))
                ('merge (techo-sync-test-created-with techo-sync-test-fruit)
                        (techo-sync-test-refused-412 techo-sync-test-mine)
                        (funcall edit)
                        (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
                        (should (equal (list (plist-get (techo-sync-test-record) :state)
                                             (techo-sync-test-told "\\`n\\.org: the merge of the \
server's revision 2 waits: n\\.org has unsaved edits in a buffer"))
                                       '(merging 1))))
                ('undo (techo-sync-test-merged t)
                       (funcall edit)
                       (techo-sync-undo-merge "n.org")
                       (should (techo-sync-test-said "\\`n\\.org has unsaved edits in a buffer: \
revert them, then undo\\'" (nth 2 (car techo-sync-log)))))
                ('recovery (techo-sync-test-written-unsynced 'plain)
                           (funcall edit)
                           (techo-sync-test-polled-past-the-page)
                           (should (techo-sync-test-recovery-held
                                    (techo-sync-test-held-edited "alias.org")))))
              (should (equal (list step (techo-sync-test-bytes "n.org")
                                   (with-current-buffer buffer
                                     (list (buffer-string) (buffer-modified-p))))
                             (list step bytes (list (concat bytes "* unsaved\n") t))))
              (should (equal (list step (seq-filter (lambda (url) (string-search "/v1/nodes/" url))
                                                    (techo-sync-test-urls)))
                             (list step nil))))
          (when buffer (techo-sync-test-kill buffer)))))))

(ert-deftest techo-sync-test-an-edited-buffer-through-a-hard-link-holds-its-note ()
  "Unsaved edits in a buffer visiting n.org through a hard link hold its Note.
The buffer is found by the file number its name holds: the Note is
behind for the edits, not for the link, which would block the write
too, and nothing is read or written.  As
`techo-in-hard-linked-buffer-defers'."
  (techo-sync-test-session
    (techo-sync-test-created)
    (add-name-to-file "n.org" "hard.org")
    (let ((bytes (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-edited "hard.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (should (equal (list (techo-sync-test-behind) (techo-sync-test-bytes "n.org")
                                 (with-current-buffer buffer (buffer-modified-p))
                                 techo-sync-test-wire)
                           (list (list :revision 2 :why techo-sync-test-edited-words)
                                 bytes t nil))))
        (techo-sync-test-kill buffer)))))

(defun techo-sync-test-quoted (&optional edit)
  "Visit n.org as `/:NAME', then replace the file by a rename, its bytes the same.
The buffer's recorded file number is then stale.  EDIT non-nil: then
add a line to the buffer, unsaved.  Return the buffer."
  (let ((buffer (find-file-noselect (concat "/:" (expand-file-name "n.org")))))
    (techo-sync-test-renamed-over "n.org" (techo-sync-test-bytes "n.org"))
    (when edit
      ;; Loaded first: its autoload would replace the stub below.
      (load "userlock" nil t)
      (cl-letf (((symbol-function 'ask-user-about-supersession-threat) #'ignore))
        (with-current-buffer buffer
          (save-excursion (goto-char (point-max)) (insert "* unsaved\n")))))
    buffer))

(ert-deftest techo-sync-test-an-edited-buffer-under-a-quoted-name-holds-its-note ()
  "Unsaved edits in a buffer visiting n.org as `/:NAME' hold its Note.
Its file was replaced by a rename since it was visited.  The Note is
behind for the edits, and nothing is read or written.  As
`techo-in-buffer-under-a-quoted-name-is-found'."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let* ((bytes (techo-sync-test-bytes "n.org")) (buffer (techo-sync-test-quoted t)))
      (unwind-protect
          (progn
            (should (equal (with-current-buffer buffer (list (buffer-modified-p) buffer-file-name))
                           (list t (concat "/:" (expand-file-name "n.org")))))
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (should (equal (list (techo-sync-test-behind) (techo-sync-test-bytes "n.org")
                                 techo-sync-test-wire)
                           (list (list :revision 2 :why techo-sync-test-edited-words)
                                 bytes nil))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-buffer-under-a-quoted-name-takes-the-remote-change ()
  "An unmodified buffer visiting n.org as `/:NAME' takes the server's version.
Its name, unquoted, names the file: it is the file's one buffer, not
one under another name.  The buffer and the file take the text, the
buffer not modified and marked saved."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((buffer (techo-sync-test-quoted)))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (with-current-buffer buffer
              (should (equal (techo-sync-test-buffer-state) '(t t nil t nil))))
            (should (equal (list (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                                 (techo-sync-test-behind))
                           '(2 nil))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-remote-buffer-is-not-looked-at ()
  "A buffer that once visited a remote file does not hold a Note, nor signal.
Its name is the Note's, on another host.  The feed writes n.org as a
closed file, and goes on.  As `techo-in-remote-buffer-is-not-looked-at'."
  (require 'tramp)
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((remote (generate-new-buffer "remote.org")))
      (unwind-protect
          (progn
            (with-current-buffer remote
              (setq buffer-file-name (concat "/ssh:nohost.invalid:" (expand-file-name "n.org"))))
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (should (equal (list (techo-sync-test-bytes "n.org")
                                 (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                                 (plist-get (techo-sync-test-record) :intent)
                                 (techo-sync-test-behind) (techo-sync-feed-stop)
                                 (with-current-buffer remote (buffer-string)))
                           (list (string-replace ":END:" ":TECHO_TAGS: []\n:END:"
                                                 (techo-sync-test-text nil "* bread\n"))
                                 2 nil nil nil ""))))
        (with-current-buffer remote (setq buffer-file-name nil))
        (kill-buffer remote)))))

(ert-deftest techo-sync-test-the-buffer-of-a-moved-file-is-not-edited ()
  "A buffer still visiting a Note's old name, the file moved, is left alone.
The file was renamed outside Emacs and saved under its new name, which
the Note's record takes.  The buffer's name names no file now: it is
not the Note's buffer, though it recorded the file's number.  The feed
writes the file under its new name as a closed file; the buffer keeps
its text, unmodified, and no file comes back under the old name.
Production differs from `techo-in-buffer-of-a-moved-file-is-not-edited'
by design: it does not find the buffer, so nothing defers."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let* ((buffer (find-file-noselect "n.org")) (text (with-current-buffer buffer (buffer-string))))
      (unwind-protect
          (progn
            (rename-file "n.org" "moved.org")
            (techo-sync-saved "moved.org")
            (should (equal (plist-get (techo-sync-test-record) :file) (file-truename "moved.org")))
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-page 2 2))
            (techo-sync-test-reply (techo-sync-test-read-answer))
            (should (equal (list (and (string-search "* bread\n" (techo-sync-test-bytes "moved.org")) t)
                                 (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                                 (techo-sync-test-behind) (file-exists-p "n.org")
                                 (with-current-buffer buffer
                                   (list (equal (buffer-string) text) (buffer-modified-p))))
                           '(t 2 nil nil (t nil)))))
        (techo-sync-test-kill buffer)))))

(defun techo-sync-test-recovery-held (words)
  "Return non-nil when recovery held n.org's write in WORDS: its intent kept.
The words are on the intent, said to the person in the intent's words
\(`techo-sync--intent-words'), and nothing says a revision waits for them."
  (let ((record (techo-sync-test-record)))
    (and (equal (plist-get (plist-get record :intent) :held) words)
         (equal (techo-sync-test-logged (regexp-quote words))
                (techo-sync--intent-words record))
         (not (techo-sync-test-said (regexp-quote words) (techo-sync-test-behind :why))))))

(ert-deftest techo-sync-test-recovery-buffer-problem-none-or-each-clean ()
  "No buffer, or buffers each unmodified with the file's text, keep nothing back.
Recovery writes nothing, so what holds a write back does not hold its
acknowledgement: two buffers, one under another name, one read-only,
one not text or read in another coding system while its text is the
file's."
  (should-not (techo-sync-recovery-buffer-problem "/n/n.org" nil "x\n"))
  (should-not (techo-sync-recovery-buffer-problem
               "/n/n.org" (list (techo-sync-test-facts)
                                (techo-sync-test-facts :file "/n/other.org" :read-only t)
                                (techo-sync-test-facts :multibyte nil)
                                (techo-sync-test-facts :other-coding 'iso-latin-1-unix))
               (copy-sequence "x\n"))))

(ert-deftest techo-sync-test-recovery-buffer-problem-unsaved-edits ()
  "A buffer with unsaved edits keeps a write back, whatever its text and its place.
Alone, its text not the file's; the second of two, its text the file's,
an edit undone by hand; after a buffer holding other text: the edits
are named first.  The words name the buffer."
  (dolist (case (list (list (techo-sync-test-facts :modified t :text "y\n"))
                      (list (techo-sync-test-facts)
                            (techo-sync-test-facts :name "alias.org" :modified t))
                      (list (techo-sync-test-facts :text "y\n")
                            (techo-sync-test-facts :name "alias.org" :modified t :text "z\n"))))
    (should (equal (techo-sync-recovery-buffer-problem "/n/n.org" case "x\n")
                   (techo-sync-test-held-edited
                    (plist-get (seq-find (lambda (facts) (plist-get facts :modified)) case)
                               :name))))))

(ert-deftest techo-sync-test-recovery-buffer-problem-other-text ()
  "An unmodified buffer whose text is not the file's keeps a write back.
Alone; the second of two; or the file not readable as text (nil).  The
words name the buffer, and say to revert it."
  (dolist (case (list (list (list (techo-sync-test-facts :text "y\n")) "x\n" "n.org")
                      (list (list (techo-sync-test-facts)
                                  (techo-sync-test-facts :name "alias.org" :text "y\n"))
                            "x\n" "alias.org")
                      (list (list (techo-sync-test-facts)) nil "n.org")))
    (should (equal (techo-sync-recovery-buffer-problem "/n/n.org" (car case) (nth 1 case))
                   (techo-sync-test-held-stale (nth 2 case))))))

(ert-deftest techo-sync-test-recovery-buffer-problem-a-buffer-to-close ()
  "A buffer with other text that reverting would read again so is told to close.
Not text, as the command `find-file-literally' makes one; or read in a coding
system that does not decode UTF-8, named."
  (should (equal (techo-sync-recovery-buffer-problem
                  "/n/n.org" (list (techo-sync-test-facts :multibyte nil :text "y\n")) "x\n")
                 "n.org is open in buffer n.org, which is not text, as `find-file-literally' \
makes one: close it, then poll again"))
  (should (equal (techo-sync-recovery-buffer-problem
                  "/n/n.org"
                  (list (techo-sync-test-facts :other-coding 'iso-latin-1-unix :text "y\n"))
                  "x\n")
                 "n.org is open in buffer n.org, read as iso-latin-1-unix and not as UTF-8: \
close it, then poll again")))

(ert-deftest techo-sync-test-recovery-keeps-the-intent-while-a-buffer-is-stale ()
  "A write whose buffer still holds the file's old text is not acknowledged.
The write's directory sync failed, so the poll's recovery decides it:
the file holds the bytes written, but a buffer, unmodified, holds what
it held before, as when the file was replaced behind it.  Taken, that
buffer's next save would put the old text back as a local edit on the
server's version.  The intent stays, the file and the buffer as they
were, and the person is told why, the buffer named; once the buffer
is reverted, the next poll takes the write.  The server's version, a
merge and an undo alike; and the server's version with the one buffer
visiting the file through a symbolic link."
  (dolist (kind '(plain merge undo link))
    (techo-sync-test-session
      (let* ((before (techo-sync-test-written-unsynced (if (eq kind 'link) 'plain kind)))
             (after (techo-sync-test-bytes "n.org"))
             (buffer (if (eq kind 'link)
                         (progn (make-symbolic-link (expand-file-name "n.org") "alias.org")
                                (techo-sync-test-stale "alias.org" before))
                       (techo-sync-test-stale "n.org" before))))
        (unwind-protect
            (progn
              (techo-sync-test-polled-past-the-page)
              (should (equal (list kind (techo-sync-test-recovery-held
                                         (techo-sync-test-held-stale (buffer-name buffer)))
                                   (techo-sync-test-bytes "n.org")
                                   (with-current-buffer buffer
                                     (list (buffer-string) (buffer-modified-p))))
                             (list kind t after (list before nil))))
              (with-current-buffer buffer (revert-buffer t t t))
              (techo-sync-test-polled-past-the-page)
              (techo-sync-test-acknowledged-as (if (eq kind 'link) 'plain kind)))
          (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-recovery-keeps-the-intent-while-a-buffer-is-edited ()
  "A write whose buffer has unsaved edits is not acknowledged till they go.
The directory sync of the server's version failed, and a buffer then
visited the file and was edited: typed in, or an edit undone by hand,
its text the file's but the buffer modified.  The intent stays, and
the person is told why; reverted, the next poll takes the write."
  (dolist (edit '(typed undone-by-hand))
    (techo-sync-test-session
      (techo-sync-test-written-unsynced 'plain)
      (let ((buffer (find-file-noselect "n.org")))
        (unwind-protect
            (progn
              (with-current-buffer buffer
                (goto-char (point-max))
                (insert "* typed\n")
                (when (eq edit 'undone-by-hand) (delete-char -8)))
              (techo-sync-test-polled-past-the-page)
              (should (equal (list edit (techo-sync-test-recovery-held
                                         (techo-sync-test-held-edited "n.org")))
                             (list edit t)))
              (with-current-buffer buffer (revert-buffer t t t))
              (techo-sync-test-polled-past-the-page)
              (techo-sync-test-acknowledged-as 'plain))
          (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-recovery-checks-every-buffer-on-the-file ()
  "Every buffer on the file is judged at recovery, not the first only.
Of two, the first holds the bytes written, and the second, through a
link and last in the buffer list, still holds the old text: the intent
stays.  Reverted, the next poll takes the write."
  (techo-sync-test-session
    (let* ((before (techo-sync-test-written-unsynced 'plain))
           (first (find-file-noselect "n.org"))
           (second (progn (make-symbolic-link (expand-file-name "n.org") "alias.org")
                          (techo-sync-test-stale "alias.org" before t))))
      (unwind-protect
          (progn
            (bury-buffer second)
            (should (equal (techo-note-buffers "n.org") (list first second)))
            (techo-sync-test-polled-past-the-page)
            (should (techo-sync-test-recovery-held (techo-sync-test-held-stale "alias.org")))
            (with-current-buffer second (revert-buffer t t t))
            (techo-sync-test-polled-past-the-page)
            (techo-sync-test-acknowledged-as 'plain))
        (techo-sync-test-kill first)
        (techo-sync-test-kill second)))))

(ert-deftest techo-sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer ()
  "A buffer that reverting would read the same way is told to close, not revert.
The server's version holds Japanese; its write's directory sync failed.
A buffer visiting the file with the command `find-file-literally', or read as
Latin-1, never holds its text, however often reverted.  The intent
stays, the person told to close the buffer, named; closed, the next
poll takes the write."
  (dolist (how '(literal latin-1))
    (techo-sync-test-session
      (techo-sync-test-written-unsynced 'plain (concat "* pain " (string #x65e5 #x672c) "\n"))
      (let ((buffer (if (eq how 'literal)
                        (find-file-noselect "n.org" nil t)
                      (let ((coding-system-for-read 'iso-latin-1-unix))
                        (find-file-noselect "n.org")))))
        (unwind-protect
            (progn
              (techo-sync-test-polled-past-the-page)
              (should (equal (list how (techo-sync-test-recovery-held
                                        (if (eq how 'literal)
                                            "n.org is open in buffer n.org, which is not text, as \
`find-file-literally' makes one: close it, then poll again"
                                          "n.org is open in buffer n.org, read as \
iso-latin-1-unix and not as UTF-8: close it, then poll again")))
                             (list how t))))
          (techo-sync-test-kill buffer))
        (techo-sync-test-polled-past-the-page)
        (techo-sync-test-acknowledged-as 'plain)))))

(ert-deftest techo-sync-test-a-held-write-names-its-buffer-in-every-command ()
  "A write a buffer holds is named, with its buffer and fix, wherever it is met.
An undo, or a merge, whose directory sync failed; a buffer then holds
what the file held before.  Recovery keeps the intent, and
`techo-sync-behind' and `techo-sync-resume' say the intent's words,
naming the buffer and saying to revert it, not the review's; for the
undo, `techo-sync-resolve' and `techo-sync-undo-merge' too, which
would otherwise send the person to resolve, or say the next poll
decides it.  Nothing is written or sent."
  (dolist (kind '(undo merge))
    (techo-sync-test-session
      (let* ((before (techo-sync-test-written-unsynced kind))
             (buffer (techo-sync-test-stale "n.org" before))
             (bytes (techo-sync-test-bytes "n.org"))
             (said (lambda () (nth 2 (car techo-sync-log)))))
        (unwind-protect
            (progn
              (techo-sync-test-polled-past-the-page)
              (let* ((wire techo-sync-test-wire)
                     (words (techo-sync--intent-words (techo-sync-test-record)))
                     (seen (list (techo-sync-behind "n.org")
                                 (progn (techo-sync-resume "n.org") (funcall said)))))
                (when (eq kind 'undo)
                  (setq seen (append seen
                                     (list (progn (techo-sync-resolve "n.org") (funcall said))
                                           (progn (techo-sync-undo-merge "n.org")
                                                  (funcall said))))))
                (should (equal (list kind (and (techo-sync-test-said
                                                (regexp-quote (techo-sync-test-held-stale "n.org"))
                                                words)
                                               t))
                               (list kind t)))
                (should (equal (list kind seen)
                               (list kind (append (list words (format "n.org waits: %s" words))
                                                  (and (eq kind 'undo) (list words words))))))
                (should (equal (list kind (techo-sync-test-bytes "n.org") techo-sync-test-wire)
                               (list kind bytes wire)))))
          (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-a-held-write-is-told-once-across-polls ()
  "A write a buffer holds is told once, in recovery's words, over many polls.
Of two buffers on the file, the second, through a link, still holds
the old text.  Recovery holds the write at each poll; the Note is not
judged again after it, which would hold it for the two buffers in
other words.  Over three polls one line is told, and
`techo-sync-behind' says recovery's words."
  (techo-sync-test-session
    (let* ((before (techo-sync-test-written-unsynced 'plain))
           (first (find-file-noselect "n.org"))
           (second (progn (make-symbolic-link (expand-file-name "n.org") "alias.org")
                          (techo-sync-test-stale "alias.org" before t)))
           (told (lambda () (seq-filter (lambda (line) (memq (nth 1 line) '(stop wait refused user)))
                                        techo-sync-log))))
      (unwind-protect
          (let ((was (length (funcall told))))
            (bury-buffer second)
            (dotimes (_ 3) (techo-sync-test-polled-past-the-page))
            (let ((words (techo-sync--intent-words (techo-sync-test-record))))
              (should (equal (mapcar (lambda (line) (nth 2 line))
                                     (seq-take (funcall told) (- (length (funcall told)) was)))
                             (list words)))
              (should (equal (techo-sync-behind "n.org") words))
              (should (techo-sync-test-said (regexp-quote (techo-sync-test-held-stale "alias.org"))
                                            words))))
        (techo-sync-test-kill first)
        (techo-sync-test-kill second)))))

(ert-deftest techo-sync-test-a-save-from-a-held-buffer-merges-on-the-old-base ()
  "A save from a buffer that held recovery goes on the old base, and merges.
Why recovery keeps the intent.  The server's version, revision 2,
changed the third line; its write's directory sync failed, and a
buffer still holds the old text, so recovery holds the write.  The
person edits the first line in that buffer and saves, past Emacs's
questions.  That save goes on revision 1, the base the held write did
not move.  The server refuses it, 412, and the head, revision 2, is
read; the merge waits for the write's recovery, which the next poll
drops, the file holding the save; then the merge goes on revision 2,
holding both lines, and the file and the buffer take it."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (let* ((before (techo-sync-test-bytes "n.org"))
           (saved (string-replace "* apples" "* APPLES" before))
           (buffer nil))
      (let ((techo-note-sync-function (lambda (_) (error "A stand-in failure"))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (techo-sync-test-reply (techo-sync-test-answer
                                200 (techo-sync-test-node techo-sync-test-id 2
                                                          `((body . ,techo-sync-test-theirs))))))
      (should (string-suffix-p techo-sync-test-theirs (techo-sync-test-bytes "n.org")))
      (setq buffer (techo-sync-test-stale "n.org" before))
      (unwind-protect
          (progn
            (techo-sync-test-polled-past-the-page)
            (should (techo-sync-test-recovery-held (techo-sync-test-held-stale "n.org")))
            ;; The person's edit and save, past "changed on disk" and "save anyway?".
            (load "userlock" nil t)
            (cl-letf (((symbol-function 'ask-user-about-supersession-threat) #'ignore)
                      ((symbol-function 'yes-or-no-p) (lambda (&rest _) t)))
              (with-current-buffer buffer
                (goto-char (point-min))
                (search-forward "* apples")
                (replace-match "* APPLES" t t)
                (let ((after-save-hook nil) (before-save-hook nil) (make-backup-files nil)
                      (vc-handled-backends nil))
                  (save-buffer))))
            (techo-sync-saved "n.org")
            (should (equal (techo-sync-test-put-of (techo-sync-test-request))
                           (list "\"1\"" techo-sync-test-m0 techo-sync-test-mine)))
            (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
            (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
            (should (equal (list (plist-get (techo-sync-test-record) :state)
                                 (and (plist-get (techo-sync-test-record) :intent) t)
                                 (techo-sync-test-bytes "n.org") (techo-sync-test-puts))
                           (list 'merging t saved nil)))
            (techo-sync-test-polled-past-the-page)
            (should-not (plist-get (techo-sync-test-record) :intent))
            (should (equal (techo-sync-test-put-of (car (car (techo-sync-test-puts))))
                           (list "\"2\"" techo-sync-test-m0 techo-sync-test-both)))
            (should (equal (list (and (string-suffix-p techo-sync-test-both
                                                       (techo-sync-test-bytes "n.org"))
                                      t)
                                 (with-current-buffer buffer
                                   (list (equal (buffer-string) (techo-sync-test-bytes "n.org"))
                                         (buffer-modified-p))))
                           '(t (t nil)))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer ()
  "A held write whose file has again its old bytes is retired, words and all.
An undo whose directory sync failed, held by a buffer that still holds
the merge.  Another program puts the merge back in the file; the next
poll retires the undo's intent: the merge is as it was, out of review,
and `techo-sync-behind' says nothing, of the buffer or else."
  (techo-sync-test-session
    (let* ((before (techo-sync-test-written-unsynced 'undo))
           (buffer (techo-sync-test-stale "n.org" before)))
      (unwind-protect
          (progn
            (techo-sync-test-polled-past-the-page)
            (should (techo-sync-test-recovery-held (techo-sync-test-held-stale "n.org")))
            (techo-sync-test-renamed-over "n.org" before)
            (techo-sync-test-polled-past-the-page)
            (should (equal (list (plist-get (techo-sync-test-record) :intent)
                                 (plist-get (techo-sync-test-record) :review)
                                 (and (plist-get (techo-sync-test-record) :merge) t)
                                 (techo-sync-behind "n.org"))
                           '(nil nil t nil))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo ()
  "Unsaved edits in a buffer under a quoted name are seen though the file is gone.
The buffer visits n.org as `/:NAME' and has an unsaved edit; then the
file is deleted.  With no file there is no file number to find the
buffer by, only its name, unquoted: the undo says to revert the edits,
not that the file cannot be read."
  (techo-sync-test-session
    (techo-sync-test-merged t)
    (let ((buffer (find-file-noselect (concat "/:" (expand-file-name "n.org")))))
      (unwind-protect
          (progn
            (with-current-buffer buffer
              (save-excursion (goto-char (point-max)) (insert "* unsaved\n")))
            (delete-file "n.org")
            (techo-sync-undo-merge "n.org")
            (should (techo-sync-test-said "\\`n\\.org has unsaved edits in a buffer: revert \
them, then undo\\'" (nth 2 (car techo-sync-log)))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-recovery-drops-a-changed-or-gone-file-though-a-buffer-is-stale ()
  "A written intent whose file changed again, or went, is dropped, buffer or none.
The buffers hold only a write whose bytes are in the file: here
another program changed the file after the write, or deleted it, and
a buffer still holds what it held before the write.  The intent is
dropped, and the file named, as with no buffer."
  (dolist (how '(changed gone))
    (techo-sync-test-session
      (let* ((before (techo-sync-test-written-unsynced 'plain))
             (buffer (techo-sync-test-stale "n.org" before)))
        (unwind-protect
            (progn
              (if (eq how 'gone)
                  (delete-file "n.org")
                (techo-sync-test-renamed-over "n.org" (techo-sync-test-text nil "* theirs\n")))
              (techo-sync-test-polled-past-the-page)
              (should (equal (list how (plist-get (techo-sync-test-record) :intent)
                                   (and (techo-sync-test-logged "\\`n\\.org changed after Techo \
began to write the server's version into it: that write is dropped\\'")
                                        t))
                             (list how nil t))))
          (techo-sync-test-kill buffer))))))

(ert-deftest techo-sync-test-recovery-keeps-the-intent-while-an-auto-save-file-is-newer ()
  "A written intent is not taken while the file's auto-save file is newer than it.
That is a buffer's unsaved edits, Emacs killed: `recover-file' and a
save would put them back over what was written.  No buffer is open.
The intent stays, the person told why, as a write is (J10); once the
auto-save file is deleted, the next poll takes the write."
  (techo-sync-test-session
    (techo-sync-test-written-unsynced 'plain)
    (write-region "unsaved\n" nil "#n.org#" nil 'silent)
    (set-file-times "#n.org#" (time-add nil 10))
    (techo-sync-test-polled-past-the-page)
    (should (techo-sync-test-recovery-held
             (format "n.org has unsaved work in its auto-save file, %s: recover it with M-x \
recover-file, or delete the auto-save file, then poll again"
                     (abbreviate-file-name (expand-file-name "#n.org#")))))
    (delete-file "#n.org#")
    (techo-sync-test-polled-past-the-page)
    (techo-sync-test-acknowledged-as 'plain)))

;;;; The client backs off as a whole (M2c2)

(defconst techo-sync-test-real-float-time (symbol-function 'float-time)
  "The real `float-time': a spec's clock still reads a time it is given with it.")

(defvar techo-sync-test-now 1000.0
  "What `float-time' says in a spec of the wait (`techo-sync-test-down').")

(defvar techo-sync-test-jitter 0
  "The jitter the shell draws in a spec of the wait (`techo-sync-test-down').")

(defvar techo-sync-test-armed nil
  "The wait's last arming in a spec: (TIMER CLOCK REAL).
CLOCK is what the spec's clock said then, REAL the real time.")

(defun techo-sync-test--armed (&rest _)
  "Keep the wait's arming in `techo-sync-test-armed', as advice after it."
  (setq techo-sync-test-armed (list techo-sync--down-timer techo-sync-test-now
                                    (funcall techo-sync-test-real-float-time))))

(defmacro techo-sync-test-down (&rest body)
  "Run BODY in a session whose client-wide wait is on, on a clock of its own.
`techo-sync-backoff' is 1 s and `techo-sync-backoff-most' 300 s, and
the jitter is `techo-sync-test-jitter', 0 unless BODY binds it.
`float-time' says `techo-sync-test-now', 1000 at the start, which only
BODY moves: `techo-sync-test-wait-out' runs the wait's timer at its
end.  No real time is waited.  A command that waits for its answer
must not run here: its deadline would never come."
  (declare (indent 0) (debug t))
  `(techo-sync-test-session
     (let ((techo-sync-backoff 1) (techo-sync-backoff-most 300) (techo-sync-test-now 1000.0)
           (techo-sync-test-jitter 0) (techo-sync-test-armed nil))
       (advice-add 'techo-sync--down-arm :after #'techo-sync-test--armed)
       (unwind-protect
           (cl-letf (((symbol-function 'float-time)
                      (lambda (&optional time)
                        (if time (funcall techo-sync-test-real-float-time time)
                          techo-sync-test-now)))
                     ((symbol-function 'techo-sync--jitter) (lambda () techo-sync-test-jitter)))
             ,@body)
         (advice-remove 'techo-sync--down-arm #'techo-sync-test--armed)))))

(defun techo-sync-test-wait-out ()
  "Move the clock to the client-wide wait's end, and call its timer's function.
Fail unless that timer is the last one armed, armed to pump, and due
when the wait ends: as long after its arming, in real time, as the
spec's clock then was from the end."
  (let ((timer techo-sync--down-timer) (until (plist-get techo-sync--down :until)))
    (should (memq timer timer-list))
    (should (eq (timer--function timer) #'techo-sync--pump-timer))
    (should (eq timer (car techo-sync-test-armed)))
    (let ((due (funcall techo-sync-test-real-float-time (timer--time timer)))
          (expected (+ (nth 2 techo-sync-test-armed) (- until (nth 1 techo-sync-test-armed)))))
      (should (< (abs (- due expected)) 0.1)))
    (setq techo-sync-test-now (max techo-sync-test-now until))
    (cancel-timer timer)
    (apply (timer--function timer) (timer--args timer))))

(defmacro techo-sync-test-down-real (&rest body)
  "Run BODY in a session whose client-wide wait is on, on the real clock.
For a command that waits for its answer, a login or a keys listing:
on a stopped clock its deadline never comes.  The first wait is a
minute, so no wait BODY starts ends while it runs.  A login's key goes
to an auth-source file of the spec's own."
  (declare (indent 0) (debug t))
  `(techo-sync-test-session
     (let ((techo-sync-backoff 60) (techo-sync-backoff-most 300)
           (auth-sources (list (expand-file-name "authinfo")))
           (auth-source-save-behavior t))
       ,@body)))

(defconst techo-sync-test-k2 "0193a5c0-8000-7000-8000-000000000002"
  "The ID of the key a login in a spec of the wait makes.")

(defun techo-sync-test-log-in ()
  "Log in with a password, from a script: the login, then the account.
The cursor is kept, so the feed's end is not asked.  Fail unless the
session signs in."
  (let ((techo-sync-test-script (seq-take (techo-sync-test-login-script
                                           techo-sync-test-k2 techo-sync-test-key)
                                          2)))
    (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))))

(defun techo-sync-test-unavailable (&optional seconds)
  "Return a 503 `unavailable', with a `Retry-After' of SECONDS when given."
  (apply #'techo-sync-test-answer 503 '((code . "unavailable")) nil
         (and seconds (list (cons "retry-after" (number-to-string seconds))))))

(defun techo-sync-test-probe (answer)
  "Answer the probe, the oldest request on the wire, with ANSWER; return it.
Fail unless it is the probe: the feed's end, `latest', sent as one."
  (should (eq (plist-get techo-sync--out :kind) 'probe))
  (let ((probe (techo-sync-test-reply answer)))
    (should (equal (list (plist-get probe :method) (plist-get probe :url))
                   (list "GET" techo-sync-test-latest)))
    probe))

(defun techo-sync-test-probe-answer (&optional mark)
  "Return the feed's end, `latest', showing MARK, the one synced to by default."
  (techo-sync-test-marked (or mark techo-sync-test-m0)
                          (techo-sync-test-answer 200 '((cursor . "z") (seq . 7)))))

(defun techo-sync-test-applied (body)
  "Answer the oldest request, a PUT, with revision 2 of the Note, holding BODY."
  (let ((put (techo-sync-test-reply
              (techo-sync-test-echoed 200 (techo-sync-test-node techo-sync-test-id 2
                                                                `((body . ,body)))))))
    (should (equal (plist-get put :method) "PUT"))
    put))

(defun techo-sync-test-lines-shown ()
  "Return the lines shown to the person, newest first."
  (mapcar (lambda (l) (nth 2 l))
          (seq-filter (lambda (l) (memq (nth 1 l) '(stop wait refused user)))
                      techo-sync-log)))

(defun techo-sync-test-till (until)
  "Return the clock time UNTIL, a number of seconds, as the wait's words say it."
  (format-time-string "%T" until))

(ert-deftest techo-sync-test-failure-classes ()
  "The server fails when it answers any 5xx or a 429, or not at all.
No answer is any transport error but the client's own refusal to send,
which never reached the server.  No other answer is a failure."
  (should (equal (mapcar #'techo-sync-failure
                         (list (techo-sync-test-answer 500 '((code . "internal")))
                               (techo-sync-test-answer 502)
                               (techo-sync-test-unavailable 5)
                               (techo-sync-test-answer 504 '((code . "timeout")))
                               (techo-sync-test-answer 599)
                               (techo-sync-test-answer 429 '((code . "rate_limited")))))
                 '("the server answered 500 internal" "the server answered 502"
                   "the server answered 503 unavailable" "the server answered 504 timeout"
                   "the server answered 599" "the server answered 429 rate_limited")))
  (should (equal (mapcar #'techo-sync-failure
                         '((:error timeout) (:error no-answer :detail "connection refused")
                           (:error curl :detail "Failed to connect") (:error not-sent)
                           (:error malformed)))
                 '("no answer from the server (timeout)"
                   "no answer from the server (no-answer: connection refused)"
                   "no answer from the server (curl: Failed to connect)"
                   "no answer from the server (not-sent)"
                   "no answer from the server (malformed)")))
  (should-not (techo-sync-failure '(:error refused :detail "the URL is not ASCII")))
  (dolist (status '(200 201 204 400 401 403 404 409 410 412 413 415 428 499 600))
    (should-not (techo-sync-failure (techo-sync-test-answer status '((code . "x")))))))

(ert-deftest techo-sync-test-down-after-doubles-to-its-most ()
  "Each failure doubles the client's own wait, up to `techo-sync-backoff-most'.
The first is `techo-sync-backoff'.  The jitter makes it from 1 to 1.25
times as long, never past the most, and no count of failures
overflows it.  No `Retry-After': no floor."
  (let ((techo-sync-backoff 1) (techo-sync-backoff-most 300) (down nil) (waits nil)
        (answer (techo-sync-test-answer 500 '((code . "internal")))))
    (cl-flet ((until (down) (float (plist-get down :until))))
      (dotimes (_ 11)
        (setq down (techo-sync-down-after down answer 1000 0))
        (push (- (until down) 1000) waits))
      (should (equal (nreverse waits) '(1.0 2.0 4.0 8.0 16.0 32.0 64.0 128.0 256.0 300.0 300.0)))
      (should (equal (list (plist-get down :fails) (plist-get down :floor) (plist-get down :why))
                     '(11 nil "the server answered 500 internal")))
      (should (= (until (techo-sync-down-after nil answer 1000 1)) 1001.25))
      (should (= (until (techo-sync-down-after '(:fails 3) answer 1000 0.5)) 1009))
      (should (= (until (techo-sync-down-after '(:fails 8) answer 1000 1)) 1300))
      (should (equal (condition-case nil (until (techo-sync-down-after '(:fails 100000)
                                                                     answer 1000 0))
                       (overflow-error 'overflowed))
                     1300.0)))))

(ert-deftest techo-sync-test-down-after-takes-retry-after-as-a-floor ()
  "A `Retry-After' of whole seconds is a floor on the client's own wait.
The longer wins: the server's 5 s over the client's first 1 s, the
client's 8 s over the server's 1 s.  When it passes is kept, and the
words say what the server asked for.  A 429's counts as a 503's."
  (let ((techo-sync-backoff 1) (techo-sync-backoff-most 300))
    (let ((down (techo-sync-down-after nil (techo-sync-test-unavailable 5) 1000 0)))
      (should (equal (list (float (plist-get down :until)) (float (plist-get down :floor))
                           (plist-get down :why))
                     '(1005.0 1005.0
                              "the server answered 503 unavailable and asked Techo to wait 5 s"))))
    (let ((down (techo-sync-down-after '(:fails 3) (techo-sync-test-unavailable 1) 1000 0)))
      (should (equal (list (float (plist-get down :until)) (float (plist-get down :floor)))
                     '(1008.0 1001.0))))
    ;; Jittered as the client's own wait is, so clients told the same do
    ;; not all come back at once.
    (let ((down (techo-sync-down-after nil (techo-sync-test-unavailable 8) 1000 1)))
      (should (equal (list (float (plist-get down :until)) (float (plist-get down :floor))
                           (plist-get down :why))
                     '(1010.0 1010.0
                              "the server answered 503 unavailable and asked Techo to wait 8 s"))))
    (should (= (plist-get (techo-sync-down-after
                           nil (techo-sync-test-answer 429 '((code . "rate_limited")) nil
                                                       '("retry-after" . "30"))
                           1000 0)
                          :until)
               1030))))

(ert-deftest techo-sync-test-down-after-caps-retry-after-and-ignores-a-date ()
  "A `Retry-After' past 900 s is 900 s, jittered or not; a date is none.
So is anything but whole seconds.  With none, the client's own wait
holds, and there is no floor."
  (let ((techo-sync-backoff 1) (techo-sync-backoff-most 300))
    (dolist (jitter '(0 1))
      (let ((down (techo-sync-down-after nil (techo-sync-test-unavailable 86400) 1000 jitter)))
        (should (equal (list jitter (float (plist-get down :until)) (float (plist-get down :floor)))
                       (list jitter 1900.0 1900.0)))))
    (dolist (value '("Wed, 21 Oct 2026 07:28:00 GMT" "0" "1.5" "-5" "soon" ""))
      (let ((down (techo-sync-down-after
                   nil (techo-sync-test-answer 503 nil nil (cons "retry-after" value)) 1000 0)))
        (should (equal (list value (float (plist-get down :until)) (plist-get down :floor)
                             (plist-get down :why))
                       (list value 1001.0 nil "the server answered 503")))))))

(ert-deftest techo-sync-test-the-wait-in-words ()
  "The wait runs till its end; once a probe was answered it holds nothing back.
Its words say why and till when, then that the server is tried again."
  (let ((down '(:fails 1 :until 1005 :floor 1005
                       :why "the server answered 503 unavailable and asked Techo to wait 5 s")))
    (should (equal (list (techo-sync-down-p down 1004.9) (techo-sync-down-p down 1005)
                         (techo-sync-down-p '(:fails 2 :until nil) 1000)
                         (techo-sync-down-p nil 1000))
                   '(t nil nil nil)))
    (should (equal (techo-sync-down-words down 1000)
                   (format "the server answered 503 unavailable and asked Techo to wait 5 s: \
nothing is sent till %s, then one request tries the server again" (techo-sync-test-till 1005))))
    (should (equal (techo-sync-down-words down 1005)
                   "the server answered 503 unavailable and asked Techo to wait 5 s: one \
request tries the server again now"))
    (should-not (techo-sync-down-words '(:fails 2 :until nil :why "x") 1000))))

(ert-deftest techo-sync-test-the-jitter-is-a-fraction ()
  "The jitter the shell draws is a fraction from 0 to 1, and not always the same."
  (let ((draws (cl-loop repeat 300 collect (techo-sync--jitter))))
    (should (cl-every (lambda (j) (and (floatp j) (<= 0 j 1))) draws))
    (should (< 10 (length (delete-dups (copy-sequence draws)))))))

(ert-deftest techo-sync-test-a-503-holds-every-request-till-its-wait-ends ()
  "While the client-wide wait is on nothing is sent; the work owed keeps it busy.
n.org's PUT is answered 503: its resend is owed, and waits; o.org's
save waits too; a pump before the wait's end sends nothing.  At its end
the timer sends the probe alone; answered, n.org's PUT goes again,
then o.org's."
  (techo-sync-test-down
    (techo-sync-test-two-notes)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should (equal (list techo-sync-test-wire (plist-get (techo-sync-test-record) :owed)
                         (techo-sync-busy-p) (float (plist-get techo-sync--down :until)))
                   '(nil put t 1001.0)))
    (techo-sync-test-save (concat (techo-sync-test-other-text) "* two\n") "o/o.org")
    (setq techo-sync-test-now 1000.9)
    (techo-sync--pump-timer)
    (should (equal (list techo-sync-test-wire (techo-sync-busy-p)) '(nil t)))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-applied "* one\n")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))))

(ert-deftest techo-sync-test-a-failed-probe-doubles-the-wait ()
  "Each failed probe makes the wait twice as long; no answer to it does too.
A floor the server gives holds.  The probe is the feed's end, `latest',
and spends no Note's budget."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (let ((sends (plist-get (techo-sync-test-record) :sends)) (waits nil))
      (dolist (answer (list (techo-sync-test-unavailable) '(:error timeout)
                            (techo-sync-test-unavailable 30)
                            (techo-sync-test-answer 500 '((code . "internal")))))
        (techo-sync-test-wait-out)
        (techo-sync-test-probe answer)
        (should-not techo-sync-test-wire)
        (push (- (plist-get techo-sync--down :until) techo-sync-test-now) waits))
      (should (equal (mapcar #'float (nreverse waits)) '(2.0 4.0 30.0 16.0)))
      (should (equal (list (plist-get techo-sync--down :fails)
                           (plist-get (techo-sync-test-record) :sends))
                     (list 5 sends))))))

(ert-deftest techo-sync-test-an-outage-costs-a-note-one-request ()
  "Through an outage a Note spends one request of its budget, not four.
Its PUT is answered 503; four probes fail; the fifth is answered; the
PUT goes again, its second request, and lands.  It never stalls."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (dotimes (_ 4)
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-unavailable))
      (should-not techo-sync-test-wire))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (list (plist-get (techo-sync-test-record) :sends) (techo-sync-test-urls))
                   (list 2 (list (techo-sync-test-node-url)))))
    (techo-sync-test-applied "* one\n")
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           techo-sync--down techo-sync-test-wire)
                     '(idle nil nil nil))))))

(ert-deftest techo-sync-test-a-sync-due-waits-out-an-outage-without-stalling ()
  "A sync due waits out an outage, its read counted once, and never stalls.
Its read's 503 starts the wait; five probes fail; once one is answered
its read goes again, its second, and decides."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1 (techo-sync-test-echoed 412 '((code . "restored")))))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (dotimes (_ 5)
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-unavailable)))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer techo-sync-test-m1))
    (should (equal (list (techo-sync-test-urls) (plist-get techo-sync--out :kind)
                         (techo-sync-test-sync :stalled) (techo-sync-test-sync :sends))
                   (list (list techo-sync-test-latest) nil nil 2)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (list (techo-sync-test-sync :suspect) (techo-sync-test-sync :synced))
                   (list nil techo-sync-test-m1)))))

(ert-deftest techo-sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing ()
  "While a sync is due, a probe's 200 changes neither the sync nor the Note.
Its mark, the one synced to, the one the sync is due for, or another,
goes through the client's sync as any answer's; the sync, due, stays as
it was.  The pump is held while the probe is answered, to see the
state before it runs: then the sync's own read goes, to decide."
  (dolist (mark (list techo-sync-test-m0 techo-sync-test-m1 "00000000000000a2"))
    (techo-sync-test-down
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1 (techo-sync-test-echoed 412 '((code . "restored")))))
      (techo-sync-test-reply (techo-sync-test-unavailable))
      (techo-sync-test-wait-out)
      (let ((sync (techo-store-sync techo-sync--store)) (record (techo-sync-test-record)))
        (setq techo-sync-log nil)
        (let ((techo-sync--hold t))
          (techo-sync-test-probe (techo-sync-test-probe-answer mark)))
        ;; The sync's table took it, as any answer, and kept its state.
        (should (techo-sync-test-logged "\\`the sync: due, answer .* -> due nil\\'"))
        (should (equal (list mark (techo-store-sync techo-sync--store) (techo-sync-test-record)
                             techo-sync-test-wire)
                       (list mark sync record nil)))
        (techo-sync--pump)
        (should (equal (list (techo-sync-test-urls) (plist-get techo-sync--out :kind)
                             (techo-sync-test-sync :sends))
                       (list (list techo-sync-test-latest) nil 2)))))))

(ert-deftest techo-sync-test-a-probe-showing-another-mark-brings-a-sync ()
  "A probe's answer goes through the client's sync as any answer's does.
Showing another mark than the one synced to, it brings a sync: the next
request is the sync's own read, and the PUT stays owed."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer techo-sync-test-m1))
    (should (equal (list (techo-sync-test-sync :suspect) (techo-sync-test-urls)
                         (plist-get techo-sync--out :kind)
                         (plist-get (techo-sync-test-record) :owed))
                   (list techo-sync-test-m1 (list techo-sync-test-latest) nil 'put)))))

(ert-deftest techo-sync-test-reads-but-not-writes-still-doubles ()
  "A probe answered ends the wait, but its failures stay counted.
Only a real request answered sets them back: a server that answers
reads but fails writes still doubles its waits.  Once one is answered,
the next failure starts again at the first wait."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (list (plist-get techo-sync--down :fails) (plist-get techo-sync--down :until)
                         (techo-sync-down))
                   '(1 nil nil)))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should (= (- (plist-get techo-sync--down :until) techo-sync-test-now) 2))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-applied "* one\n")
    (should-not techo-sync--down)
    (techo-sync-test-save (techo-sync-test-text nil "* two\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should (= (- (plist-get techo-sync--down :until) techo-sync-test-now) 1))))

(ert-deftest techo-sync-test-a-login-s-503-holds-nothing-back ()
  "A command's answers neither start the client-wide wait nor wait for it.
A login answered 503 starts none.  During a wait a keys listing goes at
once, and its 500 leaves the wait as it was.  On the real clock
\(`techo-sync-test-down-real')."
  (techo-sync-test-down-real
    (setq techo-sync--key nil techo-sync--key-server nil)
    (let ((techo-sync-test-script (list (lambda (_) (techo-sync-test-unavailable 5)))))
      (should (eq (techo-sync-login "ada@example.com" "pass word") 'unavailable))
      (should-not techo-sync--down))
    (techo-sync-test-key-again)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (let ((down techo-sync--down)
          (techo-sync-test-script
           (list (lambda (_) (techo-sync-test-answer 500 '((code . "internal")))))))
      (should (eq (techo-sync-keys) 'failed))
      (should (equal (list (car (last (techo-sync-test-paths))) techo-sync--down)
                     (list "/v1/keys" down))))))

(ert-deftest techo-sync-test-a-502-or-429-to-a-head-read-is-a-fault ()
  "Any 5xx or a 429 to a node read or a lookup is a fault: asked again.
Neither stops the Note any more.  A held write's node read answered 502
is read again."
  (dolist (kind '(get lookup))
    (should (equal (mapcar (lambda (status)
                             (techo-sync-answer-event 'upload kind (techo-sync-test-answer status)))
                           '(500 502 503 504 429))
                   '(fault fault fault fault fault))))
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1 (techo-sync-test-echoed 412 '((code . "restored")))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-reply (techo-sync-test-answer 502 '((code . "bad_gateway"))))
    (should (equal (list (techo-sync-test-urls) (plist-get (techo-sync-test-record) :stopped)
                         (plist-get (techo-sync-test-record) :held))
                   (list (list (techo-sync-test-node-url)) nil t)))))

(ert-deftest techo-sync-test-a-page-s-5xx-pauses-the-feed ()
  "Any 5xx or a 429 to a page pauses the feed, as no answer does; it does not stop.
The cursor stays, no Note is behind, one line says to poll again, and
the next poll asks the same page."
  (dolist (page (list (techo-sync-test-answer 500 '((code . "internal")))
                      (techo-sync-test-answer 502)
                      (techo-sync-test-unavailable 5)
                      (techo-sync-test-answer 429 '((code . "rate_limited")))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-poll)
      (techo-sync-test-reply page)
      (should (equal (list (plist-get page :status) (techo-sync-feed-stop)
                           (techo-sync-field :cursor) techo-sync-test-wire
                           (techo-sync-test-behind) (techo-sync-busy-p))
                     (list (plist-get page :status) nil "c0" nil nil nil)))
      (should (= 1 (techo-sync-test-told
                    (format "\\`the feed's page: the server answered %d.*; poll again later\\'"
                            (plist-get page :status)))))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0")))))))

(ert-deftest techo-sync-test-the-wait-is-said-once-and-its-end ()
  "One line when the wait starts, saying why and till when; one when it ends.
A failed probe and an answered one say nothing more; the end is said
once a real request is answered.  For a 503 with `Retry-After', a 500,
and no answer at all.  `techo-sync-down' says the wait while it holds
anything back."
  (dolist (case (list (list (techo-sync-test-unavailable 5) 5
                            "the server answered 503 unavailable and asked Techo to wait 5 s")
                      (list (techo-sync-test-answer 500 '((code . "internal"))) 1
                            "the server answered 500 internal")
                      (list '(:error timeout) 1 "no answer from the server (timeout)")))
    (techo-sync-test-down
      (techo-sync-test-created)
      (setq techo-sync-log nil)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (car case))
      (let ((words (format "%s: nothing is sent till %s, then one request tries the server again"
                           (nth 2 case) (techo-sync-test-till (+ 1000 (nth 1 case))))))
        (should (equal (list (techo-sync-down) (techo-sync-test-lines-shown))
                       (list words (list (concat words ".  Edits are kept"))))))
      (techo-sync-test-wait-out)
      (should (equal (techo-sync-down)
                     (concat (nth 2 case) ": one request tries the server again now")))
      (techo-sync-test-probe (car case))
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-probe-answer))
      (should (equal (list (techo-sync-down) (length (techo-sync-test-lines-shown))) '(nil 1)))
      (techo-sync-test-applied "* one\n")
      (should (equal (techo-sync-test-lines-shown)
                     (list "the server answers again: syncing goes on"
                           (concat (nth 2 case) ": nothing is sent till "
                                   (techo-sync-test-till (+ 1000 (nth 1 case)))
                                   ", then one request tries the server again.  Edits are kept")))))))

(ert-deftest techo-sync-test-the-wait-ends-with-the-session ()
  "Closing the session, or logging out, ends the client-wide wait and its timer.
It is in memory only: a new session starts with none."
  (dolist (end (list #'techo-sync--close #'techo-sync-logout))
    (techo-sync-test-down
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-unavailable))
      (let ((timer techo-sync--down-timer))
        (should (and techo-sync--down (memq timer timer-list)))
        (funcall end)
        (should (equal (list end techo-sync--down techo-sync--down-timer
                             (and (memq timer timer-list) t))
                       (list end nil nil nil)))))))

(ert-deftest techo-sync-test-a-command-during-the-wait ()
  "A command the person runs during the wait tries the server at once: one probe.
Poll, push, resume and resolve do so.  Its failure is said, with the
next wait.  While the `Retry-After' the server gave still runs, nothing
is sent, and the person is told till when; once it has passed, before
the client's own wait ends, the command's probe goes."
  (dolist (command (list #'techo-sync-poll #'techo-sync-push
                         (lambda () (techo-sync-resume "n.org"))
                         (lambda () (techo-sync-resolve "n.org"))))
    (techo-sync-test-down
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (setq techo-sync-log nil techo-sync-test-now 1000.5)
      (let ((timer techo-sync--down-timer))
        (funcall command)
        (should-not (memq timer timer-list)))
      ;; Its own pump sent the probe, or the wait's timer, armed for now, does.
      (unless techo-sync-test-wire (techo-sync-test-wait-out))
      (should (equal (list techo-sync-test-now (techo-sync-test-urls))
                     (list 1000.5 (list techo-sync-test-latest))))
      (techo-sync-test-probe (techo-sync-test-answer 500 '((code . "internal"))))
      (should (equal (car (techo-sync-test-lines-shown))
                     (format "the server answered 500 internal: nothing is sent till %s, \
then one request tries the server again" (techo-sync-test-till 1002.5))))))
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable 5))
    (setq techo-sync-log nil techo-sync-test-now 1003)
    (techo-sync-poll)
    (should-not techo-sync-test-wire)
    (should (equal (techo-sync-test-lines-shown)
                   (list (format "the server answered 503 unavailable and asked Techo to wait 5 s: \
nothing is sent till %s; after that, a command tries the server at once"
                                 (techo-sync-test-till 1005)))))
    ;; A probe at the wait's end: the server asks for 1 s, the client's own wait is 2 s.
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-unavailable 1))
    (should (equal (list (float (plist-get techo-sync--down :floor))
                         (float (plist-get techo-sync--down :until)))
                   '(1006.0 1007.0)))
    (setq techo-sync-test-now 1006.5)
    (techo-sync-push)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

;;;; The client backs off as a whole: the review's round (M2c2)

(ert-deftest techo-sync-test-the-wait-is-never-shorter-than-a-second ()
  "However the options are set, the wait is a positive number of seconds.
A first wait that is not positive counts as 1 s, and still doubles; a
most that is not positive counts as the first wait.  With a first wait
of 0, two failed probes still leave the next wait in the future: no
probe goes at network speed."
  (let ((answer (techo-sync-test-answer 500 '((code . "internal")))))
    (cl-flet ((waits (first most n)
                (let ((techo-sync-backoff first) (techo-sync-backoff-most most) (down nil) (waits nil))
                  (dotimes (_ n (mapcar #'float (nreverse waits)))
                    (setq down (techo-sync-down-after down answer 1000 0))
                    (push (- (plist-get down :until) 1000) waits)))))
      (should (equal (list (waits 0 300 3) (waits -1 300 3) (waits 1 0 3) (waits 2 -5 3)
                           (waits 0 0 3))
                     '((1.0 2.0 4.0) (1.0 2.0 4.0) (1.0 1.0 1.0) (2.0 2.0 2.0) (1.0 1.0 1.0))))))
  (techo-sync-test-down
    (setq techo-sync-backoff 0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (dotimes (_ 2)
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-unavailable)))
    (should (equal (list (- (plist-get techo-sync--down :until) techo-sync-test-now)
                         techo-sync-test-wire)
                   '(4.0 nil)))))

(ert-deftest techo-sync-test-the-shell-draws-the-jitter ()
  "The wait the shell keeps is stretched by the jitter it draws.
At the most, 1.25 times as long."
  (techo-sync-test-down
    (setq techo-sync-test-jitter 1)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (should (= (- (plist-get techo-sync--down :until) techo-sync-test-now) 1.25))))

(ert-deftest techo-sync-test-the-wait-signed-out-waits-for-a-login ()
  "Signed out, the wait's words say the server is tried after a login.
Nothing is sent before one, whenever the wait ends."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (setq techo-sync--key nil)
    (dolist (now '(1000.5 1002))
      (setq techo-sync-test-now now)
      (should (equal (techo-sync-down)
                     "the server answered 500 internal: the server is tried again after you \
log in")))))

(ert-deftest techo-sync-test-a-command-during-the-server-s-wait-is-told-its-end ()
  "During the `Retry-After' the server gave, a command is told when that ends.
Not the client's own longer wait: once the server's has passed, a
command tries the server at once."
  (techo-sync-test-down
    (setq techo-sync-backoff 10)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable 5))
    (should (equal (list (float (plist-get techo-sync--down :floor))
                         (float (plist-get techo-sync--down :until)))
                   '(1005.0 1010.0)))
    (setq techo-sync-log nil techo-sync-test-now 1003)
    (techo-sync-poll)
    (should (equal (list techo-sync-test-wire (techo-sync-test-lines-shown))
                   (list nil (list (format "the server answered 503 unavailable and asked Techo \
to wait 5 s: nothing is sent till %s; after that, a command tries the server at once"
                                           (techo-sync-test-till 1005))))))
    (setq techo-sync-test-now 1006)
    (techo-sync-push)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-401-or-a-refusal-says-no-end ()
  "The end of the wait is said only when the server answers a real request.
Not after a 401: the key is gone, and the wait with it, unsaid.  Not
after an answer the client refused to send, which tells nothing of
the server: a refused probe waits again as long, and a refused PUT
leaves the wait's count as it was."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should (equal (list techo-sync--key techo-sync--down
                         (techo-sync-test-logged "the server answers again"))
                   '(nil nil nil))))
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe '(:error refused :detail "the URL is not ASCII"))
    (should (equal (list (plist-get techo-sync--down :fails)
                         (let ((until (plist-get techo-sync--down :until)))
                           (and until (- until techo-sync-test-now)))
                         techo-sync-test-wire (techo-sync-test-logged "the server answers again"))
                   '(1 1.0 nil nil)))
    (techo-sync-test-wait-out)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest))))
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-reply '(:error refused :detail "the body is not UTF-8 bytes"))
    (should (equal (list (plist-get techo-sync--down :fails) (plist-get techo-sync--down :until)
                         (techo-sync-test-logged "the server answers again"))
                   '(1 nil nil)))))

(ert-deftest techo-sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again ()
  "A page's 5xx starts the wait and pauses the feed: nothing more goes.
At the wait's end the probe goes alone.  Answered, the page the feed
still wants goes again at once, not at the next poll (M2c3); answered
too, with nothing owed and nothing due, the wait ends, and the person
is told."
  (techo-sync-test-down
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (should (equal (list (and techo-sync--down t) techo-sync-test-wire (techo-sync-feed-stop)
                         (techo-sync-field :cursor))
                   '(t nil nil "c0")))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))
    (techo-sync-test-reply (techo-sync-test-empty-page 0))
    (should (equal (list techo-sync-test-wire techo-sync--down (car (techo-sync-test-lines-shown)))
                   '(nil nil "the server answers again: syncing goes on")))))

(ert-deftest techo-sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe ()
  "A catch-up read's 5xx starts the wait; the page it would ask next waits too.
The Note stays behind; once the probe is answered the page is asked.
One line is said, the wait's: not also the read's own (M2c3)."
  (techo-sync-test-down
    (techo-sync-test-two-notes)
    (let ((n (techo-sync-test-edited "n.org")) (o (techo-sync-test-edited "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (techo-sync-test-kill n)
        (techo-sync-test-kill o)))
    (let ((behind (techo-sync-test-behind)))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (should (equal (list techo-sync-test-wire (techo-sync-test-behind) (and techo-sync--down t)
                           (techo-sync-busy-p) (length (techo-sync-test-lines-shown)))
                     (list nil behind t t 1)))
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-probe-answer))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2")))))))

(ert-deftest techo-sync-test-a-poll-during-the-wait-probes-then-asks-the-page ()
  "A poll during the wait sends the probe at once; answered, the page goes.
While the server's `Retry-After' runs, a poll sends nothing and says
till when."
  (techo-sync-test-down
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (setq techo-sync-test-now 1000.5)
    (techo-sync-poll)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0")))))
  (techo-sync-test-down
    (techo-sync-test-two-notes)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-unavailable 30))
    (setq techo-sync-log nil techo-sync-test-now 1005)
    (techo-sync-poll)
    (should (equal (list techo-sync-test-wire (techo-sync-test-lines-shown))
                   (list nil (list (format "the server answered 503 unavailable and asked Techo \
to wait 30 s: nothing is sent till %s; after that, a command tries the server at once"
                                           (techo-sync-test-till 1030))))))))

(ert-deftest techo-sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s ()
  "A lost create goes again once its own wait and the client's are over.
With its one request ID.  Its own ends at 1001, the client's, a probe
failed, at 1003: it goes after that probe is answered.  Or a push
probes at 1000.5: answered, with nothing to send yet, the client's
wait ends; the create goes at 1001, when its own does."
  (techo-sync-test-down
    (techo-sync-test-save (techo-sync-test-text))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")))
      (techo-sync-test-reply '(:error timeout))
      (should (equal (list (float (plist-get (techo-sync-test-record) :retry-at))
                           (float (plist-get techo-sync--down :until)))
                     '(1001.0 1001.0)))
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-unavailable))
      (setq techo-sync-test-now 1002)
      (techo-sync--pump-timer)
      (should-not techo-sync-test-wire)
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-probe-answer))
      (should (equal (list (plist-get (techo-sync-test-request) :method)
                           (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id"))
                     (list "PUT" rid)))))
  (techo-sync-test-down
    (techo-sync-test-save (techo-sync-test-text))
    (let ((rid (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id")))
      (techo-sync-test-reply '(:error timeout))
      (setq techo-sync-test-now 1000.5)
      (techo-sync-push)
      (techo-sync-test-probe (techo-sync-test-probe-answer))
      (should (equal (list techo-sync-test-wire techo-sync--down) '(nil nil)))
      (setq techo-sync-test-now 1001)
      (techo-sync--pump-timer)
      (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Request-Id") rid)))))

(ert-deftest techo-sync-test-a-new-address-ends-the-wait ()
  "A wait is its server's: when the address changes it ends.
After the login at the new address the owed PUT goes there at once,
though the old server's `Retry-After' had five minutes to run."
  (techo-sync-test-down-real
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable 300))
    (should techo-sync--down)
    (let ((techo-sync-server "http://other.test"))
      (techo-sync-test-log-in)
      (should (equal (list techo-sync--down (techo-sync-test-urls))
                     (list nil (list (concat "http://other.test/v1/nodes/" techo-sync-test-id))))))))

(ert-deftest techo-sync-test-a-sign-in-during-the-wait-tries-the-server-now ()
  "A sign-in is the person's: during a wait it tries the server at once.
As a poll does.  The key was refused to a command, which leaves the
wait.  With no `Retry-After' running, the probe goes at once, then the
owed PUT; with one, nothing is sent and the person is told till when."
  (dolist (floor '(nil 300))
    (techo-sync-test-down-real
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (if floor (techo-sync-test-unavailable floor)
                               (techo-sync-test-answer 500 '((code . "internal")))))
      (let ((techo-sync-test-script
             (list (lambda (_) (techo-sync-test-answer 401 '((code . "unauthorized")))))))
        (should (eq (techo-sync-keys) 'failed)))
      (should (and (null techo-sync--key) techo-sync--down))
      (setq techo-sync-log nil)
      (techo-sync-test-log-in)
      (if floor
          (should (equal (list techo-sync-test-wire (car (techo-sync-test-lines-shown)))
                         (list nil (format "the server answered 503 unavailable and asked Techo \
to wait 300 s: nothing is sent till %s; after that, a command tries the server at once"
                                           (techo-sync-test-till
                                            (plist-get techo-sync--down :floor))))))
        (techo-sync-test-probe (techo-sync-test-probe-answer))
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))))

(ert-deftest techo-sync-test-a-probe-answered-401-waits-for-a-login ()
  "A probe answered 401 drops the key, and the wait with it; nothing more goes.
The end is not said.  After a login the owed PUT goes."
  (techo-sync-test-down-real
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (techo-sync-push)
    (techo-sync-test-probe (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should (equal (list techo-sync--key techo-sync--down techo-sync-test-wire
                         (techo-sync-test-logged "the server answers again"))
                   '(nil nil nil nil)))
    (techo-sync-test-log-in)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))))

;;;; The poll runs by itself (M2c3)

(defun techo-sync-test-real-now ()
  "Return the real time: in a spec of the wait, `float-time' is stopped."
  (funcall techo-sync-test-real-float-time))

(defun techo-sync-test-poll-timers ()
  "Return the poll timers armed now."
  (seq-filter (lambda (timer) (eq (timer--function timer) #'techo-sync--poll-timer))
              timer-list))

(defun techo-sync-test-poll-timer (interval armed)
  "Return the poll timer, armed at ARMED, a real time, or since.
Fail unless it is the only one, its first tick is due
`techo-sync-poll-first' seconds after its arming, and each after that
INTERVAL seconds later."
  (let ((timer techo-sync--timer) (now (techo-sync-test-real-now)))
    (should (equal (techo-sync-test-poll-timers) (list timer)))
    (should (equal (timer--repeat-delay timer) interval))
    (should (<= (+ armed techo-sync-poll-first -0.01)
                (funcall techo-sync-test-real-float-time (timer--time timer))
                (+ now techo-sync-poll-first 0.01)))
    timer))

(defun techo-sync-test-poll-every (interval)
  "Set the poll's INTERVAL as the person does; return the timer that arms.
Fail unless it is armed as `techo-sync-test-poll-timer' says."
  (let ((armed (techo-sync-test-real-now)))
    (customize-set-variable 'techo-sync-poll-interval interval)
    (techo-sync-test-poll-timer interval armed)))

(defun techo-sync-test-tick ()
  "Run the poll timer's function, as the timer does when it is due."
  (should (memq techo-sync--timer timer-list))
  (apply (timer--function techo-sync--timer) (timer--args techo-sync--timer)))

(defmacro techo-sync-test-signing-in (&rest body)
  "Run BODY in a session not signed in, a login's key kept in a file of its own.
The poll's first tick is an hour after its arming, so none of the
timer's own comes while a login waits for its answers, which runs
timers."
  (declare (indent 0) (debug t))
  `(techo-sync-test-session
     (let ((auth-sources (list (expand-file-name "authinfo")))
           (auth-source-save-behavior t)
           (techo-sync-poll-first 3600))
       (setq techo-sync--key nil techo-sync--key-server nil)
       ,@body)))

(defun techo-sync-test-log-in-again ()
  "Sign in again with the key a login stored: the account, from a script.
Fail unless the session signs in."
  (setq techo-sync--key nil techo-sync--key-server nil)
  (let ((techo-sync-test-script (seq-take (cdr (techo-sync-test-login-script nil nil)) 1)))
    (should (eq (techo-sync-login) 'signed-in))))

(ert-deftest techo-sync-test-the-poll-s-default-interval ()
  "The poll runs every minute unless the person sets it; nil polls only when asked.
The interval is a number of seconds above 0, or nil.  The first poll
comes a second after the timer is armed."
  (should (eql (eval (car (get 'techo-sync-poll-interval 'standard-value)) t) 60))
  (should (eql techo-sync-poll-first 1))
  (require 'wid-edit)
  (cl-flet ((takes (value)
              (and (widget-apply (widget-convert (get 'techo-sync-poll-interval 'custom-type))
                                 :match value)
                   t)))
    (should (equal (mapcar #'takes '(60 0.5 nil 0 -1 "60")) '(t t t nil nil nil)))))

(ert-deftest techo-sync-test-sign-in-arms-the-poll ()
  "A sign-in arms the poll timer: a first tick soon after, then one each interval.
Soon, not a whole interval later: the sign-in's own requests go first.
A second sign-in arms it again, and one timer is left.  With the
interval nil, or not above 0, none is armed: the person polls."
  (techo-sync-test-signing-in
    (setq techo-sync-poll-interval 60)
    (dolist (log-in (list #'techo-sync-test-log-in #'techo-sync-test-log-in-again))
      (let ((armed (techo-sync-test-real-now)))
        (funcall log-in)
        (techo-sync-test-poll-timer 60 armed))))
  (dolist (interval '(nil 0 -5))
    (techo-sync-test-signing-in
      (setq techo-sync-poll-interval interval)
      (techo-sync-test-log-in)
      (should (equal (list interval techo-sync--timer (techo-sync-test-poll-timers))
                     (list interval nil nil))))))

(ert-deftest techo-sync-test-close-and-logout-disarm-the-poll ()
  "Closing the session, as a lost lock does, or logging out disarms the poll."
  (dolist (end (list #'techo-sync--close #'techo-sync-logout))
    (techo-sync-test-session
      (let ((timer (techo-sync-test-poll-every 60)))
        (funcall end)
        (should (equal (list end techo-sync--timer (and (memq timer timer-list) t))
                       (list end nil nil)))))))

(ert-deftest techo-sync-test-a-new-interval-re-arms-the-poll ()
  "Setting the interval while signed in arms the poll again at it; nil disarms it.
The timer armed before is cancelled, so one is left, its first tick
soon.  Signed out, with no timer, setting it arms none; after a 401,
which leaves the timer armed, setting it arms it again."
  (techo-sync-test-session
    (let* ((first (techo-sync-test-poll-every 60)) (second (techo-sync-test-poll-every 30)))
      (should-not (memq first timer-list))
      (customize-set-variable 'techo-sync-poll-interval nil)
      (should (equal (list techo-sync--timer (and (memq second timer-list) t)
                           (techo-sync-test-poll-timers))
                     '(nil nil nil)))))
  (techo-sync-test-session
    (setq techo-sync--key nil techo-sync--key-server nil)
    (customize-set-variable 'techo-sync-poll-interval 30)
    (should (equal (list techo-sync--timer (techo-sync-test-poll-timers)) '(nil nil))))
  (techo-sync-test-session
    (techo-sync-test-poll-every 60)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should-not techo-sync--key)
    (techo-sync-test-poll-every 30)))

(ert-deftest techo-sync-test-a-tick-polls-and-a-page-under-way-keeps-it ()
  "Each tick of the poll timer polls: the page after the stored cursor goes.
A tick while that page is applied, its item's node read out, is kept,
as a poll is: once the page is applied, the page after it is asked,
and nothing more."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-poll-every 60)
    (techo-sync-test-tick)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))
    (techo-sync-test-reply (techo-sync-test-page 2 2))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-test-tick)
    (should (= 1 (length techo-sync-test-wire)))
    (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2)))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c1"))))
    (techo-sync-test-reply (techo-sync-test-empty-page 1))
    (should (equal (list techo-sync-test-wire (techo-sync-field :cursor)) '(nil "c1")))))

(ert-deftest techo-sync-test-a-tick-during-the-wait-sends-nothing ()
  "A tick while the client-wide wait runs marks the feed wanted, and sends nothing.
The wait goes on as it was, its count of failures too.  Once its probe is answered, the PUT owed
goes, then the page the tick wanted: at once, not at the next tick."
  (techo-sync-test-down
    (techo-sync-test-poll-every 60)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should-not (plist-get techo-sync--feed :wanted))
    (let ((down (copy-sequence techo-sync--down)) (timer techo-sync--down-timer))
      (setq techo-sync-test-now 1000.5)
      (techo-sync-test-tick)
      (should (equal (list techo-sync-test-wire (plist-get techo-sync--feed :wanted)
                           techo-sync--down techo-sync--down-timer)
                     (list nil t down timer))))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-applied "* one\n")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))))

(ert-deftest techo-sync-test-a-tick-is-no-command ()
  "A tick is not the person's: during the wait it sends no probe at once.
A poll the person runs then does.  Neither starts before the wait's
end without that command."
  (dolist (poll (list #'techo-sync-test-tick #'techo-sync-poll))
    (techo-sync-test-down
      (techo-sync-test-poll-every 60)
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (setq techo-sync-test-now 1000.5)
      (funcall poll)
      (should (equal (list poll (techo-sync-test-urls))
                     (list poll (and (eq poll #'techo-sync-poll)
                                     (list techo-sync-test-latest))))))))

(ert-deftest techo-sync-test-a-401-leaves-the-poll-to-local-work ()
  "After a 401 the poll timer stays armed, and its ticks send nothing.
They still do the local work: n.org, behind for its unsaved edits, is
judged again at a tick, and told so when its words change."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (techo-sync-test-poll-every 60)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-tick)
            (techo-sync-test-reply (techo-sync-test-both-changed))
            (techo-sync-test-reply (techo-sync-test-other-read))
            (should (techo-sync-test-said "unsaved edits" (techo-sync-test-behind :why)))
            (techo-sync-test-save (concat (techo-sync-test-other-text) "* two\n") "o/o.org")
            (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
            (should-not techo-sync--key)
            (with-current-buffer buffer
              (revert-buffer t t)
              (read-only-mode 1))
            (setq techo-sync-log nil)
            (techo-sync-test-tick)
            (should (equal (list techo-sync-test-wire (and (memq techo-sync--timer timer-list) t))
                           '(nil t)))
            (should (techo-sync-test-said "read-only buffer" (techo-sync-test-behind :why)))
            (should (= 1 (techo-sync-test-told "n\\.org is behind the server.*read-only buffer"))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-stopped-feed-is-said-once-across-ticks ()
  "A feed that stops the same way at every tick is told once, not at each.
Words that change are told.  Once a page is applied the stop is
forgotten, and told again when it comes back.  A poll the person runs
tells it again, and so does a sign-in; a session's end forgets it."
  (techo-sync-test-signing-in
    (techo-sync-test-log-in)
    (techo-sync-test-poll-every 60)
    (let ((refused (techo-sync-test-answer 403 '((code . "forbidden"))))
          (words "\\`the feed stopped: the page was refused: 403 forbidden\\'"))
      (dotimes (_ 3)
        (techo-sync-test-tick)
        (techo-sync-test-reply refused))
      (should (= 1 (techo-sync-test-told words)))
      (techo-sync-test-tick)
      (techo-sync-test-reply (techo-sync-test-answer 400 '((code . "invalid_request"))))
      (techo-sync-test-tick)
      (techo-sync-test-reply refused)
      (should (equal (list (techo-sync-test-told words)
                           (techo-sync-test-told "\\`the feed stopped: .* 400 invalid_request\\'"))
                     '(2 1)))
      ;; A page applied: the feed works again, and its stop is forgotten.
      (techo-sync-test-tick)
      (techo-sync-test-reply (techo-sync-test-empty-page 0))
      (techo-sync-test-tick)
      (techo-sync-test-reply refused)
      (should (= 3 (techo-sync-test-told words)))
      ;; The person's poll tells it again.
      (techo-sync-poll)
      (techo-sync-test-reply refused)
      (should (= 4 (techo-sync-test-told words)))
      ;; So does a sign-in.
      (techo-sync-test-log-in-again)
      (techo-sync-test-tick)
      (techo-sync-test-reply refused)
      (should (= 5 (techo-sync-test-told words)))
      (techo-sync--close)
      (should-not techo-sync--said))))

(ert-deftest techo-sync-test-one-page-failure-says-one-line ()
  "A feed's request the server fails, the client-wide wait on, says one line.
The wait's, not also the feed's own pause: for the page answered 503
or not at all, for a page item's node read, and for the feed's end,
`latest', when it starts again.  The feed still wants its page, which
goes again once the probe is answered."
  (dolist (case (list (list 'page (techo-sync-test-unavailable) "the server answered 503 unavailable")
                      (list 'page '(:error timeout) "no answer from the server (timeout)")
                      (list 'read (techo-sync-test-unavailable) "the server answered 503 unavailable")
                      (list 'latest (techo-sync-test-unavailable)
                            "the server answered 503 unavailable")))
    (techo-sync-test-down
      (techo-sync-test-created)
      (techo-sync-test-poll-every 60)
      (when (eq (car case) 'latest) (techo-store-set-field techo-sync--store :cursor nil))
      (setq techo-sync-log nil)
      (techo-sync-test-tick)
      (when (eq (car case) 'read)
        (techo-sync-test-reply (techo-sync-test-page 2 2)))
      (let ((again (techo-sync-test-urls)))
        (techo-sync-test-reply (nth 1 case))
        (should (equal (list (car case) (techo-sync-test-lines-shown)
                             (plist-get techo-sync--feed :wanted))
                       (list (car case)
                             (list (format "%s: nothing is sent till %s, then one request \
tries the server again.  Edits are kept" (nth 2 case) (techo-sync-test-till 1001)))
                             t)))
        (techo-sync-test-wait-out)
        (techo-sync-test-probe (techo-sync-test-probe-answer))
        (should (equal (techo-sync-test-urls)
                       (if (eq (car case) 'read) (list (techo-sync-test-page-url "c0")) again)))))))

(ert-deftest techo-sync-test-the-wait-keeps-the-feed-s-loop-guard ()
  "A page the server fails just after the feed started again keeps the loop guard.
Once the probe is answered the page goes again; a 410 to the cursor
`latest' just gave then stops the feed, as it does with no wait
between: the feed does not start again, and `latest' is asked once."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c5"))))
    (techo-sync-test-reply (techo-sync-test-expired))
    (should (techo-sync-test-said "\\`410 cursor_expired to the cursor the server just gave"
                                  (techo-sync-feed-stop)))
    ;; The probe is `latest' too: one start again's, one probe.
    (should (equal (list techo-sync-test-wire
                         (seq-count (lambda (url) (equal url techo-sync-test-latest))
                                    (techo-sync-test-sent-urls)))
                   '(nil 2)))))

(ert-deftest techo-sync-test-a-pause-says-when-techo-polls-again ()
  "While the timer polls, a feed's pause says Techo polls again, and within when.
With no timer, the person is told to poll again later.  Here with no
client-wide wait, so the pause says it."
  (dolist (interval '(30 nil))
    (techo-sync-test-session
      (when interval (techo-sync-test-poll-every interval))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
      (should (equal (list interval (car (techo-sync-test-lines-shown)))
                     (list interval
                           (concat "the feed's page: the server answered 500 internal; "
                                   (if interval "Techo polls again within 30 s"
                                     "poll again later"))))))))

;;;; The poll runs by itself: the review's round (M2c3)

(ert-deftest techo-sync-test-a-pause-names-the-interval-the-timer-repeats-at ()
  "A pause names the interval the armed timer repeats at, not the option's.
The option set with no Customize, to nil or to another number, while
a page is out: the page's 503 starts the wait, one line is said, and
the feed still wants its page; the pause, not shown, names the 60 s
the timer still repeats at."
  (dolist (interval '(nil 30))
    (techo-sync-test-down
      (techo-sync-test-poll-every 60)
      (techo-sync-test-tick)
      (setq techo-sync-poll-interval interval techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-unavailable))
      (should (equal (list interval (length (techo-sync-test-lines-shown))
                           (plist-get techo-sync--feed :wanted) (techo-sync-feed-stop)
                           (techo-sync-test-logged "\\`the feed's page: "))
                     (list interval 1 t nil "the feed's page: the server answered 503 \
unavailable; Techo polls again within 60 s"))))))

(ert-deftest techo-sync-test-an-interval-set-without-customize-is-taken-at-the-next-tick ()
  "The option set with no Customize: the next tick arms the timer again, or not.
That tick sends nothing; the timer armed again polls at the new
interval, and nil leaves no timer."
  (techo-sync-test-session
    (techo-sync-test-poll-every 60)
    (setq techo-sync-poll-interval 30)
    (let ((armed (techo-sync-test-real-now)))
      (techo-sync-test-tick)
      (techo-sync-test-poll-timer 30 armed))
    (should-not techo-sync-test-wire)
    (techo-sync-test-tick)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))
    (techo-sync-test-reply (techo-sync-test-empty-page 0))
    (setq techo-sync-poll-interval nil)
    (techo-sync-test-tick)
    (should (equal (list techo-sync--timer (techo-sync-test-poll-timers) techo-sync-test-wire)
                   '(nil nil nil)))))

(ert-deftest techo-sync-test-the-poll-is-never-faster-than-half-a-second ()
  "Whatever the option holds, the timer repeats no faster than every half second.
And it ticks so: a tick does not arm it again for the option's
smaller number."
  (techo-sync-test-session
    (let ((armed (techo-sync-test-real-now)))
      (customize-set-variable 'techo-sync-poll-interval 0.01)
      (techo-sync-test-poll-timer 0.5 armed))
    (techo-sync-test-tick)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))))

(ert-deftest techo-sync-test-a-401-to-the-feed-s-start-says-to-log-in ()
  "Signed out by a 401, a pause says to log in, though the timer is armed.
Its ticks send nothing till a login: they do not poll again."
  (techo-sync-test-session
    (techo-sync-test-poll-every 60)
    (techo-store-set-field techo-sync--store :cursor nil)
    (techo-sync-test-tick)
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-reply (techo-sync-test-answer 401 '((code . "unauthorized"))))
    (should (equal (list techo-sync--key
                         (techo-sync-test-logged "\\`the feed's start got no cursor"))
                   '(nil "the feed's start got no cursor (401 unauthorized): log in again, \
then poll")))))

(ert-deftest techo-sync-test-behind-tells-the-feed-s-stop-and-the-wait ()
  "Asked interactively, `techo-sync-behind' tells the feed's stop and the wait.
Whatever Note it is asked about: the polls told those once."
  (techo-sync-test-down
    (techo-sync-test-created)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer 403 '((code . "forbidden"))))
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (with-current-buffer buffer
            (setq techo-sync-log nil)
            (should-not (call-interactively #'techo-sync-behind))
            (should (equal (techo-sync-test-lines-shown)
                           (list (format "n.org: nothing of the server's waits for it
the feed stopped: the page was refused: 403 forbidden
the server answered 503 unavailable: nothing is sent till %s, then one request tries the \
server again" (techo-sync-test-till 1001))))))
        (techo-sync-test-kill buffer)))))

(ert-deftest techo-sync-test-a-wait-that-keeps-coming-back-is-said-once ()
  "A request that fails at each cycle while the probes are answered is told once.
The page answers 500 four times, each after an answered probe: one
line.  Another cause, a 503, is told.  Once the wait truly ends, and
says so, that last cause is told again."
  (techo-sync-test-down
    (techo-sync-test-poll-every 60)
    (setq techo-sync-log nil)
    (techo-sync-test-tick)
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (dotimes (_ 3)
      (techo-sync-test-wait-out)
      (techo-sync-test-probe (techo-sync-test-probe-answer))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))
      (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal")))))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should (equal (list (techo-sync-test-told "\\`the server answered 500 internal: ")
                         (techo-sync-test-told "\\`the server answered 503 unavailable: "))
                   '(1 1)))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-reply (techo-sync-test-empty-page 0))
    (should (equal (list techo-sync--down (car (techo-sync-test-lines-shown)))
                   '(nil "the server answers again: syncing goes on")))
    (techo-sync-test-tick)
    (techo-sync-test-reply (techo-sync-test-unavailable))
    (should (= 2 (techo-sync-test-told "\\`the server answered 503 unavailable: ")))))

(ert-deftest techo-sync-test-an-error-in-a-tick-is-told-once ()
  "An error in a tick's poll goes no further than the tick, and is told once.
The timer stays armed, and the next tick polls again."
  (techo-sync-test-session
    (techo-sync-test-poll-every 60)
    (cl-letf (((symbol-function 'techo-sync--judge-behind)
               (lambda () (error "A stand-in failure"))))
      (dotimes (_ 3)
        (should-not (condition-case problem (progn (techo-sync-test-tick) nil)
                      (error problem)))))
    (should (equal (list (techo-sync-test-told "\\`an error in the poll: A stand-in failure; \
Techo polls again within 60 s\\'")
                         (and (memq techo-sync--timer timer-list) t))
                   '(1 t)))
    (techo-sync-test-tick)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c0"))))))

(ert-deftest techo-sync-test-a-sync-that-fails-again-is-told-once-across-ticks ()
  "A write whose directory sync fails again at each tick is told once.
Once it is acknowledged, what was told of it is forgotten."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((techo-note-sync-function #'techo-sync-test-sync-fails-for-n))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (plist-get (techo-sync-test-record) :intent))
      (techo-sync-test-poll-every 60)
      (setq techo-sync-log nil)
      (dotimes (_ 3) (techo-sync-test-tick))
      (should (= 1 (techo-sync-test-told "\\`n\\.org holds the server's version, but its \
sync failed again"))))
    (should (assoc (cons 'synced techo-sync-test-id) techo-sync--said))
    (techo-sync-test-tick)
    (should (equal (list (plist-get (techo-sync-test-record) :intent)
                         (assoc (cons 'synced techo-sync-test-id) techo-sync--said))
                   '(nil nil)))))

(ert-deftest techo-sync-test-a-write-not-decided-is-told-once-across-ticks ()
  "A write intent whose decision fails at each tick is told once.
Once it is decided, what was told of it is forgotten."
  (techo-sync-test-session
    (techo-sync-test-created)
    (let ((record (techo-sync-test-record)))
      (techo-store-put-record techo-sync--store techo-sync-test-id
                              (plist-put record :intent
                                         (list :before (plist-get record :agreed-hash)
                                               :after "0" :node nil))))
    (techo-sync-test-poll-every 60)
    (setq techo-sync-log nil)
    (let ((real (symbol-function 'techo-note-read)))
      (cl-letf (((symbol-function 'techo-note-read)
                 (lambda (file)
                   (if (equal (file-name-nondirectory file) "n.org")
                       (error "Unreadable")
                     (funcall real file)))))
        (dotimes (_ 3) (techo-sync-test-tick))))
    (should (= 1 (techo-sync-test-told "\\`n\\.org: the write of the server's version into \
it was not decided: Unreadable")))
    (techo-sync-test-tick)
    (should (equal (list (plist-get (techo-sync-test-record) :intent)
                         (assoc (cons 'intent techo-sync-test-id) techo-sync--said))
                   '(nil nil)))))

(ert-deftest techo-sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks ()
  "A read to settle that shows no mark at each tick is told once.
Once a read settles the Note, what was told of it is forgotten."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-poll-every 60)
    (techo-sync-test-tick)
    (techo-sync-test-reply (techo-sync-test-expired))
    (techo-sync-test-reply (techo-sync-test-latest-answer "c5" 5))
    (dotimes (_ 3)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1)))
      (techo-sync-test-reply (techo-sync-test-empty-page 5))
      (techo-sync-test-tick))
    (should (= 1 (techo-sync-test-told "\\`n\\.org: its read showed no restore mark")))
    (techo-sync-test-reply (techo-sync-test-m0-node 1))
    (techo-sync-test-reply (techo-sync-test-empty-page 5))
    (techo-sync-test-tick)
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (assoc (cons 'unmarked techo-sync-test-id) techo-sync--said))
                   '(nil nil)))))

(ert-deftest techo-sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer ()
  "A prefix key typed, its next key to come, or a search under way, is a command.
As a timer sees them between keys: `this-command' is nil, but the keys
typed so far are there, or the selected window's buffer searches.
n.org's clean buffer is left alone, held in words that say so; o.org,
open in no buffer, takes its change.  The next poll, with neither,
writes n.org and its buffer."
  (dolist (busy (list (lambda (function)
                        (set--this-command-keys "\C-c")
                        (unwind-protect (funcall function) (clear-this-command-keys t)))
                      (lambda (function)
                        (set-window-buffer (selected-window) (get-file-buffer "n.org"))
                        (with-current-buffer (get-file-buffer "n.org")
                          (setq-local isearch-mode " Isearch"))
                        (unwind-protect (funcall function)
                          (with-current-buffer (get-file-buffer "n.org")
                            (kill-local-variable 'isearch-mode))))))
    (techo-sync-test-session
      (techo-sync-test-two-notes)
      (techo-sync-test-holds-in-a-buffer
       "\\`Emacs is in the middle of a command: the next poll tries again\\'"
       (lambda () (list (find-file-noselect "n.org")))
       :read (techo-sync-test-read-answer)
       :around busy)
      (let ((buffer (find-file-noselect "n.org")))
        (unwind-protect
            (progn
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-read-answer))
              (with-current-buffer buffer
                (should (equal (techo-sync-test-buffer-state) '(t t nil t nil))))
              (should-not (techo-sync-test-behind)))
          (techo-sync-test-kill buffer))))))

;;;; The local trash (M2d1) across a restart

(ert-deftest techo-sync-test-leftovers-are-removed-beside-a-local-trash ()
  "The open removes a write's leftover beside a Note's file that is not enrolled.
A local trash in a directory of its own is never enrolled."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (make-directory "t")
    (write-region "x\n" nil "t/n.org_trash" nil 'silent)
    (write-region "x\n" nil "t/.techo-write-cut" nil 'silent)
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (thread-first (techo-sync-test-record)
                                          (plist-put :file (file-truename "t/n.org_trash"))
                                          (plist-put :trash (list :from (file-truename "n.org")))))
    (techo-sync-test-reopened)
    (should-not (file-exists-p "t/.techo-write-cut"))))

(ert-deftest techo-sync-test-the-move-is-lost-with-the-lock ()
  "A lock lost before the move's intent ends the session: nothing moves.
The store's record holds no intent, and the next session owes the move."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p))
          (judge (symbol-function 'techo-sync-move-problem)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p)
                 (lambda (lock) (and (not lost) (funcall held lock))))
                ((symbol-function 'techo-sync-move-problem)
                 (lambda (facts) (setq lost t) (funcall judge facts))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 1 10 10 '((state . "trashed")))))
      (should (equal (list lost techo-sync--store (file-exists-p "n.org")
                           (file-exists-p "n.org_trash"))
                     '(t nil t nil)))
      (techo-sync-test-restart)
      (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
        (unwind-protect
            (let ((record (techo-store-record store techo-sync-test-id)))
              (should (equal (list (plist-get record :intent)
                                   (plist-get (plist-get record :base) :state)
                                   (techo-sync-move-owed record))
                             '(nil "trashed" trash))))
          (techo-store-close store))))))

;;;; The local trash (M2d1): what a kill at each step leaves

(defmacro techo-sync-test-killed-in (function &rest body)
  "Run BODY with FUNCTION cut short as a kill would: a throw, nothing after it.
FUNCTION, a symbol, does nothing when called.  Return non-nil when the
kill came."
  (declare (indent 1) (debug t))
  `(catch 'techo-sync-test-killed
     (cl-letf (((symbol-function ,function)
                (lambda (&rest _) (throw 'techo-sync-test-killed t))))
       ,@body
       nil)))

(defun techo-sync-test-trash-page ()
  "Return the page that trashes n.org, in a store on disk: seq 10."
  (techo-sync-test-items (techo-sync-test-trash-item 10 2)))

(defun techo-sync-test-way (direction)
  "Return (PAGE FROM TO CURSOR) of a move in DIRECTION, in a store on disk."
  (if (eq direction 'trash)
      (list (techo-sync-test-trash-page) "n.org" "n.org_trash" "c10")
    (list (techo-sync-test-items (techo-sync-test-untrash-item 11 3)) "n.org_trash" "n.org"
          "c11")))

(defun techo-sync-test-ready (direction)
  "In a store on disk, make n.org; for a move back in DIRECTION, trash it first."
  (techo-sync-test-on-disk)
  (when (eq direction 'untrash)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-trash-page))
    (should (file-exists-p "n.org_trash"))))

(defun techo-sync-test-way-page (direction)
  "Poll, and answer the page of DIRECTION's move."
  (techo-sync-poll)
  (techo-sync-test-reply (car (techo-sync-test-way direction))))

(defun techo-sync-test-moved-at-poll (direction)
  "Poll, and answer DIRECTION's page if asked; check where the text ends.
The file holds the bytes last agreed, the Note's own: nothing was
written."
  (pcase-let ((`(,page ,from ,to ,cursor) (techo-sync-test-way direction)))
    (techo-sync-test-key-again)
    (techo-sync-poll)
    (when techo-sync-test-wire (techo-sync-test-reply page))
    (let ((record (techo-sync-test-record)) (bytes (techo-sync-test-bytes to)))
      (should (equal (list direction (file-exists-p from) (techo-sync-test-hash bytes)
                           (plist-get record :intent) (plist-get record :file)
                           (plist-get (plist-get record :base) :state)
                           (and (plist-get record :trash) t)
                           (and (member (file-truename "n.org") (techo-sync-field :enrolled)) t)
                           (techo-sync-field :cursor) techo-sync-test-wire)
                     (list direction nil (plist-get record :agreed-hash) nil (file-truename to)
                           (if (eq direction 'trash) "trashed" "active")
                           (eq direction 'trash) (eq direction 'untrash) cursor nil))))))

(defun techo-sync-test-moved-words (direction)
  "Return the words told once n.org is moved in DIRECTION, in a store on disk."
  (if (eq direction 'trash)
      (format "n.org was trashed on the server: its text is in %s, and it comes back if \
untrashed" (abbreviate-file-name (file-truename "n.org_trash")))
    "n.org is on the server again: it is back from n.org_trash"))

(ert-deftest techo-sync-test-a-kill-after-the-page-is-read-reads-it-again ()
  "Killed after a trash's or an untrash's page is read, before its base: read again."
  (dolist (direction '(trash untrash))
    (techo-sync-test-scoped
      (techo-sync-test-ready direction)
      (let ((cursor (techo-sync-field :cursor)))
        (should (techo-sync-test-killed-in 'techo-sync--state-taken
                  (techo-sync-test-way-page direction)))
        (should (equal (list direction (techo-sync-field :cursor)) (list direction cursor))))
      (techo-sync-test-reopened)
      (techo-sync-test-moved-at-poll direction))))

(ert-deftest techo-sync-test-a-move-is-owed-again-after-a-kill-after-the-base ()
  "Killed after the base takes the trash or the untrash, before the move: owed again."
  (dolist (direction '(trash untrash))
    (techo-sync-test-scoped
      (techo-sync-test-ready direction)
      (should (techo-sync-test-killed-in 'techo-sync--move (techo-sync-test-way-page direction)))
      (should (equal (list direction (plist-get (plist-get (techo-sync-test-record) :base) :state))
                     (list direction (if (eq direction 'trash) "trashed" "active"))))
      (techo-sync-test-reopened)
      (techo-sync-test-moved-at-poll direction))))

(ert-deftest techo-sync-test-a-kill-after-the-move-intent-is-taken-up ()
  "Killed after the move's intent: the old name alone is there, so it is retired.
The poll owes the move again, and makes it.  Either way."
  (dolist (direction '(trash untrash))
    (techo-sync-test-scoped
      (techo-sync-test-ready direction)
      (should (techo-sync-test-killed-in 'techo-note-move (techo-sync-test-way-page direction)))
      (should (eq (plist-get (plist-get (techo-sync-test-record) :intent) :move) direction))
      (techo-sync-test-reopened)
      (should (equal (list direction (plist-get (techo-sync-test-record) :intent)
                           (file-exists-p (nth 1 (techo-sync-test-way direction))))
                     (list direction nil t)))
      (techo-sync-test-moved-at-poll direction))))

(ert-deftest techo-sync-test-a-kill-inside-the-move-is-acknowledged-at-open ()
  "Killed between the new name and the old one's removal, or after: acknowledged.
The new name is there: a second name the kill left on the file goes,
the directory is synced, and the move is acknowledged at the open, its
words told then.  The poll moves nothing more.  Either way."
  (dolist (direction '(trash untrash))
    (dolist (where '(unlink ack))
      (techo-sync-test-scoped
        (techo-sync-test-ready direction)
        (let* ((way (techo-sync-test-way direction)) (from (file-truename (nth 1 way)))
               (synced nil) (real-delete (symbol-function 'delete-file)))
          (should (if (eq where 'ack)
                      (techo-sync-test-killed-in 'techo-sync--moved
                        (techo-sync-test-way-page direction))
                    (catch 'techo-sync-test-killed
                      (cl-letf (((symbol-function 'delete-file)
                                 (lambda (file &rest args)
                                   (if (equal file from) (throw 'techo-sync-test-killed t)
                                     (apply real-delete file args)))))
                        (techo-sync-test-way-page direction)
                        nil))))
          (should (equal (list direction where (file-exists-p from))
                         (list direction where (eq where 'unlink))))
          (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
            (should (equal (techo-sync-test-reopened)
                           (list (techo-sync-test-moved-words direction)))))
          (should (equal synced (list (list (file-name-directory from)))))
          (techo-sync-test-moved-at-poll direction))))))

(ert-deftest techo-sync-test-a-kill-after-the-move-acknowledgement-reads-the-page-again ()
  "Killed after the move's acknowledgement, before the cursor: the page again.
Its item is held, so skipped, and nothing is owed.  Either way."
  (dolist (direction '(trash untrash))
    (techo-sync-test-scoped
      (techo-sync-test-ready direction)
      (should (techo-sync-test-killed-in 'techo-sync--page-done
                (techo-sync-test-way-page direction)))
      (should-not (file-exists-p (nth 1 (techo-sync-test-way direction))))
      (techo-sync-test-reopened)
      (techo-sync-test-moved-at-poll direction))))

(ert-deftest techo-sync-test-a-kill-after-the-purge-mark-owes-the-move ()
  "Killed after the purge's mark, before its move: the next poll owes it."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((bytes (techo-sync-test-bytes "n.org")))
      (should (techo-sync-test-killed-in 'techo-sync--purged
                (techo-sync-poll)
                (techo-sync-test-reply (techo-sync-test-items
                                        (techo-sync-test-purge-item 10 3)))))
      (should (equal (list (plist-get (techo-sync-test-record) :purged) (file-exists-p "n.org"))
                     '(t t)))
      (techo-sync-test-reopened)
      (techo-sync-test-key-again)
      (techo-sync-poll)
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-bytes "n.org_trash"))
                     (list nil bytes))))))

(ert-deftest techo-sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll ()
  "A move whose sync failed keeps its intent, its words on it; at the open too.
`techo-sync-behind' says the move's own words, by the Note's name.  The
open says them once; the poll's recovery, the sync working,
acknowledges it.  Either way."
  (dolist (direction '(trash untrash))
    (techo-sync-test-scoped
      (techo-sync-test-ready direction)
      (pcase-let* ((`(,_ ,from ,to ,_) (techo-sync-test-way direction))
                   (words (format "\\`the move of %s to %s is not acknowledged yet: its \
directory's sync failed" (regexp-quote from) (regexp-quote to))))
        (let ((techo-note-sync-function
               (lambda (_) (signal 'techo-note-write-failed '(sync)))))
          (techo-sync-test-way-page direction)
          (should (equal (list direction (file-exists-p from) (file-exists-p to)
                               (plist-get (plist-get (techo-sync-test-record) :intent) :move))
                         (list direction nil t direction)))
          (techo-sync-test-told-once words)
          (should (techo-sync-test-said words (techo-sync-behind (expand-file-name "n.org"))))
          (let ((told (techo-sync-test-reopened)))
            (should (equal (length told) 1))
            (should (techo-sync-test-said words (car told))))
          (should (plist-get (techo-sync-test-record) :intent)))
        (techo-sync-test-key-again)
        (techo-sync-poll)
        (should (equal (list direction (plist-get (techo-sync-test-record) :intent)
                             (plist-get (techo-sync-test-record) :file))
                       (list direction nil (file-truename to))))))))

;;;; The local trash (M2d1): a move's recovery, by presence and identity

(defmacro techo-sync-test-in-notes (&rest body)
  "Run BODY in notes/, a directory of its own beside the store's data."
  (declare (indent 0) (debug t))
  `(progn (make-directory "notes")
          (let ((default-directory (file-name-as-directory (expand-file-name "notes"))))
            ,@body)))

(defun techo-sync-test-cut-intent (direction)
  "Make n.org, then cut DIRECTION's move after its intent: nothing moved.
Return (FROM . TO), truenames."
  (techo-sync-test-ready direction)
  (should (techo-sync-test-killed-in 'techo-note-move (techo-sync-test-way-page direction)))
  (let ((intent (plist-get (techo-sync-test-record) :intent)))
    (should (eq (plist-get intent :move) direction))
    (cons (plist-get intent :from) (plist-get intent :to))))

(defun techo-sync-test-recovered (where)
  "Decide a cut move WHERE: at the store's `open', or at a `poll'.
Return the lines the person was told."
  (if (eq where 'open)
      (prog1 (techo-sync-test-reopened) (techo-sync-test-key-again))
    (setq techo-sync-log nil)
    (techo-sync-test-key-again)
    (techo-sync-poll)
    (mapcar (lambda (l) (nth 2 l))
            (seq-filter (lambda (l) (memq (nth 1 l) '(stop wait refused user))) techo-sync-log))))

(defun techo-sync-test-moved-to (direction to)
  "Check n.org's record: its file at TO, moved in DIRECTION, no intent left."
  (let ((record (techo-sync-test-record)))
    (should (equal (list direction (plist-get record :intent) (plist-get record :file)
                         (and (plist-get record :trash) t)
                         (and (member (file-truename "n.org") (techo-sync-field :enrolled)) t))
                   (list direction nil to (eq direction 'trash) (eq direction 'untrash))))))

(ert-deftest techo-sync-test-a-cut-move-on-one-file-is-finished ()
  "Both names on one file: the old name goes, and the move is acknowledged.
Either way, at the open or at the poll."
  (dolist (direction '(trash untrash))
    (dolist (where '(open poll))
      (techo-sync-test-scoped
        (techo-sync-test-in-notes
          (pcase-let ((`(,from . ,to) (techo-sync-test-cut-intent direction)))
            (add-name-to-file from to)
            (techo-sync-test-recovered where)
            (should (equal (list direction where (file-exists-p from) (file-exists-p to))
                           (list direction where nil t)))
            (techo-sync-test-moved-to direction to)))))))

(ert-deftest techo-sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes ()
  "The new name alone, edited since: acknowledged, never dropped.
Moved back, its edit is no save Techo took: the person is told to save
it, and the save is then sent.  In its trash, the edit stays, and a
later move back holds on it.  Either way, at the open or at the poll."
  (dolist (direction '(trash untrash))
    (dolist (where '(open poll))
      (techo-sync-test-scoped
        (techo-sync-test-in-notes
          (pcase-let ((`(,from . ,to) (techo-sync-test-cut-intent direction)))
            (rename-file from to)
            (write-region "* edited meanwhile\n" nil to t 'silent)
            (let ((told (techo-sync-test-recovered where)))
              (techo-sync-test-moved-to direction to)
              (should (equal (list direction where
                                   (and (seq-find (lambda (l) (techo-sync-test-said
                                                               "\\`n\\.org holds other bytes \
than Techo last took, changed while its move back was not acknowledged: save it to send \
them\\'" l))
                                                  told)
                                        t))
                             (list direction where (eq direction 'untrash)))))
            (when (eq direction 'untrash)
              (setq techo-sync-test-wire nil)
              (techo-sync-saved to)
              (should (equal (list where (length (techo-sync-test-puts))) (list where 1))))))))))

(ert-deftest techo-sync-test-a-cut-move-at-its-old-name-is-retired ()
  "The old name alone: retired, never dropped; at a poll, made again.
At the open the file stays, for the next poll.  Either way."
  (dolist (direction '(trash untrash))
    (dolist (where '(open poll))
      (techo-sync-test-scoped
        (techo-sync-test-in-notes
          (pcase-let ((`(,from . ,to) (techo-sync-test-cut-intent direction)))
            (techo-sync-test-recovered where)
            (if (eq where 'poll)
                (techo-sync-test-moved-to direction to)
              (should (equal (list direction (plist-get (techo-sync-test-record) :intent)
                                   (plist-get (techo-sync-test-record) :file)
                                   (file-exists-p from) (file-exists-p to))
                             (list direction nil from t nil))))))))))

(ert-deftest techo-sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent ()
  "Neither name there, or not their directory (unmounted?): the intent stays.
Its words say so, and `techo-sync-behind' says them by the Note's own
name; once the file, or its directory, is back, a poll decides it.
Either way, at the open or at the poll."
  (dolist (direction '(trash untrash))
    (dolist (where '(open poll))
      (dolist (gone '(names directory))
        (techo-sync-test-scoped
          (techo-sync-test-in-notes
            (pcase-let* ((`(,from . ,to) (techo-sync-test-cut-intent direction))
                         (bytes (techo-sync-test-bytes from))
                         (notes (directory-file-name default-directory))
                         (words (if (eq gone 'names)
                                    (format "neither %s nor %s is there: put the Note's file \
back under either name, then poll again, or forget the Note"
                                            (file-name-nondirectory from)
                                            (file-name-nondirectory to))
                                  (format "their directory, %s, is not there (unmounted?): a \
later poll decides it once it is back"
                                          (abbreviate-file-name (file-name-directory from)))))
                         (case (list direction where gone)))
              (if (eq gone 'names) (delete-file from)
                (rename-file notes (concat notes "-away")))
              (let ((told (techo-sync-test-recovered where)))
                (when (eq gone 'directory) (rename-file (concat notes "-away") notes))
                (should (equal (list case (plist-get (plist-get (techo-sync-test-record) :intent)
                                                     :held))
                               (list case words)))
                (should (equal (list case (seq-filter (lambda (l) (string-search words l)) told))
                               (list case (list (concat (format "the move of %s to %s is not \
acknowledged yet: " (file-name-nondirectory from) (file-name-nondirectory to)) words))))))
              (should (string-search words (techo-sync-behind (expand-file-name "n.org"))))
              (when (eq gone 'names) (write-region bytes nil from nil 'silent))
              (techo-sync-test-recovered 'poll)
              (should (equal (list case (plist-get (techo-sync-test-record) :intent)
                                   (plist-get (techo-sync-test-record) :file))
                             (list case nil to))))))))))

(ert-deftest techo-sync-test-a-cut-move-at-two-different-files-deletes-neither ()
  "Both names there as two different files: the intent stays, nothing deleted.
A copy at the new name; or, killed between the new name and the old
one's removal, the old name then given another file, its bytes equal or
not.  The words name both files.  Either way, at the open or at the
poll."
  (dolist (direction '(trash untrash))
    (dolist (where '(open poll))
      (dolist (how '(copy equal other))
        (techo-sync-test-scoped
          (techo-sync-test-in-notes
            (techo-sync-test-ready direction)
            (pcase-let* ((`(,_ ,from ,to ,_) (techo-sync-test-way direction))
                         (from (file-truename from)) (to (file-truename to))
                         (bytes (techo-sync-test-bytes from)) (real (symbol-function 'delete-file))
                         (case (list direction where how)))
              (should (catch 'techo-sync-test-killed
                        (cl-letf (((symbol-function (if (eq how 'copy) 'techo-note-move
                                                      'delete-file))
                                   (lambda (&rest args)
                                     (if (or (eq how 'copy) (equal (car args) from))
                                         (throw 'techo-sync-test-killed t)
                                       (apply real args)))))
                          (techo-sync-test-way-page direction)
                          nil)))
              (pcase how
                ('copy (copy-file from to))
                (_ (delete-file from)
                   (write-region (if (eq how 'equal) bytes "another file\n") nil from nil
                                 'silent)))
              (let ((there (list (techo-sync-test-bytes from) (techo-sync-test-bytes to))))
                (techo-sync-test-recovered where)
                (should (equal (list case (techo-sync-test-bytes-or-nil from)
                                     (techo-sync-test-bytes-or-nil to)
                                     (plist-get (plist-get (techo-sync-test-record) :intent)
                                                :held))
                               (list case (car there) (cadr there)
                                     (format "%s and %s are both there, as two different \
files: Techo deletes neither; remove the one that is not the Note's, then poll again"
                                             (file-name-nondirectory from)
                                             (file-name-nondirectory to)))))))))))))

(ert-deftest techo-sync-test-a-save-during-an-unacknowledged-move-back-is-told ()
  "A save of a file moved back, its move not acknowledged, is told, then sent.
Its directory's sync fails: the move waits, and a save then is not
taken, the name not enrolled yet.  Once a poll acknowledges the move,
the person is told the file holds what Techo did not take, and the
next save sends it."
  (techo-sync-test-scoped
    (techo-sync-test-ready 'untrash)
    (let ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-test-way-page 'untrash)
      (should (equal (list (file-exists-p "n.org")
                           (plist-get (plist-get (techo-sync-test-record) :intent) :move))
                     '(t untrash)))
      (setq techo-sync-test-wire nil)
      (write-region "* saved while it moved back\n" nil "n.org" t 'silent)
      (techo-sync--take-save (expand-file-name "n.org"))
      (should-not (techo-sync-test-puts)))
    (setq techo-sync-log nil)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-empty-page 11))
    (should-not (plist-get (techo-sync-test-record) :intent))
    (techo-sync-test-told-once "\\`n\\.org holds other bytes than Techo last took, changed \
while its move back was not acknowledged: save it to send them\\'")
    (setq techo-sync-test-wire nil)
    (techo-sync--take-save (expand-file-name "n.org"))
    (should (= 1 (length (techo-sync-test-puts))))))

(ert-deftest techo-sync-test-the-state-is-taken-only-under-the-lock ()
  "A lock lost before a trash's base commits ends the session: the base stays."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p))
          (only (symbol-function 'techo-sync-state-only-p)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p)
                 (lambda (lock) (and (not lost) (funcall held lock))))
                ((symbol-function 'techo-sync-state-only-p)
                 (lambda (&rest args) (setq lost t) (apply only args))))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-trash-page)))
      (should (equal (list lost techo-sync--store) '(t nil)))
      (techo-sync-test-restart)
      (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
        (unwind-protect
            (should (equal (plist-get (plist-get (techo-store-record store techo-sync-test-id)
                                                 :base)
                                      :state)
                           "active"))
          (techo-store-close store))))))

(ert-deftest techo-sync-test-a-move-recovery-decides-nothing-once-the-lock-is-lost ()
  "A move's recovery checks the scope's lock first: lost, the intent stays.
The session ends, and nothing is retired, synced or moved."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk)
    (should (techo-sync-test-killed-in 'techo-note-move
              (techo-sync-poll)
              (techo-sync-test-reply (techo-sync-test-trash-page))))
    (let ((inhibit-file-name-handlers '(techo-store--guard))
          (inhibit-file-name-operation 'delete-file))
      (delete-file (expand-file-name "lock.db" (techo-sync-test-scope))))
    (should (eq (techo-sync-poll) 'lock-lost))
    (should (file-exists-p "n.org"))
    (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
      (unwind-protect
          (should (eq (plist-get (plist-get (techo-store-record store techo-sync-test-id) :intent)
                                 :move)
                      'trash))
        (techo-store-close store)))))

(ert-deftest techo-sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll ()
  "A move the file system refuses, no second name to be had, changes nothing.
Its intent is retired at once, the refusal kept on the record, and the
person told once.  The poll timer's ticks do not try it again; a
sign-in does, and a person's poll; once the file system takes it, it
moves."
  (techo-sync-test-signing-in
    (techo-sync-test-log-in)
    (techo-sync-test-poll-every 60)
    (techo-sync-test-enrolled-note)
    (let ((tries 0) (refuse t) (link (symbol-function 'add-name-to-file))
          (words "\\`n\\.org was trashed on the server, but its move from n\\.org to \
n\\.org_trash failed (Adding new name: Operation not permitted): this file system cannot \
give a file the second name Techo's move needs so that it never replaces a file, so it \
stays here; Techo tries again when you poll\\'"))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (cl-incf tries)
                   (if refuse (signal 'file-error '("Adding new name" "Operation not permitted"))
                     (apply link args)))))
        (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
        (should (equal (list tries (file-exists-p "n.org") (file-exists-p "n.org_trash")
                             (plist-get (techo-sync-test-record) :intent)
                             (plist-get (techo-sync-test-record) :trash))
                       '(1 t nil nil nil)))
        (dotimes (_ 3)
          (techo-sync-test-tick)
          (techo-sync-test-reply (techo-sync-test-empty-page 1)))
        (should (equal tries 1))
        (techo-sync-test-told-once words)
        (should (techo-sync-test-said words (techo-sync-behind "n.org")))
        (techo-sync-test-log-in-again)
        (techo-sync-test-tick)
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (should (equal tries 2))
        (techo-sync-test-tick)
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-empty-page 1))
        (should (equal (list tries (file-exists-p "n.org")) '(3 t)))
        (setq refuse nil)
        (techo-sync-poll)
        (should (equal (list tries (file-exists-p "n.org") (file-exists-p "n.org_trash")
                             (plist-get (techo-sync-test-record) :unmoved))
                       '(4 nil t nil)))))))

;;;; The missing list and restore (M2d2): pure parts

(defun techo-sync-test-missing (record &rest facts)
  "Return RECORD's kind and words in the missing list, by FACTS, a plist.
Its directory /n/ is there, and its file too, unless FACTS say not."
  (techo-sync-missing-kind record (append facts (list :dir 'there :where "/n/" :there t))))

(ert-deftest techo-sync-test-missing-entries-deleted ()
  "A Note whose file is gone, its directory there, is deleted.
The words say missing: deleted, renamed or moved, which Techo cannot
tell apart.  One whose file is there is not listed.  One the server has
not taken yet can be restored once it has.  One whose record holds it
says what holds it, and the way out."
  (should (equal (techo-sync-missing-entries
                  (list (techo-sync-test-at-rest) (techo-sync-test-at-rest :id "b" :file "/n/b.org"))
                  '(("a" :dir there :where "/n/" :there nil) ("b" :dir there :where "/n/" :there t)))
                 '(("a" "n.org" "/n/n.org" deleted
                    "missing here (deleted, renamed or moved); the server keeps it"))))
  (should (equal (techo-sync-test-missing (techo-sync-test-at-rest :machine 'create :base nil)
                                          :there nil)
                 '(deleted . "missing here (deleted, renamed or moved), and it cannot be restored \
now: the server has not taken it yet; once it has, it can be restored")))
  (should (equal (techo-sync-test-missing (techo-sync-test-at-rest :state 'merging) :there nil)
                 '(deleted . "missing here (deleted, renamed or moved), and it cannot be restored \
now: its edit met a newer version on the server, and their merge waits for its file; put the \
Note's file back under its name, or forget the Note: visit n.org, then M-x \
techo-sync-forget"))))

(ert-deftest techo-sync-test-missing-entries-unavailable ()
  "A Note whose directory is not there, remote or unreadable is unavailable.
Never deleted: an unmounted directory is no deletion, and nothing at
its name is known."
  (dolist (case '((absent . "its directory, /n/, is not there (unmounted?): mount it again; if \
you deleted it, making it again lets a restore go")
                  (empty . "its directory, /n/, is empty (unmounted?): mount it again; if you \
emptied it yourself, C-u M-x techo-restore-local-copy (C-u r in M-x techo-missing) restores it \
anyway")
                  (remote . "its directory, /n/, is remote, and Techo does not look there")
                  (unreadable . "its directory, /n/, cannot be read")))
    (should (equal (techo-sync-test-missing (techo-sync-test-at-rest) :dir (car case) :there nil)
                   (cons 'unavailable (cdr case))))))

(ert-deftest techo-sync-test-missing-entries-trashed ()
  "A Note in the server's trash is trashed, in its local trash's words.
Its text in its trash file; its base trashed; and, held where it was by
the Note itself and then deleted here, gone from disk too."
  (let ((in (techo-sync-test-at-rest :base techo-sync-test-trashed-base :file "/n/n.org_trash"
                                     :trash '(:from "/n/n.org"))))
    (should (equal (techo-sync-test-missing in :move "M") '(trashed . "M")))
    (should (equal (techo-sync-test-missing in)
                   '(trashed . "in the server's trash; its text is in /n/n.org_trash")))
    (should (equal (techo-sync-test-missing in :there nil :move "M") '(trashed . "M"))))
  (should (equal (techo-sync-test-missing (techo-sync-test-at-rest :base techo-sync-test-trashed-base
                                                                   :review '(:words "w"))
                                          :there nil :move "kept here")
                 '(trashed . "in the server's trash, and its file is gone from disk too: the \
text it last saved is kept only in Techo's record of it")))
  (should (equal (techo-sync-test-missing (techo-sync-test-at-rest :base techo-sync-test-trashed-base
                                                                   :review '(:words "w") :save nil)
                                          :there nil :move "kept here")
                 '(trashed . "in the server's trash, and its file is gone from disk too: \
nothing of it is kept here"))))

(ert-deftest techo-sync-test-missing-entries-purged ()
  "A Note purged on the server is purged, in its local trash's words.
Kept where it was by the Note itself and then deleted here: gone from
disk too.  Its text in its trash: M2d1's words, whether there or not."
  (let ((purged (techo-sync-test-at-rest :gone "its node was deleted on the server (purge)"
                                         :purged t)))
    (should (equal (techo-sync-test-missing purged :move "M") '(purged . "M")))
    (should (equal (techo-sync-test-missing purged)
                   '(purged . "purged on the server; its text is kept in /n/n.org")))
    (should (equal (techo-sync-test-missing purged :there nil :move "kept here")
                   '(purged . "purged on the server, and its file is gone from disk too: the \
text it last saved is kept only in Techo's record of it")))
    (should (equal (techo-sync-test-missing (plist-put (copy-sequence purged) :trash '(:from "/n/x"))
                                            :there nil :move "M")
                   '(purged . "M")))))

(ert-deftest techo-sync-test-missing-entries-gone ()
  "A Note a read's 404 marked is gone: its text kept, or gone from disk too."
  (let ((gone (techo-sync-test-at-rest :gone "its node read answered 404 not_found")))
    (should (equal (techo-sync-test-missing gone)
                   '(gone . "the server does not hold it (its node read answered 404 not_found); \
its text is kept in /n/n.org")))
    (should (equal (techo-sync-test-missing gone :there nil)
                   '(gone . "the server does not hold it (its node read answered 404 not_found), \
and its file is gone from disk too: the text it last saved is kept only in Techo's record of it")))))

(ert-deftest techo-sync-test-missing-entries-held ()
  "A move owed to or from a local trash that waits is held, in its words."
  (should (equal (techo-sync-test-missing (techo-sync-test-at-rest :base techo-sync-test-trashed-base)
                                          :held t :move "HOLD")
                 '(held . "HOLD"))))

(ert-deftest techo-sync-test-missing-entries-precedence ()
  "A Note that fits two kinds is the first that fits.
Unavailable, held, purged, trashed, gone, deleted."
  (cl-flet ((kind (record &rest facts) (car (apply #'techo-sync-test-missing record facts))))
    (should (equal (list (kind (techo-sync-test-at-rest :purged t :gone "g" :trash '(:from "/n/x"))
                               :dir 'absent :held t :there nil)
                         (kind (techo-sync-test-at-rest :purged t :gone "g"
                                                        :base techo-sync-test-trashed-base)
                               :held t :move "M")
                         (kind (techo-sync-test-at-rest :purged t :gone "g" :trash '(:from "/n/x")
                                                        :base techo-sync-test-trashed-base))
                         (kind (techo-sync-test-at-rest :gone "g" :base techo-sync-test-trashed-base))
                         (kind (techo-sync-test-at-rest :gone "g") :there nil))
                   '(unavailable held purged trashed gone)))))

(defun techo-sync-test-restore-facts (&rest changes)
  "Return the facts of a restore nothing stops: n.org deleted, at rest.
CHANGES, a plist, change them."
  (let ((facts (list :name "n.org" :record (techo-sync-test-at-rest) :dir 'there :where "/n/"
                     :there nil :writable t :buffers nil :signed-in t)))
    (cl-loop for (key value) on changes by #'cddr
             do (setq facts (plist-put facts key value)))
    facts))

(ert-deftest techo-sync-test-restore-problem-each-cause ()
  "A restore goes only for a file deleted here, its Note at rest.
Else words say why.
Each cause in the order judged: no Note; the directory not there,
remote or unreadable; something at the name; a buffer on it; a
read-only directory; purged, gone, in the local trash or the server's;
signed out."
  (should-not (techo-sync-restore-problem (techo-sync-test-restore-facts)))
  ;; An empty directory, with the prefix: the person says they emptied it.
  (should-not (techo-sync-restore-problem (techo-sync-test-restore-facts :dir 'empty :anyway t)))
  (pcase-dolist (`(,changes ,words)
                 `(((:record nil) "n.org is not a Note Techo syncs: there is nothing to restore")
                   ((:dir absent) "n.org cannot be restored: its directory, /n/, is not there \
\(unmounted?): mount it again; if you deleted it, making it again lets a restore go")
                   ((:dir absent :anyway t) "n.org cannot be restored: its directory, /n/, is not \
there (unmounted?): mount it again; if you deleted it, making it again lets a restore go")
                   ((:dir empty) "n.org cannot be restored: its directory, /n/, is empty \
\(unmounted?): mount it again; if you emptied it yourself, C-u M-x techo-restore-local-copy (C-u \
r in M-x techo-missing) restores it anyway")
                   ((:dir remote) "n.org cannot be restored: its directory, /n/, is remote, and \
Techo does not look there")
                   ((:dir unreadable) "n.org cannot be restored: its directory, /n/, cannot be read")
                   ((:there t) "n.org is there on disk: there is nothing to restore")
                   ((:buffers (("n.org<2>" . t))) "n.org is open in buffer n.org<2>: save it, \
which brings the file back, or kill it, then restore it")
                   ((:buffers (("n.org" . nil))) "n.org is open in buffer n.org, which does not \
hold the Note: kill it, then restore it")
                   ((:writable nil) "n.org cannot be restored: its directory, /n/, is read-only: \
make it writable, then restore it")
                   ((:record ,(techo-sync-test-at-rest :gone "g" :purged t))
                    "n.org was purged on the server: there is no version of it there to restore")
                   ((:record ,(techo-sync-test-at-rest :gone "a 404"))
                    "the server does not hold n.org (a 404): there is no version of it there to \
restore")
                   ((:record ,(techo-sync-test-at-rest :base techo-sync-test-trashed-base
                                                      :file "/n/n.org_trash"
                                                      :trash '(:from "/n/n.org")))
                    "n.org is in the server's trash, its text in /n/n.org_trash: it comes back by \
itself if untrashed there")
                   ((:record ,(techo-sync-test-at-rest :base techo-sync-test-trashed-base))
                    "n.org is in the server's trash: untrash it there, then restore it")
                   ((:record ,(techo-sync-test-at-rest :base '(:revision 3 :state "active" :parent nil
                                                                :content-type "text/markdown")))
                    "n.org cannot be restored: its content is text/markdown, which Techo does not \
write into an Org file")
                   ((:signed-in nil) "n.org cannot be restored while signed out: log in first \
\(M-x techo-sync-login)")))
    (should (equal (list changes (techo-sync-restore-problem
                                  (apply #'techo-sync-test-restore-facts changes)))
                   (list changes words)))))

(ert-deftest techo-sync-test-restore-problem-what-the-record-holds ()
  "A restore never goes over what the record holds: each is said.
A stop, two files, a review, a write not acknowledged, a create not
settled, a request out or given up, an edit not sent, another request
not settled (the owner's decision, 2026-12-17)."
  (pcase-dolist (`(,changes ,words)
                 '(((:stopped "why") "it is stopped (why); OUT")
                   ((:conflict "/n/m.org") "its ID is in two files, the other m.org; OUT")
                   ((:review (:words "w")) "it is in review, and resolving it needs its file; OUT")
                   ((:intent (:before "a")) "a write of the server's version into n.org is not \
acknowledged yet: the next poll tries again")
                   ((:machine create)
                    "the server has not taken it yet; once it has, it can be restored")
                   ((:base nil) "the server has not taken it yet; once it has, it can be restored")
                   ((:in-flight 7) "a request of it is out: restore it once it is answered")
                   ((:owed (:kind put)) "a request of it is out: restore it once it is answered")
                   ((:state merging :save (:body "mine\n" :title "t" :tags []))
                    "its edit met a newer version on the server, and their merge waits for its \
file; OUT")
                   ((:state refused :save (:body "mine\n" :title "t" :tags []))
                    "the server refused its last edit, which a restore would replace; OUT")
                   ((:save (:body "mine\n" :title "t" :tags []))
                    "it holds an edit not sent yet, which goes to the server first: restore it \
once that is answered")
                   ((:given-up ((:rid "r"))) "a request of it was given up, and is not settled \
yet; OUT")
                   ((:tag-ack ("x")) "a request of it is not settled (`idle'); OUT")
                   ((:state waiting) "a request of it is not settled (`waiting'); OUT")))
    (should (equal (list changes (techo-sync-restore-problem
                                  (techo-sync-test-restore-facts
                                   :record (apply #'techo-sync-test-at-rest changes))))
                   (list changes
                         (concat "n.org cannot be restored now: "
                                 (string-replace "OUT" "put the Note's file back under its name, \
or forget the Note: visit n.org, then M-x techo-sync-forget" words)))))))

(ert-deftest techo-sync-test-restore-node-problem-each-cause ()
  "The node read for a restore is written only active, under the same parent."
  (let ((base '(:revision 1 :state "active" :parent nil)))
    (should-not (techo-sync-restore-node-problem "n.org" base '(:state "active" :parent nil)))
    (should (equal (techo-sync-restore-node-problem
                    "n.org" base '(:state "active" :parent nil :content-type "text/markdown"))
                   "n.org was not restored: its content is text/markdown, which Techo does not \
write into an Org file"))
    (should (equal (list (techo-sync-restore-node-problem "n.org" base nil)
                         (techo-sync-restore-node-problem "n.org" base '(:state "trashed" :parent nil))
                         (techo-sync-restore-node-problem "n.org" base '(:state "archived" :parent nil))
                         (techo-sync-restore-node-problem "n.org" base '(:state "active" :parent "p")))
                   '("n.org was not restored: its read showed no node"
                     "n.org was not restored: it is in the server's trash; untrash it there, then \
restore it"
                     "n.org was not restored: it was archived or moved on the server, which Techo \
does not take yet"
                     "n.org was not restored: it was archived or moved on the server, which Techo \
does not take yet")))))

(ert-deftest techo-sync-test-restore-text-is-enrolments-drawer-and-the-servers-version ()
  "A restored file is enrolment's drawer and the server's version.
The server's title, tags, TECHO_AT and body.
No tags: no tags line, as enrolment writes none.  An empty title: no
title line.  A version Org cannot hold is refused."
  (let ((node (lambda (&rest fields)
                ;; As the shell reads one: through the JSON of an answer.
                (techo-sync--node (techo-sync--json (techo-sync-test-answer
                                                     200 (techo-sync-test-node
                                                          techo-sync-test-id 2 fields))))))
        (drawer (concat ":PROPERTIES:\n:ID: " techo-sync-test-id
                        "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n")))
    (should (equal (list (techo-sync-restore-text techo-sync-test-id (funcall node))
                         (techo-sync-restore-text techo-sync-test-id
                                                  (funcall node '(tags . ["a" "b"])
                                                           '(props . ((at . "2026-12-01")))))
                         (techo-sync-restore-text techo-sync-test-id (funcall node '(title . ""))))
                   (list (list :text (concat drawer ":END:\n#+title: Shopping\n* apples\n"))
                         (list :text (concat drawer ":TECHO_TAGS: [\"a\",\"b\"]\n:TECHO_AT: \
2026-12-01\n:END:\n#+title: Shopping\n* apples\n"))
                         (list :text (concat drawer ":END:\n* apples\n")))))
    (should (plist-get (techo-sync-restore-text techo-sync-test-id
                                                (funcall node '(body . "#+title: inside\n")))
                       :refused))))

(ert-deftest techo-sync-test-restore-text-refusals-are-said-plainly ()
  "Why the server's version cannot be written is said with no rule's name."
  (let ((node (lambda (&rest fields)
                (techo-sync--node (techo-sync--json (techo-sync-test-answer
                                                     200 (techo-sync-test-node
                                                          techo-sync-test-id 2 fields)))))))
    (should (equal (mapcar (lambda (fields)
                             (techo-sync--unwritable-words
                              (techo-sync-restore-text techo-sync-test-id
                                                       (apply node fields))))
                           '(((title . "two\nlines")) ((body . "a\0b\n"))
                             ((body . "#+title: inside\n"))
                             ((body . "* t\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"))))
                   '("its title holds a line break, which an Org file cannot hold"
                     "it holds the character U+0000, which an Org file cannot hold"
                     "its body holds a title line, which Techo cannot write into an Org file as body"
                     "its body holds a clock or a logbook line, which Techo cannot write into an Org \
file as body")))))

;;;; The missing list and restore (M2d2): the shell

(defun techo-sync-test-made-by-hand (&optional file plain fields)
  "Make FILE, n.org by default, the way a person does, and have it created.
It is made beside another file of the person's, other.org, as a notes
directory holds more than one file: a directory found empty is taken as
one not mounted (M2d2).  PLAIN, its text before the enrolment, is a
comment line, a title and a body by default: it is visited, enrolled,
whose ID is `techo-sync-test-id', and saved, and the buffer killed.
The create is answered: revision 1, the server's title \"Shopping\"
and body \"* apples\\n\", or FIELDS, an alist, change them.  Return
the file's bytes."
  (let ((file (or file "n.org")))
    (write-region "#+title: Mine\n" nil (expand-file-name "other.org" (file-name-directory
                                                                       (expand-file-name file)))
                  nil 'silent)
    (write-region (or plain "# mine alone\n#+title: Shopping\n* apples\n") nil file nil 'silent)
    (let ((buffer (find-file-noselect file)) (after-save-hook nil))
      (unwind-protect
          (with-current-buffer buffer
            (cl-letf (((symbol-function 'techo-sync-uuid)
                       (lambda (&optional _) techo-sync-test-id)))
              (techo-sync-enrol))
            (let ((make-backup-files nil)) (save-buffer)))
        (kill-buffer buffer)))
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                        techo-sync-test-id 1 fields)))
    (should (eq (plist-get (techo-sync-test-record) :state) 'idle))
    (techo-sync-test-bytes file)))

(defun techo-sync-test-restored-text (title body)
  "Return the text of a restored n.org with TITLE and BODY.
Enrolment's drawer, no tags line."
  (concat ":PROPERTIES:\n:ID: " techo-sync-test-id "\n:TECHO_KIND: note\n\
:TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: " title "\n" body))

(defun techo-sync-test-sent-since (count)
  "Return the requests the fake took after the first COUNT: (METHOD URL)."
  (mapcar (lambda (r) (list (plist-get r :method) (plist-get r :url)))
          (nthcdr count techo-sync-test-sent)))

(ert-deftest techo-sync-test-missing-lists-a-deleted-file-and-sends-nothing ()
  "A Note's file deleted here is listed deleted; nothing is sent or stored.
The list is the command's value and its buffer's rows.  With none
missing, the person is told so."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (let ((record (techo-sync-test-record)) (sent (length techo-sync-test-sent)))
      (setq techo-sync-log nil)
      (unwind-protect
          (progn
            (should-not (techo-missing))
            (techo-sync-test-told-once "\\`no Note Techo syncs is missing here\\'")
            (delete-file "n.org")
            (let ((entries (techo-missing)))
              (should (equal entries (list (list techo-sync-test-id "n.org" (file-truename "n.org")
                                                 'deleted "missing here (deleted, renamed or moved); \
the server keeps it"))))
              (with-current-buffer techo-missing-buffer
                (goto-char (point-min))
                (should (equal (list major-mode (tabulated-list-get-id)
                                     (tabulated-list-get-entry))
                               (list 'techo-missing-mode (car entries)
                                     (vector "n.org" (abbreviate-file-name (file-truename "n.org"))
                                             "missing here (deleted, renamed or moved); the server \
keeps it"))))
                ;; The header says what the list holds.
                (should (equal (car (aref tabulated-list-format 2))
                               "Why: missing here, or trashed, purged or gone on the server"))))
            (should (equal (list (length techo-sync-test-sent) techo-sync-test-wire
                                 (techo-sync-test-record) (techo-sync-test-told "missing here"))
                           (list sent nil record 1))))
        (kill-buffer techo-missing-buffer)))))

(ert-deftest techo-sync-test-missing-says-what-behind-says-of-a-local-trash ()
  "A Note in its local trash, purged, or whose move waits: behind's words.
The list says what `techo-sync-behind' says."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (unwind-protect
        (progn
          (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
          (let ((entry (car (techo-missing))))
            (should (equal (list (nth 3 entry) (nth 4 entry) (nth 2 entry))
                           (list 'trashed (techo-sync-behind "n.org")
                                 (file-truename "n.org_trash")))))
          (techo-sync-test-polled (techo-sync-test-purge-item 2 3))
          (let ((entry (car (techo-missing))))
            (should (equal (list (nth 3 entry) (nth 4 entry))
                           (list 'purged (techo-sync-behind "n.org"))))))
      (kill-buffer techo-missing-buffer)))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
                 (let ((entry (car (techo-missing))))
                   (should (equal (list (nth 3 entry) (nth 4 entry))
                                  (list 'held (techo-sync-behind "n.org"))))
                   (should (string-search "is open in buffer" (nth 4 entry)))))
        (kill-buffer buffer)
        (kill-buffer techo-missing-buffer)))))

(ert-deftest techo-sync-test-missing-keys-visit-restore-and-list-again ()
  "On a row: RET visits an entry's file, and says a deleted one has none.
r restores a deleted one, and refuses any other, saying why; g lists
again.  The keys are called as the person presses them."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-missing)
    (unwind-protect
        (with-current-buffer techo-missing-buffer
          (goto-char (point-min))
          (setq techo-sync-log nil)
          (funcall (keymap-lookup techo-missing-mode-map "RET"))
          (techo-sync-test-told-once "\\`n\\.org is missing here, so there is no file to visit: \
r restores the server's version\\'")
          (funcall (keymap-lookup techo-missing-mode-map "r"))
          (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
          (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 1)))
          (should (file-exists-p "n.org"))
          ;; The restore done took its row (M2d2 round 2); g lists again.
          (should-not tabulated-list-entries)
          (techo-sync-test-told-once "\\`no Note Techo syncs is missing here\\'")
          (delete-file "n.org")
          (funcall (keymap-lookup techo-missing-mode-map "g"))
          (should (equal (mapcar #'car tabulated-list-entries) (list (car (techo-missing))))))
      (kill-buffer techo-missing-buffer)))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (techo-missing)
    (let ((sent (length techo-sync-test-sent)) (trash (file-truename "n.org_trash")))
      (unwind-protect
          (with-current-buffer techo-missing-buffer
            (goto-char (point-min))
            (setq techo-sync-log nil)
            (funcall (keymap-lookup techo-missing-mode-map "r"))
            (techo-sync-test-told-once "\\`n\\.org cannot be restored from here: n\\.org was trashed \
on the server: its text is in .*/n\\.org_trash, and it comes back if untrashed; only a file \
deleted here is restored\\'")
            (should (equal (length techo-sync-test-sent) sent))
            (funcall (keymap-lookup techo-missing-mode-map "RET"))
            (should (equal (buffer-file-name) trash))
            (kill-buffer))
        (kill-buffer techo-missing-buffer)))))

(ert-deftest techo-sync-test-restore-writes-the-servers-version-and-rests ()
  "A file deleted here is restored: one read, labelled a restore, then the file.
Made by enrolment, the file held a comment the server never had: the
restored file holds the drawer enrolment makes and the server's title
and body, with no tags line, and the person is told what is not back.
The Note rests on that revision; it is not listed, nor behind; the
page's item for it is held, and nothing more is sent."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (setq techo-sync-log nil)
    (let ((sent (length techo-sync-test-sent)))
      (should (techo-restore-local-copy "n.org"))
      (should (equal (list (techo-sync-test-sent-since sent) (plist-get techo-sync--out :label))
                     (list (list (list "GET" (techo-sync-test-node-url))) "restore n.org")))
      (techo-sync-test-told-once "\\`n\\.org: the server's version is read, then written to \
.*/n\\.org\\'")
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((title . "Errands")
                                                            (body . "* apples\n* bread\n")))))
      (let ((text (techo-sync-test-bytes "n.org")) (record (techo-sync-test-record)))
        (should (equal text (techo-sync-test-restored-text "Errands" "* apples\n* bread\n")))
        (should (equal (list (plist-get (plist-get record :base) :revision)
                             (plist-get (plist-get record :base) :title)
                             (plist-get record :intent) (plist-get record :hash)
                             (plist-get record :agreed-hash) (techo-sync-pending-p record)
                             (plist-get record :behind) (plist-get record :state)
                             (techo-sync-field :enrolled) techo-sync--restoring)
                       (list 2 "Errands" nil (techo-sync-test-hash text) (techo-sync-test-hash text)
                             nil nil 'idle (list (file-truename "n.org")) nil))))
      (techo-sync-test-told-once "\\`n\\.org is restored from the server's revision 2; what was \
never on the server, such as comment lines above its drawer and properties Techo does not \
sync, is not back\\'")
      (should-not (techo-missing))
      (should-not (techo-sync-behind "n.org"))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (should (equal (list (techo-sync-test-sent-since sent) techo-sync-test-wire)
                     (list (list (list "GET" (techo-sync-test-node-url))
                                 (list "GET" (techo-sync-test-page-url "c0")))
                           nil))))
    (kill-buffer techo-missing-buffer)))

(defun techo-sync-test-restore-refused (words &optional file)
  "Restore FILE, n.org by default: check nothing is sent or changed.
And that WORDS are told once.
WORDS is a regexp.  Return nil."
  (let ((record (techo-sync-test-record)) (sent (length techo-sync-test-sent)))
    (setq techo-sync-log nil)
    (should-not (techo-restore-local-copy (or file "n.org")))
    (should (equal (list (length techo-sync-test-sent) techo-sync-test-wire (techo-sync-test-record)
                         techo-sync--restoring)
                   (list sent nil record nil)))
    (techo-sync-test-told-once words)))

(ert-deftest techo-sync-test-restore-refuses-a-file-that-is-there ()
  "Something at the name is never replaced: a file, or a dangling link."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-restore-refused "\\`n\\.org is there on disk: there is nothing to restore\\'")
    (delete-file "n.org")
    (make-symbolic-link "nowhere" "n.org")
    (techo-sync-test-restore-refused "\\`n\\.org is there on disk: there is nothing to restore\\'")
    (should (equal (file-symlink-p "n.org") "nowhere"))))

(ert-deftest techo-sync-test-restore-refuses-an-unavailable-directory ()
  "A directory not there, or one that cannot be read, is no deletion: refused."
  (techo-sync-test-session
    (make-directory "d")
    (techo-sync-test-made-by-hand "d/n.org")
    (delete-directory "d" t)
    (techo-sync-test-restore-refused "\\`n\\.org cannot be restored: its directory, .*/d/, is not \
there (unmounted\\?): mount it again; if you deleted it, making it again lets a restore go\\'"
                                     "d/n.org")
    (should-not (file-exists-p "d")))
  (techo-sync-test-session
    (make-directory "d")
    (techo-sync-test-made-by-hand "d/n.org")
    (delete-file "d/n.org")
    (set-file-modes "d" #o000)
    (unwind-protect
        (techo-sync-test-restore-refused "\\`n\\.org cannot be restored: its directory, .*/d/, \
cannot be read\\'" "d/n.org")
      (set-file-modes "d" #o755))
    (should-not (file-exists-p "d/n.org"))))

(ert-deftest techo-sync-test-restore-refuses-a-read-only-directory ()
  "A read-only directory, where the file cannot be made: refused, saying so."
  (techo-sync-test-session
    (make-directory "d")
    (techo-sync-test-made-by-hand "d/n.org")
    (delete-file "d/n.org")
    (set-file-modes "d" #o555)
    (unwind-protect
        (techo-sync-test-restore-refused "\\`n\\.org cannot be restored: its directory, .*/d/, is \
read-only: make it writable, then restore it\\'" "d/n.org")
      (set-file-modes "d" #o755))))

(ert-deftest techo-sync-test-restore-refuses-a-buffer-on-the-path ()
  "A buffer on the deleted file holds it: saving it brings the file back."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (delete-file "n.org")
            (techo-sync-test-restore-refused "\\`n\\.org is open in buffer n\\.org: save it, which \
brings the file back, or kill it, then restore it\\'"))
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-save-brings-a-deleted-file-back ()
  "A buffer left on a deleted file brings it back when saved, unmodified too.
The save is an enrolled Note's ordinary save: nothing changed, nothing
is sent, and the file is listed no more."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (let ((bytes (techo-sync-test-bytes "n.org")) (buffer (find-file-noselect "n.org"))
          (after-save-hook (list #'techo-sync--after-save))
          (sent (length techo-sync-test-sent)))
      (unwind-protect
          (progn
            (delete-file "n.org")
            (should (eq (nth 3 (car (techo-missing))) 'deleted))
            (with-current-buffer buffer
              (should-not (buffer-modified-p))
              (let ((make-backup-files nil)) (save-buffer)))
            (should (equal (list (techo-sync-test-bytes "n.org") (techo-missing)
                                 (plist-get (techo-sync-test-record) :hash)
                                 (plist-get (techo-sync-test-record) :state)
                                 (length techo-sync-test-sent))
                           (list bytes nil (techo-sync-test-hash bytes) 'idle sent))))
        (kill-buffer buffer)
        (kill-buffer techo-missing-buffer)))))

(ert-deftest techo-sync-test-restore-refuses-a-gone-or-purged-note ()
  "A Note the server does not hold, gone by a 404 or purged: no read is sent."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 2 2))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (delete-file "n.org")
    (techo-sync-test-restore-refused "\\`the server does not hold n\\.org (its node read answered \
404 not_found): there is no version of it there to restore\\'"))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-polled (techo-sync-test-purge-item 1 3))
    (should (file-exists-p "n.org_trash"))
    (techo-sync-test-restore-refused "\\`n\\.org was purged on the server: there is no version of \
it there to restore\\'")))

(ert-deftest techo-sync-test-restore-refuses-a-trashed-note ()
  "A Note in the server's trash is not restored, in its trash or deleted here.
Its trash brings it back; its node read trashed writes nothing."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (techo-sync-test-restore-refused "\\`n\\.org is in the server's trash, its text in \
.*/n\\.org_trash: it comes back by itself if untrashed there\\'"))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (should (equal (plist-get (plist-get (techo-sync-test-record) :base) :state) "trashed"))
    (techo-sync-test-restore-refused "\\`n\\.org is in the server's trash: untrash it there, then \
restore it\\'"))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (should (techo-restore-local-copy "n.org"))
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((state . "trashed")))))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record)) (list nil record)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: it is in the server's trash; \
untrash it there, then restore it\\'"))))

(ert-deftest techo-sync-test-restore-refuses-an-archived-node ()
  "A node read archived is not written: Techo does not take an archive yet."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((state . "archived")))))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record)) (list nil record)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: it was archived or moved on the \
server, which Techo does not take yet\\'"))))

(ert-deftest techo-sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop ()
  "What the record holds is said, and no read goes.
An edit refused, one out, a stop."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
    (delete-file "n.org")
    (techo-sync-test-restore-refused "\\`n\\.org cannot be restored now: the server refused its \
last edit, which a restore would replace; put the Note's file back under its name, or forget the \
Note: visit n\\.org, then M-x techo-sync-forget\\'"))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)) (put (car techo-sync-test-wire)))
      (setq techo-sync-log nil)
      (should-not (techo-restore-local-copy "n.org"))
      (should (equal (list techo-sync-test-wire (techo-sync-test-record)) (list (list put) record)))
      (techo-sync-test-told-once "\\`n\\.org cannot be restored now: a request of it is out: \
restore it once it is answered\\'")))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-stop-by-another-id)
    (delete-file "n.org")
    (techo-sync-test-restore-refused "\\`n\\.org cannot be restored now: it is stopped (")))

(ert-deftest techo-sync-test-restore-refuses-signed-out-or-a-file-not-synced ()
  "Signed out, or a file no Note is in: refused, nothing sent."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (setq techo-sync--key nil)
    (techo-sync-test-restore-refused "\\`n\\.org cannot be restored while signed out: log in first \
(M-x techo-sync-login)\\'")
    (techo-sync-test-key-again)
    (techo-sync-test-restore-refused "\\`x\\.org is not a Note Techo syncs: there is nothing to \
restore\\'" "x.org")))

(ert-deftest techo-sync-test-restore-asked-twice-reads-once ()
  "A restore asked again while its read is out is not asked twice."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (should (techo-restore-local-copy "n.org"))
    (setq techo-sync-log nil)
    (should-not (techo-restore-local-copy "n.org"))
    (techo-sync-test-told-once "\\`n\\.org is being restored already\\'")
    (should (equal (length techo-sync-test-wire) 1))))

(ert-deftest techo-sync-test-restore-answers-that-write-nothing ()
  "No answer, a 503, a 401, a 409, another mark: nothing written, each said.
A 404 marks the Note gone, as any read's does; it is then listed gone."
  (pcase-dolist (`(,answer ,words)
                 `(((:error timeout) "\\`n\\.org was not restored: its read got no answer Techo \
can take (timeout): run M-x techo-restore-local-copy again\\'")
                   (,(techo-sync-test-answer 503 '((code . "unavailable")))
                    "\\`n\\.org was not restored: its read got no answer Techo can take (503 \
unavailable): run M-x techo-restore-local-copy again\\'")
                   (,(techo-sync-test-answer 401 '((code . "unauthorized")))
                    "\\`n\\.org was not restored: the server refused the key (401): log in again, \
then restore it\\'")
                   (,(techo-sync-test-answer 409 '((code . "wrong_state")))
                    "\\`n\\.org was not restored: its read answered 409 wrong_state\\'")
                   (,(techo-sync-test-marked techo-sync-test-m1
                                             (techo-sync-test-answer
                                              200 (techo-sync-test-node techo-sync-test-id 2)))
                    "\\`n\\.org was not restored: the server's database changed meanwhile, and \
Techo syncs with it first; restore it again once that is done\\'")))
    (techo-sync-test-session
      (techo-sync-test-made-by-hand)
      (delete-file "n.org")
      (let ((record (techo-sync-test-record)))
        (techo-restore-local-copy "n.org")
        (setq techo-sync-log nil)
        (techo-sync-test-reply answer)
        (should (equal (list words (file-exists-p "n.org") (techo-sync-test-record)
                             techo-sync--restoring)
                       (list words nil record nil)))
        (techo-sync-test-told-once words))))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-restore-local-copy "n.org")
    (setq techo-sync-log nil)
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (should (equal (list (plist-get (techo-sync-test-record) :gone)
                         (plist-get (techo-sync-test-record) :purged) (file-exists-p "n.org")
                         (nth 3 (car (techo-missing))))
                   '("its node read answered 404 not_found" nil nil gone)))
    (techo-sync-test-told-once "\\`n\\.org was not restored: the server holds no version of it\\'")
    (kill-buffer techo-missing-buffer)))

(ert-deftest techo-sync-test-restore-never-replaces-a-file-made-meanwhile ()
  "A file made while the read was out, or just before the file is made, is kept.
Judged again at the answer: refused.  Made in between: the link
refuses it, the file keeps its bytes, nothing is restored, no
temporary file is left, and the person is told."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (write-region "theirs\n" nil "n.org" nil 'silent)
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 2)))
      (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-record))
                     (list "theirs\n" record)))
      (techo-sync-test-told-once "\\`n\\.org is there on disk: there is nothing to restore\\'")))
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)) (link (symbol-function 'add-name-to-file)))
      (techo-restore-local-copy "n.org")
      (setq techo-sync-log nil)
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (write-region "theirs\n" nil "n.org" nil 'silent)
                   (apply link args))))
        (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                            techo-sync-test-id 2))))
      (should (equal (list (techo-sync-test-bytes "n.org")
                           (techo-sync-test-without :intent (techo-sync-test-record))
                           (plist-get (techo-sync-test-record) :intent)
                           (directory-files "." nil "\\`\\.techo-write-"))
                     (list "theirs\n" (techo-sync-test-without :intent record) nil nil)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: what is at its name now is not \
what Techo wrote there (another program made it, or it was changed before Techo's write was \
acknowledged), so Techo keeps it as it is and takes nothing from it\\'"))))

(ert-deftest techo-sync-test-restore-takes-a-newer-revision-waiting ()
  "A Note behind, its file deleted, takes the server's version now.
It is no longer behind."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 3 3))
    (should (equal (techo-sync-test-behind :revision) 3))
    (should (string-search "techo-restore-local-copy" (techo-sync-behind "n.org")))
    (techo-restore-local-copy "n.org")
    (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                        techo-sync-test-id 3
                                                        '((body . "* three\n")))))
    (should (equal (list (techo-sync-test-bytes "n.org")
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (techo-sync-test-behind) (techo-sync-behind "n.org"))
                   (list (techo-sync-test-restored-text "Shopping" "* three\n") 3 nil nil)))))

(defvar techo-sync-test-written nil
  "Each file the worker wrote, with how many times: (TRUENAME . COUNT).")

(defun techo-sync-test-writes-of (file)
  "Return how many times the worker wrote FILE: a create or a write.
For `techo-sync-test-counting'."
  (alist-get (file-truename file) techo-sync-test-written 0 nil #'equal))

(defmacro techo-sync-test-counting (&rest body)
  "Run BODY, counting how many times the worker made or wrote each file."
  (declare (indent 0) (debug t))
  `(let ((techo-sync-test-written nil)
         (counter (lambda (file &rest _)
                    (cl-incf (alist-get (file-truename file) techo-sync-test-written 0 nil
                                        #'equal)))))
     (advice-add 'techo-note-write :before counter)
     (advice-add 'techo-note-create :before counter)
     (unwind-protect (progn ,@body)
       (advice-remove 'techo-note-write counter)
       (advice-remove 'techo-note-create counter))))

(ert-deftest techo-sync-test-restore-while-a-page-is-under-way-writes-once ()
  "A restore asked while the feed's page is applied waits, then writes once.
The page's item for the deleted file holds the Note behind, with no
read; the other Note's read is answered; then the restore's read
goes, and its file is written once."
  (techo-sync-test-session
    (techo-sync-test-counting
      (techo-sync-test-made-by-hand)
      (make-directory "o")
      (write-region "#+title: Shopping\n* apples\n" nil "o/o.org" nil 'silent)
      (let ((buffer (find-file-noselect "o/o.org")) (after-save-hook nil))
        (unwind-protect
            (with-current-buffer buffer
              (cl-letf (((symbol-function 'techo-sync-uuid)
                         (lambda (&optional _) techo-sync-test-other-id)))
                (techo-sync-enrol))
              (let ((make-backup-files nil)) (save-buffer)))
          (kill-buffer buffer)))
      (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                          techo-sync-test-other-id 1)))
      (delete-file "n.org")
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-both-changed))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
      (should (techo-restore-local-copy "n.org"))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
      (techo-sync-test-reply (techo-sync-test-other-read))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((body . "* two\n")))))
      (should (equal (list (techo-sync-test-writes-of "n.org") (techo-sync-test-writes-of "o/o.org")
                           (techo-sync-test-bytes "n.org") (techo-sync-test-behind)
                           techo-sync-test-wire (techo-sync-feed-stop))
                     (list 1 1 (techo-sync-test-restored-text "Shopping" "* two\n") nil nil nil))))))

(ert-deftest techo-sync-test-restore-while-a-catch-up-read-is-out-writes-once ()
  "A restore asked while the Note's own catch-up read is out writes once.
That read meets the file gone and writes nothing; the restore's read
then goes before the page, and writes; the Note is read no more."
  (techo-sync-test-session
    (techo-sync-test-counting
      (techo-sync-test-made-by-hand)
      (let ((buffer (techo-sync-test-edited "n.org")))
        (techo-sync-poll)
        (techo-sync-test-reply (techo-sync-test-page 2 2))
        (should (equal (techo-sync-test-behind :revision) 2))
        (techo-sync-test-kill buffer))
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (delete-file "n.org")
      (should (techo-restore-local-copy "n.org"))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (equal (list (techo-sync-test-writes-of "n.org") (techo-sync-test-urls)
                           (plist-get techo-sync--out :label))
                     (list 0 (list (techo-sync-test-node-url)) "restore n.org")))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c1"))))
      (techo-sync-test-reply (techo-sync-test-empty-page 1))
      (should (equal (list (techo-sync-test-writes-of "n.org")
                           (techo-sync-test-bytes "n.org") (techo-sync-test-behind)
                           techo-sync-test-wire)
                     (list 1 (techo-sync-test-restored-text "Shopping" "* bread\n") nil nil))))))

(ert-deftest techo-sync-test-restore-of-a-note-to-settle-settles-it ()
  "A Note to read again since the feed started again is settled by its restore."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-store-put-record techo-sync--store techo-sync-test-id
                            (plist-put (techo-sync-test-record) :settle t))
    (techo-restore-local-copy "n.org")
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m0
                                                   (techo-sync-test-read-answer)))
    (should (equal (list (plist-get (techo-sync-test-record) :settle)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision)
                         (plist-get (techo-sync-test-record) :base-mark)
                         (techo-sync-test-bytes "n.org"))
                   (list nil 2 techo-sync-test-m0
                         (techo-sync-test-restored-text "Shopping" "* bread\n"))))))

(ert-deftest techo-sync-test-restore-during-the-wait ()
  "During the client-wide wait a restore tries the server first, with one probe.
Answered, the read goes.  While the server's Retry-After runs, nothing
is sent: the read goes at the wait's end, after its probe, with no
command.  The command does not wait for its answer, so the stopped
clock of these specs cannot hang it."
  (techo-sync-test-down
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer 500 '((code . "internal"))))
    (should (plist-get techo-sync--down :until))
    (should (techo-restore-local-copy "n.org"))
    (unless techo-sync-test-wire (techo-sync-test-wait-out))
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (list (techo-sync-test-urls) (plist-get techo-sync--out :label))
                   (list (list (techo-sync-test-node-url)) "restore n.org")))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (techo-sync-test-bytes "n.org")
                   (techo-sync-test-restored-text "Shopping" "* bread\n"))))
  (techo-sync-test-down
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-unavailable 5))
    (setq techo-sync-log nil techo-sync-test-now 1001)
    (should (techo-restore-local-copy "n.org"))
    (should-not techo-sync-test-wire)
    (should (equal (techo-sync-test-lines-shown)
                   (list (format "n.org: the server's version is read once the server answers, \
then written to %s" (abbreviate-file-name (file-truename "n.org")))
                         (format "the server answered 503 unavailable and asked Techo to wait 5 s: \
nothing is sent till %s; after that, a command tries the server at once"
                                 (techo-sync-test-till 1005)))))
    (should (techo-sync-busy-p))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (plist-get techo-sync--out :label) "restore n.org"))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (file-exists-p "n.org"))))

(ert-deftest techo-sync-test-enrol-refuses-a-local-trash-file ()
  "A Note's local trash is never enrolled: the buffer is left as it was.
Nothing is enrolled, and the person is told.  A file of the person's at
a name a trash would only take is enrolled as any file: a later trash
of that Note takes the name with its ID (slice M2d1)."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-polled (techo-sync-test-trash-item 1 2))
    (techo-sync-test-made-by-hand-refused "n.org_trash" "\\`Techo: n\\.org_trash holds the text \
of n\\.org, trashed or purged on the server: it is not enrolled, so nothing is ever sent from \
it\\'"))
  ;; A name a trash would only take is the person's own file: enrolled.
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (write-region "#+title: Mine\n" nil "n.org_trash" nil 'silent)
    (let ((buffer (find-file-noselect "n.org_trash")) (after-save-hook nil))
      (unwind-protect
          (with-current-buffer buffer
            (should (equal (condition-case refused (progn (techo-sync-enrol) 'enrolled)
                             (user-error (cadr refused)))
                           'enrolled))
            (should (member (file-truename "n.org_trash") (techo-sync-field :enrolled))))
        (with-current-buffer buffer (set-buffer-modified-p nil))
        (kill-buffer buffer)))))

(defun techo-sync-test-made-by-hand-refused (file words)
  "Enrol FILE in a buffer: check it is refused with WORDS, a regexp.
And that nothing is enrolled, and the buffer is as it was."
  (let ((buffer (find-file-noselect file)) (enrolled (techo-sync-field :enrolled))
        (after-save-hook nil))
    (unwind-protect
        (with-current-buffer buffer
          (let ((text (buffer-string)))
            (should (techo-sync-test-said words (cadr (should-error (techo-sync-enrol)
                                                                    :type 'user-error))))
            (should (equal (list (buffer-string) (buffer-modified-p) (techo-sync-field :enrolled))
                           (list text nil enrolled)))))
      (kill-buffer buffer))))

(ert-deftest techo-sync-test-missing-never-looks-in-a-remote-directory ()
  "A Note whose file is remote is unavailable; its directory is never looked in.
Nor does a restore of it look: it is refused.  Its record is put as it
is: enrolment never takes a remote file."
  (techo-sync-test-session
    (let ((remote "/ssh:nowhere.invalid:/n/n.org")
          (words "its directory, /ssh:nowhere.invalid:/n/, is remote, and Techo does not look \
there"))
      (techo-store-put-record techo-sync--store techo-sync-test-id
                              (techo-sync-test-at-rest :id techo-sync-test-id :file remote))
      (unwind-protect
          (should (equal (techo-missing)
                         (list (list techo-sync-test-id "n.org" remote 'unavailable words))))
        (kill-buffer techo-missing-buffer))
      (techo-sync-test-restore-refused (concat "\\`n\\.org cannot be restored: "
                                               (regexp-quote words) "\\'")
                                       remote)
      (should-not (and (fboundp 'tramp-list-connections) (tramp-list-connections))))))

(ert-deftest techo-sync-test-missing-judges-the-directory-cheaply ()
  "A directory is there, absent, remote, unreadable or empty: all cheap to know.
Absent, not a directory, or one that cannot be searched or read; a
remote one is never looked in; one with nothing in it, as an empty
mount point is.  An unreadable directory is never
looked in either: a file in it cannot even be asked about, so a Note
there is unavailable, not deleted, and listing it signals nothing."
  (techo-sync-test-session
    (make-directory "d")
    (write-region "x\n" nil "d/x" nil 'silent)
    (make-directory "e")
    (write-region "x\n" nil "f" nil 'silent)
    (make-directory "u")
    (set-file-modes "u" #o000)
    (unwind-protect
        (progn
          (should (equal (mapcar (lambda (dir)
                                   (condition-case nil (techo-sync--dir-status dir)
                                     (error 'signalled)))
                                 (list (expand-file-name "d/") (expand-file-name "none/")
                                       (expand-file-name "f/") (expand-file-name "u/")
                                       "/ssh:nowhere.invalid:/n/" (expand-file-name "e/")))
                         '(there absent absent unreadable remote empty)))
          (techo-store-put-record techo-sync--store techo-sync-test-id
                                  (techo-sync-test-at-rest :id techo-sync-test-id
                                                           :file (expand-file-name "u/n.org")))
          (should (equal (mapcar (lambda (entry) (nth 3 entry)) (techo-missing))
                         '(unavailable))))
      (set-file-modes "u" #o755)
      (when (get-buffer techo-missing-buffer) (kill-buffer techo-missing-buffer)))
    (should-not (and (fboundp 'tramp-list-connections) (tramp-list-connections)))))

(ert-deftest techo-sync-test-a-restore-waiting-out-the-wait-is-busy ()
  "A restore asked while the server's Retry-After runs is work waiting: busy.
Its read goes after the probe at the wait's end, and then nothing waits."
  (techo-sync-test-down
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (should (techo-restore-local-copy "n.org"))
    (techo-sync-test-reply (techo-sync-test-unavailable 5))
    (setq techo-sync-test-now 1001)
    (should (equal (list (file-exists-p "n.org") techo-sync-test-wire (and (techo-sync-busy-p) t))
                   '(nil nil nil)))
    (should (techo-restore-local-copy "n.org"))
    (should (equal (list techo-sync-test-wire (and (techo-sync-busy-p) t)) '(nil t)))
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (list (file-exists-p "n.org") techo-sync-test-wire (and (techo-sync-busy-p) t))
                   '(t nil nil)))))

(ert-deftest techo-sync-test-missing-lists-a-move-the-file-system-refused-as-held ()
  "A move the file system refused waits: held, in the words of its refusal."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (cl-letf (((symbol-function 'add-name-to-file)
               (lambda (&rest _) (signal 'file-error '("Adding new name" "Operation not permitted")))))
      (techo-sync-test-polled (techo-sync-test-trash-item 1 2)))
    (should (plist-get (techo-sync-test-record) :unmoved))
    (unwind-protect
        (let ((entry (car (techo-missing))))
          (should (equal (list (nth 3 entry) (nth 4 entry))
                         (list 'held (plist-get (plist-get (techo-sync-test-record) :unmoved)
                                                :words)))))
      (kill-buffer techo-missing-buffer))))

(ert-deftest techo-sync-test-restore-read-from-a-database-left-behind-writes-nothing ()
  "A read answered by a database the server no longer holds restores nothing."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-synced techo-sync-test-m0 (list techo-sync-test-m1))
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                     (techo-sync-test-read-answer)))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record)) (list nil record)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: its read came from a database the \
server no longer holds; restore it again\\'"))))

(ert-deftest techo-sync-test-a-restore-of-a-note-forgotten-meanwhile-sends-nothing ()
  "A restore asked during a Retry-After, its Note then forgotten: no read goes."
  (techo-sync-test-down
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-unavailable 5))
    (setq techo-sync-test-now 1001)
    (should (techo-restore-local-copy "n.org"))
    (techo-sync-forget "n.org")
    (techo-sync-test-wait-out)
    (techo-sync-test-probe (techo-sync-test-probe-answer))
    (should (equal (list (member (techo-sync-test-node-url) (techo-sync-test-urls))
                         techo-sync--restoring (file-exists-p "n.org"))
                   '(nil nil nil)))))

;;;; The missing list and restore (M2d2): round 2

(ert-deftest techo-sync-test-an-empty-directory-holds-its-restore-but-the-prefix ()
  "A Note whose directory is empty is unavailable: an empty mount point looks so.
Listed unavailable; the words of a newer revision waiting do not offer
the plain restore; a restore is refused, nothing sent or written.
With the prefix, the person says they emptied it: it restores, from
the command and from the list's `C-u r'."
  (techo-sync-test-session
    (make-directory "d")
    (techo-sync-test-made-by-hand "d/n.org")
    (delete-file "d/other.org")
    (delete-file "d/n.org")
    (let ((words (format "its directory, %s, is empty (unmounted?): mount it again; if you \
emptied it yourself, C-u M-x techo-restore-local-copy (C-u r in M-x techo-missing) restores it \
anyway" (abbreviate-file-name (file-name-as-directory (file-truename "d"))))))
      (unwind-protect
          (should (equal (mapcar (lambda (entry) (list (nth 3 entry) (nth 4 entry))) (techo-missing))
                         (list (list 'unavailable words))))
        (kill-buffer techo-missing-buffer))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-page 2 2))
      (should (equal (techo-sync-behind "d/n.org")
                     (concat "revision 2 waits: the file of an enrolled Note, n.org, is gone: "
                             words)))
      (techo-sync-test-restore-refused (concat "\\`n\\.org cannot be restored: "
                                               (regexp-quote words) "\\'")
                                       "d/n.org")
      (should-not (file-exists-p "d/n.org"))
      (should (techo-restore-local-copy "d/n.org" t))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (file-exists-p "d/n.org"))
      (should (equal (techo-sync-test-bytes "d/n.org")
                     (techo-sync-test-restored-text "Shopping" "* bread\n")))))
  (techo-sync-test-session
    (make-directory "d")
    (techo-sync-test-made-by-hand "d/n.org")
    (delete-file "d/other.org")
    (delete-file "d/n.org")
    (techo-missing)
    (unwind-protect
        (with-current-buffer techo-missing-buffer
          (goto-char (point-min))
          (funcall (keymap-lookup techo-missing-mode-map "r") '(4))
          (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))))
      (kill-buffer techo-missing-buffer))))

(defun techo-sync-test-merging-deleted ()
  "Make n.org by hand, body `techo-sync-test-fruit'; a save meets a 412; delete it.
The head is read, its line 3 changed: the Note is in `merging', its
merge waiting for its file."
  (techo-sync-test-made-by-hand nil (concat "#+title: Shopping\n" techo-sync-test-fruit)
                                `((body . ,techo-sync-test-fruit)))
  (techo-sync-test-refused-412 techo-sync-test-mine)
  (delete-file "n.org")
  (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
  (should (eq (plist-get (techo-sync-test-record) :state) 'merging)))

(defconst techo-sync-test-way-out
  "put the Note's file back under its name, or forget the Note: visit n.org, then M-x \
techo-sync-forget"
  "What the words of a held Note whose file was deleted say to do.")

(ert-deftest techo-sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it ()
  "A Note whose merge waits for its deleted file is not restored: words say so.
`techo-sync-behind', the merge's own wait, the list, a restore and a
resolve say what holds it, and the way out that works."
  (techo-sync-test-session
    (techo-sync-test-merging-deleted)
    (let ((hold (concat "its edit met a newer version on the server, and their merge waits \
for its file; " techo-sync-test-way-out)))
      (should (equal (techo-sync-behind "n.org")
                     (concat "the file of an enrolled Note, n.org, is gone, and it cannot be \
restored now: " hold)))
      (should (equal (plist-get (techo-sync-test-record) :apply-held)
                     (concat "the file of an enrolled Note, n.org, is gone, and it cannot be \
restored now: " hold)))
      (unwind-protect
          (should (equal (nth 4 (car (techo-missing)))
                         (concat "missing here (deleted, renamed or moved), and it cannot be \
restored now: " hold)))
        (kill-buffer techo-missing-buffer))
      (techo-sync-test-restore-refused (concat "\\`n\\.org cannot be restored now: "
                                               (regexp-quote hold) "\\'")))))

(ert-deftest techo-sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it ()
  "A Note in review whose file was deleted: no restore, and no resolve, either way.
Each says the file was deleted, what holds the Note, and the way out
that works."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand nil (concat "#+title: Shopping\n" techo-sync-test-fruit)
                                  `((body . ,techo-sync-test-fruit)))
    (techo-sync-test-refused-412 "* MINE\n* pears\n* plums\n* figs\n* limes\n")
    (techo-sync-test-head-read 2 '((body . "* THEIRS\n* pears\n* plums\n* figs\n* limes\n")))
    (should (eq (plist-get (techo-sync-test-record) :state) 'review))
    (delete-file "n.org")
    (let ((hold (concat "it is in review, and resolving it needs its file; "
                        techo-sync-test-way-out))
          (resolve (concat "\\`n\\.org was deleted here, and resolving its review needs its \
file: " (regexp-quote techo-sync-test-way-out) "\\'")))
      (should (equal (techo-sync-behind "n.org")
                     (concat "the file of an enrolled Note, n.org, is gone, and it cannot be \
restored now: " hold)))
      (unwind-protect
          (should (equal (nth 4 (car (techo-missing)))
                         (concat "missing here (deleted, renamed or moved), and it cannot be \
restored now: " hold)))
        (kill-buffer techo-missing-buffer))
      (techo-sync-test-restore-refused (concat "\\`n\\.org cannot be restored now: "
                                               (regexp-quote hold) "\\'"))
      (dolist (theirs '(nil t))
        (setq techo-sync-log nil)
        (techo-sync-resolve "n.org" theirs)
        (should (equal (list theirs techo-sync-test-wire (file-exists-p "n.org")
                             (techo-sync-test-told resolve))
                       (list theirs nil nil 1)))))))

(ert-deftest techo-sync-test-an-undo-of-a-deleted-file-says-so ()
  "Undoing a merge whose file was deleted says so, and the way out."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand nil (concat "#+title: Shopping\n" techo-sync-test-fruit)
                                  `((body . ,techo-sync-test-fruit)))
    (techo-sync-test-refused-412 techo-sync-test-mine)
    (techo-sync-test-head-read 2 `((body . ,techo-sync-test-theirs)))
    (techo-sync-test-reply (techo-sync-test-echoed
                            200 (techo-sync-test-node techo-sync-test-id 3
                                                      `((body . ,techo-sync-test-both)))))
    (should (plist-get (techo-sync-test-record) :merge))
    (delete-file "n.org")
    (setq techo-sync-log nil)
    (techo-sync-undo-merge "n.org")
    (techo-sync-test-told-once (concat "\\`n\\.org was deleted here, and undoing its merge needs \
its file: " (regexp-quote techo-sync-test-way-out) "\\'"))))

(ert-deftest techo-sync-test-a-restore-read-under-a-new-mark-brings-the-sync ()
  "A restore read showing another mark restores nothing and brings the sync.
Once the sync's own read shows that mark, the restore asked again goes."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-restore-local-copy "n.org")
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-read-answer)))
    (should (equal (list (file-exists-p "n.org") (and (techo-sync-test-sync :suspect) t)
                         (techo-sync-test-urls))
                   (list nil t (list techo-sync-test-latest))))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (techo-sync-test-sync :synced) techo-sync-test-m1))
    (should (techo-restore-local-copy "n.org"))
    (should (equal (plist-get techo-sync--out :label) "restore n.org"))
    (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1
                                                   (techo-sync-test-read-answer)))
    (should (equal (list (techo-sync-test-bytes "n.org")
                         (plist-get (techo-sync-test-record) :base-mark))
                   (list (techo-sync-test-restored-text "Shopping" "* bread\n")
                         techo-sync-test-m1)))))

(ert-deftest techo-sync-test-ret-on-a-remote-row-asks-tramp-nothing ()
  "RET on an unavailable row says why, and asks the remote name nothing."
  (require 'tramp)
  (techo-sync-test-session
    (let ((remote "/ssh:nowhere.invalid:/n/n.org") (asked nil))
      (techo-store-put-record techo-sync--store techo-sync-test-id
                              (techo-sync-test-at-rest :id techo-sync-test-id :file remote))
      (techo-missing)
      (unwind-protect
          (with-current-buffer techo-missing-buffer
            (goto-char (point-min))
            (advice-add 'tramp-file-name-handler :around
                        (lambda (function operation &rest args)
                          (push operation asked)
                          (apply function operation args))
                        '((name . techo-sync-test-asked)))
            (setq techo-sync-log nil)
            ;; Whatever asking a remote name would signal, it is not asked.
            (condition-case nil (funcall (keymap-lookup techo-missing-mode-map "RET")) (error nil))
            (should (equal (list asked (techo-sync-test-told "\\`n\\.org: its directory, \
/ssh:nowhere\\.invalid:/n/, is remote, and Techo does not look there, so there is no file to \
visit\\'"))
                           '(nil 1))))
        (advice-remove 'tramp-file-name-handler 'techo-sync-test-asked)
        (kill-buffer techo-missing-buffer)))))

(ert-deftest techo-sync-test-a-buffer-opened-while-the-restore-is-read-holds-it ()
  "A buffer opened on the name while the restore's read is out holds the write.
It holds no Note: the words say to kill it.  Nothing is written."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (let ((buffer (find-file-noselect "n.org")))
        (unwind-protect
            (progn
              (setq techo-sync-log nil)
              (techo-sync-test-reply (techo-sync-test-read-answer))
              (should (equal (list (file-exists-p "n.org") (techo-sync-test-record))
                             (list nil record)))
              (techo-sync-test-told-once "\\`n\\.org is open in buffer n\\.org, which does not \
hold the Note: kill it, then restore it\\'"))
          (kill-buffer buffer))))))

(ert-deftest techo-sync-test-a-restore-whose-pump-event-rolled-back-is-sent-again ()
  "A restore whose read went out in a pump's event that then rolled back.
Nothing went, and the restore still waits: the next pump sends it."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((real (symbol-function 'techo-store-call-in-transaction)) (fail t))
      (cl-letf (((symbol-function 'techo-store-call-in-transaction)
                 (lambda (store function)
                   (if (not fail) (funcall real store function)
                     (setq fail nil)
                     (funcall function)
                     (signal 'error '("the commit failed"))))))
        (should-error (techo-restore-local-copy "n.org")))
      (should (equal (list techo-sync-test-wire techo-sync--out) '(nil nil)))
      (techo-sync-push)
      (should (equal (list (techo-sync-test-urls) (plist-get techo-sync--out :label))
                     (list (list (techo-sync-test-node-url)) "restore n.org")))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (file-exists-p "n.org")))))

(ert-deftest techo-sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed ()
  "A buffer opened on the name after the deletion holds no Note: kill it.
Its save would make an empty file at the Note's name."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (techo-sync-test-restore-refused "\\`n\\.org is open in buffer n\\.org, which does not \
hold the Note: kill it, then restore it\\'")
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-restore-of-a-node-not-in-org-says-so ()
  "A node whose content is not Org is not written: its content type is said."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((content_type . "text/markdown")
                                                            (body . "plain words\n")))))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record)) (list nil record)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: its content is text/markdown, which \
Techo does not write into an Org file\\'"))))

(ert-deftest techo-sync-test-a-restore-lost-with-the-session-or-a-logout-is-said ()
  "A restore still waiting when the session ends, or the person logs out, is said.
During the server's Retry-After the read waits; the session ending, or
a logout, drops it, and the person is told it was not restored."
  (dolist (end '(close logout))
    (techo-sync-test-down-real
      (techo-sync-test-made-by-hand)
      (delete-file "n.org")
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-unavailable 30))
      (should (techo-restore-local-copy "n.org"))
      (should-not techo-sync-test-wire)
      (setq techo-sync-log nil)
      (if (eq end 'close) (techo-sync--close) (techo-sync-logout))
      (should (equal (list end techo-sync--restoring
                           (techo-sync-test-told
                            (if (eq end 'close)
                                "\\`n\\.org was not restored: the session ended before the \
server's version was read\\'"
                              "\\`n\\.org was not restored: you logged out before the server's \
version was read\\'")))
                     (list end nil 1))))))

(ert-deftest techo-sync-test-a-restore-behind-a-stalled-sync-says-how-to-go-on ()
  "A restore asked while the sync of the restore mark is stalled says how to go on."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-store-put-sync techo-sync--store
                          (thread-first (techo-store-sync techo-sync--store)
                                        (plist-put :suspect techo-sync-test-m1)
                                        (plist-put :stalled "unanswered")))
    (setq techo-sync-log nil)
    (should (techo-restore-local-copy "n.org"))
    (should-not techo-sync-test-wire)
    (techo-sync-test-told-once (format "\\`n\\.org: the server's version is read once the sync of \
the restore mark goes on, then written to %s: no answer to the sync's read showed the restore \
mark; every Note waits for it: resume (M-x techo-sync-resume) to read it again\\'"
                                       (regexp-quote (abbreviate-file-name
                                                      (file-truename "n.org")))))))

(ert-deftest techo-sync-test-a-restore-refreshes-an-open-missing-list ()
  "A restore that finishes takes its row from an open missing list."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-missing)
    (unwind-protect
        (progn
          (should (buffer-local-value 'tabulated-list-entries (get-buffer techo-missing-buffer)))
          (techo-restore-local-copy "n.org")
          (techo-sync-test-reply (techo-sync-test-read-answer))
          (should-not (buffer-local-value 'tabulated-list-entries
                                          (get-buffer techo-missing-buffer))))
      (kill-buffer techo-missing-buffer))))

(ert-deftest techo-sync-test-a-restore-of-a-title-org-cannot-hold-says-so ()
  "A version whose title holds a line break is not written: said plainly."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (let ((record (techo-sync-test-record)))
      (techo-restore-local-copy "n.org")
      (setq techo-sync-log nil)
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2
                                                          '((title . "two\nlines")))))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record)) (list nil record)))
      (techo-sync-test-told-once "\\`n\\.org was not restored: its title holds a line break, which \
an Org file cannot hold\\'"))))

;;;; The missing list and restore (M2d2): what a kill leaves

(ert-deftest techo-sync-test-the-restore-is-lost-with-the-lock ()
  "A lock lost before the restore's intent ends the session: nothing is made.
The store's record holds no intent."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (delete-file "n.org")
    (should (techo-restore-local-copy "n.org"))
    (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p))
          (judge (symbol-function 'techo-sync-restore-node-problem)))
      (cl-letf (((symbol-function 'techo-store-lock-held-p)
                 (lambda (lock) (and (not lost) (funcall held lock))))
                ((symbol-function 'techo-sync-restore-node-problem)
                 (lambda (&rest args) (setq lost t) (apply judge args))))
        (techo-sync-test-reply (techo-sync-test-read-answer)))
      (should (equal (list lost techo-sync--store (file-exists-p "n.org")) '(t nil nil))))
    (techo-sync-test-restart)
    (let ((store (techo-store-open (expand-file-name "store.db" (techo-sync-test-scope)))))
      (unwind-protect
          (should-not (plist-get (techo-store-record store techo-sync-test-id) :intent))
        (techo-store-close store)))))

(defun techo-sync-test-on-disk-by-hand ()
  "Sign in to a store on disk, then make n.org by hand and have it created."
  (let ((techo-sync-test-script (techo-sync-test-login-script techo-sync-test-k1
                                                              techo-sync-test-key)))
    (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
  (techo-sync-test-read-mark techo-sync-test-m0)
  (techo-sync-test-made-by-hand))

(defun techo-sync-test-restore-cut (function)
  "Delete n.org and restore it, cut at FUNCTION as a kill would.
Return the record before.
The read answers the Note at revision 2, its body new."
  (let ((before (techo-sync-test-record)))
    (delete-file "n.org")
    (should (techo-restore-local-copy "n.org"))
    (should (techo-sync-test-killed-in function
              (techo-sync-test-reply (techo-sync-test-read-answer))))
    before))

(ert-deftest techo-sync-test-restore-is-recovered-after-a-kill-after-its-intent ()
  "Killed after the restore's intent, before the file: retired at the open.
The person is told.
The record is as it was; the restore can be asked again."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (let ((before (techo-sync-test-restore-cut 'techo-note-create)))
      (should (plist-get (plist-get (techo-sync-test-record) :intent) :restore))
      (should (equal (techo-sync-test-reopened)
                     (list "n.org was not restored: Techo's write of it did not happen; run M-x \
techo-restore-local-copy again")))
      (should (equal (list (file-exists-p "n.org") (techo-sync-test-record))
                     (list nil (plist-put (copy-sequence before) :intent nil))))
      (techo-sync-test-key-again)
      (should (techo-restore-local-copy "n.org"))
      (techo-sync-test-reply (techo-sync-test-read-answer))
      (should (equal (techo-sync-test-bytes "n.org")
                     (techo-sync-test-restored-text "Shopping" "* bread\n"))))))

(ert-deftest techo-sync-test-restore-is-recovered-after-a-kill-inside-its-write ()
  "Killed after the file's name is made, before its temporary name goes.
Acknowledged.
At the open the file holds what was meant: it is synced and
acknowledged, the person told; the temporary name is removed."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (let ((real (symbol-function 'delete-file)))
      (delete-file "n.org")
      (should (techo-restore-local-copy "n.org"))
      (should (catch 'techo-sync-test-killed
                (cl-letf (((symbol-function 'delete-file)
                           (lambda (file &rest args)
                             (if (string-prefix-p ".techo-write-" (file-name-nondirectory file))
                                 (throw 'techo-sync-test-killed t)
                               (apply real file args)))))
                  (techo-sync-test-reply (techo-sync-test-read-answer))
                  nil))))
    (should (equal (length (directory-files "." nil "\\`\\.techo-write-")) 1))
    (let ((synced nil))
      (let ((techo-note-sync-function (lambda (paths) (push paths synced))))
        (should (equal (techo-sync-test-reopened)
                       (list "n.org is restored from the server's revision 2; what was never on \
the server, such as comment lines above its drawer and properties Techo does not sync, is not \
back"))))
      (should (equal synced (list (techo-sync-test-synced-paths)))))
    (let ((record (techo-sync-test-record)) (text (techo-sync-test-bytes "n.org")))
      (should (equal (list text (plist-get record :intent)
                           (plist-get (plist-get record :base) :revision) (plist-get record :hash)
                           (directory-files "." nil "\\`\\.techo-write-")
                           (file-attribute-link-number (file-attributes "n.org")))
                     (list (techo-sync-test-restored-text "Shopping" "* bread\n") nil 2
                           (techo-sync-test-hash text) nil 1))))))

(ert-deftest techo-sync-test-restore-is-recovered-after-a-kill-before-its-acknowledgement ()
  "Killed after the file is made, before its acknowledgement: done at the open."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (techo-sync-test-restore-cut 'techo-sync--acknowledge)
    (should (equal (length (techo-sync-test-reopened)) 1))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :intent) (plist-get (plist-get record :base) :revision)
                           (plist-get record :agreed-hash))
                     (list nil 2 (techo-sync-test-hash (techo-sync-test-bytes "n.org"))))))
    (techo-sync-test-key-again)
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 2 2 10))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list ()
  "A restore cut before its acknowledgement and done at the open takes its row.
From a missing list left open."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (delete-file "n.org")
    (techo-missing)
    (unwind-protect
        (progn
          (should (buffer-local-value 'tabulated-list-entries (get-buffer techo-missing-buffer)))
          (should (techo-restore-local-copy "n.org"))
          (should (techo-sync-test-killed-in 'techo-sync--acknowledge
                    (techo-sync-test-reply (techo-sync-test-read-answer))))
          (techo-sync-test-reopened)
          (should-not (buffer-local-value 'tabulated-list-entries
                                          (get-buffer techo-missing-buffer))))
      (kill-buffer techo-missing-buffer))))

(ert-deftest techo-sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file ()
  "Killed before the acknowledgement, the file then changed: kept, not deleted.
The intent is dropped, the record is as before the restore, and the
person is told."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (let ((before (techo-sync-test-restore-cut 'techo-sync--acknowledge)))
      (write-region "changed\n" nil "n.org" nil 'silent)
      (should (equal (techo-sync-test-reopened)
                     (list "n.org was not restored: what is at its name now is not what Techo \
wrote there (another program made it, or it was changed before Techo's write was \
acknowledged), so Techo keeps it as it is and takes nothing from it")))
      (should (equal (list (techo-sync-test-bytes "n.org") (techo-sync-test-record))
                     (list "changed\n" (plist-put (copy-sequence before) :intent nil)))))))

(ert-deftest techo-sync-test-restore-held-by-an-edited-buffer-at-the-open ()
  "A buffer edited on the restored file at the open holds its acknowledgement.
Closed, the next poll acknowledges it."
  (techo-sync-test-scoped
    (techo-sync-test-on-disk-by-hand)
    (techo-sync-test-restore-cut 'techo-sync--acknowledge)
    (let ((buffer (techo-sync-test-edited "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-reopened)
            (should (plist-get (plist-get (techo-sync-test-record) :intent) :held)))
        (techo-sync-test-kill buffer)))
    (techo-sync-test-key-again)
    (techo-sync-poll)
    (should (equal (list (plist-get (techo-sync-test-record) :intent)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                   '(nil 2)))))

(ert-deftest techo-sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll ()
  "A directory sync that fails after the file is made keeps the intent.
The words say so.
The next poll syncs it and acknowledges it, and says the restore is done."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (delete-file "n.org")
    (techo-restore-local-copy "n.org")
    (let ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync)))))
      (techo-sync-test-reply (techo-sync-test-read-answer)))
    (should (string-prefix-p "a write of the server's version into n.org is not acknowledged \
yet: it is back, but its directory's sync failed"
                             (techo-sync-behind "n.org")))
    (setq techo-sync-log nil)
    (techo-sync-poll)
    (techo-sync-test-told-once "\\`n\\.org is restored from the server's revision 2")
    (should (equal (list (plist-get (techo-sync-test-record) :intent)
                         (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                   '(nil 2)))))

(ert-deftest techo-sync-test-restore-that-fails-before-the-file-says-why ()
  "A write that fails before anything is at the name: nothing made, said.
The intent goes.  A file system that gives no file a second name can
never take the restore's write, and the words say so, plainly; any
other failure is named."
  (pcase-dolist (`(,function ,failure ,words)
                 '((add-name-to-file ("Adding new name" "Operation not permitted")
                                     "\\`n\\.org was not restored: this file system cannot take \
the write Techo's restore needs so that it never replaces a file\\'")
                   (make-temp-file ("Creating file" "No space left on device")
                                   "\\`n\\.org was not restored: its write failed (Creating \
file: No space left on device)\\'")))
    (techo-sync-test-session
      (techo-sync-test-made-by-hand)
      (delete-file "n.org")
      (let ((record (techo-sync-test-record)))
        (techo-restore-local-copy "n.org")
        (setq techo-sync-log nil)
        (cl-letf (((symbol-function function)
                   (lambda (&rest _) (signal 'file-error failure))))
          (techo-sync-test-reply (techo-sync-test-read-answer)))
        (should (equal (list function (file-exists-p "n.org")
                             (techo-sync-test-without :intent (techo-sync-test-record))
                             (plist-get (techo-sync-test-record) :intent)
                             (directory-files "." nil "\\`\\.techo-write-"))
                       (list function nil (techo-sync-test-without :intent record) nil nil)))
        (techo-sync-test-told-once words)))))

;;;; Local pre-checks and a Note's props (M3a1)

(defun techo-sync-test-value (&rest changes)
  "Return a projected Note value for these specs, altered as asked.
Title \"Shopping café\", body \"* apples 日本\\n\", text/org, no tags line, no
props; the plist CHANGES changes those."
  (let ((value (list :id techo-sync-test-id :kind "note" :title "Shopping café"
                     :body "* apples 日本\n" :content-type "text/org" :tags :keep :props nil)))
    (cl-loop for (key v) on changes by #'cddr do (setq value (plist-put value key v)))
    value))

(defun techo-sync-test-wire-bytes (text)
  "Return TEXT, a JSON object's text, as the UTF-8 bytes a request carries."
  (encode-coding-string text 'utf-8 t))

(ert-deftest techo-sync-test-a-requests-bytes-are-as-before ()
  "Every create and replace a Note sent before M3a1 has the same bytes now.
The bodies below were taken from the build before (dfd23bc), which
built them inline: a create, with tags and a TECHO_AT and without, a
content type the file names none of; a replace, with tags and
without, its base's TECHO_AT the file's.  The headers and the mark
too."
  (let* ((url (concat "http://techo.test/v1/nodes/" techo-sync-test-id))
         (techo-sync-server "http://techo.test")
         (create (lambda (value)
                   (techo-sync-create-request
                    (list :id techo-sync-test-id :machine 'create :rid "r1" :frozen value)
                    techo-sync-test-m0)))
         (put (lambda (value base)
                (techo-sync-put-request
                 (list :id techo-sync-test-id :machine 'upload :base base
                       :base-mark techo-sync-test-m0
                       :attempt (list :value value :rid "r2" :if-match 3))))))
    (should (equal (funcall create (techo-sync-test-value))
                   (list :method "PUT" :url url
                         :headers `(("If-None-Match" . "*") ("Techo-Request-Id" . "r1")
                                    ("Content-Type" . "application/json")
                                    ("Techo-Mark" . ,techo-sync-test-m0))
                         :body (techo-sync-test-wire-bytes "{\"kind\":\"note\",\"title\":\"Shopping \
café\",\"body\":\"* apples 日本\\n\",\"content_type\":\"text/org\",\"props\":{}}"))))
    (should (equal (plist-get (funcall create (techo-sync-test-value
                                               :tags ["Work" "home"] :content-type :keep
                                               :props '((at . "2026-12-01T15:00"))))
                              :body)
                   (techo-sync-test-wire-bytes "{\"kind\":\"note\",\"title\":\"Shopping café\",\
\"body\":\"* apples 日本\\n\",\"content_type\":\"text/org\",\"props\":{\"at\":\"2026-12-01T15:00\"},\
\"tags\":[\"Work\",\"home\"]}")))
    (let ((base (list :id techo-sync-test-id :kind "note" :state "active" :title "Old"
                      :body "old\n" :content-type "text/org" :props nil :tags [] :revision 3)))
      (should (equal (funcall put (techo-sync-test-value) base)
                     (list :method "PUT" :url url
                           :headers `(("If-Match" . "\"3\"") ("Techo-Request-Id" . "r2")
                                      ("Content-Type" . "application/json")
                                      ("Techo-Mark" . ,techo-sync-test-m0))
                           :body (techo-sync-test-wire-bytes "{\"title\":\"Shopping café\",\
\"body\":\"* apples 日本\\n\",\"content_type\":\"text/org\"}"))))
      (should (equal (plist-get (funcall put (techo-sync-test-value
                                              :tags ["Work"] :props '((at . "2026-12-01")))
                                         (plist-put (copy-sequence base) :props
                                                    '((at . "2026-12-01"))))
                                :body)
                     (techo-sync-test-wire-bytes "{\"title\":\"Shopping café\",\"body\":\"* \
apples 日本\\n\",\"content_type\":\"text/org\",\"tags\":[\"Work\"]}")))
      (should (equal (plist-get (funcall put (techo-sync-test-value :content-type :keep :tags [])
                                         base)
                                :body)
                     (techo-sync-test-wire-bytes "{\"title\":\"Shopping café\",\"body\":\"* \
apples 日本\\n\",\"content_type\":\"text/org\",\"tags\":[]}"))))))

(defun techo-sync-test-rule (value &optional base)
  "Return the rule `techo-sync-precheck' names for VALUE on BASE, or nil."
  (plist-get (techo-sync-precheck value base) :rule))

(ert-deftest techo-sync-test-prechecks-as-the-prototype ()
  "The production twin of the prototype's `techo-body-prechecks'.
The same changes of a value each name the same rule: U+0000 in the
title or the body, a title past 1,000 characters, a body past
1,048,576 bytes of UTF-8 (`é' is two), an ID that is not version 7.
And the projection's own two, which no save reaches: 51 tags, a tag of
257 characters.  A value within every limit names none."
  (let ((value (techo-sync-test-value)))
    (should-not (techo-sync-precheck value nil))
    (should (equal (mapcar (lambda (change) (techo-sync-test-rule
                                             (apply #'techo-sync-test-value change)))
                           (list (list :title "a\0b") (list :body "a\0b")
                                 (list :title (make-string 1001 ?x))
                                 (list :title (make-string 1000 ?x))
                                 (list :body (make-string 1048577 ?x))
                                 (list :body (make-string 524288 ?é))
                                 (list :body (make-string 524289 ?é))
                                 (list :id "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11")
                                 (list :tags (make-vector 51 "t"))
                                 (list :tags (make-vector 50 "t"))
                                 (list :tags (vector (make-string 257 ?t)))
                                 (list :tags (vector (make-string 256 ?t)))))
                   '(nul nul title-too-long nil body-too-large nil body-too-large id-not-v7
                         tags-too-many nil tag-too-long nil)))))

(ert-deftest techo-sync-test-a-title-counts-code-points ()
  "A title is at most 1,000 code points: an astral one counts once.
1,000 emoji, each two UTF-16 units and four bytes, pass; 1,001 do not,
and the hold says the limit and the size in code points."
  (let ((grin (string #x1F600)))
    (should-not (techo-sync-precheck (techo-sync-test-value
                                      :title (apply #'concat (make-list 1000 grin)))
                                     nil))
    (should (equal (techo-sync-precheck (techo-sync-test-value
                                         :title (apply #'concat (make-list 1001 grin)))
                                        nil)
                   '(:rule title-too-long :limit 1000 :size 1001)))))

(ert-deftest techo-sync-test-a-body-counts-bytes-of-utf-8 ()
  "A body is at most 1,048,576 bytes of UTF-8, whatever its characters.
Of two-byte `é' and of three-byte `日': at the limit it passes, one
byte more does not, though it is far fewer characters than bytes."
  (dolist (case (list (cons (make-string 524287 ?é) "x\n")
                      (cons (make-string 349525 ?日) "\n")))
    (should-not (techo-sync-precheck (techo-sync-test-value :body (concat (car case) (cdr case)))
                                     nil))
    (let ((over (concat (car case) "x" (cdr case))))
      (should (< (length over) 1048577))
      (should (equal (techo-sync-precheck (techo-sync-test-value :body over) nil)
                     '(:rule body-too-large :limit 1048576 :size 1048577))))))

(defun techo-sync-test-escaped-body (skeleton most)
  "Return a body whose request is MOST bytes, its other fields SKELETON's.
SKELETON is the request's JSON with an empty body, as text.  The body
is U+0001s, each six bytes as JSON escapes it (\\u0001) and one as
UTF-8, then x's, then a newline, two bytes escaped."
  (let* ((room (- most (string-bytes (encode-coding-string skeleton 'utf-8)) 2))
         (controls (/ room 6)))
    (concat (make-string controls 1) (make-string (- room (* 6 controls)) ?x) "\n")))

(ert-deftest techo-sync-test-a-request-counts-its-json-as-sent ()
  "A write's JSON is at most 2,097,152 bytes, as sent: its escapes count.
A body of control characters, a third of a MiB of UTF-8, makes a
create of exactly 2 MiB, which passes; one byte more does not.  So
does a replace's, which carries no kind and no props."
  (let* ((create (techo-sync-test-escaped-body
                  "{\"kind\":\"note\",\"title\":\"Shopping café\",\"body\":\"\",\
\"content_type\":\"text/org\",\"props\":{}}"
                  2097152))
         (base (list :id techo-sync-test-id :kind "note" :state "active" :title "Shopping café"
                     :body "old\n" :content-type "text/org" :props nil :tags [] :revision 3))
         (replace (techo-sync-test-escaped-body
                   "{\"title\":\"Shopping café\",\"body\":\"\",\"content_type\":\"text/org\"}"
                   2097152)))
    (should (< (string-bytes create) 400000))
    (should-not (techo-sync-precheck (techo-sync-test-value :body create) nil))
    (should (equal (techo-sync-precheck (techo-sync-test-value :body (concat "x" create)) nil)
                   '(:rule request-too-large :limit 2097152 :size 2097153)))
    (should-not (techo-sync-precheck (techo-sync-test-value :body replace) base))
    (should (equal (techo-sync-precheck (techo-sync-test-value :body (concat "x" replace)) base)
                   '(:rule request-too-large :limit 2097152 :size 2097153)))))

(ert-deftest techo-sync-test-props-are-the-servers-to-judge ()
  "A replace's props are not judged here: the server counts them, as stored.
The guide's 4,096 bytes are measured on the form Techo stores, which a
client cannot compute, so a local check could hold back a save the
server would take.  Props past 4,096 bytes as sent, a base's member the
client does not know going back with a new `at', hold nothing; they
still count toward the request's 2 MiB: the same body is past it with
them, and within it when `at' is the base's and they are not sent."
  (let* ((base (list :id techo-sync-test-id :kind "note" :state "active" :title "Shopping café"
                     :body "* apples 日本\n" :content-type "text/org" :tags [] :revision 3
                     :props `((at . "2026-01-01") (zz . ,(make-string 3000 ?é)))))
         (save (techo-sync-test-value :props '((at . "2026-12-01"))))
         (sent (alist-get 'props (techo-sync-request-object (list :machine 'upload :base base)
                                                            save))))
    (should (> (string-bytes (json-serialize sent)) 6000))
    (should-not (techo-sync-precheck save base))
    (should (eq (techo-sync-test-rule
                 (techo-sync-test-value :props '((at . "2026-12-01"))
                                        :body (techo-sync-test-escaped-body
                                               "{\"title\":\"Shopping café\",\"body\":\"\",\"content_type\":\"text/org\"}"
                                               2095000))
                 base)
                'request-too-large))
    (should-not (techo-sync-precheck
                 (techo-sync-test-value :props '((at . "2026-01-01"))
                                        :body (techo-sync-test-escaped-body
                                               "{\"title\":\"Shopping café\",\"body\":\"\",\"content_type\":\"text/org\"}"
                                               2095000))
                 base))))

(ert-deftest techo-sync-test-the-servers-props-limit-refuses-the-save ()
  "A 413 `props_too_large' from the server refuses the save, the file kept.
As the other limits hold a save: the save is kept, the file as it is;
the request is given up, and nothing is sent again by itself, a push
neither; the person is told once, in words naming the limit as the
server counts it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01"))
    (techo-sync-test-reply (techo-sync-test-echoed
                            413 '((code . "props_too_large")
                                  (detail . "A node's props are too large."))))
    (techo-sync-push)
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           (techo-sync--at (plist-get record :save))
                           (length (plist-get record :given-up)) techo-sync-test-wire
                           (techo-sync-test-bytes "n.org"))
                     (list 'refused nil "2026-12-01" 1 nil (techo-sync-test-at-text "2026-12-01")))))
    (techo-sync-test-told-once "\\`n\\.org: the server refused the save: its props are more \
than 4096 bytes as the server stores them (413 props_too_large)\\.  The file is kept as it is, \
and nothing is sent again till a save that differs\\'")))

(ert-deftest techo-sync-test-the-size-checked-is-the-size-sent ()
  "The pre-check measures the very body a create or a replace sends.
The request is built once (`techo-sync-request-object'): its size
past the limit is the size of the create's, or the PUT's, body, tags
and a new TECHO_AT in it."
  (let* ((body (concat "y" (techo-sync-test-escaped-body
                            "{\"title\":\"Shopping café\",\"body\":\"\",\"content_type\":\"text/org\"}"
                            2097152)))
         (value (techo-sync-test-value :body body :tags ["Work"] :props '((at . "2026-12-01"))))
         (base (list :id techo-sync-test-id :kind "note" :state "active" :title "Shopping café"
                     :body "old\n" :content-type "text/org" :props '((zz . 1)) :tags []
                     :revision 3))
         (put (techo-sync-put-request
               (list :id techo-sync-test-id :machine 'upload :base base :base-mark "m"
                     :attempt (list :value value :rid "r2" :if-match 3))))
         (create (techo-sync-create-request
                  (list :id techo-sync-test-id :machine 'create :rid "r1" :frozen value) "m")))
    (should (equal (alist-get 'props (techo-sync-test-body put)) '((at . "2026-12-01") (zz . 1))))
    (should (equal (list (plist-get (techo-sync-precheck value base) :size)
                         (plist-get (techo-sync-precheck value nil) :size))
                   (list (length (plist-get put :body)) (length (plist-get create :body)))))
    (should (eq (techo-sync-test-rule value base) 'request-too-large))))

(ert-deftest techo-sync-test-a-notes-props-to-send ()
  "A replace sends props only when its TECHO_AT is not its base's.
None then: the node keeps its own.  Else the base's props with `at'
set, or taken out, every member the client does not know sent back
as it came; none left is `{}', which clears them.  The base's props
are not changed."
  (let ((base (list (cons 'zz [1 2]) (cons 'at "A") (list 'yy (cons 'deep :false)))))
    (cl-flet ((sent (props at)
                (let ((got (techo-sync--note-props props (techo-sync-test-value
                                                          :props (and at `((at . ,at)))))))
                  (and got (decode-coding-string (json-serialize got) 'utf-8)))))
      (should (equal (list (sent nil nil) (sent '((at . "A")) "A") (sent '((zz . 1)) nil)
                           (sent base "A"))
                     '(nil nil nil nil)))
      (should (equal (list (sent nil "B") (sent '((at . "A")) "B") (sent base "B")
                           (sent '((at . "A")) nil) (sent base nil) (sent '((zz . 1)) "B"))
                     '("{\"at\":\"B\"}" "{\"at\":\"B\"}"
                       "{\"zz\":[1,2],\"at\":\"B\",\"yy\":{\"deep\":false}}" "{}"
                       "{\"zz\":[1,2],\"yy\":{\"deep\":false}}" "{\"at\":\"B\",\"zz\":1}")))
      ;; The base lists another member before `at', so a removal made in
      ;; place, not on a copy, would show.
      (should (equal base '((zz . [1 2]) (at . "A") (yy . ((deep . :false)))))))))

(ert-deftest techo-sync-test-techo-at-is-compared ()
  "A save's TECHO_AT is compared wherever its sent fields are.
Holding what was sent, being at the base, and a local edit not agreed."
  (let* ((save (techo-sync-test-value :props '((at . "2026-12-01"))))
         (plain (techo-sync-test-value))
         (base (list :id techo-sync-test-id :kind "note" :title "Shopping café"
                     :body "* apples 日本\n" :content-type "text/org" :tags [] :revision 2)))
    (should-not (techo-sync--holds save plain))
    (should (techo-sync--holds save (copy-sequence save)))
    (should-not (techo-sync--at-base-p save base nil))
    (should (techo-sync--at-base-p save (plist-put (copy-sequence base) :props
                                                   '((at . "2026-12-01") (zz . 1)))
                                   nil))
    (should (techo-sync-pending-p (list :save save :agreed plain)))
    (should-not (techo-sync-pending-p (list :save save :agreed (copy-sequence save))))))

(ert-deftest techo-sync-test-decide-merges-techo-at-as-one-value ()
  "Decide merges TECHO_AT as one value, as it does the title.
Changed on one side, that side's is taken: the save's kept as it is,
or the head's merged into it, set or taken out.  The same change on
both sides is taken once.  Changed on both sides otherwise, it is for
a person: `merge-conflict', reason `at', after the body, the tags and
the title."
  (let ((x '((at . "2026-12-01"))) (y '((at . "2026-12-02"))))
    (cl-flet ((decide (save head) (techo-sync-test-decide save head)))
      (let ((mine (techo-sync-test-decide-save :props x)))
        (should (equal (decide mine (techo-sync-test-decide-head)) (list :fact 'merge-kept :merged mine)))
        (should (equal (decide mine (techo-sync-test-decide-head :props x))
                       (list :fact 'merge-kept :merged mine))))
      (should (equal (decide (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n" :props x)
                             (techo-sync-test-decide-head :body "a\nb\nc\nD\ne\n"))
                     (list :fact 'merge-changes
                           :merged (techo-sync-test-decide-save :body "a\nB\nc\nD\ne\n" :props x)
                           :hunks '((local 1 2) (remote 3 4)))))
      (should (equal (plist-get (plist-get (decide (techo-sync-test-decide-save :body "mine\n")
                                                   (techo-sync-test-decide-head :props y))
                                           :merged)
                                :props)
                     y))
      (let ((at-base (lambda (&rest changes)
                       (apply #'techo-sync-test-decide-head :props x changes))))
        (should (equal (techo-sync-decide (funcall at-base :revision 3)
                                          (techo-sync-test-decide-save :body "mine\n")
                                          (funcall at-base) nil)
                       (list :fact 'merge-kept :merged (techo-sync-test-decide-save :body "mine\n"))))
        (should (equal (plist-get (techo-sync-decide (funcall at-base :revision 3)
                                                     (techo-sync-test-decide-save :props x)
                                                     (funcall at-base :props nil) nil)
                                  :merged)
                       (techo-sync-test-decide-save))))
      (cl-flet ((reason (save head) (let ((d (decide save head)))
                                      (list (plist-get d :fact) (plist-get d :reason)))))
        (should (equal (reason (techo-sync-test-decide-save :props x)
                               (techo-sync-test-decide-head :props y))
                       '(merge-conflict at)))
        (should (equal (reason (techo-sync-test-decide-save :props x :title "Mine")
                               (techo-sync-test-decide-head :props y :title "Theirs"))
                       '(merge-conflict title)))
        (should (equal (reason (techo-sync-test-decide-save :props x :tags ["m"])
                               (techo-sync-test-decide-head :props y :tags ["t"]))
                       '(merge-conflict tags)))
        (should (equal (reason (techo-sync-test-decide-save :props x :body "mine\n")
                               (techo-sync-test-decide-head :props y :body "theirs\n"))
                       '(merge-conflict prose)))))))

(ert-deftest techo-sync-test-decide-reviews-another-content-type ()
  "A head whose content type is not the base's is for a person.
`merge-conflict', reason `content-type', whatever else changed or
would merge; only another state or parent comes first."
  (dolist (save (list (techo-sync-test-decide-save)
                      (techo-sync-test-decide-save :body "a\nB\nc\nd\ne\n")
                      (techo-sync-test-decide-save :body "mine\n" :title "Mine")))
    (should (equal (techo-sync-test-decide save (techo-sync-test-decide-head
                                                 :content-type "text/markdown"
                                                 :body "a\nb\nc\nD\ne\n"))
                   '(:fact merge-conflict :reason content-type))))
  (should (equal (techo-sync-test-decide (techo-sync-test-decide-save)
                                         (techo-sync-test-decide-head :content-type "text/markdown"
                                                                      :state "archived"))
                 '(:fact life-changed))))

(ert-deftest techo-sync-test-the-words-of-a-techo-at-or-content-type-review ()
  "A review of TECHO_AT, or of another content type, says what each resolve does.
For TECHO_AT, the two ways out.  For a content type the file cannot
hold: keeping the file sends it as text/org; the server's version
cannot be taken."
  (let ((record (list :file "/n/n.org" :base '(:revision 1 :content-type "text/org")
                      :head '(:revision 2 :content-type "text/markdown"))))
    (should (equal (techo-sync--review-words (plist-put (copy-sequence record) :head
                                                        '(:revision 2 :content-type "text/org"))
                                             '(:reason at))
                   "n.org and the server's revision 2 both changed the TECHO_AT of revision 1; \
nothing is sent or written: M-x techo-sync-resolve keeps the file and sends it on top of the \
server's version; C-u M-x techo-sync-resolve takes the server's version into the file"))
    (should (equal (techo-sync--review-words record '(:reason content-type))
                   "n.org is text/markdown on the server since its revision 2, where revision 1 \
was text/org; nothing is sent or written: M-x techo-sync-resolve keeps the file and sends it as \
text/org on top of the server's version; the server's version cannot be taken into the file, as \
an Org file holds only text/org"))))

(defun techo-sync-test-at-text (at &optional title body)
  "Return n.org's text with TITLE and BODY and the TECHO_AT AT, nil for none."
  (let ((text (techo-sync-test-text title body)))
    (if at (string-replace ":END:" (concat ":TECHO_AT: " at "\n:END:") text) text)))

(defconst techo-sync-test-held-title
  "\\`n\\.org is saved here but not sent: its title is 1001 characters, more than the server's \
1000\\.  No save of it is sent till one is within that limit\\'"
  "The words told once for a save of n.org whose title is 1,001 characters.")

(ert-deftest techo-sync-test-a-techo-at-change-is-sent ()
  "A save that changes only TECHO_AT is sent, as a replace's props.
Set, the PUT carries `{\"at\": ...}'; taken out, `{}'; a body changed
with TECHO_AT as the base holds it, no props: the node keeps its own.
Each lands, and the Note rests with nothing to send."
  (techo-sync-test-session
    (techo-sync-test-created)
    (pcase-dolist (`(,at ,props ,revision ,body)
                   '(("2026-12-01" ((props (at . "2026-12-01"))) 2 nil)
                     (nil ((props)) 3 nil)
                     (nil nil 4 "* apples\n* pears\n")))
      (techo-sync-test-save (techo-sync-test-at-text at nil body))
      (let ((put (techo-sync-test-request)))
        (should (equal (list revision (techo-sync-test-body put))
                       (list revision (append `((title . "Shopping")
                                                (body . ,(or body "* apples\n"))
                                                (content_type . "text/org"))
                                              props))))
        (techo-sync-test-reply (techo-sync-test-echoed
                                200 (techo-sync-test-node
                                     techo-sync-test-id revision
                                     `((body . ,(or body "* apples\n"))
                                       (props . ,(if at `((at . ,at)) (make-hash-table))))))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list revision (plist-get record :state) (techo-sync-pending-p record)
                             (techo-sync--at (plist-get record :base)) techo-sync-test-wire
                             (plist-get record :stopped))
                       (list revision 'idle nil at nil nil)))))))

(ert-deftest techo-sync-test-a-save-past-a-limit-is-kept-not-sent ()
  "A save past a limit is taken and kept, but nothing of it is sent.
The person is told once, naming the limit and the size; `M-x
techo-sync-behind' says so; a push sends nothing.  The same save again
is told again.  A save within the limit is then sent, the hold gone."
  (techo-sync-test-session
    (techo-sync-test-created)
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (let ((record (techo-sync-test-record)))
      (should (equal (list techo-sync-test-wire (plist-get (plist-get record :save) :title)
                           (techo-sync-precheck-hold record) (techo-sync-pending-p record))
                     (list nil (make-string 1001 ?x)
                           (list :rule 'title-too-long :limit 1000 :size 1001
                                 :hash (plist-get record :hash))
                           t))))
    (techo-sync-test-told-once techo-sync-test-held-title)
    (should (equal (techo-sync-behind "n.org")
                   "not sent: its title is 1001 characters, more than the server's 1000; no save \
of it is sent till one is within that limit"))
    (techo-sync-push)
    (should-not techo-sync-test-wire)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (should (= 2 (techo-sync-test-told techo-sync-test-held-title)))
    (techo-sync-test-save (techo-sync-test-text (make-string 1000 ?x)))
    (should (equal (alist-get 'title (techo-sync-test-body (techo-sync-test-request)))
                   (make-string 1000 ?x)))
    (should-not (techo-sync-precheck-hold (techo-sync-test-record)))))

(ert-deftest techo-sync-test-a-new-notes-save-past-a-limit-is-not-created ()
  "A new Note's first save past a limit makes no create; a save within it does.
Signed out, it is told at the save, once, not when the session can send."
  (techo-sync-test-session
    (setq techo-sync--key nil)
    (techo-sync-test-save (techo-sync-test-text nil (concat (make-string 1048576 ?x) "\n")))
    (should (equal (list techo-sync-test-wire
                         (plist-get (techo-sync-precheck-hold (techo-sync-test-record)) :rule))
                   '(nil body-too-large)))
    (should (= 1 (techo-sync-test-told "\\`n\\.org is saved here but not sent: its body is \
1048577 bytes, more than the server's 1048576\\.")))
    (techo-sync-test-key-again)
    (techo-sync-push)
    (should (equal (list techo-sync-test-wire
                         (techo-sync-test-told "\\`n\\.org is saved here but not sent"))
                   '(nil 1)))
    (techo-sync-test-save (techo-sync-test-text nil "* apples\n"))
    (should (equal (techo-sync-test-header (techo-sync-test-request) "If-None-Match") "*"))))

(ert-deftest techo-sync-test-the-latest-save-rules ()
  "No save older than one held for a limit is sent in its place.
A save within the limits, not yet sent (signed out), then one past
them: signed in again, nothing is sent.  A save within them after
goes, the latest; never the first."
  (techo-sync-test-session
    (techo-sync-test-created)
    (setq techo-sync--key nil)
    (techo-sync-test-save (techo-sync-test-text nil "* first\n"))
    (should-not techo-sync-test-wire)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x) "* first\n"))
    (techo-sync-test-key-again)
    (techo-sync-push)
    (should-not techo-sync-test-wire)
    (techo-sync-test-save (techo-sync-test-text "Third" "* first\n"))
    (should (equal (mapcar (lambda (e) (alist-get 'title (techo-sync-test-body (car e))))
                           techo-sync-test-wire)
                   '("Third")))))

(ert-deftest techo-sync-test-a-hold-is-carried-at-the-hand-off ()
  "A save past a limit made while the create is out stays held once it lands.
The create's 201 hands the Note to the upload machine, which sends
nothing of the held save, nor tells it again; it waits for a save
within the limit."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node techo-sync-test-id 1)))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :machine) (plist-get record :state) techo-sync-test-wire
                           (plist-get (techo-sync-precheck-hold record) :rule))
                     '(upload idle nil title-too-long))))
    (techo-sync-test-told-once techo-sync-test-held-title)
    (techo-sync-test-save (techo-sync-test-text "Short"))
    (should (equal (alist-get 'title (techo-sync-test-body (techo-sync-test-request))) "Short"))))

(ert-deftest techo-sync-test-a-merge-past-a-limit-is-held ()
  "A merge whose body passes the limit is written into the file, not sent.
Each side adds a long line, each within the limit alone; their merge
is not.  It is held at its freeze, the person told, and nothing goes."
  (techo-sync-test-session
    (let ((mine (concat "* " (make-string 600000 ?m)))
          (theirs (concat "* " (make-string 600000 ?t))))
      (techo-sync-test-created-with techo-sync-test-fruit)
      (setq techo-sync-log nil)
      (techo-sync-test-refused-412 (string-replace "* apples" mine techo-sync-test-fruit))
      (techo-sync-test-head-read 2 `((body . ,(string-replace "* limes" theirs
                                                              techo-sync-test-fruit))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) techo-sync-test-wire
                             (plist-get (techo-sync-precheck-hold record) :rule)
                             (and (string-search mine (techo-sync-test-bytes "n.org"))
                                  (string-search theirs (techo-sync-test-bytes "n.org")) t))
                       '(idle nil body-too-large t))))
      (should (= 1 (techo-sync-test-told "\\`n\\.org: the server's revision 2 is merged into the \
file, but not sent: its body is 1200029 bytes, more than the server's 1048576\\."))))))

(ert-deftest techo-sync-test-a-held-save-is-said-and-kept-by-resume-and-restore ()
  "A resume says the hold and sends nothing; a restore is refused over it.
A restore would replace the save held, which never goes by itself, so
the way out is said as for a file deleted here."
  (techo-sync-test-session
    (techo-sync-test-made-by-hand)
    (techo-sync-test-save (string-replace "#+title: Shopping"
                                          (concat "#+title: " (make-string 1001 ?x))
                                          (techo-sync-test-bytes "n.org")))
    (setq techo-sync-log nil)
    (techo-sync-resume "n.org")
    (should-not techo-sync-test-wire)
    (techo-sync-test-told-once techo-sync-test-held-title)
    (delete-file "n.org")
    (techo-sync-test-restore-refused "\\`n\\.org cannot be restored now: it holds a save not \
sent, as its title is 1001 characters, more than the server's 1000, and a restore would replace \
it; put the Note's file back under its name, or forget the Note: visit n\\.org, then M-x \
techo-sync-forget\\'")))

(ert-deftest techo-sync-test-both-sides-changed-techo-at ()
  "TECHO_AT changed here and on the server differently: a review, reason `at'.
Nothing is written or sent.  Keeping the file sends its TECHO_AT on top
of the server's version; taking the server's writes the server's."
  (dolist (theirs '(nil t))
    (techo-sync-test-session
      (techo-sync-test-created)
      (techo-sync-test-save (techo-sync-test-at-text "2026-12-01"))
      (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
      (techo-sync-test-head-read 2 '((body . "* apples\n") (props . ((at . "2026-12-02")))))
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state)
                             (plist-get (techo-sync-review-of record) :kind)
                             techo-sync-test-wire (techo-sync-test-bytes "n.org"))
                       (list 'review 'at nil (techo-sync-test-at-text "2026-12-01"))))
        (should (techo-sync-test-said "\\`n\\.org and the server's revision 2 both changed the \
TECHO_AT of revision 1; nothing is sent"
                                      (plist-get (plist-get record :review) :words))))
      (techo-sync-resolve "n.org" theirs)
      (if theirs
          (should (equal (list techo-sync-test-wire
                               (and (string-search ":TECHO_AT: 2026-12-02\n"
                                                   (techo-sync-test-bytes "n.org"))
                                    t)
                               (string-search "2026-12-01" (techo-sync-test-bytes "n.org")))
                         '(nil t nil)))
        (let ((put (techo-sync-test-request)))
          (should (equal (list (techo-sync-test-header put "If-Match")
                               (alist-get 'props (techo-sync-test-body put)))
                         '("\"2\"" ((at . "2026-12-01"))))))))))

(ert-deftest techo-sync-test-another-content-type-is-reviewed ()
  "A head whose content type is not Org: a review, reason `content-type'.
Nothing is written or sent.  The server's version cannot be taken into
an Org file, and a resolve that would take it says so and changes
nothing; keeping the file sends it as text/org on top of the server's
version."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (techo-sync-test-head-read 2 '((body . "* apples\n") (content_type . "text/markdown")))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get (techo-sync-review-of record) :kind)
                           techo-sync-test-wire (techo-sync-test-bytes "n.org"))
                     (list 'review 'content-type nil (techo-sync-test-text nil "* mine\n"))))
      (setq techo-sync-log nil)
      (techo-sync-resolve "n.org" t)
      (should (equal (list techo-sync-test-wire (techo-sync-test-record)
                           (techo-sync-test-bytes "n.org"))
                     (list nil record (techo-sync-test-text nil "* mine\n")))))
    (techo-sync-test-told-once "\\`the server's version of n\\.org is text/markdown, not Org, \
which Techo does not write into an Org file: keep the file instead, with M-x techo-sync-resolve, \
which sends it as text/org\\'")
    (techo-sync-resolve "n.org")
    (let ((put (techo-sync-test-request)))
      (should (equal (list (techo-sync-test-header put "If-Match")
                           (techo-sync-test-body put))
                     '("\"2\"" ((title . "Shopping") (body . "* mine\n")
                                (content_type . "text/org"))))))))

(ert-deftest techo-sync-test-a-merge-takes-a-techo-at-set-since ()
  "A TECHO_AT set in the file after its save is merged, and sent with the merge.
The merge is made from the file as it is: its TECHO_AT, changed on
one side, is the merge's, which goes `If-Match' the head's revision,
props and all."
  (techo-sync-test-session
    (techo-sync-test-created-with techo-sync-test-fruit)
    (techo-sync-test-refused-412 "* APPLES\n* pears\n* plums\n* figs\n* limes\n")
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (string-replace ":END:" ":TECHO_AT: 2026-12-01\n:END:"
                                    (techo-sync-test-bytes "n.org"))
                    nil "n.org" nil 'silent))
    (techo-sync-test-head-read 2 '((body . "* apples\n* pears\n* PLUMS\n* figs\n* limes\n")))
    (let ((put (techo-sync-test-request)))
      (should (equal (list (techo-sync-test-put-of put) (alist-get 'props (techo-sync-test-body put))
                           (and (string-search ":TECHO_AT: 2026-12-01\n" (techo-sync-test-bytes "n.org"))
                                t))
                     (list (list "\"2\"" techo-sync-test-m0
                                 "* APPLES\n* pears\n* PLUMS\n* figs\n* limes\n")
                           '((at . "2026-12-01")) t))))))

(ert-deftest techo-sync-test-a-hold-ends-when-the-file-takes-another-version ()
  "A save held for a limit is held no more once the file holds another version.
In review on the title, the person saves a title past the limit: held.
Taking the server's version writes it into the file, and with it the
hold goes: nothing waits, and nothing is said of it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text "Mine"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (techo-sync-test-head-read 2 '((body . "* apples\n") (title . "Theirs")))
    (should (eq (plist-get (techo-sync-review-of (techo-sync-test-record)) :kind) 'title))
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (should (eq (plist-get (techo-sync-precheck-hold (techo-sync-test-record)) :rule)
                'title-too-long))
    (techo-sync-resolve "n.org" t)
    (should (equal (list (techo-sync-precheck-hold (techo-sync-test-record))
                         (techo-sync-behind "n.org") techo-sync-test-wire
                         (and (string-search "#+title: Theirs\n" (techo-sync-test-bytes "n.org"))
                              t))
                   '(nil nil nil t)))))

(ert-deftest techo-sync-test-a-resolve-keeping-a-file-within-every-limit-holds-nothing ()
  "Keeping a file a resolve passes holds nothing, whatever was held before.
Its bytes may be those of a save held on the old base, past a limit of
the props, which the review's version does not hold: on that version
it is within every limit, and goes."
  (let* ((text (techo-sync-test-text nil "* mine\n"))
         (record (techo-sync-test-in-review
                  :hash (techo-sync-test-hash text)
                  :prechecked (list :rule 'props-too-large :limit 4096 :size 5000
                                    :hash (techo-sync-test-hash text)))))
    (should (techo-sync-precheck-hold record))
    (should-not (techo-sync-resolve-problem record (list :text text :hash "h")))
    (should-not (techo-sync-precheck-hold (techo-sync-resolved record text)))))

(ert-deftest techo-sync-test-a-refused-save-then-a-techo-at-change-is-sent ()
  "A save the server refused, then one that changes only TECHO_AT: it is sent.
It differs from the refused request, so the refusal no longer holds the
Note: the new save goes, its props and the refused tag with it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"\"]"))
    (techo-sync-test-reply (techo-sync-test-echoed 400 '((code . "invalid_request"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'refused))
    (techo-sync-test-save (string-replace ":END:" ":TECHO_AT: 2026-12-01\n:END:"
                                          (techo-sync-test-text nil nil "[\"\"]")))
    (should (equal (techo-sync-test-body (techo-sync-test-request))
                   '((title . "Shopping") (body . "* apples\n") (content_type . "text/org")
                     (tags . [""]) (props (at . "2026-12-01")))))))

(ert-deftest techo-sync-test-a-puts-props-are-judged-on-its-frozen-base ()
  "A PUT's props are judged on the node its attempt was frozen on, every copy.
So a copy sent again after the record's base moved carries the same
body as the first, as its request ID needs."
  (let* ((was (list :id techo-sync-test-id :kind "note" :title "t" :body "b\n"
                    :content-type "text/org" :props nil :tags [] :revision 3))
         (moved (plist-put (copy-sequence was) :props '((at . "2026-12-01"))))
         (record (list :id techo-sync-test-id :machine 'upload :base moved :base-mark "m"
                       :attempt (list :value (techo-sync-test-value :props '((at . "2026-12-01")))
                                      :rid "r2" :if-match 3 :was was))))
    (should (equal (alist-get 'props (techo-sync-test-body (techo-sync-put-request record)))
                   '((at . "2026-12-01"))))))

;;;; Round 2 of M3a1 (the review)

(ert-deftest techo-sync-test-a-save-while-stopped-is-the-one-sent-at-the-resume ()
  "A save taken while the Note is stopped is its latest save, bytes and all.
A save not sent (signed out), then a save naming another ID (the Note
stops), then the ID put back and a newer save: the resume sends the
newer, never the older.  Its 200 agrees the bytes the file holds, so a
later feed write takes the file from the newer save, never over it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (setq techo-sync--key nil)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (should-not techo-sync-test-wire)
    (techo-sync-test-stop-by-another-id (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-save (techo-sync-test-text nil "* two, the latest\n"))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get (plist-get record :save) :body) (plist-get record :hash))
                     (list "* two, the latest\n"
                           (techo-sync-test-hash (techo-sync-test-text nil "* two, the latest\n"))))))
    (techo-sync-test-key-again)
    (techo-sync-resume "n.org")
    (should (equal (alist-get 'body (techo-sync-test-body (techo-sync-test-request)))
                   "* two, the latest\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id 2
                                                        '((body . "* two, the latest\n")))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-page 3 3))
    (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                        techo-sync-test-id 3
                                                        '((body . "* theirs\n")))))
    (should (string-suffix-p "* theirs\n" (techo-sync-test-bytes "n.org")))
    (should (equal (plist-get (plist-get (techo-sync-test-record) :base) :revision) 3))))

(ert-deftest techo-sync-test-a-held-save-then-a-save-within-while-stopped ()
  "A held save, the Note stopped, then a save within the limit: that one goes.
The hold was the older save's; the newer, judged as it is saved, holds
nothing, and the resume sends it."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (should (techo-sync-precheck-hold (techo-sync-test-record)))
    (techo-sync-test-stop-by-another-id (techo-sync-test-text (make-string 1001 ?x)))
    (techo-sync-test-save (techo-sync-test-text "Short"))
    (techo-sync-resume "n.org")
    (should (equal (list (alist-get 'title (techo-sync-test-body (techo-sync-test-request)))
                         (techo-sync-precheck-hold (techo-sync-test-record))
                         (techo-sync-behind "n.org"))
                   '("Short" nil nil)))))

(ert-deftest techo-sync-test-a-save-while-stopped-in-a-holds-review-is-kept ()
  "A stopped Note's save that no row takes is kept as its latest save all the same.
In a held request's review the table has no row for a save; stopped
there, the save is kept as the review keeps one: its title and body,
and its bytes' hash with them, never an older save's under the newer
bytes."
  (techo-sync-test-session
    (let ((techo-sync-test-change '((body . "* theirs\n"))))
      (techo-sync-test-held-put))
    (techo-sync-test-stop-by-another-id)
    (let ((text (techo-sync-test-text "Mine" "* two\n")))
      (techo-sync-test-save text)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (and (plist-get record :stopped) t)
                             (plist-get (techo-sync-review-of record) :kind)
                             (plist-get (plist-get record :save) :title)
                             (plist-get (plist-get record :save) :body)
                             (plist-get record :hash) techo-sync-test-wire)
                       (list 'review t 'restored "Mine" "* two\n" (techo-sync-test-hash text)
                             nil)))))))

(defconst techo-sync-test-replace-skeleton
  "{\"title\":\"Shopping\",\"body\":\"\",\"content_type\":\"text/org\"}"
  "The JSON of n.org's replace, its body empty: no tags line, no props sent.")

(ert-deftest techo-sync-test-a-replace-at-the-limit-goes ()
  "A save whose replace is exactly 2 MiB goes: judged as the replace it is.
A create of it would be some bytes more (its kind and props), past
the limit; neither the save nor the freeze judges it so, and no hold
is said."
  (techo-sync-test-session
    (techo-sync-test-created)
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-text nil (techo-sync-test-escaped-body
                                                     techo-sync-test-replace-skeleton 2097152)))
    (should (equal (length (plist-get (techo-sync-test-request) :body)) 2097152))
    (should-not (techo-sync-precheck-hold (techo-sync-test-record)))
    (should (= 0 (techo-sync-test-told "is saved here but not sent")))))

(ert-deftest techo-sync-test-a-save-held-at-its-freeze-is-said-once ()
  "A save within the limits, past them on the base it then goes on, is held.
A PUT taking TECHO_AT out is out; a save setting it back, judged on
the base that holds it, sends no props and is exactly 2 MiB.  The PUT
lands: the base has none now, so the save's props go too, and it is
past the limit as it would be sent: held as it is frozen, said once,
nothing sent."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01"))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id 2
                                                        '((props . ((at . "2026-12-01")))))))
    (techo-sync-test-save (techo-sync-test-text))
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01" nil
                                                   (techo-sync-test-escaped-body
                                                    techo-sync-test-replace-skeleton 2097152)))
    (should-not (techo-sync-precheck-hold (techo-sync-test-record)))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node techo-sync-test-id 3)))
    (should (equal (list techo-sync-test-wire
                         (plist-get (techo-sync-precheck-hold (techo-sync-test-record)) :rule))
                   '(nil request-too-large)))
    (techo-sync-test-told-once "\\`n\\.org is saved here but not sent: its request is [0-9]+ \
bytes, more than the server's 2097152\\.")))

(ert-deftest techo-sync-test-a-hold-is-judged-again-at-the-hand-off ()
  "A save made while the create is out is judged again once it is a replace.
Judged as a create it is past the limit; its 201 hands it to the
upload, whose replace of it is exactly 2 MiB: the hold goes, and it is
sent, said once."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (setq techo-sync-log nil)
    (techo-sync-test-save (techo-sync-test-text nil (techo-sync-test-escaped-body
                                                     techo-sync-test-replace-skeleton 2097152)))
    (should (eq (plist-get (techo-sync-precheck-hold (techo-sync-test-record)) :rule)
                'request-too-large))
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node techo-sync-test-id 1)))
    (should (equal (list (techo-sync-precheck-hold (techo-sync-test-record))
                         (length (plist-get (techo-sync-test-request) :body)))
                   '(nil 2097152)))
    (should (= 1 (techo-sync-test-told "is saved here but not sent")))))

(ert-deftest techo-sync-test-a-hold-is-judged-again-when-the-base-moves ()
  "A save held on a base that a landing then moves is judged again on the new one.
A PUT setting TECHO_AT is out; a save with the same TECHO_AT is judged
on the old base, which has none, so its props go too and it is past
the limit.  The PUT lands: the base holds that TECHO_AT, no props go,
and the save is exactly 2 MiB: no hold, and it is sent."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01"))
    (techo-sync-test-save (techo-sync-test-at-text "2026-12-01" nil
                                                   (techo-sync-test-escaped-body
                                                    techo-sync-test-replace-skeleton 2097152)))
    (should (eq (plist-get (techo-sync-precheck-hold (techo-sync-test-record)) :rule)
                'request-too-large))
    (techo-sync-test-reply (techo-sync-test-echoed 200 (techo-sync-test-node
                                                        techo-sync-test-id 2
                                                        '((props . ((at . "2026-12-01")))))))
    (should (equal (list (techo-sync-precheck-hold (techo-sync-test-record))
                         (length (plist-get (techo-sync-test-request) :body)))
                   '(nil 2097152)))))

(ert-deftest techo-sync-test-no-answer-freezes-a-save ()
  "No answer freezes the latest save into a request: only a dispatch does.
So every create or PUT sent was judged at a freeze.  Each upload row
that sets an attempt on an answer needs a new request ID, which only a
dispatch or a retry carries: an answer's step stops there, freezing
nothing.  Each create row that freezes on an answer, a late `created'
or `replayed' of a request given up, needs that request to be the
create's own: a `created' for the base it sets, a `replayed' for the
outcome; it stops there, nothing stored.  \(A create in `established'
is handed off in the event that made it, so its row never meets one.)"
  (let* ((save (techo-sync-test-value :title (make-string 1001 ?x)))
         (freezing (lambda (machine effect)
                     (seq-filter (lambda (row) (and (memq effect (nth 4 row))
                                                    (not (memq (nth 1 row) '(dispatch retry)))
                                                    (not (eq (nth 0 row) 'established))))
                                 (plist-get machine :rows))))
         (stops (lambda (record effects row)
                  (condition-case problem
                      (progn (techo-sync-apply-effects
                              record effects
                              (list :event (nth 1 row) :rid-sent "g"
                                    :facts (seq-remove #'consp (nth 2 row))
                                    :answer (techo-sync-test-answer
                                             200 `((revision . 1)
                                                   (node . ,(techo-sync-test-node
                                                             techo-sync-test-id 1)))
                                             "g")))
                             nil)
                    (techo-sync-outside-slice (cdr problem))))))
    (should (>= (length (funcall freezing techo-machine-upload 'set-attempt)) 4))
    (dolist (row (funcall freezing techo-machine-upload 'set-attempt))
      (should (equal (list (nth 0 row) (nth 1 row)
                           (funcall stops (list :machine 'upload :state (nth 0 row) :save save
                                                :hash "h" :base '(:revision 3))
                                    '(set-attempt) row))
                     (list (nth 0 row) (nth 1 row) '(:rid-new)))))
    (should (>= (length (funcall freezing techo-machine-create 'set-frozen)) 8))
    (dolist (row (funcall freezing techo-machine-create 'set-frozen))
      (should (equal (list (nth 0 row) (nth 1 row)
                           (funcall stops (list :machine 'create :state (nth 0 row) :save save
                                                :hash "h" :given-up '((:rid "g")))
                                    (nth 4 row) row))
                     (list (nth 0 row) (nth 1 row)
                           (if (eq (nth 1 row) 'created) '(base) '(outcome))))))))

(ert-deftest techo-sync-test-a-merge-past-a-limit-says-it-is-not-sent ()
  "A merge whose result is past a limit is said once: merged, but not sent.
Never that it goes to the server as a new edit."
  (techo-sync-test-session
    (let ((mine (concat "* " (make-string 600000 ?m)))
          (theirs (concat "* " (make-string 600000 ?t))))
      (techo-sync-test-created-with techo-sync-test-fruit)
      (setq techo-sync-log nil)
      (techo-sync-test-refused-412 (string-replace "* apples" mine techo-sync-test-fruit))
      (techo-sync-test-head-read 2 `((body . ,(string-replace "* limes" theirs
                                                              techo-sync-test-fruit))))
      (should (equal (list (techo-sync-test-told "goes to the server as a new edit")
                           (techo-sync-test-told "is saved here but not sent"))
                     '(0 0)))
      (techo-sync-test-told-once "\\`n\\.org: the server's revision 2 is merged into the file, \
but not sent: its body is 1200029 bytes, more than the server's 1048576\\.  No save of it is sent \
till one is within that limit; M-x techo-sync-undo-merge puts back what the file held before the \
merge\\'"))))

(ert-deftest techo-sync-test-the-ways-out-of-a-review-follow-its-version ()
  "A review's ways out are those its version allows: taking it only when it is Org.
A content-type review whose server version is Org again (the base, from
a kept resolve, was not) may take it.  A review after a start again or
a restore, or of a held request, whose version is not Org says so, and
offers no taking it."
  (let ((record (list :file "/n/n.org" :base '(:revision 1 :content-type "text/markdown")
                      :head '(:revision 2 :content-type "text/org"))))
    (should (string-suffix-p techo-sync--review-ways-out
                             (techo-sync--review-words record '(:reason content-type)))))
  (let* ((foreign '(:revision 2 :content-type "text/markdown" :state "active" :parent nil))
         (record (list :file "/n/n.org" :base '(:revision 1 :content-type "text/org")
                       :head foreign))
         (held (techo-sync--review-words record '(:fact merge-conflict :restored t)))
         (settled (plist-get (cdr (techo-sync-settle-outcome
                                   (techo-sync-test-in-review :review nil :settle t)
                                   (plist-put (techo-sync-test-parsed-node 3) :content-type
                                              "text/markdown")
                                   "m1"))
                             :words)))
    (dolist (words (list held settled))
      (should (string-match-p "text/markdown, not Org" words))
      (should-not (string-search "C-u M-x techo-sync-resolve" words))
      (should (string-suffix-p techo-sync--foreign-ways-out words)))))

(ert-deftest techo-sync-test-a-held-note-gone-on-the-server-says-both ()
  "A held Note whose node is deleted on the server says both: gone, and not sent."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text (make-string 1001 ?x)))
    (techo-sync-test-polled (techo-sync-test-purge-item 1 2))
    (let ((why (techo-sync-behind "n.org")))
      (should (string-match-p "gone on the server\\|purged" why))
      (should (string-search "not sent: its title is 1001 characters" why)))))

(provide 'techo-sync-test)

;;; techo-sync-test.el ends here
