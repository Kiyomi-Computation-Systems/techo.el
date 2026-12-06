;;; techo-sync.el --- Sync Techo Notes: the imperative shell -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0k's imperative shell around slice 0j's functional core,
;; `techo-machine.el'.  `.plans/one-note.md' is its design note.
;;
;; The cycle is always the same.  A save, an answer or a dispatch is an
;; event; the shell works out the facts that hold for it
;; (`techo-sync-facts'), asks `techo-machine-step' for the next state
;; and its effects from the create or the upload table, writes the
;; effects into the Note's record (`techo-sync-apply-effects') and makes
;; the one request a send effect names.  The answer comes back as the
;; next event (`techo-sync-answer-event').
;;
;; A step is taken whole or not at all.  When the tables have no row
;; for a state and event, or a row asks for a value this slice cannot
;; work out, the Note stops with a message and its record is as it was.
;; When a row asks for a read this slice does not send (a merge, a
;; recovery), the step is taken, the read is not sent, and the Note
;; stops with a message.  `techo-sync-resume' carries a stopped Note on.
;;
;; A Note is "locally edited" when its file's projection differs from
;; the projection recorded at the last agreement with the server: the
;; same function on both sides, so normalising a server's value never
;; makes a write by itself.
;;
;; The feed: `techo-sync-poll' pages `/v1/changes' from the stored
;; cursor and applies the one case this slice has, a newer revision of
;; an enrolled Note that is closed and not locally edited: read the
;; node, decide again just before the write, write the file by the
;; worker's write.  Anything else stops the feed with a message, and
;; the cursor stays where it was.
;;
;; Everything but the key is in memory (`techo-store.el'): a restart
;; forgets it.  The key is in `auth-source'.

;;; Code:

(require 'auth-source)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'url-parse)
(require 'url-util)
(require 'techo-http)
(require 'techo-machine)
(require 'techo-note)
(require 'techo-store)

;;;; Settings

(defcustom techo-sync-server nil
  "The Techo server's URL, such as \"https://techo.example.com\", with no path."
  :type '(choice (const :tag "None" nil) string)
  :group 'techo)

(defcustom techo-sync-page-limit 50
  "How many feed items a page asks for."
  :type 'natnum
  :group 'techo)

(defcustom techo-sync-attempt-budget 4
  "Requests for one frozen write between resumes, as the models count them."
  :type 'natnum
  :group 'techo)

(defcustom techo-sync-poll-interval nil
  "Seconds between polls of the feed once signed in; nil polls when asked."
  :type '(choice (const :tag "Only when asked" nil) number)
  :group 'techo)

(defcustom techo-sync-create-resends 6
  "Resends of one create that got no answer before the Note stops.
The shell's own rule.  Since M1r2 the create table stalls a create whose
budget is spent: the shell counts that budget, for a create being sent,
in these resends (`techo-sync--create-budget-spent-p'), so the table
stalls the Note where this cap would stop it; the cap is a backstop."
  :type 'natnum
  :group 'techo)

(defcustom techo-sync-backoff 1.0
  "Seconds before the first resend of a create; each next waits twice as long.
At most a minute."
  :type 'number
  :group 'techo)

(defcustom techo-sync-log-size 500
  "How many entries each of `techo-sync-log' and `techo-sync-requests' keeps."
  :type 'natnum
  :group 'techo)

(defconst techo-sync-cursor-bound 65536
  "The longest cursor, in bytes, a page may carry: the client's own bound.")

(defconst techo-sync-ops
  '("create" "update" "restore" "archive" "unarchive" "trash" "untrash" "move"
    "tags" "done" "wontdo" "reopen" "link" "unlink" "purge")
  "Every op the guide lists for a feed item.")

(defconst techo-sync--continues
  '((create empty queued probing creating refused established)
    (upload idle waiting probing refused))
  "For each machine, the states this slice carries a Note on from.")

(define-error 'techo-sync-outside-slice "Not in slice 0k")

;;;; The session, in memory

(defun techo-sync--fresh-store ()
  "Return a new, empty store: the flag fresh."
  (techo-store-create :fields (list :fresh t)))

(defvar techo-sync--store (techo-sync--fresh-store)
  "Everything the shell remembers.  Memory only in this slice.")

(defvar techo-sync--key nil
  "The API key while signed in.  Never logged, never in the store.")

(defvar techo-sync--out nil
  "The request on the wire: (:token N :label TEXT :id ID), or nil.")

(defvar techo-sync--tokens 0
  "The last callback token handed out.")

(defvar techo-sync--feed nil
  "The feed: a plist of :wanted, :stop, :page, :items, :again, :generations.")

(defvar techo-sync--timer nil
  "The poll timer, while one runs.")

(defvar techo-sync-log nil
  "What the shell did, newest first: each (TIME LEVEL TEXT).")

(defvar techo-sync-requests nil
  "Every request answered, newest first: a plist with no header in it.")

(defun techo-sync-reset ()
  "Forget the whole session: the records, the key, the logs."
  (when techo-sync--timer (cancel-timer techo-sync--timer))
  (remove-hook 'after-save-hook #'techo-sync--after-save)
  (setq techo-sync--store (techo-sync--fresh-store)
        techo-sync--key nil techo-sync--out nil techo-sync--feed nil
        techo-sync--timer nil techo-sync-log nil techo-sync-requests nil))

(defun techo-sync--bounded (list)
  "Return LIST cut to `techo-sync-log-size' entries."
  (if (> (length list) techo-sync-log-size)
      (seq-take list techo-sync-log-size)
    list))

(defun techo-sync--log (level format-string &rest args)
  "Log FORMAT-STRING with ARGS at LEVEL; show it when LEVEL is for the user.
Return the text."
  (let ((text (apply #'format-message format-string args)))
    (setq techo-sync-log
          (techo-sync--bounded (cons (list (float-time) level text)
                                     techo-sync-log)))
    (when (memq level '(stop refused user))
      (message "Techo: %s" text))
    text))

(defun techo-sync-record (id)
  "Return a copy of node ID's sync record, or nil."
  (techo-store-record techo-sync--store id))

(defun techo-sync-field (name)
  "Return the server field NAME, such as `:cursor' or `:seq'."
  (techo-store-field techo-sync--store name))

(defun techo-sync--server-fields ()
  "Return a copy of the server's fields, safe to change."
  (copy-sequence (techo-store-fields techo-sync--store)))

;;;; Small pure parts

(defun techo-sync--random-bytes (n)
  "Return N random bytes, from /dev/urandom when it can be read."
  (or (ignore-errors
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally "/dev/urandom" nil nil n)
          (and (= (buffer-size) n) (buffer-string))))
      (apply #'unibyte-string (cl-loop repeat n collect (random 256)))))

(defun techo-sync-uuid (&optional milliseconds)
  "Return a new lower-case UUID: version 7 at MILLISECONDS, else version 4."
  (let ((bytes (append (techo-sync--random-bytes 16) nil)))
    (when milliseconds
      (dotimes (i 6)
        (setf (nth i bytes)
              (logand (ash milliseconds (* -8 (- 5 i))) 255))))
    (setf (nth 6 bytes) (logior (if milliseconds #x70 #x40)
                                (logand (nth 6 bytes) #x0f)))
    (setf (nth 8 bytes) (logior #x80 (logand (nth 8 bytes) #x3f)))
    (let ((hex (mapconcat (lambda (byte) (format "%02x" byte)) bytes "")))
      (format "%s-%s-%s-%s-%s" (substring hex 0 8) (substring hex 8 12)
              (substring hex 12 16) (substring hex 16 20) (substring hex 20)))))

(defun techo-sync--same-raw (a b)
  "Return non-nil when the raw tag lists A and B are one set, or both :keep."
  (if (or (eq a :keep) (eq b :keep))
      (eq a b)
    (equal (sort (delete-dups (append a nil)) #'string<)
           (sort (delete-dups (append b nil)) #'string<))))

(defun techo-sync--json (answer)
  "Return ANSWER's JSON body as an alist, or nil when it has none."
  (let ((json (and answer (not (plist-get answer :error))
                   (techo-http-json answer))))
    (and (consp json) json)))

(defun techo-sync--null (value)
  "Return VALUE, or nil for JSON's null."
  (if (eq value :null) nil value))

(defun techo-sync--node (json)
  "Return JSON, a node object of the guide's, as a plist; nil for null."
  (when (consp json)
    (cl-flet ((get (key) (techo-sync--null (alist-get key json))))
      (list :id (get 'id) :kind (get 'kind) :state (get 'state)
            :parent (get 'parent) :title (get 'title) :body (get 'body)
            :content-type (get 'content_type) :props (get 'props)
            :tags (or (get 'tags) []) :revision (get 'revision)
            :snapshot (get 'snapshot) :updated (get 'updated)))))

(defun techo-sync--node-value (node)
  "Return NODE as a Note value to write into its file.
Props the contract does not own for a Note stay the store's."
  (let ((at (alist-get 'at (plist-get node :props))))
    (list :id (plist-get node :id) :kind "note" :title (plist-get node :title)
          :body (plist-get node :body) :content-type (plist-get node :content-type)
          :tags (plist-get node :tags)
          :props (and at (list (cons 'at at))))))

(defun techo-sync--holds (save sent)
  "Return non-nil when the latest SAVE still has every field SENT sent.
Body, title, props, and tags as a set."
  (and save sent
       (equal (plist-get save :body) (plist-get sent :body))
       (equal (plist-get save :title) (plist-get sent :title))
       (equal (plist-get save :props) (plist-get sent :props))
       (techo-sync--same-raw (plist-get save :tags) (plist-get sent :tags))))

(defun techo-sync--effective-tags (tags base-tags ack)
  "Return the stored form of the raw TAGS, as far as the slice can prove it.
:keep is the BASE-TAGS; tags an acknowledgment ACK covers are its
stored ones; any other raw list is taken as it is (no preview)."
  (cond ((eq tags :keep) base-tags)
        ((and ack (techo-sync--same-raw tags (car ack))) (cdr ack))
        (t tags)))

(defun techo-sync--at-base-p (save base ack)
  "Return non-nil when the latest SAVE equals BASE on every sent field.
ACK is the tag acknowledgment.  The models' `at_base'."
  (and base (plist-get base :tags)
       (equal (plist-get save :body) (plist-get base :body))
       (equal (plist-get save :title) (plist-get base :title))
       (techo-sync--same-raw (techo-sync--effective-tags
                              (plist-get save :tags) (plist-get base :tags) ack)
                             (plist-get base :tags))))

(defun techo-sync-pending-p (record)
  "Return non-nil when RECORD's file has a local edit not yet agreed.
The latest save's projection against the projection recorded at the
last agreement: the same function on both sides, so a server value
that only normalises differently is no edit."
  (let ((save (plist-get record :save)) (agreed (plist-get record :agreed)))
    (not (and agreed
              (equal (plist-get save :body) (plist-get agreed :body))
              (equal (plist-get save :title) (plist-get agreed :title))
              (techo-sync--same-raw (plist-get save :tags)
                                    (plist-get agreed :tags))))))

;;;; Requests

(defun techo-sync--url (path &optional query)
  "Return the URL of PATH on `techo-sync-server', with QUERY, an alist."
  (concat (string-remove-suffix "/" techo-sync-server) path
          (if query (concat "?" (url-build-query-string query)) "")))

(defun techo-sync--props-object (value)
  "Return VALUE's props as a JSON object: `{}' for none."
  (or (plist-get value :props) (make-hash-table)))

(defun techo-sync-probe-request (id)
  "Return the lookup of a fresh request ID, the probe the flag asks for."
  (techo-http-make-request "GET" (techo-sync--url (concat "/v1/requests/" id))
                           nil nil))

(defun techo-sync-create-request (record)
  "Return the create of RECORD's frozen save, with its request ID."
  (let* ((value (plist-get record :frozen))
         (type (plist-get value :content-type)))
    (techo-http-make-request
     "PUT" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id)))
     `(("If-None-Match" . "*") ("Techo-Request-Id" . ,(plist-get record :rid)))
     (append `((kind . "note") (title . ,(plist-get value :title))
               (body . ,(plist-get value :body))
               (content_type . ,(if (eq type :keep) "text/org" type))
               (props . ,(techo-sync--props-object value)))
             (unless (eq (plist-get value :tags) :keep)
               `((tags . ,(plist-get value :tags))))))))

(defun techo-sync-put-request (record)
  "Return the replace RECORD's attempt froze: `If-Match' its base's revision.
`If-Match' is built from the JSON's revision, as the guide says, never
copied from an ETag header.  The values are the file's projection: a
trimmed title and a body ending in a newline (body-contract.md,
\"Normal values\")."
  (let* ((attempt (plist-get record :attempt))
         (value (plist-get attempt :value)))
    (techo-http-make-request
     "PUT" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id)))
     `(("If-Match" . ,(format "\"%d\"" (plist-get attempt :if-match)))
       ("Techo-Request-Id" . ,(plist-get attempt :rid)))
     (append `((title . ,(plist-get value :title))
               (body . ,(plist-get value :body))
               (content_type . ,(plist-get (plist-get record :base)
                                           :content-type)))
             (unless (eq (plist-get value :tags) :keep)
               `((tags . ,(plist-get value :tags))))))))

(defun techo-sync-page-request (cursor limit)
  "Return the feed's page after CURSOR, LIMIT items at most."
  (techo-http-make-request
   "GET" (techo-sync--url "/v1/changes" `((after ,cursor) (limit ,limit)))
   nil nil))

;;;; Answers to events

(defun techo-sync-answer-event (machine kind answer)
  "Return the event ANSWER is for MACHINE, to a request of KIND; nil if none.
KIND is `probe', `create' or `put'.  A lost answer (a timeout, a broken
connection, nothing sent) is `restart' for the create machine and
`recover' for the upload machine, the models' one event for a timeout
or a restart; a 5xx is `fault'.  A request the transport refused to
send has no event."
  (let ((status (plist-get answer :status))
        (code (alist-get 'code (techo-sync--json answer))))
    (cond ((eq (plist-get answer :error) 'refused) nil)
          ((plist-get answer :error)
           (if (eq machine 'create) 'restart 'recover))
          ((eq kind 'probe)
           (pcase status
             (200 'found)
             (404 (if (equal code "unknown_request") 'not-so-far 'not-found))
             (401 'unauthorized)
             ((or 500 503 504) 'fault)))
          (t (pcase status
               (201 (and (eq kind 'create) 'created))
               (200 (cond ((equal (techo-http-header answer "techo-replayed")
                                  "true")
                           'replayed)
                          ((eq kind 'put) 'applied)))
               (412 'precondition-failed)
               (400 'refused)
               (409 (if (equal code "request_id_reused") 'request-id-reused
                      'refused))
               (413 'too-large)
               (401 'unauthorized)
               (404 'not-found)
               ((or 500 503 504) 'fault))))))

(defun techo-sync--answer-node (event json)
  "Return the node in an answer JSON to EVENT, as a plist, or nil."
  (if (memq event '(replayed found))
      (techo-sync--node (alist-get 'node json))
    (techo-sync--node json)))

;;;; Facts

(defconst techo-sync-computed-facts
  '((create live own given-up maker purged base-known at-revision
            parent-intended tags-acknowledged own-write budget-spent fresh
            flag-set covered may-have-landed may-have-applied echo
            given-up-open holds-frozen other-open budget-left at-rest
            uncertain-review refused-differs frozen stage-creating
            stage-probing stage-checking stage-fetching
            mark-new mark-old mark-none mark-unheld syncing held bare)
    (upload live purged own given-up maker no-news at-revision
            refusal-cleared refusal-stands tags-acknowledged own-write
            given-up-covered landed-covered echo holds-attempt
            given-up-landed budget-spent budget-left fresh flag-set covered
            may-have-landed may-have-applied refused-differs ack-kept pending
            frozen at-rest unresolved-review stage-checking stage-fetching
            stage-looking mark-new mark-old mark-none syncing
            base-mark-stale base-unmarked reading held))
  "The facts the shell computes, by machine, named as the tables name them.
The facts of a head, a copy, a merge and rule 9's settle are not here:
this slice reads no head.  The restore mark's facts (`mark-new',
`mark-old', `mark-none', `mark-unheld', `syncing', `bare',
`base-mark-stale', `base-unmarked', `reading', `held') are computed and
never hold: the shell sends no mark and reads none until M1r3, so every
answer is one that shows none, judged as before, and no record holds a
mark, a read before its first write or a request held back, and no
sync is due.  The sync's own table, `techo-machine-sync', is M1r3's,
as `.plans/restore-mark.md' says.")

(defconst techo-sync-absent-facts
  '((create asked-held no-node)
    (upload as-it-was asked-held given-up-unknown life-changed marked
            merge-conflict merge-kept true-base-known))
  "The facts no Note holds in this slice, by machine.
A row the shell can take names each only as (not FACT), which holds.
The facts of a head and a merge need a read of the head; the restore
mark's (`asked-held', `no-node', `as-it-was', `given-up-unknown',
`marked', `true-base-known') need a sync, and none is ever due here.
The generator writes these negations where no model saw the fact at
the row's state, as `.plans/machines.md' says.")

(defun techo-sync--echo-p (answer rid)
  "Return non-nil when ANSWER carries RID back as `Techo-Request-Id'."
  (and rid (equal (techo-http-header answer "techo-request-id") rid)))

(defun techo-sync--live-p (record context)
  "Return non-nil when CONTEXT's answer is to RECORD's latest request.
The token is the one the latest send took (`:live'), as the models'
`live' is: a save between the send and the answer leaves it."
  (and (plist-get context :token)
       (eql (plist-get context :token) (plist-get record :live))))

(defun techo-sync--create-budget-spent-p (record sends)
  "Return non-nil when the create RECORD has spent its budget at SENDS requests.
A create being sent counts its own sends against the shell's cap,
`techo-sync-create-resends', as before M1r2, so the table's stall comes
where that cap stopped the Note; its reads count every request against
`techo-sync-attempt-budget', as the models do."
  (if (eq (plist-get record :state) 'creating)
      (> (or (plist-get record :create-sends) 0) techo-sync-create-resends)
    (>= sends techo-sync-attempt-budget)))

(defun techo-sync--create-facts (record server event context)
  "Return the facts for EVENT on the create RECORD.
As `.plans/machine_traces.py' names them.  SERVER is the server's
fields; CONTEXT the event's data."
  (let* ((frozen (plist-get record :frozen)) (save (plist-get record :save))
         (sends (or (plist-get record :sends) 0))
         (answer (plist-get context :answer))
         (sent (plist-get context :rid-sent)) (rid (plist-get record :rid))
         (json (techo-sync--json answer))
         (node (techo-sync--answer-node event json))
         (given-up (plist-get record :given-up))
         (outcome (plist-get record :outcome))
         (open (cl-remove-if (lambda (g) (plist-get g :landed)) given-up))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (pcase event
        ('save (when (and (plist-get record :refused)
                          (not (techo-sync--holds
                                (plist-get context :value)
                                (plist-get (plist-get record :refused) :value))))
                 (add 'refused-differs)))
        ((or 'dispatch 'restart)
         (when frozen
           (add 'frozen)
           (when (techo-sync--create-budget-spent-p record sends)
             (add 'budget-spent)))
         (when (plist-get server :fresh) (add 'fresh))
         (when (plist-get server :keeps) (add 'flag-set))
         (when (plist-get record :covered) (add 'covered))
         (when (plist-get record :may-have-landed) (add 'may-have-landed)))
        ('resume (add (intern (format "stage-%s" (plist-get record :stage)))))
        ((guard answer)
         (when (techo-sync--live-p record context) (add 'live))
         (when (techo-sync--echo-p answer sent) (add 'echo))
         (when open (add 'given-up-open))
         (when (plist-get record :covered) (add 'covered))
         (when (and frozen (techo-sync--holds save frozen)) (add 'holds-frozen))
         (when (< sends (1- techo-sync-attempt-budget)) (add 'budget-left))
         (when (plist-get record :may-have-landed) (add 'may-have-landed))
         (when (memq (plist-get answer :status) '(500 504))
           (add 'may-have-applied))
         (when (and outcome rid (equal (car outcome) rid)) (add 'own-write))
         (when (and (memq event '(created replayed)) frozen node
                    (techo-sync--holds-tags-otherwise save frozen node))
           (add 'tags-acknowledged))
         (pcase event
           ((or 'created 'replayed)
            (when (and frozen rid (equal sent rid)) (add 'own))
            (when (cl-find sent given-up :key (lambda (g) (plist-get g :rid))
                           :test #'equal)
              (add 'given-up))
            (when (and (eq (plist-get record :state) 'review) outcome
                       (equal (car outcome) sent))
              (add 'maker))
            (when (and outcome (cdr outcome) (plist-get record :base))
              (add 'base-known))
            (unless frozen (add 'at-rest))
            (when (memq (plist-get record :result) '(identity unresolved))
              (add 'uncertain-review))
            (if (eq event 'replayed)
                (cond ((null node) (add 'purged))
                      ((eql (plist-get node :revision) (alist-get 'revision json))
                       (add 'at-revision)))
              (when (equal (plist-get node :parent)
                           (plist-get (or frozen save) :parent))
                (add 'parent-intended))))
           ('found (unless node (add 'purged)))
           ('not-so-far
            (when (cl-find-if (lambda (g) (not (equal (plist-get g :rid)
                                                      (plist-get (car open) :rid))))
                              open)
              (add 'other-open)))))))
    (nreverse facts)))

(defun techo-sync--holds-tags-otherwise (save sent node)
  "Return (RAW . STORED) when NODE stored SENT's raw tags in another form.
Only while the latest SAVE still holds those raw tags, as the models'
`acknowledge' says; else nil."
  (let ((raw (plist-get sent :tags)))
    (and (vectorp raw) node
         (not (equal raw (plist-get node :tags)))
         (techo-sync--same-raw (plist-get save :tags) raw)
         (cons raw (plist-get node :tags)))))

(defun techo-sync--held-p (record base outcome ack)
  "Return non-nil when RECORD's refusal would stand on BASE with OUTCOME.
The models' `upload_held': the latest save is still the refused
request, which did not land, and is not BASE.  ACK is the tag
acknowledgment on BASE."
  (let ((refused (plist-get record :refused)))
    (and refused
         (techo-sync--holds (plist-get record :save) (plist-get refused :value))
         (not (and outcome (equal (car outcome) (plist-get refused :rid))))
         (not (techo-sync--at-base-p (plist-get record :save) base ack)))))

(defun techo-sync--upload-answer-facts (record server event context)
  "Return the facts for the answer EVENT on the upload RECORD.
SERVER is the server's fields; CONTEXT the event's data.  As
`upload_answer_facts' in `.plans/machine_traces.py'."
  (let* ((attempt (plist-get record :attempt)) (save (plist-get record :save))
         (base (plist-get record :base)) (sends (or (plist-get record :sends) 0))
         (budget (and attempt (>= sends techo-sync-attempt-budget)))
         (answer (plist-get context :answer)) (sent (plist-get context :rid-sent))
         (json (techo-sync--json answer)) (given-up (plist-get record :given-up))
         (outcome (plist-get record :outcome)) (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (and attempt (techo-sync--live-p record context)
                 (memq (plist-get record :state)
                       '(waiting checking fetching probing looking)))
        (add 'live))
      (when (techo-sync--echo-p answer sent) (add 'echo))
      (when (plist-get record :may-have-landed) (add 'may-have-landed))
      (when (memq (plist-get answer :status) '(500 504)) (add 'may-have-applied))
      (when (and outcome attempt (equal (car outcome) (plist-get attempt :rid)))
        (add 'own-write))
      (if (memq event '(applied replayed))
          (let* ((node (techo-sync--answer-node event json))
                 (r (if (eq event 'applied) (plist-get node :revision)
                      (alist-get 'revision json)))
                 (own (and attempt (equal sent (plist-get attempt :rid))))
                 (kept (cl-find sent (plist-get record :kept)
                                :key (lambda (k) (plist-get k :rid)) :test #'equal))
                 (sender (if own (plist-get attempt :value)
                           (plist-get kept :value)))
                 (given (cl-find sent given-up :key (lambda (g) (plist-get g :rid))
                                 :test #'equal))
                 (version (if (eq event 'applied) node
                            (and node (eql (plist-get node :revision) r)
                                 (plist-put (copy-sequence node) :body
                                            (plist-get sender :body))))))
            (when (and version sender
                       (techo-sync--holds-tags-otherwise save sender version))
              (add 'tags-acknowledged))
            (if (null node)
                (add 'purged)
              (when own (add 'own))
              (when given
                (add 'given-up)
                (when (plist-get given :covered) (add 'given-up-covered)))
              (when (and (memq (plist-get record :state) '(merging review handoff))
                         outcome (equal (car outcome) sent))
                (add 'maker))
              (when (or (and base r (<= r (plist-get base :revision)))
                        (and (eq event 'replayed) (equal outcome (cons sent r))))
                (add 'no-news))
              (when (eql (plist-get node :revision) r) (add 'at-revision))
              (when (eq (plist-get record :result) 'unresolved)
                (add 'unresolved-review))
              (cond
               ((null attempt)
                (add 'at-rest)
                (if (eq event 'applied)
                    (let ((ack (and kept (techo-sync--holds-tags-otherwise
                                          save sender node)))
                          (refused (plist-get record :refused)))
                      (when (and refused
                                 (or (equal (plist-get refused :rid) sent)
                                     (techo-sync--at-base-p save node ack)))
                        (add 'refusal-cleared)))
                  (when (and kept version
                             (techo-sync--held-p
                              record version (cons sent r)
                              (techo-sync--holds-tags-otherwise save sender version)))
                    (add 'refusal-stands))))
               ((and own (not (memq 'no-news facts))
                     (not (memq (plist-get record :state) '(merging review handoff))))
                (if version
                    (when (techo-sync--held-p
                           record version (cons sent (plist-get version :revision))
                           (techo-sync--holds-tags-otherwise save sender version))
                      (add 'refusal-stands))
                  (when budget (add 'budget-spent)))))))
        (when (and attempt (techo-sync--holds save (plist-get attempt :value)))
          (add 'holds-attempt))
        (let ((landed (cl-find-if (lambda (g) (plist-get g :landed)) given-up)))
          (when landed
            (add 'given-up-landed)
            (when (plist-get landed :covered) (add 'landed-covered))))
        (cond ((and (eq event 'fault) (eq (plist-get record :state) 'probing)
                    (< sends (1- techo-sync-attempt-budget)))
               (add 'budget-left)
               (when (plist-get server :fresh) (add 'fresh)))
              (budget (add 'budget-spent)))))
    (nreverse facts)))

(defun techo-sync--upload-facts (record server event context)
  "Return the facts for EVENT on the upload RECORD.
As `.plans/machine_traces.py' names them.  SERVER is the server's
fields; CONTEXT the event's data.  The facts of a head, a copy and
rule 9's settle are not computed: this slice reads no head."
  (let* ((attempt (plist-get record :attempt)) (save (plist-get record :save))
         (sends (or (plist-get record :sends) 0))
         (budget (and attempt (>= sends techo-sync-attempt-budget)))
         (new (plist-get context :value))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (plist-get server :keeps) (add 'flag-set))
      (when (plist-get record :covered) (add 'covered))
      (pcase event
        ((or 'save 'save-title 'save-tags)
         ;; The save after this event: the one field it writes.
         (let* ((key (pcase event ('save :body) ('save-title :title) (_ :tags)))
                (after (plist-put (copy-sequence save) key (plist-get new key))))
           (when (and (plist-get record :refused)
                      (not (techo-sync--holds
                            after (plist-get (plist-get record :refused) :value))))
             (add 'refused-differs)))
         (when (and (eq event 'save-tags) (plist-get record :tag-ack)
                    (techo-sync--same-raw (plist-get new :tags)
                                          (plist-get save :tags)))
           (add 'ack-kept)))
        ((or 'dispatch 'retry)
         (when (techo-sync-pending-p record) (add 'pending))
         (when (plist-get server :fresh) (add 'fresh)))
        ('recover
         (when attempt (add 'frozen))
         (when budget (add 'budget-spent)))
        ('resume (add (intern (format "stage-%s" (plist-get record :stage)))))
        ((guard (plist-get context :answer))
         (setq facts (append (reverse (techo-sync--upload-answer-facts
                                       record server event context))
                             facts)))))
    (nreverse facts)))

(defun techo-sync-facts (record server event &optional context)
  "Return the facts that hold for EVENT on RECORD, with SERVER's fields.
CONTEXT is the event's data: :value (a save's), :answer, :token and
:rid-sent (an answer's).  Every fact of the event's kind is computed,
whether a row reads it or not, as the models' export does."
  (if (eq (plist-get record :machine) 'upload)
      (techo-sync--upload-facts record server event context)
    (techo-sync--create-facts record server event context)))

;;;; Effects

(defconst techo-sync-handled-effects
  '(send-probe send-create send-put send-get send-getrev send-lookup
               set-identity set-save write-text write-title write-tags
               write-generation set-frozen clear-frozen set-request-id
               clear-request-id write-request-ids set-attempt clear-attempt
               set-covered clear-covered set-may-have-landed
               clear-may-have-landed set-flag clear-flag clear-flag-fresh
               write-request-count set-base write-base set-outcome clear-outcome
               set-tag-ack clear-tag-ack write-given-up write-given-up-requests
               write-maker-parent set-refused clear-refused set-refusal-code
               clear-refusal-code set-result clear-result set-stage set-head
               clear-head write-base-mark set-held clear-held set-reading
               clear-reading set-sent-unmarked)
  "Every effect `techo-sync-apply-effects' writes.
Some write a value only in the cases this slice knows, and signal
`techo-sync-outside-slice' in any other: `set-base', `write-base',
`set-outcome', `set-tag-ack', `write-given-up',
`write-given-up-requests' and `set-refused' (see their branches).  The
restore mark's (`write-base-mark', `set-held', `clear-held',
`set-reading', `clear-reading', `set-sent-unmarked') always signal it:
only rows a mark fact guards write them, and none holds until M1r3.")

(defun techo-sync--need (context key)
  "Return KEY of CONTEXT, or signal that the slice cannot give it."
  (or (plist-get context key) (signal 'techo-sync-outside-slice (list key))))

(defun techo-sync--own-live-p (context)
  "Return non-nil when CONTEXT's answer is our latest request's own."
  (let ((facts (plist-get context :facts)))
    (and (memq 'own facts) (memq 'live facts))))

(defun techo-sync--sent (record)
  "Return what RECORD's latest request sent: the frozen create or the attempt."
  (or (plist-get record :frozen) (plist-get (plist-get record :attempt) :value)))

(defun techo-sync--sent-hash (record)
  "Return the hash of the file bytes RECORD's latest request sent."
  (if (plist-get record :frozen) (plist-get record :frozen-hash)
    (plist-get (plist-get record :attempt) :hash)))

(defun techo-sync--answer-base (record context json)
  "Return the base an answer JSON gives RECORD, by CONTEXT's event.
Only for our latest request's own answer: a 201 or a 200 is the node;
a replay at the revision our write made is the node with the body we
sent.  Any other signals `techo-sync-outside-slice'."
  (let ((event (plist-get context :event)) (facts (plist-get context :facts)))
    (cond ((and (memq event '(created applied)) (techo-sync--own-live-p context))
           (techo-sync--node json))
          ((and (eq event 'replayed) (memq 'own facts) (memq 'at-revision facts))
           (plist-put (techo-sync--node (alist-get 'node json)) :body
                      (plist-get (techo-sync--sent record) :body)))
          (t (signal 'techo-sync-outside-slice '(base))))))

(defun techo-sync--outcome (context json)
  "Return the outcome in an answer JSON: (REQUEST-ID . REVISION or `never').
CONTEXT names the event, its facts and the request ID sent."
  (let ((sent (techo-sync--need context :rid-sent))
        (event (plist-get context :event)) (facts (plist-get context :facts)))
    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))
           (cons sent (alist-get 'revision json)))
          ((and (eq event 'precondition-failed) (memq 'live facts))
           (cons sent 'never))
          (t (signal 'techo-sync-outside-slice '(outcome))))))

(defun techo-sync--given-up (record context)
  "Return RECORD's given-up IDs after CONTEXT's answer.
A live refusal gives the request's ID up, always; our own live answer
that applied drops them all.  Any other signals."
  (let ((event (plist-get context :event)) (facts (plist-get context :facts)))
    (cond ((and (memq event '(created applied replayed))
                (techo-sync--own-live-p context))
           nil)
          ((and (memq event '(refused too-large)) (memq 'live facts))
           (append (plist-get record :given-up)
                   (list (list :rid (techo-sync--need context :rid-sent)
                               :if-match (plist-get (plist-get record :attempt)
                                                    :if-match)
                               :covered (plist-get record :covered)
                               :landed nil))))
          (t (signal 'techo-sync-outside-slice '(given-up))))))

(defun techo-sync--save-field (record context key)
  "Return RECORD with its latest save's KEY taken from CONTEXT's save."
  (plist-put record :save
             (plist-put (copy-sequence (plist-get record :save)) key
                        (plist-get (techo-sync--need context :value) key))))

(defun techo-sync-apply-effects (record server effects context)
  "Return (RECORD SERVER SENDS): RECORD and SERVER with EFFECTS written.
Each effect names one field, `set-F', `clear-F' or `write-F'; what a
`write-F' and a `set-F' write comes from CONTEXT, the event's data and
its :facts.  SENDS lists the send effects, in order.  RECORD and SERVER
are copied first, never changed.  An effect whose value this slice
cannot work out signals `techo-sync-outside-slice'."
  (let* ((json (techo-sync--json (plist-get context :answer)))
         (event (plist-get context :event))
         (facts (plist-get context :facts))
         (old (copy-sequence record))
         (record (copy-sequence record))
         (server (copy-sequence server))
         (sends nil))
    ;; Every value is worked out from OLD, the record before the step, as
    ;; the models do; the effects are in name order, not the model's.
    (cl-flet ((put (key value) (setq record (plist-put record key value))))
      (dolist (effect effects)
        (pcase effect
          ((or 'send-probe 'send-create 'send-put 'send-get 'send-getrev
               'send-lookup)
           (push effect sends))
          ('set-identity (put :id (plist-get (techo-sync--need context :value) :id)))
          ('set-save (put :save (techo-sync--need context :value)))
          ('write-text (setq record (techo-sync--save-field record context :body)))
          ('write-title (setq record (techo-sync--save-field record context :title)))
          ('write-tags (setq record (techo-sync--save-field record context :tags)))
          ('write-generation (put :generation (1+ (or (plist-get old :generation) 0))))
          ('set-frozen (put :frozen (plist-get old :save))
                       (put :frozen-hash (plist-get old :hash))
                       (put :create-sends 0))
          ('clear-frozen (put :frozen nil))
          ('set-request-id (put :rid (techo-sync--need context :rid-new)))
          ('clear-request-id (put :rid nil))
          ('write-request-ids
           (put :ids (append (plist-get old :ids)
                             (list (techo-sync--need context :rid-new)))))
          ('set-attempt
           (put :attempt (list :value (plist-get old :save)
                               :rid (techo-sync--need context :rid-new)
                               :if-match (plist-get (plist-get old :base)
                                                    :revision)
                               :hash (plist-get old :hash))))
          ('clear-attempt (put :attempt nil))
          ('set-covered (put :covered t))
          ('clear-covered (put :covered nil))
          ('set-may-have-landed (put :may-have-landed t))
          ('clear-may-have-landed (put :may-have-landed nil))
          ('set-flag (setq server (plist-put server :keeps t)))
          ('clear-flag (setq server (plist-put server :keeps nil)))
          ('clear-flag-fresh (setq server (plist-put server :fresh nil)))
          ('write-request-count nil)
          ((or 'set-base 'write-base)
           (put :base (techo-sync--answer-base old context json))
           ;; What the file held when it was sent is now agreed.
           (put :agreed (techo-sync--sent old))
           (put :agreed-hash (techo-sync--sent-hash old)))
          ((or 'write-base-mark 'set-held 'clear-held 'set-reading 'clear-reading
               'set-sent-unmarked)
           ;; The restore mark is M1r3's: no answer shows one to this shell.
           (signal 'techo-sync-outside-slice (list effect)))
          ('set-outcome (put :outcome (techo-sync--outcome context json)))
          ('clear-outcome (put :outcome nil))
          ('set-tag-ack
           (unless (memq 'own facts)
             (signal 'techo-sync-outside-slice '(tag-ack)))
           (put :tag-ack (cons (plist-get (techo-sync--sent old) :tags)
                               (plist-get (techo-sync--answer-node event json)
                                          :tags))))
          ('clear-tag-ack (put :tag-ack nil))
          ('write-given-up (put :given-up (techo-sync--given-up old context)))
          ('write-given-up-requests
           (unless (and (memq event '(refused too-large)) (memq 'live facts))
             (signal 'techo-sync-outside-slice '(given-up-requests)))
           (put :kept (append (plist-get old :kept)
                              (list (plist-get old :attempt)))))
          ;; A parent is outside this slice: every Note is at the top level.
          ('write-maker-parent (put :maker-parent nil))
          ('set-refused
           (unless (and (memq event '(refused too-large)) (memq 'live facts))
             (signal 'techo-sync-outside-slice '(refused)))
           (put :refused (list :value (techo-sync--sent old)
                               :rid (plist-get context :rid-sent))))
          ('clear-refused (put :refused nil))
          ('set-refusal-code
           (put :refusal-code
                (or (alist-get 'code json)
                    (plist-get (plist-get context :answer) :status))))
          ('clear-refusal-code (put :refusal-code nil))
          ('set-result (put :result event))
          ('clear-result (put :result nil))
          ('set-stage (put :stage (plist-get context :state)))
          ('set-head (put :head (techo-sync--answer-node event json)))
          ('clear-head (put :head nil))
          (_ (signal 'techo-sync-outside-slice (list effect)))))
      ;; The request count: a freeze or a resume starts it again, each
      ;; request sent adds one, and a step that sends none retires it.
      (when (memq 'write-request-count effects)
        (put :sends (if sends
                        (1+ (if (or (memq 'set-frozen effects)
                                    (memq 'set-attempt effects)
                                    (eq event 'resume))
                                0
                              (or (plist-get old :sends) 0)))
                      0))))
    (list record server (nreverse sends))))

;;;; Steps

(defun techo-sync--machine (record)
  "Return the table of RECORD's machine."
  (if (eq (plist-get record :machine) 'upload)
      techo-machine-upload
    techo-machine-create))

(defun techo-sync--take (record server event context)
  "Take EVENT, with CONTEXT, on RECORD and SERVER, changing nothing.
Return (:record R :server S :sends SENDS :next STATE), or (:stop WHY)
when no row takes it or its values are beyond this slice."
  (let* ((machine (techo-sync--machine record))
         (state (plist-get record :state))
         (facts (techo-sync-facts record server event context))
         (step (condition-case nil
                   (techo-machine-step machine state (cons event facts))
                 (techo-machine-no-transition nil))))
    (if (not step)
        (list :stop (format "the %s table has no row for state `%s' and \
event `%s' %S; nothing was changed"
                            (plist-get machine :name) state event facts))
      (condition-case problem
          (let ((result (techo-sync-apply-effects
                         record server (cdr step)
                         (append (list :event event :state state :facts facts)
                                 context))))
            (techo-sync--log 'step "%s: %s, %s %S -> %s %S"
                             (techo-sync--name record) state event facts
                             (car step) (cdr step))
            (list :record (plist-put (nth 0 result) :state (car step))
                  :server (nth 1 result) :sends (nth 2 result) :next (car step)))
        (techo-sync-outside-slice
         (list :stop (format "the step `%s' -> `%s' on `%s' writes %S, which \
this slice cannot compute; nothing was changed"
                             state (car step) event (cdr problem))))))))

(defun techo-sync--commit (id taken)
  "Keep TAKEN, a step of node ID's record that `techo-sync--take' gave."
  (techo-store-put-record techo-sync--store id (plist-get taken :record))
  (setf (techo-store-fields techo-sync--store)
        (copy-sequence (plist-get taken :server))))

(defun techo-sync--name (record)
  "Return a short name for RECORD in a message: its file's name."
  (if (plist-get record :file) (file-name-nondirectory (plist-get record :file))
    (plist-get record :id)))

(defun techo-sync--stop (id why &rest extra)
  "Stop node ID's sync and say WHY; put the plist EXTRA into its record too.
Nothing else of the record changes."
  (let ((record (techo-sync-record id)))
    (when record
      (setq record (plist-put record :stopped why))
      (cl-loop for (key value) on extra by #'cddr
               do (setq record (plist-put record key value)))
      (techo-store-put-record techo-sync--store id record))
    (techo-sync--log 'stop "%s: %s" (if record (techo-sync--name record) id)
                     why)))

(defun techo-sync--step (id event &optional context)
  "Feed EVENT, with CONTEXT, to node ID's machine and take the step it picks.
With no row, or values this slice cannot compute, stop the Note and
change nothing."
  (let* ((record (techo-sync-record id))
         (taken (techo-sync--take record (techo-sync--server-fields)
                                  event context)))
    (if (plist-get taken :stop)
        (techo-sync--stop id (plist-get taken :stop))
      (techo-sync--commit id taken)
      (techo-sync--after-step id (plist-get taken :next)
                              (plist-get taken :sends) context))))

(defun techo-sync--why (record state context)
  "Return why RECORD, now in STATE after CONTEXT's answer, stops in this slice."
  (let* ((answer (plist-get context :answer))
         (status (or (plist-get answer :status) (plist-get answer :error)))
         (code (or (alist-get 'code (techo-sync--json answer)) "")))
    (pcase state
      ('checking
       (format "%s %s: the server holds a version this Note has not seen.  \
Merging is not in this slice: nothing was written, and the server's version \
was not read" status code))
      ('stalled (cond ((eq (plist-get record :result) 'unauthorized)
                       "the server refused the key (401): log in again")
                      ((and (eq (plist-get record :machine) 'create)
                            (eq (plist-get record :stage) 'creating))
                       (format "the create got no answer after %d sends; \
resume to try again" (or (plist-get record :create-sends) 0)))
                      (t (format "no answer after %d requests"
                                 techo-sync-attempt-budget))))
      ('dead (format "%s %s: the node is gone on the server; re-keying is \
not in this slice" status code))
      ('stopped (format "%s %s: a request ID was used for another request, \
a client bug" status code))
      (_ (format "%s %s: state `%s' is not in this slice" status code state)))))

(defun techo-sync--backoff-delay (sends)
  "Return the seconds before a create's resend, after SENDS sends of it."
  (min 60 (* techo-sync-backoff (expt 2 (max 0 (1- sends))))))

(defun techo-sync--after-step (id state sends context)
  "Carry node ID on after a step to STATE that asked for SENDS, CONTEXT's."
  (let ((record (techo-sync-record id)))
    (cond ((plist-get record :stopped) nil)
          ((cdr sends)
           (techo-sync--stop id (format "one step asked for two requests: %S"
                                        sends)))
          ((memq (car sends) '(send-probe send-create send-put))
           (techo-sync--send-note id (pcase (car sends)
                                       ('send-probe 'probe)
                                       ('send-create 'create)
                                       (_ 'put))))
          ((or (car sends)
               (not (memq state (alist-get (plist-get record :machine)
                                           techo-sync--continues))))
           (techo-sync--stop id (techo-sync--why record state context)))
          ((eq state 'refused)
           (let* ((answer (plist-get context :answer))
                  (json (techo-sync--json answer)))
             (techo-sync--log
              'refused "%s: the server refused the save: %s %s %s.  Change \
the Note and save again"
              (techo-sync--name record) (plist-get answer :status)
              (or (alist-get 'code json) "") (or (alist-get 'detail json) ""))))
          ((eq state 'established) (techo-sync--hand-off id))
          ((and (eq state 'creating) (plist-get record :may-have-landed))
           ;; A create with no answer is sent again, later: the shell's
           ;; backoff.  Its budget is counted in these sends
           ;; (`techo-sync--create-budget-spent-p').
           (let ((delay (techo-sync--backoff-delay
                         (or (plist-get record :create-sends) 1))))
             (techo-store-put-record techo-sync--store id
                                     (plist-put record :retry-at
                                                (+ (float-time) delay)))
             (run-at-time delay nil #'techo-sync--pump))))))

(defun techo-sync--hand-off (id)
  "Start node ID's upload record from its established create record.
The base, with its state and parent, the latest save, the agreement
and the tag correspondence go to the upload machine, as note-create.md
says."
  (let ((created (techo-sync-record id)))
    (techo-store-put-record
     techo-sync--store id
     (list :id id :file (plist-get created :file) :hash (plist-get created :hash)
           :machine 'upload :state (plist-get techo-machine-upload :initial)
           :save (plist-get created :save) :base (plist-get created :base)
           :agreed (plist-get created :agreed)
           :agreed-hash (plist-get created :agreed-hash)
           :tag-ack (plist-get created :tag-ack) :ids (plist-get created :ids)
           :outcome (plist-get created :outcome) :live (plist-get created :live)
           :sends 0 :generation 0))
    (techo-sync--log 'step "%s: created at revision %s; the upload machine \
takes it" (techo-sync--name created)
                     (plist-get (plist-get created :base) :revision))))

;;;; The wire

(defun techo-sync--authorized (request key)
  "Return REQUEST with KEY as its Bearer key, when KEY is non-nil."
  (if key
      (plist-put (copy-sequence request) :headers
                 (cons (cons "Authorization" (concat "Bearer " key))
                       (plist-get request :headers)))
    request))

(defun techo-sync--send (request label handler &optional key token id)
  "Send REQUEST, logged as LABEL; call HANDLER with the answer and its token.
KEY overrides the session's key; TOKEN, the callback token, is a new
one unless given; ID names the Note the request is for.  One request is
on the wire at a time.  Return the token."
  (when techo-sync--out
    (error "Techo: a request is already on the wire: %s"
           (plist-get techo-sync--out :label)))
  (let ((token (or token (cl-incf techo-sync--tokens))) (sent (float-time)))
    (setq techo-sync--out (list :token token :label label :id id))
    (techo-http-send (techo-sync--authorized request (or key techo-sync--key))
                     (lambda (answer)
                       (techo-sync--answered token request label handler sent
                                             answer)))
    token))

(defun techo-sync--answered (token request label handler sent answer)
  "Take ANSWER to the request TOKEN, REQUEST, sent at SENT as LABEL, by HANDLER.
An error in HANDLER stops the Note the request was for, or the feed,
and clears the request: the person can resume."
  (when (eql token (plist-get techo-sync--out :token))
    (let ((id (plist-get techo-sync--out :id)) (start (float-time)))
      (setq techo-sync--out nil)
      (unwind-protect
          (condition-case problem
              (funcall handler answer token)
            (error
             (let ((why (format "an error in the shell: %s"
                                (techo-http--redact (error-message-string problem)
                                                    request))))
               (if id
                   (techo-sync--stop id why :in-flight nil)
                 (techo-sync--feed-stop why)))))
        (setq techo-sync-requests
              (techo-sync--bounded
               (cons (list :label label :method (plist-get request :method)
                           :path (url-filename (url-generic-parse-url
                                                (plist-get request :url)))
                           :status (or (plist-get answer :status)
                                       (plist-get answer :error))
                           :echo (and (techo-sync--echo-p
                                       answer (cdr (assoc "Techo-Request-Id"
                                                          (plist-get request :headers))))
                                      t)
                           :sent (length (plist-get request :body))
                           :received (string-bytes (or (plist-get answer :body) ""))
                           :ms (* 1000 (- start sent))
                           :handled-ms (* 1000 (- (float-time) start)))
                     techo-sync-requests)))))
    (techo-sync--pump)))

(defun techo-sync--pump ()
  "Put the next request on the wire, when it is free and the session signed in.
A Note due a send goes first, then a page of the feed."
  (when (and techo-sync--key (not techo-sync--out))
    (let ((id (cl-find-if (lambda (id) (techo-sync--due-p (techo-sync-record id)))
                          (techo-store-ids techo-sync--store))))
      (cond (id (condition-case problem
                    (techo-sync--step id 'dispatch (list :rid-new (techo-sync-uuid)))
                  (error (techo-sync--stop
                          id (format "an error in the shell: %s"
                                     (error-message-string problem))
                          :in-flight nil))))
            ((and (plist-get techo-sync--feed :wanted)
                  (not (plist-get techo-sync--feed :stop))
                  (not (plist-get techo-sync--feed :page)))
             (techo-sync--send-page))))))

(defun techo-sync--due-p (record)
  "Return non-nil when RECORD is due a dispatch now."
  (and record
       (not (plist-get record :stopped)) (not (plist-get record :conflict))
       (not (plist-get record :in-flight))
       (not (and (plist-get record :retry-at)
                 (> (plist-get record :retry-at) (float-time))))
       (pcase (cons (plist-get record :machine) (plist-get record :state))
         ((or '(create . queued) '(create . probing) '(create . creating)) t)
         ;; A frozen write with nothing out, after a stop and a resume:
         ;; the same request again.
         ('(upload . waiting) t)
         ('(upload . idle) (techo-sync-pending-p record)))))

(defun techo-sync-busy-p ()
  "Return non-nil while a request is out or work waits for the wire now."
  (or techo-sync--out
      (and techo-sync--key
           (or (cl-some (lambda (id) (techo-sync--due-p (techo-sync-record id)))
                        (techo-store-ids techo-sync--store))
               (and (plist-get techo-sync--feed :wanted)
                    (not (plist-get techo-sync--feed :stop)))))))

(defun techo-sync--send-note (id kind)
  "Send node ID's request of KIND: `probe', `create' or `put'.
A create sent more than `techo-sync-create-resends' times again stops
the Note instead."
  (let* ((record (techo-sync-record id))
         (resends (or (plist-get record :create-sends) 0)))
    (if (and (eq kind 'create) (> resends techo-sync-create-resends))
        (techo-sync--stop id (format "the create got no answer after %d sends; \
resume to try again" resends))
      (let* ((probe (and (eq kind 'probe) (techo-sync-uuid)))
             (request (pcase kind
                        ('probe (techo-sync-probe-request probe))
                        ('create (techo-sync-create-request record))
                        (_ (techo-sync-put-request record))))
             (rid (pcase kind
                    ('create (plist-get record :rid))
                    ('put (plist-get (plist-get record :attempt) :rid))))
             (token (cl-incf techo-sync--tokens)))
        (setq record (plist-put record :live token))
        (setq record (plist-put record :in-flight token))
        (setq record (plist-put record :retry-at nil))
        (when (eq kind 'create)
          (setq record (plist-put record :create-sends (1+ resends))))
        (techo-store-put-record techo-sync--store id record)
        (techo-sync--send request (format "%s %s" kind (techo-sync--name record))
                          (lambda (answer token)
                            (techo-sync--note-answer id kind rid answer token))
                          nil token id)))))

(defun techo-sync--note-answer (id kind rid answer token)
  "Feed ANSWER, to node ID's request of KIND with request ID RID, as an event.
TOKEN is the request's callback token.  A stopped Note's answer still
goes through its table, so what the server did is settled; when no row
takes it, it is kept in the record's :late for the next start."
  (let* ((record (plist-put (techo-sync-record id) :in-flight nil))
         (event (techo-sync-answer-event (plist-get record :machine) kind answer))
         (context (list :answer answer :token token :rid-sent rid :kind kind)))
    (techo-store-put-record techo-sync--store id record)
    (cond
     ((and (memq event '(created applied))
           (not (natnump (alist-get 'revision (techo-sync--json answer)))))
      (techo-sync--stop id (format "the server's %s answer has no revision; \
it was not taken" (plist-get answer :status))))
     ((null event)
      (techo-sync--stop
       id (format "an answer this slice has no event for: %s %s"
                  (or (plist-get answer :status) (plist-get answer :error))
                  (or (alist-get 'code (techo-sync--json answer))
                      (plist-get answer :detail) ""))))
     ((plist-get record :stopped)
      (let ((taken (techo-sync--take record (techo-sync--server-fields)
                                     event context)))
        (if (plist-get taken :stop)
            (techo-sync--stop
             id (plist-get record :stopped)
             :late (append (plist-get record :late)
                           (list (list event (plist-get answer :status) rid))))
          (techo-sync--commit id taken)
          (techo-sync--log 'step "%s: an answer to a stopped Note settled: %s"
                           (techo-sync--name record) event))))
     (t (techo-sync--step id event context)))))

;;;; Saves, enrolment, resume

(defun techo-sync--enrolled-p (truename)
  "Return non-nil when the file of TRUENAME is enrolled."
  (member truename (techo-sync-field :enrolled)))

;;;###autoload
(defun techo-sync-enrol ()
  "Make the current buffer's file a Note to sync; its next save sends it.
A file with no Techo drawer gets one, with a new version 7 ID, after
its comment lines.  A file this slice cannot sync is refused, and the
buffer is left as it was."
  (interactive)
  (let* ((file (or (buffer-file-name)
                   (user-error "Techo: this buffer visits no file")))
         (text (buffer-substring-no-properties (point-min) (point-max)))
         (new (if (eq (plist-get (techo-note-project text) :refused) 'not-managed)
                  (techo-note-enrol-text
                   text (techo-sync-uuid (truncate (* 1000 (float-time)))))
                text))
         (projected (if (stringp new) (techo-note-project new) new)))
    (when (plist-get projected :refused)
      (user-error "Techo: this file is not a Note this slice can sync: %s %s"
                  (plist-get projected :refused)
                  (or (plist-get projected :detail) "")))
    (unless (equal new text)
      (let ((at (or (cl-mismatch text new) (length text))))
        (save-excursion
          (goto-char (1+ at))
          (insert (substring new at (+ at (- (length new) (length text))))))))
    (unless (techo-sync--enrolled-p (file-truename file))
      (techo-store-set-field techo-sync--store :enrolled
                             (cons (file-truename file)
                                   (techo-sync-field :enrolled))))
    (add-hook 'after-save-hook #'techo-sync--after-save)
    (techo-sync--log 'user "%s is enrolled: save it to send it"
                     (file-name-nondirectory file))))

(defun techo-sync--after-save ()
  "Take the save of the current buffer when its file is enrolled.
A cheap check first: a remote buffer is never looked at, and the
buffer's own truename is compared with no file system call."
  (when (and buffer-file-name buffer-file-truename
             (techo-sync-field :enrolled)
             (not (file-remote-p buffer-file-name))
             (techo-sync--enrolled-p (expand-file-name buffer-file-truename)))
    (techo-sync-saved buffer-file-name)))

(defun techo-sync--record-of-file (file)
  "Return the record of the Note in FILE, by truename, or nil."
  (let ((truename (file-truename file)))
    (cl-loop for id in (techo-store-ids techo-sync--store)
             for record = (techo-sync-record id)
             when (equal (plist-get record :file) truename) return record)))

(defun techo-sync--holds-id-p (file id)
  "Return non-nil when FILE exists and its Note has the ID ID."
  (and (file-exists-p file)
       (let ((read (techo-note-read file)))
         (equal (plist-get (plist-get (techo-note-project
                                       (or (plist-get read :text) ""))
                                      :value)
                           :id)
                id))))

(defun techo-sync--conflict-settled (record)
  "Clear RECORD's ID conflict when the other file no longer has its ID.
Return the record as it is now."
  (let ((other (plist-get record :conflict)))
    (if (and other (not (techo-sync--holds-id-p other (plist-get record :id))))
        (let ((cleared (plist-put (copy-sequence record) :conflict nil)))
          (techo-store-put-record techo-sync--store (plist-get record :id)
                                  cleared)
          (techo-sync--log 'user "%s: %s no longer holds its ID; syncing again"
                           (techo-sync--name record)
                           (file-name-nondirectory other))
          cleared)
      record)))

(defun techo-sync-saved (file)
  "Take a save of FILE, an enrolled Note: capture it, or feed what changed."
  (let* ((truename (file-truename file))
         (read (techo-note-read file))
         (projected (and (not (plist-get read :refused))
                         (techo-note-project (plist-get read :text))))
         (value (plist-get projected :value))
         (known (techo-sync--record-of-file file))
         (same-id (and value (techo-sync-record (plist-get value :id)))))
    (cond ((null value)
           (techo-sync--log 'stop "%s was not sent: %s %s"
                            (file-name-nondirectory file)
                            (or (plist-get read :refused)
                                (plist-get projected :refused))
                            (or (plist-get read :detail)
                                (plist-get projected :detail) "")))
          ((and known (not (equal (plist-get known :id) (plist-get value :id))))
           (techo-sync--stop (plist-get known :id)
                             "the file's ID changed; it was not sent"))
          ((and same-id (not (equal (plist-get same-id :file) truename))
                (techo-sync--holds-id-p (plist-get same-id :file)
                                        (plist-get value :id)))
           ;; Decision J9: an ID in two files blocks both until the person
           ;; keeps one.  The original's record is kept as it is.
           (techo-store-put-record techo-sync--store (plist-get value :id)
                                   (plist-put same-id :conflict truename))
           (techo-sync--log 'stop "%s and %s hold the same ID; neither is \
synced until one is removed or given a new ID"
                            (techo-sync--name same-id)
                            (file-name-nondirectory file)))
          ((and same-id (not (equal (plist-get same-id :file) truename)))
           ;; The Note's file moved: its old name no longer holds the ID.
           (let ((moved (plist-put same-id :file truename)))
             (techo-store-put-record techo-sync--store (plist-get value :id) moved)
             (techo-sync--log 'user "%s moved to %s"
                              (techo-sync--name same-id)
                              (file-name-nondirectory file))
             (techo-sync--save-events moved value (plist-get read :hash))))
          ((null known)
           (let ((id (plist-get value :id)))
             (techo-store-put-record
              techo-sync--store id
              (list :id id :file truename :machine 'create
                    :state (plist-get techo-machine-create :initial)
                    :hash (plist-get read :hash) :sends 0))
             (techo-sync--step id 'capture (list :value value))))
          (t (setq known (techo-sync--conflict-settled known))
             (if (plist-get known :conflict)
                 (techo-sync--log 'user "%s is blocked: %s holds the same ID"
                                  (techo-sync--name known)
                                  (file-name-nondirectory
                                   (plist-get known :conflict)))
               (techo-sync--save-events known value (plist-get read :hash)))))
    (techo-sync--pump)))

(defun techo-sync--save-events (record value hash)
  "Feed RECORD's machine what the save VALUE, its bytes hashing to HASH, changed.
All of one save's events are taken together, or none of them."
  (let* ((id (plist-get record :id)) (old (plist-get record :save))
         (record (plist-put (copy-sequence record) :hash hash))
         (events
          (if (eq (plist-get record :machine) 'create)
              (unless (techo-sync--holds value old) '(save))
            (cl-loop for (key . event) in '((:body . save) (:title . save-title)
                                            (:tags . save-tags))
                     unless (equal (plist-get value key) (plist-get old key))
                     collect event))))
    (cond
     ((plist-get record :stopped)
      (techo-store-put-record techo-sync--store id record)
      (techo-sync--log 'user "%s is stopped; the save was not sent"
                       (techo-sync--name record)))
     ;; The upload machine sends prose, title and tags; not props.
     ((and (eq (plist-get record :machine) 'upload)
           (not (and (equal (plist-get old :props) (plist-get value :props))
                     (member (plist-get value :content-type)
                             (list :keep (plist-get (plist-get record :base)
                                                    :content-type))))))
      (techo-sync--stop id "a change of TECHO_AT or the content type is not \
in this slice" :hash hash))
     (t
      (let ((server (techo-sync--server-fields)) (stop nil) (taken nil))
        (dolist (event events)
          (unless stop
            (setq taken (techo-sync--take record server event
                                          (list :value value)))
            (if (plist-get taken :stop)
                (setq stop (plist-get taken :stop))
              (setq record (plist-get taken :record)
                    server (plist-get taken :server)))))
        (cond (stop (techo-sync--stop id stop))
              (t (techo-store-put-record techo-sync--store id record)
                 (setf (techo-store-fields techo-sync--store)
                       (copy-sequence server)))))))))

;;;###autoload
(defun techo-sync-push ()
  "Send whatever is due now."
  (interactive)
  (techo-sync--pump))

;;;###autoload
(defun techo-sync-forget (file)
  "Stop syncing FILE: forget its record and its enrolment, in memory."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file"))))
  (let ((record (techo-sync--record-of-file file)))
    (when record (techo-store-drop-record techo-sync--store (plist-get record :id)))
    (techo-store-set-field techo-sync--store :enrolled
                           (remove (file-truename file)
                                   (techo-sync-field :enrolled)))
    (unless (techo-sync-field :enrolled)
      (remove-hook 'after-save-hook #'techo-sync--after-save))
    (techo-sync--log 'user "%s is no longer synced" (file-name-nondirectory file))))

;;;###autoload
(defun techo-sync-resume (file)
  "Carry on FILE's stopped Note: clear its stop and send what is due.
A stalled Note takes the table's `resume'."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file"))))
  (let ((record (techo-sync--record-of-file file)))
    (unless record (user-error "Techo: %s is not synced" file))
    (setq record (techo-sync--conflict-settled record))
    (techo-store-put-record techo-sync--store (plist-get record :id)
                            (thread-first record
                                          (plist-put :stopped nil)
                                          (plist-put :in-flight nil)
                                          (plist-put :retry-at nil)
                                          (plist-put :create-sends 0)))
    (when (eq (plist-get record :state) 'stalled)
      (techo-sync--step (plist-get record :id) 'resume))
    (techo-sync--pump)))

;;;; Login and the key

(defmacro techo-sync--quietly (&rest body)
  "Run BODY, an `auth-source' call carrying a secret, leaving no copy.
From `techo-shell--quietly': no debug message (it prints the search,
secret included), no password cache, no debugger, no lock file."
  (declare (indent 0) (debug t))
  `(let ((auth-source-debug nil)
         (auth-source-do-cache nil)
         (debug-on-signal nil)
         (create-lockfiles nil))
     ,@body))

(defun techo-sync--secret (entry)
  "Return ENTRY's secret, a string or nil."
  (let ((secret (plist-get entry :secret)))
    (if (functionp secret) (funcall secret) secret)))

(defun techo-sync--key-read (host port &optional user)
  "Return (USER . SECRET) stored for HOST and PORT, and USER when given; or nil.
Only this server's entries are forgotten from the cache first.  From
`techo-shell-key-read'."
  (techo-sync--quietly
    (auth-source-forget (list :host host :port port))
    (let ((entry (car (apply #'auth-source-search :max 1 :host host :port port
                             :require '(:user :secret)
                             (and user (list :user user))))))
      (and entry (cons (plist-get entry :user) (techo-sync--secret entry))))))

(defun techo-sync--key-save (host port user secret)
  "Store SECRET for HOST, PORT and USER; believe it only when read back.
Return non-nil when it was.  From `techo-shell-key-save'."
  (techo-sync--quietly
    (condition-case nil
        (let* ((entry (car (auth-source-search :max 1 :create t :host host
                                               :port port :user user
                                               :secret secret)))
               (save (plist-get entry :save-function)))
          (when save (funcall save))
          (equal (cdr (techo-sync--key-read host port user)) secret))
      (error nil))))

(defun techo-sync--plaintext-target (sources)
  "Return the unencrypted file a new key would go to, given SOURCES, or nil.
From `techo-shell-plaintext-target'."
  (cl-loop for source in sources
           for file = (cond ((stringp source) source)
                            ((and (consp source)
                                  (stringp (plist-get source :source)))
                             (plist-get source :source)))
           do (cond ((and (stringp source) (string-prefix-p "secrets:" source))
                     (cl-return nil))
                    ((eq source 'default) (cl-return nil))
                    ((null file) nil)
                    ((string-match-p "\\.\\(?:plist\\|gpg\\)\\'" file)
                     (cl-return nil))
                    (t (cl-return file)))))

(defun techo-sync-login-outcome (status code)
  "Return the login's outcome for an answer STATUS with problem CODE.
STATUS nil is no answer.  From `techo-shell-login-outcome'."
  (pcase status
    (201 'ok)
    (401 (if (equal code "invalid_credentials") 'credentials 'lost))
    (409 (if (equal code "too_many_keys") 'key-cap 'invalid))
    (429 'rate-limited)
    (503 'unavailable)
    ((or 400 413 415) 'invalid)
    (_ 'lost)))

(defun techo-sync-account-id-p (string)
  "Return non-nil when STRING has an account ID's form, a UUID, and no more.
From `techo-shell-account-id-p'."
  (and (stringp string)
       (let ((case-fold-search nil))
         (string-match-p
          (concat "\\`[0-9a-fA-F]\\{8\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{4\\}"
                  "-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{12\\}\\'")
          string))
       t))

(defconst techo-sync--login-messages
  '((credentials . "Wrong email or password.")
    (key-cap . "The account has 100 keys: revoke one, then log in.")
    (rate-limited . "Too many login tries: wait, then log in again.")
    (unavailable . "The server is busy: log in again in a few seconds.")
    (invalid . "The server refused the login request.")
    (lost . "No answer to the login: a key may have been made.")
    (account . "The server did not say whose key it is; nothing was stored.")
    (not-stored . "The key could not be stored in auth-source.")
    (refused . "The stored key was refused; log in with your password."))
  "What the user is told for each way a login can end, from identity.md.")

(defun techo-sync--server-address ()
  "Return (HOST . PORT) of `techo-sync-server', PORT a string."
  (let ((url (url-generic-parse-url techo-sync-server)))
    (cons (url-host url) (number-to-string (url-port url)))))

(defun techo-sync--call (request label &optional key)
  "Send REQUEST, logged as LABEL, with KEY, and wait for its answer.
For the login command only: the person who ran it waits for it.
Emacs keeps running timers and processes meanwhile."
  (let ((answer nil) (deadline (+ (float-time) techo-http-timeout 10)))
    (techo-sync--send request label (lambda (got _token) (setq answer got)) key)
    (while (and (not answer) (< (float-time) deadline))
      (accept-process-output nil 0.05))
    (or answer (progn (setq techo-sync--out nil) '(:error timeout)))))

(defun techo-sync--account (key)
  "Return the account ID that KEY belongs to; `refused' on a 401; or nil."
  (let ((answer (techo-sync--call
                 (techo-http-make-request "GET" (techo-sync--url "/v1/account")
                                          nil nil)
                 "account" key)))
    (cond ((eql (plist-get answer :status) 401) 'refused)
          ((eql (plist-get answer :status) 200)
           (let ((id (alist-get 'id (techo-sync--json answer))))
             (and (techo-sync-account-id-p id) id))))))

(defun techo-sync--signed-in (key key-id account)
  "Hold KEY, of KEY-ID, for ACCOUNT; take the feed's end if none is kept.
Return `signed-in', or `lost' when the feed's end cannot be read."
  (techo-store-set-field techo-sync--store :account account)
  (techo-store-set-field techo-sync--store :key-id key-id)
  (let ((outcome 'signed-in))
    (unless (techo-sync-field :cursor)
      (let* ((answer (techo-sync--call
                      (techo-http-make-request
                       "GET" (techo-sync--url "/v1/changes/latest") nil nil)
                      "latest" key))
             (json (techo-sync--json answer)))
        (if (and (eql (plist-get answer :status) 200)
                 (stringp (alist-get 'cursor json)))
            (progn (techo-store-set-field techo-sync--store :cursor
                                          (alist-get 'cursor json))
                   (techo-store-set-field techo-sync--store :seq
                                          (alist-get 'seq json)))
          (setq outcome 'lost))))
    (when (eq outcome 'signed-in)
      (setq techo-sync--key key)
      (when (and techo-sync-poll-interval (not techo-sync--timer))
        (setq techo-sync--timer (run-at-time techo-sync-poll-interval
                                             techo-sync-poll-interval
                                             #'techo-sync-poll)))
      (techo-sync--log 'user "Signed in to %s." techo-sync-server)
      (techo-sync--pump))
    outcome))

;;;###autoload
(defun techo-sync-login (&optional email password)
  "Sign in to `techo-sync-server': with the stored key, else with a new one.
A key stored in auth-source for the server is checked with `GET
/v1/account' and used; only when there is none, or the server refuses
it, does a login with EMAIL and PASSWORD make a new key, kept in
auth-source.  Every auth-source call is made here, in the command, never
in a network callback.  Return the outcome: `signed-in', or a refusal's
name.  The command waits for the server while it runs."
  (interactive)
  (let* ((address (techo-sync--server-address))
         (stored (techo-sync--key-read (car address) (cdr address)))
         (account (and stored (techo-sync--account (cdr stored)))))
    (cond
     ((and stored (stringp account))
      (techo-sync--signed-in (cdr stored) (car stored) account))
     ((and stored (not (eq account 'refused)))
      (techo-sync--log 'user "%s" (alist-get 'lost techo-sync--login-messages))
      'lost)
     (t
      (when stored
        (techo-sync--log 'user "%s" (alist-get 'refused techo-sync--login-messages)))
      (let ((file (techo-sync--plaintext-target auth-sources)))
        (when (and file (called-interactively-p 'any)
                   (not (yes-or-no-p (format "Techo: the key would be \
written unencrypted to %s.  Go on? " file))))
          (user-error "Techo: not logged in")))
      (let* ((email (or email (read-string "Techo email: ")))
             (password (or password (read-passwd "Techo password: ")))
             (outcome (techo-sync--login-1 email password address)))
        (when (called-interactively-p 'any) (clear-string password))
        (unless (eq outcome 'signed-in)
          (techo-sync--log 'user "%s" (alist-get outcome techo-sync--login-messages)))
        outcome)))))

(defun techo-sync--login-1 (email password address)
  "Log in as EMAIL with PASSWORD and keep the key for ADDRESS, (HOST . PORT).
Return the outcome."
  (let* ((name (format "Emacs on %s, %s" (system-name) (format-time-string "%F")))
         (request (techo-http-make-request
                   "POST" (techo-sync--url "/v1/login") nil
                   `((email . ,email) (password . ,password)
                     (name . ,(substring name 0 (min 64 (length name)))))))
         (answer (techo-sync--call request "login"))
         (json (techo-sync--json answer))
         (outcome (techo-sync-login-outcome (plist-get answer :status)
                                            (alist-get 'code json))))
    (clear-string (plist-get request :body))
    (if (not (eq outcome 'ok))
        outcome
      (let* ((key (alist-get 'key json)) (key-id (alist-get 'id json))
             (account (techo-sync--account key)))
        (cond ((not (stringp account)) 'account)
              ((not (techo-sync--key-save (car address) (cdr address) key-id key))
               'not-stored)
              (t (techo-sync--signed-in key key-id account)))))))

;;;; The feed

(defun techo-sync-page-problem (page seq)
  "Return why PAGE, a feed page asked after the item SEQ, is refused; or nil.
SEQ nil is unknown.  The cursor must be text of 1 to
`techo-sync-cursor-bound' bytes; the items' seqs follow SEQ with none
skipped, up to `latest.seq'; an item's node is its own."
  (let ((cursor (alist-get 'cursor page)) (items (alist-get 'items page))
        (latest (alist-get 'seq (alist-get 'latest page))))
    (cond ((not (and (stringp cursor)
                     (< 0 (string-bytes cursor) (1+ techo-sync-cursor-bound))))
           "its cursor is missing, empty or too long")
          ((not (vectorp items)) "it has no items")
          ((not (natnump latest)) "it has no latest seq")
          (t (let ((next (and seq (1+ seq))) (problem nil))
               (seq-doseq (item items)
                 (let ((at (alist-get 'seq item)) (node (alist-get 'node item)))
                   (cond (problem)
                         ((not (natnump at)) (setq problem "an item has no seq"))
                         ((and next (/= at next))
                          (setq problem (format "seq %s where %s was next" at next)))
                         ((> at latest)
                          (setq problem (format "seq %s is past the latest, %s"
                                                at latest)))
                         ((and (consp node)
                               (not (equal (alist-get 'id node) (alist-get 'id item))))
                          (setq problem (format "item %s shows another node" at))))
                   (setq next (and (natnump at) (1+ at)))))
               problem)))))

(defun techo-sync-caught-up-p (page)
  "Return non-nil when PAGE is the feed's end: empty, or reaching its latest.
Never judged by fewer items than the limit."
  (let ((items (alist-get 'items page)))
    (or (zerop (length items))
        (>= (alist-get 'seq (aref items (1- (length items))))
            (alist-get 'seq (alist-get 'latest page))))))

(defun techo-sync-local-edit-p (record)
  "Return non-nil when RECORD is not ready to take a server version.
A local edit not yet agreed, a request out or given up, a tag
acknowledgment, or another state than the upload machine's `idle'."
  (not (and (eq (plist-get record :machine) 'upload)
            (eq (plist-get record :state) 'idle)
            (null (plist-get record :in-flight)) (null (plist-get record :given-up))
            (null (plist-get record :tag-ack))
            (not (techo-sync-pending-p record)))))

(defun techo-sync-item-action (item record)
  "Return what the feed does with ITEM given its node's RECORD.
\(skip . WHY), (stop . WHY) or (apply . FETCH), FETCH non-nil when the
body changed past the base, so the node must be read."
  (let ((op (alist-get 'op item))
        (node (techo-sync--node (alist-get 'node item)))
        (base (plist-get record :base)))
    (cond ((null record) '(skip . "not enrolled"))
          ((not (member op techo-sync-ops))
           (cons 'stop (format "an op the guide does not list: %s" op)))
          ((null node)
           (cons 'stop "the node was deleted on the server; re-keying is not \
in this slice"))
          ((member op '("link" "unlink"))
           (cons 'stop "a link changed; links are not in this slice"))
          ((and base (>= (plist-get base :revision) (plist-get node :revision)))
           '(skip . "held"))
          ((plist-get record :stopped) (cons 'stop "the Note is stopped"))
          ((plist-get record :conflict)
           (cons 'stop "the Note's ID is in two files"))
          ((techo-sync-local-edit-p record)
           (cons 'stop (format "a newer version came while the Note is `%s' \
with a local edit or a request not settled; merging is not in this slice"
                               (plist-get record :state))))
          ((not (and (equal (plist-get node :state) (plist-get base :state))
                     (equal (plist-get node :parent) (plist-get base :parent))))
           (cons 'stop (format "the Note was %s on the server; that is not in \
this slice" op)))
          (t (cons 'apply (> (or (plist-get node :snapshot) 0)
                             (plist-get base :revision)))))))

;;;###autoload
(defun techo-sync-poll ()
  "Ask the feed what changed since the stored cursor, and apply it.
A stopped feed starts again from the same cursor.  During a page, the
poll is kept for when the page ends."
  (interactive)
  (if (plist-get techo-sync--feed :page)
      (setq techo-sync--feed (plist-put techo-sync--feed :again t))
    (setq techo-sync--feed (list :wanted t)))
  (techo-sync--pump))

(defun techo-sync-feed-stop ()
  "Return why the feed stopped, or nil."
  (plist-get techo-sync--feed :stop))

(defun techo-sync--feed-stop (why)
  "Stop the feed and say WHY.  The stored cursor stays where it was."
  (setq techo-sync--feed (list :stop why))
  (techo-sync--log 'stop "the feed stopped: %s" why))

(defmacro techo-sync--feed-guarded (&rest body)
  "Run BODY, a step of the feed; any error stops the feed, once."
  (declare (indent 0) (debug t))
  `(condition-case problem
       (progn ,@body)
     (error (techo-sync--feed-stop
             (format "an error while applying the feed: %s"
                     (error-message-string problem))))))

(defun techo-sync--send-page ()
  "Ask for the page after the stored cursor."
  (techo-sync--send (techo-sync-page-request (techo-sync-field :cursor)
                                             techo-sync-page-limit)
                    "page"
                    (lambda (answer _token)
                      (techo-sync--feed-guarded
                        (techo-sync--page-answer answer)))))

(defun techo-sync--page-answer (answer)
  "Check the page ANSWER, then apply its items in order."
  (let* ((json (techo-sync--json answer)) (status (plist-get answer :status)))
    (cond ((plist-get answer :error)
           (setq techo-sync--feed nil)
           (techo-sync--log 'user "no answer to the feed's page (%s): poll \
again later" (plist-get answer :error)))
          ((eql status 410)
           (techo-sync--feed-stop
            (format "410 %s: the server was restored from a backup or the \
cursor is old; starting again is not in this slice"
                    (or (alist-get 'code json) ""))))
          ((not (eql status 200))
           (techo-sync--feed-stop (format "the page was refused: %s %s" status
                                          (or (alist-get 'code json) ""))))
          ((techo-sync-page-problem json (techo-sync-field :seq))
           (techo-sync--feed-stop
            (concat "a malformed page: "
                    (techo-sync-page-problem json (techo-sync-field :seq)))))
          (t (setq techo-sync--feed
                   (list :wanted t :page json
                         :again (plist-get techo-sync--feed :again)
                         :items (append (alist-get 'items json) nil)))
             (techo-sync--feed-next)))))

(defun techo-sync--feed-next ()
  "Apply the page's items in order, until one needs the wire or the page ends."
  (let ((done nil))
    (while (not done)
      (let ((item (car (plist-get techo-sync--feed :items))))
        (setq techo-sync--feed
              (plist-put techo-sync--feed :items
                         (cdr (plist-get techo-sync--feed :items))))
        (if (null item)
            (progn (setq done t) (techo-sync--page-done))
          (let* ((id (alist-get 'id item))
                 (record (let ((r (techo-sync-record id)))
                           (and r (techo-sync--conflict-settled r))))
                 (action (techo-sync-item-action item record)))
            (pcase (car action)
              ('skip nil)
              ('stop (setq done t) (techo-sync--feed-stop (cdr action)))
              (_ (setq done t) (techo-sync--feed-apply item (cdr action))))))))))

(defun techo-sync--file-problem (record)
  "Return why RECORD's file cannot take a server version now, or nil.
It must exist, be open in no buffer, and hold the bytes last agreed."
  (let ((file (plist-get record :file)))
    (cond ((not (file-exists-p file))
           (format "the file of an enrolled Note, %s, is gone: restore it, or \
forget it" (file-name-nondirectory file)))
          ((techo-note-buffers file)
           (format "%s is open in a buffer: close it, then poll again"
                   (file-name-nondirectory file)))
          ((not (equal (plist-get (techo-note-read file) :hash)
                       (plist-get record :agreed-hash)))
           (format "%s changed on disk since its last agreement with the \
server; merging is not in this slice" (file-name-nondirectory file))))))

(defun techo-sync--feed-apply (item fetch)
  "Bring ITEM's newer version to its closed file; read the node first when FETCH."
  (let* ((id (alist-get 'id item)) (record (techo-sync-record id))
         (problem (techo-sync--file-problem record)))
    ;; What the record was when the item was decided, to decide again
    ;; just before the write.
    (setq techo-sync--feed (plist-put techo-sync--feed :generation
                                      (plist-get record :generation)))
    (cond (problem (techo-sync--feed-stop problem))
          (fetch
           (techo-sync--send
            (techo-http-make-request "GET" (techo-sync--url (concat "/v1/nodes/" id))
                                     nil nil)
            (format "read %s" (techo-sync--name record))
            (lambda (answer _token)
              (techo-sync--feed-guarded (techo-sync--fetched id answer)))))
          (t (techo-sync--write-target
              id (plist-put (techo-sync--node (alist-get 'node item)) :body
                            (plist-get (plist-get record :base) :body)))))))

(defun techo-sync--fetched (id answer)
  "Write into its file the node ID as ANSWER, a node read, gives it."
  (if (eql (plist-get answer :status) 200)
      (techo-sync--write-target id (techo-sync--node (techo-sync--json answer)))
    (techo-sync--feed-stop
     (format "the read of %s answered %s %s; that is not in this slice" id
             (or (plist-get answer :status) (plist-get answer :error))
             (or (alist-get 'code (techo-sync--json answer)) "")))))

(defun techo-sync--write-target (id node)
  "Write NODE, a newer version of node ID, into its file; then go on.
Decided again just before the write, from the record as it is now:
not locally edited, no request out, the same save as when the item was
decided, and the file's bytes those last agreed.  Then the worker's
write (`techo-note-write'), checked against the file as read just
before; only then is NODE the base and the written text's projection
agreed.  A directory sync that fails after the rename leaves the file
holding NODE: the agreement is recorded and the person told."
  (let* ((record (techo-sync-record id)) (base (plist-get record :base))
         (file (plist-get record :file))
         (problem (techo-sync--file-problem record))
         (read (and (not problem) (techo-note-read file)))
         (injected (and (plist-get read :text)
                        (techo-note-inject (plist-get read :text)
                                           (techo-sync--node-value node)))))
    (cond
     ((or (techo-sync-local-edit-p record)
          (not (eql (plist-get record :generation)
                    (plist-get techo-sync--feed :generation))))
      (techo-sync--feed-stop
       (format "%s was saved while the server's version was read; merging is \
not in this slice" (file-name-nondirectory file))))
     (problem (techo-sync--feed-stop problem))
     ((not (and (equal (plist-get node :state) (plist-get base :state))
                (equal (plist-get node :parent) (plist-get base :parent))))
      (techo-sync--feed-stop "the Note was archived, trashed or moved; that is \
not in this slice"))
     ((plist-get injected :refused)
      (techo-sync--feed-stop
       (format "the server's version cannot be written into %s: %s %s"
               (file-name-nondirectory file) (plist-get injected :refused)
               (or (plist-get injected :detail) ""))))
     (t
      (let* ((text (plist-get injected :text))
             (receipt (condition-case problem
                          (techo-note-write file text (plist-get read :attributes))
                        (techo-note-not-synced
                         (techo-sync--log 'user "%s holds the server's version, \
but its directory sync failed: durability is not confirmed"
                                          (file-name-nondirectory file))
                         (nth 2 problem))
                        (techo-note-error
                         (techo-sync--feed-stop
                          (format "the write of %s failed: %S"
                                  (file-name-nondirectory file) problem))
                         nil))))
        (when receipt
          (let ((agreed (plist-get (techo-note-project text) :value)))
            (techo-store-put-record
             techo-sync--store id
             (thread-first record
                           (plist-put :base node)
                           (plist-put :save agreed)
                           (plist-put :agreed agreed)
                           (plist-put :hash (plist-get receipt :hash))
                           (plist-put :agreed-hash (plist-get receipt :hash)))))
          (techo-sync--log 'step "%s: revision %s written from the server"
                           (techo-sync--name record) (plist-get node :revision))
          (techo-sync--feed-next)))))))

(defun techo-sync--page-done ()
  "Keep the page's cursor, its items applied; ask again if not caught up.
An empty page keeps the stored cursor, which it gives back."
  (let* ((page (plist-get techo-sync--feed :page))
         (items (alist-get 'items page))
         (last (and (> (length items) 0) (aref items (1- (length items))))))
    (when (> (length items) 0)
      (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor page))
      (techo-store-set-field techo-sync--store :seq (alist-get 'seq last)))
    (unless (techo-sync-field :cursor)
      (techo-store-set-field techo-sync--store :cursor (alist-get 'cursor page)))
    (setq techo-sync--feed
          (list :wanted (or (not (techo-sync-caught-up-p page))
                            (plist-get techo-sync--feed :again))))
    (techo-sync--log 'page "a page of %d items applied; %s" (length items)
                     (if (plist-get techo-sync--feed :wanted) "more to ask"
                       "caught up"))))

(provide 'techo-sync)

;;; techo-sync.el ends here
