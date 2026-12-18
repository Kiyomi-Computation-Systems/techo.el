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

;; The functional core of the operation queue (`.plans/operations.md'),
;; part I (slice M3a2): a node's request frozen and sent, its timeouts
;; and resumes, every answer to it, the reads and lookups that follow a
;; final 412 or a restore, the rebase of its steps onto a head, and the
;; restore mark's rule 5 for the node.  It does no I/O and keeps no
;; state.  The queue table, `techo-machine-queue', is the control:
;; this file works out the facts its guards name (`techo-queue-facts')
;; and the values its effects write (`techo-queue-apply-effects'), and
;; `techo-queue-take' takes one event whole.  No production Note runs
;; on it yet: M3a4 joins it to the shell, and M3a3 adds the user's
;; commands, cancel, retry and the re-check.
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
;; A read, a lookup or an ask reads exactly what `techo-queue-reads'
;; names; one of them left out of the context stops the step, for
;; absent is not the server's word.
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
(define-error 'techo-queue-outside-slice
              "Not taken by the queue core of slice M3a2" 'techo-queue-error)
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

(defconst techo-queue-events
  (append '(dispatch timeout resume read look ask restore-learned)
          techo-queue-answers)
  "The events this slice's core takes.  M3a3 takes the rest.")

;;;; Values

(defun techo-queue--put (plist &rest pairs)
  "Return a copy of PLIST with PAIRS, KEY VALUE..., put in it."
  (let ((out (copy-sequence plist)))
    (while pairs
      (setq out (plist-put out (pop pairs) (pop pairs))))
    out))

(defun techo-queue--same-p (keys a b)
  "Return non-nil when plists A and B hold `equal' values at each of KEYS."
  (cl-every (lambda (key) (equal (plist-get a key) (plist-get b key))) keys))

(defun techo-queue--same-node-p (a b)
  "Return non-nil when A and B are the same node, or both nil."
  (if (and (consp a) (consp b))
      (techo-queue--same-p '(:kind :revision :state :parent :text :mentions :tags :status)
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

(defun techo-queue--record-of (id record context)
  "Return the record of node ID: RECORD's own, or one of CONTEXT's `:records'."
  (if (equal id (plist-get record :id))
      record
    (seq-find (lambda (other) (equal (plist-get other :id) id)) (plist-get context :records))))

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
value.  A node dead, purged, watched or stopped is as it was.
Nothing is changed.  The model's `with_slot'."
  (if (memq (plist-get record :state) '(dead purged watch stopped))
      (cons record seq)
    (let* ((queue (plist-get record :queue))
           (has (techo-queue--has-op-p queue 'replace))
           (projected (techo-queue--projected-content record))
           (save (plist-get record :save))
           (want (and projected save (not (plist-get record :cancelled))
                      (not (techo-queue--same-p '(:text :mentions :tags) save projected)))))
      (cond ((and want (not has))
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
               (not (techo-queue--has-op-p (plist-get record :queue) 'trash 'purge)))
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
Nothing while a sync is due.  The model's `dispatches', for one node."
  (if (techo-queue--syncing-p context)
      record
    (let ((step (car (techo-queue-eligible record context))))
      (unless step
        (signal 'techo-queue-no-rule (list 'dispatch (cdr (techo-queue-eligible record context)))))
      ;; The model reads a re-check, never sends it: M3a3's event.
      (when (eq (plist-get step :op) 'recheck)
        (signal 'techo-queue-outside-slice (list 'dispatch 'recheck)))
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

(defun techo-queue-facts (record event context)
  "Return the facts that hold for EVENT on RECORD, a list of symbols.
Every fact of the event's kind is worked out, live or not, from RECORD,
CONTEXT's other records, its sync record and the event's own data: an
answer, a read's head, copies and lookups, and the mark facts the
caller gives.  For `restore-learned', only what the restore holds
again.  Signal `techo-queue-outside-slice' for an event of M3a3's.
The model's facts as `.plans/machine_traces.py' exports them."
  (unless (memq event techo-queue-events)
    (signal 'techo-queue-outside-slice (list event)))
  (let ((facts nil)
        (given (plist-get record :given-up))
        (mark-facts (plist-get context :mark-facts)))
    (cl-flet ((add (more) (setq facts (append facts more nil))))
      (if (eq event 'restore-learned)
          (add (append (and (null (plist-get record :base)) '(no-base))
                       (and (plist-get record :landing-taken) '(took-landing))
                       (and (plist-get record :held) '(held))
                       (and (seq-some (lambda (request) (plist-get request :landed)) given)
                            '(given-up-landed))))
        (when record
          (unless (equal (plist-get record :base-mark) (techo-queue--synced context))
            (add '(base-mark-stale)))
          (when (plist-get record :held) (add '(held)))
          (when (plist-get record :landing-taken) (add '(took-landing))))
        (when (and (techo-queue--syncing-p context) (memq event '(dispatch timeout resume)))
          (add '(syncing)))
        (pcase event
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
               (add '(sent-mark-stale))))))))
    (delete-dups facts)))

;;;; A step whole

(defun techo-queue--outcome (record event context)
  "Return (RECORD . SEQ), the model's step on RECORD for EVENT, with CONTEXT.
SEQ is the client's step counter after it.  The values every effect
writes are read from it."
  (let ((seq (or (plist-get context :seq) 0)))
    (pcase event
      ((and (or 'read 'look 'ask)
            (guard (seq-intersection (plist-get context :mark-facts) '(mark-old mark-new))))
       ;; An atomic read's answer shows the database's mark, read with its
       ;; data: another than the one synced to, it is set aside (rule 3).
       (cons record seq))
      ('dispatch (cons (techo-queue--dispatched record context) seq))
      ('timeout (cons (techo-queue--timed-out record context) seq))
      ('resume (cons (techo-queue--resumed record context) seq))
      ('read (techo-queue--read record seq context))
      ('look (techo-queue--look record seq context))
      ('ask (techo-queue--ask record seq context))
      ('restore-learned
       (cons (techo-queue--restore-learned record (techo-queue--synced context)) seq))
      ((pred (lambda (event) (memq event techo-queue-answers)))
       (techo-queue--answered record seq context))
      (_ (signal 'techo-queue-outside-slice (list event))))))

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
`drop-record' drops the record (nil).  SENDS holds the frozen request
once for each `send-request'.  CLIENT is (:queue-seq SEQ), the
client's step counter, moved where the queue is written.  RECORD is
copied first, never changed.  Signal `techo-queue-outside-slice' for
an effect or an event beyond this slice."
  (let* ((outcome nil)
         (seq (or (plist-get context :seq) 0))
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
           ((eq effect 'keep-content-slot)
            (setq out (plist-put out :queue (plist-get (car (after)) :queue))))
           ((string-match "\\`\\(set\\|clear\\|write\\)-\\(.+\\)\\'" name)
            (let ((how (match-string 1 name))
                  (key (alist-get (intern (match-string 2 name)) techo-queue--effect-keys)))
              (unless key (signal 'techo-queue-outside-slice (list effect)))
              (setq out (plist-put out key (if (equal how "clear")
                                               nil
                                             (plist-get (car (after)) key))))))
           (t (signal 'techo-queue-outside-slice (list effect))))))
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
Return (:record R :sends SENDS :next STATE :client CLIENT), R nil when
the step drops the record; or (:stop WHY) when no row takes it, the
facts hold one no row names, a read it needs was not given, or a
value is beyond this slice; or when the table's next state, or the
record its effects write, is not the one the core's own step reaches:
the two must agree, or nothing is written.  The facts are
`techo-queue-facts', the table `techo-machine-queue', the values
`techo-queue-apply-effects'.  RECORD nil is a node with none."
  (condition-case problem
      (let* ((state (if record (plist-get record :state) 'none))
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
                        :client client))))))))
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
  "Return what EVENT, a read, a lookup or an ask, takes in for RECORD.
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
      ('ask (setq found (mapcar (lambda (request) (plist-get request :rid)) given))))
    (and (memq event '(read look ask))
         (list :head head :copy copy :copy-found copy-found :found found))))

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
