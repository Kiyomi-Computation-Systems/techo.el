;;; techo-sync-trace-test.el --- The shell's sync held to the models' traces -*- lexical-binding: t; -*-

;;; Commentary:

;; Every step of the models' named traces of the sync
;; (test/traces/sync.json, written by `.plans/machine_traces.py')
;; replayed through the shell's own pure functions.
;; `techo-machine-test.el' holds the sync table to the traces' names;
;; this file holds the shell's facts and values to the models'.
;;
;; Each step starts from the model's own record before it, not from the
;; step before: the shell's sync record is built from the step's
;; `before', and the answer the step took from its `answer'.  Then:
;;
;; - the shell's facts for the step's event are the trace's, as a set;
;; - the shell's state of the record before is the step's state, and of
;;   the record after, its next;
;; - the trace's own effects, written by `techo-sync-sync-effects', give
;;   the model's record after: the mark synced to, the marks left, the
;;   mark the sync is due on, the read count, the round and the stall.
;;
;; A model's mark is an integer N, the shell's N in 16 hex digits
;; (`techo-http-mark'); the model's -1 (UNSHOWN: a sync due on a 412
;; `restored' showing no mark) is `:unshown'; its None, nil.  A step
;; leaves out each value that holds the model's default
;; (`techo-sync-trace-test-fields').
;;
;; Where the shell may differ from the models, an entry of
;; `techo-sync-trace-test-exceptions' says so, why, and which slice
;; closes the gap; an entry that excuses nothing fails the specs.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-sync-trace-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-pieces
         (eval-when-compile (expand-file-name "../techo-pieces.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-tags
         (eval-when-compile (expand-file-name "../techo-tags.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-tree
         (eval-when-compile (expand-file-name "../techo-tree.el"
                                              techo-sync-trace-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-sync-trace-test-directory)))

;; Org's ID table is the suite's, never a person's (R12, slice M4b3): a
;; rescan outside a session of these specs has no directory to save it in.
(require 'org-id)
(setq org-id-locations-file (expand-file-name "techo-no-such-directory/org-id-locations"
                                              temporary-file-directory))

(defvar techo-sync-trace-test-file
  (expand-file-name "traces/sync.json" techo-sync-trace-test-directory)
  "The models' named traces of the sync, each step with its values.")

(defconst techo-sync-trace-test-fields
  '((:synced :synced 0 mark)
    (:left :left nil marks)
    (:suspect :suspect nil mark)
    (:sends :sync_sends 0 nil)
    (:round :sync_round 0 nil)
    (:stalled :sync_stalled nil nil))
  "The sync record's values, each (KEY FIELD DEFAULT HOW).
KEY is the shell's; FIELD the model's, as a step names it; DEFAULT the
model's value when the step leaves the field out; HOW says how the
model's value becomes the shell's: `mark' for a mark, `marks' for a
list of them, nil for a value the shell keeps as it is.")

(defconst techo-sync-trace-test-exceptions nil
  "Where the shell may differ from a model's step, and why.
Each entry is (NAME COMPARISON SLICE REASON PREDICATE).  PREDICATE, a
function of a step as `techo-sync-trace-test-steps' returns it, says
whether a difference in COMPARISON at that step is excused, for REASON,
until SLICE closes the gap.  COMPARISON is `facts', `state' or a key of
`techo-sync-trace-test-fields'.  An entry that excuses no difference
fails the specs, so none outlives its gap.  None: the shell's sync
agrees with every step of the three models.")

;;;; From a model's values to the shell's

(defun techo-sync-trace-test-mark (value)
  "Return the shell's mark for VALUE, a model's mark.
The integer N is N in 16 hex digits; -1, the model's UNSHOWN, is
`:unshown'; nil, the model's None, is nil."
  (cond ((null value) nil)
        ((eql value -1) :unshown)
        ((natnump value) (format "%016x" value))
        (t (error "Not a model's mark: %S" value))))

(defun techo-sync-trace-test-record (values)
  "Return the shell's sync record for VALUES, a step's `before' or `after'.
VALUES is a plist of the model's sync fields, each left out when it
holds the model's default."
  (cl-loop for (key field default how) in techo-sync-trace-test-fields
           for value = (if (plist-member values field)
                           (plist-get values field)
                         default)
           append (list key (pcase how
                              ('mark (techo-sync-trace-test-mark value))
                              ('marks (mapcar #'techo-sync-trace-test-mark value))
                              (_ value)))))

(defun techo-sync-trace-test-answer (data)
  "Return the answer DATA describes, as a transport gives it to the shell.
DATA is a step's `answer': the mark it showed (`shown'), left out when
it showed none, and its status (`status'), left out when 200."
  (let ((shown (plist-get data :shown)))
    (unless (or (null shown) (natnump shown))
      (error "An answer cannot show the mark %S" shown))
    (list :status (or (plist-get data :status) 200)
          :headers (and shown
                        (list (cons "techo-mark" (techo-sync-trace-test-mark shown)))))))

(defun techo-sync-trace-test-steps ()
  "Return every step of the sync's named traces, each a plist.
A step is as the trace file has it, with its trace's name (`:trace')
and its place in that trace (`:index', from 1, restore entries
counted, as `techo-machine-test-replay' reports a step).  Restore
entries are left out: each step starts from its own record."
  (let ((data (with-temp-buffer
                (insert-file-contents techo-sync-trace-test-file)
                (json-parse-buffer :object-type 'plist :array-type 'list
                                   :null-object nil :false-object nil))))
    (should (equal (plist-get data :machine) "sync"))
    (cl-loop for trace in (plist-get data :traces)
             append (cl-loop for step in (plist-get trace :steps)
                             for index from 1
                             unless (plist-member step :restore)
                             collect (append (list :trace (plist-get trace :name)
                                                   :index index)
                                             step)))))

;;;; The shell on one step

(defun techo-sync-trace-test-facts (step)
  "Return the shell's facts for STEP's event, from its record and answer.
A resume has none: the shell takes it with none."
  (let* ((sync (techo-sync-trace-test-record (plist-get step :before)))
         (data (plist-get step :answer))
         (answer (techo-sync-trace-test-answer data)))
    (pcase (plist-get step :event)
      ("answer" (techo-sync-sync-answer-facts sync answer (plist-get data :unmarked)))
      ("mark-read" (techo-sync-sync-read-facts sync answer (plist-get data :round)))
      ("dispatch" (techo-sync-sync-dispatch-facts sync))
      ("resume" nil)
      (event (error "No event of the sync: %s" event)))))

(defun techo-sync-trace-test-after (step)
  "Return the shell's sync record after STEP, the trace's effects written.
The mark is the answer's for an answer and for the sync's own read, as
the shell passes it (`techo-sync--sync-answer',
`techo-sync--sync-answered'); none for a dispatch or a resume."
  (let ((event (intern (plist-get step :event))))
    (techo-sync-sync-effects
     (techo-sync-trace-test-record (plist-get step :before))
     event
     (mapcar #'intern (plist-get step :effects))
     (and (memq event '(answer mark-read))
          (techo-http-mark (techo-sync-trace-test-answer (plist-get step :answer)))))))

(defun techo-sync-trace-test-compare (step)
  "Return where the shell differs from the model at STEP.
Each difference is (COMPARISON WANT GOT), WANT the model's and GOT the
shell's; COMPARISON is `facts', `state' or a key of the sync record."
  (let* ((before (techo-sync-trace-test-record (plist-get step :before)))
         (want (techo-sync-trace-test-record (plist-get step :after)))
         (got (techo-sync-trace-test-after step))
         (differences nil))
    (cl-flet ((compare (comparison want got)
                (unless (equal want got)
                  (push (list comparison want got) differences))))
      (compare 'facts (sort (copy-sequence (plist-get step :facts)) #'string<)
               (sort (mapcar #'symbol-name (techo-sync-trace-test-facts step))
                     #'string<))
      (compare 'state (list (plist-get step :state) (plist-get step :next))
               (list (symbol-name (techo-sync--sync-state before))
                     (symbol-name (techo-sync--sync-state got))))
      (dolist (field techo-sync-trace-test-fields)
        (compare (car field) (plist-get want (car field)) (plist-get got (car field)))))
    (nreverse differences)))

;;;; Every step

(defun techo-sync-trace-test-replay ()
  "Replay every step; return (REPLAYED DIFFERENCES STALE).
REPLAYED are the steps replayed.  DIFFERENCES are those no exception
excuses, each (TRACE INDEX EVENT COMPARISON WANT GOT).  STALE are the
exceptions that excused no difference, each (NAME . COMPARISON)."
  (let ((steps (techo-sync-trace-test-steps)) (differences nil) (used nil))
    (dolist (step steps)
      (dolist (difference (techo-sync-trace-test-compare step))
        (let ((excuse (seq-find (lambda (exception)
                                  (and (eq (nth 1 exception) (car difference))
                                       (funcall (nth 4 exception) step)))
                                techo-sync-trace-test-exceptions)))
          (if excuse
              (cl-pushnew (car excuse) used)
            (push (append (list (plist-get step :trace) (plist-get step :index)
                                (plist-get step :event))
                          difference)
                  differences)))))
    (list steps (nreverse differences)
          (cl-loop for exception in techo-sync-trace-test-exceptions
                   unless (memq (car exception) used)
                   collect (cons (car exception) (nth 1 exception))))))

(defun techo-sync-trace-test-describe (difference)
  "Return DIFFERENCE, as `techo-sync-trace-test-replay' gives it, in words."
  (pcase-let ((`(,trace ,index ,event ,comparison ,want ,got) difference))
    (format "%s, step %d (%s): %s is %S in the model, %S in the shell"
            trace index event comparison want got)))

(defun techo-sync-trace-test-check (events comparisons)
  "Fail unless the shell agrees with each step of EVENTS in COMPARISONS.
EVENTS is a list of event names.  A difference an exception excuses is
no failure; an exception for COMPARISONS that excused none is one, and
so is a replay with no step of EVENTS.  A failure shows how many
differences there are and the first five."
  (pcase-let ((`(,steps ,differences ,stale) (techo-sync-trace-test-replay)))
    (should (seq-some (lambda (step) (member (plist-get step :event) events)) steps))
    (let ((ours (seq-filter (lambda (d) (and (member (nth 2 d) events)
                                             (memq (nth 3 d) comparisons)))
                            differences)))
      (should (equal (and ours (cons (length ours)
                                     (mapcar #'techo-sync-trace-test-describe
                                             (seq-take ours 5))))
                     nil)))
    (should-not (seq-filter (lambda (s) (memq (cdr s) comparisons)) stale))))

(ert-deftest techo-sync-trace-test-answer-facts ()
  "An answer's facts for the sync are the model's, at every step."
  (techo-sync-trace-test-check '("answer") '(facts)))

(ert-deftest techo-sync-trace-test-read-facts ()
  "The facts of an answer to the sync's own read are the model's."
  (techo-sync-trace-test-check '("mark-read") '(facts)))

(ert-deftest techo-sync-trace-test-dispatch-facts ()
  "The facts of the sync's own read sent, or resumed, are the model's."
  (techo-sync-trace-test-check '("dispatch" "resume") '(facts)))

(ert-deftest techo-sync-trace-test-states ()
  "The shell's state of the record before and after each step is the model's."
  (techo-sync-trace-test-check '("answer" "mark-read" "dispatch" "resume") '(state)))

(ert-deftest techo-sync-trace-test-values ()
  "The trace's effects, written by the shell, give the model's values after."
  (techo-sync-trace-test-check '("answer" "mark-read" "dispatch" "resume")
                               (mapcar #'car techo-sync-trace-test-fields)))

(provide 'techo-sync-trace-test)

;;; techo-sync-trace-test.el ends here
