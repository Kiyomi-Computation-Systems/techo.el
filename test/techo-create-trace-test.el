;;; techo-create-trace-test.el --- The shell's create held to the models' traces -*- lexical-binding: t; -*-

;;; Commentary:

;; Every step of the models' named traces of the create machine
;; (test/traces/create.json, written by `.plans/machine_traces.py')
;; replayed through the shell's own pure functions, as
;; `techo-sync-trace-test.el' replays the sync's.
;;
;; Each step starts from the model's own record before it, not from the
;; step before: the shell's create record, the server's fields and the
;; sync record are built from the step's `before', and the event's data
;; from its `answer' or, for a save, from the save the step made.  Then:
;;
;; - the shell's event for an answer is the trace's
;;   (`techo-sync-answer-event'), and so is its judgement that the answer
;;   is a sign of a restore with no mark to read
;;   (`techo-sync-unmarked-restored-p');
;; - whether the shell sets an answer aside for its mark is the model's
;;   (`techo-sync-set-aside-p');
;; - the shell's facts for the step are the trace's, as a set
;;   (`techo-sync-facts');
;; - the shell's whole step (`techo-sync--take': its facts, the table,
;;   its effects) goes from the step's state to its next, and where it
;;   does, the record and server fields it leaves are the model's after
;;   the step, field by field, the callback token included
;;   (`techo-create-trace-test-taken');
;; - the trace's own effects, written by `techo-sync-apply-effects' with
;;   the trace's facts, give the model's record after, field by field
;;   (`techo-create-trace-test-fields'): the values alone, on every
;;   step, the shell's step taken or not.
;;
;; A model's request ID is the shell's as it is ("c1"; a probe's fresh
;; "q1" is none, as the shell keeps none); its count of IDs made, N, is
;; the shell's list "c1" to "cN".  A model's mark is an integer, the
;; shell's in 16 hex digits.  The flag (`keeps', `fresh') is the
;; server's fields.  An answer is built as the wire carries it, status,
;; code, headers and a JSON body, so the shell reads it as it reads any
;; (`techo-create-trace-test-answer').  The values the shell expects,
;; a node among them, are built here from the trace's, never by the
;; shell's own readers.  A step leaves out each field that holds the
;; model's default.
;;
;; Two values are compared as far as the shell reads them: a result is
;; a 401, an uncertain review, or some other (`set-result' writes the
;; event); a refusal, its value.  The model's "none" (no node yet) is
;; the shell's `none'; its "404" (the node is gone) is `none' after a
;; read's 404 and `gone' after a lookup that found the ID landed on a
;; node since purged: no fact tells them apart where either can be.  A parent, which the shell's
;; Note value never holds, is kept where the model has one, so the rules
;; that read it are replayed too.
;;
;; Where the shell may differ from the models, an entry of
;; `techo-create-trace-test-exceptions' says so, why, and which slice
;; closes the gap.  Each excuses only the difference its reason names,
;; tested on the step and on what the shell gave; an entry that excuses
;; nothing fails the specs.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-create-trace-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-create-trace-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-create-trace-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-create-trace-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-create-trace-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-create-trace-test-directory)))
(require 'techo-sync-trace-test
         (eval-when-compile (expand-file-name "techo-sync-trace-test.el"
                                              techo-create-trace-test-directory)))

(defvar techo-create-trace-test-file
  (expand-file-name "traces/create.json" techo-create-trace-test-directory)
  "The models' named traces of the create, each step with its values.")

(defconst techo-create-trace-test-id "019ae000-0000-7000-8000-000000000001"
  "The models' Note ID, `NOTE_ID' in `check-note-create.py'.")

(defconst techo-create-trace-test-codes
  '(("201" 201) ("replay" 200) ("read" 200) ("rev" 200) ("found" 200)
    ("412" 412 "precondition_failed") ("restored" 412 "restored")
    ("400" 400 "invalid_request") ("409" 409 "invalid_parent")
    ("413" 413 "payload_too_large") ("404" 404 "not_found")
    ("norev" 404 "not_found") ("unknown" 404 "unknown_request")
    ("401" 401 "unauthorized") ("503" 503 "unavailable")
    ("500" 500 "internal") ("504" 504 "timeout"))
  "Each kind of a model's answer, with its status and code on the wire.
As `CODES' and `answer' in `check-note-create.py' have them.")

(defconst techo-create-trace-test-fields
  '((:id :uid) (:save :local) (:frozen :frozen) (:rid :rid) (:ids :ids)
    (:base :base) (:head :detail) (:tag-ack :tag_ack) (:sends :sends)
    (:may-have-landed :unresolved) (:refused :refused) (:refusal-code :error)
    (:result :result) (:given-up :given_up) (:outcome :outcome)
    (:maker-parent :under) (:stage :stage) (:covered :covered) (:held :held)
    (:bare :bare) (:keeps :keeps) (:fresh :fresh))
  "The values the create's effects write, each (KEY FIELD).
KEY is the shell's, in the Note's record or, for `:keeps' and `:fresh',
the server's fields; FIELD the model's, as a step names it.")

(defconst techo-create-trace-test-taken
  (cons '(:live :live) techo-create-trace-test-fields)
  "The values compared after the shell's whole step, each (KEY FIELD).
Those of `techo-create-trace-test-fields', and the callback token of the
latest send, which no effect writes.  Each is compared as `taken:KEY'.")

;;;; Where the shell may differ

(defun techo-create-trace-test-event-p (step &rest events)
  "Return non-nil when STEP's event is one of EVENTS, names."
  (member (plist-get step :event) events))

(defun techo-create-trace-test-fact-p (step fact)
  "Return non-nil when the model computed FACT, a name, at STEP."
  (seq-contains-p (plist-get step :facts) fact))

(defun techo-create-trace-test-set-aside-by-p (step)
  "Return non-nil when the model's facts at STEP set its answer aside.
Rules 3 and 4, as the export projects `judge_mark': a sync due, a mark
left behind, another mark."
  (seq-some (lambda (fact) (techo-create-trace-test-fact-p step fact))
            '("syncing" "mark-old" "mark-new")))

(defun techo-create-trace-test-parent-only-p (a b)
  "Return non-nil when the model's payloads A and B differ in their parent alone."
  (cl-flet ((bare (payload) (let ((copy (copy-sequence payload)))
                              (cl-remf copy :parent)
                              copy)))
    (and a b (not (equal (plist-get a :parent) (plist-get b :parent)))
         (equal (bare a) (bare b)))))

(defun techo-create-trace-test-facts-but-p (difference removed &optional added)
  "Return non-nil when DIFFERENCE's facts are the model's less REMOVED, with ADDED.
DIFFERENCE is (facts WANT GOT); REMOVED and ADDED are lists of names."
  (equal (nth 2 difference)
         (sort (append added (seq-difference (nth 1 difference) removed)) #'string<)))

(defun techo-create-trace-test-stops-p (difference words)
  "Return non-nil when DIFFERENCE is the shell's whole step stopping, saying WORDS.
DIFFERENCE is (state WANT GOT); WORDS, a regexp."
  (let ((ends (nth 1 (nth 2 difference))))
    (and (eq (car-safe ends) 'stop) (string-match-p words (cadr ends)))))

(defun techo-create-trace-test-ends-in-p (difference state)
  "Return non-nil when DIFFERENCE is the shell's whole step ending in STATE.
DIFFERENCE is (state WANT GOT); STATE, a name."
  (equal (nth 1 (nth 2 difference)) state))

(defun techo-create-trace-test-unwritten-p (difference value)
  "Return non-nil when DIFFERENCE is the shell unable to write VALUE.
DIFFERENCE is (effects WANT GOT); VALUE a symbol, `base' or `outcome'."
  (equal (nth 2 difference) (list :outside (list value))))

(defun techo-create-trace-test-adopts-p (step)
  "Return non-nil when STEP is a head read the models adopt the node on."
  (and (techo-create-trace-test-event-p step "head")
       (techo-create-trace-test-fact-p step "adoptable")))

(defun techo-create-trace-test-reviews-p (difference)
  "Return non-nil when DIFFERENCE is the shell reviewing a head the models adopt.
Its facts lack `adoptable' and nothing else; its step ends in `review'."
  (pcase (car difference)
    ('facts (techo-create-trace-test-facts-but-p difference '("adoptable")))
    ('state (techo-create-trace-test-ends-in-p difference "review"))))

(defconst techo-create-trace-test-exceptions
  `((decide (facts state effects) "M2b"
            "A head read with the outcome known is Decide.  Where the models \
compute `life-changed', `meta-changed', `merge-conflict' or `merge-kept', the \
shell computes `undecided' in their place and stops before the step \
\(`techo-sync--take'); nor can it write the head as the base."
            ,(lambda (step difference)
               (and (techo-create-trace-test-event-p step "head")
                    (techo-create-trace-test-fact-p step "outcome-known")
                    (pcase (car difference)
                      ('facts (techo-create-trace-test-facts-but-p
                               difference '("life-changed" "meta-changed"
                                            "merge-conflict" "merge-kept")
                               '("undecided")))
                      ('state (techo-create-trace-test-stops-p difference "a merge decides it"))
                      ('effects (techo-create-trace-test-unwritten-p difference 'base))))))
    (adopt (state effects) "M2b"
           "A head read outside a hold that adopts a node provably ours \
\(`adoptable': the fallback after a 412, or after a lost 201 on an older \
server) takes the head as the base, which the shell cannot write; where it \
computes `adoptable' too, its step stops there (one-note.md, \"The stops\")."
           ,(lambda (step difference)
              (and (techo-create-trace-test-adopts-p step)
                   (not (techo-create-trace-test-fact-p step "held"))
                   (pcase (car difference)
                     ('state (techo-create-trace-test-stops-p difference "writes (base)"))
                     ('effects (techo-create-trace-test-unwritten-p difference 'base))))))
    (late-answer (state effects) "M2b"
                 "A 201 or a replay that is not our latest request's own live \
answer (an older copy's, a given-up ID's, a review's maker), and that its mark \
does not set aside, gives a base (a 201) or an outcome (a replay) the shell \
cannot write: it stops (one-note.md, \"The stops\").  A landing is read back \
in M2b."
                 ,(lambda (step difference)
                    (let ((value (if (techo-create-trace-test-event-p step "created")
                                     'base
                                   'outcome)))
                      (and (techo-create-trace-test-event-p step "created" "replayed")
                           (not (and (techo-create-trace-test-fact-p step "own")
                                     (techo-create-trace-test-fact-p step "live")))
                           (not (techo-create-trace-test-set-aside-by-p step))
                           (pcase (car difference)
                             ('state (techo-create-trace-test-stops-p
                                      difference (format "writes (%s)" value)))
                             ('effects (techo-create-trace-test-unwritten-p
                                        difference value)))))))
    (revision (facts state effects) "M2b"
              "Reading revision 1 back (`fetching') is M2b's: the shell sends no \
such read, computes no `tags-acknowledged' for its answer and cannot write its \
base."
              ,(lambda (step difference)
                 (and (techo-create-trace-test-event-p step "revision")
                      (pcase (car difference)
                        ('facts (techo-create-trace-test-facts-but-p
                                 difference '("tags-acknowledged")))
                        ('state (techo-create-trace-test-stops-p difference "writes (base)"))
                        ('effects (techo-create-trace-test-unwritten-p difference 'base))))))
    (apply (state effects) "M2b"
           "Applying a merge is M2b's: the shell cannot write its base."
           ,(lambda (step difference)
              (and (techo-create-trace-test-event-p step "apply")
                   (pcase (car difference)
                     ('state (techo-create-trace-test-stops-p difference "writes (base)"))
                     ('effects (techo-create-trace-test-unwritten-p difference 'base))))))
    (recheck (facts state) "M4c"
             "The recheck that leaves a settled review is a review's resolution, \
which the shell never raises: it computes no `base-known' for it, so its step \
reads revision 1 again (`fetching') where the models read the head."
             ,(lambda (step difference)
                (and (techo-create-trace-test-event-p step "recheck")
                     (pcase (car difference)
                       ('facts (techo-create-trace-test-facts-but-p difference '("base-known")))
                       ('state (techo-create-trace-test-ends-in-p difference "fetching"))))))
    (maker-parent (:maker-parent taken:maker-parent) "M3b"
                  "A parent is outside the slice (TECHO_PARENT is refused): the \
shell writes no maker's parent (`write-maker-parent')."
                  ,(lambda (step difference)
                     (and (seq-contains-p (plist-get step :effects) "write-maker-parent")
                          (nth 1 difference) (null (nth 2 difference)))))
    (parent-save (facts state) "M3b"
                 "A save that changes only the parent holds the refused save in \
the shell, whose `techo-sync--holds' compares no parent: no `refused-differs', \
and no row for the save (TECHO_PARENT is outside the slice)."
                 ,(lambda (step difference)
                    (and (techo-create-trace-test-event-p step "save")
                         (techo-create-trace-test-parent-only-p
                          (plist-get (plist-get step :before) :refused)
                          (plist-get (plist-get step :after) :local))
                         (pcase (car difference)
                           ('facts (techo-create-trace-test-facts-but-p
                                    difference '("refused-differs")))
                           ('state (techo-create-trace-test-stops-p difference "has no row"))))))
    (parent-adopt (facts state) "M3b"
                  "The shell adopts a head only at the top level \
\(`techo-sync--create-agrees-p'): for a create under a parent it computes no \
`adoptable' and reviews the node where the models adopt it."
                  ,(lambda (step difference)
                     (and (techo-create-trace-test-adopts-p step)
                          (plist-get (plist-get (plist-get step :before) :frozen) :parent)
                          (techo-create-trace-test-reviews-p difference))))
    (tag-preview (facts state) "M4a"
                 "The shell has no tag preview: it adopts a head only when its \
stored tags are the create's raw ones as a set (`techo-sync--create-agrees-p'), \
so it reviews a node whose tags the server folded (\"Work Space\", stored \
\"work-space\"), which the models prove theirs and adopt."
                 ,(lambda (step difference)
                    (let ((frozen (plist-get (plist-get step :before) :frozen))
                          (node (plist-get (plist-get (plist-get step :answer) :data)
                                           :payload)))
                      (and (techo-create-trace-test-adopts-p step)
                           (not (equal (plist-get frozen :tags) (plist-get node :tags)))
                           (techo-create-trace-test-reviews-p difference)))))
    (task (facts state) "M3c"
          "The shell adopts only a Note: it reviews a Task the models adopt."
          ,(lambda (step difference)
             (and (techo-create-trace-test-adopts-p step)
                  (plist-get (plist-get (plist-get step :before) :frozen) :kind)
                  (techo-create-trace-test-reviews-p difference))))
    (review-result (:result taken:result) "M4c"
                   "A finding of M1d3b: the shell's result is the event that set \
it (`set-result'), never a review's reason, so `uncertain-review', which reads \
`identity' or `unresolved' there, never holds in the shell."
                   ,(lambda (step difference)
                      (and (seq-contains-p (plist-get step :effects) "set-result")
                           (member (plist-get (plist-get (plist-get step :after) :result)
                                              :review)
                                   '("identity" "unresolved"))
                           (memq (nth 1 difference) '(identity unresolved))
                           (eq (nth 2 difference) t))))
    (landed-asked-again (:given-up taken:given-up) "the owner's"
                        "A finding of M1d3b, for the owner: on learning a restore \
the shell clears the outcome and forgets a given-up ID found landed, where the \
models give it back to be asked again under the new mark (M1r4).  A resume \
after a second restore reaches it today."
                        ,(lambda (step difference)
                           (let* ((before (plist-get step :before))
                                  (outcome (plist-get before :outcome)))
                             (and (techo-create-trace-test-event-p step "restore-learned")
                                  outcome (aref outcome 1)
                                  (not (equal (aref outcome 0) (plist-get before :rid)))
                                  (equal (nth 2 difference)
                                         (seq-remove (lambda (g)
                                                       (equal (plist-get g :rid)
                                                              (aref outcome 0)))
                                                     (nth 1 difference)))))))
    (dead-replay-head (:head taken:head) "M3e"
                      "A finding of M1d3b: a replay of a purged node writes the \
shell's head as nil, the replay's node, where the models' \"404\" says the ID is \
dead.  The Note stops there, and nothing reads it before a re-key."
                      ,(lambda (step difference)
                         (and (techo-create-trace-test-event-p step "replayed")
                              (techo-create-trace-test-fact-p step "purged")
                              (eq (nth 1 difference) 'none)
                              (null (nth 2 difference)))))
    (live (taken:live) "none: by design"
          "The shell sets the callback token (`:live') when the request goes \
on the wire (`techo-sync--send-note'), outside the step, and never clears it; \
the models set it at the step that sends and clear it at each answer.  The \
token left behind is never matched again: the wire takes one answer per token \
\(`techo-sync--answered')."
          ,(lambda (step difference)
             (equal (nth 2 difference) (plist-get (plist-get step :before) :live)))))
  "Where the shell may differ from a model's step, and why.
Each entry is (NAME COMPARISONS SLICE REASON PREDICATE).  PREDICATE, a
function of a step as `techo-create-trace-test-steps' returns it and of
a difference at that step, (COMPARISON WANT GOT), says whether it is the
difference REASON names, excused until SLICE closes the gap.  A
comparison is one of COMPARISONS: `event', `unmarked', `set-aside',
`facts', `state', `effects', a key of `techo-create-trace-test-fields'
or `taken:KEY' for a key of `techo-create-trace-test-taken'.  Each of an
entry's comparisons that excuses no difference fails the specs, so none
outlives its gap.")

(defun techo-create-trace-test-excuses-p (exception step difference)
  "Return non-nil when EXCEPTION excuses DIFFERENCE at STEP."
  (and (memq (car difference) (nth 1 exception))
       (funcall (nth 4 exception) step difference)))

;;;; From a model's values to the shell's

(defun techo-create-trace-test-get (values field default)
  "Return FIELD of VALUES, a plist of a model's fields, or DEFAULT.
DEFAULT is the model's value when VALUES leaves FIELD out."
  (if (plist-member values field) (plist-get values field) default))

(defun techo-create-trace-test-props (props)
  "Return the model's PROPS, pairs of strings, as the shell's alist."
  (mapcar (lambda (pair) (cons (intern (aref pair 0)) (aref pair 1))) props))

(defun techo-create-trace-test-save (payload)
  "Return the shell's Note value for PAYLOAD, a model's payload; nil for none.
The model's tags left out of a save (None) are the shell's `:keep'.  A
parent the shell's Note value never holds (TECHO_PARENT is outside the
slice); where the model has one it is `:parent', so the shell's rules
that read one are held too."
  (when payload
    (cl-flet ((get (field default)
                (techo-create-trace-test-get payload field default)))
      (append (list :id techo-create-trace-test-id :kind (get :kind "note")
                    :title (get :title "Studio") :body (get :body "A")
                    :content-type (get :content_type "text/org")
                    :tags (if (plist-member payload :tags)
                              (or (plist-get payload :tags) :keep)
                            [])
                    :props (techo-create-trace-test-props (get :props [])))
              (and (get :parent nil) (list :parent (get :parent nil)))))))

(defun techo-create-trace-test-node-json (node)
  "Return NODE, a model's node, as the server's JSON object, to serialize."
  (let ((payload (plist-get node :payload)))
    (cl-flet ((get (field default)
                (techo-create-trace-test-get payload field default)))
      `((id . ,techo-create-trace-test-id) (kind . ,(get :kind "note"))
        (state . ,(techo-create-trace-test-get node :state "active"))
        (parent . ,(or (get :parent nil) :null))
        (title . ,(get :title "Studio")) (body . ,(or (get :body "A") :null))
        (content_type . ,(get :content_type "text/org"))
        (props . ,(or (techo-create-trace-test-props (get :props []))
                      (make-hash-table)))
        (tags . ,(or (get :tags []) []))
        (revision . ,(techo-create-trace-test-get node :revision 1))))))

(defun techo-create-trace-test-text (json)
  "Return JSON serialized, as an answer's body."
  (decode-coding-string (json-serialize json) 'utf-8))

(defun techo-create-trace-test-node (node)
  "Return NODE, a model's node, as the shell has a node once read.
Built here from the trace's values, in the order of the shell's
`techo-sync--node', never by it: a body not shown is nil, props an
alist, tags a vector; the guide's `snapshot' and `updated', which the
models do not keep, nil."
  (when node
    (let ((payload (plist-get node :payload)))
      (cl-flet ((get (field default)
                  (techo-create-trace-test-get payload field default)))
        (list :id techo-create-trace-test-id :kind (get :kind "note")
              :state (techo-create-trace-test-get node :state "active")
              :parent (get :parent nil) :title (get :title "Studio")
              :body (get :body "A") :content-type (get :content_type "text/org")
              :props (techo-create-trace-test-props (get :props []))
              :tags (or (get :tags []) [])
              :revision (techo-create-trace-test-get node :revision 1)
              :snapshot nil :updated nil)))))

(defun techo-create-trace-test-code (kind)
  "Return the shell's refusal code for a model's answer of KIND.
The code its body carries, or its status when it carries none."
  (and kind
       (let ((wire (cdr (assoc kind techo-create-trace-test-codes))))
         (or (cadr wire) (car wire)))))

(defun techo-create-trace-test-result (result)
  "Return the shell's result for the model's RESULT.
A review is its reason, a stall its cause (\"401\" the shell's
`unauthorized'), a merge's outcome `merged'."
  (cond ((null result) nil)
        ((equal result "401") 'unauthorized)
        ((stringp result) (intern result))
        ((plist-member result :review) (intern (plist-get result :review)))
        (t 'merged)))

(defun techo-create-trace-test-head (detail &optional event)
  "Return the shell's head for the model's DETAIL, written at EVENT, a name.
\"none\", no node yet, is `none'.  \"404\", the node gone, is `none'
after a read's 404 and `gone' after a lookup that found its ID landed
on a node since purged (EVENT \"found\").  A node, as the shell keeps
one."
  (cond ((null detail) nil)
        ((equal detail "none") 'none)
        ((equal detail "404") (if (equal event "found") 'gone 'none))
        (t (techo-create-trace-test-node detail))))

(defun techo-create-trace-test-given-up (given-up)
  "Return the shell's given-up IDs for the model's GIVEN-UP.
Each model entry is (ID PARENT COVERED LANDED); LANDED is null, 1, or
\"unknown\" (the shell's `unknown').  The shell keeps no parent."
  (mapcar (lambda (g)
            (let ((landed (aref g 3)))
              (list :rid (aref g 0) :if-match nil :covered (aref g 2)
                    :landed (if (stringp landed) (intern landed) landed))))
          given-up))

(defun techo-create-trace-test-record (values &optional event)
  "Return the shell's create record for VALUES, a step's `before' or `after'.
VALUES is a plist of the model's fields, each left out when it holds
the model's default.  EVENT, the step's for an `after', says how the
head was learnt (`techo-create-trace-test-head')."
  (cl-flet ((get (field &optional default)
              (techo-create-trace-test-get values field default)))
    (let ((refused (get :refused)) (outcome (get :outcome))
          (tag-ack (get :tag_ack)))
      (list :id (get :uid) :machine 'create :state (intern (get :phase "empty"))
            :save (techo-create-trace-test-save (get :local))
            :frozen (techo-create-trace-test-save (get :frozen))
            :rid (get :rid)
            :ids (cl-loop for n from 1 to (get :ids 0) collect (format "c%d" n))
            :base (techo-create-trace-test-node (get :base))
            :head (techo-create-trace-test-head (get :detail) event)
            :live (get :live)
            :tag-ack (and tag-ack (cons (aref tag-ack 0) (aref tag-ack 1)))
            :sends (get :sends 0) :may-have-landed (get :unresolved)
            :refused (and refused
                          (list :value (techo-create-trace-test-save refused)))
            :refusal-code (techo-create-trace-test-code (get :error))
            :result (techo-create-trace-test-result (get :result))
            :given-up (techo-create-trace-test-given-up (get :given_up []))
            :outcome (and outcome
                          (cons (aref outcome 0) (or (aref outcome 1) 'never)))
            :maker-parent (get :under)
            :stage (and (get :stage) (intern (get :stage)))
            :covered (get :covered) :held (get :held) :bare (get :bare)))))

(defun techo-create-trace-test-server (values)
  "Return the server's fields for VALUES, a step's `before' or `after'.
The flag the model keeps on its client, as the shell keeps it per
server: whether this server keeps the contract, and whether nothing has
been sent to it yet."
  (list :keeps (techo-create-trace-test-get values :keeps t)
        :fresh (techo-create-trace-test-get values :fresh nil)))

(defun techo-create-trace-test-answer (data)
  "Return the answer DATA describes, as a transport gives it to the shell.
DATA is a step's `answer': the model's message.  Its kind gives the
status and the code; a replay says so in `Techo-Replayed'; an echo
carries its request ID back; its mark is `Techo-Mark'.  A node is the
body; a replay's or a lookup's data, its revision and the node."
  (let* ((kind (plist-get data :kind))
         (wire (or (cdr (assoc kind techo-create-trace-test-codes))
                   (error "No answer of the model's is a %s" kind)))
         (node (plist-get data :data))
         (mark (plist-get data :mark)))
    (list :status (car wire)
          :headers (append
                    (and (plist-get data :echo)
                         (list (cons "techo-request-id" (plist-get data :rid))))
                    (and mark (list (cons "techo-mark"
                                          (techo-sync-trace-test-mark mark))))
                    (and (equal kind "replay")
                         (list (cons "techo-replayed" "true"))))
          :body (techo-create-trace-test-text
                 (cond ((member kind '("201" "read" "rev"))
                        (techo-create-trace-test-node-json node))
                       ((member kind '("replay" "found"))
                        `((revision . ,(aref node 0))
                          (node . ,(if (aref node 1)
                                       (techo-create-trace-test-node-json
                                        (aref node 1))
                                     :null))))
                       ((cadr wire) `((code . ,(cadr wire))))
                       (t (make-hash-table)))))))

(defun techo-create-trace-test-sent (data record)
  "Return the request ID the shell sent with the request DATA answers.
A create's, or the ID a lookup asked; a probe asks a fresh ID the
shell keeps none of (the model's \"q1\"), and a read names none.  A
lookup's answer a spec made by hand names no ID: the shell's is the one
it asks RECORD's next (`techo-sync--asking'), as the model's is."
  (let ((rid (plist-get data :rid)))
    (cond ((null rid)
           (and (eq (techo-create-trace-test-kind data) 'lookup)
                (techo-sync--asking record)))
          ((not (string-prefix-p "q" rid)) rid))))

(defun techo-create-trace-test-kind (data)
  "Return the kind of the shell's request the answer DATA is to, or nil.
A lookup or a probe for a lookup's own answers and a 404 that names
an ID; a read of the node for a read's and a 404 that names none; a
create for the rest.  A fault or a 401 to any request is the same
event to every kind.  A read of a revision is no request of the
shell's (M2b): nil.  So is no answer."
  (let ((kind (plist-get data :kind)))
    (cond ((or (null kind) (member kind '("rev" "norev"))) nil)
          ((member kind '("found" "unknown")) 'lookup)
          ((equal kind "404") (if (plist-get data :rid) 'lookup 'get))
          ((equal kind "read") 'get)
          (t 'create))))

(defun techo-create-trace-test-steps ()
  "Return every step of the create's named traces, each a plist.
A step is as the trace file has it, with its trace's name (`:trace')
and its place in that trace (`:index', from 1, restore entries
counted, as `techo-machine-test-replay' reports a step).  Restore
entries are left out: each step starts from its own record.  No step
may take another Note's answer: the shell hands each Note only its
own, so such a step would need a replay of two records."
  (let* ((data (with-temp-buffer
                 (insert-file-contents techo-create-trace-test-file)
                 (json-parse-buffer :object-type 'plist :array-type 'array
                                    :null-object nil :false-object nil)))
         (steps (cl-loop for trace across (plist-get data :traces)
                         append (cl-loop for step across (plist-get trace :steps)
                                         for index from 1
                                         unless (plist-member step :restore)
                                         collect (append (list :trace (plist-get trace :name)
                                                               :index index)
                                                         step)))))
    (should (equal (plist-get data :machine) "create"))
    (should-not (seq-find (lambda (step) (plist-get (plist-get step :answer) :other)) steps))
    steps))

;;;; The shell on one step

(defun techo-create-trace-test-context (step)
  "Return the shell's context for STEP's event: its data and the sync record.
A save's value is the save the step made (the model's latest save
after it); a dispatch's new request ID, the model's next; an answer's,
the answer, its token and the request ID it was sent with; a lost
answer's, the transport's error."
  (let* ((before (plist-get step :before)) (data (plist-get step :answer))
         (sync (techo-sync-trace-test-record before)))
    (append
     (pcase (plist-get step :event)
       ((or "capture" "save")
        (list :value (techo-create-trace-test-save
                      (plist-get (plist-get step :after) :local))))
       ("dispatch"
        (list :rid-new (format "c%d" (1+ (techo-create-trace-test-get
                                          before :ids 0)))))
       ("restart" (list :answer '(:error restart)))
       (_ (and data
               (list :answer (techo-create-trace-test-answer data)
                     :token (plist-get data :token)
                     :rid-sent (techo-create-trace-test-sent
                                data (techo-create-trace-test-record before))
                     :kind (techo-create-trace-test-kind data)))))
     (list :sync sync))))

(defun techo-create-trace-test-event (step)
  "Return the shell's event for STEP's answer, as a symbol; nil for none."
  (let* ((data (plist-get step :answer))
         (kind (and data (techo-create-trace-test-kind data))))
    (and kind
         (techo-sync-answer-event 'create kind
                                  (techo-create-trace-test-answer data)))))

(defun techo-create-trace-test-after (step)
  "Return the shell's record and server fields after STEP, as (RECORD SERVER).
The trace's own effects, written with the trace's facts.  When the
shell cannot write them, return (:outside DATA), DATA the signal's."
  (let ((before (plist-get step :before)))
    (condition-case problem
        (let ((written (techo-sync-apply-effects
                        (techo-create-trace-test-record before)
                        (techo-create-trace-test-server before)
                        (mapcar #'intern (plist-get step :effects))
                        (append (list :event (intern (plist-get step :event))
                                      :state (intern (plist-get step :state))
                                      :facts (mapcar #'intern (plist-get step :facts)))
                                (techo-create-trace-test-context step)))))
          (list (nth 0 written) (nth 1 written)))
      (techo-sync-outside-slice (list :outside (cdr problem))))))

(defun techo-create-trace-test-take (step)
  "Return the shell's whole step on STEP, as (ENDS RECORD SERVER).
ENDS is the name of the state it ends in, or (stop WHY) when
`techo-sync--take' stops; RECORD and SERVER, what it leaves, or nil
when it stops."
  (let* ((before (plist-get step :before))
         (taken (techo-sync--take (techo-create-trace-test-record before)
                                  (techo-create-trace-test-server before)
                                  (intern (plist-get step :event))
                                  (techo-create-trace-test-context step))))
    (if (plist-get taken :stop)
        (list (list 'stop (plist-get taken :stop)) nil nil)
      (list (symbol-name (plist-get taken :next))
            (plist-get taken :record) (plist-get taken :server)))))

(defun techo-create-trace-test-value (key record server)
  "Return the value of KEY in RECORD, or in SERVER for the flag, to compare.
A refusal's value only: the request ID the shell keeps with it is its
own.  A result as far as the shell reads one: a 401 (`unauthorized'),
an uncertain review (`identity', `unresolved'), or some other (t)."
  (let ((value (plist-get (if (memq key '(:keeps :fresh)) server record) key)))
    (pcase key
      (:refused (plist-get value :value))
      (:result (if (memq value '(nil unauthorized identity unresolved)) value t))
      (_ value))))

(defun techo-create-trace-test-compare (step)
  "Return where the shell differs from the model at STEP.
Each difference is (COMPARISON WANT GOT), WANT the model's and GOT the
shell's; COMPARISON is `event', `unmarked', `set-aside', `facts',
`state', `effects', a key of the create's record (the trace's effects
written) or `taken:KEY' (the shell's whole step taken, where it ends
where the model's does).  `unmarked' is the answer's sign of a restore
with no mark to read (`techo-sync-unmarked-restored-p'); `set-aside',
whether its mark sets it aside (`techo-sync-set-aside-p')."
  (let* ((before (plist-get step :before)) (after (plist-get step :after))
         (event (plist-get step :event))
         (differences nil))
    (cl-flet ((compare (comparison want got)
                (unless (equal want got)
                  (push (list comparison want got) differences))))
      (when (techo-create-trace-test-kind (plist-get step :answer))
        (let ((got (techo-create-trace-test-event step)))
          (compare 'event event (and got (symbol-name got)))))
      (when (plist-get step :answer)
        (compare 'unmarked (plist-get (plist-get step :answer) :unmarked)
                 (and (techo-sync-unmarked-restored-p
                       (techo-create-trace-test-record before)
                       (techo-sync-trace-test-record before)
                       (plist-get (techo-create-trace-test-context step) :answer)
                       (intern event))
                      t))
        (compare 'set-aside (and (techo-create-trace-test-set-aside-by-p step) t)
                 (and (techo-sync-set-aside-p (techo-sync-trace-test-record before)
                                              (plist-get (techo-create-trace-test-context step)
                                                         :answer)
                                              (intern event))
                      t)))
      (compare 'facts (sort (append (plist-get step :facts) nil) #'string<)
               (sort (mapcar #'symbol-name
                             (techo-sync-facts (techo-create-trace-test-record before)
                                               (techo-create-trace-test-server before)
                                               (intern event)
                                               (techo-create-trace-test-context step)))
                     #'string<))
      (let ((want (techo-create-trace-test-record after event))
            (server (techo-create-trace-test-server after))
            (taken (techo-create-trace-test-take step))
            (got (techo-create-trace-test-after step)))
        (compare 'state (list (plist-get step :state) (plist-get step :next))
                 (list (symbol-name (plist-get (techo-create-trace-test-record before)
                                               :state))
                       (car taken)))
        (when (equal (car taken) (plist-get step :next))
          (dolist (field techo-create-trace-test-taken)
            (let ((key (car field)))
              (compare (intern (concat "taken" (symbol-name key)))
                       (techo-create-trace-test-value key want server)
                       (techo-create-trace-test-value key (nth 1 taken) (nth 2 taken))))))
        (if (eq (car got) :outside)
            (compare 'effects 'written got)
          (dolist (field techo-create-trace-test-fields)
            (let ((key (car field)))
              (compare key (techo-create-trace-test-value key want server)
                       (techo-create-trace-test-value key (nth 0 got) (nth 1 got))))))))
    (nreverse differences)))

;;;; Every step

(defun techo-create-trace-test-replay ()
  "Replay every step; return (REPLAYED DIFFERENCES STALE).
REPLAYED are the steps replayed.  DIFFERENCES are those no exception
excuses, each (TRACE INDEX EVENT COMPARISON WANT GOT).  STALE are the
exceptions' comparisons that excused no difference, each (NAME .
COMPARISON)."
  (let ((steps (techo-create-trace-test-steps)) (differences nil) (used nil))
    (dolist (step steps)
      (dolist (difference (techo-create-trace-test-compare step))
        (let ((excuse (seq-find (lambda (exception)
                                  (techo-create-trace-test-excuses-p exception step difference))
                                techo-create-trace-test-exceptions)))
          (if excuse
              (cl-pushnew (cons (car excuse) (car difference)) used :test #'equal)
            (push (append (list (plist-get step :trace) (plist-get step :index)
                                (plist-get step :event))
                          difference)
                  differences)))))
    (list steps (nreverse differences)
          (cl-loop for exception in techo-create-trace-test-exceptions
                   append (cl-loop for comparison in (nth 1 exception)
                                   for pair = (cons (car exception) comparison)
                                   unless (member pair used) collect pair)))))

(defun techo-create-trace-test-describe (difference)
  "Return DIFFERENCE, as `techo-create-trace-test-replay' gives it, in words."
  (pcase-let ((`(,trace ,index ,event ,comparison ,want ,got) difference))
    (format "%s, step %d (%s): %s is %S in the model, %S in the shell"
            trace index event comparison want got)))

(defun techo-create-trace-test-check (events comparisons)
  "Fail unless the shell agrees with each step of EVENTS in COMPARISONS.
EVENTS is a list of event names.  A difference an exception excuses is
no failure; an exception for COMPARISONS that excused none is one, and
so is a replay with no step of EVENTS.  A failure shows how many
differences there are and the first five."
  (pcase-let ((`(,steps ,differences ,stale) (techo-create-trace-test-replay)))
    (should (seq-some (lambda (step) (member (plist-get step :event) events)) steps))
    (let ((ours (seq-filter (lambda (d) (and (member (nth 2 d) events)
                                             (memq (nth 3 d) comparisons)))
                            differences)))
      (should (equal (and ours (cons (length ours)
                                     (mapcar #'techo-create-trace-test-describe
                                             (seq-take ours 5))))
                     nil)))
    (should-not (seq-filter (lambda (s) (memq (cdr s) comparisons)) stale))))

(defconst techo-create-trace-test-answers
  '("created" "replayed" "precondition-failed" "restored" "refused"
    "too-large" "fault" "unauthorized" "not-found" "head" "revision"
    "found" "not-so-far")
  "The events of an answer to the Note's own request.")

(defconst techo-create-trace-test-events
  (append '("capture" "save" "dispatch" "restart" "resume" "retry" "recheck"
            "apply" "flag-set" "restore-learned")
          techo-create-trace-test-answers)
  "Every event of the create machine.")

(ert-deftest techo-create-trace-test-answer-events ()
  "The shell's event for each answer of the traces is the model's."
  (techo-create-trace-test-check techo-create-trace-test-answers '(event)))

(ert-deftest techo-create-trace-test-unmarked ()
  "An answer's sign of a restore with no mark to read is the model's."
  (techo-create-trace-test-check techo-create-trace-test-answers '(unmarked)))

(ert-deftest techo-create-trace-test-set-aside ()
  "Whether an answer's mark sets it aside is the model's."
  (techo-create-trace-test-check techo-create-trace-test-answers '(set-aside)))

(ert-deftest techo-create-trace-test-answer-facts ()
  "An answer's facts for the create are the model's, at every step."
  (techo-create-trace-test-check techo-create-trace-test-answers '(facts)))

(ert-deftest techo-create-trace-test-dispatch-facts ()
  "The facts of a send falling due, or of a lost answer, are the model's."
  (techo-create-trace-test-check '("dispatch" "restart") '(facts)))

(ert-deftest techo-create-trace-test-other-facts ()
  "The facts of a save, a resume, a restore learnt and the rest are the model's."
  (techo-create-trace-test-check (seq-difference techo-create-trace-test-events
                                                 (cons "dispatch"
                                                       (cons "restart"
                                                             techo-create-trace-test-answers)))
                                 '(facts)))

(ert-deftest techo-create-trace-test-states ()
  "The shell's whole step goes from each step's state to its next."
  (techo-create-trace-test-check techo-create-trace-test-events '(state)))

(ert-deftest techo-create-trace-test-step-records ()
  "The record the shell's whole step leaves is the model's after the step."
  (techo-create-trace-test-check techo-create-trace-test-events
                                 (mapcar (lambda (field)
                                           (intern (concat "taken" (symbol-name (car field)))))
                                         techo-create-trace-test-taken)))

(ert-deftest techo-create-trace-test-values ()
  "The trace's effects, written by the shell, give the model's values after."
  (techo-create-trace-test-check techo-create-trace-test-events
                                 (cons 'effects (mapcar #'car techo-create-trace-test-fields))))

(provide 'techo-create-trace-test)

;;; techo-create-trace-test.el ends here
