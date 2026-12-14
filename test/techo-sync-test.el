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
In a temporary directory, removed after.  The store is in memory."
  (declare (indent 0) (debug t))
  `(let ((default-directory
          (file-name-as-directory (make-temp-file "techo-sync-test" t)))
         (techo-http-transport #'techo-sync-test-transport)
         (techo-note-sync-function #'ignore)
         (techo-sync-server "http://techo.test")
         (techo-sync-allow-plain-http t)
         (techo-data-directory nil)
         (techo-sync-backoff 0)
         (techo-http-timeout 1)
         (techo-sync-test-wire nil)
         (techo-sync-test-script nil)
         (techo-sync-test-sent nil))
     (techo-sync-reset)
     (techo-sync--open)
     (setq techo-sync--key "techo_k"
           techo-sync--key-server techo-sync-server)
     (techo-store-set-field techo-sync--store :cursor "c0")
     (techo-store-set-field techo-sync--store :seq 0)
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
  "Save a new Note, with TAGS, and answer its probe and its create.
Return the create."
  (techo-sync-test-save (techo-sync-test-text nil nil tags))
  (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
  "Each answer is the event its status and code name, or none."
  (cl-flet ((event (machine kind status &optional code replayed)
              (techo-sync-answer-event
               machine kind
               (apply #'techo-sync-test-answer status (and code `((code . ,code)))
                      nil (and replayed '(("techo-replayed" . "true")))))))
    (should (equal (list (event 'create 'create 201) (event 'create 'create 200 nil t)
                         (event 'create 'create 412) (event 'create 'create 400)
                         (event 'create 'create 409 "request_id_reused")
                         (event 'create 'create 409 "invalid_parent")
                         (event 'create 'create 413) (event 'create 'create 401)
                         (event 'create 'create 503) (event 'create 'create 500)
                         (event 'create 'create 504) (event 'create 'create 404))
                   '(created replayed precondition-failed refused request-id-reused
                             refused too-large unauthorized fault fault fault
                             not-found)))
    (should (equal (list (event 'upload 'put 200) (event 'upload 'put 200 nil t)
                         (event 'upload 'put 409 "request_id_reused")
                         (event 'upload 'put 409 "wrong_state")
                         (event 'upload 'put 201) (event 'upload 'put 415)
                         (event 'upload 'put 428))
                   '(applied replayed request-id-reused refused nil nil nil)))
    (should (equal (list (event 'create 'probe 404 "unknown_request")
                         (event 'create 'probe 404 "not_found")
                         (event 'create 'probe 200) (event 'upload 'probe 503))
                   '(not-so-far not-found found fault)))
    (should (equal (list (techo-sync-answer-event 'create 'create '(:error timeout))
                         (techo-sync-answer-event 'upload 'put '(:error curl))
                         (techo-sync-answer-event 'upload 'put
                                                  '(:error refused :detail "x")))
                   '(restart recover nil)))))

(ert-deftest techo-sync-test-facts-of-a-create-answer ()
  "Live, echo, own, and tags acknowledged only when the server stored them otherwise."
  (let* ((save (list :title "t" :body "b\n" :tags ["Work"] :props nil))
         (record (list :machine 'create :state 'creating :frozen save :save save
                       :rid "r1" :live 7 :covered t :sends 2))
         (answer (lambda (tags)
                   (techo-sync-test-answer
                    201 (techo-sync-test-node techo-sync-test-id 1 `((tags . ,tags)))
                    "r1"))))
    (should (equal (techo-sync-facts record nil 'created
                                     (list :answer (funcall answer ["work"])
                                           :token 7 :rid-sent "r1"))
                   '(live echo covered holds-frozen budget-left tags-acknowledged
                          own parent-intended)))
    (should-not (memq 'tags-acknowledged
                      (techo-sync-facts record nil 'created
                                        (list :answer (funcall answer ["Work"])
                                              :token 7 :rid-sent "r1"))))
    (should-not (memq 'live (techo-sync-facts record nil 'created
                                              (list :answer (funcall answer ["Work"])
                                                    :token 6 :rid-sent "r1"))))
    (should-not (memq 'echo (techo-sync-facts record nil 'created
                                              (list :answer (funcall answer ["Work"])
                                                    :token 7 :rid-sent "r2"))))))

(ert-deftest techo-sync-test-facts-of-a-dispatch ()
  "The flag's two parts and the budget, as the export computes them."
  (let ((context (list :sync (list :synced techo-sync-test-m0))))
    (should (equal (techo-sync-facts '(:machine create :state queued) '(:fresh t)
                                     'dispatch context)
                   '(fresh)))
    ;; Every request of a frozen create counts against the attempt budget,
    ;; in every state: its probe, its sends and its reads (the models' `issue').
    (dolist (state '(probing creating checking))
      (should (equal (techo-sync-facts (list :machine 'create :state state
                                             :frozen '(:body "b") :sends 3 :covered t)
                                       '(:keeps t) 'dispatch context)
                     '(frozen flag-set covered)))
      (should (equal (techo-sync-facts (list :machine 'create :state state
                                             :frozen '(:body "b") :sends 4 :covered t)
                                       '(:keeps t) 'dispatch context)
                     '(frozen budget-spent flag-set covered))))
    (let ((record (list :machine 'upload :state 'idle
                        :save '(:body "new\n" :title "t" :tags :keep)
                        :agreed '(:body "old\n" :title "t" :tags :keep)
                        :base-mark techo-sync-test-m0)))
      (should (equal (techo-sync-facts record '(:keeps t) 'dispatch context)
                     '(flag-set pending)))
      (should (equal (techo-sync-facts (plist-put (copy-sequence record) :save
                                                  '(:body "old\n" :title "t" :tags :keep))
                                       '(:keeps t) 'dispatch context)
                     '(flag-set))))))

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
      (should (equal (techo-sync-sync-read-facts fresh (shows techo-sync-test-m1) 0)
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
                       :base-mark techo-sync-test-m0 :covered t :sends 1
                       :attempt (list :value save :rid "r1" :if-match 1
                                      :mark techo-sync-test-m0 :was base))))
    (cl-flet ((facts (record sync event answer)
                (techo-sync-facts record '(:keeps t) event
                                  (list :answer answer :token 3 :rid-sent "r1"
                                        :sync sync))))
      (let ((restored (techo-sync-test-answer 412 '((code . "restored")) "r1")))
        (should (equal (facts upload synced 'restored restored)
                       '(flag-set covered base-mark-stale live echo holds-attempt
                                  mark-none)))
        (should (memq 'mark-old (facts upload synced 'restored
                                       (techo-sync-test-marked techo-sync-test-m0 restored))))
        (should (memq 'syncing (facts upload due 'restored restored))))
      (should (memq 'base-unmarked
                    (techo-sync-facts (thread-first (copy-sequence upload)
                                                    (plist-put :state 'idle)
                                                    (plist-put :attempt nil)
                                                    (plist-put :base-mark nil))
                                      '(:keeps t) 'dispatch (list :sync synced))))
      (should (equal (techo-sync-facts '(:machine create :state queued) '(:keeps t)
                                       'dispatch (list :sync '(:synced nil)))
                     '(flag-set mark-unheld)))
      (should (equal (techo-sync-facts '(:machine create :state queued :bare t) '(:keeps t)
                                       'dispatch (list :sync due))
                     '(syncing flag-set))))))

(ert-deftest techo-sync-test-a-head-is-adopted-only-as-the-create-made-it ()
  "A head is adopted only as the frozen create made it, while the save holds it.
After a create that may have landed, with no promise from the server,
the head is the only proof (the models' `agrees'): the same body and
title, revision 1, active; and the latest save still the frozen create.
Anything else is not `adoptable' (M1d3b)."
  (let* ((value (list :id techo-sync-test-id :kind "note" :title "Shopping"
                      :body "* apples\n" :content-type "text/org" :tags [] :props nil))
         (record (list :id techo-sync-test-id :machine 'create :state 'checking
                       :frozen value :save value :rid "r1" :may-have-landed t
                       :sends 1 :live 3)))
    (cl-flet ((adoptable (record fields)
                (memq 'adoptable
                      (techo-sync-facts
                       record nil 'head
                       (list :answer (techo-sync-test-answer
                                      200 (techo-sync-test-node techo-sync-test-id 1 fields))
                             :token 3 :sync techo-store-fresh-sync)))))
      (should (adoptable record nil))
      (should-not (adoptable record '((body . "* pears\n"))))
      (should-not (adoptable record '((title . "Groceries"))))
      (should-not (adoptable record '((state . "trashed"))))
      (should-not (adoptable record '((revision . 2))))
      (should-not (adoptable (plist-put (copy-sequence record) :save
                                        (plist-put (copy-sequence value) :body "* pears\n"))
                             nil)))))

(ert-deftest techo-sync-test-counts-requests-as-the-models-do ()
  "A freeze or a resume starts the count, and each send adds one.
A step that sends none retires it."
  (cl-flet ((count (sends effects &optional event)
              (plist-get (car (techo-sync-apply-effects
                               (list :sends sends :save '(:body "b")
                                     :base '(:revision 1))
                               nil effects (list :event event :rid-new "r")))
                         :sends)))
    (should (= (count 3 '(set-frozen write-request-count send-create)) 1))
    (should (= (count 3 '(set-attempt write-request-count send-put)) 1))
    (should (= (count 1 '(clear-flag-fresh write-request-count send-create)) 2))
    (should (= (count 3 '(clear-result write-request-count send-get) 'resume) 1))
    (should (= (count 3 '(clear-frozen write-request-count)) 0))
    (should (= (count 3 '(set-flag)) 3))))

(ert-deftest techo-sync-test-effects-write-their-fields ()
  "An attempt freezes the save, its bytes' hash and a new ID against the base;
the record and the server are copied, never changed in place."
  (let* ((record (list :save '(:body "b\n") :hash "h" :base '(:revision 4)
                       :ids '("r0")))
         (server (list :fresh t :keeps nil))
         (result (techo-sync-apply-effects
                  record server '(set-attempt set-covered clear-flag-fresh set-flag
                                              write-request-ids write-request-count
                                              send-put)
                  (list :event 'dispatch :rid-new "r1"
                        :sync (list :synced techo-sync-test-m0)))))
    ;; A base kept with no mark: its copies would carry the mark synced to.
    (should (equal (plist-get (car result) :attempt)
                   (list :value '(:body "b\n") :rid "r1" :if-match 4 :hash "h"
                         :mark techo-sync-test-m0 :was '(:revision 4))))
    (should (equal (plist-get (car result) :ids) '("r0" "r1")))
    (should (eq (plist-get (car result) :covered) t))
    (should (equal (nth 1 result) '(:fresh nil :keeps t)))
    (should (equal (nth 2 result) '(send-put)))
    (should (equal server '(:fresh t :keeps nil)))
    (should (equal record (list :save '(:body "b\n") :hash "h" :base '(:revision 4)
                                :ids '("r0")))))
  (should-error (techo-sync-apply-effects nil nil '(drop-record) nil)
                :type 'techo-sync-outside-slice)
  (should-error (techo-sync-apply-effects nil nil '(write-given-up) '(:event head))
                :type 'techo-sync-outside-slice))

(ert-deftest techo-sync-test-a-tag-save-keeps-the-acknowledgment-only-if-kept ()
  "A tag save's `set-tag-ack' keeps the acknowledgment held only with `ack-kept'.
The models' `save_tags' keeps it for the same raw tags as a set; with
no `ack-kept', a step no model makes, the value is beyond the slice."
  (let ((record (list :tag-ack '(["Work" "Home"] . ["home" "work"])
                      :save '(:tags ["Home" "Work"]))))
    (should (equal (plist-get (car (techo-sync-apply-effects
                                    record nil '(set-tag-ack)
                                    '(:event save-tags :facts (flag-set ack-kept))))
                              :tag-ack)
                   '(["Work" "Home"] . ["home" "work"])))
    (should-error (techo-sync-apply-effects record nil '(set-tag-ack)
                                            '(:event save-tags :facts (flag-set)))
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
                                    record nil '(set-base write-given-up set-outcome)
                                    (funcall context '(own live))))
                              :agreed-hash)
                   "h"))
    (dolist (facts '((own) (live) nil))
      (should-error (techo-sync-apply-effects record nil '(set-base)
                                              (funcall context facts))
                    :type 'techo-sync-outside-slice))
    (should-error (techo-sync-apply-effects record nil '(write-given-up)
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
                 (page (make-string techo-sync-cursor-bound ?a) 3) 1))
    (should (techo-sync-page-problem
             (page (make-string (1+ techo-sync-cursor-bound) ?a) 3) 1))
    (should (techo-sync-page-problem (page "c" 3 (item 3)) 1))
    (should (techo-sync-page-problem (page "c" 3 (item 2) (item 4)) 1))
    (should (techo-sync-page-problem (page "c" 3 (item 4)) 3))
    (should (techo-sync-page-problem (page "c" 3 (item 2 "a" '((id . "b")))) 1))
    (should (techo-sync-caught-up-p (page "c" 3)))
    (should (techo-sync-caught-up-p (page "c" 3 (item 2) (item 3))))
    (should-not (techo-sync-caught-up-p (page "c" 4 (item 2) (item 3))))))

(ert-deftest techo-sync-test-what-the-feed-does-with-an-item ()
  "Skip what is not ours, held, a link or gone; apply to a clean Note.
A Note that cannot take the item is behind, a deleted node marks its
Note gone, a node alive brings a gone Note back, and only an op the
guide does not list stops the feed."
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
    (should (eq (car (techo-sync-item-action (funcall item "frobnicate" 4 4) clean))
                'stop))
    (should (eq (car (techo-sync-item-action (funcall item "frobnicate" 4 4) gone))
                'stop))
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
    (should (equal (techo-sync-item-action
                    (funcall item "trash" 4 3 '((id . "a") (state . "trashed")
                                                (parent . :null) (revision . 4)
                                                (snapshot . 3)))
                    clean)
                   '(behind . "the Note was trash on the server; that is not in this \
slice")))))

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

(defconst techo-sync-test-shell-events
  '((create capture save dispatch restart resume restore-learned created replayed
            precondition-failed refused too-large fault unauthorized not-found
            head found not-so-far request-id-reused restored)
    (upload save save-title save-tags dispatch recover resume restore-learned
            applied replayed precondition-failed refused too-large
            request-id-reused fault unauthorized not-found head found not-so-far
            restored))
  "Every event the shell feeds each machine.")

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

(ert-deftest techo-sync-test-a-save-probes-then-creates ()
  "The first save probes a fresh ID, then creates with its own.
The create carries `If-None-Match: *'."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"errands\"]"))
    (let ((probe (techo-sync-test-reply (techo-sync-test-answer
                                         404 '((code . "unknown_request"))))))
      (should (equal (plist-get probe :method) "GET"))
      (should (string-match-p "\\`http://techo\\.test/v1/requests/[0-9a-f-]\\{36\\}\\'"
                              (plist-get probe :url)))
      (should-not (string-search techo-sync-test-id (plist-get probe :url)))
      (should (equal (techo-sync-test-header probe "Authorization") "Bearer techo_k")))
    (let* ((create (techo-sync-test-request))
           (rid (techo-sync-test-header create "Techo-Request-Id")))
      (should (equal (plist-get create :url)
                     (concat "http://techo.test/v1/nodes/" techo-sync-test-id)))
      (should (equal (techo-sync-test-header create "If-None-Match") "*"))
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
        (should (equal (techo-store-fields techo-sync--store)
                       '(:fresh nil :cursor "c0" :seq 0 :keeps t)))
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

(ert-deftest techo-sync-test-a-412-stops-and-reads-nothing ()
  "A final 412 takes the step to checking, sends no read, and stops.
The stop says why."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
    (let ((record (techo-sync-test-record)))
      (should (eq (plist-get record :state) 'checking))
      (should (techo-sync-test-said "\\`412 precondition_failed"
                                    (plist-get record :stopped)))
      (should-not techo-sync-test-wire)
      (techo-sync-test-save (techo-sync-test-text nil "* more\n"))
      (should-not techo-sync-test-wire)
      ;; A resume sends nothing from here, and says why again, truly.
      (techo-sync-resume "n.org")
      (should (techo-sync-test-said "\\`the server holds a version"
                                    (plist-get (techo-sync-test-record) :stopped)))
      (should-not techo-sync-test-wire))))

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
                                        :given-up '((:rid "g1" :covered t :landed nil)
                                                    (:rid "g2" :covered nil :landed nil))
                                        :kept '((:rid "g1") (:rid "g2")))
                                  nil '(write-given-up)
                                  (list :event 'not-so-far :facts '(live) :rid-sent "g1")))
                            :kept)
                 '((:rid "g2")))))

(ert-deftest techo-sync-test-no-transition-stops-and-changes-nothing ()
  "A 409 request_id_reused to a create has no row, and stops the Note.
The stop names state and event; the record is otherwise as it was."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
                        :attempt '(:value (:body "b\n" :title "t" :tags :keep)
                                          :rid "r2" :if-match 1)
                        :given-up '((:rid "r1" :if-match 1 :covered nil :landed 2)))))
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
                 (lambda (record server event &optional context)
                   (if (eq event 'save)
                       (cons 'pending (funcall real record server event context))
                     (funcall real record server event context)))))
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
  "An answer no event names stops the Note with its status."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* x\n"))
    (techo-sync-test-reply (techo-sync-test-answer 415 '((code . "unsupported_media_type"))))
    (should (techo-sync-test-said "no event for: 415"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (should-not techo-sync-test-wire)))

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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (let ((first (techo-sync-test-reply '(:error timeout))))
      (should (plist-get (techo-sync-test-record) :may-have-landed))
      (let ((second (techo-sync-test-request)))
        (should (equal (techo-sync-test-header second "Techo-Request-Id")
                       (techo-sync-test-header first "Techo-Request-Id")))
        (should (equal (plist-get second :body) (plist-get first :body)))
        (should (= (plist-get (techo-sync-test-record) :sends) 3))))))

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
The budget, 4, counts every request of the frozen create, its probe
included (the models' `issue'): after a probe that set the flag, three
creates, covered; after one that did not, three, uncovered; with the
flag set by an earlier write, no probe and four.  The Note stalls,
saying how many requests went, and sends nothing more.  A resume sends
the same create again from a new count: four more, then it stalls
again."
  (let ((stalled '("the create got no answer after 4 requests; resume to try again"
                   nil nil)))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
      (should (plist-get (techo-sync-test-record) :covered))
      (let ((creates (techo-sync-test-lose-all)))
        (should (equal (techo-sync-test-stall creates)
                       (append '(3 ("PUT") 1 stalled creating 4) stalled)))
        (techo-sync-resume "n.org")
        (let ((again (techo-sync-test-request)))
          (should (equal (list (plist-get again :method)
                               (techo-sync-test-header again "Techo-Request-Id")
                               (plist-get (techo-sync-test-record) :sends))
                         (list "PUT" (techo-sync-test-header (car creates) "Techo-Request-Id")
                               1))))
        (should (equal (techo-sync-test-stall (techo-sync-test-lose-all))
                       (append '(4 ("PUT") 1 stalled creating 4) stalled)))))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
      (should-not (plist-get (techo-sync-test-record) :covered))
      (should (equal (techo-sync-test-stall (techo-sync-test-lose-all))
                     (append '(3 ("PUT") 1 stalled creating 4) stalled))))
    (techo-sync-test-session
      (techo-store-set-field techo-sync--store :fresh nil)
      (techo-store-set-field techo-sync--store :keeps t)
      (techo-sync-test-save (techo-sync-test-text))
      (should (equal (techo-sync-test-stall (techo-sync-test-lose-all))
                     (append '(4 ("PUT") 1 stalled creating 4) stalled))))))

(ert-deftest techo-sync-test-a-budget-spent-on-probes-stalls-the-create ()
  "A create whose budget went on its probes stalls, and a resume sends it.
Two cases no exploration went deep enough to meet, each a named run of
the create model since M1d2; before, the table had no row and the Note
waited for good, a resume or not.  A fresh client's probe is refused
three times, so the create goes as the fourth request and its answer
is lost.  And three probes are lost, then an older server answers the
fourth with a plain 404: the create stalls before it is sent at all."
  (cl-flet ((stalled-then-resumed ()
              (let ((record (techo-sync-test-record)))
                (should (equal (list (plist-get record :state) (plist-get record :stage)
                                     (plist-get record :sends) (plist-get record :waiting)
                                     (plist-get record :stopped) (techo-sync-test-urls))
                               '(stalled creating 4 nil
                                 "the create got no answer after 4 requests; resume to try again"
                                 nil))))
              (techo-sync-resume "n.org")
              (should (equal (list (plist-get (techo-sync-test-request) :method)
                                   (plist-get (techo-sync-test-record) :state)
                                   (plist-get (techo-sync-test-record) :sends))
                             '("PUT" creating 1)))))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text))
      (dotimes (_ 3)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
      (techo-sync-test-reply '(:error timeout))
      (stalled-then-resumed))
    (techo-sync-test-session
      (techo-sync-test-save (techo-sync-test-text))
      (dotimes (_ 3) (techo-sync-test-reply '(:error timeout)))
      (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
      (stalled-then-resumed))))

(ert-deftest techo-sync-test-a-resume-gives-a-waiting-create-a-new-budget ()
  "A resume sends a create that waits or stopped with its budget spent.
The Note waits or stops, having spent its budget.  The person's resume
starts a new budget, as it does for a stalled Note, so the create goes;
without that every dispatch after met the spent budget and waited
again, for good.  Two cases M1d2's review met with no row, each with a
spec's table since M1d3b2 gave them rows: three refused probes, then
the create refused too, with no row for that 503: it stops.  And no
mark held, three probes lost, then `unknown_request', with no row to
stall the dispatch after: it waits."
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
      (let ((techo-machine-create
             (techo-sync-test-table-without techo-machine-create 'creating 'fault 'bare)))
        (techo-sync-test-save (techo-sync-test-text))
        (dotimes (_ 4)
          (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
        (should (plist-get (techo-sync-test-record) :stopped))
        (resumed)))
    (techo-sync-test-session
      (let ((techo-machine-create
             (techo-sync-test-table-without techo-machine-create 'creating 'dispatch
                                            'budget-spent)))
        (techo-sync-test-save (techo-sync-test-text))
        (dotimes (_ 3) (techo-sync-test-reply '(:error timeout)))
        (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
        (should (plist-get (techo-sync-test-record) :waiting))
        (resumed)))))

;; M1d3b2: four combinations M1d2's review met where no row took the
;; client's own event, each a named run of the create model since.  The
;; shell does there what the model does.

(ert-deftest techo-sync-test-lost-probes-then-the-flag-stall-the-create ()
  "No mark held, three probes lost, then `unknown_request': the create stalls.
The flag is set, still fresh, and the budget went on the probes, so the
dispatch after stalls before the create is sent, as the create model
does; before M1d3b2 no row took that dispatch, and the Note waited.  A
resume sends the create, covered, with no mark."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (dotimes (_ 3) (techo-sync-test-reply '(:error timeout)))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stage)
                           (plist-get record :sends) (plist-get record :waiting)
                           (plist-get record :stopped) (techo-sync-field :keeps)
                           (techo-sync-field :fresh) (techo-sync-test-urls))
                     '(stalled creating 4 nil
                       "the create got no answer after 4 requests; resume to try again"
                       t t nil))))
    (techo-sync-resume "n.org")
    (let ((create (techo-sync-test-request)) (record (techo-sync-test-record)))
      (should (equal (list (plist-get create :method) (techo-sync-test-header create "Techo-Mark")
                           (plist-get record :state) (plist-get record :sends)
                           (plist-get record :covered) (plist-get record :bare))
                     '("PUT" nil creating 1 t t))))))

(ert-deftest techo-sync-test-a-create-refused-at-its-budget-stalls ()
  "Three probes refused, then the create refused too: it stalls, then is resumed.
The create went as the fourth request, uncovered.  A 503 is not
applied: the create stays to be sent again, nothing in doubt, as the
create model does; before M1d3b2 no row took the 503, and the Note
stopped.  Its budget is spent, so the dispatch after stalls.  A resume
sends the same create."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (dotimes (_ 3)
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (let ((create (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
          (record (techo-sync-test-record)))
      (should (equal (list (plist-get create :method) (plist-get record :state)
                           (plist-get record :stage) (plist-get record :sends)
                           (plist-get record :covered) (plist-get record :may-have-landed)
                           (plist-get record :waiting) (plist-get record :stopped)
                           (techo-sync-test-urls))
                     '("PUT" stalled creating 4 nil nil nil
                       "its budget of 4 requests is spent; resume to try again" nil)))
      (techo-sync-resume "n.org")
      (let ((again (techo-sync-test-request)))
        (should (equal (list (plist-get again :method)
                             (techo-sync-test-header again "Techo-Request-Id")
                             (plist-get (techo-sync-test-record) :sends))
                       (list "PUT" (techo-sync-test-header create "Techo-Request-Id") 1)))))))

(ert-deftest techo-sync-test-a-lost-create-at-its-budget-on-a-flag-set-since-stalls ()
  "An uncovered create at its budget, lost after the flag was set, stalls.
A probe lost and two refused, so the create goes as the fourth request,
on a clear flag: uncovered.  While it is out the flag is set by hand,
the shortest way to these facts; the spec of a second Note's echo
between a create's sends reaches them by the shell's own events.
The lost answer is taken, as the create
model takes it: the create stays uncovered, since a flag set after a
send covers none sent before, and may have landed.  Before M1d3b2 no
row took it, and the Note waited.  Its budget is spent, so the dispatch
after stalls."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply '(:error timeout))
    (dotimes (_ 2)
      (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
    (should (equal (list (plist-get (techo-sync-test-request) :method)
                         (plist-get (techo-sync-test-record) :covered))
                   '("PUT" nil)))
    (techo-store-set-field techo-sync--store :keeps t)
    (techo-sync-test-reply '(:error timeout))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stage)
                           (plist-get record :sends) (plist-get record :covered)
                           (plist-get record :may-have-landed) (plist-get record :waiting)
                           (plist-get record :stopped) (techo-sync-test-urls))
                     '(stalled creating 4 nil t nil
                       "the create got no answer after 4 requests; resume to try again"
                       nil))))))

(ert-deftest techo-sync-test-an-older-servers-404-after-a-lost-probe-sends-the-create ()
  "A mark held, the probe lost, then an older server's plain 404: the create goes.
The flag is clear, still fresh.  The dispatch sends the create,
uncovered, and clears fresh, as the create model does; before M1d3b2
no row took that dispatch, and the Note waited, a resume or not."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply '(:error timeout))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "not_found"))))
    (let ((create (techo-sync-test-request)) (record (techo-sync-test-record)))
      (should (equal (list (plist-get create :method) (plist-get create :url)
                           (techo-sync-test-header create "If-None-Match")
                           (techo-sync-test-header create "Techo-Request-Id")
                           (plist-get record :state) (plist-get record :sends)
                           (plist-get record :covered) (plist-get record :waiting)
                           (plist-get record :stopped)
                           (techo-sync-field :keeps) (techo-sync-field :fresh))
                     (list "PUT" (techo-sync-test-node-url) "*" (plist-get record :rid)
                           'creating 3 nil nil nil nil nil))))))

(ert-deftest techo-sync-test-a-create-resent-waits-longer-each-time ()
  "Each resend of a create with no answer waits twice as long, a minute at most.
Nothing goes before the wait is over.  The wait counts the requests of
the create's budget, its probe included: with the flag set by an
earlier write, 10, 20 and 40 seconds before the second, third and
fourth create, then a minute before the Note stalls; after a probe,
20, 40, then a minute."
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
        (progn
          (techo-sync-test-session
            (let ((techo-sync-backoff 10))
              (techo-store-set-field techo-sync--store :fresh nil)
              (techo-store-set-field techo-sync--store :keeps t)
              (techo-sync-test-save (techo-sync-test-text))
              (should (equal (waits 4) '(10 20 40 60)))
              (should (equal (list (plist-get (techo-sync-test-record) :state)
                                   techo-sync-test-wire)
                             '(stalled nil)))))
          (techo-sync-test-session
            (let ((techo-sync-backoff 10))
              (techo-sync-test-save (techo-sync-test-text))
              (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
              (should (equal (waits 3) '(20 40 60)))
              (should (equal (list (plist-get (techo-sync-test-record) :state)
                                   techo-sync-test-wire)
                             '(stalled nil))))))
      ;; No backoff's timer outlives the spec.
      (cancel-function-timers #'techo-sync--pump-timer))))

(ert-deftest techo-sync-test-a-probe-with-no-answer-stalls-and-a-resume-asks-again ()
  "A new Note whose probe gets no answer four times stalls, saying so.
An offline first save: each lost probe is asked again until the
budget is spent, then the Note stalls and nothing more is sent.  A
resume asks again from a new count: the probe, then one create,
covered.  A lost answer is a timeout or a request the transport could
not send; the client holds the mark or none yet (no answer showed
one)."
  (dolist (lost '((:error timeout) (:error not-sent :detail "Connection refused")))
    (dolist (mark (list techo-sync-test-m0 nil))
      (techo-sync-test-session
        (when mark (techo-sync-test-synced mark))
        (techo-sync-test-save (techo-sync-test-text))
        (dotimes (_ techo-sync-attempt-budget)
          (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url)))
          (techo-sync-test-reply lost))
        (let ((record (techo-sync-test-record)))
          (should (equal (list (plist-get record :state) (plist-get record :stage)
                               (plist-get record :stopped) techo-sync-test-wire
                               (techo-sync-busy-p))
                         (list 'stalled 'probing
                               "no answer after 4 requests; resume to try again"
                               nil nil)))
          (should (techo-sync-test-said "n.org: no answer after 4 requests"
                                        (techo-sync-test-logged "no answer"))))
        (techo-sync-resume "n.org")
        (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url)))
        (unless mark
          ;; The first answer shows the first mark: set aside, the sync reads
          ;; it, and the probe goes again.
          (techo-sync-test-reply (techo-sync-test-marked
                                  techo-sync-test-m0
                                  (techo-sync-test-answer 404 '((code . "unknown_request")))))
          (techo-sync-test-read-mark techo-sync-test-m0))
        (techo-sync-test-reply (techo-sync-test-marked
                                techo-sync-test-m0
                                (techo-sync-test-answer 404 '((code . "unknown_request")))))
        (should (equal (list (plist-get (techo-sync-test-record) :state)
                             (plist-get (techo-sync-test-record) :covered))
                       '(creating t)))
        (let ((create (techo-sync-test-reply
                       (techo-sync-test-marked
                        techo-sync-test-m0
                        (techo-sync-test-echoed 201 (techo-sync-test-node
                                                     techo-sync-test-id 1)))))
              (record (techo-sync-test-record)))
          (should (equal (list (plist-get create :method)
                               (techo-sync-test-header create "If-None-Match")
                               (seq-count (lambda (r) (equal (plist-get r :method) "PUT"))
                                          techo-sync-test-sent)
                               (plist-get record :machine) (plist-get record :state)
                               (plist-get record :stopped) techo-sync-test-wire)
                         '("PUT" "*" 1 upload idle nil nil))))))))

(defconst techo-sync-test-other-id "019ae000-0000-7000-8000-000000000002"
  "A second Note's ID, after `techo-sync-test-id' in the store's order.")

(defun techo-sync-test-other-text ()
  "Return the second Note's file text: the Note's, under the other ID."
  (string-replace techo-sync-test-id techo-sync-test-other-id (techo-sync-test-text)))

(ert-deftest techo-sync-test-a-second-notes-echo-between-a-creates-sends-stalls-it ()
  "A flag set between an uncovered create's sends does not cover it.
No mark held.  Three probes refused, so the create goes fourth,
uncovered, and is lost: it stalls.  Resumed, it goes again and is lost
again.  While it waits its backoff a second Note's create is answered
with the echo, which sets the flag.  The first Note's sends up to its
budget are lost too: the restart is taken, the create still uncovered,
and the dispatch after stalls.  Before M1d3b2 no row took that restart,
and the Note waited (the slice's review)."
  (techo-sync-test-session
    (let ((techo-sync-backoff 1000)
          (due (lambda ()
                 (techo-store-put-record
                  techo-sync--store techo-sync-test-id
                  (plist-put (techo-sync-record techo-sync-test-id) :retry-at nil))
                 (techo-sync--pump))))
      (techo-sync-test-save (techo-sync-test-text))
      (dotimes (_ 3)
        (techo-sync-test-reply (techo-sync-test-answer 503 '((code . "unavailable")))))
      (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
      (techo-sync-test-reply '(:error timeout))
      (funcall due)
      (should (eq (plist-get (techo-sync-test-record) :state) 'stalled))
      (techo-sync-resume "n.org")
      (funcall due)
      (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
      (techo-sync-test-reply '(:error timeout))
      (should (null techo-sync-test-wire))
      (techo-sync-test-save (techo-sync-test-other-text) "o.org")
      (techo-sync-test-reply
       (techo-sync-test-echoed 201 (techo-sync-test-node techo-sync-test-other-id 1)))
      (should (techo-sync-field :keeps))
      (dotimes (_ 3)
        (funcall due)
        (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
        (techo-sync-test-reply '(:error timeout)))
      (funcall due)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :sends)
                             (plist-get record :covered)
                             (plist-get record :may-have-landed)
                             (plist-get record :waiting) techo-sync-test-wire)
                       '(stalled 4 nil t nil nil)))))))

(ert-deftest techo-sync-test-two-new-notes-sharing-the-flag-are-created ()
  "Two new Notes in a new store: each is created, one node each, no stop.
The flag, and whether it is fresh, are the server's: the Notes share
them.  The other Note is saved first and its probe sets the flag,
still fresh, since only a create's send clears that.  The Note, first
in the store's order, then freezes its create on a flag that is set:
no probe, the create goes covered.  Then the other's create, covered
too.  With the mark held and every answer showing it, and with none."
  (dolist (mark (list nil techo-sync-test-m0))
    (techo-sync-test-session
      (when mark (techo-sync-test-synced mark))
      (cl-flet ((marked (answer) (if mark (techo-sync-test-marked mark answer) answer)))
        (techo-sync-test-save (techo-sync-test-other-text) "o.org")
        (techo-sync-test-save (techo-sync-test-text) "n.org")
        (let ((probe (techo-sync-test-reply
                      (marked (techo-sync-test-answer 404 '((code . "unknown_request")))))))
          (should (string-search "/v1/requests/" (plist-get probe :url))))
        (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
          (let ((record (techo-sync-record id)) (create (techo-sync-test-request)))
            (should (equal (list (plist-get create :method) (plist-get create :url)
                                 (techo-sync-test-header create "If-None-Match")
                                 (plist-get record :state) (plist-get record :covered)
                                 (plist-get record :stopped))
                           (list "PUT" (concat "http://techo.test/v1/nodes/" id) "*"
                                 'creating t nil)))
            (techo-sync-test-reply (marked (techo-sync-test-echoed
                                            201 (techo-sync-test-node id 1))))))
        (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
          (let ((record (techo-sync-record id)))
            (should (equal (list id (plist-get record :machine) (plist-get record :state)
                                 (plist-get (plist-get record :base) :revision)
                                 (plist-get record :stopped))
                           (list id 'upload 'idle 1 nil)))))
        (should (equal (mapcar (lambda (r) (plist-get r :method)) techo-sync-test-sent)
                       '("GET" "PUT" "PUT")))
        (should (equal (list (techo-sync-field :fresh) (techo-sync-field :keeps)) '(nil t)))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-probe-not-settled-meets-a-flag-another-note-set ()
  "A Note whose probe settled nothing is created on a flag another Note set.
Two new Notes.  The other Note's probe goes first and settles nothing:
its answer shows the server's first mark and is set aside for the
sync's read, or it is a 503.  The Note, first in the store's order,
then has the wire: its probe sets the flag and its create clears
fresh.  The other Note, still probing, meets a flag that is set and no
longer fresh: no second probe, its create goes covered.  Each Note is
created, one node each; neither waits or stops."
  (dolist (first-mark '(t nil))
    (techo-sync-test-session
      (unless first-mark (techo-sync-test-synced techo-sync-test-m0))
      (cl-flet ((marked (answer) (techo-sync-test-marked techo-sync-test-m0 answer)))
        (techo-sync-test-save (techo-sync-test-other-text) "o.org")
        (techo-sync-test-save (techo-sync-test-text) "n.org")
        (if first-mark
            (progn
              (techo-sync-test-reply
               (marked (techo-sync-test-answer 404 '((code . "unknown_request")))))
              (techo-sync-test-read-mark techo-sync-test-m0))
          (techo-sync-test-reply
           (marked (techo-sync-test-answer 503 '((code . "unavailable"))))))
        (should (equal (plist-get (techo-sync-record techo-sync-test-other-id) :state)
                       'probing))
        ;; The Note's probe, then its create.
        (let ((probe (techo-sync-test-reply
                      (marked (techo-sync-test-answer 404 '((code . "unknown_request")))))))
          (should (string-search "/v1/requests/" (plist-get probe :url))))
        (techo-sync-test-reply
         (marked (techo-sync-test-echoed 201 (techo-sync-test-node techo-sync-test-id 1))))
        (should (equal (list (techo-sync-field :fresh) (techo-sync-field :keeps)) '(nil t)))
        ;; The other Note: no probe of its own again, its create, covered.
        (let ((record (techo-sync-record techo-sync-test-other-id))
              (create (techo-sync-test-request)))
          (should (equal (list (plist-get create :method) (plist-get create :url)
                               (plist-get record :state) (plist-get record :covered)
                               (plist-get record :waiting) (plist-get record :stopped))
                         (list "PUT" (concat "http://techo.test/v1/nodes/"
                                             techo-sync-test-other-id)
                               'creating t nil nil)))
          (techo-sync-test-reply
           (marked (techo-sync-test-echoed
                    201 (techo-sync-test-node techo-sync-test-other-id 1)))))
        (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
          (let ((record (techo-sync-record id)))
            (should (equal (list id (plist-get record :machine) (plist-get record :state)
                                 (plist-get (plist-get record :base) :revision)
                                 (plist-get record :waiting) (plist-get record :stopped))
                           (list id 'upload 'idle 1 nil nil)))))
        (should-not techo-sync-test-wire)))))

(ert-deftest techo-sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next ()
  "A Note whose turn sends nothing leaves the wire to the next, in that pump.
The Note, first in the store's order, loses its probes until its budget
is spent: the dispatch after stalls it and sends nothing.  The other
Note's probe goes then, with nothing else to set the pump going; with
no other Note, a page of the feed asked for meanwhile."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-save (techo-sync-test-other-text) "o.org")
    (dotimes (_ techo-sync-attempt-budget)
      (techo-sync-test-reply '(:error timeout)))
    (should (equal (list (plist-get (techo-sync-test-record) :state)
                         (plist-get (techo-sync-record techo-sync-test-other-id) :state)
                         (length techo-sync-test-wire))
                   '(stalled probing 1)))
    (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url))))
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
takes either: it is tried, and waits again on them, quietly.  A resume
tries it now: it waits again, and says so."
  (techo-sync-test-session
    (let ((techo-machine-create
           (techo-sync-test-table-without techo-machine-create 'queued 'dispatch))
          (before nil) (after nil) (log nil))
      (let ((techo-sync--key nil))
        (techo-sync-test-save (techo-sync-test-text)))
      (setq before (techo-sync-test-record))
      (techo-sync-push)
      (setq after (techo-sync-test-record) log techo-sync-log)
      (should (equal (techo-sync-test-without :waiting after) before))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (plist-get after :stopped) techo-sync-test-sent (techo-sync-busy-p))
                     '(dispatch (fresh mark-unheld) nil nil nil)))
      (should (equal (techo-sync-test-waits)
                     (list (concat "n.org waits: the create table has no row for state `queued' \
and event `dispatch' (fresh mark-unheld).  Nothing was sent; it is tried again when something \
changes, and M-x techo-sync-resume tries it now"))))
      (techo-sync-push)
      (techo-sync-push)
      (should (equal (list techo-sync-log (techo-sync-test-record) techo-sync-test-sent)
                     (list log after nil)))
      (techo-sync--event (lambda () (techo-sync--owe techo-sync-test-id 'probe)))
      (techo-sync-push)
      (should (equal (list techo-sync-test-sent (techo-sync-busy-p)) '(nil nil)))
      (techo-store-put-record techo-sync--store techo-sync-test-id after)
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-push)
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (length (techo-sync-test-waits))
                           (and (techo-sync-test-said "\\`n.org waits: .* (fresh)\\."
                                                      (nth 2 (car techo-sync-log)))
                                (nth 1 (car techo-sync-log)))
                           techo-sync-test-sent)
                     '(dispatch (fresh) 1 step nil)))
      (techo-sync-resume "n.org")
      (should (equal (list (length (techo-sync-test-waits))
                           (and (techo-sync-test-said "\\`n.org waits: the create table"
                                                      (car (techo-sync-test-waits)))
                                t)
                           (plist-get (techo-sync-test-record) :state) (techo-sync-test-waiting :event)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-sent
                           (techo-sync-busy-p))
                     '(2 t queued dispatch nil nil nil))))))

(ert-deftest techo-sync-test-a-note-resumed-in-probing-waits-then-is-created ()
  "A Note is resumed in probing, and another Note's probe sets the flag: it waits.
Then both are created, with no one resuming it again.  The Note's probes
are lost until its budget is spent, and it stalls; the other Note's
probe goes, and the Note is resumed meanwhile.  That probe sets the
flag, still fresh: the Note's dispatch in `probing' meets `fresh' with
`flag-set', which no model met there, so it waits, sending nothing.  The
other's create clears fresh; once it is answered, the Note's facts are
not those it waited on, and its create goes, covered.  M1a3's scratch
probe, p-resume.el, stopped here."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-save (techo-sync-test-other-text) "o.org")
    (dotimes (_ techo-sync-attempt-budget)
      (techo-sync-test-reply '(:error timeout)))
    (techo-sync-resume "n.org")
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (let ((record (techo-sync-test-record)))
      (should (equal (list (plist-get record :state) (plist-get record :stopped)
                           (techo-sync-test-waiting :event) (techo-sync-test-urls))
                     (list 'probing nil 'dispatch
                           (list (concat "http://techo.test/v1/nodes/" techo-sync-test-other-id)))))
      (should (= (length (techo-sync-test-waits)) 1)))
    (techo-sync-test-reply (techo-sync-test-echoed
                            201 (techo-sync-test-node techo-sync-test-other-id 1)))
    (let ((create (techo-sync-test-request)))
      (should (equal (list (plist-get create :method) (plist-get create :url)
                           (techo-sync-test-header create "If-None-Match")
                           (plist-get (techo-sync-test-record) :covered))
                     (list "PUT" (techo-sync-test-node-url) "*" t)))
      (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-node
                                                          techo-sync-test-id 1))))
    (dolist (id (list techo-sync-test-id techo-sync-test-other-id))
      (let ((record (techo-sync-record id)))
        (should (equal (list id (plist-get record :machine) (plist-get record :state)
                             (plist-get record :stopped) (plist-get record :waiting))
                       (list id 'upload 'idle nil nil)))))
    (should (equal (mapcar (lambda (r) (plist-get r :method)) techo-sync-test-sent)
                   '("GET" "GET" "GET" "GET" "GET" "PUT" "PUT")))
    (should-not techo-sync-test-wire)))

(ert-deftest techo-sync-test-an-answer-with-no-row-still-stops ()
  "An answer from the server that no row takes stops the Note; it does not wait.
A 409 `request_id_reused' to a create.  No wait is marked or told, and
the next pump asks the table nothing."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
met: no row could judge it, so it waits.  The other Note's probe goes."
  (techo-sync-test-session
    (let ((real (symbol-function 'techo-sync-facts)))
      (cl-letf (((symbol-function 'techo-sync-facts)
                 (lambda (record server event &optional context)
                   (let ((facts (funcall real record server event context)))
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
                       '(queued nil dispatch t probing 1)))
        (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url)))))))

(ert-deftest techo-sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change ()
  "A lost answer no row takes waits, and is taken once its facts change.
A spec's create table with no row for a probe's lost answer while no
mark is held.  The probe's timeout is `restart': the Note waits, its
request no longer out, its record otherwise as it was.  A mark synced
to changes its facts: the next pump takes the same `restart', as the
answer to the same request, then the dispatch after it asks again."
  (techo-sync-test-session
    (let ((techo-machine-create
           (techo-sync-test-table-without techo-machine-create 'probing 'restart 'mark-unheld))
          (before nil))
      (techo-sync-test-save (techo-sync-test-text))
      (setq before (techo-sync-test-record))
      (techo-sync-test-reply '(:error timeout))
      (should (equal (techo-sync-test-without :waiting (techo-sync-test-record))
                     (plist-put (copy-sequence before) :in-flight nil)))
      (should (equal (list (techo-sync-test-waiting :event) (techo-sync-test-waiting :facts)
                           (plist-get (techo-sync-test-record) :stopped) techo-sync-test-wire
                           (techo-sync-busy-p) (length (techo-sync-test-waits)))
                     '(restart (frozen fresh covered mark-unheld) nil nil nil 1)))
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-push)
      (let ((record (techo-sync-test-record)))
        (should (equal (list (plist-get record :state) (plist-get record :waiting)
                             (plist-get record :may-have-landed) (plist-get record :sends)
                             (plist-get record :stopped))
                       '(probing nil t 2 nil))))
      (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url))))))

(defun techo-sync-test-second-restore ()
  "Learn a restore to a third mark through the feed's page; pump after."
  (let ((mark "00000000000000a2")
        (page (techo-sync-test-answer 200 '((items . []) (cursor . "c0")
                                            (latest . ((seq . 0)))))))
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-marked mark page))
    (techo-sync-test-read-mark mark)
    (when (and techo-sync-test-wire
               (string-search "/v1/changes?" (car (techo-sync-test-urls))))
      (techo-sync-test-reply (techo-sync-test-marked mark page)))
    (techo-sync-push)))

(ert-deftest techo-sync-test-a-step-taken-while-waiting-ends-the-wait ()
  "A waiting Note that another event moves on waits no more: what it owes goes.
With the tables as they are.  A write from a base read before the last
sync is refused 401 and stops; resumed, its `dispatch' has no row and it
waits.  A second restore takes it to `checking', owing a read of its
node: the read is sent."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (let ((page (techo-sync-test-answer 200 '((items . []) (cursor . "c0")
                                              (latest . ((seq . 0)))))))
      (techo-sync-poll)
      (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 page))
      (techo-sync-test-read-mark techo-sync-test-m1)
      (when techo-sync-test-wire
        (techo-sync-test-reply (techo-sync-test-marked techo-sync-test-m1 page))))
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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (techo-sync-test-reply (techo-sync-test-echoed 401 '((code . "unauthorized"))))
    (should (techo-sync-test-said "refused the key (401)"
                                  (plist-get (techo-sync-test-record) :stopped)))))

(ert-deftest techo-sync-test-folded-tags-are-acknowledged ()
  "Raw tags the server stored in another form are acknowledged: no needless replace."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\"]"))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (techo-sync-test-reply (techo-sync-test-echoed
                            201 (techo-sync-test-node techo-sync-test-id 1
                                                      '((tags . ["work"])))))
    (should (equal (plist-get (techo-sync-test-record) :tag-ack) '(["Work"] . ["work"])))
    (should-not (techo-sync-pending-p (techo-sync-test-record)))
    (should-not techo-sync-test-wire)))

(defconst techo-sync-test-ack '(["Work" "Home"] . ["home" "work"])
  "The acknowledgment of the raw tags `Work', `Home', stored folded.")

(defun techo-sync-test-handed-off (&optional older mark)
  "Create the Note with the tags `Work', `Home', which the server folds.
OLDER: a server that keeps no request IDs, its probe's 404 plain and
its 201 unechoed.  MARK: the 201 shows it.  The upload record takes
the Note with the acknowledgment, and not the create's `covered'."
  (techo-sync-test-save (techo-sync-test-text nil nil "[\"Work\",\"Home\"]"))
  (techo-sync-test-reply (if older (techo-sync-test-answer 404)
                           (techo-sync-test-answer 404 '((code . "unknown_request")))))
  (let* ((node (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"]))))
         (answer (if older (techo-sync-test-answer 201 node)
                   (techo-sync-test-echoed 201 node))))
    (techo-sync-test-reply (if mark (techo-sync-test-marked mark answer) answer)))
  (let ((record (techo-sync-test-record)))
    (should (eq (plist-get record :machine) 'upload))
    (should (equal (plist-get record :tag-ack) techo-sync-test-ack))
    (should-not (plist-get record :covered)))
  (should (eq (not (plist-get (techo-sync--server-fields) :keeps)) (and older t))))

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
    (should (plist-get (techo-sync-test-record) :covered))
    (techo-sync-test-reordered 2 t)))

(ert-deftest techo-sync-test-a-reorder-keeps-the-creates-acknowledgment ()
  "A save that only reorders tags the create's 201 acknowledged keeps it.
The hand-off carries the acknowledgment and not the create's `covered'
\(note-create.md); the upload model's runs from the hand-off take the
save (check-tag-nodes.py, `test_upload_reorder_after_the_hand_off_*').
It stopped the Note, and every later edit that kept the new order."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-reordered 1 t)))

(ert-deftest techo-sync-test-a-reorder-keeps-an-older-servers-acknowledgment ()
  "As the create's, on a server that keeps no request IDs: the flag clear.
The probe's plain 404 and the unechoed 201 leave the flag clear at the
hand-off; the reorder is taken, and the edit's PUT goes uncovered."
  (techo-sync-test-session
    (techo-sync-test-handed-off t)
    (techo-sync-test-reordered 1 nil)
    (should-not (plist-get (techo-sync--server-fields) :keeps))))

(ert-deftest techo-sync-test-a-reorder-while-a-put-is-out ()
  "A reorder while the PUT is out is taken, the acknowledgment kept.
The PUT's 200 then acknowledges the raw tags it sent, which the latest
save holds as a set: the reorder is no edit, and nothing more is sent;
the next edit's PUT carries the new order.  The upload model's
`test_upload_reorder_while_a_put_is_out_*' (check-tag-nodes.py), on a
server that keeps request IDs and on one that keeps none."
  (dolist (older '(nil t))
    (techo-sync-test-session
      (techo-sync-test-handed-off older)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
      (should (equal (alist-get 'tags (techo-sync-test-body (techo-sync-test-request)))
                     ["Work" "Home"]))
      (techo-sync-test-reorder "* one\n" 'waiting)
      (let ((node (techo-sync-test-node techo-sync-test-id 2
                                        '((tags . ["home" "work"]) (body . "* one\n")))))
        (techo-sync-test-reply (if older (techo-sync-test-answer 200 node)
                                 (techo-sync-test-echoed 200 node))))
      (techo-sync-test-acknowledged techo-sync-test-ack)
      (techo-sync-test-sends-the-new-order 2 (not older)))))

(ert-deftest techo-sync-test-a-reorder-while-refused ()
  "A reorder while Refused is taken, the acknowledgment kept.
The refused request still holds the latest save, its tags as a set, so
the Note stays Refused and sends nothing; an edit that differs is sent
with the new order.  The upload model's `test_upload_reorder_while_\
refused_*' (check-tag-nodes.py), with and without request IDs."
  (dolist (older '(nil t))
    (techo-sync-test-session
      (techo-sync-test-handed-off older)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
      (let ((too-large '((code . "payload_too_large"))))
        (techo-sync-test-reply (if older (techo-sync-test-answer 413 too-large)
                                 (techo-sync-test-echoed 413 too-large))))
      (should (eq (plist-get (techo-sync-test-record) :state) 'refused))
      (techo-sync-test-reorder "* one\n" 'refused)
      (should-not techo-sync-test-wire)
      (techo-sync-test-sends-the-new-order 1 (not older)))))

(defun techo-sync-test-reorder-in-a-hold (state)
  "Reorder the Note's tags while its PUT is held after a restore, in STATE.
In `checking' its node's read is out, in `looking' its lookup.  The
hold goes on: the held PUT goes again with its frozen tags, `Work',
`Home', under the new mark, and its 200 acknowledges them; the next
edit's PUT carries the new order."
  (techo-sync-test-synced techo-sync-test-m0)
  (techo-sync-test-handed-off nil techo-sync-test-m0)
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

(defun techo-sync-test-restore-learnt (how)
  "Learn a restore, the mark m1, while the Note rests on a base read at m0.
HOW is `feed', the feed's page showing it, or `note', a second Note's
create answered showing it; that create is held and goes on."
  (cl-flet ((m1 (answer) (techo-sync-test-marked techo-sync-test-m1 answer)))
    (pcase how
      ('feed
       (techo-sync-poll)
       (techo-sync-test-reply (m1 (techo-sync-test-feed-page)))
       (techo-sync-test-read-mark techo-sync-test-m1)
       (techo-sync-test-reply (m1 (techo-sync-test-feed-page))))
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

(defun techo-sync-test-first-mark-met ()
  "Meet the first mark, m0, on a second Note's create, after the hand-off.
The Note rests on a base read with no mark (rule 1)."
  (techo-sync-test-save (techo-sync-test-other-text) "o.org")
  (techo-sync-test-reply (techo-sync-test-marked
                          techo-sync-test-m0 (techo-sync-test-echoed 201 (techo-sync-test-other-node))))
  (techo-sync-test-read-mark techo-sync-test-m0)
  (dotimes (_ 3)
    (when techo-sync-test-wire
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m0
                              (techo-sync-test-echoed 201 (techo-sync-test-other-node))))))
  (should-not techo-sync-test-wire)
  (let ((record (techo-sync-test-record)))
    (should (equal (list (plist-get record :state) (plist-get record :stopped)
                         (plist-get record :base-mark) (techo-sync-test-sync :synced))
                   (list 'idle nil nil techo-sync-test-m0)))))

(defun techo-sync-test-put-lands (as-it-was tags body &optional restored)
  "Answer the Note's PUT, which carries TAGS and BODY, until it lands.
AS-IT-WAS is its base's node.  RESTORED: the PUT carries the mark m0
to a database restored to m1, whose 412 holds it; its node is read
again, as it was, its lookup says `unknown_request', and it goes again
under m1.  Otherwise the PUT follows rule 1's read of its node, all at
m0.  Its 200 lands."
  (let* ((mark (if restored techo-sync-test-m1 techo-sync-test-m0))
         (revision (alist-get 'revision as-it-was)))
    (cl-flet ((marked (answer) (techo-sync-test-marked mark answer)))
      (unless restored
        (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
        (techo-sync-test-reply (marked (techo-sync-test-answer 200 as-it-was))))
      (let* ((put (techo-sync-test-request))
             (rid (techo-sync-test-header put "Techo-Request-Id")))
        (should (equal (list (plist-get put :method)
                             (techo-sync-test-header put "Techo-Mark")
                             (techo-sync-test-header put "If-Match")
                             (alist-get 'tags (techo-sync-test-body put))
                             (alist-get 'body (techo-sync-test-body put)))
                       (list "PUT" techo-sync-test-m0 (format "\"%d\"" revision) tags body)))
        (when restored
          (techo-sync-test-reply (marked (techo-sync-test-echoed 412 '((code . "restored")))))
          (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
          (techo-sync-test-reply (marked (techo-sync-test-answer 200 as-it-was)))
          (techo-sync-test-reply (marked (techo-sync-test-answer
                                          404 '((code . "unknown_request")))))
          (let ((again (techo-sync-test-request)))
            (should (equal (list (techo-sync-test-header again "Techo-Request-Id")
                                 (techo-sync-test-header again "Techo-Mark")
                                 (alist-get 'tags (techo-sync-test-body again)))
                           (list rid mark tags)))))
        (techo-sync-test-reply
         (marked (techo-sync-test-echoed
                  200 (techo-sync-test-node techo-sync-test-id (1+ revision)
                                            `((tags . ["home" "work"]) (body . ,body))))))))))

(ert-deftest techo-sync-test-a-reorder-after-a-restore-learnt-at-rest ()
  "A reorder at rest, the base read before a restore learnt since, is taken.
The restore learnt from the feed, or from a second Note's answer; the
base the hand-off's, or a PUT's after it.  The next edit's PUT carries
the old mark and the new order: held, then sent again, it lands, and
its 200 acknowledges the new order.  The upload model's
`test_upload_reorder_at_rest_after_a_restore_learnt' and, with no PUT
since the hand-off, `..._with_a_mark_met_since_the_hand_off'."
  (dolist (case '((feed nil) (note nil) (feed put)))
    (techo-sync-test-session
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-handed-off nil techo-sync-test-m0)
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
        (techo-sync-test-put-lands base ["Home" "Work"] "* pears\n" t)
        (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))))))

(ert-deftest techo-sync-test-a-reorder-at-rest-with-a-mark-met-since-the-hand-off ()
  "A reorder at rest, the first mark met since the hand-off, is taken.
The next edit's node is read first (rule 1); its PUT carries the new
order, and its 200 acknowledges it.  The upload model's
`test_upload_reorder_at_rest_with_a_mark_met_since_the_hand_off'."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-first-mark-met)
    (techo-sync-test-reorder "* apples\n" 'idle)
    (should-not techo-sync-test-wire)
    (techo-sync-test-save (techo-sync-test-text nil "* pears\n" "[\"Home\",\"Work\"]"))
    (techo-sync-test-put-lands (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
                               ["Home" "Work"] "* pears\n")
    (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))))

(ert-deftest techo-sync-test-a-reorder-while-reading-the-node-before-the-first-write ()
  "A reorder during rule 1's read of the node is taken.
The read shows the node as it was, so the PUT goes with its frozen
tags, and its 200 acknowledges them; the next edit's PUT carries the
new order.  The upload model's
`test_upload_reorder_while_reading_the_node_before_the_first_write'."
  (techo-sync-test-session
    (techo-sync-test-handed-off)
    (techo-sync-test-first-mark-met)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (should (plist-get (techo-sync-test-record) :reading))
    (techo-sync-test-reorder "* one\n" 'checking)
    (techo-sync-test-put-lands (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
                               ["Work" "Home"] "* one\n")
    (techo-sync-test-acknowledged techo-sync-test-ack)
    (techo-sync-test-sends-the-new-order 2 t)))

(ert-deftest techo-sync-test-a-reorder-while-a-put-is-out-after-a-restore-learnt ()
  "A reorder while a PUT with the mark before a restore is out is taken.
The PUT is held, sent again with its frozen tags under the new mark,
and lands; its 200 acknowledges them; the next edit's PUT carries the
new order.  The upload model's
`test_upload_reorder_while_a_put_is_out_after_a_restore_learnt'."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-handed-off nil techo-sync-test-m0)
    (techo-sync-test-restore-learnt 'feed)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (techo-sync-test-reorder "* one\n" 'waiting)
    (techo-sync-test-put-lands (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
                               ["Work" "Home"] "* one\n" t)
    (techo-sync-test-acknowledged techo-sync-test-ack)
    (techo-sync-test-sends-the-new-order 2 t)))

(ert-deftest techo-sync-test-a-body-and-a-reorder-in-one-save-after-a-restore ()
  "A save of a new body and the tags reordered, after a restore, is taken whole.
Its PUT carries the old mark and the new order: held, then sent again,
it lands, and its 200 acknowledges the new order."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-handed-off nil techo-sync-test-m0)
    (techo-sync-test-restore-learnt 'feed)
    (techo-sync-test-reorder "* one\n" 'waiting)
    (techo-sync-test-put-lands (techo-sync-test-node techo-sync-test-id 1 '((tags . ["home" "work"])))
                               ["Home" "Work"] "* one\n" t)
    (techo-sync-test-acknowledged '(["Home" "Work"] . ["home" "work"]))))

(ert-deftest techo-sync-test-a-reorder-while-refused-after-the-flag-is-set-elsewhere ()
  "A reorder while Refused, its request uncovered and the flag set since, is taken.
A server that kept no request IDs refused it; a second Note's echo set
the flag.  An edit that differs is sent, covered, with the new order.
The upload model's
`test_upload_reorder_while_refused_after_the_flag_is_set_elsewhere'."
  (techo-sync-test-session
    (techo-sync-test-handed-off t)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n" "[\"Work\",\"Home\"]"))
    (techo-sync-test-reply (techo-sync-test-answer 413 '((code . "payload_too_large"))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'refused))
    (techo-sync-test-save (techo-sync-test-other-text) "o.org")
    (techo-sync-test-reply (techo-sync-test-echoed 201 (techo-sync-test-other-node)))
    (should (plist-get (techo-sync--server-fields) :keeps))
    (should-not (plist-get (techo-sync-test-record) :covered))
    (techo-sync-test-reorder "* one\n" 'refused)
    (should-not techo-sync-test-wire)
    (techo-sync-test-sends-the-new-order 1 t)))

(ert-deftest techo-sync-test-a-props-change-stops-an-upload ()
  "The upload machine sends no props: a changed TECHO_AT stops the Note."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (replace-regexp-in-string
                           ":END:" ":TECHO_AT: 2026-12-01\n:END:"
                           (techo-sync-test-text) t t))
    (should (techo-sync-test-said "TECHO_AT" (plist-get (techo-sync-test-record) :stopped)))
    (should-not techo-sync-test-wire)))

;;;; Live, saves during requests, and stops

(ert-deftest techo-sync-test-a-second-save-while-probing-is-kept ()
  "Two quick saves of a new Note: the second is kept while the probe is out.
It reaches the server once the create is answered."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-save (techo-sync-test-text nil "* apples\n* more\n"))
    (should-not (plist-get (techo-sync-test-record) :stopped))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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

(ert-deftest techo-sync-test-an-answer-to-a-stopped-note-is-settled ()
  "A Note stopped while its PUT is out: the 200 still moves its base."
  (techo-sync-test-session
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
    (techo-sync-test-save (replace-regexp-in-string
                           ":END:" ":TECHO_AT: 2026-12-01\n:END:"
                           (techo-sync-test-text nil "* one\n") t t))
    (should (plist-get (techo-sync-test-record) :stopped))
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

(ert-deftest techo-sync-test-writes-carry-the-mark ()
  "A create carries the mark synced to, a replace its base's; reads carry none.
Before any mark is held a create goes with none, and that is noted."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (should (equal (plist-get (techo-sync-test-request) :method) "PUT"))
    (should-not (techo-sync-test-header (techo-sync-test-request) "Techo-Mark"))
    (should (plist-get (techo-sync-test-record) :bare)))
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (let ((create (techo-sync-test-created)))
      (should (equal (techo-sync-test-header create "Techo-Mark") techo-sync-test-m0)))
    (should-not (techo-sync-test-header (car techo-sync-test-sent) "Techo-Mark"))
    (should-not (plist-get (techo-sync-test-record) :bare))
    (should (equal (plist-get (techo-sync-test-record) :base-mark) techo-sync-test-m0))
    (techo-sync-test-save (techo-sync-test-text nil "* pears\n"))
    (should (equal (techo-sync-test-header (techo-sync-test-request) "Techo-Mark")
                   techo-sync-test-m0))))

(ert-deftest techo-sync-test-the-first-mark-comes-from-the-syncs-own-read ()
  "An answer showing a first mark settles nothing and brings a sync.
The mark held is the one the sync's own read shows, sent after that
answer, never the one the answer showed."
  (techo-sync-test-session
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m0
                            (techo-sync-test-answer 404 '((code . "unknown_request")))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'probing))
    (should (techo-sync-field :fresh))
    (should (equal (techo-sync-test-sync :suspect) techo-sync-test-m0))
    (should-not (techo-sync-test-sync :synced))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))
    (techo-sync-test-read-mark techo-sync-test-m1)
    (should (equal (list (techo-sync-test-sync :synced) (techo-sync-test-sync :left)
                         (techo-sync-test-sync :suspect))
                   (list techo-sync-test-m1 (list techo-sync-test-m0) nil)))
    (should (equal (techo-sync-field :cursor) "c0"))
    ;; The work goes on by itself: the probe again.
    (should (string-search "/v1/requests/" (plist-get (techo-sync-test-request) :url)))))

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
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest))))
  ;; A probe's answer too, whose rows in the table do not name the sync.
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-store-put-sync techo-sync--store
                          (thread-first (techo-store-sync techo-sync--store)
                                        (plist-put :suspect techo-sync-test-m1)
                                        (plist-put :round 1)))
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m0
                            (techo-sync-test-answer 404 '((code . "unknown_request")))))
    (should (eq (plist-get (techo-sync-test-record) :state) 'probing))
    (should-not (techo-sync-field :keeps))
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
    ;; The feed's page, set aside while the sync was due, goes first.
    (techo-sync-test-reply (techo-sync-test-marked
                            techo-sync-test-m1
                            (techo-sync-test-answer
                             200 '((items . []) (cursor . "c0") (latest . ((seq . 0)))))))
    (should-not techo-sync-test-wire)
    (techo-sync-resume "n.org")
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (should (equal (plist-get (techo-sync-test-request) :method) "GET"))))

(ert-deftest techo-sync-test-a-stopped-note-takes-the-restore-and-sends-nothing ()
  "A stopped Note takes the restore: held, its node's read owed till resumed."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-created)
    (techo-sync-test-save (techo-sync-test-text nil "* mine\n"))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "precondition_failed"))))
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
      (techo-sync-test-reply (techo-sync-test-marked
                              techo-sync-test-m1
                              (techo-sync-test-answer
                               200 '((items . []) (cursor . "c0") (latest . ((seq . 0)))))))
      (should-not (reads))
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
The Note stops for a merge, which is not in this slice."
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
    (should (techo-sync-test-said "not as it was"
                                  (plist-get (techo-sync-test-record) :stopped)))
    (should (plist-get (techo-sync-test-record) :held))))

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
          (progn
            (should (equal (list change (techo-sync-test-puts)) (list change nil)))
            (should (techo-sync-test-said "not as it was"
                                          (plist-get (techo-sync-test-record) :stopped))))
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
lookup) and stalls there, as the table says; a create goes to read
revision 1, which this slice does not send."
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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
The probe and two lost creates; the third create, the fourth request,
meets the restore.  It stalls at its first read, before sending it,
and a resume reads its node."
  (techo-sync-test-session
    (techo-sync-test-synced techo-sync-test-m0)
    (techo-sync-test-save (techo-sync-test-text))
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
The Note keeps its own stop and its reason."
  (techo-sync-test-session
    (let ((techo-sync-test-change '((body . "* theirs\n"))))
      (techo-sync-test-held-put))
    (let ((stop (plist-get (techo-sync-test-record) :stopped)))
      (should (techo-sync-test-said "not as it was" stop))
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
    (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
    (techo-sync-test-reply (techo-sync-test-echoed 412 '((code . "restored"))))
    (should (eq (techo-sync-test-sync :suspect) :unshown))
    (should (equal (techo-sync-test-urls) (list techo-sync-test-latest)))))

(ert-deftest techo-sync-test-a-held-lookup-asks-the-given-up-ids-first ()
  "Rule 9 before rule 5: a given-up ID not yet settled is asked before the own."
  (should (equal (techo-sync--asking '(:machine upload :attempt (:rid "own")
                                                :given-up ((:rid "g1" :landed 2)
                                                           (:rid "g2" :landed nil))))
                 "g2"))
  (should (equal (techo-sync--asking '(:machine upload :attempt (:rid "own")
                                                :given-up ((:rid "g1" :landed unknown))))
                 "own"))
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
                                    nil '(write-given-up) context))
                              :given-up)
                   '((:rid "g1" :landed nil) (:rid "g2" :landed nil))))))

(defun techo-sync-test-upload-save ()
  "Return the latest save of the upload specs below: a Note value."
  (list :id techo-sync-test-id :kind "note" :title "Shopping" :body "* apples\n"
        :content-type "text/org" :tags ["work"] :props nil))

(ert-deftest techo-sync-test-rule-1s-read-at-the-budget-is-spent ()
  "Rule 1's read finds the node as it was, its budget spent: `budget-spent'.
No named trace of the models reaches it; their explorations do."
  (let* ((answer (techo-sync-test-answer 200 (techo-sync-test-node techo-sync-test-id 7
                                                                     '((tags . ["work"])))))
         (node (techo-sync--node (techo-sync--json answer)))
         (record (list :id techo-sync-test-id :machine 'upload :state 'checking :reading t
                       :sends 4 :live 5 :save (techo-sync-test-upload-save) :base node
                       :attempt (list :value (techo-sync-test-upload-save) :rid "r1"
                                      :if-match 7 :mark "m" :was node))))
    (should (equal (techo-sync-facts record '(:keeps t) 'head
                                     (list :answer answer :token 5 :sync '(:synced "m")))
                   '(flag-set base-mark-stale reading live holds-attempt as-it-was
                              budget-spent)))))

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
                  (techo-sync-facts record '(:keeps t) 'replayed
                                    (list :answer answer :token 5 :rid-sent "r1"))))))

(ert-deftest techo-sync-test-a-412-stall-resumes-with-the-heads-read ()
  "An upload that stalls at a 412 resumes with the read of the head.
No named trace of the models reaches it; their explorations do."
  (should (eq (techo-sync--stage '(:machine upload) 'precondition-failed 'waiting nil)
              'checking)))

(ert-deftest techo-sync-test-unknown-request-is-final-only-when-every-copy-was-marked ()
  "A given-up ID's `unknown_request' is final only if every copy was marked.
After a sync, a create sent with none (`bare'), or a PUT whose kept
copy had none, stays unknown, not dropped."
  (let ((left (list :synced techo-sync-test-m1 :left (list techo-sync-test-m0))))
    (cl-flet ((rest (record facts)
                (techo-sync--given-up record (list :event 'not-so-far :facts facts
                                                   :rid-sent "g1" :sync left))))
      (should (equal (rest '(:machine create :bare t
                                      :given-up ((:rid "g1" :covered t :landed nil)))
                           '(live))
                     '((:rid "g1" :covered t :landed unknown))))
      (should-not (rest '(:machine create
                                   :given-up ((:rid "g1" :covered t :landed nil)))
                        '(live))))
    (cl-flet ((facts (mark)
                (techo-sync-facts
                 (list :machine 'upload :state 'looking :live 3
                       :attempt '(:rid "own" :value (:body "b\n")) :sends 1
                       :given-up '((:rid "g1" :covered t :landed nil))
                       :kept (list (list :rid "g1" :mark mark)))
                 nil 'not-so-far
                 (list :answer (techo-sync-test-answer 404 '((code . "unknown_request")))
                       :token 3 :rid-sent "g1" :sync left))))
      (should (memq 'given-up-unmarked (facts nil)))
      (should-not (memq 'given-up-unmarked (facts techo-sync-test-m0))))))

(ert-deftest techo-sync-test-a-base-from-before-any-mark-is-read-first ()
  "Rule 1: once a mark is held, a base kept with none is read before it is written.
On the node as it was the request goes with the mark synced to;
otherwise nothing goes."
  (dolist (same '(t nil))
    (techo-sync-test-session
      (techo-sync-test-created)
      (should-not (plist-get (techo-sync-test-record) :base-mark))
      (techo-sync-test-synced techo-sync-test-m0)
      (techo-sync-test-save (techo-sync-test-text nil "* one\n"))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
      (should (plist-get (techo-sync-test-record) :reading))
      (techo-sync-test-reply
       (techo-sync-test-marked
        techo-sync-test-m0
        (techo-sync-test-answer 200 (techo-sync-test-node
                                     techo-sync-test-id 1
                                     (and (not same) '((title . "Theirs")))))))
      (if (not same)
          (progn (should-not techo-sync-test-wire)
                 (should (plist-get (techo-sync-test-record) :stopped)))
        (let ((put (techo-sync-test-request)))
          (should (equal (plist-get put :method) "PUT"))
          (should (equal (techo-sync-test-header put "If-Match") "\"1\""))
          (should (equal (techo-sync-test-header put "Techo-Mark") techo-sync-test-m0))
          (should (equal (plist-get (techo-sync-test-record) :base-mark)
                         techo-sync-test-m0))
          (should-not (plist-get (techo-sync-test-record) :reading)))))))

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
A request out is held and its node read; a Note at rest is unchanged."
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
        (should (equal (techo-sync-record other) before)))
      (should (plist-get (techo-sync-test-record) :held))
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url)))))))

(ert-deftest techo-sync-test-a-held-create-goes-again-with-the-new-mark ()
  "A create out at a restore is held, its node read, its ID looked up.
No node and `unknown_request': the same create again, its ID, with the
new mark.  With the flag set by an earlier write, that is the fourth
request of its budget, and it goes at once.  After a probe the hold's
answered reads spent the budget: the Note stalls, saying so, and a
resume sends it."
  (dolist (probe '(nil t))
    (techo-sync-test-session
      (techo-sync-test-synced techo-sync-test-m0)
      (unless probe
        (techo-store-set-field techo-sync--store :fresh nil)
        (techo-store-set-field techo-sync--store :keeps t))
      (techo-sync-test-save (techo-sync-test-text))
      (when probe
        (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request")))))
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
        (when probe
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
Its node's read is on the wire.  Return the held request's ID."
  (techo-sync-test-synced techo-sync-test-m0)
  (if create
      (progn (techo-sync-test-save (techo-sync-test-text))
             (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request")))))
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
      (techo-sync-test-reply (techo-sync-test-answer 200 (techo-sync-test-node
                                                          techo-sync-test-id 2))))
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

(ert-deftest techo-sync-test-a-410-stops-the-feed ()
  "An expired cursor stops the feed; the cursor stays."
  (techo-sync-test-session
    (techo-sync-poll)
    (techo-sync-test-reply (techo-sync-test-answer 410 '((code . "cursor_expired"))))
    (should (techo-sync-test-said "\\`410 cursor_expired" (techo-sync-feed-stop)))
    (should (equal (techo-sync-field :cursor) "c0"))
    (should-not (techo-sync-busy-p))))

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
    (techo-sync-test-save (replace-regexp-in-string
                           ":END:" ":TECHO_AT: 2026-12-01\n:END:" (techo-sync-test-text) t t))
    (should (plist-get (techo-sync-test-record) :stopped))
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
Once the page is applied nothing more is asked."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (delete-file "n.org")
    (techo-sync-test-holds-only-itself "n\\.org, is gone: restore it, or forget it")
    (should-not techo-sync-test-wire)
    (should-not (techo-sync-busy-p))))

(ert-deftest techo-sync-test-an-open-buffer-holds-only-its-note ()
  "A Note open in a buffer is not written: only it is held back.
Its file stays as it was, and the person can ask why it is behind."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((bytes (techo-sync-test-bytes "n.org")) (buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn
            (techo-sync-test-holds-only-itself "\\`n\\.org is open in a buffer")
            (should (equal (techo-sync-test-bytes "n.org") bytes))
            (should (equal (techo-sync-behind "n.org")
                           "revision 2 waits: n.org is open in a buffer: close it, \
then poll again"))
            (should-not (techo-sync-behind "o/o.org"))
            (should-not (techo-sync-test-behind :tried))
            (should-not techo-sync-test-wire))
        (kill-buffer buffer)))))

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
The person is told once; the file and the base stay.  A later poll
does not try the Note again, though it was behind, and passes over
its items that show no node."
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((bytes (techo-sync-test-bytes "n.org")) (buffer (find-file-noselect "n.org")))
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
        (kill-buffer buffer))
      (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
      (should (techo-sync-test-said "deleted" (plist-get (techo-sync-test-record) :gone)))
      (should (= 1 (techo-sync-test-told "\\`n\\.org is gone on the server")))
      (should (techo-sync-test-said "\\`gone on the server: " (techo-sync-behind "n.org")))
      (should (equal (list (techo-sync-field :cursor) (techo-sync-feed-stop)
                           (techo-sync-test-bytes "n.org")
                           (plist-get (plist-get (techo-sync-test-record) :base) :revision))
                     (list "c3" nil bytes 1)))
      ;; Closed now, but gone: not tried again, and its later items with
      ;; no node are passed over.
      (techo-sync-poll)
      (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c3"))))
      (techo-sync-test-reply (techo-sync-test-items
                              (techo-sync-test-item 4 techo-sync-test-id 4 "purge" :null)))
      (should (equal (list (techo-sync-field :cursor) techo-sync-test-wire
                           (techo-sync-test-bytes "n.org"))
                     (list "c4" nil bytes))))))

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

(ert-deftest techo-sync-test-what-stops-the-whole-feed-still-does ()
  "An op the guide does not list, a refused page or a malformed one stops the feed.
The cursor stays; no Note is behind, and the other Note's change after
it is not read."
  (dolist (page (list (techo-sync-test-items
                       (techo-sync-test-item 1 techo-sync-test-id 2 "frobnicate")
                       (techo-sync-test-item 2 techo-sync-test-other-id 2))
                      (techo-sync-test-answer 500 '((code . "internal")))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed))
                 (should (techo-sync-test-behind)))
        (kill-buffer buffer)))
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
    (let ((n (find-file-noselect "n.org")) (o (find-file-noselect "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (kill-buffer n)
        (kill-buffer o)))
    (techo-sync-poll)
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-node-url))))
    (techo-sync-forget "o/o.org")
    (techo-sync-test-reply (techo-sync-test-read-answer))
    (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2")))))
  (techo-sync-test-session
    (techo-sync-test-two-notes)
    (let ((buffer (find-file-noselect "n.org")))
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
        (kill-buffer buffer)))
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
    (let ((n (find-file-noselect "n.org")) (o (find-file-noselect "o/o.org")))
      (unwind-protect
          (progn
            (techo-sync-poll)
            (techo-sync-test-reply (techo-sync-test-both-changed))
            (should (equal (list (techo-sync-test-behind :revision)
                                 (techo-sync-test-behind :revision techo-sync-test-other-id)
                                 techo-sync-test-wire)
                           '(2 2 nil)))
            (kill-buffer o)
            (techo-sync-poll)
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-other-url))))
            (techo-sync-test-reply (techo-sync-test-other-read))
            (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
            (techo-sync-test-reply (techo-sync-test-empty-page 2))
            (should (string-search "bread" (techo-sync-test-bytes "o/o.org")))
            (should-not (techo-sync-test-behind nil techo-sync-test-other-id))
            (should (techo-sync-test-said "open in a buffer" (techo-sync-test-behind :why)))
            (should (= 1 (techo-sync-test-told "\\`n\\.org is behind the server"))))
        (kill-buffer n)
        (when (buffer-live-p o) (kill-buffer o))))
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
        (techo-sync-test-reply (techo-sync-test-answer 404 '((code . "unknown_request"))))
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
        (should (techo-sync-test-said "archived, trashed or moved"
                                      (techo-sync-test-behind :why)))
        ;; Nor judged again: a file cause that comes meanwhile leaves the
        ;; read's words.
        (let ((buffer (find-file-noselect "n.org")))
          (unwind-protect
              (progn
                (techo-sync-poll)
                (should (equal (techo-sync-test-urls) (list (techo-sync-test-page-url "c2"))))
                (techo-sync-test-reply (techo-sync-test-empty-page 2))
                (should (techo-sync-test-said "archived, trashed or moved"
                                              (techo-sync-test-behind :why))))
            (kill-buffer buffer)))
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
    (let ((n (find-file-noselect "n.org")) (o (find-file-noselect "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (kill-buffer n)
        (kill-buffer o)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
    (let ((n (find-file-noselect "n.org")) (o (find-file-noselect "o/o.org")))
      (unwind-protect
          (progn (techo-sync-poll)
                 (techo-sync-test-reply (techo-sync-test-both-changed)))
        (kill-buffer n)
        (kill-buffer o)))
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
      (let ((buffer (find-file-noselect "n.org")))
        (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
          (kill-buffer buffer)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
    (let ((buffer (find-file-noselect "n.org")))
      (unwind-protect (techo-sync-test-holds-only-itself "open in a buffer")
        (kill-buffer buffer)))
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
  "A whole number above zero; more than the guide's most is the most."
  (should (eql (techo-sync-retry-after "1") 1))
  (should (eql (techo-sync-retry-after "900") 900))
  (should (eql (techo-sync-retry-after "901") 900))
  (should (eql (techo-sync-retry-after "86400") 900))
  (dolist (value '(nil "" "0" "-5" "1.5" "5 " "soon" "Wed, 09 Dec 2026 10:00:00 GMT"
                       "99999999999999999999"))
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
                      "probe" #'ignore)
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
              (should (eq (plist-get (techo-sync-record id) :state) 'probing))
              (should (string-search "/v1/requests/"
                                     (plist-get (techo-sync-test-request) :url)))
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
  "The client's one sync record starts synced to no mark, and is copied both ways."
  (let ((store (techo-store-open nil)))
    (unwind-protect
        (progn
          (should (equal (techo-store-sync store)
                         '(:synced nil :left nil :suspect nil :sends 0 :round 0
                                   :stalled nil)))
          (let ((sync (techo-store-sync store)))
            (techo-store-put-sync store (plist-put sync :synced "00000000000000a0"))
            (plist-put sync :synced "changed")
            (should (equal (plist-get (techo-store-sync store) :synced) "00000000000000a0"))
            (plist-put (techo-store-sync store) :round 9)
            (should (eql (plist-get (techo-store-sync store) :round) 0))))
      (techo-store-close store))))

(ert-deftest techo-sync-test-the-logs-are-bounded ()
  "Each log keeps `techo-sync-log-size' entries.
Six requests answered, the probe first: the five puts after it are kept."
  (techo-sync-test-session
    (let ((techo-sync-log-size 5))
      (techo-sync-test-created)
      (dotimes (i 4)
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
  "Settings are options of the `techo' group; commands are autoloaded."
  (dolist (option '(techo-sync-server techo-sync-page-limit techo-sync-poll-interval
                                      techo-sync-attempt-budget techo-sync-backoff
                                      techo-http-transport techo-http-timeout))
    (should (custom-variable-p option))
    (should (assq option (get 'techo 'custom-group))))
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
      (should (equal (techo-sync-test-paths) '("/v1/login" "/v1/account" "/v1/changes/latest")))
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
         (let ((techo-sync-test-script
                (append (techo-sync-test-login-script techo-sync-test-k1 techo-sync-test-key)
                        (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
           (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in))
           (should (eq (techo-sync-logout) 'signed-out)))))
      (techo-sync-test-restart)
      ;; Another data directory's key for the same server.
      (techo-sync--key-save "techo.test" "80" techo-sync-test-k2 "techo_b_secret")
      (let ((techo-sync-test-script
             (append (techo-sync-test-login-script techo-sync-test-k3 "techo_k3_secret")
                     (list (lambda (_) (techo-sync-test-answer 200 '((revoked . 1))))))))
        (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
      (should-not (string-search "techo_b_secret" (format "%S" techo-sync-test-sent)))
      (should (equal (list case (techo-sync-test-paths))
                     (list case (pcase case
                                  ('killed (list "/v1/login" "/v1/account" "/v1/changes/latest"
                                                 (format "/v1/keys/%s/revoke" techo-sync-test-k1)))
                                  ('not-stored '("/v1/login" "/v1/account" "/v1/changes/latest"))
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
                     (list nil nil '("/v1/login" "/v1/account" "/v1/changes/latest")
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

;;;; Write intents across a restart (M1c1)

(defun techo-sync-test-on-disk ()
  "Sign in to a store on disk, then enrol and create the Note.
The feed's end is then seq 9."
  (let ((techo-sync-test-script (techo-sync-test-login-script techo-sync-test-k1
                                                              techo-sync-test-key)))
    (should (eq (techo-sync-login "ada@example.com" "pass word") 'signed-in)))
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
      (techo-sync-test-key-again)
      (techo-sync-poll)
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
    (let ((buffer (find-file-noselect "n.org"))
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
        (kill-buffer buffer)))))

(ert-deftest techo-sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock ()
  "Keeping a Note behind, gone or back checks the scope's lock first.
The lock is lost as the cause is found: an open buffer (stubbed), a
node deleted, and a gone Note's node shown alive.  The session ends,
and the store's record is as it was."
  (dolist (cause '(:behind :gone :back))
    (techo-sync-test-scoped
      (techo-sync-test-on-disk)
      (when (eq cause :back)
        (techo-store-put-record techo-sync--store techo-sync-test-id
                                (plist-put (techo-sync-test-record) :gone "deleted")))
      (let ((lost nil) (held (symbol-function 'techo-store-lock-held-p))
            (action (symbol-function 'techo-sync-item-action)))
        (cl-letf (((symbol-function 'techo-store-lock-held-p)
                   (lambda (lock) (and (not lost) (funcall held lock))))
                  ((symbol-function 'techo-note-buffers)
                   (lambda (_) (setq lost t) (list (current-buffer))))
                  ((symbol-function 'techo-sync-item-action)
                   (lambda (item record)
                     (let ((got (funcall action item record)))
                       (when (memq (car got) '(gone back)) (setq lost t))
                       got))))
          (techo-sync-poll)
          (techo-sync-test-reply
           (techo-sync-test-items (techo-sync-test-item 10 techo-sync-test-id 2 nil
                                                        (and (eq cause :gone) :null)))))
        (should (equal (list cause lost techo-sync--store) (list cause t nil)))
        (techo-sync-test-restart)
        (let ((store (techo-store-open (expand-file-name "store.db"
                                                         (techo-sync-test-scope)))))
          (unwind-protect
              (let ((record (techo-store-record store techo-sync-test-id)))
                (should (equal (list cause (plist-get record :behind) (plist-get record :gone))
                               (list cause nil (and (eq cause :back) "deleted")))))
            (techo-store-close store)))))))

(defun techo-sync-test-behind-on-disk ()
  "In a store on disk, put the Note behind: open in a buffer at a page."
  (techo-sync-test-on-disk)
  (let ((buffer (find-file-noselect "n.org")))
    (unwind-protect
        (progn (techo-sync-poll)
               (techo-sync-test-reply (techo-sync-test-items
                                       (techo-sync-test-item 10 techo-sync-test-id 2))))
      (kill-buffer buffer)))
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

(provide 'techo-sync-test)

;;; techo-sync-test.el ends here
