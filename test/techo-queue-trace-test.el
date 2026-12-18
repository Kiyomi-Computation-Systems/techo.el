;;; techo-queue-trace-test.el --- The queue core held to the model's traces -*- lexical-binding: t; -*-

;;; Commentary:

;; Every step of the operations model's named traces of the queue
;; (test/traces/queue.json, written by `.plans/machine_traces.py')
;; replayed through the production queue core, `techo-queue.el', as
;; `techo-upload-trace-test.el' replays the upload's.
;; `techo-machine-test.el' holds the queue table to the traces' names;
;; this file holds the core's facts and values to the model's.
;;
;; Each step starts from the model's own record before it, not from the
;; step before: the node's record, the other nodes' records and the sync
;; record are built from the step's `before', `records' and `client', and
;; the event's data from its `answer' or, for a read, a lookup or an ask,
;; from what the model's atomic read saw (`server').  Then:
;;
;; - the event of an answer is the trace's (`techo-queue-answer-event');
;; - the core's facts are the trace's, as a set (`techo-queue-facts');
;; - the core's whole step (`techo-queue-take': its facts, the table,
;;   its effects) goes from the step's state to its next, and where it
;;   does, the record it leaves is the model's after the step, field by
;;   field, with the client's step counter and the requests it sends
;;   (`taken:KEY');
;; - the trace's own effects, written by `techo-queue-apply-effects' with
;;   the trace's facts, give the model's record after, field by field,
;;   and the client's step counter: the values alone, on every step;
;; - the model's step as the core ports it (`techo-queue--outcome', which
;;   the effects' values are read from) gives every value of the model's
;;   record after, the state included, not only those the step's effects
;;   name (`outcome:KEY').
;;
;; The mark facts of an answer or a read are the caller's: the shell's
;; `techo-sync--note-mark-facts', on the answer as the wire carries its
;; mark (a read's, the database's).  A model's mark is the shell's
;; (`techo-queue-trace-test-mark').  A node is the core's (:kind
;; :revision :state :parent :text :mentions :tags :status), a content
;; (:text :mentions :tags), a step (:op :arg :seq :grp) and a request
;; (:rid :step :if-match :body :landed :carrier :mark :was), each built
;; here from the model's values, never by the core.  The model's
;; request ID for a freeze is the node's ID and the count of its
;; freezes; the core is given it (`:rid-new').
;;
;; The events of M3a3 (a save, a user's command, a cancel, a retry, a
;; resolve, the re-check and another node's events) are excused by name,
;; one entry each, until M3a3 takes them: the core signals that they are
;; beyond its slice.  Every entry of `techo-queue-trace-test-exceptions'
;; excuses only the difference its reason names, and one that excuses
;; none fails the specs.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-queue-trace-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-queue-trace-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-queue-trace-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-queue-trace-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-queue-trace-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-queue-trace-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-queue-trace-test-directory)))

(defvar techo-queue-trace-test-file
  (expand-file-name "traces/queue.json" techo-queue-trace-test-directory)
  "The model's named traces of the queue, each step with its values.")

(defconst techo-queue-trace-test-keys
  '(:kind :base :save :queue :attempt :sends :given-up :reason :true-base :head
          :copy :freezes :dependency :task-status :cancelled :settled :loops
          :base-mark :held :landing-taken)
  "The record's keys compared after a step, each as itself or `taken:KEY'.")

(defconst techo-queue-trace-test-answers
  '("applied" "replayed" "precondition-failed" "not-found" "refused" "has-children"
    "request-id-reused" "restored")
  "The events of an answer to a node's own request.")

(defconst techo-queue-trace-test-slice
  (append '("dispatch" "timeout" "resume" "read" "look" "ask" "restore-learned")
          techo-queue-trace-test-answers)
  "The events slice M3a2's core takes.")

(defconst techo-queue-trace-test-later
  '("make" "save" "promote" "command" "cancel" "retry" "resolve" "recheck"
    "orphaned" "recheck-queued" "carrier-marked")
  "The events M3a3 takes: a user's, the re-check's and another node's.")

;;;; Where the core may differ

(defun techo-queue-trace-test-later-exception (event)
  "Return the exception that excuses each step of EVENT, an event of M3a3's.
Their facts, the core's whole step and the core's own step, which it
signals beyond its slice; and the effects' values the core cannot
work out without that step, but a retry's: its rows write only
`clear-reason', which needs none.  The values the core does write on
such a step are held, not excused."
  (list (intern (concat "m3a3-" event))
        (if (equal event "retry") '(facts state outcome) '(facts state effects outcome))
        "M3a3"
        (format "The event `%s' is M3a3's (a user's command, cancel, retry, resolve, \
the re-check or another node's event): the core signals that it is beyond its \
slice, so it computes no fact, takes no step and writes no value it must work \
out for it." event)
        (lambda (step _difference) (equal (plist-get step :event) event))))

(defconst techo-queue-trace-test-exceptions
  (mapcar #'techo-queue-trace-test-later-exception techo-queue-trace-test-later)
  "Where the core may differ from a model's step, and why.
Each entry is (NAME COMPARISONS SLICE REASON PREDICATE).  PREDICATE, a
function of a step as `techo-queue-trace-test-steps' returns it and of
a difference at that step, (COMPARISON WANT GOT), says whether it is
the difference REASON names, excused until SLICE closes the gap.  A
comparison is one of COMPARISONS: `event', `facts', `state',
`effects', `record', `client', `outcome', a key of
`techo-queue-trace-test-keys', or one of those, `state' or `sends'
prefixed `taken:' or `outcome:'.  Each of an entry's
comparisons that excuses no difference fails the specs, so none
outlives its gap.")

(defun techo-queue-trace-test-excuses-p (exception step difference)
  "Return non-nil when EXCEPTION excuses DIFFERENCE at STEP."
  (and (memq (car difference) (nth 1 exception))
       (funcall (nth 4 exception) step difference)))

;;;; From a model's values to the core's

(defun techo-queue-trace-test-get (values field default)
  "Return FIELD of VALUES, a plist of a model's fields, or DEFAULT.
DEFAULT is the model's value when VALUES leaves FIELD out."
  (if (plist-member values field) (plist-get values field) default))

(defun techo-queue-trace-test-mark (value)
  "Return the shell's mark for VALUE, a model's mark.
The integer N is N in 16 hex digits; -1, the model's UNSHOWN, is
`:unshown'; nil, the model's None, is nil: as the sync's replay has it
\(`techo-sync-trace-test.el'), which this file does not load, so that
its specs run alone."
  (cond ((null value) nil)
        ((eql value -1) :unshown)
        ((natnump value) (format "%016x" value))
        (t (error "Not a model's mark: %S" value))))

(defun techo-queue-trace-test-sync (client)
  "Return the shell's sync record for CLIENT, a step's `client'.
Its mark synced to, the marks left and the mark a sync is due on: all
a node's step reads of it."
  (cl-flet ((get (field default) (techo-queue-trace-test-get client field default)))
    (list :synced (techo-queue-trace-test-mark (get :synced 0))
          :left (mapcar #'techo-queue-trace-test-mark (get :left nil))
          :suspect (techo-queue-trace-test-mark (get :suspect nil)))))

(defun techo-queue-trace-test-node (node)
  "Return NODE, a model's node, as the core has one; nil for none."
  (when node
    (cl-flet ((get (field default) (techo-queue-trace-test-get node field default)))
      (list :kind (get :kind nil) :revision (get :rev nil) :state (get :state nil)
            :parent (get :parent nil) :text (get :text "") :mentions (get :mentions nil)
            :tags (get :tags nil) :status (get :status nil)))))

(defun techo-queue-trace-test-content (content)
  "Return CONTENT, a model's (text, mentions, tags), as the core's; nil for none."
  (when content
    (list :text (nth 0 content) :mentions (nth 1 content) :tags (nth 2 content))))

(defun techo-queue-trace-test-step (step)
  "Return STEP, a model's step, as the core's."
  (cl-flet ((get (field default) (techo-queue-trace-test-get step field default)))
    (list :op (intern (plist-get step :op)) :arg (get :arg nil) :seq (get :seq 0)
          :grp (get :grp nil))))

(defun techo-queue-trace-test-request (sent)
  "Return SENT, a model's request as sent, as the core's; nil for none."
  (when sent
    (cl-flet ((get (field default) (techo-queue-trace-test-get sent field default)))
      (list :rid (get :rid nil) :step (techo-queue-trace-test-step (plist-get sent :step))
            :if-match (get :e nil) :body (techo-queue-trace-test-content (get :body nil))
            :landed (techo-queue-trace-test-node (get :landed nil))
            :carrier (get :carrier nil) :mark (techo-queue-trace-test-mark (get :mark nil))
            :was (techo-queue-trace-test-node (get :was nil))))))

(defun techo-queue-trace-test-record (values id)
  "Return the core's record of node ID for VALUES, a model's record, or nil.
VALUES leaves out each field that holds the model's default."
  (when values
    (cl-flet ((get (field &optional default)
                (techo-queue-trace-test-get values field default)))
      (let ((head (get :head)) (why (get :why)))
        (list :id id :machine 'queue :kind (get :kind)
              :base (techo-queue-trace-test-node (get :base))
              :save (techo-queue-trace-test-content (get :save))
              :queue (mapcar #'techo-queue-trace-test-step (get :queue))
              :state (intern (get :ph "idle"))
              :attempt (techo-queue-trace-test-request (get :frozen))
              :sends (get :sends 0)
              :given-up (mapcar #'techo-queue-trace-test-request (get :given))
              :reason (and why (intern why))
              :true-base (techo-queue-trace-test-node (get :tb))
              :head (if (equal head "gone") 'gone (techo-queue-trace-test-node head))
              :copy (get :copy) :freezes (get :k 0) :dependency (get :dep)
              :task-status (get :status0) :cancelled (get :cancelled)
              :settled (get :settled) :loops (get :loops 0)
              :base-mark (techo-queue-trace-test-mark (get :mark 0))
              :held (get :held)
              :landing-taken (techo-queue-trace-test-request (get :took)))))))

(defun techo-queue-trace-test-records (records)
  "Return RECORDS, a plist of the other nodes' records by ID, as the core's list."
  (cl-loop for (key values) on records by #'cddr
           collect (techo-queue-trace-test-record values (substring (symbol-name key) 1))))

(defun techo-queue-trace-test-answer (answer)
  "Return ANSWER, a model's message, decoded as the core takes it."
  (cl-flet ((get (field default) (techo-queue-trace-test-get answer field default)))
    (let ((extra (get :extra nil)))
      (list :rid (get :rid nil) :status (get :status nil) :code (get :code nil)
            :replayed (get :replayed nil) :revision (get :rev nil)
            :node (techo-queue-trace-test-node (get :now nil))
            :moved (nth 0 extra) :left (nth 1 extra)))))

(defun techo-queue-trace-test-wire (status mark)
  "Return an answer of STATUS showing MARK, a model's, as a transport gives it."
  (list :status status
        :headers (and mark (list (cons "techo-mark" (techo-queue-trace-test-mark mark))))))

(defun techo-queue-trace-test-steps ()
  "Return every step of the queue's named traces, each a plist.
A step is as the trace file has it, with its trace's name (`:trace')
and its place in that trace (`:index', from 1, restore entries
counted).  Restore entries are left out: each step starts from its
own record."
  (let ((data (with-temp-buffer
                (insert-file-contents techo-queue-trace-test-file)
                (json-parse-buffer :object-type 'plist :array-type 'list
                                   :null-object nil :false-object nil))))
    (should (equal (plist-get data :machine) "queue"))
    (cl-loop for trace in (plist-get data :traces)
             append (cl-loop for step in (plist-get trace :steps)
                             for index from 1
                             unless (plist-member step :restore)
                             collect (append (list :trace (plist-get trace :name)
                                                   :index index)
                                             step)))))

;;;; The core on one step

(defun techo-queue-trace-test-context (step)
  "Return the core's context for STEP's event, built from the step's values.
The other records, the sync record, the client's step counter and the
request ID a freeze would take; an answer, decoded, and its mark facts;
a read's head, copies and lookups, and its mark facts."
  (let* ((id (plist-get step :node))
         (event (intern (plist-get step :event)))
         (client (plist-get step :client))
         (sync (techo-queue-trace-test-sync client))
         (answer (plist-get step :answer))
         (server (plist-get step :server)))
    (append
     (list :records (techo-queue-trace-test-records (plist-get step :records))
           :sync sync
           :seq (techo-queue-trace-test-get client :seq 0)
           :rid-new (format "%s%d" id
                            (1+ (techo-queue-trace-test-get (plist-get step :before) :k 0))))
     (when answer
       (list :answer (techo-queue-trace-test-answer answer)
             :mark-facts (techo-sync--note-mark-facts
                          sync
                          (techo-queue-trace-test-wire
                           (plist-get answer :status)
                           (techo-queue-trace-test-get answer :mark 0))
                          event)))
     (when server
       (append (techo-queue-trace-test-server server (plist-get step :before))
               (list :mark-facts (techo-sync--note-mark-facts
                                  sync (techo-queue-trace-test-wire 200 (plist-get server :mark))
                                  event)))))))

(defun techo-queue-trace-test-server (server before)
  "Return the read data of SERVER, a step's `server', for the record BEFORE.
The model's atomic read sees the whole server: its head (`:head', the
node, `purged', or nil for none), and, as the server's own word, the
copy of every revision in play and the lookup of every request ID the
record holds, an entry (REVISION) or (ID) for none kept or unknown.
The revisions in play are those of the copies kept, of the lookups'
answers, of a copy still to read and of a landing learnt."
  (let* ((head (plist-get server :head))
         (copies (mapcar (lambda (copy)
                           (cons (nth 0 copy) (techo-queue-trace-test-node (nth 1 copy))))
                         (plist-get server :copies)))
         (lookups (mapcar (lambda (lookup)
                            (cons (nth 0 lookup)
                                  (cons (nth 1 lookup)
                                        (techo-queue-trace-test-node (nth 2 lookup)))))
                          (plist-get server :lookups)))
         (requests (append (techo-queue-trace-test-get before :given nil)
                           (delq nil (list (techo-queue-trace-test-get before :frozen nil)
                                           (techo-queue-trace-test-get before :took nil)))))
         (revisions (delete-dups
                     (delq nil (append (list (techo-queue-trace-test-get before :copy nil))
                                       (mapcar #'cadr lookups)
                                       (mapcar (lambda (request)
                                                 (plist-get (plist-get request :landed) :rev))
                                               requests))))))
    (list :head (if (equal head "purged") 'purged (techo-queue-trace-test-node head))
          :copy (append copies
                        (mapcar #'list (seq-remove (lambda (revision) (assoc revision copies))
                                                   revisions)))
          :found (append lookups
                         (mapcar #'list
                                 (seq-remove (lambda (rid) (or (null rid) (assoc rid lookups)))
                                             (delete-dups
                                              (mapcar (lambda (request) (plist-get request :rid))
                                                      requests))))))))

(defun techo-queue-trace-test-restricted (record event context)
  "Return CONTEXT less the read data `techo-queue-reads' does not name.
The data it names for EVENT on RECORD is what a shell that gathers
exactly those reads gives the core: the head if named, the copy
named, or the copy at the revision the lookup answers, and the
lookups named."
  (let* ((reads (techo-queue-reads record event))
         (found (seq-filter (lambda (entry) (member (car entry) (plist-get reads :found)))
                            (plist-get context :found)))
         (revision (or (plist-get reads :copy)
                       (and (plist-get reads :copy-found)
                            (cadr (assoc (car (plist-get reads :found))
                                         (plist-get context :found))))))
         (rest (cl-loop for (key value) on context by #'cddr
                        unless (memq key '(:head :copy :found)) append (list key value))))
    (append rest
            (and (plist-get reads :head) (list :head (plist-get context :head)))
            (and revision (list :copy (seq-filter (lambda (entry) (eql (car entry) revision))
                                                  (plist-get context :copy))))
            (list :found found))))

(defun techo-queue-trace-test-written (step record context)
  "Return the trace's own effects at STEP written on RECORD, with CONTEXT.
As (RECORD SENDS CLIENT), with the trace's facts; or (:outside DATA)
when the core signals that a value is beyond its slice."
  (condition-case problem
      (techo-queue-apply-effects
       record (mapcar #'intern (plist-get step :effects))
       (append (list :event (intern (plist-get step :event))
                     :state (intern (plist-get step :state))
                     :facts (mapcar #'intern (plist-get step :facts)))
               context))
    (techo-queue-error (list :outside (cons (car problem) (cdr problem))))))

(defun techo-queue-trace-test-outcome (step record context)
  "Return the model's step at STEP on RECORD as the core ports it, with CONTEXT.
As (RECORD . SEQ), every value of the step, not only those its effects
name (`techo-queue--outcome'); or (:outside DATA) when the core
signals that the event is beyond its slice."
  (condition-case problem
      (techo-queue--outcome record (intern (plist-get step :event)) context)
    (techo-queue-error (list :outside (cons (car problem) (cdr problem))))))

(defun techo-queue-trace-test-facts (record step context)
  "Return the core's facts for STEP's event on RECORD, as sorted names.
Or (:outside DATA) when the core signals that the event is beyond its
slice.  CONTEXT is the event's."
  (condition-case problem
      (sort (mapcar #'symbol-name
                    (techo-queue-facts record (intern (plist-get step :event)) context))
            #'string<)
    (techo-queue-error (list :outside (cons (car problem) (cdr problem))))))

(defun techo-queue-trace-test-compare (step)
  "Return where the core differs from the model at STEP.
Each difference is (COMPARISON WANT GOT), WANT the model's and GOT the
core's; COMPARISON is `event', `facts', `state', `effects', `record'
\(whether a record is left), `client' (the step counter), a key of
`techo-queue-trace-test-keys' (the trace's effects written); or one
of those, `state' or `sends' prefixed `taken:' (the core's whole step
taken, where it ends where the model's does); or `outcome', or a key,
`state' or `client' prefixed `outcome:' (the model's step as the core
ports it, every value of it); or, for a read, a lookup or an ask,
`reads' (the whole step taken again on only the read data
`techo-queue-reads' names)."
  (let* ((id (plist-get step :node))
         (event (plist-get step :event))
         (before (techo-queue-trace-test-record (plist-get step :before) id))
         (want (techo-queue-trace-test-record (plist-get step :after) id))
         (seq (techo-queue-trace-test-get (plist-get step :client_after) :seq 0))
         (context (techo-queue-trace-test-context step))
         (sent (seq-count (lambda (effect) (equal effect "send-request"))
                          (plist-get step :effects)))
         (taken (techo-queue-take before (intern event) context))
         (differences nil))
    (cl-flet ((compare (comparison want got)
                (unless (equal want got)
                  (push (list comparison want got) differences))))
      (when (plist-get step :answer)
        (compare 'event event
                 (symbol-name (techo-queue-answer-event (plist-get context :answer)))))
      (compare 'facts (sort (copy-sequence (plist-get step :facts)) #'string<)
               (techo-queue-trace-test-facts before step context))
      (let* ((ends (if (plist-get taken :stop)
                       (list 'stop (plist-get taken :stop))
                     (symbol-name (plist-get taken :next))))
             (left (plist-get taken :record)))
        (compare 'state (list (plist-get step :state) (plist-get step :next))
                 (list (if before (symbol-name (plist-get before :state)) "none") ends))
        (when (equal ends (plist-get step :next))
          (compare 'taken:record (null want) (null left))
          (dolist (key (cons :state techo-queue-trace-test-keys))
            (compare (intern (concat "taken" (symbol-name key)))
                     (plist-get want key) (plist-get left key)))
          (compare 'taken:client seq (plist-get (plist-get taken :client) :queue-seq))
          (compare 'taken:sends (make-list sent (plist-get want :attempt))
                   (plist-get taken :sends))))
      (let ((got (techo-queue-trace-test-written step before context)))
        (if (eq (car got) :outside)
            (compare 'effects 'written got)
          (compare 'record (null want) (null (nth 0 got)))
          (dolist (key techo-queue-trace-test-keys)
            (compare key (plist-get want key) (plist-get (nth 0 got) key)))
          (compare 'client seq (plist-get (nth 2 got) :queue-seq))))
      (when (plist-get step :server)
        (compare 'reads taken
                 (techo-queue-take before (intern event)
                                   (techo-queue-trace-test-restricted
                                    before (intern event) context))))
      (let ((outcome (techo-queue-trace-test-outcome step before context)))
        (if (eq (car outcome) :outside)
            (compare 'outcome 'stepped outcome)
          (dolist (key (cons :state techo-queue-trace-test-keys))
            (compare (intern (concat "outcome" (symbol-name key)))
                     (plist-get want key) (plist-get (car outcome) key)))
          (compare 'outcome:client seq (cdr outcome)))))
    (nreverse differences)))

;;;; Every step

(defvar techo-queue-trace-test--replayed nil
  "The last replay, (STEPS DIFFERENCES STALE), kept for the specs of one run.")

(defun techo-queue-trace-test-replay ()
  "Replay every step; return (REPLAYED DIFFERENCES STALE).
REPLAYED are the steps replayed.  DIFFERENCES are those no exception
excuses, each (TRACE INDEX EVENT COMPARISON WANT GOT).  STALE are the
comparisons of the exceptions that excused no difference, each (NAME
. COMPARISON).  The replay is pure: it is made once a session."
  (or techo-queue-trace-test--replayed
      (setq techo-queue-trace-test--replayed
            (let ((steps (techo-queue-trace-test-steps)) (differences nil) (used nil))
              (dolist (step steps)
                (dolist (difference (techo-queue-trace-test-compare step))
                  (let ((excuse (seq-find (lambda (exception)
                                            (techo-queue-trace-test-excuses-p
                                             exception step difference))
                                          techo-queue-trace-test-exceptions)))
                    (if excuse
                        (cl-pushnew (cons (car excuse) (car difference)) used :test #'equal)
                      (push (append (list (plist-get step :trace) (plist-get step :index)
                                          (plist-get step :event))
                                    difference)
                            differences)))))
              (list steps (nreverse differences)
                    (cl-loop for exception in techo-queue-trace-test-exceptions
                             append (cl-loop for comparison in (nth 1 exception)
                                             for pair = (cons (car exception) comparison)
                                             unless (member pair used) collect pair)))))))

(defun techo-queue-trace-test-describe (difference)
  "Return DIFFERENCE, as `techo-queue-trace-test-replay' gives it, in words."
  (pcase-let ((`(,trace ,index ,event ,comparison ,want ,got) difference))
    (format "%s, step %d (%s): %s is %S in the model, %S in the core"
            trace index event comparison want got)))

(defun techo-queue-trace-test-check (events comparisons)
  "Fail unless the core agrees with each step of EVENTS in COMPARISONS.
EVENTS is a list of event names.  A difference an exception excuses is
no failure; an exception for COMPARISONS that excused none is one, and
so is a replay with no step of EVENTS.  A failure shows how many
differences there are and the first five."
  (pcase-let ((`(,steps ,differences ,stale) (techo-queue-trace-test-replay)))
    (should (seq-some (lambda (step) (member (plist-get step :event) events)) steps))
    (let ((ours (seq-filter (lambda (d) (and (member (nth 2 d) events)
                                             (memq (nth 3 d) comparisons)))
                            differences)))
      (should (equal (and ours (cons (length ours)
                                     (mapcar #'techo-queue-trace-test-describe
                                             (seq-take ours 5))))
                     nil)))
    (should-not (seq-filter (lambda (s) (memq (cdr s) comparisons)) stale))))

(defun techo-queue-trace-test-prefixed (prefix)
  "Return the comparisons of each key and the state, with PREFIX, a string."
  (mapcar (lambda (key) (intern (concat prefix (symbol-name key))))
          (cons :state techo-queue-trace-test-keys)))

(defun techo-queue-trace-test-taken-comparisons ()
  "Return the comparisons of the core's whole step's record, client and sends."
  (append '(taken:record taken:client taken:sends)
          (techo-queue-trace-test-prefixed "taken")))

(ert-deftest techo-queue-trace-test-answer-events ()
  "The core's event for each answer of the traces is the model's."
  (techo-queue-trace-test-check techo-queue-trace-test-answers '(event)))

(ert-deftest techo-queue-trace-test-answer-facts ()
  "An answer's facts are the model's, at every step."
  (techo-queue-trace-test-check techo-queue-trace-test-answers '(facts)))

(ert-deftest techo-queue-trace-test-send-facts ()
  "The facts of a dispatch, a timeout and a resume are the model's."
  (techo-queue-trace-test-check '("dispatch" "timeout" "resume") '(facts)))

(ert-deftest techo-queue-trace-test-read-facts ()
  "The facts of a read, a lookup and a watched create's ask are the model's."
  (techo-queue-trace-test-check '("read" "look" "ask") '(facts)))

(ert-deftest techo-queue-trace-test-restore-facts ()
  "The facts of a restore learnt are the model's."
  (techo-queue-trace-test-check '("restore-learned") '(facts)))

(ert-deftest techo-queue-trace-test-states ()
  "The core's whole step goes from each step's state to its next."
  (techo-queue-trace-test-check techo-queue-trace-test-slice '(state)))

(ert-deftest techo-queue-trace-test-step-records ()
  "The record, the step counter and the sends of the core's whole step are the model's."
  (techo-queue-trace-test-check techo-queue-trace-test-slice
                                (techo-queue-trace-test-taken-comparisons)))

(ert-deftest techo-queue-trace-test-values ()
  "The trace's effects, written by the core, give the model's values after."
  (techo-queue-trace-test-check techo-queue-trace-test-slice
                                (append '(effects record client) techo-queue-trace-test-keys)))

(ert-deftest techo-queue-trace-test-outcomes ()
  "The model's step as the core ports it gives every value of the model's after."
  (techo-queue-trace-test-check techo-queue-trace-test-slice
                                (append '(outcome outcome:client)
                                        (techo-queue-trace-test-prefixed "outcome"))))

(ert-deftest techo-queue-trace-test-reads ()
  "A shell that gathers only the reads the core names gets the same step."
  (techo-queue-trace-test-check '("read" "look" "ask") '(reads)))

(ert-deftest techo-queue-trace-test-later-events-excused ()
  "Every step of an event of M3a3's is excused by name, and the core takes none.
Where the core writes the values of such a step, they are the model's."
  (techo-queue-trace-test-check techo-queue-trace-test-later
                                (append '(facts state effects outcome record client)
                                        techo-queue-trace-test-keys))
  (should (equal (sort (mapcar #'symbol-name techo-queue-events) #'string<)
                 (sort (copy-sequence techo-queue-trace-test-slice) #'string<)))
  (should (equal (sort (append techo-queue-trace-test-slice techo-queue-trace-test-later)
                       #'string<)
                 (sort (mapcar #'symbol-name (plist-get techo-machine-queue :events))
                       #'string<))))

(provide 'techo-queue-trace-test)

;;; techo-queue-trace-test.el ends here
