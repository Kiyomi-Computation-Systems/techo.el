;;; techo-queue.el --- Techo's operation queue: its pure core -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; The functional core of the operation queue (`.plans/operations.md'):
;; a node's request frozen and sent, its timeouts and resumes, every
;; answer to it, the reads and lookups that follow a final 412 or a
;; restore, the rebase of its steps onto a head, and the restore mark's
;; rule 5 for the node (slice M3a2); a person's commands, refused at
;; once where the projected state would refuse them, the order of a
;; node's steps and what each waits on, cancel, retry, a person's
;; resolution, the queue's re-check, and what another node's step or a
;; tag command does to a node (slice M3a3).  It does no I/O and keeps
;; no state.  The queue table, `techo-machine-queue', is the control:
;; this file works out the facts its guards name (`techo-queue-facts')
;; and the values its effects write (`techo-queue-apply-effects'), and
;; `techo-queue-take' takes one event whole.  No production Note runs
;; on the table: since slice M3a4 the shell sees each Note through a
;; seam (`techo-queue-note-view'), and asks the core whether its step
;; may go (`techo-queue-eligible') and what a 412's head does to its
;; state and parent (`techo-queue-rebase').  The bulk tag command is
;; not here.  Since slice M3d3 an edge record's machine is (section
;; "Edges"): pure functions over the record, a hand port of the model's,
;; untabled as the model leaves it, which no shell calls yet.
;;
;; A record is the node's own, `:machine' `queue':
;;
;;   :id :kind        the node's ID and kind
;;   :base            the node as last agreed with the server; nil until
;;                    its create is answered
;;   :save            the content of the latest save
;;   :queue           the steps still to send, in order
;;   :state           the table's state
;;   :attempt         the frozen request: out, stalled, or a review's
;;   :sends           the requests sent of it since it was frozen
;;   :given-up        the requests given up, each until it settles
;;   :reason          a refusal's code, or a review's reason, a symbol
;;   :true-base       a recovery's true base
;;   :head            the head a recovery read, or `gone'
;;   :copy            a revision whose copy is still to read
;;   :freezes         the requests frozen so far
;;   :dependency      the node whose create a promotion's content waits on
;;   :task-status     a Task create's status
;;   :cancelled       a cancel taken
;;   :settled         a review a late answer settled
;;   :loops           a folder purge's loops run again
;;   :base-mark       the restore mark the base was read under
;;   :held            the frozen request held after a sync (rule 5)
;;   :landing-taken   the request whose landing a recovery took
;;
;; A node is (:kind :revision :state :parent :text :mentions :tags
;; :status), its content (:text :mentions :tags): the prose with its
;; title as one value, the nodes its body links and its tags, each set a
;; sorted list.  A step is (:op :arg :seq :grp); a request, frozen or
;; given up, (:rid :step :if-match :body :landed :carrier :mark :was).
;; A mark is the shell's, compared with `equal'.
;;
;; An event's context, a plist:
;;
;;   :command     a person's command, the event's data: (:op make :id
;;                :kind :parent :save :status) for a node made;
;;                (:op promote :id :task :parent :save :task-save) for
;;                a promotion, given to its Task's `make' and to its
;;                Note's `promote'; (:op save :save) for a save; (:op OP
;;                :arg) for a step queued, OP one of
;;                `techo-queue-commands'.  A cancel, a retry and a
;;                resolution take none
;;   :folder      for `recheck-queued', the folder whose move-children
;;                answer re-checks its children
;;   :old         for `carrier-marked', the old tag of the tag command
;;                whose loop finished
;;   :records     the other nodes' records
;;   :sync        the client's sync record: `:synced', `:suspect'
;;   :mark-facts  the mark facts of an answer or a read, worked out by
;;                the caller: `syncing', `mark-old', `mark-new'
;;   :answer      an answer, decoded: (:rid :status :code :replayed
;;                :revision :node :moved :left), `:node' the node it
;;                shows (a replay's, nil once purged; with no `:text'
;;                when it comes without its body, as a replay's does)
;;   :head        what a read of the node found: the node, `purged'
;;                when it is known purged, or nil for none
;;   :copy        the copies read, an alist (REVISION . NODE), an entry
;;                (REVISION) for one the server keeps no copy of
;;   :found       the lookups answered, an alist (ID REVISION . NODE),
;;                NODE nil once purged, an entry (ID) for an ID the
;;                server does not know
;;   :rid-new     the request ID a freeze takes
;;   :seq         the client's step counter, the store's `:queue-seq'
;;
;; A read, a lookup, an ask or a person's resolution reads exactly what
;; `techo-queue-reads' names; one of them left out of the context stops
;; the step, for absent is not the server's word.  So does a command, a
;; folder or an old tag the event needs and is not given.
;;
;; A step can raise an event on other nodes: a move-children answer
;; re-checks each child of the folder, a cancel of a create in review
;; orphans what depends on it, and any step the model follows with
;; `orphan_waiters' orphans each node at rest waiting on a node now
;; lost.  `techo-queue-take' names them (`:others'); the shell takes
;; each in turn, on the records as the step left them.
;;
;; The shell's contract, which the model's one event per transition
;; asks of it:
;;
;; - A step's record and the records of the `:others' events it names
;;   are committed in one transaction: none, or all.
;; - A promotion is one transaction: its Task's `make', then its
;;   Note's `promote', given the Task's record and the counter the make
;;   left.
;; - An `:others' event raised twice is safe: the second stops, for an
;;   orphaned node is no longer at rest and a child re-checked has its
;;   re-check queued already.
;; - `carrier-marked' is the shell's to raise on each node, with the
;;   old tag, when a tag command's loop finishes: the core never names
;;   it, for the tag command is not a node's step.
;; - The step counter, `:seq', is the store's; a step that queues one
;;   is given it, or stops.
;;
;; The model the core is held to is `.plans/check-operations.py': each
;; function below names the model's function it follows.  The model's
;; atomic reads are composed data here, gathered by the caller.
;;
;; `techo-queue-take' takes a step only where the table's next state is
;; the one the core's own step reaches.  A combination of facts no model
;; met has no row, and the step stops, as the shell's does.  A session
;; that opens a store an earlier one left gives each record the event
;; `techo-queue-restart-event' names.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'techo-machine)

(define-error 'techo-queue-error "Techo queue error")
(define-error 'techo-queue-not-tabled
              "Not an event or an effect of the queue table" 'techo-queue-error)
(define-error 'techo-queue-no-rule "No rule of the queue for this" 'techo-queue-error)
(define-error 'techo-queue-not-given
              "A read the step needs was not given, so nothing is decided" 'techo-queue-error)

(defconst techo-queue-attempt-budget 4
  "Sends of one frozen request between resumes, and a folder purge's loops.")

(defconst techo-queue-copies '(create replace done wontdo reopen)
  "The steps whose write keeps a copy at `/revisions/{r}'.")

(defconst techo-queue-fields
  '((move . :parent) (done . :status) (wontdo . :status) (reopen . :status)
    (archive . :state) (unarchive . :state) (trash . :state) (untrash . :state)
    (purge . :state))
  "The field of the node each step sets, by the step's op.")

(defconst techo-queue-targets
  '((done . "DONE") (wontdo . "WONTDO") (reopen . "TODO") (archive . "archived")
    (unarchive . "active") (trash . "trashed") (untrash . "active")
    (purge . "purged"))
  "The value each Task command and lifecycle step sets, by the step's op.")

(defconst techo-queue-held
  '(replace move children done wontdo reopen archive unarchive trash)
  "The steps never sent to a node its base shows trashed.")

(defconst techo-queue-passing '(replace done wontdo reopen)
  "The steps that may pass a move waiting on its new parent.")

(defconst techo-queue-applied '(200 201 204)
  "The statuses of a write applied.")

(defconst techo-queue-answers
  '(applied replayed precondition-failed not-found refused has-children
            request-id-reused restored)
  "The events of an answer to a node's own request.")

(defconst techo-queue-user-events '(make save promote command cancel retry resolve)
  "The events of a person's command.")

(defconst techo-queue-other-events '(orphaned recheck-queued carrier-marked)
  "The events another node's step, or a tag command's loop, raises on a node.")

(defconst techo-queue-events
  (append techo-queue-user-events
          '(dispatch recheck timeout resume read look ask restore-learned)
          techo-queue-answers techo-queue-other-events)
  "The events the core takes: every event of the queue table.")

(defconst techo-queue--orphaning-events
  (append techo-queue-user-events '(read look ask restore-learned) techo-queue-answers)
  "The events the model follows with `orphan_waiters'.
Each node at rest waiting on one lost is then orphaned, the node that
took the event among them.  A send, a timeout, a resume and a re-check
are not followed by it.")

(defconst techo-queue-commands
  '(move done wontdo reopen archive unarchive trash untrash purge folder-purge)
  "The person's commands that queue a step on a node.")

(defconst techo-queue-folders '("project" "journal")
  "The kinds of node that hold others.")

(defconst techo-queue-holds
  '(("project" "project" "journal" "note" "task" "contact") ("journal" "note"))
  "The kinds each kind of folder may hold; any other kind holds none.")

(defconst techo-queue-life-steps
  '(("active" . archive) ("archived" . unarchive) ("active" . trash) ("archived" . trash)
    ("trashed" . untrash))
  "The lifecycle steps the server takes, each (STATE . OP): a state, a step.
A pair not here is one the server refuses.  The pairs of the model's
`LIFE_TABLE'; the state each leaves is `techo-queue-targets''.")

(defconst techo-queue-task-steps
  '(("TODO" . done) ("WONTDO" . done) ("TODO" . wontdo) ("DONE" . wontdo) ("DONE" . reopen)
    ("WONTDO" . reopen))
  "The Task commands the server takes, each (STATUS . OP): a status, a command.
A pair not here is one the server refuses.  The pairs of the model's
`TASK_TABLE'; the status each leaves is `techo-queue-targets''.")

;;;; Values

(defun techo-queue--put (plist &rest pairs)
  "Return a copy of PLIST with PAIRS, KEY VALUE..., put in it."
  (let ((out (copy-sequence plist)))
    (while pairs
      (setq out (plist-put out (pop pairs) (pop pairs))))
    out))

(defun techo-queue--given (plist key what)
  "Return KEY of PLIST, WHAT the core was given; signal when PLIST has no KEY.
A datum the core must read and was not given stops the step
\(`techo-queue-not-given'): nil, when it is given, is a value, such as
the top level for a parent; absent is never taken for one."
  (if (plist-member plist key)
      (plist-get plist key)
    (signal 'techo-queue-not-given (list what key))))

(defun techo-queue--seq (seq)
  "Return SEQ, the client's step counter, or signal when it was not given.
A step queued takes the counter's value, so one with no counter
stops (`techo-queue-not-given'), never queued at 0."
  (or seq (signal 'techo-queue-not-given (list 'seq))))

(defun techo-queue--same-p (keys a b)
  "Return non-nil when plists A and B hold `equal' values at each of KEYS."
  (cl-every (lambda (key) (equal (plist-get a key) (plist-get b key))) keys))

(defun techo-queue--same-node-p (a b)
  "Return non-nil when A and B are the same node, or both nil.
Every field a read shows, a Note's content type and props among them
\(slice M3a4): a node the model builds holds neither, so both are nil."
  (if (and (consp a) (consp b))
      (techo-queue--same-p '(:kind :revision :state :parent :text :mentions :tags :status
                                   :content-type :props)
                           a b)
    (equal a b)))

(defun techo-queue--same-step-p (a b)
  "Return non-nil when step A is the same as step B."
  (and a b (techo-queue--same-p '(:op :arg :seq :grp) a b)))

(defun techo-queue--step (op &optional arg seq grp)
  "Return a step of OP with ARG, at SEQ (0 when nil), in the group GRP."
  (list :op op :arg arg :seq (or seq 0) :grp grp))

(defun techo-queue--content (node)
  "Return NODE's content, or nil for no node."
  (and node (list :text (plist-get node :text) :mentions (plist-get node :mentions)
                  :tags (plist-get node :tags))))

(defun techo-queue--op (request)
  "Return the op of REQUEST's step."
  (plist-get (plist-get request :step) :op))

(defun techo-queue--out-p (record)
  "Return non-nil when RECORD's frozen request is out or stalled."
  (and (plist-get record :attempt) (memq (plist-get record :state) '(out stalled))))

(defun techo-queue-steps (record)
  "Return RECORD's work still to do: its frozen step while out, then its queue.
The model's `steps'."
  (append (and (techo-queue--out-p record)
               (list (plist-get (plist-get record :attempt) :step)))
          (plist-get record :queue)))

(defun techo-queue--has-op-p (list &rest ops)
  "Return non-nil when a step of LIST is one of OPS."
  (seq-some (lambda (step) (memq (plist-get step :op) ops)) list))

(defun techo-queue--landed-none (given-up)
  "Return GIVEN-UP, each request's landing forgotten."
  (mapcar (lambda (request) (techo-queue--put request :landed nil)) given-up))

(defun techo-queue--synced (context)
  "Return the mark CONTEXT's sync record is synced to."
  (plist-get (plist-get context :sync) :synced))

(defun techo-queue--syncing-p (context)
  "Return non-nil when CONTEXT's sync record has a sync due."
  (and (plist-get (plist-get context :sync) :suspect) t))

;;;; A step's effect and the rebase (operations.md D)

(defun techo-queue-effect (node step)
  "Return NODE once STEP is done: the effect of STEP on its field.
A create's node is active under the parent the step names; a move's
is under its new parent; a Task command's or a lifecycle step's has
the status or the state the step names.  Any other step, a replace, a
move-children call or a re-check, sets no field of the node: NODE as
it is.  NODE is not changed.  The model's `effect'."
  (let ((op (plist-get step :op)))
    (cond ((eq op 'create)
           (techo-queue--put node :state "active" :parent (plist-get step :arg)))
          ((eq op 'move) (techo-queue--put node :parent (plist-get step :arg)))
          ((assq op techo-queue-targets)
           (techo-queue--put node (alist-get op techo-queue-fields)
                             (alist-get op techo-queue-targets)))
          (t node))))

(defun techo-queue-rebase (true-base head steps)
  "Rebase a node's work from TRUE-BASE onto HEAD (operations.md D).
STEPS are the node's steps still to do.  HEAD is the node a read
found, or nil or `gone' when there is none: then (:gone).  Else each
field a step sets is judged in the order state, parent, status.  A
field no step sets is the head's; one the head has as TRUE-BASE had
it keeps its steps; one the head shows as the steps would leave it
has them done, so they are dropped; one changed both ways is for a
person: (:review FIELD), FIELD `state', `parent' or `status'.  Else
\(:keep KEPT), KEPT the steps kept, in order.  Nothing is changed.
The model's `decide', for the fields."
  (if (not (consp head))
      (list :gone)
    (catch 'review
      (let ((keep steps))
        (dolist (field '(:state :parent :status))
          (let ((on (seq-filter (lambda (step)
                                  (eq (alist-get (plist-get step :op) techo-queue-fields) field))
                                keep)))
            (cond ((null on))
                  ((equal (plist-get head field) (plist-get true-base field)))
                  ((equal (plist-get head field)
                          (plist-get (seq-reduce #'techo-queue-effect on true-base) field))
                   (setq keep (seq-remove (lambda (step) (memq step on)) keep)))
                  (t (throw 'review
                            (list :review (intern (substring (symbol-name field) 1))))))))
        (list :keep keep)))))

(defun techo-queue--merge-scalar (base local remote)
  "Return (VALUE) for one value merged three ways, or nil when both changed it.
BASE, LOCAL and REMOTE are compared with `equal'.  The model's `scalar'."
  (cond ((equal local base) (list remote))
        ((or (equal remote base) (equal local remote)) (list local))))

(defun techo-queue--merge-tags (base local remote)
  "Return the tags of LOCAL merged with REMOTE from BASE, a sorted list.
Membership, one tag at a time: a side that changed it wins.  The
model's `merge_tags'."
  (sort (seq-filter (lambda (tag)
                      (if (xor (member tag local) (member tag base))
                          (member tag local)
                        (member tag remote)))
                    (delete-dups (append base local remote nil)))
        #'string<))

(defun techo-queue--merge-content (base save head)
  "Return the content SAVE merged with HEAD's from BASE's, or nil.
BASE and HEAD are nodes, SAVE a content.  The prose and its links are
one value merged three ways: changed on both sides, nil, a person's
to decide; the tags merge as sets."
  (let ((prose (techo-queue--merge-scalar
                (list (plist-get base :text) (plist-get base :mentions))
                (list (plist-get save :text) (plist-get save :mentions))
                (list (plist-get head :text) (plist-get head :mentions)))))
    (and prose
         (list :text (nth 0 (car prose)) :mentions (nth 1 (car prose))
               :tags (techo-queue--merge-tags (plist-get base :tags) (plist-get save :tags)
                                              (plist-get head :tags))))))

;;;; Dependencies and what may go (operations.md E)

(defun techo-queue--index (records)
  "Return a fresh table of RECORDS by node ID, the first of each ID kept."
  (let ((index (make-hash-table :test #'equal :size (max 1 (length records)))))
    (dolist (record records)
      (let ((id (plist-get record :id)))
        (unless (gethash id index) (puthash id record index))))
    index))

(defun techo-queue--indexed (context)
  "Return CONTEXT with its `:records' indexed by node ID, CONTEXT not changed.
A record is then found in constant time (`techo-queue--record-of'),
not by a walk of every record: a step that asks of each node what it
waits on stays linear in the records.  A CONTEXT indexed already is
returned as it is."
  (if (plist-get context :index)
      context
    (append (list :index (techo-queue--index (plist-get context :records))) context)))

(defun techo-queue--record-of (id record context)
  "Return the record of node ID: RECORD's own, or one of CONTEXT's `:records'.
By CONTEXT's `:index' when it has one (`techo-queue--indexed')."
  (cond ((equal id (plist-get record :id)) record)
        ((plist-get context :index) (gethash id (plist-get context :index)))
        (t (seq-find (lambda (other) (equal (plist-get other :id) id))
                     (plist-get context :records)))))

(defun techo-queue--known-p (id record context)
  "Return non-nil when node ID's create is answered and the node is not gone.
RECORD and CONTEXT as `techo-queue--record-of' has them.  The model's
`known'."
  (let ((other (techo-queue--record-of id record context)))
    (and other (plist-get other :base)
         (not (memq (plist-get other :state) '(dead purged))))))

(defun techo-queue--ready-p (parent record context)
  "Return non-nil when PARENT may take a child: none, or known and not trashed.
Not trashed in its base, nor about to be: no trash of its own is
queued or out.  RECORD and CONTEXT as `techo-queue--record-of' has
them.  The model's `ready'."
  (or (null parent)
      (and (techo-queue--known-p parent record context)
           (let ((other (techo-queue--record-of parent record context)))
             (and (not (equal (plist-get (plist-get other :base) :state) "trashed"))
                  (not (techo-queue--has-op-p (techo-queue-steps other) 'trash)))))))

(defun techo-queue--sent-into (id record context)
  "Return a node with a create, move or move-children into ID out, or nil.
RECORD and CONTEXT's `:records' are every node.  The model's
`sent_into'."
  (cl-loop for other in (cons record (plist-get context :records))
           for step = (plist-get (plist-get other :attempt) :step)
           when (and (not (equal (plist-get other :id) id)) (techo-queue--out-p other)
                     (memq (plist-get step :op) '(create move children))
                     (equal (plist-get step :arg) id))
           return (plist-get other :id)))

(defun techo-queue-condition (record step context)
  "Return whether STEP of RECORD may go: `go', `held', or the ID it waits on.
A node with no base waits for its parent; a step other than an
untrash or a purge is held on a base trashed; a move or a
move-children waits for its new parent; a trash waits for a write of
ours into the node to be answered; a promotion's content waits for
the Task's create.  CONTEXT's `:records' are the other nodes.  The
model's `condition'."
  (let ((op (plist-get step :op))
        (arg (plist-get step :arg))
        (base (plist-get record :base))
        (dependency (plist-get record :dependency)))
    (cond ((eq op 'recheck) 'go)
          ((null base) (if (techo-queue--ready-p arg record context) 'go arg))
          ((and (equal (plist-get base :state) "trashed") (memq op techo-queue-held)) 'held)
          ((and (memq op '(move children)) (not (techo-queue--ready-p arg record context)))
           arg)
          ((and (eq op 'trash) (techo-queue--sent-into (plist-get record :id) record context)))
          ((and (eq op 'replace) dependency
                (not (techo-queue--known-p dependency record context)))
           dependency)
          (t 'go))))

(defun techo-queue-eligible (record context)
  "Return (STEP) for the step RECORD may send now, or (nil . WHY).
A step that waits or is held blocks the steps behind it, but a move
waiting on its new parent lets the replace or Task command right
behind it pass, and a held step lets an untrash behind it pass, and a
purge with no move-children of its own ahead.  WHY is RECORD's state
when it is not idle, `done' with nothing queued, or the first step's
condition.  CONTEXT as `techo-queue-condition' has it.  The model's
`eligible'."
  (if (not (eq (plist-get record :state) 'idle))
      (cons nil (plist-get record :state))
    (let ((queue (plist-get record :queue)))
      (catch 'done
        (cl-loop
         for step in queue
         for i from 1
         for later = (nthcdr i queue)
         for why = (techo-queue-condition record step context)
         do (when (eq why 'go) (throw 'done (list step)))
         (when (and (eq (plist-get step :op) 'move) (not (eq why 'held)) later
                    (memq (plist-get (car later) :op) techo-queue-passing)
                    (eq (techo-queue-condition record (car later) context) 'go))
           (throw 'done (list (car later))))
         (when (eq why 'held)
           (let ((loop-ahead (techo-queue--has-op-p (seq-take queue i) 'children)))
             (dolist (next later)
               (when (eq (plist-get next :op) 'children) (setq loop-ahead t))
               (when (or (eq (plist-get next :op) 'untrash)
                         (and (eq (plist-get next :op) 'purge) (not loop-ahead)))
                 (throw 'done (list next))))))
         (throw 'done (cons nil why)))
        (cons nil 'done)))))

(defun techo-queue--event-taken (record event context)
  "Return the event RECORD takes for EVENT, with CONTEXT.
A dispatch with a re-check due is the re-check: it reads, and sends
nothing (`techo-queue--recheck-due').  Any other event is itself."
  (if (and (eq event 'dispatch) (techo-queue--recheck-due record context)) 'recheck event))

(defun techo-queue--recheck-due (record context)
  "Return how RECORD's re-check is due now, or nil when none is.
`settled' for a review a late answer settled, which the queue
re-checks before any other step of the node (operations.md I);
`queued' for a re-check a move-children answer queued, the step
RECORD may send now.  CONTEXT as `techo-queue-eligible' has it.  The
model's `dispatches', for a re-check."
  (pcase (plist-get record :state)
    ('review (and (plist-get record :settled) 'settled))
    ('idle (and (eq (plist-get (car (techo-queue-eligible record context)) :op) 'recheck)
                'queued))))

(defun techo-queue--holds-purge-p (record)
  "Return non-nil when RECORD has a purge still to do.
The model's `holds_purge'."
  (techo-queue--has-op-p (techo-queue-steps record) 'purge))

(defun techo-queue-projected (record)
  "Return RECORD's node projected: as the work it has still to do will leave it.
From its base, or, with none, from a node of its kind not yet made:
revision 0, active, under no parent, with no content, a Task with the
status it is made with.  Then each step's effect in turn: the frozen
step's while it is out, then the queue's.  RECORD is not changed.
The model's `projected'."
  (seq-reduce #'techo-queue-effect (techo-queue-steps record)
              (or (plist-get record :base)
                  (list :kind (plist-get record :kind) :revision 0 :state "active" :parent nil
                        :text "" :mentions nil :tags nil :status (plist-get record :task-status)))))

(defun techo-queue-lost-p (id record context)
  "Return non-nil when node ID will never meet a condition others wait on.
It has no record, or it is purged, dead or watched.  ID nil, the top
level, is never lost.  RECORD and CONTEXT as `techo-queue--record-of'
has them; RECORD may be nil.  The model's `lost'."
  (and id
       (let ((other (techo-queue--record-of id record context)))
         (or (null other) (memq (plist-get other :state) '(purged dead watch))))))

(defun techo-queue--depends (record step)
  "Return the node STEP of RECORD waits on (operations.md E), or nil.
A create's, a move's or a move-children's new parent; the Task a
promotion's content waits on.  The model's `depends'."
  (pcase (plist-get step :op)
    ((or 'create 'move 'children) (plist-get step :arg))
    ('replace (plist-get record :dependency))))

(defun techo-queue--into-p (id step)
  "Return non-nil when STEP is a create, a move or a move-children into node ID."
  (and (memq (plist-get step :op) '(create move children)) (equal (plist-get step :arg) id)))

(defun techo-queue--every (record context)
  "Return RECORD, when there is one, and CONTEXT's `:records': every node."
  (append (and record (list record)) (plist-get context :records) nil))

(defun techo-queue-dependants (id record context)
  "Return the IDs of the other nodes waiting on node ID, a fresh sorted list.
A node with a create, a move or a move-children into ID still to do,
or a promotion's content queued waiting on ID's create.  A purge is
refused at the command while one does, and so is a cancel of ID's
create.  RECORD and CONTEXT's `:records' are every node.  The model's
`dependants'."
  (let ((out nil))
    (dolist (other (techo-queue--every record context))
      (let ((other-id (plist-get other :id)))
        (when (and (not (equal other-id id))
                   (or (seq-some (lambda (step) (techo-queue--into-p id step))
                                 (techo-queue-steps other))
                       (and (equal (plist-get other :dependency) id)
                            (techo-queue--has-op-p (plist-get other :queue) 'replace))))
          (cl-pushnew other-id out :test #'equal))))
    (sort out #'string<)))

(defun techo-queue--dependants-on (id record context)
  "Return the nodes waiting on node ID's create, or with a step into it.
A fresh sorted list; RECORD and CONTEXT's `:records' are every node.
The model's `dependants_on', which a cancel in review orphans."
  (let ((out nil))
    (dolist (other (techo-queue--every record context))
      (when (or (seq-some (lambda (step) (techo-queue--into-p id step)) (techo-queue-steps other))
                (equal (plist-get other :dependency) id))
        (cl-pushnew (plist-get other :id) out :test #'equal)))
    (sort out #'string<)))

(defun techo-queue--waits-on-lost-p (record context)
  "Return non-nil when RECORD, at rest, has a step queued waiting on a node lost.
CONTEXT's `:records' are the other nodes."
  (and (eq (plist-get record :state) 'idle)
       (seq-some (lambda (step)
                   (techo-queue-lost-p (techo-queue--depends record step) record context))
                 (plist-get record :queue))))

(defun techo-queue-orphan (record context)
  "Return RECORD orphaned, when at rest a step of it waits on a node lost.
Orphaned is a review, `orphaned', for the person to cancel the step
or point it elsewhere: waiting on a node lost is never an end
\(operations.md E).  Any other record is RECORD as it is.  CONTEXT's
`:records' are the other nodes.  RECORD is not changed.  The model's
`orphan_waiters', for one node."
  (if (techo-queue--waits-on-lost-p record context)
      (techo-queue--put record :state 'review :reason 'orphaned)
    record))

(defun techo-queue--holds-kind-p (folder kind)
  "Return non-nil when a node of kind FOLDER may hold a node of KIND."
  (member kind (cdr (assoc folder techo-queue-holds))))

(defun techo-queue--loop-p (id parent record context)
  "Return non-nil when node ID is PARENT or above it in the projected tree.
Each node's parent is its projected one; a node with no record ends
the climb.  RECORD and CONTEXT as `techo-queue--record-of' has them."
  (let ((node parent) (seen nil) (loop nil))
    (while (and node (not loop) (not (member node seen)))
      (if (equal node id)
          (setq loop t)
        (push node seen)
        (let ((other (techo-queue--record-of node record context)))
          (setq node (and other (plist-get (techo-queue-projected other) :parent))))))
    loop))

(defun techo-queue-precheck (record op arg context)
  "Return why the person's command OP, with ARG, on RECORD is refused, or nil.
A step the projected state (the base, then the frozen step, then the
queue) would refuse is refused when the person gives it, not queued
\(operations.md C).  The reasons: `no-node', no record, or one dead,
purged, watched or stopped; `purge-queued', anything after a purge;
for a move, `trashed', `no-parent' (none, or one with a purge
queued), `kind' (a parent that cannot hold it), `parent-trashed' (a
parent in the server's trash as the client knows it, O2) or `loop' (a
parent it is above); for a Task command, `not-a-task', `trashed' or
`status' (a status the command cannot leave); for a lifecycle step,
`state'; for a purge or a folder purge, `depended-on', while another
node's step depends on it; for a purge, `state' (not trashed); for a
folder purge, `kind' (no folder).  OP is one of
`techo-queue-commands'.  CONTEXT's `:records' are the other nodes.
The model's `precheck'."
  (let ((id (plist-get record :id))
        (kind (plist-get record :kind)))
    (cond
     ((or (null record) (memq (plist-get record :state) '(dead purged watch stopped))) 'no-node)
     ((techo-queue--holds-purge-p record) 'purge-queued)
     (t
      (let ((projected (techo-queue-projected record)))
        (cond
         ((eq op 'move)
          (let ((parent (and arg (techo-queue--record-of arg record context))))
            (cond ((equal (plist-get projected :state) "trashed") 'trashed)
                  ((null arg) nil)
                  ((or (null parent) (techo-queue--holds-purge-p parent)) 'no-parent)
                  ((not (techo-queue--holds-kind-p
                         (plist-get (techo-queue-projected parent) :kind) kind))
                   'kind)
                  ((techo-queue--parent-trashed-p parent) 'parent-trashed)
                  ((techo-queue--loop-p id arg record context) 'loop))))
         ((memq op '(done wontdo reopen))
          (cond ((not (equal kind "task")) 'not-a-task)
                ((equal (plist-get projected :state) "trashed") 'trashed)
                ((not (member (cons (plist-get projected :status) op) techo-queue-task-steps))
                 'status)))
         ((memq op '(archive unarchive trash untrash))
          (unless (member (cons (plist-get projected :state) op) techo-queue-life-steps)
            'state))
         ((and (memq op '(purge folder-purge)) (techo-queue-dependants id record context))
          'depended-on)
         ((eq op 'purge) (unless (equal (plist-get projected :state) "trashed") 'state))
         ((eq op 'folder-purge) (unless (member kind techo-queue-folders) 'kind))))))))

;;;; The model's steps on one record

(defun techo-queue--projected-content (record)
  "Return the content RECORD's server will hold once its frozen request lands.
The model's `projected_content'."
  (let ((attempt (plist-get record :attempt)))
    (if (and (techo-queue--out-p record) (memq (techo-queue--op attempt) '(create replace)))
        (plist-get attempt :body)
      (techo-queue--content (plist-get record :base)))))

(defun techo-queue-with-slot (record seq)
  "Return (RECORD . SEQ), RECORD's content slot made whole (operations.md C).
A replace is queued, at SEQ, while the latest save differs from the
content the server will hold once the frozen request lands, and
leaves when the difference is gone; a cancelled node has none.  SEQ
is the client's step counter, moved on when the slot takes its
value; nil, not given, stops a slot to queue (`techo-queue--seq').  A
node dead, purged, watched or stopped is as it was.
Nothing is changed.  The model's `with_slot'."
  (if (memq (plist-get record :state) '(dead purged watch stopped))
      (cons record seq)
    (let* ((queue (plist-get record :queue))
           (has (techo-queue--has-op-p queue 'replace))
           (projected (techo-queue--projected-content record))
           (save (plist-get record :save))
           (want (and projected save (not (plist-get record :cancelled))
                      (not (techo-queue--same-p '(:text :mentions :tags) save projected)))))
      (cond ((and want (not has) (techo-queue--seq seq))
             (cons (techo-queue--put record :queue
                                     (append queue (list (techo-queue--step 'replace nil seq))))
                   (1+ seq)))
            ((and has (not want))
             (cons (techo-queue--put record :queue
                                     (seq-remove (lambda (step) (eq (plist-get step :op) 'replace))
                                                 queue))
                   seq))
            (t (cons record seq))))))

(defun techo-queue--drop-given (record if-match)
  "Return RECORD less its requests given up at IF-MATCH (D2).
The model's `drop_given'."
  (techo-queue--put record :given-up
                    (seq-remove (lambda (request) (equal (plist-get request :if-match) if-match))
                                (plist-get record :given-up))))

(defun techo-queue--settle (record seq synced)
  "Return (RECORD . SEQ), RECORD back at rest on its base, read under SYNCED.
A cancelled create's trash is queued at SEQ; the content slot is made
whole.  The model's `settle'."
  (let* ((record (techo-queue--put record :state 'idle :attempt nil :sends 0 :true-base nil
                                   :head nil :copy nil :reason nil :settled nil
                                   :base-mark synced :landing-taken nil))
         (base (plist-get record :base)))
    (when (and (plist-get record :cancelled) base
               (not (equal (plist-get base :state) "trashed"))
               (not (techo-queue--has-op-p (plist-get record :queue) 'trash 'purge))
               (techo-queue--seq seq))
      (setq record (techo-queue--put record :queue
                                     (append (plist-get record :queue)
                                             (list (techo-queue--step 'trash nil seq))))
            seq (1+ seq)))
    (techo-queue-with-slot record seq)))

(defun techo-queue--with-prose (record node sent)
  "Return NODE, which our write SENT made, with the prose the core has for it.
A content write's node takes the prose and links it sent.  A replay's
node comes without its body (no `:text'): for any other write its
prose is the base's when the write was sent on the base's revision,
which it did not change, or when NODE is at the base's revision.  Any
other leaves a prose the core never held: signal
`techo-queue-no-rule', for a stop, never a prose made up.  RECORD is
the node's."
  (let ((body (plist-get sent :body))
        (base (plist-get record :base)))
    (cond (body (techo-queue--put node :text (plist-get body :text)
                                  :mentions (plist-get body :mentions)))
          ((plist-member node :text) node)
          ((and base (or (equal (plist-get sent :if-match) (plist-get base :revision))
                         (eql (plist-get node :revision) (plist-get base :revision))))
           (techo-queue--put node :text (plist-get base :text)
                             :mentions (plist-get base :mentions)))
          (t (signal 'techo-queue-no-rule
                     (list 'no-body (plist-get node :revision) (plist-get sent :if-match)))))))

(defun techo-queue--adopt (record node sent)
  "Return RECORD with NODE its base: our write SENT, as the answer has it.
Its prose is the one the core holds for it (`techo-queue--with-prose').
The model's `adopt'."
  (techo-queue--put (techo-queue--drop-given record (plist-get sent :if-match))
                    :base (techo-queue--with-prose record node sent)))

(defun techo-queue--gone (record)
  "Return RECORD for a node gone: purged, if a purge of ours was due; else dead.
The model's `gone'."
  (techo-queue--put record
                    :state (if (techo-queue--has-op-p (techo-queue-steps record) 'purge)
                               'purged
                             'dead)
                    :attempt nil :queue nil :reason nil))

(defun techo-queue--recover (record sent revision)
  "Return RECORD reading the true base: our write SENT landed at REVISION.
Its copy is read, or, for a write that keeps none, its effect on the
base is the true base.  The model's `recover'."
  (let ((record (techo-queue--put (techo-queue--drop-given record (plist-get sent :if-match))
                                  :landing-taken sent)))
    (techo-queue--put
     (if (memq (techo-queue--op sent) techo-queue-copies)
         (techo-queue--put record :state 'read :copy revision :true-base nil :head nil)
       (techo-queue--put record :state 'read
                         :true-base (techo-queue--put (techo-queue-effect (plist-get record :base)
                                                                          (plist-get sent :step))
                                                      :revision revision)
                         :head nil :copy nil))
     :attempt nil :sends 0 :reason nil)))

(defun techo-queue--hold (record)
  "Return RECORD with its frozen request held back after a sync (rule 5).
The head is read again, then the lookups; given-up IDs are asked anew.
The model's `hold'."
  (techo-queue--put record :state 'read :held t :head nil :copy nil
                    :true-base (plist-get record :base)
                    :given-up (techo-queue--landed-none (plist-get record :given-up))))

(defun techo-queue--read-again (record)
  "Return RECORD's recovery begun again after a sync, keeping nothing it read.
A landing it took is held again, its request frozen again; a create's
recovery asks its given-up IDs anew, else goes again; any other reads
the head again from the base.  The model's `read_again'."
  (let ((given (techo-queue--landed-none (plist-get record :given-up)))
        (taken (plist-get record :landing-taken)))
    (cond (taken
           (techo-queue--put record :state 'read :held t :attempt taken :landing-taken nil
                             :sends 0 :head nil :copy nil
                             :true-base (plist-get record :base) :given-up given))
          ((null (plist-get record :base))
           (techo-queue--put record :state (if given 'look 'idle) :head nil :copy nil
                             :true-base nil :given-up given))
          (t (techo-queue--put record :state 'read :head nil :copy nil
                               :true-base (plist-get record :base) :given-up given)))))

(defun techo-queue--restore-learned (record synced)
  "Return RECORD once a sync showed a restore, SYNCED the mark now synced to.
A request out with another mark is held; a recovery under way begins
again; landings of given-up IDs are asked anew.  The model's `sync',
for one node."
  (cond ((and (techo-queue--out-p record)
              (not (equal (plist-get (plist-get record :attempt) :mark) synced)))
         (techo-queue--hold record))
        ((and (memq (plist-get record :state) '(read look)) (not (plist-get record :held)))
         (techo-queue--read-again record))
        ((seq-some (lambda (request) (plist-get request :landed)) (plist-get record :given-up))
         (techo-queue--put record :given-up
                           (techo-queue--landed-none (plist-get record :given-up))))
        (t record)))

;;;; Sends

(defun techo-queue--freeze (record step rid synced)
  "Return RECORD with STEP frozen as a request with the ID RID, sent once.
A move-children call takes no ID.  Its copies carry the base's mark,
a create's SYNCED (rule 2); it keeps the node as it was (rule 5).
The model's `freeze'."
  (let* ((op (plist-get step :op))
         (rid (and (not (eq op 'children)) rid))
         (base (plist-get record :base))
         (sent (list :rid rid :step step :if-match (plist-get base :revision)
                     :body (and (memq op '(create replace)) (plist-get record :save))
                     :landed nil :carrier nil
                     :mark (if base (plist-get record :base-mark) synced)
                     :was base)))
    (techo-queue--put record :state 'out :attempt sent :sends 1
                      :queue (seq-remove (lambda (other) (eq other step))
                                         (plist-get record :queue))
                      :freezes (+ (or (plist-get record :freezes) 0) (if rid 1 0))
                      :reason nil)))

(defun techo-queue--dispatched (record context)
  "Return RECORD with the step it may send now frozen, CONTEXT the event's.
Nothing while a sync is due.  A re-check due is no send: the dispatch
is the re-check's (`techo-queue--event-taken').  The model's
`dispatches', for one node."
  (if (techo-queue--syncing-p context)
      record
    (let ((step (car (techo-queue-eligible record context))))
      (unless step
        (signal 'techo-queue-no-rule (list 'dispatch (cdr (techo-queue-eligible record context)))))
      ;; A re-check is read, never sent: the dispatch is the re-check's.
      (when (eq (plist-get step :op) 'recheck)
        (signal 'techo-queue-no-rule (list 'dispatch 'recheck)))
      (unless (or (eq (plist-get step :op) 'children) (plist-get context :rid-new))
        (signal 'techo-queue-no-rule (list 'dispatch 'no-request-id)))
      (techo-queue--freeze record step (plist-get context :rid-new)
                           (techo-queue--synced context)))))

(defun techo-queue--timed-out (record context)
  "Return RECORD after its request's timeout, CONTEXT the event's.
Sent again, or stalled once its budget is spent; nothing while a sync
is due.  The model's `resends'."
  (cond ((techo-queue--syncing-p context) record)
        ((>= (or (plist-get record :sends) 0) techo-queue-attempt-budget)
         (techo-queue--put record :state 'stalled))
        (t (techo-queue--put record :sends (1+ (or (plist-get record :sends) 0))))))

(defun techo-queue--resumed (record context)
  "Return RECORD resumed by the person after a stall, CONTEXT the event's.
Sent again at once, or, while a sync is due, out to go on its timer
once the sync decides.  The model's `resends'."
  (techo-queue--put record :state 'out :sends (if (techo-queue--syncing-p context) 0 1)))

;;;; Answers

(defun techo-queue--applied-p (answer)
  "Return non-nil when ANSWER is a write applied, or a replay of one."
  (or (memq (plist-get answer :status) techo-queue-applied) (plist-get answer :replayed)))

(defun techo-queue--purged-replay-p (answer)
  "Return non-nil when ANSWER replays a write to a node since purged."
  (and (plist-get answer :replayed) (null (plist-get answer :node))))

(defun techo-queue--past-p (answer)
  "Return non-nil when ANSWER replays a write the node has moved past."
  (and (plist-get answer :replayed) (plist-get answer :node)
       (not (eql (plist-get (plist-get answer :node) :revision)
                 (plist-get answer :revision)))))

(defun techo-queue-answer-event (answer)
  "Return the event ANSWER is, decoded: what it is about, not its status alone.
The model's `queue_answer_event' in `.plans/machine_traces.py'."
  (let ((status (plist-get answer :status))
        (code (plist-get answer :code)))
    (cond ((plist-get answer :replayed) 'replayed)
          ((memq status techo-queue-applied) 'applied)
          ((equal code "restored") 'restored)
          ((eql status 412) 'precondition-failed)
          ((eql status 404) 'not-found)
          ((equal code "request_id_reused") 'request-id-reused)
          ((equal code "has_children") 'has-children)
          (t 'refused))))

(defun techo-queue--stale-copy-p (record answer synced)
  "Return non-nil when ANSWER answers RECORD's request sent with an old mark.
Its frozen request, still out and not held, whose copies carry a mark
other than SYNCED.  The model's `stale_copy'."
  (let ((attempt (plist-get record :attempt)))
    (and attempt (equal (plist-get attempt :rid) (plist-get answer :rid))
         (not (equal (plist-get attempt :mark) synced))
         (not (plist-get record :held))
         (memq (plist-get record :state) '(out stalled)))))

(defun techo-queue--give-up (record sent)
  "Return RECORD's given-up requests with SENT, when it has an ID (D1)."
  (append (plist-get record :given-up) (and (plist-get sent :rid) (list sent))))

(defun techo-queue--on-live (record seq answer synced)
  "Return (RECORD . SEQ) after ANSWER to RECORD's own live request.
SYNCED is the mark synced to.  The model's `on_live'."
  (let* ((sent (plist-get record :attempt))
         (step (plist-get sent :step))
         (status (plist-get answer :status))
         (code (plist-get answer :code)))
    (cond
     ((and (eql status 409) (equal code "request_id_reused"))
      (cons (techo-queue--put record :state 'stopped :reason 'request_id_reused :attempt nil)
            seq))
     ((techo-queue--purged-replay-p answer) (cons (techo-queue--gone record) seq))
     ((techo-queue--applied-p answer)
      (cond ((eq (plist-get step :op) 'purge)
             (cons (techo-queue--put record :state 'purged :attempt nil :queue nil) seq))
            ((techo-queue--past-p answer)
             (cons (techo-queue--recover record sent (plist-get answer :revision)) seq))
            (t (techo-queue--settle (techo-queue--adopt record (plist-get answer :node) sent)
                                    seq synced))))
     ((eql status 412)
      ;; Echoed: final.  It did not land and never will.
      (let ((record (techo-queue--put record :attempt nil :sends 0
                                      :queue (cons step (plist-get record :queue)))))
        (cons (cond ((not (eq (plist-get step :op) 'create))
                     (techo-queue--put record :state 'read :true-base (plist-get record :base)
                                       :head nil))
                    ((plist-get record :given-up)
                     (techo-queue--put record :state 'look :reason nil))
                    (t (techo-queue--put record :state 'review :reason 'identity)))
              seq)))
     ((eql status 404) (cons (techo-queue--gone record) seq))
     ((and (eql status 409) (equal code "has_children") (plist-get step :grp)
           (< (or (plist-get record :loops) 0) techo-queue-attempt-budget))
      ;; A folder purge's DELETE refused: its loop goes back ahead of it.
      (let ((grp (plist-get step :grp)))
        (techo-queue-with-slot
         (techo-queue--put record :state 'idle :attempt nil :sends 0
                           :queue (append (list (techo-queue--step 'untrash nil 0 grp)
                                                (techo-queue--step 'children (plist-get step :arg)
                                                                   0 grp)
                                                (techo-queue--step 'trash nil 0 grp)
                                                step)
                                          (plist-get record :queue))
                           :given-up (techo-queue--give-up record sent)
                           :loops (1+ (or (plist-get record :loops) 0)))
         seq)))
     ((eql status 409)
      (techo-queue-with-slot
       (techo-queue--put record :state 'refused :reason (and code (intern code)) :attempt nil
                         :sends 0 :queue (cons step (plist-get record :queue))
                         :given-up (techo-queue--give-up record sent))
       seq))
     (t (signal 'techo-queue-no-rule (list 'answer status code))))))

(defun techo-queue--on-children (record seq answer synced)
  "Return (RECORD . SEQ) after ANSWER to RECORD's move-children call.
Called again until it moves none; a child it cannot move is for a
person.  SYNCED is the mark synced to.  The model's `on_children',
for the folder (its children's re-checks are their own steps)."
  (if (not (eql (plist-get answer :status) 200))
      (techo-queue--on-live record seq answer synced)
    (let* ((step (plist-get (plist-get record :attempt) :step))
           (record (techo-queue--put record :state 'idle :attempt nil :sends 0))
           (again (cons step (plist-get record :queue))))
      (cons (cond ((> (or (plist-get answer :moved) 0) 0)
                   (techo-queue--put record :queue again))
                  ((> (or (plist-get answer :left) 0) 0)
                   (techo-queue--put record :state 'review :reason 'has_children :queue again))
                  (t record))
            seq))))

(defun techo-queue--learn-review (record answer)
  "Return RECORD's review, a late ANSWER to its request having landed.
An unresolved review is settled; the queue's re-check decides it.
The model's `learn_review'."
  (if (techo-queue--purged-replay-p answer)
      (techo-queue--gone record)
    (let* ((sent (plist-get record :attempt))
           (step (plist-get sent :step))
           (node (and (not (techo-queue--past-p answer)) (plist-get answer :node)))
           (true-base (and node (techo-queue--with-prose record node sent)))
           (copy (and (null true-base) (memq (plist-get step :op) techo-queue-copies)
                      (plist-get answer :revision))))
      (when (and (null true-base) (null copy))
        (setq true-base (techo-queue--put (techo-queue-effect (plist-get record :base) step)
                                          :revision (plist-get answer :revision))))
      (techo-queue--put record
                        :settled (or (eq (plist-get record :reason) 'unresolved)
                                     (plist-get record :settled))
                        :true-base true-base :copy copy
                        :queue (seq-remove (lambda (other) (techo-queue--same-step-p other step))
                                           (plist-get record :queue))
                        :attempt nil :landing-taken sent))))

(defun techo-queue--on-late (record seq answer given synced)
  "Return (RECORD . SEQ) after a late applied ANSWER for GIVEN, a request given up.
While a request is out or a recovery under way, it is marked landed,
for the give-up rule; a review learns it is settled; at rest it is the
base, and a refused step's own landing ends the refusal.  SYNCED is
the mark synced to.  The model's `on_late'."
  (let* ((state (plist-get record :state))
         (base (plist-get record :base))
         (step (plist-get given :step))
         (rid (plist-get given :rid))
         (revision (plist-get answer :revision))
         (past (techo-queue--past-p answer)))
    (cl-flet ((landed (mark)
                (techo-queue--put record :given-up
                                  (mapcar (lambda (request)
                                            (if (equal (plist-get request :rid) rid)
                                                (techo-queue--put request :landed
                                                                  (or mark (plist-get request :landed)))
                                              request))
                                          (plist-get record :given-up)))))
      (cond
       ((techo-queue--purged-replay-p answer) (cons (techo-queue--gone record) seq))
       ((memq state '(out read look stalled))
        (cons (landed (or (and (not past) (plist-get answer :node))
                          (and base (techo-queue--put (techo-queue-effect base step)
                                                      :revision revision))))
              seq))
       ((eq state 'review)
        (cons (techo-queue--put record :settled
                                (and (or (memq (plist-get record :reason) '(unresolved identity))
                                         (plist-get record :settled))
                                     t))
              seq))
       (t
        (let* ((queue (plist-get record :queue))
               (own (and queue (techo-queue--same-step-p (car queue) step)))
               (stays (and (eq state 'refused) (not own))))
          (if (and stays past)
              (cons (landed (techo-queue--put (techo-queue-effect base step) :revision revision))
                    seq)
            (let* ((queue (if own (cdr queue) queue))
                   (queue (if base queue
                            (seq-remove (lambda (other) (eq (plist-get other :op) 'create)) queue)))
                   (rest (techo-queue--put record :queue queue :state 'idle :reason nil
                                           :given-up (and base (plist-get record :given-up)))))
              (if past
                  (cons (techo-queue--recover rest given revision) seq)
                (let ((settled (techo-queue--settle
                                (techo-queue--adopt rest (plist-get answer :node) given)
                                seq synced)))
                  (if stays
                      (cons (techo-queue--put (car settled) :state 'refused
                                              :reason (plist-get record :reason))
                            (cdr settled))
                    settled)))))))))))

(defun techo-queue--answered (record seq context)
  "Return (RECORD . SEQ) after CONTEXT's `:answer' to RECORD's node.
An answer whose mark sets it aside (`:mark-facts') changes nothing; a
412 `restored' to a request sent with an old mark holds it.  The
model's `judge_mark' and `on_answer', for the node."
  (let* ((answer (plist-get context :answer))
         (synced (techo-queue--synced context))
         (state (plist-get record :state))
         (attempt (plist-get record :attempt))
         (rid (plist-get answer :rid))
         (own (and attempt (equal (plist-get attempt :rid) rid))))
    (cond
     ((seq-intersection (plist-get context :mark-facts) '(syncing mark-old mark-new))
      (cons record seq))
     ((equal (plist-get answer :code) "restored")
      (cons (if (techo-queue--stale-copy-p record answer synced) (techo-queue--hold record) record)
            seq))
     ((memq state '(dead purged stopped)) (cons record seq))
     ((and own (memq state '(out stalled)))
      (if (eq (techo-queue--op attempt) 'children)
          (techo-queue--on-children record seq answer synced)
        (techo-queue--on-live record seq answer synced)))
     ((or (not (techo-queue--applied-p answer)) (null rid)) (cons record seq))
     ((and own (eq state 'review)) (cons (techo-queue--learn-review record answer) seq))
     (t (let ((given (seq-find (lambda (request) (equal (plist-get request :rid) rid))
                               (plist-get record :given-up))))
          (if given
              (techo-queue--on-late record seq answer given synced)
            (cons record seq)))))))

;;;; Reads, lookups and Decide

(defun techo-queue--head (context)
  "Return what CONTEXT's read of the node found: the node, `purged', or nil.
Signal `techo-queue-not-given' when CONTEXT holds no read of it."
  (unless (plist-member context :head)
    (signal 'techo-queue-not-given (list 'head)))
  (plist-get context :head))

(defun techo-queue--live (context)
  "Return the node CONTEXT's read found, or nil when there is none."
  (let ((head (techo-queue--head context)))
    (and (consp head) head)))

(defun techo-queue--purged-p (context)
  "Return non-nil when CONTEXT's read found the node purged."
  (eq (techo-queue--head context) 'purged))

(defun techo-queue--lookup (context rid)
  "Return CONTEXT's lookup of RID, (REVISION . NODE), or nil when unknown.
Signal `techo-queue-not-given' when CONTEXT holds no lookup of RID."
  (and rid
       (let ((entry (assoc rid (plist-get context :found))))
         (unless entry (signal 'techo-queue-not-given (list 'lookup rid)))
         (cdr entry))))

(defun techo-queue--copy-at (context revision)
  "Return the copy at REVISION CONTEXT's read found, or nil for none kept.
Signal `techo-queue-not-given' when CONTEXT holds no read of it."
  (let ((entry (assoc revision (plist-get context :copy))))
    (unless entry (signal 'techo-queue-not-given (list 'copy revision)))
    (cdr entry)))

(defun techo-queue--unsettled (record)
  "Return RECORD's given-up requests sent at its base's revision.
The model's `unsettled'."
  (let ((revision (plist-get (plist-get record :base) :revision)))
    (seq-filter (lambda (request) (equal (plist-get request :if-match) revision))
                (plist-get record :given-up))))

(defun techo-queue--asked (record)
  "Return the given-up request the give-up rule asks about for RECORD.
The first at the base still unsettled; signal `techo-queue-no-rule'
when there is none, as the model's `look' would fail."
  (or (car (techo-queue--unsettled record))
      (signal 'techo-queue-no-rule (list 'look 'nothing-to-ask))))

(defun techo-queue--held-request (record)
  "Return RECORD's request held after a sync, its frozen one.
Signal `techo-queue-no-rule' when it has none, as the model's
`look_held' would fail."
  (or (plist-get record :attempt)
      (signal 'techo-queue-no-rule (list 'look 'nothing-held))))

(defun techo-queue--head-of (record)
  "Return the head RECORD's read stored, or nil for none."
  (let ((head (plist-get record :head)))
    (and (consp head) head)))

(defun techo-queue--landed-node (record revision)
  "Return the node a given-up create of RECORD made at REVISION, now purged.
Its kind and REVISION, active: all the record can say of it."
  (list :kind (plist-get record :kind) :revision revision :state "active" :parent nil
        :text "" :mentions nil :tags nil :status nil))

(defun techo-queue--decide (record seq synced)
  "Return (RECORD . SEQ) once RECORD is rebased onto its head (D).
The fields by `techo-queue-rebase'; the content by the merge; a
conflict is for a person.  SYNCED is the mark synced to.  The model's
`decide'."
  (let ((head (plist-get record :head))
        (true-base (plist-get record :true-base)))
    (pcase (techo-queue-rebase true-base head (plist-get record :queue))
      (`(:gone) (cons (techo-queue--gone record) seq))
      (`(:review ,field)
       (cons (techo-queue--put record :state 'review :reason field :settled nil) seq))
      (`(:keep ,keep)
       (let* ((save (plist-get record :save))
              (merged (and save (techo-queue--merge-content true-base save head))))
         (if (and save (null merged))
             (cons (techo-queue--put record :state 'review :reason 'prose :settled nil) seq)
           (techo-queue--settle (techo-queue--put record :base head :save merged :queue keep
                                                  :given-up nil)
                                seq synced)))))))

(defun techo-queue--read (record seq context)
  "Return (RECORD . SEQ) after CONTEXT's read: the copy still due, then the head.
Held after a sync: the head, then the lookups.  A head with given-up
IDs at the base still to ask goes to them (rule 9); else Decide.  The
model's `read'."
  (let ((live (techo-queue--live context))
        (synced (techo-queue--synced context)))
    (if (plist-get record :held)
        (cons (techo-queue--put record :state 'look :head (or live 'gone)) seq)
      (catch 'done
        (when (plist-get record :copy)
          (let ((got (and live (techo-queue--copy-at context (plist-get record :copy)))))
            (unless got
              ;; A content write always keeps its copy: purged.
              (throw 'done (cons (techo-queue--gone record) seq)))
            (setq record (techo-queue--put record :true-base got :copy nil))))
        (setq record (techo-queue--put record :head (or live 'gone)))
        (let ((true-base (plist-get record :true-base)))
          (if (and live true-base (techo-queue--unsettled record)
                   (eql (plist-get true-base :revision)
                        (or (plist-get (plist-get record :base) :revision) 0)))
              (cons (techo-queue--put record :state 'look) seq)
            (techo-queue--decide record seq synced)))))))

(defun techo-queue--look-held (record seq context)
  "Return (RECORD . SEQ) after one lookup of a request held after a sync (rule 5).
Every given-up ID's first, then the frozen request's.  Found: it
landed.  Unknown: it never lands; on the node as it was it goes again
with the new mark, else it is lost to the restore, as after a 412.
CONTEXT holds the read's data.  The model's `look_held'."
  (let* ((synced (techo-queue--synced context))
         (base (plist-get record :base))
         (given (plist-get record :given-up))
         (pending (seq-find (lambda (request)
                              (and (null (plist-get request :landed)) (plist-get request :rid)))
                            given)))
    (if pending
        (let* ((rid (plist-get pending :rid))
               (found (techo-queue--lookup context rid)))
          (cons (techo-queue--put
                 record :given-up
                 (if (null found)
                     (seq-remove (lambda (request) (equal (plist-get request :rid) rid)) given)
                   (let ((mark (or (cdr found)
                                   (if base
                                       (techo-queue--put (techo-queue-effect
                                                          base (plist-get pending :step))
                                                         :revision (car found))
                                     (techo-queue--landed-node record (car found))))))
                     (mapcar (lambda (request)
                               (if (equal (plist-get request :rid) rid)
                                   (techo-queue--put request :landed mark)
                                 request))
                             given))))
                seq))
      (let* ((sent (techo-queue--held-request record))
             (step (plist-get sent :step))
             (op (plist-get step :op))
             (again (cons step (plist-get record :queue))))
        (if (seq-some (lambda (request) (plist-get request :landed)) given)
            ;; A given-up write landed and took the base's revision: the
            ;; held request never lands.  The give-up rule reads.
            (cons (techo-queue--put record :held nil :attempt nil :sends 0 :queue again
                                    :state 'look)
                  seq)
          (let ((found (techo-queue--lookup context (plist-get sent :rid))))
            (if found
                (let ((record (techo-queue--put record :held nil)))
                  (cons (cond ((null (cdr found)) (techo-queue--gone record))
                              ((eq op 'create)
                               (techo-queue--put record :state 'read :copy 1 :head nil :attempt nil
                                                 :sends 0 :landing-taken sent))
                              (t (techo-queue--recover record sent (car found))))
                        seq))
              (let ((head (techo-queue--head-of record)))
                (if (if (eq op 'create)
                        (and (null head) (null (plist-get sent :was))
                             (not (techo-queue--purged-p context)))
                      (techo-queue--same-node-p head (plist-get sent :was)))
                    ;; The node as it was: the same request goes again, with
                    ;; the new mark, from that revision read again.
                    (cons (techo-queue--put record :state 'out :held nil :sends 0 :head nil
                                            :true-base nil
                                            :attempt (techo-queue--put sent :mark synced)
                                            :base-mark synced)
                          seq)
                  (let ((record (techo-queue--put record :held nil :attempt nil :sends 0
                                                  :queue again)))
                    (if (eq op 'create)
                        (cons (techo-queue--put record :state 'review :reason 'identity) seq)
                      (techo-queue--decide (techo-queue--put record :true-base
                                                             (plist-get sent :was))
                                           seq synced))))))))))))

(defun techo-queue--look (record seq context)
  "Return (RECORD . SEQ) after the give-up rule's one lookup, with CONTEXT's data.
About the first given-up ID at the base still unsettled.  Unknown: it
never lands, and the next is asked, or Decide; found: it is the true
base.  Held after a sync: `techo-queue--look-held'.  The model's
`look'."
  (if (plist-get record :held)
      (techo-queue--look-held record seq context)
    (let* ((synced (techo-queue--synced context))
           (base (plist-get record :base))
           (asked (techo-queue--asked record))
           (step (plist-get asked :step))
           (landed (plist-get asked :landed))
           (found (if landed
                      (list (plist-get landed :revision))
                    (techo-queue--lookup context (plist-get asked :rid)))))
      (if (null found)
          (let ((record (techo-queue--put record :given-up
                                          (seq-remove (lambda (request)
                                                        (equal (plist-get request :rid)
                                                               (plist-get asked :rid)))
                                                      (plist-get record :given-up)))))
            (cond ((techo-queue--unsettled record) (cons record seq))
                  ((null base)
                   ;; No ID of ours made the node; but with none there now,
                   ;; nor ever purged, the 412 was the replaced database's.
                   (cons (if (and (null (techo-queue--live context))
                                  (not (techo-queue--purged-p context)))
                             (techo-queue--put record :state 'idle :head nil)
                           (techo-queue--put record :state 'review :reason 'identity))
                         seq))
                  (t (techo-queue--decide record seq synced))))
        (let* ((revision (car found))
               (queue (plist-get record :queue))
               (queue (if (and queue (techo-queue--same-step-p (car queue) step)) (cdr queue) queue)))
          (if (null base)
              ;; A given-up create made the node: ours.  Revision 1, then the head.
              (cons (techo-queue--put record :given-up nil :state 'read :copy 1 :head nil
                                      :queue (seq-remove (lambda (other)
                                                           (eq (plist-get other :op) 'create))
                                                         queue)
                                      :landing-taken asked)
                    seq)
            (let ((record (techo-queue--put (techo-queue--drop-given
                                             record (plist-get asked :if-match))
                                            :queue queue)))
              (if (memq (plist-get step :op) techo-queue-copies)
                  (let ((got (techo-queue--copy-at context revision)))
                    (if got
                        (techo-queue--decide (techo-queue--put record :true-base got) seq synced)
                      (cons (techo-queue--gone record) seq)))
                (techo-queue--decide
                 (techo-queue--put record :true-base
                                   (techo-queue--put (techo-queue-effect base step)
                                                     :revision revision))
                 seq synced)))))))))

(defun techo-queue--ask (record seq context)
  "Return (RECORD . SEQ) after a watched create's lookups, with CONTEXT's data.
Found: the node is ours, and the trash follows; found purged: dead.
The model's `watch'."
  (let ((synced (techo-queue--synced context)))
    (catch 'done
      (dolist (given (plist-get record :given-up))
        (let ((found (techo-queue--lookup context (plist-get given :rid))))
          (cond ((and found (cdr found))
                 (throw 'done
                        (techo-queue--settle
                         (techo-queue--adopt (techo-queue--put record :state 'idle :given-up nil
                                                               :queue nil)
                                             (cdr found) given)
                         seq synced)))
                (found
                 (throw 'done (cons (techo-queue--put record :state 'dead :given-up nil) seq))))))
      (cons record seq))))

;;;; A person's commands (operations.md C, F, J)

(defun techo-queue--command (context)
  "Return CONTEXT's command, the person's, or signal `techo-queue-not-given'."
  (or (plist-get context :command) (signal 'techo-queue-not-given (list 'command))))

(defun techo-queue--queue-step (record step seq)
  "Return (RECORD . SEQ), STEP queued last in RECORD at SEQ, the counter moved on.
The model's `queue_step'."
  (techo-queue--seq seq)
  (cons (techo-queue--put record :queue (append (plist-get record :queue)
                                                (list (techo-queue--put step :seq seq))))
        (1+ seq)))

(defun techo-queue--parent-trashed-p (folder)
  "Return non-nil when FOLDER, a record, is in the server's trash, as known here.
Its projected state is trashed: its base trashed with no untrash of
ours queued, or a trash of ours queued.  A create or a move into it is
refused at the command (the owner's decision O2, 2026-12-19); one
queued before it was trashed still waits (operations.md E).  The
model's `parent_trashed'."
  (equal (plist-get (techo-queue-projected folder) :state) "trashed"))

(defun techo-queue--make-refused-p (kind parent context)
  "Return non-nil when a node of KIND made under PARENT is refused at the command.
PARENT is none of ours, cannot hold KIND, has a purge queued, or is in
the server's trash as the client knows it (O2); nil, the top level,
refuses nothing.  CONTEXT's `:records' are the nodes.  The model's
`make_refused'."
  (and parent
       (let ((folder (techo-queue--record-of parent nil context)))
         ;; A parent with no record has no kind, and holds none.
         (or (not (techo-queue--holds-kind-p (plist-get folder :kind) kind))
             (techo-queue--holds-purge-p folder)
             (techo-queue--parent-trashed-p folder)))))

(defun techo-queue--made (seq context)
  "Return (RECORD . SEQ) for the node of CONTEXT's command, or (nil . SEQ).
A make: the node's record, its save as given, its create queued at
SEQ, its base read under the mark synced to; but nothing when the
parent refuses it at the command (`techo-queue--make-refused-p').  A
promotion's Task: made the same way, a Task to do, its parent
unchecked (operations.md E).  The model's `user', for `make' and for
`promote''s Task."
  (let* ((command (techo-queue--command context))
         (promote (eq (plist-get command :op) 'promote))
         (kind (if promote "task" (techo-queue--given command :kind 'command)))
         (parent (techo-queue--given command :parent 'command)))
    (if (and (not promote) (techo-queue--make-refused-p kind parent context))
        (cons nil seq)
      (techo-queue--queue-step
       (list :id (techo-queue--given command (if promote :task :id) 'command)
             :machine 'queue :kind kind :base nil
             :save (techo-queue--given command (if promote :task-save :save) 'command) :queue nil
             :state 'idle :attempt nil :sends 0 :given-up nil :reason nil :true-base nil
             :head nil :copy nil :freezes 0 :dependency nil
             :task-status (if promote "TODO" (techo-queue--given command :status 'command))
             :cancelled nil :settled nil :loops 0 :base-mark (techo-queue--synced context)
             :held nil :landing-taken nil)
       (techo-queue--step 'create parent) seq))))

(defun techo-queue--saved (record seq context)
  "Return (RECORD . SEQ) after a save of CONTEXT's command: the latest save.
The content slot is made whole at SEQ.  A watched create, cancelled by
the person, keeps the save in its file and takes nothing: RECORD is as
it was, so the watch keeps its one job, a trash if a copy of the create
landed.  A Dead node takes the save as its latest and queues nothing,
for nothing is sent for it; a re-key carries it (M3e0, D4; the queue
table's row since M3e3).  A node with no record, or purged, stopped or
cancelled, takes no save: signal `techo-queue-no-rule'.  The model's
`user', for `save'."
  (let ((command (techo-queue--command context)))
    (cond
     ((and record (eq (plist-get record :state) 'watch)) (cons record seq))
     ((and record (eq (plist-get record :state) 'dead))
      (cons (techo-queue--put record :save (techo-queue--given command :save 'command)) seq))
     ((or (null record) (memq (plist-get record :state) '(purged stopped))
          (plist-get record :cancelled))
      (signal 'techo-queue-no-rule (list 'save (plist-get record :state))))
     (t (techo-queue-with-slot (techo-queue--put record :save
                                                 (techo-queue--given command :save 'command))
                               seq)))))

(defun techo-queue--promoted (record seq context)
  "Return (RECORD . SEQ), RECORD's Note promoted by CONTEXT's command.
Its save stripped as given, its next content step waiting on the
Task's create, the content slot made whole at SEQ, the counter the
Task's make left.  The model's `user', for `promote''s Note."
  (let ((command (techo-queue--command context)))
    (unless record (signal 'techo-queue-no-rule (list 'promote 'none)))
    (techo-queue-with-slot (techo-queue--put record
                                             :save (techo-queue--given command :save 'command)
                                             :dependency (techo-queue--given command :task 'command))
                           seq)))

(defun techo-queue--commanded (record seq context)
  "Return (RECORD . SEQ) after CONTEXT's command queues a step on RECORD.
Refused at the command (`techo-queue-precheck'), nothing changes.  A
folder purge is one compound, its steps sharing the group SEQ: untrash
first when the folder is projected trashed, then move-children to its
own parent, trash, and DELETE, which keeps the loop's target.  Any
other command queues its step, a move with its new parent.  Each step
takes the counter's next value.  The model's `user', for a command."
  (let* ((command (techo-queue--command context))
         (op (plist-get command :op))
         (arg (and (eq op 'move) (techo-queue--given command :arg 'command))))
    (unless (memq op techo-queue-commands)
      (signal 'techo-queue-no-rule (list 'command op)))
    (cond
     ((techo-queue-precheck record op arg context) (cons record seq))
     ((eq op 'folder-purge)
      (let* ((projected (techo-queue-projected record))
             (parent (plist-get projected :parent))
             (out (cons record seq)))
        (dolist (step (append (and (equal (plist-get projected :state) "trashed")
                                   (list (techo-queue--step 'untrash nil 0 seq)))
                              (list (techo-queue--step 'children parent 0 seq)
                                    (techo-queue--step 'trash nil 0 seq)
                                    (techo-queue--step 'purge parent 0 seq))))
          (setq out (techo-queue--queue-step (car out) step (cdr out))))
        out))
     (t (techo-queue--queue-step record (techo-queue--step op arg) seq)))))

(defun techo-queue--cancel-review (record seq)
  "Return (RECORD . SEQ) after a cancel of RECORD's create in review.
Never sent, or an `identity' review not settled (the node is not
ours): dropped, nil.  An `orphaned' review of a create that sent
before, nothing frozen: as a refused create (operations.md F), a
watch keeps its given-up IDs, for a copy may have landed before its
parent was lost; holding none, every copy it sent is settled as never
landing, and it is dropped, nil.  An `unresolved' review not settled:
a copy of ours may have made the node, so it is watched, its frozen
request given up with the others.  Any other review is ours: it ends
as it would, and its trash follows.  The model's `cancel_review', for
the node; what depends on it is orphaned (`techo-queue-others')."
  (let ((reason (plist-get record :reason))
        (settled (plist-get record :settled))
        (attempt (plist-get record :attempt))
        (given-up (plist-get record :given-up)))
    (cons (cond
           ((and (zerop (or (plist-get record :freezes) 0)) (null attempt) (null given-up)) nil)
           ((and (eq reason 'identity) (not settled)) nil)
           ((and (eq reason 'orphaned) (null attempt))
            (and given-up
                 (techo-queue--put record :state 'watch :queue nil :cancelled t :save nil)))
           ((and (eq reason 'unresolved) (not settled))
            (techo-queue--put record :state 'watch :given-up (append given-up (and attempt (list attempt)))
                              :attempt nil :queue nil :cancelled t :save nil))
           (t (techo-queue--put record :cancelled t
                                :queue (seq-remove (lambda (step) (eq (plist-get step :op) 'replace))
                                                   (plist-get record :queue)))))
          seq)))

(defun techo-queue--cancelled (record seq context)
  "Return (RECORD . SEQ) after the person cancels RECORD's step (operations.md F).
A refused step that is no create is dropped with the rest of its
compound.  An orphaned step is dropped.  Any other cancel is of a
create: in review, `techo-queue--cancel-review'; refused while
another node's step depends on it (nothing changes); never sent,
dropped, nil; refused or at rest with nothing frozen, watched; frozen,
it runs to its answer, cancelled, and its trash follows.  A node with
no record, cancelled already, or known and none of these, takes no
cancel: signal `techo-queue-no-rule'.  CONTEXT's `:records' are the
other nodes.  The model's `cancel'."
  (let ((state (plist-get record :state))
        (queue (plist-get record :queue))
        (base (plist-get record :base)))
    (cond
     ((or (null record) (plist-get record :cancelled))
      (signal 'techo-queue-no-rule (list 'cancel state)))
     ((and (eq state 'refused) queue (not (eq (plist-get (car queue) :op) 'create)))
      (let ((grp (plist-get (car queue) :grp)))
        (techo-queue-with-slot
         (techo-queue--put record :state 'idle :reason nil
                           :queue (seq-remove (lambda (step) (and grp (eql (plist-get step :grp) grp)))
                                              (cdr queue)))
         seq)))
     ((and (eq state 'review) (eq (plist-get record :reason) 'orphaned) base)
      (techo-queue-with-slot
       (techo-queue--put record :state 'idle :reason nil
                         :queue (seq-remove (lambda (step)
                                              (techo-queue-lost-p (techo-queue--depends record step)
                                                                  record context))
                                            queue))
       seq))
     (base (signal 'techo-queue-no-rule (list 'cancel 'known)))
     ((eq state 'review) (techo-queue--cancel-review record seq))
     ((techo-queue-dependants (plist-get record :id) record context) (cons record seq))
     ((and (eq state 'idle) (null (plist-get record :attempt)) (null (plist-get record :given-up))
           (zerop (or (plist-get record :freezes) 0)))
      (cons nil seq))
     ((and (memq state '(refused idle)) (null (plist-get record :attempt)))
      (cons (techo-queue--put record :state 'watch :queue nil :cancelled t :save nil) seq))
     (t (cons (techo-queue--put record :cancelled t
                                :queue (seq-remove (lambda (step) (eq (plist-get step :op) 'replace))
                                                   queue))
              seq)))))

(defun techo-queue--retried (record)
  "Return RECORD's refused step released by the person's retry, at rest.
Its next dispatch freezes it with a new ID.  Any other record takes
no retry: signal `techo-queue-no-rule'.  The model's `user', for
`retry'."
  (unless (eq (plist-get record :state) 'refused)
    (signal 'techo-queue-no-rule (list 'retry (plist-get record :state))))
  (techo-queue--put record :state 'idle :reason nil))

(defun techo-queue--field-of (op)
  "Return the field of a step of OP: `state', `parent' or `status'; or nil."
  (let ((field (alist-get op techo-queue-fields)))
    (and field (intern (substring (symbol-name field) 1)))))

(defun techo-queue--resolved (record seq context)
  "Return (RECORD . SEQ) once the person resolves RECORD's review (J).
The head as CONTEXT's read has it now is taken: gone, the node is
gone; for `has_children', the folder purge goes on; for any other,
the steps on the field in question and a create are dropped, the
others kept, the head is the base, and its content is the save for a
prose review.  A review settled is the queue's, one `orphaned' is
cancelled or pointed elsewhere, and any other record has no review:
signal `techo-queue-no-rule'.  The model's `resolve'."
  (let ((reason (plist-get record :reason)))
    (unless (and (eq (plist-get record :state) 'review) (not (plist-get record :settled)))
      (signal 'techo-queue-no-rule (list 'resolve (plist-get record :state))))
    (let ((head (techo-queue--live context)))
      (cond
       ((null head) (cons (techo-queue--gone record) seq))
       ((eq reason 'orphaned) (signal 'techo-queue-no-rule (list 'resolve 'orphaned)))
       ((eq reason 'has_children) (cons (techo-queue--put record :state 'idle :reason nil) seq))
       (t (techo-queue--settle
           (techo-queue--put record :base head
                             :queue (seq-remove (lambda (step)
                                                  (or (eq (plist-get step :op) 'create)
                                                      (eq (techo-queue--field-of
                                                           (plist-get step :op))
                                                          reason)))
                                                (plist-get record :queue))
                             :save (if (eq reason 'prose)
                                       (techo-queue--content head)
                                     (plist-get record :save))
                             :given-up nil :attempt nil :true-base nil :head nil :reason nil)
           seq (techo-queue--synced context)))))))

;;;; The re-check (I) and other nodes' events

(defun techo-queue--rechecked (record context)
  "Return RECORD re-checked by the queue, to read and then Decide once.
A review settled is read from the true base it learnt, or its base;
a re-check queued is read from the base, its step done.  RECORD with
none due (`techo-queue--recheck-due') signals `techo-queue-no-rule'.
CONTEXT as `techo-queue-eligible' has it.  The model's `dispatches',
for a re-check."
  (pcase (techo-queue--recheck-due record context)
    ('settled
     (let ((record (techo-queue--put record :state 'read :head nil :reason nil)))
       (if (or (plist-get record :true-base) (plist-get record :copy))
           record
         (techo-queue--put record :true-base (plist-get record :base)))))
    ('queued
     (let ((step (car (techo-queue-eligible record context))))
       (techo-queue--put record :state 'read :true-base (plist-get record :base) :head nil
                         :queue (seq-remove (lambda (other) (eq other step))
                                            (plist-get record :queue)))))
    (_ (signal 'techo-queue-no-rule (list 'recheck (plist-get record :state))))))

(defun techo-queue--orphan-due-p (record context)
  "Return non-nil when RECORD, at rest, depends on a node lost or cancelled.
The nodes it depends on: the new parent of a create, a move or a
move-children of its steps, and the Task a promotion waits on.  One
lost orphans it, the model's `orphan_waiters'; a create cancelled in
review orphans what depends on it, the model's `cancel_review': the
union of the two.  CONTEXT's `:records' are the other nodes, as they
are after the step that raised the orphan."
  (and (eq (plist-get record :state) 'idle)
       (seq-some (lambda (id)
                   (or (techo-queue-lost-p id record context)
                       (plist-get (techo-queue--record-of id record context) :cancelled)))
                 (delq nil (cons (plist-get record :dependency)
                                 (mapcar (lambda (step)
                                           (and (memq (plist-get step :op) '(create move children))
                                                (plist-get step :arg)))
                                         (techo-queue-steps record)))))))

(defun techo-queue--orphaned (record context)
  "Return RECORD, at rest, orphaned: a node it depends on is lost (E).
Or a create it depends on was cancelled in review.  Any other record
takes no such event, not at rest, or no longer depending on a node
lost, as when an orphan arrives after the node recovered: signal
`techo-queue-no-rule', a stop, for the model raises none then
\(`techo-queue--orphan-due-p').  CONTEXT's `:records' are the other
nodes after the step that raised it.  The model's `orphan' and
`orphan_waiters', for one node another node's step orphans
\(`techo-queue-others')."
  (unless (techo-queue--orphan-due-p record context)
    (signal 'techo-queue-no-rule (list 'orphaned (plist-get record :state))))
  (techo-queue--put record :state 'review :reason 'orphaned))

(defun techo-queue--child-p (record folder)
  "Return non-nil when RECORD is a child the queue re-checks under FOLDER.
Its base is under FOLDER, it is not dead, purged or watched, and no
re-check is queued for it already."
  (let ((base (plist-get record :base)))
    (and base (equal (plist-get base :parent) folder)
         (not (memq (plist-get record :state) '(dead purged watch)))
         (not (techo-queue--has-op-p (plist-get record :queue) 'recheck)))))

(defun techo-queue--recheck-queued (record context)
  "Return RECORD with a re-check queued first: CONTEXT's `:folder' moved children.
A move-children answer names no child, and one lost cannot be
replayed, so every child under the folder is read again (E).  A
record that is no such child takes no re-check: signal
`techo-queue-no-rule'.  The model's `on_children', for a child."
  (let ((folder (or (plist-get context :folder) (signal 'techo-queue-not-given (list 'folder)))))
    (unless (techo-queue--child-p record folder)
      (signal 'techo-queue-no-rule (list 'recheck-queued folder)))
    (techo-queue--put record :queue (cons (techo-queue--step 'recheck)
                                          (plist-get record :queue)))))

(defun techo-queue--carrier-marked (record context)
  "Return RECORD with each request carrying CONTEXT's `:old' tag marked a carrier.
Its frozen request and each given up whose body's tags hold the old
name, recorded before the tag command's loop finished (H).  The
model's `on_bulk', for one node."
  (unless (plist-member context :old) (signal 'techo-queue-not-given (list 'old)))
  (let ((old (plist-get context :old)))
    (cl-flet ((mark (request)
                (if (and request (member old (plist-get (plist-get request :body) :tags)))
                    (techo-queue--put request :carrier t)
                  request)))
      (techo-queue--put record :attempt (mark (plist-get record :attempt))
                        :given-up (mapcar #'mark (plist-get record :given-up))))))

(defun techo-queue--answer-to-children-p (record context)
  "Return non-nil when CONTEXT's answer to RECORD's move-children call is taken.
Not set aside for its mark, nor a 412 `restored', on a node not
dead, purged or stopped: as `techo-queue--answered' takes it."
  (let ((answer (plist-get context :answer))
        (attempt (plist-get record :attempt)))
    (and attempt (eq (techo-queue--op attempt) 'children)
         (equal (plist-get attempt :rid) (plist-get answer :rid))
         (memq (plist-get record :state) '(out stalled))
         (not (seq-intersection (plist-get context :mark-facts) '(syncing mark-old mark-new)))
         (not (equal (plist-get answer :code) "restored")))))

(defun techo-queue-others (record event context after)
  "Return the events other nodes take next because of EVENT on RECORD, in order.
Each is (ID EVENT . MORE), MORE what the event's context needs beyond
the records.  AFTER is RECORD after the step.  A move-children answer
taken re-checks each child under the folder (`recheck-queued', with
the folder); a cancel of a create in review orphans each node at rest
depending on it; and after an event of `techo-queue--orphaning-events'
each other node at rest waiting on a node now lost is orphaned.  A
node may take two events, a re-check and then an orphan, never one
event twice.  CONTEXT's `:records' are the other nodes before the
step.  The model's `on_children', `cancel_review' and
`orphan_waiters'."
  (let* ((id (or (plist-get record :id) (plist-get after :id)))
         (others (sort (copy-sequence (plist-get context :records))
                       (lambda (a b) (string< (plist-get a :id) (plist-get b :id)))))
         (now (techo-queue--indexed (list :records (append (and after (list after)) others nil))))
         (seen (make-hash-table :test #'equal))
         (out nil))
    (cl-flet ((raise (one)
                (unless (gethash one seen)
                  (puthash one t seen)
                  (push one out))))
      (when (and (memq event techo-queue-answers)
                 (techo-queue--answer-to-children-p record context))
        (dolist (other others)
          (when (techo-queue--child-p other id)
            (raise (list (plist-get other :id) 'recheck-queued :folder id)))))
      (when (and (eq event 'cancel) (eq (plist-get record :state) 'review)
                 (null (plist-get record :base)))
        (dolist (other-id (techo-queue--dependants-on id record context))
          (let ((other (techo-queue--record-of other-id nil context)))
            (when (eq (plist-get other :state) 'idle)
              (raise (list other-id 'orphaned))))))
      (when (memq event techo-queue--orphaning-events)
        (dolist (other others)
          (when (techo-queue--waits-on-lost-p other now)
            (raise (list (plist-get other :id) 'orphaned))))))
    (nreverse out)))

;;;; Facts

(defun techo-queue--decide-facts (record true-base head)
  "Return the facts of Decide for RECORD, from TRUE-BASE onto HEAD.
The model's `queue_decide_facts' in `.plans/machine_traces.py'."
  (pcase (techo-queue-rebase true-base head (plist-get record :queue))
    (`(:gone) (cons 'head-gone (and (techo-queue--has-op-p (techo-queue-steps record) 'purge)
                                    '(purge-queued))))
    (`(:review ,_) '(field-changed-both))
    (`(:keep ,keep)
     (let ((save (plist-get record :save)))
       (cond ((and save (null (techo-queue--merge-content true-base save head)))
              '(prose-conflict))
             ((and (plist-get record :cancelled)
                   (not (equal (plist-get head :state) "trashed"))
                   (not (techo-queue--has-op-p keep 'trash 'purge)))
              '(trash-owed)))))))

(defun techo-queue--read-facts (record context)
  "Return the facts of a read of RECORD's node, not held, with CONTEXT's data."
  (let ((live (techo-queue--live context))
        (true-base (plist-get record :true-base))
        (facts nil))
    (catch 'done
      (when (plist-get record :copy)
        (push 'copy-due facts)
        (let ((got (and live (techo-queue--copy-at context (plist-get record :copy)))))
          (unless got (throw 'done (cons 'copy-missing facts)))
          (setq true-base got)))
      (let ((after (techo-queue--put record :true-base true-base :copy nil
                                     :head (or live 'gone))))
        (if (and live true-base (techo-queue--unsettled after)
                 (eql (plist-get true-base :revision)
                      (or (plist-get (plist-get record :base) :revision) 0)))
            (cons 'rule-9-due facts)
          (append (techo-queue--decide-facts after true-base live) facts))))))

(defun techo-queue--held-facts (record context)
  "Return the facts of a lookup of RECORD's request held after a sync.
CONTEXT holds the read's data.  The model's `queue_held_facts' in
`.plans/machine_traces.py'."
  (let* ((given (plist-get record :given-up))
         (pending (seq-find (lambda (request)
                              (and (null (plist-get request :landed)) (plist-get request :rid)))
                            given)))
    (if pending
        (list (if (techo-queue--lookup context (plist-get pending :rid))
                  'held-given-found
                'held-given-unknown))
      (let* ((sent (techo-queue--held-request record))
             (op (techo-queue--op sent))
             (create (and (eq op 'create) '(create-step))))
        (if (seq-some (lambda (request) (plist-get request :landed)) given)
            '(held-given-landed)
          (let ((found (techo-queue--lookup context (plist-get sent :rid)))
                (head (techo-queue--head-of record)))
            (cond
             (found (append create (list (if (cdr found) 'found 'found-purged))
                            (and (memq op techo-queue-copies) '(copy-step))))
             ((if (eq op 'create)
                  (and (null head) (null (plist-get sent :was))
                       (not (techo-queue--purged-p context)))
                (techo-queue--same-node-p head (plist-get sent :was)))
              (append create '(as-it-was)))
             ((eq op 'create) create)
             (t (techo-queue--decide-facts
                 (techo-queue--put record :held nil :attempt nil :sends 0
                                   :queue (cons (plist-get sent :step) (plist-get record :queue)))
                 (plist-get sent :was) head)))))))))

(defun techo-queue--look-facts (record context)
  "Return the facts of the give-up rule's lookup for RECORD, with CONTEXT's data."
  (let* ((base (plist-get record :base))
         (asked (techo-queue--asked record))
         (step (plist-get asked :step))
         (landed (plist-get asked :landed))
         (found (if landed
                    (list (plist-get landed :revision))
                  (techo-queue--lookup context (plist-get asked :rid))))
         (head (techo-queue--head-of record)))
    (if (null found)
        (let ((rest (techo-queue--put record :given-up
                                      (seq-remove (lambda (request)
                                                    (equal (plist-get request :rid)
                                                           (plist-get asked :rid)))
                                                  (plist-get record :given-up)))))
          (cond ((techo-queue--unsettled rest) '(others-unsettled))
                ((null base)
                 (cons 'no-base (and (null (techo-queue--live context))
                                     (not (techo-queue--purged-p context))
                                     '(no-node))))
                (t (techo-queue--decide-facts rest (plist-get rest :true-base) head))))
      (let* ((queue (plist-get record :queue))
             (record (techo-queue--put record :queue
                                       (if (and queue (techo-queue--same-step-p (car queue) step))
                                           (cdr queue)
                                         queue))))
        (cons 'found
              (cond ((null base) '(no-base))
                    ((memq (plist-get step :op) techo-queue-copies)
                     (let ((got (techo-queue--copy-at context (car found))))
                       (if got
                           (techo-queue--decide-facts record got head)
                         '(copy-missing))))
                    (t (techo-queue--decide-facts
                        record (techo-queue--put (techo-queue-effect base step)
                                                 :revision (car found))
                        head))))))))

(defun techo-queue--ask-facts (record context)
  "Return the facts of a watched create's lookups for RECORD, with CONTEXT's data."
  (cl-loop for request in (plist-get record :given-up)
           for found = (techo-queue--lookup context (plist-get request :rid))
           when found return (list (if (cdr found) 'found 'found-purged))))

(defun techo-queue--answer-facts (record answer)
  "Return the facts of ANSWER to RECORD's node, whether it is live or not.
The model's `queue_answer_facts' in `.plans/machine_traces.py'."
  (let* ((attempt (plist-get record :attempt))
         (step (plist-get attempt :step))
         (op (plist-get step :op))
         (queue (plist-get record :queue))
         (rid (plist-get answer :rid))
         (status (plist-get answer :status))
         (node (plist-get answer :node))
         (applied (techo-queue--applied-p answer))
         (given (seq-find (lambda (request) (equal (plist-get request :rid) rid))
                          (plist-get record :given-up)))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (and attempt (equal (plist-get attempt :rid) rid)
                 (memq (plist-get record :state) '(out stalled)))
        (add 'live))
      (when (and applied rid) (add 'applied-for-us))
      (cond ((techo-queue--purged-replay-p answer) (add 'purged))
            ((techo-queue--past-p answer) (add 'past-revision)))
      (when (techo-queue--has-op-p (techo-queue-steps record) 'purge) (add 'purge-queued))
      (unless (plist-get record :base) (add 'no-base))
      (when (plist-get record :given-up) (add 'given-up-held))
      (when attempt
        (when (eq op 'children)
          (add 'move-children)
          (when (and (eql status 200) (numberp (plist-get answer :moved)))
            (add (cond ((> (plist-get answer :moved) 0) 'moved)
                       ((> (plist-get answer :left) 0) 'left)
                       (t 'emptied)))))
        (when (eq op 'purge) (add 'purge-step))
        (when (memq op techo-queue-copies) (add 'copy-step))
        (when (eq op 'create) (add 'create-step))
        (when (and (equal (plist-get answer :code) "has_children") (plist-get step :grp)
                   (< (or (plist-get record :loops) 0) techo-queue-attempt-budget))
          (add 'loop-again))
        (when (and (eq (plist-get record :state) 'review) (equal (plist-get attempt :rid) rid))
          (add 'review-own)))
      (when (and (plist-get record :cancelled) applied node
                 (not (equal (plist-get node :state) "trashed"))
                 (not (techo-queue--has-op-p queue 'trash 'purge)))
        (add 'trash-owed))
      (when given
        (add 'given-up)
        (when (memq (techo-queue--op given) techo-queue-copies) (add 'given-up-copy-step))
        (when (and queue (techo-queue--same-step-p (car queue) (plist-get given :step)))
          (add 'step-own))))
    (nreverse facts)))

(defun techo-queue--make-facts (context)
  "Return the facts of a make of CONTEXT's command.
Its parent refuses it at the command, or is lost, so the node is
orphaned at once; a promotion's Task is never refused."
  (let* ((command (techo-queue--command context))
         (parent (techo-queue--given command :parent 'command)))
    (cond ((and (not (eq (plist-get command :op) 'promote))
                (techo-queue--make-refused-p (techo-queue--given command :kind 'command) parent
                                             context))
           (list 'refused-at-command))
          ((techo-queue-lost-p parent nil context) (list 'waits-on-lost)))))

(defun techo-queue--command-facts (record context)
  "Return the facts of CONTEXT's command on RECORD.
Refused at the command, or, queued, waiting on a node lost: a move's
new parent, a folder purge's target."
  (let* ((command (techo-queue--command context))
         (op (plist-get command :op))
         (arg (and (eq op 'move) (techo-queue--given command :arg 'command))))
    (cond ((techo-queue-precheck record op arg context) (list 'refused-at-command))
          ((techo-queue-lost-p (pcase op
                                 ('move arg)
                                 ('folder-purge (plist-get (techo-queue-projected record) :parent)))
                               record context)
           (list 'waits-on-lost)))))

(defun techo-queue--cancel-facts (record context)
  "Return the facts of a cancel of RECORD, CONTEXT's `:records' the other nodes."
  (let ((state (plist-get record :state))
        (queue (plist-get record :queue))
        (reason (plist-get record :reason))
        (settled (plist-get record :settled))
        (facts nil))
    (when (and (eq state 'refused) queue (not (eq (plist-get (car queue) :op) 'create)))
      (push 'refused-step facts))
    (when (and (eq state 'review) (eq reason 'orphaned))
      (push 'orphaned-review facts))
    (when (plist-get record :base) (push 'has-base facts))
    (when (and (zerop (or (plist-get record :freezes) 0)) (null (plist-get record :attempt))
               (null (plist-get record :given-up)))
      (push 'never-sent facts))
    ;; An orphaned create holding given-up IDs is watched, one holding
    ;; none dropped (operations.md F, M3b1).
    (when (and (eq state 'review) (eq reason 'orphaned) (plist-get record :given-up))
      (push 'given-up-held facts))
    (when (and (eq reason 'identity) (not settled)) (push 'identity-review facts))
    (when (and (eq reason 'unresolved) (not settled)) (push 'unresolved-review facts))
    (when (techo-queue-dependants (plist-get record :id) record context) (push 'depended-on facts))
    (when (plist-get record :attempt) (push 'frozen facts))
    (nreverse facts)))

(defun techo-queue--resolve-facts (record context)
  "Return the facts of the person's resolution of RECORD, with CONTEXT's head."
  (cond ((null (techo-queue--live context))
         (cons 'head-gone (and (techo-queue--holds-purge-p record) (list 'purge-queued))))
        ((eq (plist-get record :reason) 'has_children) (list 'has-children-review))))

(defun techo-queue-facts (record event context)
  "Return the facts that hold for EVENT on RECORD, a list of symbols.
Every fact of the event's kind is worked out, live or not, from RECORD,
CONTEXT's other records, its sync record and the event's own data: a
command, an answer, a read's head, copies and lookups, and the mark
facts the caller gives.  For `restore-learned', only what the restore
holds again; for another node's event, only a landing taken.  A
dispatch with a re-check due has the re-check's.  Signal
`techo-queue-not-tabled' for an event the table has not.  The
model's facts as `.plans/machine_traces.py' exports them."
  (unless (memq event techo-queue-events)
    (signal 'techo-queue-not-tabled (list event)))
  (let ((facts nil)
        (event (techo-queue--event-taken record event context))
        (given (plist-get record :given-up))
        (mark-facts (plist-get context :mark-facts)))
    (cl-flet ((add (more) (setq facts (append facts more nil))))
      (cond
       ((eq event 'restore-learned)
        (add (append (and (null (plist-get record :base)) '(no-base))
                     (and (plist-get record :landing-taken) '(took-landing))
                     (and (plist-get record :held) '(held))
                     (and (seq-some (lambda (request) (plist-get request :landed)) given)
                          '(given-up-landed)))))
       ((memq event techo-queue-other-events)
        (when (plist-get record :landing-taken) (add '(took-landing))))
       (t
        (when record
          (unless (equal (plist-get record :base-mark) (techo-queue--synced context))
            (add '(base-mark-stale)))
          (when (plist-get record :held) (add '(held)))
          (when (plist-get record :landing-taken) (add '(took-landing))))
        (when (and (techo-queue--syncing-p context) (memq event '(dispatch timeout resume)))
          (add '(syncing)))
        (pcase event
          ('make (add (techo-queue--make-facts context)))
          ('command (add (techo-queue--command-facts record context)))
          ;; The retried step back at rest, waiting on a node lost: it is
          ;; orphaned at once (M3b1).
          ('retry (when (seq-some (lambda (step)
                                    (techo-queue-lost-p (techo-queue--depends record step)
                                                        record context))
                                  (plist-get record :queue))
                    (add '(waits-on-lost))))
          ('cancel (add (techo-queue--cancel-facts record context)))
          ('resolve (add (techo-queue--resolve-facts record context)))
          ('recheck
           (when (or (plist-get record :true-base) (plist-get record :copy))
             (add '(true-base-held))))
          ('timeout
           (when (>= (or (plist-get record :sends) 0) techo-queue-attempt-budget)
             (add '(budget-spent))))
          ((or 'read 'look 'ask)
           (add (seq-intersection mark-facts '(mark-old mark-new)))
           (add (pcase event
                  ('read (and (not (plist-get record :held))
                              (techo-queue--read-facts record context)))
                  ('look (if (plist-get record :held)
                             (techo-queue--held-facts record context)
                           (techo-queue--look-facts record context)))
                  ('ask (techo-queue--ask-facts record context)))))
          ((pred (lambda (event) (memq event techo-queue-answers)))
           (add (techo-queue--answer-facts record (plist-get context :answer)))
           (add (seq-intersection mark-facts '(syncing mark-old mark-new)))
           (let ((attempt (plist-get record :attempt)))
             (when (and attempt (not (equal (plist-get attempt :mark)
                                            (techo-queue--synced context))))
               (add '(sent-mark-stale)))))))))
    (delete-dups facts)))

;;;; A step whole

(defun techo-queue--outcome (record event context)
  "Return (RECORD . SEQ), the model's step on RECORD for EVENT, with CONTEXT.
SEQ is the client's step counter after it.  The values every effect
writes are read from it.  After an event of
`techo-queue--orphaning-events', a record at rest waiting on a node
lost is orphaned (`techo-queue-orphan')."
  (let* ((seq (plist-get context :seq))
         (event (techo-queue--event-taken record event context))
         (out (pcase event
                ((and (or 'read 'look 'ask)
                      (guard (seq-intersection (plist-get context :mark-facts)
                                               '(mark-old mark-new))))
                 ;; An atomic read's answer shows the database's mark, read with
                 ;; its data: another than the one synced to, it is set aside
                 ;; (rule 3).
                 (cons record seq))
                ('make (techo-queue--made seq context))
                ('save (techo-queue--saved record seq context))
                ('promote (techo-queue--promoted record seq context))
                ('command (techo-queue--commanded record seq context))
                ('cancel (techo-queue--cancelled record seq context))
                ('retry (cons (techo-queue--retried record) seq))
                ('resolve (techo-queue--resolved record seq context))
                ('dispatch (cons (techo-queue--dispatched record context) seq))
                ('recheck (cons (techo-queue--rechecked record context) seq))
                ('timeout (cons (techo-queue--timed-out record context) seq))
                ('resume (cons (techo-queue--resumed record context) seq))
                ('read (techo-queue--read record seq context))
                ('look (techo-queue--look record seq context))
                ('ask (techo-queue--ask record seq context))
                ('restore-learned
                 (cons (techo-queue--restore-learned record (techo-queue--synced context)) seq))
                ((pred (lambda (event) (memq event techo-queue-answers)))
                 (techo-queue--answered record seq context))
                ('orphaned (cons (techo-queue--orphaned record context) seq))
                ('recheck-queued (cons (techo-queue--recheck-queued record context) seq))
                ('carrier-marked (cons (techo-queue--carrier-marked record context) seq))
                (_ (signal 'techo-queue-not-tabled (list event))))))
    (if (and (car out) (memq event techo-queue--orphaning-events))
        (cons (techo-queue-orphan (car out) context) (cdr out))
      out)))

(defconst techo-queue--effect-keys
  '((copy . :copy) (frozen . :attempt) (head . :head) (held . :held)
    (landing-taken . :landing-taken) (reason . :reason) (save . :save)
    (settled . :settled) (true-base . :true-base) (base . :base)
    (cancelled . :cancelled) (dependency . :dependency) (base-mark . :base-mark)
    (freezes . :freezes) (given-up . :given-up) (loops . :loops) (queue . :queue)
    (request-count . :sends))
  "The key of the record each effect's stem writes.")

(defun techo-queue-apply-effects (record effects context)
  "Return (RECORD SENDS CLIENT): RECORD with EFFECTS written.
Each effect names one field: `clear-F' writes none, `set-F' and
`write-F' the value the event's step gives it, worked out from
RECORD and CONTEXT, the event (`:event') and its data, as the model
does (`techo-queue--outcome').  `keep-content-slot' writes the queue,
`new-record' the whole record the step makes, `drop-record' drops the
record (nil).  SENDS holds the frozen request once for each
`send-request'.  CLIENT is (:queue-seq SEQ), the client's step
counter, moved where the queue is written.  RECORD is copied first,
never changed.  Signal `techo-queue-not-tabled' for an effect or an
event the table has not."
  (let* ((outcome nil)
         (seq (plist-get context :seq))
         (out (copy-sequence record))
         (sends 0))
    (cl-flet ((after ()
                (or outcome
                    (setq outcome (techo-queue--outcome record (plist-get context :event)
                                                        context)))))
      (dolist (effect effects)
        (let ((name (symbol-name effect)))
          (cond
           ((eq effect 'send-request) (setq sends (1+ sends)))
           ((eq effect 'drop-record) (setq out nil))
           ((eq effect 'new-record) (setq out (copy-sequence (car (after)))))
           ((eq effect 'keep-content-slot)
            (setq out (plist-put out :queue (plist-get (car (after)) :queue))))
           ((string-match "\\`\\(set\\|clear\\|write\\)-\\(.+\\)\\'" name)
            (let ((how (match-string 1 name))
                  (key (alist-get (intern (match-string 2 name)) techo-queue--effect-keys)))
              (unless key (signal 'techo-queue-not-tabled (list effect)))
              (setq out (plist-put out key (if (equal how "clear")
                                               nil
                                             (plist-get (car (after)) key))))))
           (t (signal 'techo-queue-not-tabled (list effect))))))
      ;; A step queued takes the counter's next value: the counter moves
      ;; where the queue is written.
      (when (seq-intersection effects '(keep-content-slot write-queue))
        (setq seq (cdr (after)))))
    (list out (make-list sends (plist-get out :attempt)) (list :queue-seq seq))))

(defvar techo-queue--event-facts-cache (make-hash-table :test #'eq :weakness 'key)
  "For each table, the facts its rows name for each event, kept once read.")

(defun techo-queue--event-facts (event)
  "Return the facts the queue table's rows name for EVENT, in any state.
The table is closed over each event's facts, so these are exactly the
facts the model computes for EVENT (`.plans/machines.md')."
  (let ((by (or (gethash techo-machine-queue techo-queue--event-facts-cache)
                (let ((by (make-hash-table :test #'eq)))
                  (dolist (row (plist-get techo-machine-queue :rows))
                    (dolist (literal (nth 2 row))
                      (cl-pushnew (if (consp literal) (cadr literal) literal)
                                  (gethash (nth 1 row) by))))
                  (puthash techo-machine-queue by techo-queue--event-facts-cache)))))
    (gethash event by)))

(defun techo-queue-take (record event context)
  "Take EVENT, with CONTEXT, on RECORD, changing nothing.
Return (:record R :sends SENDS :next STATE :client CLIENT :event TAKEN
:others OTHERS), R nil when the step drops the record, TAKEN the event
taken (a dispatch with a re-check due is the re-check), OTHERS the
events it raises on other nodes (`techo-queue-others'); or (:stop
WHY) when no row takes it, the facts hold one no row names, a read or
a datum it needs was not given, or the event has no rule for the
record; or when the table's next state, or the record its effects
write, is not the one the core's own step reaches: the two must
agree, or nothing is written.  The facts are `techo-queue-facts', the
table `techo-machine-queue', the values `techo-queue-apply-effects'.
RECORD nil is a node with none.  CONTEXT's records are indexed by ID
once a step, so a step is linear in the records.

The shell commits R, CLIENT and, after taking each, the records of
the OTHERS events, in one transaction.  It takes each of OTHERS in
order, on the records as this step left them; one taken twice stops
the second time (an orphaned node is no longer at rest, a child has
its re-check queued already), so a retried transaction is safe.  A
promotion's Task `make' and Note `promote' are one transaction too.
The core never names `carrier-marked': the shell raises it on each
node when a tag command's loop finishes."
  (condition-case problem
      (let* ((context (techo-queue--indexed context))
             (event (techo-queue--event-taken record event context))
             (state (if record (plist-get record :state) 'none))
             (facts (techo-queue-facts record event context))
             (stray (seq-difference facts (techo-queue--event-facts event)))
             (step (and (not stray)
                        (condition-case nil
                            (techo-machine-step techo-machine-queue state (cons event facts))
                          (techo-machine-no-transition nil)))))
        (cond
         (stray
          (list :stop (format "no model has met `%s' with %s yet; nothing was changed"
                              event (mapconcat (lambda (fact) (format "`%s'" fact)) stray ", "))))
         ((not step)
          (list :stop (format "the queue table has no row for state `%s' and event `%s' %S; \
nothing was changed"
                              state event facts)))
         (t
          (let ((model (techo-queue--outcome record event context)))
            (pcase-let ((`(,after ,sends ,client)
                         (techo-queue-apply-effects
                          record (cdr step)
                          (append (list :event event :state state :facts facts) context))))
              (let ((after (and after (plist-put after :state (car step))))
                    (seq (plist-get client :queue-seq)))
                ;; The table's next state and effects, and the core's own
                ;; step, must leave the same record, or nothing is written.
                (if (not (and (techo-queue--same-record-p after (car model))
                              (eql seq (cdr model))))
                    (list :stop (format "the queue table takes `%s' on `%s' to `%s', the \
core's step to `%s', and their records differ; nothing was changed"
                                        event state (car step)
                                        (plist-get (car model) :state)))
                  (list :record after :sends sends :next (car step)
                        :client client :event event
                        :others (techo-queue-others record event context after)))))))))
    ((techo-queue-error techo-machine-error)
     (list :stop (format "`%s' on `%s': %s; nothing was changed"
                         event (if record (plist-get record :state) 'none)
                         (error-message-string problem))))))

(defun techo-queue--same-record-p (a b)
  "Return non-nil when records A and B are equal at every key, or both nil."
  (if (and a b)
      (let ((keys nil))
        (cl-loop for (key _) on (append a b) by #'cddr do (cl-pushnew key keys))
        (techo-queue--same-p keys a b))
    (and (null a) (null b))))

;;;; What a read reads

(defun techo-queue-reads (record event)
  "Return what EVENT takes in for RECORD from the server.
EVENT is a read, a lookup, an ask or a resolution.
A plist (:head HEAD :copy REVISION :copy-found FOUND :found IDS):
HEAD non-nil when the step reads the node now (or knows it purged);
REVISION, a copy it reads; FOUND non-nil when it reads the copy at the
revision the lookup of the first of IDS answers; IDS, the request IDs
it looks up, in the order it asks them.  The shell gathers exactly
these into the event's context (`techo-queue-take'): the step reads
nothing else, and one of them not given stops it.  Nil for another
event."
  (let* ((given (plist-get record :given-up))
         (base (plist-get record :base))
         (held (plist-get record :held))
         (head nil) (copy nil) (copy-found nil) (found nil))
    (pcase event
      ('read (setq head t copy (and (not held) (plist-get record :copy))))
      ('look
       (if held
           (let ((pending (seq-find (lambda (request)
                                      (and (null (plist-get request :landed))
                                           (plist-get request :rid)))
                                    given))
                 (sent (plist-get record :attempt)))
             (cond (pending (setq found (list (plist-get pending :rid))))
                   ((seq-some (lambda (request) (plist-get request :landed)) given))
                   (sent (setq found (and (plist-get sent :rid) (list (plist-get sent :rid)))
                               head (eq (techo-queue--op sent) 'create)))))
         (let* ((asked (car (techo-queue--unsettled record)))
                (landed (plist-get asked :landed))
                (copies (and base (memq (techo-queue--op asked) techo-queue-copies))))
           (when asked
             (setq head (null base))
             (if landed
                 (setq copy (and copies (plist-get landed :revision)))
               (setq found (list (plist-get asked :rid)) copy-found (and copies t)))))))
      ('ask (setq found (mapcar (lambda (request) (plist-get request :rid)) given)))
      ('resolve (setq head t)))
    (and (memq event '(read look ask resolve))
         (list :head head :copy copy :copy-found copy-found :found found))))

;;;; A Note seen from the queue (slice M3a4)

(defconst techo-queue-note-states
  '((create (empty . none) (queued . idle) (creating . out) (checking . read)
            (fetching . read) (looking . look) (stalled . stalled) (refused . refused)
            (merging . review) (review . review) (established . idle) (handoff . stopped))
    (upload (idle . idle) (waiting . out) (checking . read) (fetching . read) (looking . look)
            (stalled . stalled) (refused . refused) (merging . review) (review . review)
            (handoff . stopped) (dead . dead) (stopped . stopped)))
  "The queue's state for each state of a Note's create and upload machines.
A Note's request is frozen while it is out: `creating' and `waiting';
a read and a lookup after a 412 or a restore are the queue's `read'
and `look'; a merge waiting for its file, as a review, sends nothing.")

(defun techo-queue-note-step (op &optional parent)
  "Return a Note's step OP at no counter.
OP is `create', `replace' or `move', a Task command (slice M3c6) or
one of `techo-queue-life-ops' (slice M3e3).
A create names its PARENT, nil at the top level (slice M3b3), and so
does a move (slice M3b4a).  A Note keeps no queue of its own: its
steps are worked out each time (`techo-queue-note-view'), so they hold
no counter."
  (techo-queue--step op parent))

(defun techo-queue-note-node (node)
  "Return NODE, a Note's node as the shell has it, as the core's node.
The title and the body are the prose, one value, (TITLE BODY); a Note
sends no `id:' link (`:mentions' nil).  A Task's status is its props'
`status', TODO when they name none, as the guide makes a Task (slice
M3c6); any other kind has none.  The tags, the content type and the
props are as NODE has them, as are the kind, the revision, the state
and the parent: so two nodes are the same here
\(`techo-queue--same-node-p') exactly when the shell finds a node as it
was (`techo-sync--as-it-was-p').  NODE that is no node, nil or `gone',
is returned as it is.  Pure."
  (if (consp node)
      (list :kind (plist-get node :kind) :revision (plist-get node :revision)
            :state (plist-get node :state) :parent (plist-get node :parent)
            :text (list (plist-get node :title) (plist-get node :body)) :mentions nil
            :tags (plist-get node :tags)
            :status (and (equal (plist-get node :kind) "task")
                         (or (alist-get 'status (plist-get node :props)) "TODO"))
            :content-type (plist-get node :content-type) :props (plist-get node :props))
    node))

(defconst techo-queue-life-ops '(archive unarchive trash untrash purge)
  "A node's lifecycle steps: the four that change its state, and its purge.
A Note's runs in its move's record, after its content, its move and its
Task command (slice M3e3, A1): `techo-queue-note-view'.")

(defun techo-queue-note-view (record pending &optional moving status life)
  "Return RECORD, a Note's record in the shell, as a queue record.
RECORD runs on the create or the upload machine (`:machine'); the
queue table steps no Note's content (the owner's decision 2,
2026-12-18).  The view keeps no field of its own: its state is the
machine's, mapped (`techo-queue-note-states'); its base the record's
\(`techo-queue-note-node'), nil till the create is answered; its one
step a `create' while the create is not yet frozen, else the content
slot, a `replace', while PENDING, the shell's judgement that the latest
save is not agreed (`techo-sync-pending-p'); a step frozen is the
frozen request (`:attempt').  So `techo-queue-eligible' says whether
the Note's step may go, and why not: a replace on a base trashed is
`held', and a create waits on its parent's (slice M3b3), given in the
context's `:records'.  The kind is the record's: its base's, else its
latest save's (slice M3b3).  A create names the parent it was frozen
with, else the latest save's, which a save may still change: a parent
changed before the create is frozen is folded into it (the owner's
decision O7).  A Note's moves (slice M3b4a, the owner's decision O5)
run on the queue table, in a record of their own
\(`techo-queue-note-move'): their steps follow the content slot, so a
replace passes a move that waits; while one is out, refused or read,
the view is in its state, and its frozen request is the view's.  The
move the latest save asks for, MOVING, (PARENT) or nil, the shell's
judgement (`techo-sync--move-wanted'), is a step the save's
TECHO_PARENT names, given to the table when it is handed over; a
refused step goes there too.  A Task's status step (slice M3c6, the
owner's decision C6) runs in that same record, after the move: STATUS,
\(OP) or nil, the Task command the latest save's keyword asks for
\(`techo-sync--status-wanted'), so a move waiting on its new parent lets
it pass, and a base in the server's trash holds it.  A lifecycle step
\(slice M3e3, A1) runs there too, last: LIFE, (OP) or nil, OP one of
`techo-queue-life-ops', the one the record's wish asks for
\(`techo-sync--life-wanted'), so content, a move and a Task command go
first; no step passes a move waiting for it, and on a base in the
server's trash an untrash, or a purge, passes the steps held there
\(operations.md C).  A refused lifecycle step is the one LIFE asks for
now, when it asks for one.  A Note a TODO was
promoted out of (slice M3c8b) names the Task its next content step
waits for, the record's `:dependency', till that Task's create is
applied (operations.md E, D9): its replace waits then, and its create,
which carries the link, waits for nothing (A11).
Pure."
  (let* ((create (not (eq (plist-get record :machine) 'upload)))
         (states (alist-get (if create 'create 'upload) techo-queue-note-states))
         (state (alist-get (plist-get record :state) states))
         (base (plist-get record :base))
         (op (if (and create (null base)) 'create 'replace))
         (parent (and (eq op 'create)
                      (plist-get (or (plist-get record :frozen) (plist-get record :save))
                                 :parent)))
         (attempt (plist-get record :attempt))
         (move (and (not create) (techo-queue-note-move record moving status life)))
         (busy (and move (not (eq (plist-get move :state) 'idle)))))
    (list :id (plist-get record :id)
          :kind (plist-get (or base (plist-get record :save)) :kind)
          :base (techo-queue-note-node base)
          :save (techo-queue--content (techo-queue-note-node (plist-get record :save)))
          :queue (append (cond ((eq state 'out) nil)
                               ((eq op 'create) (list (techo-queue-note-step 'create parent)))
                               (pending (list (techo-queue-note-step 'replace))))
                         (or (plist-get move :queue)
                             (append (and moving (list (techo-queue-note-step 'move (car moving))))
                                     (and status (list (techo-queue-note-step (car status))))
                                     (and life (list (techo-queue-note-step (car life)))))))
          :state (if busy (plist-get move :state) state)
          :attempt (cond (busy (plist-get move :attempt))
                         ((eq state 'out)
                          (list :rid (if create (plist-get record :rid) (plist-get attempt :rid))
                                :step (techo-queue-note-step op parent)
                                :if-match (plist-get attempt :if-match))))
          :sends (or (plist-get (if busy move record) :sends) 0)
          :given-up (plist-get (if busy move record) :given-up)
          :base-mark (plist-get record :base-mark) :held (plist-get record :held)
          :dependency (plist-get record :dependency))))

(defun techo-queue-note-move (record &optional moving status life)
  "Return the queue record of the move of RECORD, a Note's upload record; or nil.
The owner's decision O5 (slice M3b4a): the queue table runs a Note's
move, its content stays on the create and upload tables, and the two
hand over only at rest.  RECORD's `:move' is the move's own record, a
queue record of this file's shape that keeps no base, no mark and no
target of its own (round 2): at every take it is handed RECORD's base
and mark as they are then (`techo-queue-note-node'), and its latest
save that base's content, for content is never the queue's, so no
slot is ever queued on it.  At rest, `idle' or `refused', its given-up
requests are those sent on that base's revision: one sent on another
is settled, for no given-up ID outlives a base advance (operations.md
B, D2).  At rest it holds no step: the move the latest save asks for
is worked out each time, MOVING, (PARENT) or nil
\(`techo-sync--move-wanted'), and given to the table at its dispatch.
A refused step goes to MOVING's parent when the save asks for one.
The same record runs a Task's status step (slice M3c6, the owner's
decision C6): STATUS, (OP) or nil, the Task command the latest save's
keyword asks for (`techo-sync--status-wanted'), and a refused status
step is that command when the save asks for one.  So does a
lifecycle step (slice M3e3, A1): LIFE, (OP) or nil, the one the
record's wish asks for (`techo-sync--life-wanted'), and a refused one
is that step when the wish asks for one.
With nothing frozen or given up at rest, nil: handed back.  Nil when
RECORD has none.  Pure."
  (let ((move (plist-get record :move)))
    (and move
         (let* ((base (techo-queue-note-node (plist-get record :base)))
                (state (plist-get move :state))
                (queue (if (eq state 'idle) nil
                         (mapcar (lambda (step)
                                   (let ((op (plist-get step :op)))
                                     (cond ((and moving (eq op 'move))
                                            (techo-queue--put step :arg (car moving)))
                                           ((and status (memq op '(done wontdo reopen)))
                                            (techo-queue--put step :op (car status)))
                                           ((and life (memq op techo-queue-life-ops))
                                            (techo-queue--put step :op (car life)))
                                           (t step))))
                                 (plist-get move :queue))))
                (given (if (memq state '(idle refused))
                           (seq-filter (lambda (request)
                                         (eql (plist-get request :if-match)
                                              (plist-get base :revision)))
                                       (plist-get move :given-up))
                         (plist-get move :given-up))))
           (and (or (not (eq state 'idle)) given)
                (techo-queue--put move :base base :base-mark (plist-get record :base-mark)
                                  :save (techo-queue--content base)
                                  :queue queue :given-up given))))))

(defun techo-queue-note-move-kept (move)
  "Return MOVE, a Note's move record after a take, as the shell is to keep it.
Without the base, the mark and the latest save it was handed
\(`techo-queue-note-move'), and at rest without a step queued: the
next take is handed those again, as they are then.  Pure."
  (let ((out nil))
    (cl-loop for (key value) on move by #'cddr
             unless (or (memq key '(:base :base-mark :save))
                        (and (eq key :queue) (eq (plist-get move :state) 'idle)))
             do (setq out (nconc out (list key value))))
    out))

(defun techo-queue-note-move-rest (move)
  "Return MOVE, a Note's move record, put back at rest for a read of the shell's.
Nothing frozen, queued or read; its given-up requests kept, to settle
at the next base advance (`techo-queue-note-move').  The move the
latest save asks for is worked out again from it.  Slice M3b4a: a
move's 412, or its replay past the revision it was sent on, is read by
the upload's Decide, which a resume starts; the queue's own read is
M3b4b's.  Pure."
  (techo-queue--put move :state 'idle :attempt nil :queue nil :true-base nil :head nil
                    :copy nil :sends 0 :reason nil :landing-taken nil :held nil))

(defun techo-queue-note-move-new (record)
  "Return a new queue record at rest for the move of RECORD, a Note's upload.
Nothing queued, frozen or given up; its base RECORD's, handed over as
`techo-queue-note-move' hands one over.  The person's move command
then queues a step on it, through the table (`command').  Pure."
  (let ((base (techo-queue-note-node (plist-get record :base))))
    (list :id (plist-get record :id) :kind (plist-get base :kind) :base base
          :save (techo-queue--content base) :queue nil :state 'idle :attempt nil :sends 0
          :given-up nil :reason nil :base-mark (plist-get record :base-mark) :freezes 0)))

;;;; Edges (operations.md G, slice M3d3)

;; The edge record's machine: a hand port of the operations model's
;; `Edge' (`.plans/check-operations.py', decision D10), untabled, as the
;; model leaves it.  Each function names the model's function it
;; follows, but for a person's retry and cancel of an edge, which the
;; model has none of (slice M3d4).  The shell keeps the records on the
;; source's record and sends their requests since slice M3d4
;; (`techo-sync.el', "Links").
;;
;; An edge record is a plist, one per source, type and target:
;;
;;   :source :type :target  the edge: its source's ID, its type
;;                          (`techo-queue-edge-types') and its target's ID
;;   :want    what the person asked for: `present', `absent', or nil for
;;            no wish
;;   :ack     what the server is known to hold: `present', `absent' or nil
;;   :out     the frozen request, (:op OP :rid RID), OP `link' or `unlink';
;;            nil for none
;;   :phase   `idle'; `held', a new link refused `wrong_state'; `moot', an
;;            end gone
;;   :rids    every request ID sent for the edge, oldest first, for the
;;            feed to tell ours (incoming.md, "Applying a node")
;;   :seen    the ends as they were when it was held (`techo-queue-edge-ends')
;;   :kept    non-nil while rule 5 holds its request back after a restore
;;   :unchanged  the IDs among `:rids' answered with no change (a link's
;;            200 or 404, its 409, an unlink's 404): the server kept none,
;;            so a feed item can carry one only as a late copy (the guide,
;;            "What you may rely on", 4)
;;   :read-due  non-nil once a feed item for the edge came while a
;;            request was out: the answer may be older or newer than the
;;            item, so the server's links are read before anything more
;;            is sent (rule 4: "compare the node's links")
;;   :refusal  the last answer no rule takes, (:rid :op :status :code), that
;;            made the edge moot (`techo-queue-edge-refused', slice M3d4);
;;            for the person's words while that request is the last sent
;;
;; Its context is a plist, as a node's event's: `:records', the queue
;; records of the nodes held here (a Note's through
;; `techo-queue-note-view'), and `:sync', the client's sync record.  An
;; end with no record here is taken as made already (A6): the link goes,
;; and the server judges it (D5).  The model holds every node, so it
;; has no such end.
;;
;; Intents are born from the difference between a save's link sets and
;; those of the last save whose steps were taken (A5), never from the
;; server's edges, which the model's body `mentions' were (superseded
;; since M3d0): `techo-queue-edge-born'.  An item of the feed for an
;; edge, a peer's or a late copy of ours (the guide, "What you may rely
;; on", 4), is an event on it: `techo-queue-edge-item'; so is the read of
;; the source's links it may ask for: `techo-queue-edge-links-read'.

(defconst techo-queue-edge-types '(mentions related blocks)
  "The types of a link, each a link property's: TECHO_MENTIONS and so on.
A value holds the targets of each in its set of the same name,
`:mentions', `:related' and `:blocks' (`techo-note--links').")

(defun techo-queue-edge (source type target)
  "Return a new record of the edge from SOURCE, of TYPE, to TARGET.
No wish, nothing known of the server's, nothing sent, idle.  The
model's `Edge()'."
  (list :source source :type type :target target :want nil :ack nil :out nil
        :phase 'idle :rids nil :seen nil :kept nil :unchanged nil :read-due nil))

(defun techo-queue--edge-is-p (edge source type target)
  "Return non-nil when EDGE is the record of the edge SOURCE, TYPE, TARGET."
  (and (equal (plist-get edge :source) source) (eq (plist-get edge :type) type)
       (equal (plist-get edge :target) target)))

(defun techo-queue--edge-state-of (op)
  "Return the state of the edge after a request OP, `link' or `unlink'."
  (if (eq op 'link) 'present 'absent))

(defun techo-queue-edge-intents (source before after)
  "Return the intents a save of AFTER asks for of SOURCE's edges, over BEFORE.
A list of (TYPE TARGET WANT): WANT `present' for each target added to
a link set, `absent' for each one removed, by type in the order of
`techo-queue-edge-types', then by target.  AFTER is this save's value,
BEFORE the value of the last save whose steps were taken, nil when
there is none, as at enrolment: every member is new.  Each holds its
sets as `:mentions', `:related' and `:blocks', sorted lists, none for
a set listing no node: so a property line taken out asks for every
edge it listed to go.  A member that did not change asks for nothing,
whatever the server holds: a link made or removed elsewhere is not the
person's to undo (D4).  A target that is SOURCE asks for nothing: a
node cannot link to itself, and the projection refuses one
\(`links-invalid').  The model's `born', for the link properties (G)."
  (let ((out nil))
    (dolist (type techo-queue-edge-types)
      (let* ((key (intern (format ":%s" type)))
             (was (plist-get before key)) (now (plist-get after key)))
        (dolist (target (sort (seq-difference now was) #'string<))
          (unless (equal target source) (push (list type target 'present) out)))
        (dolist (target (sort (seq-difference was now) #'string<))
          (unless (equal target source) (push (list type target 'absent) out)))))
    (nreverse out)))

(defun techo-queue-edge-born (edges source before after context)
  "Return EDGES, SOURCE's edge records, with the intents of a save of AFTER.
Each intent (`techo-queue-edge-intents', BEFORE and AFTER as it takes
them) sets its edge's wish, in a record made for it when EDGES holds
none; no other record, and nothing else of one, changes.  A wish
changed while a request is out waits for its answer
\(`techo-queue-edge-next').  A link asked for again on an edge moot is
sent again, its phase idle, unless an end of it is lost here
\(`techo-queue--edge-lost-p', CONTEXT's `:records' the nodes held
here, SOURCE's among them): a link's 404 says an end is no node of
the account's, which an end with no record here may become (A6, D5);
one lost here never is.  EDGES is not changed.  The model's `want',
for each intent `born' makes; the model's moot never ends, for it
holds every node."
  (let ((out (copy-sequence edges)))
    (pcase-dolist (`(,type ,target ,want) (techo-queue-edge-intents source before after))
      (let ((at (cl-position-if (lambda (edge) (techo-queue--edge-is-p edge source type target))
                                out)))
        (if at
            (let ((edge (techo-queue--put (nth at out) :want want)))
              (when (and (eq want 'present) (eq (plist-get edge :phase) 'moot)
                         (progn (techo-queue--edge-source-held edge context)
                                (not (seq-some (lambda (id) (techo-queue--edge-lost-p id context))
                                               (list source target)))))
                (setq edge (techo-queue--put edge :phase 'idle)))
              (setf (nth at out) edge))
          (setq out (append out (list (techo-queue--put (techo-queue-edge source type target)
                                                        :want want)))))))
    out))

(defun techo-queue--edge-record (id context)
  "Return the record held here of node ID, from CONTEXT's `:records', or nil."
  (techo-queue--record-of id nil context))

(defun techo-queue--edge-source-held (edge context)
  "Signal `techo-queue-not-given' unless CONTEXT has EDGE's source's record.
The source is the node whose link property lists the target, always
held here: an end with no record is taken as made (A6), and a source
left out would send a link before its create is answered.  So a step
that judges the ends stops when it is not given, as for any read the
core needs."
  (unless (techo-queue--edge-record (plist-get edge :source) context)
    (signal 'techo-queue-not-given (list 'record (plist-get edge :source)))))

(defun techo-queue--edge-waits-p (id context)
  "Return non-nil when an edge's end ID is held here and not known to exist.
Its create not answered yet, or the node dead or purged: the model's
`known' fails.  An end with no record here, among CONTEXT's `:records',
is taken as made (A6)."
  (and (techo-queue--edge-record id context)
       (not (techo-queue--known-p id nil context))))

(defun techo-queue--edge-lost-p (id context)
  "Return non-nil when an edge's end ID, held here, will never exist for it.
Purged, dead or watched: the model's `lost'.  An end with no record
here, among CONTEXT's `:records', is never lost: it is taken as made,
and the server judges it (A6, D5)."
  (memq (plist-get (techo-queue--edge-record id context) :state) '(purged dead watch)))

(defun techo-queue--edge-trashed-p (id context)
  "Return non-nil when an edge's end ID is in the trash in its base here.
Here is CONTEXT's `:records'."
  (equal (plist-get (plist-get (techo-queue--edge-record id context) :base) :state) "trashed"))

(defun techo-queue-edge-condition (edge context)
  "Return whether EDGE's request may go: `go', `held', or the end it waits on.
An end held here whose create is not answered, or that is gone, is
waited on: the source first, then the target; an end with no record
here is taken as made (A6).  A new link, EDGE wanting it `present', is
held while either end is in the trash in its base here (operations.md
E).  CONTEXT's `:records' are the nodes held here; one without the
source's stops (`techo-queue--edge-source-held').  The model's
`edge_condition'."
  (techo-queue--edge-source-held edge context)
  (let ((ends (list (plist-get edge :source) (plist-get edge :target))))
    (cond ((seq-find (lambda (id) (techo-queue--edge-waits-p id context)) ends))
          ((and (eq (plist-get edge :want) 'present)
                (seq-some (lambda (id) (techo-queue--edge-trashed-p id context)) ends))
           'held)
          (t 'go))))

(defun techo-queue-edge-ends (edge context)
  "Return EDGE's ends as they are here: (SOURCE-END TARGET-END).
Here is CONTEXT's `:records'.
Each is (STATE REVISION) of the end's base when it is known here, else
nil, as for an end with no record.  A held edge goes again once they
change (`techo-queue-edge-next').  CONTEXT without the source's record
stops (`techo-queue--edge-source-held').  The model's `ends_now'."
  (techo-queue--edge-source-held edge context)
  (mapcar (lambda (id)
            (and (techo-queue--known-p id nil context)
                 (let ((base (plist-get (techo-queue--edge-record id context) :base)))
                   (list (plist-get base :state) (plist-get base :revision)))))
          (list (plist-get edge :source) (plist-get edge :target))))

(defun techo-queue-edge-next (edge context)
  "Return the request EDGE may freeze now, `link' or `unlink', or nil.
None while a sync is due (CONTEXT's `:sync'); while a request is out,
so the opposite one waits for its answer; with no wish, or the wish
the server is known to hold; for an edge moot; for one held, till
either end's state or revision changes here; while the server's
links are to be read (`:read-due', `techo-queue-edge-read-due-p');
and while the condition says it waits or is held
\(`techo-queue-edge-condition').  The model's `edge_next'."
  (let ((want (plist-get edge :want)))
    (cond ((techo-queue--syncing-p context) nil)
          ((plist-get edge :read-due) nil)
          ((or (plist-get edge :out) (null want) (eq want (plist-get edge :ack))
               (eq (plist-get edge :phase) 'moot))
           nil)
          ((and (eq (plist-get edge :phase) 'held)
                (equal (techo-queue-edge-ends edge context) (plist-get edge :seen)))
           nil)
          ((not (eq (techo-queue-edge-condition edge context) 'go)) nil)
          ((eq want 'present) 'link)
          (t 'unlink))))

(defun techo-queue-edge-freeze (edge context)
  "Return EDGE with the request it may send now frozen, its ID a new one.
The ID is CONTEXT's `:rid-new', recorded among the edge's IDs: a new
request, a wish made after an answer among them, takes a new ID, and
one already sent for the edge stops the step (`techo-queue-no-rule'),
as does an edge with nothing to send (`techo-queue-edge-next').  The
edge is idle again, its ends forgotten.  The model's `freeze_edge'."
  (let ((op (techo-queue-edge-next edge context))
        (rid (plist-get context :rid-new)))
    (cond ((null op) (signal 'techo-queue-no-rule (list 'edge-freeze 'nothing-to-send)))
          ((null rid) (signal 'techo-queue-not-given (list 'rid-new)))
          ((member rid (plist-get edge :rids))
           (signal 'techo-queue-no-rule (list 'edge-freeze 'request-id-sent))))
    (techo-queue--put edge :out (list :op op :rid rid) :phase 'idle
                      :rids (append (plist-get edge :rids) (list rid)) :seen nil)))

(defun techo-queue-edge-request (edge context)
  "Return the request to send for EDGE's frozen one, or nil to send none.
\(:op OP :source SOURCE :type TYPE :target TARGET :rid RID :mark MARK):
every copy the same, its ID the one frozen, after a timeout, a crash
or rule 5's `unknown_request' alike.  A link names no revision, so it
carries the mark of the last sync (rule 2), CONTEXT's `:sync''s, as it
is when the copy goes.  None while nothing is frozen, while rule 5
holds it back (`:kept'), or while a sync is due.  The model's
`freeze_edge', for the request, and `resends'."
  (let ((out (plist-get edge :out)))
    (and out (not (plist-get edge :kept)) (not (techo-queue--syncing-p context))
         (list :op (plist-get out :op) :source (plist-get edge :source)
               :type (plist-get edge :type) :target (plist-get edge :target)
               :rid (plist-get out :rid) :mark (techo-queue--synced context)))))

(defun techo-queue-edge-answered (edge answer context)
  "Return EDGE after ANSWER, decoded as `techo-queue-answer-event' takes one.
An answer set aside for its mark (CONTEXT's `:mark-facts'), a 412
`restored', or one to a request that is not EDGE's frozen one,
changes nothing: the record keeps every ID it sent.  To the frozen
request: a link's 201 or 200, an unlink's 204 or 404, or a replay of
either, whatever revision it names, settles it, the edge `present' or
`absent'; a link's 404 makes the edge moot, for an end is gone; its
409 `wrong_state' holds it, an end in the trash, till an end changes
here (`techo-queue-edge-ends').  Any other answer is no rule's
\(`techo-queue-no-rule').  An answer that settles it ends rule 5's
hold.  One that says the request made no change, any but a 201, a 204
or a replay, records its ID in `:unchanged': the server kept none, so
only a late copy of it can come back in the feed
\(`techo-queue-edge-item').  The model's `judge_mark' and `on_edge'."
  (let* ((out (plist-get edge :out))
         (op (plist-get out :op))
         (status (plist-get answer :status))
         (code (plist-get answer :code))
         (unchanged (if (or (plist-get answer :replayed) (memql status '(201 204)))
                        (plist-get edge :unchanged)
                      (append (plist-get edge :unchanged) (list (plist-get out :rid))))))
    (cond
     ((seq-intersection (plist-get context :mark-facts) '(syncing mark-old mark-new)) edge)
     ((equal code "restored") edge)
     ((or (null out) (not (equal (plist-get out :rid) (plist-get answer :rid)))) edge)
     ((or (techo-queue--applied-p answer) (and (eql status 404) (eq op 'unlink)))
      (techo-queue--put edge :out nil :kept nil :ack (techo-queue--edge-state-of op)
                        :unchanged unchanged))
     ((eql status 404)
      (techo-queue--put edge :out nil :kept nil :phase 'moot :unchanged unchanged))
     ((and (eql status 409) (equal code "wrong_state"))
      (techo-queue--put edge :out nil :kept nil :phase 'held
                        :seen (techo-queue-edge-ends edge context) :unchanged unchanged))
     (t (signal 'techo-queue-no-rule (list 'edge-answer status code))))))

(defun techo-queue-edge-restore-learned (edge)
  "Return EDGE once the sync's read showed a restore (rule 5).
Its request out, sent with the old mark, is held back (`:kept'): not
sent again till its lookup settles it (`techo-queue-edge-looked'), or
an answer showing the mark synced to does.  An edge with none out is
as it was.  The model's `sync', for an edge."
  (if (plist-get edge :out) (techo-queue--put edge :kept t) edge))

(defun techo-queue-edge-looked (edge context)
  "Return EDGE after rule 5's lookup of its request held back.
CONTEXT's `:found' holds the lookup (as `techo-queue-take' takes one);
one not given stops it (`techo-queue-not-given'), and so does an edge
with no request held back (`techo-queue-no-rule').  A lookup set aside
for its mark (`:mark-facts') changes nothing.  Found: the request
landed, and the edge is as it made it.  `unknown_request': it never
lands, for every copy carried the old mark; a link names no node to
compare, so it goes again as it is, with its own ID and the new mark
\(the guide, \"What a client does\", 5).  The model's `ask_edge'."
  (let ((out (plist-get edge :out)))
    (cond ((seq-intersection (plist-get context :mark-facts) '(syncing mark-old mark-new)) edge)
          ((not (and out (plist-get edge :kept)))
           (signal 'techo-queue-no-rule (list 'edge-lookup 'nothing-held)))
          ((techo-queue--lookup context (plist-get out :rid))
           (techo-queue--put edge :out nil :kept nil
                             :ack (techo-queue--edge-state-of (plist-get out :op))))
          (t (techo-queue--put edge :kept nil)))))

(defun techo-queue-edge-moot (edge context)
  "Return EDGE moot when an end of it is lost here, and nothing of it is out.
An end held here and purged, dead or watched never exists for it
\(`techo-queue--edge-lost-p', CONTEXT's `:records' the nodes held here):
the edge is moot, never waiting for ever (operations.md E).  A request
out is answered first.  An end with no
record here is never lost (A6).  Any other EDGE is as it is.  The
model's `orphan_waiters', for an edge."
  (if (and (not (eq (plist-get edge :phase) 'moot)) (null (plist-get edge :out))
           (seq-some (lambda (id) (techo-queue--edge-lost-p id context))
                     (list (plist-get edge :source) (plist-get edge :target))))
      (techo-queue--put edge :phase 'moot)
    edge))

(defun techo-queue-edge-item (edge item state)
  "Return EDGE after ITEM, a feed item for it, the edge STATE once its page is in.
ITEM is (:op OP :rid RID), OP `link' or `unlink', RID its `request' or
nil.  STATE is the edge as the store holds it once the item's page is
applied: `present' or `absent' (the guide, \"What you may rely on\", 4:
compare the node's links with what you expect).
- RID the frozen request's: its landing, true whenever it comes; the
  edge is as it made it, as for an applied answer.
- RID one answered with no change (`:unchanged'): a late copy of an
  earlier request of ours, for the server kept that ID on no change.
  The edge is STATE; one that undoes the wish is queued again
  \(`techo-queue-edge-next').
- RID another of EDGE's: the change that request made, its answer
  taken already, as it usually is before the page comes.  No news:
  the edge is as it was, and an item after it in the page judges it.
- Else a peer's.  The edge is STATE.  A wish the server held already,
  with nothing out, that STATE undoes is dropped: a link made or
  removed elsewhere is never undone here (D4), and the person's line
  stays as written (\"removed elsewhere, still listed\").  A wish not
  yet met stands: a later save of the person's.
A late copy or a peer's item that comes while a request of EDGE's is
out leaves the server's links to be read (`:read-due'): that answer
may be older or newer than the item, and the answer to a request
that made no change cannot say.  The model has no feed; this is 0h's
rule (incoming.md, \"Applying a node\"), its check (h)'s ends."
  (let* ((rid (plist-get item :rid))
         (out (plist-get edge :out))
         (want (plist-get edge :want))
         (read (lambda (edge) (if out (techo-queue--put edge :read-due t) edge))))
    (cond
     ((and rid out (equal rid (plist-get out :rid)))
      (unless (eq (plist-get item :op) (plist-get out :op))
        (signal 'techo-queue-no-rule (list 'edge-item 'op (plist-get item :op))))
      (techo-queue--put edge :out nil :kept nil
                        :ack (techo-queue--edge-state-of (plist-get out :op))))
     ((and rid (member rid (plist-get edge :unchanged)))
      (funcall read (techo-queue--put edge :ack state)))
     ((and rid (member rid (plist-get edge :rids))) edge)
     ((and want (null out) (eq want (plist-get edge :ack)) (not (eq state want)))
      (techo-queue--put edge :want nil :ack state))
     (t (funcall read (techo-queue--put edge :ack state))))))

(defun techo-queue-edge-read-due-p (edge context)
  "Return non-nil when EDGE's source's links are to be read now.
After a feed item came for it while a request was out (`:read-due',
`techo-queue-edge-item'): once no request of it is out, and while no
sync is due (CONTEXT's `:sync').  Nothing of it is sent till then
\(`techo-queue-edge-next').  The shell reads the source's links of
EDGE's type and gives what it finds to `techo-queue-edge-links-read'."
  (and (plist-get edge :read-due) (null (plist-get edge :out))
       (not (techo-queue--syncing-p context))))

(defun techo-queue-edge-links-read (edge there context)
  "Return EDGE after the read of its source's links that it asked for.
THERE is non-nil when they list EDGE's target, of its type: what the
server holds, the edge's acknowledged state, `present' or `absent'.
The read is no longer due, and the wish is judged against it
\(`techo-queue-edge-next'): a request that goes again takes a new ID.
A read set aside for its mark (CONTEXT's `:mark-facts') changes
nothing.  One not due, or with a request out, stops
\(`techo-queue-no-rule').  The guide, \"What you may rely on\", 4; the
model has no feed."
  (cond ((seq-intersection (plist-get context :mark-facts) '(syncing mark-old mark-new)) edge)
        ((not (and (plist-get edge :read-due) (null (plist-get edge :out))))
         (signal 'techo-queue-no-rule (list 'edge-read 'none-due)))
        (t (techo-queue--put edge :ack (if there 'present 'absent) :read-due nil))))

(defun techo-queue-edge-end (edge context)
  "Return where EDGE stands for the person, CONTEXT as its condition takes it.
`out', a request out; `read', the source's links to read
\(`techo-queue-edge-read-due-p'); `done', no wish, or the wish the
server is known to hold; `moot', an end gone; `held', refused
`wrong_state' with its ends as they were, or a new link to a node in
the trash here; (waiting ID), the end ID not known to exist yet;
`due', a request to send (`techo-queue-edge-next' gives it, but while
a sync is due).
The model's `edge_end', with its ends named: the model's says `held'
for an edge held whose ends changed, which goes again."
  (let ((condition (techo-queue-edge-condition edge context)))
    (cond ((plist-get edge :out) 'out)
          ((plist-get edge :read-due) 'read)
          ((or (null (plist-get edge :want)) (eq (plist-get edge :want) (plist-get edge :ack)))
           'done)
          ((eq (plist-get edge :phase) 'moot) 'moot)
          ((or (and (eq (plist-get edge :phase) 'held)
                    (equal (techo-queue-edge-ends edge context) (plist-get edge :seen)))
               (eq condition 'held))
           'held)
          ((not (eq condition 'go)) (list 'waiting condition))
          (t 'due))))

(defun techo-queue-edge-retry (edge context)
  "Return EDGE once the person asks for its request again: a retry (A11).
A held edge, refused `wrong_state' or kept back for an end in the
trash here, is idle again, its ends forgotten: it goes once its
condition lets it (`techo-queue-edge-next'), so an end still in the
trash here holds it again.  A moot one is idle again too, as a wish
made again makes it (`techo-queue-edge-born'), unless an end of it is
lost here (`techo-queue--edge-lost-p', CONTEXT's `:records' the nodes
held here): a link's 404 says an end is no node of the account's,
which an end with no record here may since have become (D5).  Its
wish, what the server holds and every ID it sent are as they were:
one that goes takes a new ID.  Any other EDGE is as it is.  Slice
M3d4's; the model has no person's retry of an edge."
  (pcase (plist-get edge :phase)
    ('held (techo-queue--put edge :phase 'idle :seen nil))
    ('moot (if (progn (techo-queue--edge-source-held edge context)
                      (seq-some (lambda (id) (techo-queue--edge-lost-p id context))
                                (list (plist-get edge :source) (plist-get edge :target))))
               edge
             (techo-queue--put edge :phase 'idle)))
    (_ edge)))

(defun techo-queue-edge-cancel (edge)
  "Return EDGE with its wish dropped when nothing of it has gone: a cancel (A11).
A wish the server is not known to hold, with no request out, is
unsent work: it goes, and the edge asks for nothing more
\(`techo-queue-edge-next'), whatever the link property says; the person
keeps the property as written, and only a later save that changes the
member asks again.  A request out is sent work, answered as it comes;
a wish met is no work.  Any other EDGE is as it is.  Slice M3d4's; the
model has no person's cancel of an edge."
  (if (and (plist-get edge :want) (null (plist-get edge :out))
           (not (eq (plist-get edge :want) (plist-get edge :ack))))
      (techo-queue--put edge :want nil :phase 'idle :seen nil)
    edge))

(defun techo-queue-edge-refused (edge answer)
  "Return EDGE after ANSWER to its frozen request, an answer no rule here takes.
ANSWER is decoded as `techo-queue-edge-answered' takes one, which
signals `techo-queue-no-rule' for it: a 400, a 409 that is not
`wrong_state' (`request_id_reused'), any status the guide gives a link
no meaning for.  The server made no change and kept no ID
\(`:unchanged'), and the same request would meet the same answer: the
edge rests moot, nothing of it out (`:out', `:kept' nil), the answer
kept for the person's words (`:refusal', (:rid RID :op OP :status
STATUS :code CODE)).  Nothing more goes for it till the person asks: a retry
makes it go again under a new ID (`techo-queue-edge-retry'), a cancel
drops its wish, and a save that takes the member out asks for nothing
\(an unlink of a moot edge never goes).  An answer to a request that
is not EDGE's frozen one, or one set aside for its mark (CONTEXT's
`:mark-facts' in `techo-queue-edge-answered', which the caller asks
first), changes nothing.  Slice M3d4's first review; the model has no
such answer."
  (let ((out (plist-get edge :out)))
    (if (and out (equal (plist-get out :rid) (plist-get answer :rid)))
        (techo-queue--put edge :out nil :kept nil :phase 'moot
                          :unchanged (append (plist-get edge :unchanged) (list (plist-get out :rid)))
                          :refusal (list :rid (plist-get out :rid) :op (plist-get out :op)
                                         :status (plist-get answer :status)
                                         :code (plist-get answer :code)))
      edge)))

;;;; A restart

(defun techo-queue-restart-event (record)
  "Return the event RECORD takes when a session opens a store an earlier one left.
`timeout' for a request out when the session ended: sent again, or
stalled once its budget is spent.  Nil for any other: a step never
frozen is data and owes nothing, a stalled request waits for the
person, and a read or a lookup is asked again as it falls due."
  (and (eq (plist-get record :state) 'out) 'timeout))

(provide 'techo-queue)

;;; techo-queue.el ends here
