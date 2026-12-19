;;; techo-upload-trace-test.el --- The shell's upload held to the models' traces -*- lexical-binding: t; -*-

;;; Commentary:

;; Every step of the models' named traces of the upload machine
;; (test/traces/upload.json, written by `.plans/machine_traces.py')
;; replayed through the shell's own pure functions, as
;; `techo-create-trace-test.el' replays the create's.
;;
;; Each step starts from the model's own record before it, not from the
;; step before: the shell's upload record and the sync record are built
;; from the step's `before', and the event's data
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
;;   does, the record it leaves is the model's after
;;   the step, field by field, the callback token included
;;   (`techo-upload-trace-test-taken');
;; - the trace's own effects, written by `techo-sync-apply-effects' with
;;   the trace's facts, give the model's record after, field by field
;;   (`techo-upload-trace-test-fields'): the values alone, on every
;;   step, the shell's step taken or not.
;;
;; The model's latest save (its text, title and tags) is the shell's
;; Note value; tags it leaves out (None) are the shell's `:keep'.  A
;; version is a node as the shell keeps one once read; a frozen request
;; (`attempt'), the shell's attempt: its save, request ID, `If-Match',
;; mark and the node as it was.  The model's count of IDs made, N, is the
;; shell's list "r1" to "rN"; a mark, an integer, the shell's in 16 hex
;; digits; the head a recovery decides against (`conflict'), the shell's
;; `:head'.  The shell's agreement (`:agreed'), which the model does not keep, is the
;; base's text, title and tags, the raw ones an acknowledgment of the
;; base's stored tags names (`techo-upload-trace-test-agreed'); it is
;; read, never compared.  An answer is built as the wire carries it,
;; status, code, headers and a JSON body, so the shell reads it as it
;; reads any (`techo-upload-trace-test-answer'); an echo carries the
;; request ID the shell sent, the frozen request's where the model's
;; message names none.  The values the shell expects are built here from
;; the trace's, never by the shell's own readers.  A step leaves out
;; each field that holds the model's default.
;;
;; A result is compared as far as the shell reads one: a 401, or some
;; other (`set-result' writes the event).  A
;; request's own generation, which the shell does not keep, is not
;; compared.
;;
;; Where the shell may differ from the models, an entry of
;; `techo-upload-trace-test-exceptions' says so, why, and which slice
;; closes the gap; where it differs in code it runs today, an entry of
;; `techo-upload-trace-test-findings' says so, reported for a decision.
;; Each excuses only the difference its reason names, tested on the step
;; and on what the shell gave; an entry that excuses nothing fails the
;; specs.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-upload-trace-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-upload-trace-test-directory)))
(require 'techo-sync-trace-test
         (eval-when-compile (expand-file-name "techo-sync-trace-test.el"
                                              techo-upload-trace-test-directory)))

(defvar techo-upload-trace-test-file
  (expand-file-name "traces/upload.json" techo-upload-trace-test-directory)
  "The models' named traces of the upload, each step with its values.")

(defconst techo-upload-trace-test-id "019ae000-0000-7000-8000-000000000002"
  "The Note's ID: the upload model names none.")

(defconst techo-upload-trace-test-initial '(:revision 7 :text "original" :tags ["work"])
  "The model's first version, `INITIAL' in `check-note-upload.py'.
The default of its client's base and of a request's tags.")

(defconst techo-upload-trace-test-codes
  '(("ok" 200) ("replay" 200) ("read" 200) ("rev" 200) ("found" 200)
    ("stale" 412 "precondition_failed") ("restored" 412 "restored")
    ("400" 400 "invalid_request") ("409" 409 "kind_fixed")
    ("wrong_state" 409 "wrong_state") ("413" 413 "payload_too_large")
    ("reused" 409 "request_id_reused") ("404" 404 "not_found")
    ("norev" 404 "not_found") ("unknown" 404 "unknown_request")
    ("401" 401 "unauthorized") ("503" 503 "unavailable")
    ("500" 500 "internal") ("504" 504 "timeout"))
  "Each kind of a model's answer, with its status and code on the wire.
As `CODES' and `answer' in `check-note-upload.py' have them.")

(defconst techo-upload-trace-test-fields
  '((:save :local) (:generation :generation) (:base :base) (:attempt :attempt)
    (:head :conflict) (:tag-ack :tag_ack) (:sends :sends)
    (:may-have-landed :unresolved) (:refused :refused) (:refusal-code :error)
    (:result :result) (:ids :ids) (:outcome :outcome) (:stage :stage)
    (:given-up :given_up) (:kept :kept) (:base-mark :mark) (:held :held))
  "The values the upload's effects write, each (KEY FIELD).
KEY is the shell's, in the Note's record; FIELD the model's, as a step
names it (`:save' is the model's `local', `title' and `tags').")

(defconst techo-upload-trace-test-taken
  (cons '(:live :token) techo-upload-trace-test-fields)
  "The values compared after the shell's whole step, each (KEY FIELD).
Those of `techo-upload-trace-test-fields', and the callback token of
the latest send, which no effect writes.  Each is compared as
`taken:KEY'.")

;;;; Where the shell may differ

(defun techo-upload-trace-test-event-p (step &rest events)
  "Return non-nil when STEP's event is one of EVENTS, names."
  (member (plist-get step :event) events))

(defun techo-upload-trace-test-fact-p (step fact)
  "Return non-nil when the model computed FACT, a name, at STEP."
  (seq-contains-p (plist-get step :facts) fact))

(defun techo-upload-trace-test-sends-p (step)
  "Return non-nil when STEP's effects send a request."
  (seq-some (lambda (effect) (string-prefix-p "send-" effect)) (plist-get step :effects)))

(defun techo-upload-trace-test-facts-but-p (difference removed &optional added)
  "Return non-nil when DIFFERENCE's facts are the model's less REMOVED, with ADDED.
DIFFERENCE is (facts WANT GOT); REMOVED and ADDED are lists of names.
Some of REMOVED must be the model's, or ADDED must be given."
  (and (or added (seq-intersection (nth 1 difference) removed))
       (equal (nth 2 difference)
              (sort (append added (seq-difference (nth 1 difference) removed))
                    #'string<))))

(defun techo-upload-trace-test-stops-p (difference words)
  "Return non-nil when DIFFERENCE is the shell's whole step stopping, saying WORDS.
DIFFERENCE is (state WANT GOT); WORDS, a regexp."
  (let ((ends (nth 1 (nth 2 difference))))
    (and (eq (car-safe ends) 'stop) (string-match-p words (cadr ends)))))

(defun techo-upload-trace-test-ends-in-p (difference state)
  "Return non-nil when DIFFERENCE is the shell's whole step ending in STATE.
DIFFERENCE is (state WANT GOT); STATE, a name."
  (equal (nth 1 (nth 2 difference)) state))

(defun techo-upload-trace-test-unwritten-p (difference &rest values)
  "Return non-nil when DIFFERENCE is the shell unable to write one of VALUES.
DIFFERENCE is (effects WANT GOT); each of VALUES is what the shell's
signal names: a value, or the event's data it lacks."
  (seq-some (lambda (value) (equal (nth 2 difference) (list :outside (list value))))
            values))

(defun techo-upload-trace-test-writes-p (difference &rest values)
  "Return non-nil when DIFFERENCE is the shell's step stopping on one of VALUES.
DIFFERENCE is (state WANT GOT): the step the table picked writes one
of VALUES, which the shell cannot compute (`techo-sync--take')."
  (seq-some (lambda (value)
              (techo-upload-trace-test-stops-p
               difference (regexp-quote (format "writes (%s)" value))))
            values))

(defun techo-upload-trace-test-own-live-p (step)
  "Return non-nil when STEP's answer is our latest request's own live answer."
  (and (techo-upload-trace-test-fact-p step "own")
       (techo-upload-trace-test-fact-p step "live")))

(defconst techo-upload-trace-test-exceptions
  `((restored-review (facts state) "none: the owner's decision 3"
                     "After a restore, a hold that reaches Decide is for a person: the \
shell never merges it (the owner's decision 3, 2026-12-15).  Where the models \
judge the head, from the node the held request was made from or from a given-up \
write of ours read back, the shell computes `merge-conflict' in place of \
`life-changed', `merge-kept' or `merge-changes' (`techo-sync--decision'): the \
held request's own lookup takes the table's review, `restored'; a held head \
after a landing, which this slice never reads back, has no row and stops."
                     ,(lambda (step difference)
                        (and (techo-upload-trace-test-get (plist-get step :before) :held nil)
                             (techo-upload-trace-test-fact-p step "given-up-none")
                             (not (techo-upload-trace-test-fact-p step "as-it-was"))
                             (pcase (car difference)
                               ('facts (techo-upload-trace-test-facts-but-p
                                        difference '("life-changed" "merge-kept" "merge-changes"
                                                     "refusal-stands")
                                        '("merge-conflict")))
                               ('state (or (techo-upload-trace-test-ends-in-p difference "review")
                                           (techo-upload-trace-test-stops-p
                                            difference "has no row")))))))
    (rebase (facts state) "none: by design"
            "The queue's rebase replaces 0c's hand-off for the state (operations.md \
D, the owner's decision 4, slice M3a4): after a final 412 a head in another state \
under the same parent is decided as any other, its state taken \
\(`techo-sync-decide', `techo-queue-rebase'), where the upload model hands it off.  \
A head under another parent still hands off, till a Note file shows its parent \
\(M3b)."
            ,(lambda (step difference)
               (let* ((head-p (techo-upload-trace-test-event-p step "head"))
                      (record (techo-upload-trace-test-record (plist-get step :before)))
                      (context (and head-p (techo-upload-trace-test-context step)))
                      (head (techo-sync--answer-node
                             'head (techo-sync--json (plist-get context :answer))))
                      (fact (and head-p (plist-get (techo-sync--decision record 'head context)
                                                   :fact))))
                 (and head-p
                      (techo-upload-trace-test-fact-p step "life-changed")
                      (equal (plist-get step :next) "handoff")
                      (equal (plist-get head :parent) (plist-get (plist-get record :base) :parent))
                      (not (equal (plist-get head :state)
                                  (plist-get (plist-get record :base) :state)))
                      (memq fact '(merge-kept merge-changes merge-conflict))
                      (pcase (car difference)
                        ('facts (techo-upload-trace-test-facts-but-p
                                 difference '("life-changed") (list (symbol-name fact))))
                        ('state (not (techo-upload-trace-test-ends-in-p
                                      difference "handoff"))))))))
    (tags-merged (facts state) "M4a"
                 "Tags changed on both sides are for a person to decide until M4a (the \
owner's decision 5, 2026-12-15): where the models merge them as sets, or prove by \
their preview that a raw word is stored as the head's, the shell's Decide reviews \
them (`merge-conflict', reason `tags').  It proves a raw word's stored form only by \
an acknowledgment: a needless review, never a loss."
                 ,(lambda (step difference)
                    (let ((record (techo-upload-trace-test-record (plist-get step :before))))
                      (and (techo-upload-trace-test-event-p step "head")
                           (eq (plist-get (techo-sync--decision
                                           record 'head (techo-upload-trace-test-context step))
                                          :reason)
                               'tags)
                           (pcase (car difference)
                             ('facts (techo-upload-trace-test-facts-but-p
                                      difference '("merge-changes" "merge-kept")
                                      '("merge-conflict")))
                             ('state (techo-upload-trace-test-ends-in-p
                                      difference "review")))))))
    (tags-raw (:save taken:save) "M4a"
              "An apply writes the save's raw tags where the save alone changed them; \
the models write the stored form their preview proves.  The merged request sends \
the raw ones, and the server stores them so; writing the stored form back into \
the file is M4a's (`canonical-write')."
              ,(lambda (step difference)
                 (let ((want (nth 1 difference)) (got (nth 2 difference))
                       (before (techo-upload-trace-test-record (plist-get step :before))))
                   (and (techo-upload-trace-test-event-p step "apply")
                        (equal (plist-get got :tags) (plist-get (plist-get before :save) :tags))
                        (not (equal (plist-get want :tags) (plist-get got :tags)))
                        (equal (plist-put (copy-sequence want) :tags nil)
                               (plist-put (copy-sequence got) :tags nil))))))
    (late-answer (state effects) "M3b"
                 "A 200 or a replay that is not our latest request's own live \
answer (an older copy's, a given-up ID's), that its mark does not set aside and that names a node, gives a base, an outcome, given-up IDs or \
an acknowledgment the shell cannot write: it stops (one-note.md, \"The \
stops\").  Learning a landing is M3b's (the owner's decision 8, \
2026-12-18)."
                 ,(lambda (step difference)
                    (and (techo-upload-trace-test-event-p step "applied" "replayed")
                         (not (techo-upload-trace-test-own-live-p step))
                         (not (techo-upload-trace-test-set-aside-by-p step))
                         (not (techo-upload-trace-test-fact-p step "purged"))
                         (not (equal (plist-get step :next) "fetching"))
                         (pcase (car difference)
                           ('state (techo-upload-trace-test-writes-p
                                    difference 'base 'outcome 'given-up 'tag-ack))
                           ('effects (techo-upload-trace-test-unwritten-p
                                      difference 'base 'outcome 'given-up 'tag-ack))))))
    (landing (facts state effects) "M3b"
             "A landing to read back (`fetching'): a given-up ID found landed by \
a head read or a resume's settle, a refusal whose rest or a replay at rest \
recovers a given-up write, a 200 for the ID being looked up.  Its outcome, or \
the recovered request, is a value the shell cannot write: no request ID went \
with a head read or a resume, and a recovered request is no new freeze.  It \
stops.  A given-up ID's 200 while looking computes no `given-up-landed' for the \
ID it marks, so no row takes it, and its outcome is not our own."
             ,(lambda (step difference)
                (let ((looking (and (techo-upload-trace-test-event-p step "applied")
                                    (equal (plist-get step :state) "looking")
                                    (techo-upload-trace-test-fact-p step "given-up"))))
                  (and (equal (plist-get step :next) "fetching")
                       (or looking
                           (techo-upload-trace-test-event-p step "head" "resume" "refused")
                           (and (techo-upload-trace-test-event-p step "replayed")
                                (equal (plist-get step :state) "refused")))
                       (pcase (car difference)
                         ('facts (and looking (techo-upload-trace-test-facts-but-p
                                               difference '("given-up-landed"))))
                         ('state (if looking
                                     (techo-upload-trace-test-stops-p difference "has no row")
                                   (techo-upload-trace-test-writes-p
                                    difference :rid-sent :rid-new)))
                         ('effects (if looking
                                       (techo-upload-trace-test-unwritten-p difference 'outcome)
                                     (techo-upload-trace-test-unwritten-p
                                      difference :rid-sent :rid-new))))))))
    (purged-replay (state effects) "M3e"
                   "A replay of a purged node makes the ID dead with its outcome, \
which the shell cannot write: `techo-sync--outcome' takes a replay's only with \
`own', which no model computes once the node is purged.  It stops where the \
models go `dead'; a purge is M3e's."
                   ,(lambda (step difference)
                      (and (techo-upload-trace-test-event-p step "replayed")
                           (techo-upload-trace-test-fact-p step "purged")
                           (equal (plist-get step :next) "dead")
                           (pcase (car difference)
                             ('state (techo-upload-trace-test-writes-p difference 'outcome))
                             ('effects (techo-upload-trace-test-unwritten-p
                                        difference 'outcome))))))
    (revision (facts state effects) "M3b"
              "Reading our write's copy back (`fetching') is M3b's: the shell \
sends no such read, computes no `tags-acknowledged' for its answer and cannot \
write its base, nor its acknowledgment."
              ,(lambda (step difference)
                 (and (techo-upload-trace-test-event-p step "revision")
                      (pcase (car difference)
                        ('facts (techo-upload-trace-test-facts-but-p
                                 difference '("tags-acknowledged")))
                        ('state (techo-upload-trace-test-writes-p difference 'base))
                        ('effects (techo-upload-trace-test-unwritten-p
                                   difference 'base 'tag-ack))))))
    (canonical-write (facts effects taken:save taken:tag-ack) "M4a"
                     "Writing the acknowledged tags back into the file is M4a's: \
the shell raises no `canonical-write' and computes no `acknowledged' for it, so \
its row without it writes nothing, neither the stored tags into the save nor \
the acknowledgment cleared; the trace's `write-tags' needs a save the shell \
never makes."
                     ,(lambda (step difference)
                        (let* ((before (techo-upload-trace-test-record (plist-get step :before)))
                               (ack (plist-get before :tag-ack)))
                          (and (techo-upload-trace-test-event-p step "canonical-write")
                               (techo-upload-trace-test-fact-p step "acknowledged")
                               (pcase (car difference)
                                 ('facts (techo-upload-trace-test-facts-but-p
                                          difference '("acknowledged")))
                                 ('effects (techo-upload-trace-test-unwritten-p
                                            difference :value))
                                 ('taken:save
                                  (and (equal (nth 2 difference) (plist-get before :save))
                                       (equal (nth 1 difference)
                                              (plist-put (copy-sequence (nth 2 difference))
                                                         :tags (cdr ack)))))
                                 ('taken:tag-ack (and (null (nth 1 difference))
                                                      (equal (nth 2 difference) ack))))))))
    (live (taken:live) "none: by design"
          "The shell sets the callback token (`:live') when the request goes \
on the wire (`techo-sync--send-note'), outside the step; the model's `issue' \
takes the next one in the step that sends.  The token is set before any answer \
to that request can come."
          ,(lambda (step difference)
             (let ((token (techo-upload-trace-test-get (plist-get step :before) :token 0)))
               (and (techo-upload-trace-test-sends-p step)
                    (eql (nth 1 difference) (1+ token))
                    (eql (nth 2 difference) token))))))
  "Where the shell may differ from a model's step, and why.
Each entry is (NAME COMPARISONS SLICE REASON PREDICATE).  PREDICATE, a
function of a step as `techo-upload-trace-test-steps' returns it and of
a difference at that step, (COMPARISON WANT GOT), says whether it is the
difference REASON names, excused until SLICE closes the gap.  A
comparison is one of COMPARISONS: `event', `unmarked', `set-aside',
`facts', `state', `effects', a key of `techo-upload-trace-test-fields'
or `taken:KEY' for a key of `techo-upload-trace-test-taken'.  Each of an
entry's comparisons that excuses no difference fails the specs, so none
outlives its gap.")

(defconst techo-upload-trace-test-findings
  `((dead-refusal-code (:refusal-code taken:refusal-code) "M3e"
                       "A lookup that found the ID landed on a node since purged \
writes the answer's status, 200, as the refusal code (`set-refusal-code'), where \
the models write 404.  The Note is dead; nothing reads the code before a \
re-key."
                       ,(lambda (step difference)
                          (and (techo-upload-trace-test-event-p step "found")
                               (techo-upload-trace-test-fact-p step "purged")
                               (equal (nth 1 difference) "not_found")
                               (eql (nth 2 difference) 200))))
    (landed-asked-again (:given-up taken:given-up) "M3b"
                        "As the create's (M1d3b): on learning a restore the shell \
does not give a given-up ID found landed, kept in the outcome alone, back to be \
asked again under the new mark (M1r4).  The upload meets it only in \
`fetching', whose landing read back is M3b's (progress.md, \"For M2b\", moved to M3b by the \
owner's decision 8, 2026-12-18)."
                        ,(lambda (step difference)
                           (let* ((before (plist-get step :before))
                                  (outcome (plist-get before :outcome))
                                  (attempt (plist-get before :attempt)))
                             (and (techo-upload-trace-test-event-p step "restore-learned")
                                  (equal (plist-get step :state) "fetching")
                                  outcome (aref outcome 1)
                                  (not (equal (aref outcome 0) (plist-get attempt :rid)))
                                  (nth 1 difference)
                                  (equal (nth 2 difference)
                                         (seq-remove (lambda (g)
                                                       (equal (plist-get g :rid)
                                                              (aref outcome 0)))
                                                     (nth 1 difference))))))))
  "Where the shell differs from a model's step in code it runs today.
Findings of M1d3c, reported for a decision, not gaps a later slice
closes.  Each entry is as `techo-upload-trace-test-exceptions' has
them, and held the same way: it names only its own difference, and one
that excuses none fails the specs.  SLICE is where the difference could
first matter, or \"none\".")

(defun techo-upload-trace-test-excuses-p (exception step difference)
  "Return non-nil when EXCEPTION excuses DIFFERENCE at STEP."
  (and (memq (car difference) (nth 1 exception))
       (funcall (nth 4 exception) step difference)))

;;;; From a model's values to the shell's

(defun techo-upload-trace-test-get (values field default)
  "Return FIELD of VALUES, a plist of a model's fields, or DEFAULT.
DEFAULT is the model's value when VALUES leaves FIELD out."
  (if (plist-member values field) (plist-get values field) default))

(defun techo-upload-trace-test-tags (tags)
  "Return the shell's raw tags for the model's TAGS: None, left out, is `:keep'."
  (or tags :keep))

(defun techo-upload-trace-test-save (text title tags)
  "Return the shell's Note value for the model's TEXT, TITLE and raw TAGS."
  (list :id techo-upload-trace-test-id :kind "note" :title title :body text
        :content-type "text/org" :tags (techo-upload-trace-test-tags tags)
        :props nil))

(defun techo-upload-trace-test-node (version)
  "Return VERSION, a model's version, as the shell has a node once read.
Built here from the trace's values, in the order of the shell's
`techo-sync--node', never by it: a body not shown is nil, tags a vector
\(nil for the model's None: none known); the guide's `snapshot' and
`updated', which the models do not keep, nil."
  (when version
    (cl-flet ((get (field default)
                (techo-upload-trace-test-get version field default)))
      (list :id techo-upload-trace-test-id :kind "note"
            :state (get :state "active") :parent (get :parent nil)
            :title (get :title "Note") :body (get :text nil)
            :content-type "text/org" :props nil :tags (get :tags [])
            :revision (get :revision nil) :snapshot nil :updated nil))))

(defun techo-upload-trace-test-node-json (version)
  "Return VERSION, a model's version, as the server's JSON object, to serialize."
  (cl-flet ((get (field default)
              (techo-upload-trace-test-get version field default)))
    `((id . ,techo-upload-trace-test-id) (kind . "note")
      (state . ,(get :state "active")) (parent . ,(or (get :parent nil) :null))
      (title . ,(get :title "Note")) (body . ,(or (get :text nil) :null))
      (content_type . "text/org") (props . ,(make-hash-table))
      (tags . ,(or (get :tags []) :null)) (revision . ,(get :revision nil)))))

(defun techo-upload-trace-test-text (json)
  "Return JSON serialized, as an answer's body."
  (decode-coding-string (json-serialize json) 'utf-8))

(defun techo-upload-trace-test-attempt (attempt)
  "Return the shell's attempt for the model's frozen request ATTEMPT, or nil.
In the order the shell freezes one (`techo-sync-apply-effects'): the
save it sent, its request ID, its `If-Match', the file's hash (none
here), the mark its copies carry, and the node as it was."
  (when attempt
    (cl-flet ((get (field default)
                (techo-upload-trace-test-get attempt field default)))
      (list :value (techo-upload-trace-test-save
                    (get :text nil) (get :title "Note")
                    (get :tags (plist-get techo-upload-trace-test-initial :tags)))
            :rid (get :rid nil) :if-match (get :expected nil) :hash nil
            :mark (techo-sync-trace-test-mark (get :mark nil))
            :was (techo-upload-trace-test-node (get :was nil))))))

(defun techo-upload-trace-test-code (refusal)
  "Return the shell's refusal code for the model's REFUSAL, its `error'.
A refusal's kind is the code its body carries; `request_id_reused' is
its own."
  (and refusal
       (let ((wire (cdr (assoc refusal techo-upload-trace-test-codes))))
         (or (cadr wire) refusal))))

(defun techo-upload-trace-test-result (result)
  "Return the shell's result for the model's RESULT.
A review is its reason, a stall its cause (\"401\" the shell's
`unauthorized'), a merge `merged'."
  (cond ((null result) nil)
        ((equal result "401") 'unauthorized)
        ((stringp result) (intern result))
        ((plist-member result :review) (intern (plist-get result :review)))
        (t 'merged)))

(defun techo-upload-trace-test-given-up (given-up)
  "Return the shell's given-up IDs for the model's GIVEN-UP.
Each model entry is (ID IF-MATCH LANDED); LANDED is null or a revision."
  (mapcar (lambda (g) (list :rid (aref g 0) :if-match (aref g 1) :landed (aref g 2)))
          given-up))

(defun techo-upload-trace-test-agreed (values)
  "Return the shell's agreement for VALUES, a step's `before' or `after'.
The model keeps none: its base is what the file last agreed with, so
the base's text, title and tags, the raw tags of the acknowledgment
when it names the base's stored tags.  A base with no tags known (the
model's None) gives `:keep'."
  (let* ((base (techo-upload-trace-test-get values :base techo-upload-trace-test-initial))
         (tags (techo-upload-trace-test-get base :tags []))
         (ack (techo-upload-trace-test-get values :tag_ack nil)))
    (techo-upload-trace-test-save
     (techo-upload-trace-test-get base :text nil)
     (techo-upload-trace-test-get base :title "Note")
     (if (and ack (equal (aref ack 1) tags)) (aref ack 0) tags))))

(defun techo-upload-trace-test-record (values)
  "Return the shell's upload record for VALUES, a step's `before' or `after'.
VALUES is a plist of the model's fields, each left out when it holds
the model's default."
  (cl-flet ((get (field &optional default)
              (techo-upload-trace-test-get values field default)))
    (let ((refused (get :refused)) (outcome (get :outcome))
          (tag-ack (get :tag_ack)))
      (list :id techo-upload-trace-test-id :machine 'upload
            :state (intern (get :phase "idle"))
            :save (techo-upload-trace-test-save
                   (get :local "original") (get :title "Note")
                   (get :tags (plist-get techo-upload-trace-test-initial :tags)))
            :agreed (techo-upload-trace-test-agreed values)
            :generation (get :generation 0)
            :base (techo-upload-trace-test-node
                   (get :base techo-upload-trace-test-initial))
            :attempt (techo-upload-trace-test-attempt (get :attempt))
            :live (get :token 0)
            :head (techo-upload-trace-test-node (get :conflict))
            :tag-ack (and tag-ack (cons (aref tag-ack 0) (aref tag-ack 1)))
            :sends (get :sends 0) :may-have-landed (get :unresolved)
            :refused (and refused
                          (list :value (plist-get (techo-upload-trace-test-attempt refused)
                                                  :value)
                                :rid (plist-get refused :rid)))
            :refusal-code (techo-upload-trace-test-code (get :error))
            :result (techo-upload-trace-test-result (get :result))
            :ids (cl-loop for n from 1 to (get :ids 0) collect (format "r%d" n))
            :outcome (and outcome
                          (cons (aref outcome 0) (or (aref outcome 1) 'never)))
            :stage (and (get :stage) (intern (get :stage)))
            :given-up (techo-upload-trace-test-given-up (get :given_up []))
            :kept (mapcar #'techo-upload-trace-test-attempt (get :kept []))
            :base-mark (techo-sync-trace-test-mark (get :mark 0))
            :held (get :held)))))

(defun techo-upload-trace-test-answer (data rid)
  "Return the answer DATA describes, as a transport gives it to the shell.
DATA is a step's `answer': the model's message; RID, the request ID
the request it answers was sent with.  Its kind gives the status and
the code; a replay says so in `Techo-Replayed'; an echo carries RID
back; its mark is `Techo-Mark'.  A version is the body; a replay's or
a lookup's data, its revision and the node."
  (let* ((kind (plist-get data :kind))
         (wire (or (cdr (assoc kind techo-upload-trace-test-codes))
                   (error "No answer of the model's is a %s" kind)))
         (node (plist-get data :data))
         (mark (plist-get data :mark)))
    (list :status (car wire)
          :headers (append
                    (and (plist-get data :echo)
                         (list (cons "techo-request-id" rid)))
                    (and mark (list (cons "techo-mark"
                                          (techo-sync-trace-test-mark mark))))
                    (and (equal kind "replay")
                         (list (cons "techo-replayed" "true"))))
          :body (techo-upload-trace-test-text
                 (cond ((member kind '("ok" "read" "rev"))
                        (techo-upload-trace-test-node-json node))
                       ((member kind '("replay" "found"))
                        `((revision . ,(aref node 0))
                          (node . ,(if (aref node 1)
                                       (techo-upload-trace-test-node-json
                                        (aref node 1))
                                     :null))))
                       ((cadr wire) `((code . ,(cadr wire))))
                       (t (make-hash-table)))))))

(defun techo-upload-trace-test-kind (data before)
  "Return the kind of the shell's request the answer DATA is to, or nil.
BEFORE is the step's record before, the model's, which no answer's
kind needs now.  A fault names the request it answers; a lookup's own
answers, and a plain 404 to one, answer a lookup; a read's, and a 404
that names no request ID, a read of the node; the rest a PUT.  A read
of a revision is no request of the shell's (M3b): nil.  So is no
answer."
  (ignore before)
  (let ((kind (plist-get data :kind)) (lookup 'lookup))
    (cond ((or (null kind) (member kind '("rev" "norev"))) nil)
          ((member kind '("found" "unknown")) lookup)
          ((equal kind "read") 'get)
          ((equal kind "404")
           (cond ((equal (plist-get data :data) "lookup") lookup)
                 ((plist-get data :rid) 'put)
                 (t 'get)))
          ((member kind '("401" "503" "500" "504"))
           (pcase (plist-get data :data)
             ("put" 'put) ("get" 'get) ("lookup" lookup)))
          (t 'put))))

(defun techo-upload-trace-test-sent (data before kind)
  "Return the request ID the shell sent with the request of KIND DATA answers.
BEFORE is the step's record before, the model's.  A PUT's, as the
answer carries it, or the frozen request's when it names none (a
fault, or an answer a spec made by hand); for a lookup, the ID the
model's `asking' gives: the first given-up ID not yet settled, else
the frozen request's.  A read names none."
  (let ((own (plist-get (techo-upload-trace-test-get before :attempt nil) :rid)))
    (pcase kind
      ('put (or (plist-get data :rid) own))
      ('lookup (let ((open (seq-find (lambda (g) (null (aref g 2)))
                                     (techo-upload-trace-test-get before :given_up []))))
                 (if open (aref open 0) own))))))

(defun techo-upload-trace-test-wire (step)
  "Return STEP's answer as the shell meets it, (ANSWER KIND RID), or nil.
ANSWER is as a transport gives it (`techo-upload-trace-test-answer'),
KIND the kind of request it answers (`techo-upload-trace-test-kind')
and RID the request ID that request was sent with."
  (let* ((data (plist-get step :answer)) (before (plist-get step :before))
         (kind (and data (techo-upload-trace-test-kind data before)))
         (rid (and data (techo-upload-trace-test-sent data before kind))))
    (and data (list (techo-upload-trace-test-answer data rid) kind rid))))

(defun techo-upload-trace-test-steps ()
  "Return every step of the upload's named traces, each a plist.
A step is as the trace file has it, with its trace's name (`:trace')
and its place in that trace (`:index', from 1, restore entries
counted, as `techo-machine-test-replay' reports a step).  Restore
entries are left out: each step starts from its own record."
  (let* ((data (with-temp-buffer
                 (insert-file-contents techo-upload-trace-test-file)
                 (json-parse-buffer :object-type 'plist :array-type 'array
                                    :null-object nil :false-object nil)))
         (steps (cl-loop for trace across (plist-get data :traces)
                         append (cl-loop for step across (plist-get trace :steps)
                                         for index from 1
                                         unless (plist-member step :restore)
                                         collect (append (list :trace (plist-get trace :name)
                                                               :index index)
                                                         step)))))
    (should (equal (plist-get data :machine) "upload"))
    steps))

;;;; The shell on one step

(defun techo-upload-trace-test-context (step)
  "Return the shell's context for STEP's event: its data and the sync record.
A save's value is the save the step made (the model's latest save
after it); a freeze's new request ID, the model's next; an answer's,
the answer, its token and the request ID it was sent with; a timeout
or a restart, the transport's error."
  (let* ((before (plist-get step :before)) (after (plist-get step :after))
         (wire (techo-upload-trace-test-wire step))
         (sync (techo-sync-trace-test-record before)))
    (append
     (pcase (plist-get step :event)
       ((or "save" "save-title" "save-tags")
        (list :value (plist-get (techo-upload-trace-test-record after) :save)))
       ((or "dispatch" "retry")
        (list :rid-new (format "r%d" (1+ (techo-upload-trace-test-get before :ids 0)))))
       ("recover" (list :answer '(:error restart)))
       (_ (and wire
               (list :answer (nth 0 wire)
                     :token (plist-get (plist-get step :answer) :token)
                     :rid-sent (nth 2 wire) :kind (nth 1 wire)))))
     (list :sync sync))))

(defun techo-upload-trace-test-event (step)
  "Return the shell's event for STEP's answer, as a symbol; nil for none."
  (pcase-let ((`(,answer ,kind ,rid) (techo-upload-trace-test-wire step)))
    (and kind (techo-sync-answer-event 'upload kind answer rid))))

(defun techo-upload-trace-test-after (step)
  "Return the shell's record after STEP, as (RECORD).
The trace's own effects, written with the trace's facts.  When the
shell cannot write them, return (:outside DATA), DATA the signal's."
  (let ((before (plist-get step :before)))
    (condition-case problem
        (let ((written (techo-sync-apply-effects
                        (techo-upload-trace-test-record before)
                        (mapcar #'intern (plist-get step :effects))
                        (append (list :event (intern (plist-get step :event))
                                      :state (intern (plist-get step :state))
                                      :facts (mapcar #'intern (plist-get step :facts)))
                                (techo-upload-trace-test-context step)))))
          (list (nth 0 written)))
      (techo-sync-outside-slice (list :outside (cdr problem))))))

(defun techo-upload-trace-test-take (step)
  "Return the shell's whole step on STEP, as (ENDS RECORD).
ENDS is the name of the state it ends in, or (stop WHY) when
`techo-sync--take' stops; RECORD, what it leaves, or nil when it
stops."
  (let* ((before (plist-get step :before))
         (taken (techo-sync--take (techo-upload-trace-test-record before)
                                  (intern (plist-get step :event))
                                  (techo-upload-trace-test-context step))))
    (if (plist-get taken :stop)
        (list (list 'stop (plist-get taken :stop)) nil)
      (list (symbol-name (plist-get taken :next)) (plist-get taken :record)))))

(defun techo-upload-trace-test-value (key record)
  "Return the value of KEY in RECORD, to compare.
A result as far as the shell reads one: a 401 (`unauthorized'), or
some other (t)."
  (let ((value (plist-get record key)))
    (pcase key
      (:result (if (memq value '(nil unauthorized)) value t))
      (_ value))))

(defun techo-upload-trace-test-set-aside-by-p (step)
  "Return non-nil when the model's facts at STEP set its answer aside.
Rules 3 and 4, as the export projects `judge_mark': a sync due, a mark
left behind, another mark."
  (seq-some (lambda (fact) (seq-contains-p (plist-get step :facts) fact))
            '("syncing" "mark-old" "mark-new")))

(defun techo-upload-trace-test-compare (step)
  "Return where the shell differs from the model at STEP.
Each difference is (COMPARISON WANT GOT), WANT the model's and GOT the
shell's; COMPARISON is `event', `unmarked', `set-aside', `facts',
`state', `effects', a key of the upload's record (the trace's effects
written) or `taken:KEY' (the shell's whole step taken, where it ends
where the model's does).  `unmarked' is the answer's sign of a restore
with no mark to read (`techo-sync-unmarked-restored-p'); `set-aside',
whether its mark sets it aside (`techo-sync-set-aside-p')."
  (let* ((before (plist-get step :before)) (after (plist-get step :after))
         (event (plist-get step :event))
         (context (techo-upload-trace-test-context step))
         (differences nil))
    (cl-flet ((compare (comparison want got)
                (unless (equal want got)
                  (push (list comparison want got) differences))))
      (when (techo-upload-trace-test-kind (plist-get step :answer) before)
        (let ((got (techo-upload-trace-test-event step)))
          (compare 'event event (and got (symbol-name got)))))
      (when (plist-get step :answer)
        (compare 'unmarked (plist-get (plist-get step :answer) :unmarked)
                 (and (techo-sync-unmarked-restored-p
                       (techo-upload-trace-test-record before)
                       (techo-sync-trace-test-record before)
                       (plist-get context :answer)
                       (intern event))
                      t))
        (compare 'set-aside (and (techo-upload-trace-test-set-aside-by-p step) t)
                 (and (techo-sync-set-aside-p (techo-sync-trace-test-record before)
                                              (plist-get context :answer)
                                              (intern event))
                      t)))
      ;; As sets: the shell may name a fact twice (`given-up-landed', from
      ;; the answer and from the give-up rule's settle on a head).
      (compare 'facts (sort (append (plist-get step :facts) nil) #'string<)
               (sort (delete-dups
                      (mapcar #'symbol-name
                              (techo-sync-facts (techo-upload-trace-test-record before)
                                                (intern event) context)))
                     #'string<))
      (let ((want (techo-upload-trace-test-record after))
            (taken (techo-upload-trace-test-take step))
            (got (techo-upload-trace-test-after step)))
        (compare 'state (list (plist-get step :state) (plist-get step :next))
                 (list (symbol-name (plist-get (techo-upload-trace-test-record before)
                                               :state))
                       (car taken)))
        (when (equal (car taken) (plist-get step :next))
          (dolist (field techo-upload-trace-test-taken)
            (let ((key (car field)))
              (compare (intern (concat "taken" (symbol-name key)))
                       (techo-upload-trace-test-value key want)
                       (techo-upload-trace-test-value key (nth 1 taken))))))
        (if (eq (car got) :outside)
            (compare 'effects 'written got)
          (dolist (field techo-upload-trace-test-fields)
            (let ((key (car field)))
              (compare key (techo-upload-trace-test-value key want)
                       (techo-upload-trace-test-value key (nth 0 got))))))))
    (nreverse differences)))

;;;; Every step

(defun techo-upload-trace-test-excused ()
  "Return the exceptions and the findings, each a difference the specs excuse."
  (append techo-upload-trace-test-exceptions techo-upload-trace-test-findings))

(defun techo-upload-trace-test-replay ()
  "Replay every step; return (REPLAYED DIFFERENCES STALE).
REPLAYED are the steps replayed.  DIFFERENCES are those no exception
excuses, each (TRACE INDEX EVENT COMPARISON WANT GOT).  STALE are the
comparisons of the exceptions and the findings that excused no
difference, each (NAME . COMPARISON)."
  (let ((steps (techo-upload-trace-test-steps)) (differences nil) (used nil))
    (dolist (step steps)
      (dolist (difference (techo-upload-trace-test-compare step))
        (let ((excuse (seq-find (lambda (exception)
                                  (techo-upload-trace-test-excuses-p exception step difference))
                                (techo-upload-trace-test-excused))))
          (if excuse
              (cl-pushnew (cons (car excuse) (car difference)) used :test #'equal)
            (push (append (list (plist-get step :trace) (plist-get step :index)
                                (plist-get step :event))
                          difference)
                  differences)))))
    (list steps (nreverse differences)
          (cl-loop for exception in (techo-upload-trace-test-excused)
                   append (cl-loop for comparison in (nth 1 exception)
                                   for pair = (cons (car exception) comparison)
                                   unless (member pair used) collect pair)))))

(defun techo-upload-trace-test-describe (difference)
  "Return DIFFERENCE, as `techo-upload-trace-test-replay' gives it, in words."
  (pcase-let ((`(,trace ,index ,event ,comparison ,want ,got) difference))
    (format "%s, step %d (%s): %s is %S in the model, %S in the shell"
            trace index event comparison want got)))

(defun techo-upload-trace-test-check (events comparisons)
  "Fail unless the shell agrees with each step of EVENTS in COMPARISONS.
EVENTS is a list of event names.  A difference an exception excuses is
no failure; an exception for COMPARISONS that excused none is one, and
so is a replay with no step of EVENTS.  A failure shows how many
differences there are and the first five."
  (pcase-let ((`(,steps ,differences ,stale) (techo-upload-trace-test-replay)))
    (should (seq-some (lambda (step) (member (plist-get step :event) events)) steps))
    (let ((ours (seq-filter (lambda (d) (and (member (nth 2 d) events)
                                             (memq (nth 3 d) comparisons)))
                            differences)))
      (should (equal (and ours (cons (length ours)
                                     (mapcar #'techo-upload-trace-test-describe
                                             (seq-take ours 5))))
                     nil)))
    (should-not (seq-filter (lambda (s) (memq (cdr s) comparisons)) stale))))

(defconst techo-upload-trace-test-answers
  '("applied" "replayed" "precondition-failed" "restored" "refused"
    "too-large" "request-id-reused" "fault" "unauthorized" "not-found" "head"
    "revision" "found" "not-so-far")
  "The events of an answer to the Note's own request.")

(defconst techo-upload-trace-test-events
  (append '("save" "save-title" "save-tags" "canonical-write" "dispatch"
            "recover" "resume" "retry" "apply" "restore-learned")
          techo-upload-trace-test-answers)
  "Every event of the upload machine.")

(ert-deftest techo-upload-trace-test-answer-events ()
  "The shell's event for each answer of the traces is the model's."
  (techo-upload-trace-test-check techo-upload-trace-test-answers '(event)))

(ert-deftest techo-upload-trace-test-unmarked ()
  "An answer's sign of a restore with no mark to read is the model's."
  (techo-upload-trace-test-check techo-upload-trace-test-answers '(unmarked)))

(ert-deftest techo-upload-trace-test-set-aside ()
  "Whether an answer's mark sets it aside is the model's."
  (techo-upload-trace-test-check techo-upload-trace-test-answers '(set-aside)))

(ert-deftest techo-upload-trace-test-answer-facts ()
  "An answer's facts for the upload are the model's, at every step."
  (techo-upload-trace-test-check techo-upload-trace-test-answers '(facts)))

(ert-deftest techo-upload-trace-test-dispatch-facts ()
  "The facts of a send falling due, or of a timeout or a restart, are the model's."
  (techo-upload-trace-test-check '("dispatch" "recover") '(facts)))

(ert-deftest techo-upload-trace-test-other-facts ()
  "The facts of a save, a resume, a restore learnt and the rest are the model's."
  (techo-upload-trace-test-check (seq-difference techo-upload-trace-test-events
                                                 (cons "dispatch"
                                                       (cons "recover"
                                                             techo-upload-trace-test-answers)))
                                 '(facts)))

(ert-deftest techo-upload-trace-test-states ()
  "The shell's whole step goes from each step's state to its next."
  (techo-upload-trace-test-check techo-upload-trace-test-events '(state)))

(ert-deftest techo-upload-trace-test-step-records ()
  "The record the shell's whole step leaves is the model's after the step."
  (techo-upload-trace-test-check techo-upload-trace-test-events
                                 (mapcar (lambda (field)
                                           (intern (concat "taken" (symbol-name (car field)))))
                                         techo-upload-trace-test-taken)))

(ert-deftest techo-upload-trace-test-values ()
  "The trace's effects, written by the shell, give the model's values after."
  (techo-upload-trace-test-check techo-upload-trace-test-events
                                 (cons 'effects (mapcar #'car techo-upload-trace-test-fields))))

(provide 'techo-upload-trace-test)

;;; techo-upload-trace-test.el ends here
