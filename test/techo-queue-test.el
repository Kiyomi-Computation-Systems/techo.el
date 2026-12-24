;;; techo-queue-test.el --- Unit specs of the queue core's pure rules -*- lexical-binding: t; -*-

;;; Commentary:

;; The rules of `techo-queue.el' a person can state in a line, each held
;; by a spec of its own: a step's effect on a node
;; (`techo-queue-effect'), the rebase of a node's steps onto the head a
;; read found (`techo-queue-rebase', operations.md D), the event a
;; record takes when a session opens a store an earlier one left
;; (`techo-queue-restart-event'), the event an answer is
;; (`techo-queue-answer-event'), what a command is refused for at once
;; (`techo-queue-precheck', operations.md C), and what is lost and who
;; waits on it (`techo-queue-lost-p', `techo-queue-dependants',
;; `techo-queue-orphan', E).  The model's two silent specs `eligible' and
;; `held' have their twins here.
;;
;; `techo-queue-trace-test.el' holds the whole core to the model's named
;; traces.  The rules no named step reaches have specs here too: what
;; may go (`techo-queue-eligible', operations.md E), the content slot
;; (`techo-queue-with-slot', C), and a step of any event built by hand.
;; Each such step is a combination of facts some model met
;; (`test/traces/queue-explored.json'), or the spec says that the core
;; stops on it, as on any combination no model met; where the rule is
;; the model's all the same, the spec holds the core's own step
;; (`techo-queue-test-own-step').  A hand-built step gives the record of
;; every node its steps wait on: one left out is lost, and the step
;; orphans the node.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)

(eval-and-compile
  (defconst techo-queue-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-queue-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-queue-test-directory)))

(defun techo-queue-test-node (&rest fields)
  "Return a node with FIELDS, a plist, and the rest at their defaults.
An active Note at revision 3 under no parent, its text \"n0\", with no
mentions, tags or status."
  (cl-flet ((get (key default)
              (if (plist-member fields key) (plist-get fields key) default)))
    (list :kind (get :kind "note") :revision (get :revision 3)
          :state (get :state "active") :parent (get :parent nil)
          :text (get :text "n0") :mentions (get :mentions nil)
          :tags (get :tags nil) :status (get :status nil))))

(defun techo-queue-test-step (op &optional arg seq grp)
  "Return a step of OP with ARG, at SEQ (0 when nil) and in the group GRP."
  (list :op op :arg arg :seq (or seq 0) :grp grp))

(defun techo-queue-test-content (text &optional tags)
  "Return a content of TEXT with TAGS, linking no node."
  (list :text text :mentions nil :tags tags))

(defun techo-queue-test-request (op &rest fields)
  "Return a request of a step of OP, with FIELDS, a plist, and the rest defaults.
The ID N1, sent at revision 3 under the mark m0 on the node as it was
then, with no body."
  (cl-flet ((get (key default)
              (if (plist-member fields key) (plist-get fields key) default)))
    (list :rid (get :rid "N1") :step (get :step (techo-queue-test-step op (get :arg nil)))
          :if-match (get :if-match 3) :body (get :body nil) :landed (get :landed nil)
          :carrier nil :mark (get :mark "m0") :was (get :was (techo-queue-test-node)))))

(defun techo-queue-test-record (&rest fields)
  "Return a Note's record with FIELDS, a plist, and the rest at their defaults.
Node N at rest on revision 3, read under the mark m0, its save its
base's content, one request frozen so far."
  (let ((record (list :id "N" :machine 'queue :kind "note" :base (techo-queue-test-node)
                      :save (techo-queue-test-content "n0") :queue nil :state 'idle
                      :attempt nil :sends 0 :given-up nil :reason nil :true-base nil
                      :head nil :copy nil :freezes 1 :dependency nil :task-status nil
                      :cancelled nil :settled nil :loops 0 :base-mark "m0" :held nil
                      :landing-taken nil)))
    (while fields
      (setq record (plist-put record (pop fields) (pop fields))))
    record))

(defun techo-queue-test-answer (&rest fields)
  "Return a decoded answer with FIELDS, a plist: a 200 to N1 by default."
  (cl-flet ((get (key default)
              (if (plist-member fields key) (plist-get fields key) default)))
    (list :rid (get :rid "N1") :status (get :status 200) :code (get :code nil)
          :replayed (get :replayed nil) :revision (get :revision 4) :node (get :node nil)
          :moved nil :left nil)))

(defun techo-queue-test-fields (node)
  "Return NODE's eight fields, in order, to compare a node whatever its key order."
  (mapcar (lambda (key) (plist-get node key))
          '(:kind :revision :state :parent :text :mentions :tags :status)))

(defun techo-queue-test-take (record event &rest context)
  "Return `techo-queue-take' of EVENT on RECORD with CONTEXT, a plist.
The sync is at rest on the mark m0, the step counter 7, a freeze's ID
N9, unless CONTEXT gives its own."
  (techo-queue-take record event
                    (append context (list :sync '(:synced "m0" :left nil :suspect nil)
                                          :seq 7 :rid-new "N9"))))

(defun techo-queue-test-own-step (record event &rest context)
  "Return the core's own step of EVENT on RECORD with CONTEXT, (RECORD . SEQ).
For a combination of facts no model met, where `techo-queue-take'
stops for want of a row: the rule is the model's all the same, and a
later exploration that meets it will need it.  Defaults as
`techo-queue-test-take' has them."
  (techo-queue--outcome record event
                        (append context (list :sync '(:synced "m0" :left nil :suspect nil)
                                              :seq 7 :rid-new "N9"))))

(defun techo-queue-test-folder (&rest fields)
  "Return a Project's record with FIELDS, as `techo-queue-test-record' has them.
Node P, an active Project at revision 3 with no content."
  (apply #'techo-queue-test-record
         (append (list :id "P" :kind "project"
                       :base (techo-queue-test-node :kind "project" :text "")
                       :save (techo-queue-test-content ""))
                 fields)))

;;;; A step's effect

(ert-deftest techo-queue-test-effect-create-makes-it-active-under-its-parent ()
  "A create's effect is an active node under the parent the step names."
  (should (equal (techo-queue-effect (techo-queue-test-node :state "trashed" :parent "Q")
                                     (techo-queue-test-step 'create "P"))
                 (techo-queue-test-node :state "active" :parent "P")))
  (should (equal (techo-queue-effect (techo-queue-test-node :parent "Q")
                                     (techo-queue-test-step 'create nil))
                 (techo-queue-test-node :parent nil))))

(ert-deftest techo-queue-test-effect-move-sets-the-parent-alone ()
  "A move's effect is the node under its new parent, its state as it was."
  (should (equal (techo-queue-effect (techo-queue-test-node :state "archived")
                                     (techo-queue-test-step 'move "P"))
                 (techo-queue-test-node :state "archived" :parent "P")))
  (should (equal (techo-queue-effect (techo-queue-test-node :parent "P")
                                     (techo-queue-test-step 'move nil))
                 (techo-queue-test-node :parent nil))))

(ert-deftest techo-queue-test-effect-task-commands-set-the-status ()
  "A Task command's effect is the status it names, whatever the status was."
  (let ((task (techo-queue-test-node :kind "task" :status "TODO")))
    (should (equal (techo-queue-effect task (techo-queue-test-step 'done))
                   (techo-queue-test-node :kind "task" :status "DONE")))
    (should (equal (techo-queue-effect task (techo-queue-test-step 'wontdo))
                   (techo-queue-test-node :kind "task" :status "WONTDO")))
    (should (equal (techo-queue-effect (techo-queue-test-node :kind "task" :status "DONE")
                                       (techo-queue-test-step 'reopen))
                   task))))

(ert-deftest techo-queue-test-effect-lifecycle-sets-the-state ()
  "Archive, unarchive, trash, untrash and purge each set the state they name."
  (dolist (case '((archive "active" "archived") (unarchive "archived" "active")
                  (trash "archived" "trashed") (untrash "trashed" "active")
                  (purge "trashed" "purged")))
    (should (equal (techo-queue-effect (techo-queue-test-node :state (nth 1 case) :parent "P")
                                       (techo-queue-test-step (nth 0 case)))
                   (techo-queue-test-node :state (nth 2 case) :parent "P")))))

(ert-deftest techo-queue-test-effect-content-and-calls-leave-the-node ()
  "A replace, a move-children call and a re-check target no field of the node."
  (let ((node (techo-queue-test-node :parent "P" :status "TODO" :kind "task")))
    (dolist (op '(replace children recheck))
      (should (equal (techo-queue-effect node (techo-queue-test-step op "Q")) node)))))

(ert-deftest techo-queue-test-effect-changes-nothing-it-is-given ()
  "The node a step's effect is worked out from is left as it was."
  (let* ((node (techo-queue-test-node))
         (copy (copy-tree node)))
    (techo-queue-effect node (techo-queue-test-step 'trash))
    (techo-queue-effect node (techo-queue-test-step 'move "P"))
    (should (equal node copy))))

;;;; The rebase (operations.md D)

(ert-deftest techo-queue-test-rebase-a-head-gone-is-gone ()
  "A node the read found gone, purged or never made, has nothing to rebase onto."
  (should (equal (techo-queue-rebase (techo-queue-test-node) nil
                                     (list (techo-queue-test-step 'trash)))
                 '(:gone)))
  (should (equal (techo-queue-rebase (techo-queue-test-node) 'gone nil) '(:gone))))

(ert-deftest techo-queue-test-rebase-a-field-no-step-targets-takes-the-head ()
  "A field no step targets is the head's, however it changed: every step is kept."
  (let ((steps (list (techo-queue-test-step 'replace) (techo-queue-test-step 'move "P"))))
    (should (equal (techo-queue-rebase (techo-queue-test-node)
                                       (techo-queue-test-node :state "archived" :revision 4)
                                       steps)
                   (list :keep steps)))))

(ert-deftest techo-queue-test-rebase-a-field-the-head-left-keeps-its-steps ()
  "A field the head has as the true base had it keeps the steps on it."
  (let ((steps (list (techo-queue-test-step 'trash) (techo-queue-test-step 'move "P"))))
    (should (equal (techo-queue-rebase (techo-queue-test-node)
                                       (techo-queue-test-node :text "peer" :revision 4)
                                       steps)
                   (list :keep steps)))))

(ert-deftest techo-queue-test-rebase-steps-the-head-already-shows-are-dropped ()
  "Steps whose effect the head already shows are done: dropped, the rest kept."
  (let ((replace (techo-queue-test-step 'replace))
        (archive (techo-queue-test-step 'archive))
        (trash (techo-queue-test-step 'trash))
        (move (techo-queue-test-step 'move "P")))
    (should (equal (techo-queue-rebase (techo-queue-test-node)
                                       (techo-queue-test-node :state "trashed" :revision 5)
                                       (list archive replace trash move))
                   (list :keep (list replace move))))
    (should (equal (techo-queue-rebase (techo-queue-test-node)
                                       (techo-queue-test-node :parent "P" :revision 4)
                                       (list move replace))
                   (list :keep (list replace))))))

(ert-deftest techo-queue-test-rebase-a-field-changed-both-ways-is-reviewed ()
  "A field the head changed one way and the steps another goes to a person."
  (should (equal (techo-queue-rebase (techo-queue-test-node)
                                     (techo-queue-test-node :state "archived" :revision 4)
                                     (list (techo-queue-test-step 'trash)))
                 '(:review state)))
  (should (equal (techo-queue-rebase (techo-queue-test-node :parent "P")
                                     (techo-queue-test-node :parent "Q" :revision 4)
                                     (list (techo-queue-test-step 'move nil)))
                 '(:review parent)))
  (should (equal (techo-queue-rebase (techo-queue-test-node :kind "task" :status "TODO")
                                     (techo-queue-test-node :kind "task" :status "WONTDO"
                                                            :revision 4)
                                     (list (techo-queue-test-step 'done)))
                 '(:review status))))

(ert-deftest techo-queue-test-rebase-judges-the-state-then-the-parent-then-the-status ()
  "The fields are judged in the order state, parent, status: the first changed both ways is reviewed."
  (let ((base (techo-queue-test-node :kind "task" :status "TODO"))
        (head (techo-queue-test-node :kind "task" :status "WONTDO" :parent "Q"
                                     :state "archived" :revision 4))
        (steps (list (techo-queue-test-step 'done) (techo-queue-test-step 'move "P")
                     (techo-queue-test-step 'trash))))
    (should (equal (techo-queue-rebase base head steps) '(:review state)))
    (should (equal (techo-queue-rebase base head (butlast steps)) '(:review parent)))
    (should (equal (techo-queue-rebase base head (list (car steps))) '(:review status)))))

(ert-deftest techo-queue-test-rebase-changes-nothing-it-is-given ()
  "The true base, the head and the steps are left as they were."
  (let* ((base (techo-queue-test-node))
         (head (techo-queue-test-node :state "trashed" :revision 4))
         (steps (list (techo-queue-test-step 'trash) (techo-queue-test-step 'replace)))
         (copies (copy-tree (list base head steps))))
    (techo-queue-rebase base head steps)
    (should (equal (list base head steps) copies))))

;;;; A restart

(ert-deftest techo-queue-test-restart-times-out-a-request-in-flight ()
  "A record whose request was out when the session ended takes `timeout'; no other does."
  (should (eq (techo-queue-restart-event '(:state out :sends 2)) 'timeout))
  (dolist (state '(idle stalled read look refused review watch dead purged stopped))
    (should-not (techo-queue-restart-event (list :state state :sends 2)))))

;;;; An answer's event

(ert-deftest techo-queue-test-answer-event-names-what-the-answer-says ()
  "An answer's event is named for what it says, not for its status alone."
  (dolist (case '(((:status 200 :replayed t) replayed)
                  ((:status 200) applied) ((:status 201) applied) ((:status 204) applied)
                  ((:status 412 :code "restored") restored)
                  ((:status 412 :code "precondition_failed") precondition-failed)
                  ((:status 404 :code "not_found") not-found)
                  ((:status 409 :code "request_id_reused") request-id-reused)
                  ((:status 409 :code "has_children") has-children)
                  ((:status 409 :code "wrong_state") refused)
                  ((:status 409 :code "invalid_parent") refused)))
    (should (eq (techo-queue-answer-event (car case)) (cadr case)))))

;;;; What may go (operations.md E)

(ert-deftest techo-queue-test-eligible-a-create-waits-for-its-parent ()
  "A create waits for its parent's create to be answered, and for a parent not gone."
  (let ((child (techo-queue-test-record :id "C" :base nil :freezes 0
                                        :queue (list (techo-queue-test-step 'create "P")))))
    (should (equal (techo-queue-eligible child (list :records (list (techo-queue-test-record
                                                                     :id "P" :base nil))))
                   '(nil . "P")))
    (should (equal (techo-queue-eligible child (list :records (list (techo-queue-test-record
                                                                     :id "P" :state 'dead))))
                   '(nil . "P")))
    (should (equal (techo-queue-eligible child (list :records (list (techo-queue-test-record
                                                                     :id "P"))))
                   (list (techo-queue-test-step 'create "P"))))))

(ert-deftest techo-queue-test-eligible-a-move-waits-and-lets-content-pass ()
  "A move waits for a parent about to be trashed; the replace behind it passes."
  (let ((record (techo-queue-test-record :queue (list (techo-queue-test-step 'move "P")
                                                      (techo-queue-test-step 'replace))))
        (parent (techo-queue-test-record :id "P" :queue (list (techo-queue-test-step 'trash)))))
    (should (equal (techo-queue-eligible record (list :records (list parent)))
                   (list (techo-queue-test-step 'replace))))
    (should (equal (techo-queue-eligible record (list :records (list (techo-queue-test-record
                                                                      :id "P"))))
                   (list (techo-queue-test-step 'move "P"))))))

(ert-deftest techo-queue-test-eligible-a-trash-waits-for-a-write-into-the-node ()
  "A trash waits for the answer to a create, move or move-children of ours into the node."
  (let ((folder (techo-queue-test-record :id "F" :queue (list (techo-queue-test-step 'trash))))
        (child (techo-queue-test-record :id "C" :state 'out
                                        :attempt (techo-queue-test-request 'move :arg "F"))))
    (should (equal (techo-queue-eligible folder (list :records (list child))) '(nil . "C")))
    (should (equal (techo-queue-eligible folder (list :records nil))
                   (list (techo-queue-test-step 'trash))))))

(ert-deftest techo-queue-test-eligible-a-promotions-content-waits-for-its-task ()
  "A promoted Note's content waits for its Task's create to be answered."
  (let ((note (techo-queue-test-record :dependency "T"
                                       :queue (list (techo-queue-test-step 'replace)))))
    (should (equal (techo-queue-eligible note (list :records (list (techo-queue-test-record
                                                                    :id "T" :base nil))))
                   '(nil . "T")))
    (should (equal (techo-queue-eligible note (list :records (list (techo-queue-test-record
                                                                    :id "T"))))
                   (list (techo-queue-test-step 'replace))))))

(ert-deftest techo-queue-test-eligible-a-recheck-always-goes ()
  "A re-check goes whatever the node's base, trashed or not."
  (let ((record (techo-queue-test-record :base (techo-queue-test-node :state "trashed")
                                         :queue (list (techo-queue-test-step 'recheck)))))
    (should (equal (techo-queue-eligible record nil)
                   (list (techo-queue-test-step 'recheck))))))

(ert-deftest techo-queue-test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass ()
  "A step held on a trashed base lets an untrash pass, and a purge with no loop ahead."
  (let ((trashed (techo-queue-test-node :state "trashed")))
    (should (equal (techo-queue-eligible
                    (techo-queue-test-record :base trashed
                                             :queue (list (techo-queue-test-step 'replace)
                                                          (techo-queue-test-step 'untrash)))
                    nil)
                   (list (techo-queue-test-step 'untrash))))
    (should (equal (techo-queue-eligible
                    (techo-queue-test-record :base trashed
                                             :queue (list (techo-queue-test-step 'replace)
                                                          (techo-queue-test-step 'purge)))
                    nil)
                   (list (techo-queue-test-step 'purge))))
    (should (equal (techo-queue-eligible
                    (techo-queue-test-record :base trashed
                                             :queue (list (techo-queue-test-step 'replace)
                                                          (techo-queue-test-step 'children "P")
                                                          (techo-queue-test-step 'purge)))
                    nil)
                   '(nil . held)))))

(ert-deftest techo-queue-test-a-dispatch-while-a-sync-is-due-freezes-nothing ()
  "While a sync is due a dispatch changes nothing: its request waits for the sync."
  (let* ((record (techo-queue-test-record :queue (list (techo-queue-test-step 'trash))))
         (taken (techo-queue-take record 'dispatch
                                  (list :sync '(:synced "m0" :left nil :suspect "m1")
                                        :seq 7 :rid-new "N9"))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get taken :record) record))
    (should-not (plist-get taken :sends))))

;;;; The content slot (operations.md C)

(ert-deftest techo-queue-test-slot-follows-the-request-out ()
  "While a content write is out, the slot is judged against what it sends."
  (let ((record (techo-queue-test-record
                 :state 'out :save (techo-queue-test-content "n2")
                 :attempt (techo-queue-test-request 'replace
                                                    :body (techo-queue-test-content "n2")))))
    (should (equal (techo-queue-with-slot record 7) (cons record 7)))
    (should (equal (car (techo-queue-with-slot (plist-put (copy-sequence record) :state 'idle) 7))
                   (plist-put (plist-put (copy-sequence record) :state 'idle)
                              :queue (list (techo-queue-test-step 'replace nil 7)))))
    (should (equal (cdr (techo-queue-with-slot (plist-put (copy-sequence record) :state 'idle) 7))
                   8))
    (should (equal (techo-queue-with-slot (plist-put (copy-sequence record) :state 'dead) 7)
                   (cons (plist-put (copy-sequence record) :state 'dead) 7)))))

(ert-deftest techo-queue-test-slot-leaves-once-the-save-is-the-base ()
  "A slot leaves once the write answered holds the latest save."
  (let* ((sent (techo-queue-test-content "n2"))
         (record (techo-queue-test-record
                  :state 'out :save sent :queue (list (techo-queue-test-step 'replace nil 5))
                  :attempt (techo-queue-test-request 'replace :body sent)))
         (taken (techo-queue-test-take
                 record 'applied
                 :answer (techo-queue-test-answer :node (techo-queue-test-node :revision 4
                                                                               :text "n2")))))
    (should (eq (plist-get taken :next) 'idle))
    (should-not (plist-get (plist-get taken :record) :queue))))

(ert-deftest techo-queue-test-a-cancelled-create-answered-owes-its-trash-and-no-slot ()
  "A cancelled create's 201 queues its trash, at the counter, and no content slot."
  (let* ((record (techo-queue-test-record
                  :base nil :cancelled t :state 'out :save (techo-queue-test-content "n2")
                  :attempt (techo-queue-test-request 'create :if-match nil :was nil
                                                     :body (techo-queue-test-content "n1"))))
         (taken (techo-queue-test-take
                 record 'applied
                 :answer (techo-queue-test-answer :status 201 :revision 1
                                                  :node (techo-queue-test-node
                                                         :revision 1 :text "n1")))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue)
                   (list (techo-queue-test-step 'trash nil 7))))
    (should (equal (plist-get taken :client) '(:queue-seq 8)))))

;;;; Answers

(ert-deftest techo-queue-test-a-folder-purge-loops-again-within-its-budget ()
  "A DELETE refused `has_children' loops again only within its budget.
A folder purge's.  Past the budget no model has met the refusal, so
only the fact is held here."
  (let ((record (techo-queue-test-record
                 :kind "project" :state 'out :loops 4
                 :base (techo-queue-test-node :kind "project" :state "trashed")
                 :attempt (techo-queue-test-request
                           'purge :step (techo-queue-test-step 'purge nil 3 3))))
        (answer (techo-queue-test-answer :status 409 :code "has_children")))
    (should-not (memq 'loop-again (techo-queue-facts
                                   record 'has-children
                                   (list :answer answer :sync '(:synced "m0")))))
    (should (memq 'loop-again (techo-queue-facts
                               (plist-put (copy-sequence record) :loops 3) 'has-children
                               (list :answer answer :sync '(:synced "m0")))))))

(ert-deftest techo-queue-test-a-dead-node-takes-no-answer ()
  "A 200 to a node dead changes nothing: no news."
  (let ((record (techo-queue-test-record :state 'dead)))
    (should (equal (techo-queue-facts record 'applied
                                      (list :answer (techo-queue-test-answer
                                                     :node (techo-queue-test-node :revision 4))
                                            :sync '(:synced "m0")))
                   '(applied-for-us)))
    (should (equal (plist-get (techo-queue-test-take
                               record 'applied
                               :answer (techo-queue-test-answer
                                        :node (techo-queue-test-node :revision 4)))
                              :record)
                   record))))

;;;; Restore learnt (rule 5)

(ert-deftest techo-queue-test-a-restore-asks-every-landing-anew ()
  "A landing learnt from the database a restore replaced is asked again, held or not."
  (let* ((landed (techo-queue-test-request 'create :if-match nil :was nil
                                           :landed (techo-queue-test-node :revision 1)))
         (create (techo-queue-test-request 'create :rid "N2" :if-match nil :was nil))
         (refused (techo-queue-test-record :base nil :state 'refused :reason 'invalid_parent
                                           :queue (list (techo-queue-test-step 'create))
                                           :given-up (list landed)))
         (out (techo-queue-test-record :base nil :state 'out :attempt create
                                       :given-up (list landed)))
         (sync (list :sync '(:synced "m1" :left ("m0") :suspect nil))))
    (should (equal (techo-queue-facts refused 'restore-learned sync) '(no-base given-up-landed)))
    (dolist (record (list refused out))
      (should (equal (plist-get (plist-get (techo-queue-take record 'restore-learned sync)
                                           :record)
                                :given-up)
                     (list (plist-put (copy-sequence landed) :landed nil)))))))

;;;; Reads, lookups and Decide (D)

(ert-deftest techo-queue-test-decide-merges-the-tags-as-sets ()
  "Decide merges the tags one at a time: a side that changed one wins."
  (let* ((record (techo-queue-test-record
                  :state 'read :save (techo-queue-test-content "n0" '("a"))
                  :true-base (techo-queue-test-node :tags '("a" "d"))
                  :given-up (list (techo-queue-test-request 'replace :if-match 2))))
         (taken (techo-queue-test-take record 'read
                                       :head (techo-queue-test-node :revision 4
                                                                    :tags '("a" "c" "d")))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :save)
                   (techo-queue-test-content "n0" '("a" "c"))))
    (should-not (plist-get (plist-get taken :record) :given-up))))

(ert-deftest techo-queue-test-a-read-whose-copy-is-gone-finds-the-node-purged ()
  "A content write always keeps its copy: none to read, the node still there, is a fact."
  (let ((record (techo-queue-test-record :state 'read :copy 4)))
    (should (equal (sort (techo-queue-facts record 'read
                                            (list :head (techo-queue-test-node :revision 5)
                                                  :copy '((4)) :sync '(:synced "m0")))
                         #'string<)
                   '(copy-due copy-missing)))
    ;; No model met it with the mark synced to: the step stops.
    (should (plist-get (techo-queue-test-take record 'read
                                              :head (techo-queue-test-node :revision 5)
                                              :copy '((4)))
                       :stop))))

(ert-deftest techo-queue-test-a-read-shown-another-mark-is-set-aside ()
  "A read whose answer shows another mark decides nothing."
  (let ((record (techo-queue-test-record :state 'read :true-base (techo-queue-test-node))))
    (should (memq 'mark-new (techo-queue-facts record 'read
                                               (list :head (techo-queue-test-node :revision 4)
                                                     :mark-facts '(mark-new)
                                                     :sync '(:synced "m0")))))
    (should (equal (techo-queue-test-take record 'read :head (techo-queue-test-node :revision 4)
                                          :mark-facts '(mark-new))
                   (list :record record :sends nil :next 'read :client '(:queue-seq 7)
                         :event 'read :others nil)))))

(ert-deftest techo-queue-test-a-held-lookup-asks-each-given-up-id-first ()
  "Held after a sync, each given-up ID is asked first: found, it is marked landed."
  (let* ((given (techo-queue-test-request 'replace :rid "N1"))
         (record (techo-queue-test-record
                  :state 'look :held t :head (techo-queue-test-node)
                  :attempt (techo-queue-test-request 'replace :rid "N2") :given-up (list given)))
         (found (techo-queue-test-node :revision 4)))
    (should (equal (techo-queue-facts record 'look (list :found '(("N1")) :sync '(:synced "m1")))
                   '(base-mark-stale held held-given-unknown)))
    (should (equal (techo-queue-facts record 'look (list :found (list (cons "N1" (cons 4 found)))
                                                         :sync '(:synced "m1")))
                   '(base-mark-stale held held-given-found)))
    (should (equal (plist-get (plist-get (techo-queue-take
                                          record 'look
                                          (list :found (list (cons "N1" (cons 4 found)))
                                                :sync '(:synced "m1" :left ("m0"))))
                                         :record)
                              :given-up)
                   (list (plist-put (copy-sequence given) :landed found))))))

(ert-deftest techo-queue-test-a-held-request-after-a-landing-is-not-sent ()
  "Held after a sync, a request whose given-up write landed never lands: the give-up rule reads."
  (let ((taken (techo-queue-take
                (techo-queue-test-record
                 :state 'look :held t :head (techo-queue-test-node)
                 :attempt (techo-queue-test-request 'replace :rid "N2")
                 :given-up (list (techo-queue-test-request
                                  'replace :landed (techo-queue-test-node :revision 4))))
                'look (list :sync '(:synced "m1" :left ("m0"))))))
    (should (eq (plist-get taken :next) 'look))
    (should-not (plist-get (plist-get taken :record) :attempt))))

(ert-deftest techo-queue-test-a-held-create-found-reads-revision-one ()
  "Held after a sync, a create found landed reads its revision 1; found purged is a fact."
  (let ((record (techo-queue-test-record :base nil :state 'look :held t :head 'gone
                                         :attempt (techo-queue-test-request
                                                   'create :if-match nil :was nil))))
    (let ((taken (techo-queue-take record 'look
                                   (list :found (list (cons "N1" (cons 1 (techo-queue-test-node
                                                                          :revision 1))))
                                         :sync '(:synced "m1" :left ("m0"))))))
      (should (eq (plist-get taken :next) 'read))
      (should (eql (plist-get (plist-get taken :record) :copy) 1)))
    (should (equal (techo-queue-facts record 'look (list :found (list (list "N1" 1))
                                                         :sync '(:synced "m1")))
                   '(base-mark-stale held create-step found-purged copy-step)))))

(ert-deftest techo-queue-test-a-lookup-found-with-no-copy-is-purged ()
  "The give-up rule's lookup found landed with no copy left: no model met it, so it stops."
  (let ((record (techo-queue-test-record
                 :state 'look :head (techo-queue-test-node :revision 5)
                 :given-up (list (techo-queue-test-request 'replace)))))
    (should (equal (techo-queue-facts record 'look
                                      (list :found (list (cons "N1" (cons 4 nil))) :copy '((4))
                                            :sync '(:synced "m0")))
                   '(found copy-missing)))
    (should (string-match-p "no model has met `look' with `copy-missing'"
                            (or (plist-get (techo-queue-test-take
                                            record 'look :found (list (cons "N1" (cons 4 nil)))
                                            :copy '((4)))
                                           :stop)
                                "")))))

(ert-deftest techo-queue-test-a-watched-create-found-purged-is-dead ()
  "A watched create whose given-up ID landed on a node since purged: a fact no model met."
  (let ((record (techo-queue-test-record
                 :base nil :state 'watch :cancelled t :save nil
                 :given-up (list (techo-queue-test-request 'create :if-match nil :was nil)))))
    (should (equal (techo-queue-facts record 'ask (list :found (list (list "N1" 1))
                                                        :sync '(:synced "m0")))
                   '(found-purged)))
    (should (plist-get (techo-queue-test-take record 'ask :found (list (list "N1" 1)))
                       :stop))))

(ert-deftest techo-queue-test-a-lookup-unknown-with-more-to-ask-asks-the-next ()
  "A lookup unknown with another given-up ID still to ask: the next is asked.
M3b1's run `everywhere' met it: the one asked leaves the given-up IDs,
and the Note stays in the give-up rule's look."
  (let* ((record (techo-queue-test-record
                  :state 'look :head (techo-queue-test-node :revision 5)
                  :given-up (list (techo-queue-test-request 'replace :rid "N1")
                                  (techo-queue-test-request 'replace :rid "N2"))))
         (taken (techo-queue-test-take record 'look :found '(("N1")))))
    (should (equal (techo-queue-facts record 'look (list :found '(("N1")) :sync '(:synced "m0")))
                   '(others-unsettled)))
    (should (eq (plist-get taken :next) 'look))
    (should (equal (mapcar (lambda (g) (plist-get g :rid))
                           (plist-get (plist-get taken :record) :given-up))
                   '("N2")))))

;;;; Round 2: a re-check is never sent (item 1)

(ert-deftest techo-queue-test-a-recheck-is-read-not-sent ()
  "A re-check first in the queue is never sent: the dispatch is the re-check.
It reads from the base, the step done, whatever the node's base or
the steps behind it."
  (let* ((replace (techo-queue-test-step 'replace nil 4))
         (record (techo-queue-test-record :base (techo-queue-test-node :state "trashed")
                                          :queue (list (techo-queue-test-step 'recheck) replace)))
         (taken (techo-queue-test-take record 'dispatch)))
    (should (eq (plist-get taken :event) 'recheck))
    (should (eq (plist-get taken :next) 'read))
    (should-not (plist-get taken :sends))
    (should-not (plist-get (plist-get taken :record) :attempt))
    (should (equal (plist-get (plist-get taken :record) :queue) (list replace)))
    (should (equal (plist-get (plist-get taken :record) :true-base)
                   (techo-queue-test-node :state "trashed")))
    (should (equal taken (techo-queue-test-take record 'recheck)))))

(ert-deftest techo-queue-test-a-settled-review-is-dispatched-as-its-recheck ()
  "A review a late answer settled is re-checked at its dispatch.
It is read from the true base it learnt: never sent, and never shown
to a person (operations.md I)."
  (let* ((learnt (techo-queue-test-node :revision 4 :state "archived"))
         (record (techo-queue-test-record :state 'review :reason 'unresolved :settled t
                                          :true-base learnt
                                          :landing-taken (techo-queue-test-request 'archive)))
         (taken (techo-queue-test-take record 'dispatch)))
    (should (eq (plist-get taken :event) 'recheck))
    (should (eq (plist-get taken :next) 'read))
    (should-not (plist-get taken :sends))
    (should (equal (plist-get (plist-get taken :record) :true-base) learnt))
    (should-not (plist-get (plist-get taken :record) :reason))
    ;; Not settled, it is the person's: neither a dispatch nor a re-check takes it.
    (dolist (event '(dispatch recheck))
      (should (stringp (plist-get (techo-queue-test-take (plist-put (copy-sequence record)
                                                                    :settled nil)
                                                         event)
                                  :stop))))))

;;;; Round 2: rules an explored combination reaches (item 2)

(ert-deftest techo-queue-test-a-refusal-gives-up-every-id ()
  "A refusal gives up its own ID and keeps every ID given up before."
  (let* ((older (techo-queue-test-request 'archive :rid "N1"))
         (sent (techo-queue-test-request 'archive :rid "N2"))
         (taken (techo-queue-test-take
                 (techo-queue-test-record :state 'out :attempt sent :given-up (list older))
                 'refused :answer (techo-queue-test-answer :rid "N2" :status 409
                                                           :code "wrong_state"))))
    (should (eq (plist-get taken :next) 'refused))
    (should (equal (plist-get (plist-get taken :record) :given-up) (list older sent)))))

(ert-deftest techo-queue-test-a-held-lookup-unknown-asks-the-next ()
  "Held after a sync, a given-up ID unknown is dropped, and the next lookup asks the request."
  (let* ((record (techo-queue-test-record
                  :state 'look :held t :head (techo-queue-test-node)
                  :attempt (techo-queue-test-request 'replace :rid "N2")
                  :given-up (list (techo-queue-test-request 'replace :rid "N1"))))
         (taken (techo-queue-take record 'look
                                  (list :found '(("N1")) :sync '(:synced "m1" :left ("m0"))))))
    (should (eq (plist-get taken :next) 'look))
    (should-not (plist-get (plist-get taken :record) :given-up))
    (should (equal (plist-get (techo-queue-reads (plist-get taken :record) 'look) :found)
                   '("N2")))))

(ert-deftest techo-queue-test-a-late-replay-past-its-write-is-marked-at-its-revision ()
  "While a request is out, a given-up write replayed past its revision lands at that revision."
  (let* ((given (techo-queue-test-request 'archive :rid "N1"))
         (taken (techo-queue-test-take
                 (techo-queue-test-record :state 'out :given-up (list given)
                                          :attempt (techo-queue-test-request 'archive :rid "N2"))
                 'replayed
                 :answer (techo-queue-test-answer :rid "N1" :replayed t :revision 4
                                                  :node (techo-queue-test-node :revision 6
                                                                               :text "peer")))))
    (should (eq (plist-get taken :next) 'out))
    (should (equal (plist-get (plist-get taken :record) :given-up)
                   (list (plist-put (copy-sequence given) :landed
                                    (techo-queue-test-node :revision 4 :state "archived")))))))

(ert-deftest techo-queue-test-a-late-replay-past-its-write-at-rest-reads-the-true-base ()
  "At rest, a given-up write replayed past its revision is the true base at that revision."
  (let* ((given (techo-queue-test-request 'archive :rid "N1"))
         (taken (techo-queue-test-take
                 (techo-queue-test-record :queue (list (techo-queue-test-step 'archive))
                                          :given-up (list given))
                 'replayed
                 :answer (techo-queue-test-answer :rid "N1" :replayed t :revision 4
                                                  :node (techo-queue-test-node :revision 6)))))
    (should (eq (plist-get taken :next) 'read))
    (should (equal (plist-get (plist-get taken :record) :true-base)
                   (techo-queue-test-node :revision 4 :state "archived")))
    (should (equal (plist-get (plist-get taken :record) :landing-taken) given))))

(ert-deftest techo-queue-test-a-lookup-found-and-reviewed-drops-only-its-given-ups ()
  "A lookup found, then a review: the IDs given up at its revision go, the others stay."
  (let* ((older (techo-queue-test-request 'replace :rid "N0" :if-match 2))
         (record (techo-queue-test-record
                  :state 'look :head (techo-queue-test-node :revision 6 :text "peer")
                  :save (techo-queue-test-content "mine")
                  :given-up (list (techo-queue-test-request 'replace :rid "N1") older)))
         (taken (techo-queue-test-take record 'look
                                       :found (list (cons "N1" (cons 4 nil)))
                                       :copy (list (cons 4 (techo-queue-test-node :revision 4))))))
    (should (eq (plist-get taken :next) 'review))
    (should (equal (plist-get (plist-get taken :record) :given-up) (list older)))))

(ert-deftest techo-queue-test-an-ask-adopts-the-request-found ()
  "A watched create's ask adopts the given-up create found, with the body it sent."
  (let* ((record (techo-queue-test-record
                  :base nil :state 'watch :cancelled t :save nil
                  :given-up (list (techo-queue-test-request
                                   'create :rid "N1" :if-match nil :was nil
                                   :body (techo-queue-test-content "first"))
                                  (techo-queue-test-request
                                   'create :rid "N2" :if-match nil :was nil
                                   :body (techo-queue-test-content "second")))))
         (taken (techo-queue-test-take
                 record 'ask
                 :found (list (list "N1")
                              (cons "N2" (cons 1 (techo-queue-test-node :revision 1
                                                                        :text "x")))))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get (plist-get taken :record) :base) :text) "second"))))

(ert-deftest techo-queue-test-eligible-each-held-step-waits-on-a-trashed-base ()
  "On a trashed base every step but an untrash and a purge is held."
  (let ((trashed (techo-queue-test-node :state "trashed")))
    (dolist (op '(replace move children done wontdo reopen archive unarchive trash))
      (should (equal (techo-queue-eligible
                      (techo-queue-test-record :base trashed
                                               :queue (list (techo-queue-test-step op)))
                      nil)
                     '(nil . held))))
    (dolist (op '(untrash purge))
      (should (equal (techo-queue-eligible
                      (techo-queue-test-record :base trashed
                                               :queue (list (techo-queue-test-step op)))
                      nil)
                     (list (techo-queue-test-step op)))))))

(ert-deftest techo-queue-test-eligible-a-trash-waits-for-a-stalled-write-not-its-own ()
  "A trash waits for another node's write into it, stalled or out, never its own."
  (let ((folder (techo-queue-test-record :id "F" :queue (list (techo-queue-test-step 'trash))))
        (child (techo-queue-test-record :id "C" :state 'stalled
                                        :attempt (techo-queue-test-request 'move :arg "F"))))
    (should (equal (techo-queue-eligible folder (list :records (list child))) '(nil . "C")))
    (should (eq (techo-queue-condition
                 (techo-queue-test-record :id "F" :state 'stalled
                                          :attempt (techo-queue-test-request 'create :arg "F"))
                 (techo-queue-test-step 'trash) nil)
                'go))))

(ert-deftest techo-queue-test-eligible-a-trashed-parent-is-not-ready ()
  "A move waits for a parent its base shows trashed."
  (should (equal (techo-queue-eligible
                  (techo-queue-test-record :queue (list (techo-queue-test-step 'move "P")))
                  (list :records (list (techo-queue-test-record
                                        :id "P" :base (techo-queue-test-node :state "trashed")))))
                 '(nil . "P"))))

(ert-deftest techo-queue-test-eligible-only-a-step-that-may-go-passes-a-move ()
  "The step behind a waiting move passes it only when it may go itself."
  (should (equal (techo-queue-eligible
                  (techo-queue-test-record :dependency "T"
                                           :queue (list (techo-queue-test-step 'move "P")
                                                        (techo-queue-test-step 'replace)))
                  (list :records (list (techo-queue-test-record :id "P" :base nil)
                                       (techo-queue-test-record :id "T" :base nil))))
                 '(nil . "P"))))

(ert-deftest techo-queue-test-decide-a-review-clears-settled ()
  "Decide's review, of a field or of the prose, is not settled."
  (dolist (case (list (list (techo-queue-test-content "n0")
                            (list (techo-queue-test-step 'trash))
                            (techo-queue-test-node :revision 5 :state "archived") 'state)
                      (list (techo-queue-test-content "mine") nil
                            (techo-queue-test-node :revision 5 :text "peer") 'prose)))
    (let ((taken (techo-queue-test-take
                  (techo-queue-test-record :state 'read :settled t :save (nth 0 case)
                                           :queue (nth 1 case)
                                           :true-base (techo-queue-test-node))
                  'read :head (nth 2 case))))
      (should (eq (plist-get taken :next) 'review))
      (should (eq (plist-get (plist-get taken :record) :reason) (nth 3 case)))
      (should-not (plist-get (plist-get taken :record) :settled)))))

(ert-deftest techo-queue-test-rule-9-asks-only-from-the-base ()
  "A head read with given-up IDs at the base asks them first only from the base's revision."
  (let ((record (techo-queue-test-record
                 :state 'read :given-up (list (techo-queue-test-request 'replace)))))
    (should (eq (plist-get (techo-queue-test-take
                            (plist-put (copy-sequence record) :true-base
                                       (techo-queue-test-node))
                            'read :head (techo-queue-test-node :revision 5))
                           :next)
                'look))
    (should (eq (plist-get (techo-queue-test-take
                            (plist-put (copy-sequence record) :true-base
                                       (techo-queue-test-node :revision 4))
                            'read :head (techo-queue-test-node :revision 5))
                           :next)
                'idle))))

(ert-deftest techo-queue-test-a-purged-landing-keeps-the-record-kind ()
  "Held after a sync, a given-up create found on a node since purged lands as the record's kind."
  (let* ((given (techo-queue-test-request 'create :rid "N1" :if-match nil :was nil))
         (record (techo-queue-test-record
                  :kind "task" :base nil :state 'look :held t :head 'gone
                  :attempt (techo-queue-test-request 'create :rid "N2" :if-match nil :was nil)
                  :given-up (list given)))
         (taken (techo-queue-take record 'look
                                  (list :found '(("N1" 1)) :sync '(:synced "m1" :left ("m0"))))))
    (should (eq (plist-get taken :next) 'look))
    (should (equal (plist-get (car (plist-get (plist-get taken :record) :given-up)) :landed)
                   (techo-queue-test-node :kind "task" :revision 1 :text "")))))

;;;; Round 2: the facts are the caller's (item 3)

(ert-deftest techo-queue-test-facts-are-the-callers-to-change ()
  "A caller that changes the facts it was given changes nothing the core holds."
  (let ((record (techo-queue-test-record :state 'out :sends 4
                                         :attempt (techo-queue-test-request 'archive)))
        (context (list :sync '(:synced "m0"))))
    (setcar (techo-queue-facts record 'timeout context) 'clobbered)
    (should (equal (techo-queue-facts record 'timeout context) '(budget-spent)))))

;;;; Round 2: stops (item 4)

(ert-deftest techo-queue-test-a-freeze-needs-a-request-id ()
  "A dispatch that freezes a request with an ID and is given none stops; a move-children call takes none."
  (let ((context (list :sync '(:synced "m0") :seq 7)))
    (should (stringp (plist-get (techo-queue-take
                                 (techo-queue-test-record
                                  :queue (list (techo-queue-test-step 'archive)))
                                 'dispatch context)
                                :stop)))
    (should (eq (plist-get (techo-queue-take
                            (techo-queue-test-record
                             :kind "project" :base (techo-queue-test-node :kind "project")
                             :queue (list (techo-queue-test-step 'children nil)))
                            'dispatch context)
                           :next)
                'out))))

(ert-deftest techo-queue-test-a-lookup-with-nothing-to-ask-stops ()
  "A lookup with no given-up ID to ask, or a held one with no request, stops."
  (should (stringp (plist-get (techo-queue-test-take
                               (techo-queue-test-record :state 'look
                                                        :head (techo-queue-test-node :revision 5))
                               'look :found nil)
                              :stop)))
  (should (stringp (plist-get (techo-queue-take
                               (techo-queue-test-record :state 'look :held t
                                                        :head (techo-queue-test-node))
                               'look (list :found nil :sync '(:synced "m1" :left ("m0"))))
                              :stop))))

(ert-deftest techo-queue-test-a-table-in-error-is-a-stop ()
  "A table with two rows for one step is a stop, not a signal."
  (let* ((row (seq-find (lambda (row) (and (eq (nth 0 row) 'idle) (eq (nth 1 row) 'dispatch)
                                           (equal (nth 2 row) '((not syncing)))))
                        (plist-get techo-machine-queue :rows)))
         (techo-machine-queue (plist-put (copy-sequence techo-machine-queue) :rows
                                         (cons row (plist-get techo-machine-queue :rows)))))
    (should row)
    (should (stringp (condition-case nil
                         (plist-get (techo-queue-test-take
                                     (techo-queue-test-record
                                      :queue (list (techo-queue-test-step 'archive)))
                                     'dispatch)
                                    :stop)
                       (error nil))))))

(ert-deftest techo-queue-test-a-table-at-odds-with-the-core-is-a-stop ()
  "A row whose next state, or whose effects, the core's own step does not reach is a stop."
  (let* ((rows (plist-get techo-machine-queue :rows))
         (row (car (techo-machine--matching-rows techo-machine-queue 'read
                                                 '(read field-changed-both))))
         (record (techo-queue-test-record :state 'read :queue (list (techo-queue-test-step 'trash))
                                          :true-base (techo-queue-test-node)))
         (head (techo-queue-test-node :revision 5 :state "archived")))
    (should (equal (nth 3 row) 'review))
    (should (eq (plist-get (techo-queue-test-take record 'read :head head) :next) 'review))
    (dolist (wrong (list (list (nth 0 row) (nth 1 row) (nth 2 row) 'read (nth 4 row))
                         (list (nth 0 row) (nth 1 row) (nth 2 row) (nth 3 row)
                               (remq 'set-head (nth 4 row)))
                         (list (nth 0 row) (nth 1 row) (nth 2 row) (nth 3 row)
                               (cons 'clear-head (remq 'set-head (nth 4 row))))))
      (let ((techo-machine-queue (plist-put (copy-sequence techo-machine-queue) :rows
                                            (cons wrong (remq row rows)))))
        (should (stringp (plist-get (techo-queue-test-take record 'read :head head)
                                    :stop)))))))

;;;; Round 2: what a read reads (item 5)

(ert-deftest techo-queue-test-reads-name-what-the-step-reads ()
  "Each read, lookup and ask names the head, the copy and the request IDs it reads."
  (let ((given (techo-queue-test-request 'replace :rid "N1")))
    (should (equal (techo-queue-reads (techo-queue-test-record :state 'read :copy 4) 'read)
                   '(:head t :copy 4 :copy-found nil :found nil)))
    (should (equal (techo-queue-reads (techo-queue-test-record :state 'read :held t) 'read)
                   '(:head t :copy nil :copy-found nil :found nil)))
    (should (equal (techo-queue-reads (techo-queue-test-record :state 'look :given-up (list given))
                                      'look)
                   '(:head nil :copy nil :copy-found t :found ("N1"))))
    (should (equal (techo-queue-reads (techo-queue-test-record
                                       :state 'look :given-up
                                       (list (techo-queue-test-request
                                              'archive :landed (techo-queue-test-node :revision 4))))
                                      'look)
                   '(:head nil :copy nil :copy-found nil :found nil)))
    (should (equal (techo-queue-reads (techo-queue-test-record
                                       :state 'look :held t :given-up (list given)
                                       :attempt (techo-queue-test-request 'replace :rid "N2"))
                                      'look)
                   '(:head nil :copy nil :copy-found nil :found ("N1"))))
    (should (equal (techo-queue-reads (techo-queue-test-record
                                       :base nil :state 'look :held t :head 'gone
                                       :attempt (techo-queue-test-request 'create :rid "N2"
                                                                          :if-match nil :was nil))
                                      'look)
                   '(:head t :copy nil :copy-found nil :found ("N2"))))
    (should (equal (techo-queue-reads (techo-queue-test-record
                                       :base nil :state 'watch
                                       :given-up (list given (techo-queue-test-request
                                                              'create :rid "N2")))
                                      'ask)
                   '(:head nil :copy nil :copy-found nil :found ("N1" "N2"))))))

(ert-deftest techo-queue-test-a-read-not-given-stops ()
  "A head, a copy or a lookup the step reads and is not given stops it: absent is not the server's word."
  (let ((read (techo-queue-test-record :state 'read :copy 4))
        (look (techo-queue-test-record :state 'look :head (techo-queue-test-node :revision 5)
                                       :given-up (list (techo-queue-test-request 'replace)))))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take
                                                        read 'read :copy '((4)))
                                                       :stop)
                                            "")))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take
                                                        read 'read :head (techo-queue-test-node
                                                                          :revision 5))
                                                       :stop)
                                            "")))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take look 'look) :stop)
                                            "")))
    (should (eq (plist-get (techo-queue-test-take look 'look :found '(("N1"))) :next) 'idle))))

;;;; Round 2: a replay's node has no body (item 6)

(ert-deftest techo-queue-test-a-replay-without-its-body-keeps-the-prose ()
  "A replayed node comes without its body: the base keeps the prose the core holds for it."
  (let* ((bodiless (list :kind "note" :revision 4 :state "archived" :parent nil :tags nil
                         :status nil))
         (taken (techo-queue-test-take
                 (techo-queue-test-record :state 'out :attempt (techo-queue-test-request 'archive))
                 'replayed :answer (techo-queue-test-answer :replayed t :node bodiless))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (techo-queue-test-fields (plist-get (plist-get taken :record) :base))
                   (techo-queue-test-fields (techo-queue-test-node :revision 4
                                                                   :state "archived"))))
    (should-not (plist-get (plist-get taken :record) :queue)))
  (let* ((sent (techo-queue-test-content "n2"))
         (taken (techo-queue-test-take
                 (techo-queue-test-record :state 'out :save sent
                                          :attempt (techo-queue-test-request 'replace :body sent))
                 'replayed :answer (techo-queue-test-answer
                                    :replayed t :node (list :kind "note" :revision 4
                                                            :state "active" :parent nil
                                                            :tags nil :status nil)))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (techo-queue-test-fields (plist-get (plist-get taken :record) :base))
                   (techo-queue-test-fields (techo-queue-test-node :revision 4 :text "n2"))))
    (should-not (plist-get (plist-get taken :record) :queue))))

(ert-deftest techo-queue-test-a-replay-without-a-prose-the-core-holds-stops ()
  "A body-less node of a revision whose prose the core never held stops the step."
  (let* ((given (techo-queue-test-request 'archive :rid "N1" :if-match 2))
         (record (techo-queue-test-record :queue (list (techo-queue-test-step 'archive))
                                          :base (techo-queue-test-node :revision 4)
                                          :given-up (list given)))
         (bodiless (lambda (revision)
                     (list :kind "note" :revision revision :state "archived" :parent nil
                           :tags nil :status nil))))
    (should (string-match-p "no-body" (or (plist-get (techo-queue-test-take
                                                      record 'replayed
                                                      :answer (techo-queue-test-answer
                                                               :replayed t :revision 3
                                                               :node (funcall bodiless 3)))
                                                     :stop)
                                          "")))
    (should (equal (plist-get (plist-get (plist-get (techo-queue-test-take
                                                     record 'replayed
                                                     :answer (techo-queue-test-answer
                                                              :replayed t :revision 4
                                                              :node (funcall bodiless 4)))
                                                    :record)
                                         :base)
                              :text)
                   "n0"))))

;;;; M3a3: what waits, and what passes it (operations.md E)

(ert-deftest techo-queue-test-eligible-only-a-move-waiting-is-passed ()
  "Only a move waiting on its new parent is passed, by a replace or a Task command.
A move-children call waits on its target as a move does; a create
waiting on its parent, or a move-children waiting, holds every step
behind it; a trash or an archive passes no waiting move."
  (let ((context (list :records (list (techo-queue-test-folder :base nil :freezes 0)
                                      (techo-queue-test-folder
                                       :id "G" :base (techo-queue-test-node :kind "project"
                                                                            :text ""
                                                                            :state "trashed"))))))
    (should (equal (techo-queue-eligible
                    (techo-queue-test-folder :id "F" :queue (list (techo-queue-test-step 'children "G")
                                                                  (techo-queue-test-step 'replace)))
                    context)
                   '(nil . "G")))
    (should (equal (techo-queue-eligible
                    (techo-queue-test-record :base nil :freezes 0
                                             :queue (list (techo-queue-test-step 'create "P")
                                                          (techo-queue-test-step 'replace)))
                    context)
                   '(nil . "P")))
    (dolist (op '(trash archive))
      (should (equal (techo-queue-eligible
                      (techo-queue-test-record :queue (list (techo-queue-test-step 'move "P")
                                                            (techo-queue-test-step op)))
                      context)
                     '(nil . "P"))))))

(ert-deftest techo-queue-test-a-landing-learnt-is-the-true-base-of-the-lookup ()
  "The give-up rule's lookup of a given-up write it learnt landed reads no lookup.
It takes the landing, at its revision, as the true base: a peer's
change after it is the head's, and our step is done."
  (let* ((archive (techo-queue-test-step 'archive nil 2))
         (head (techo-queue-test-node :revision 5))
         (record (techo-queue-test-record
                  :state 'look :queue (list archive) :true-base (techo-queue-test-node)
                  :head head
                  :given-up (list (techo-queue-test-request
                                   'archive :step archive
                                   :landed (techo-queue-test-node :revision 4
                                                                  :state "archived")))))
         (taken (techo-queue-test-take record 'look)))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :base) head))
    (should-not (plist-get (plist-get taken :record) :queue))
    (should-not (plist-get (plist-get taken :record) :given-up))))

;;;; M3a3: the twins of the model's silent specs

(ert-deftest techo-queue-test-twin-a-purge-does-not-pass-a-held-step-with-its-own-loop-ahead ()
  "The twin of the model's silent spec `eligible' on the core.
Dependencies.test_a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead:
were a folder purge's loop ever behind a held save, its DELETE must
not pass the save and skip the loop (review 0d-1, T1)."
  (let ((folder (techo-queue-test-folder
                 :id "F" :base (techo-queue-test-node :kind "project" :text "" :state "trashed"
                                                      :revision 1)
                 :save (techo-queue-test-content "f1")
                 :queue (list (techo-queue-test-step 'replace)
                              (techo-queue-test-step 'children nil 0 0)
                              (techo-queue-test-step 'trash nil 0 0)
                              (techo-queue-test-step 'purge nil 0 0))))
        (child (techo-queue-test-record :id "C1" :base (techo-queue-test-node :parent "F"
                                                                            :revision 1))))
    (should (equal (techo-queue-eligible folder (list :records (list child))) '(nil . held)))
    (let ((taken (techo-queue-test-take folder 'dispatch :records (list child))))
      (should (stringp (plist-get taken :stop)))
      (should-not (plist-get taken :sends)))))

(ert-deftest techo-queue-test-twin-a-task-command-on-a-trashed-task-is-never-sent ()
  "The twin of the model's silent spec `held' on the core.
Silent.test_a_task_command_on_a_trashed_task_is_never_sent: a Task
trashed in its base with its done queued is held, and nothing is
sent, whatever a server would answer."
  (let ((task (techo-queue-test-record
               :id "T" :kind "task" :save (techo-queue-test-content "t0")
               :base (techo-queue-test-node :kind "task" :status "TODO" :state "trashed"
                                            :revision 1 :text "t0")
               :queue (list (techo-queue-test-step 'done)))))
    (should (equal (techo-queue-eligible task nil) '(nil . held)))
    (let ((taken (techo-queue-test-take task 'dispatch)))
      (should (stringp (plist-get taken :stop)))
      (should-not (plist-get taken :sends)))))

;;;; M3a3: the pre-checks (operations.md C)

(ert-deftest techo-queue-test-precheck-a-move ()
  "A move is refused on a node projected trashed, to no parent of ours or one with a purge queued, to one that cannot hold it, and into a loop."
  (let* ((context (list :records
                        (list (techo-queue-test-folder)
                              (techo-queue-test-folder :id "J" :kind "journal"
                                                       :base (techo-queue-test-node :kind "journal"
                                                                                    :text ""))
                              (techo-queue-test-folder :id "Q"
                                                       :queue (list (techo-queue-test-step 'purge)))
                              (techo-queue-test-folder :id "C"
                                                       :base (techo-queue-test-node
                                                              :kind "project" :text ""
                                                              :parent "K")))))
         (project (techo-queue-test-folder :id "K"))
         (journal (techo-queue-test-folder :id "L" :kind "journal"
                                           :base (techo-queue-test-node :kind "journal" :text "")))
         (task (techo-queue-test-record :id "T" :kind "task"
                                        :base (techo-queue-test-node :kind "task" :status "TODO"))))
    (cl-flet ((precheck (record arg) (techo-queue-precheck record 'move arg context)))
      (should-not (precheck (techo-queue-test-record) "P"))
      (should-not (precheck (techo-queue-test-record) "J"))
      (should-not (precheck (techo-queue-test-record) nil))
      (should-not (precheck journal "P"))
      (should-not (precheck task "P"))
      (should (eq (precheck (techo-queue-test-record) "X") 'no-parent))
      (should (eq (precheck (techo-queue-test-record) "Q") 'no-parent))
      (should (eq (precheck project "J") 'kind))
      (should (eq (precheck task "J") 'kind))
      (should (eq (precheck project "C") 'loop))
      (should (eq (precheck project "K") 'loop))
      (should (eq (precheck (techo-queue-test-record :queue (list (techo-queue-test-step 'trash))) "P")
                  'trashed))
      (should (eq (precheck (techo-queue-test-record :state 'out
                                                     :attempt (techo-queue-test-request 'trash))
                            "P")
                  'trashed)))))

(ert-deftest techo-queue-test-precheck-a-task-command-and-a-lifecycle-step ()
  "A Task command goes only to a Task, not trashed, whose status it can leave; a lifecycle step only to a state it can leave."
  (cl-flet ((task (status &optional state)
              (techo-queue-test-record :id "T" :kind "task"
                                       :base (techo-queue-test-node :kind "task" :status status
                                                                    :state (or state "active"))))
            (note (state) (techo-queue-test-record :base (techo-queue-test-node :state state))))
    (dolist (case '(("TODO" done nil) ("WONTDO" done nil) ("DONE" done status)
                    ("TODO" wontdo nil) ("DONE" wontdo nil) ("WONTDO" wontdo status)
                    ("DONE" reopen nil) ("WONTDO" reopen nil) ("TODO" reopen status)))
      (should (eq (techo-queue-precheck (task (nth 0 case)) (nth 1 case) nil nil) (nth 2 case))))
    (should (eq (techo-queue-precheck (techo-queue-test-record) 'done nil nil) 'not-a-task))
    (should (eq (techo-queue-precheck (task "TODO" "trashed") 'done nil nil) 'trashed))
    ;; A Task not made yet is judged by the status it is made with.
    (should-not (techo-queue-precheck (techo-queue-test-record
                                       :id "T" :kind "task" :base nil :task-status "DONE"
                                       :queue (list (techo-queue-test-step 'create)))
                                      'reopen nil nil))
    (dolist (case '(("active" archive nil) ("archived" archive state) ("trashed" archive state)
                    ("archived" unarchive nil) ("active" unarchive state)
                    ("active" trash nil) ("archived" trash nil) ("trashed" trash state)
                    ("trashed" untrash nil) ("active" untrash state) ("archived" untrash state)))
      (should (eq (techo-queue-precheck (note (nth 0 case)) (nth 1 case) nil nil) (nth 2 case))))))

(ert-deftest techo-queue-test-precheck-a-purge-and-a-node-gone ()
  "A purge goes only to a node projected trashed, a folder purge only to a folder, neither while another node's step depends on it; nothing goes after a purge, nor to a node gone."
  (let* ((trashed (techo-queue-test-node :kind "project" :text "" :state "trashed"))
         (folder (techo-queue-test-folder))
         (waiting (list :records (list (techo-queue-test-record
                                        :id "C" :base nil :freezes 0
                                        :queue (list (techo-queue-test-step 'create "P")))))))
    (should-not (techo-queue-precheck (techo-queue-test-folder :base trashed) 'purge nil nil))
    (should (eq (techo-queue-precheck folder 'purge nil nil) 'state))
    (should-not (techo-queue-precheck folder 'folder-purge nil nil))
    (should-not (techo-queue-precheck (techo-queue-test-folder
                                       :kind "journal"
                                       :base (techo-queue-test-node :kind "journal" :text ""))
                                      'folder-purge nil nil))
    (should (eq (techo-queue-precheck (techo-queue-test-record) 'folder-purge nil nil) 'kind))
    (should (eq (techo-queue-precheck folder 'folder-purge nil waiting) 'depended-on))
    (should (eq (techo-queue-precheck (techo-queue-test-folder :base trashed) 'purge nil waiting)
                'depended-on))
    (should (eq (techo-queue-precheck (techo-queue-test-record
                                       :queue (list (techo-queue-test-step 'purge)))
                                      'archive nil nil)
                'purge-queued))
    (dolist (state '(dead purged watch stopped))
      (should (eq (techo-queue-precheck (techo-queue-test-record :state state) 'archive nil nil)
                  'no-node)))
    (should (eq (techo-queue-precheck nil 'archive nil nil) 'no-node))
    ;; A command refused at once changes nothing, on a node gone too.
    (let* ((dead (techo-queue-test-record :state 'dead))
           (taken (techo-queue-test-take dead 'command :command '(:op archive))))
      (should (eq (plist-get taken :next) 'dead))
      (should (equal (plist-get taken :record) dead)))))

;;;; M3a3: what waits on what (operations.md E)

(ert-deftest techo-queue-test-lost-is-gone-dead-purged-or-watched ()
  "A node others wait on is lost when it has no record, or is dead, purged or watched; the top level never is."
  (let ((context (list :records (mapcar (lambda (state)
                                          (techo-queue-test-record :id (symbol-name state)
                                                                   :state state))
                                        '(idle out read look stalled refused review dead
                                               purged watch stopped)))))
    (should-not (techo-queue-lost-p nil nil context))
    (should (techo-queue-lost-p "none" nil context))
    (dolist (state '(dead purged watch))
      (should (techo-queue-lost-p (symbol-name state) nil context)))
    (dolist (state '(idle out read look stalled refused review stopped))
      (should-not (techo-queue-lost-p (symbol-name state) nil context)))))

(ert-deftest techo-queue-test-dependants-are-the-other-nodes-whose-steps-wait-on-it ()
  "A node's dependants: a create, a move or a move-children into it, queued or out, and a promotion's content queued; never the node itself."
  (let ((context
         (list :records
               (list (techo-queue-test-record :id "A" :base nil :freezes 0
                                              :queue (list (techo-queue-test-step 'create "P")))
                     (techo-queue-test-record :id "B" :state 'out
                                              :attempt (techo-queue-test-request 'move :arg "P"))
                     (techo-queue-test-folder :id "F"
                                              :queue (list (techo-queue-test-step 'children "P" 0 0)))
                     (techo-queue-test-record :id "S" :dependency "P"
                                              :queue (list (techo-queue-test-step 'replace)))
                     (techo-queue-test-record :id "D" :dependency "P")
                     (techo-queue-test-record :id "E"
                                              :queue (list (techo-queue-test-step 'move "Q")))))))
    (should (equal (techo-queue-dependants
                    "P" (techo-queue-test-folder :queue (list (techo-queue-test-step 'move "P")))
                    context)
                   '("A" "B" "F" "S")))))

(ert-deftest techo-queue-test-orphan-a-node-at-rest-waiting-on-one-lost ()
  "A node at rest whose step waits on a node lost is orphaned; a promotion's content waiting on its Task too; one busy is not."
  (let ((waiting (techo-queue-test-record :dependency "T"
                                          :queue (list (techo-queue-test-step 'replace)))))
    (should (equal (techo-queue-orphan waiting nil)
                   (plist-put (plist-put (copy-sequence waiting) :state 'review)
                              :reason 'orphaned)))
    (should (equal (techo-queue-orphan waiting (list :records (list (techo-queue-test-record :id "T"))))
                   waiting))
    (let ((busy (plist-put (copy-sequence waiting) :state 'out)))
      (should (equal (techo-queue-orphan busy nil) busy)))))

(ert-deftest techo-queue-test-a-step-queued-on-a-node-lost-is-orphaned-at-once ()
  "A create made, or a move or a folder purge queued, to wait on a node dead, purged or watched: orphaned at once."
  (dolist (state '(dead purged watch))
    (let* ((lost (techo-queue-test-folder :id "G" :state state))
           (make (list :op 'make :id "C" :kind "note" :parent "G"
                       :save (techo-queue-test-content "c0") :status nil))
           (made (techo-queue-test-take nil 'make :records (list lost) :command make))
           (moved (techo-queue-test-take (techo-queue-test-record) 'command :records (list lost)
                                         :command '(:op move :arg "G")))
           (purged (techo-queue-test-take (techo-queue-test-folder
                                           :id "F" :base (techo-queue-test-node
                                                          :kind "project" :text "" :parent "G"))
                                          'command :records (list lost)
                                          :command '(:op folder-purge))))
      (should (equal (techo-queue-facts nil 'make (list :records (list lost) :command make
                                                         :sync '(:synced "m0")))
                     '(waits-on-lost)))
      (dolist (taken (list made moved purged))
        (should (eq (plist-get taken :next) 'review))
        (should (eq (plist-get (plist-get taken :record) :reason) 'orphaned)))
      (should (equal (plist-get (plist-get made :record) :queue)
                     (list (techo-queue-test-step 'create "G" 7))))
      (should (equal (plist-get (plist-get moved :record) :queue)
                     (list (techo-queue-test-step 'move "G" 7))))
      (should (equal (plist-get (plist-get purged :record) :queue)
                     (list (techo-queue-test-step 'children "G" 7 7)
                           (techo-queue-test-step 'trash nil 8 7)
                           (techo-queue-test-step 'purge "G" 9 7))))
      (should (equal (plist-get purged :client) '(:queue-seq 10))))))

;;;; M3a3: a person's commands (C, F, J)

(ert-deftest techo-queue-test-a-make-its-parent-refuses-makes-nothing ()
  "A node made under none of ours, under one that cannot hold its kind, or under one with a purge queued is refused at the command; a promotion's Task is made whatever its parent."
  (let ((records (list (techo-queue-test-folder :id "J" :kind "journal"
                                                :base (techo-queue-test-node :kind "journal" :text ""))
                       (techo-queue-test-folder :id "Q" :queue (list (techo-queue-test-step 'purge))))))
    (cl-flet ((make (parent &optional kind)
                (list :op 'make :id "C" :kind (or kind "note") :parent parent
                      :save (techo-queue-test-content "c0") :status nil)))
      (dolist (command (list (make "X") (make "Q") (make "J" "task")))
        (let ((taken (techo-queue-test-take nil 'make :records records :command command)))
          (should (eq (plist-get taken :next) 'none))
          (should-not (plist-get taken :record))))
      (should (eq (plist-get (techo-queue-test-take nil 'make :records records :command (make "J"))
                             :next)
                  'idle)))
    (let ((taken (techo-queue-test-take nil 'make :records records
                                        :command (list :op 'promote :id "S" :task "T" :parent "J"
                                                       :save (techo-queue-test-content "s1")
                                                       :task-save (techo-queue-test-content "t0")))))
      (should (eq (plist-get taken :next) 'idle))
      (should (equal (plist-get (plist-get taken :record) :task-status) "TODO"))
      (should (equal (plist-get (plist-get taken :record) :queue)
                     (list (techo-queue-test-step 'create "J" 7)))))))

(ert-deftest techo-queue-test-a-node-cancelled-takes-no-save-nor-a-second-cancel ()
  "A create cancelled in flight takes no save and no cancel more: either stops."
  (let ((cancelled (techo-queue-test-record
                    :base nil :state 'out :cancelled t
                    :attempt (techo-queue-test-request 'create :if-match nil :was nil
                                                       :body (techo-queue-test-content "n0")))))
    (should (stringp (plist-get (techo-queue-test-take cancelled 'save
                                                       :command (list :op 'save :save
                                                                      (techo-queue-test-content "n2")))
                                :stop)))
    (should (stringp (plist-get (techo-queue-test-take cancelled 'cancel) :stop)))))

(ert-deftest techo-queue-test-a-dead-node-takes-a-save-and-queues-nothing ()
  "A save on a Dead node is its latest save, and queues nothing (M3e0, D4).
Nothing is sent for a Dead node; a re-key carries the latest save, so
the save is taken whole, a landing it took before or not, and the
queue table has the row (slice M3e3)."
  (dolist (took (list nil (techo-queue-test-request 'replace)))
    (let* ((dead (techo-queue-test-record :state 'dead :landing-taken took))
           (taken (techo-queue-test-take dead 'save
                                         :command (list :op 'save
                                                        :save (techo-queue-test-content "n2")))))
      (should (equal (list (and took t) (plist-get taken :next)
                           (plist-get (plist-get taken :record) :save)
                           (plist-get (plist-get taken :record) :queue)
                           (plist-get taken :sends))
                     (list (and took t) 'dead (techo-queue-test-content "n2") nil nil))))))

(ert-deftest techo-queue-test-a-create-cancelled-in-flight-runs-to-its-answer ()
  "A create cancelled with a copy out runs to its answer: cancelled, its content slot gone."
  (let* ((record (techo-queue-test-record
                  :base nil :state 'out :save (techo-queue-test-content "n2")
                  :queue (list (techo-queue-test-step 'replace nil 5))
                  :attempt (techo-queue-test-request 'create :if-match nil :was nil
                                                     :body (techo-queue-test-content "n1"))))
         (taken (techo-queue-test-take record 'cancel)))
    (should (eq (plist-get taken :next) 'out))
    (should (plist-get (plist-get taken :record) :cancelled))
    (should-not (plist-get (plist-get taken :record) :queue))))

(ert-deftest techo-queue-test-a-refused-move-that-was-sent-is-cancelled ()
  "A refused move whose ID was given up, cancelled, is dropped alone: the steps behind it and its given-up ID kept (M3b1, row 7)."
  (let* ((refused (techo-queue-test-record
                   :state 'refused :reason 'invalid_parent
                   :queue (list (techo-queue-test-step 'move "P" 3) (techo-queue-test-step 'archive nil 4))
                   :given-up (list (techo-queue-test-request 'move :arg "P"))))
         (taken (techo-queue-test-take refused 'cancel)))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue)
                   (list (techo-queue-test-step 'archive nil 4))))
    (should-not (plist-get (plist-get taken :record) :reason))
    (should (equal (plist-get (plist-get taken :record) :given-up)
                   (plist-get refused :given-up)))
    (should-not (plist-get taken :sends))))

(ert-deftest techo-queue-test-a-watched-create-keeps-a-save-and-refuses-a-command ()
  "A watched create takes a save and a command and changes nothing: the save stays in its file, the command is refused at once (M3b1, rows 4 and 10)."
  (let ((watched (techo-queue-test-record
                  :base nil :state 'watch :cancelled t :save nil :reason 'invalid_parent
                  :given-up (list (techo-queue-test-request 'create :if-match nil :was nil)))))
    (dolist (taken (list (techo-queue-test-take watched 'save
                                                :command (list :op 'save :save
                                                               (techo-queue-test-content "n2")))
                         (techo-queue-test-take watched 'command :command '(:op archive))))
      (should (eq (plist-get taken :next) 'watch))
      (should (equal (plist-get taken :record) watched))
      (should-not (plist-get taken :sends)))
    (should (equal (techo-queue-facts watched 'command (list :command '(:op archive)
                                                             :sync '(:synced "m0")))
                   '(refused-at-command)))))

(ert-deftest techo-queue-test-an-orphaned-create-that-sent-is-watched-or-dropped ()
  "An orphaned create that sent before, cancelled: watched while it holds a given-up ID, dropped when it holds none; what waits on it is orphaned (M3b1, row 11)."
  (let* ((orphan (techo-queue-test-folder
                  :id "C" :base nil :state 'review :reason 'orphaned :freezes 1
                  :queue (list (techo-queue-test-step 'create "P" 3))
                  :given-up (list (techo-queue-test-request 'create :rid "C1" :arg "P" :if-match nil
                                                            :was nil))))
         (child (techo-queue-test-record :id "D" :base nil :freezes 0
                                         :queue (list (techo-queue-test-step 'create "C" 4))))
         (watched (techo-queue-test-take orphan 'cancel :records (list child)))
         ;; Dropped, as only a spec made by hand meets it: no node waits on it.
         (dropped (techo-queue-test-take (plist-put (copy-sequence orphan) :given-up nil) 'cancel)))
    (should (eq (plist-get watched :next) 'watch))
    (let ((record (plist-get watched :record)))
      (should (plist-get record :cancelled))
      (should-not (plist-get record :queue))
      (should-not (plist-get record :save))
      (should (equal (plist-get record :given-up) (plist-get orphan :given-up))))
    (should (equal (plist-get watched :others) '(("D" orphaned))))
    (should (equal (list (plist-get dropped :next) (plist-get dropped :record)) '(none nil)))
    (dolist (taken (list watched dropped))
      (should-not (plist-get taken :sends)))))

(ert-deftest techo-queue-test-o2-nothing-is-filed-into-a-folder-in-the-trash ()
  "A move or a make into a folder in the server's trash as the client knows it is refused at the command: its base trashed, or a trash of ours queued; an untrash of ours queued lets it in (O2)."
  (let* ((trashed (techo-queue-test-node :kind "project" :text "" :state "trashed"))
         (cases (list (cons (techo-queue-test-folder :base trashed) 'parent-trashed)
                      (cons (techo-queue-test-folder :queue (list (techo-queue-test-step 'trash)))
                            'parent-trashed)
                      (cons (techo-queue-test-folder :base trashed
                                                     :queue (list (techo-queue-test-step 'untrash)))
                            nil))))
    (pcase-dolist (`(,folder . ,why) cases)
      (let* ((context (list :records (list folder)))
             (make (list :op 'make :id "C" :kind "note" :parent "P"
                         :save (techo-queue-test-content "c0") :status nil))
             (made (techo-queue-test-take nil 'make :records (list folder) :command make)))
        (should (eq (techo-queue-precheck (techo-queue-test-record) 'move "P" context) why))
        (if why
            (progn (should (eq (plist-get made :next) 'none))
                   (should-not (plist-get made :record)))
          (should (eq (plist-get made :next) 'idle)))))))

(ert-deftest techo-queue-test-cancels-and-a-retry-no-model-met ()
  "Cancels and a retry no exploration reached, held on the core's own step.
The take stops on each, for want of a row."
  ;; A refused replace cancelled: the save still differs, so the slot takes its place again, last.
  (let ((step (techo-queue-test-own-step
               (techo-queue-test-record
                :state 'refused :reason 'wrong_state :save (techo-queue-test-content "n2")
                :queue (list (techo-queue-test-step 'replace nil 3) (techo-queue-test-step 'archive nil 4))
                :given-up (list (techo-queue-test-request 'replace :body (techo-queue-test-content "n2"))))
               'cancel)))
    (should (equal (plist-get (car step) :queue)
                   (list (techo-queue-test-step 'archive nil 4) (techo-queue-test-step 'replace nil 7))))
    (should (eql (cdr step) 8)))
  ;; A create at rest, sent before, nothing frozen or given up now: watched, not dropped.
  (should (eq (plist-get (car (techo-queue-test-own-step
                               (techo-queue-test-record :base nil
                                                        :queue (list (techo-queue-test-step 'create)))
                               'cancel))
                         :state)
              'watch))
  ;; An identity review a late answer settled is ours: kept, cancelled, its trash to follow.
  (should (plist-get (car (techo-queue-test-own-step
                           (techo-queue-test-record
                            :base nil :state 'review :reason 'identity :settled t
                            :queue (list (techo-queue-test-step 'create))
                            :given-up (list (techo-queue-test-request 'create :if-match nil :was nil)))
                           'cancel))
                     :cancelled))
  ;; A node known and at rest has nothing to cancel; one at rest, nothing to retry.
  (should-error (techo-queue-test-own-step (techo-queue-test-record
                                            :queue (list (techo-queue-test-step 'archive)))
                                           'cancel)
                :type 'techo-queue-no-rule)
  (should-error (techo-queue-test-own-step (techo-queue-test-record) 'retry)
                :type 'techo-queue-no-rule))

(ert-deftest techo-queue-test-a-create-in-review-cancelled-orphans-what-waits-at-rest ()
  "A cancelled create in review orphans each node at rest depending on it, a promoted Note's included; not one busy."
  (let* ((review (techo-queue-test-folder
                  :base nil :state 'review :reason 'unresolved
                  :attempt (techo-queue-test-request 'create :rid "P1" :if-match nil :was nil
                                                     :body (techo-queue-test-content ""))))
         (records (list (techo-queue-test-record :id "C" :base nil :freezes 0
                                                 :queue (list (techo-queue-test-step 'create "P")))
                        (techo-queue-test-record :id "D" :dependency "P")
                        (techo-queue-test-record :id "E" :base nil :state 'out
                                                 :attempt (techo-queue-test-request
                                                           'create :rid "E1" :arg "P" :if-match nil
                                                           :was nil))))
         (taken (techo-queue-test-take review 'cancel :records records)))
    (should (eq (plist-get taken :next) 'watch))
    (should (equal (plist-get taken :others) '(("C" orphaned) ("D" orphaned))))))

(ert-deftest techo-queue-test-a-resolution-takes-the-head-and-drops-the-field-in-question ()
  "The person's resolution takes the head as the base, drops the steps on the field in question and a create, and keeps the rest."
  (let* ((head (techo-queue-test-node :revision 5 :state "archived" :text "peer"))
         (review (techo-queue-test-record
                  :state 'review :reason 'state :save (techo-queue-test-content "mine")
                  :queue (list (techo-queue-test-step 'trash nil 3) (techo-queue-test-step 'move "P" 4)
                               (techo-queue-test-step 'replace nil 5))
                  :given-up (list (techo-queue-test-request 'trash))))
         (parent (list (techo-queue-test-folder)))
         (taken (techo-queue-test-take review 'resolve :head head :records parent))
         (after (plist-get taken :record)))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get after :base) head))
    (should (equal (plist-get after :queue)
                   (list (techo-queue-test-step 'move "P" 4) (techo-queue-test-step 'replace nil 5))))
    (should (equal (plist-get after :save) (techo-queue-test-content "mine")))
    (should-not (plist-get after :given-up))
    ;; Settled, it is the queue's to re-check, not the person's.
    (should (stringp (plist-get (techo-queue-test-take (plist-put (copy-sequence review) :settled t)
                                                       'resolve :head head :records parent)
                                :stop))))
  ;; A prose review takes the head's content as the save.
  (let ((taken (techo-queue-test-take (techo-queue-test-record
                                       :state 'review :reason 'prose :save (techo-queue-test-content "mine")
                                       :queue (list (techo-queue-test-step 'replace nil 3)))
                                      'resolve :head (techo-queue-test-node :revision 5 :text "peer"
                                                                            :tags '("t")))))
    (should (equal (plist-get (plist-get taken :record) :save) (techo-queue-test-content "peer" '("t"))))
    (should-not (plist-get (plist-get taken :record) :queue)))
  ;; An identity review drops the create: the node is the head's.
  (let ((taken (techo-queue-test-take (techo-queue-test-record
                                       :base nil :state 'review :reason 'identity
                                       :queue (list (techo-queue-test-step 'create "P")))
                                      'resolve :head (techo-queue-test-node :revision 1 :text "theirs"))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue)
                   (list (techo-queue-test-step 'replace nil 7))))))

(ert-deftest techo-queue-test-a-resolution-of-has-children-lets-the-purge-go-on ()
  "A `has_children' review resolved: the folder purge's loop goes on, from the base it has."
  (let* ((loop (list (techo-queue-test-step 'children "G" 3 3) (techo-queue-test-step 'trash nil 4 3)
                     (techo-queue-test-step 'purge "G" 5 3)))
         (review (techo-queue-test-folder :state 'review :reason 'has_children :queue loop))
         (head (techo-queue-test-node :kind "project" :text "" :revision 6))
         (taken (techo-queue-test-take review 'resolve :head head
                                       :records (list (techo-queue-test-folder :id "G")))))
    (should (equal (techo-queue-facts review 'resolve (list :head head :sync '(:synced "m0")))
                   '(has-children-review)))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue) loop))
    (should (equal (plist-get (plist-get taken :record) :base) (plist-get review :base)))))

(ert-deftest techo-queue-test-a-resolution-of-a-node-gone ()
  "A review whose node is gone at the resolution: dead, or purged.
Purged with a purge of ours queued.  No model met it: the facts are
held, and the core's own step; the take stops.  A resolution not
given the head stops."
  (let ((review (techo-queue-test-record :state 'review :reason 'state
                                         :queue (list (techo-queue-test-step 'trash))))
        (purging (techo-queue-test-record :state 'review :reason 'state
                                          :queue (list (techo-queue-test-step 'purge)))))
    (dolist (head '(nil purged))
      (should (equal (techo-queue-facts review 'resolve (list :head head :sync '(:synced "m0")))
                     '(head-gone)))
      (should (equal (techo-queue-facts purging 'resolve (list :head head :sync '(:synced "m0")))
                     '(head-gone purge-queued)))
      (should (eq (plist-get (car (techo-queue-test-own-step review 'resolve :head head)) :state)
                  'dead))
      (should (eq (plist-get (car (techo-queue-test-own-step purging 'resolve :head head)) :state)
                  'purged)))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take review 'resolve) :stop)
                                            "")))))

;;;; M3a3: other nodes' events

(ert-deftest techo-queue-test-a-move-children-answer-rechecks-each-child-under-the-folder ()
  "A move-children answer re-checks each child under the folder, first and once.
Not one dead, purged or watched, nor one re-checked already, nor
another folder's; and not on an answer set aside or refused
`restored', nor on a folder no longer out."
  (let* ((call (techo-queue-test-request 'children :rid nil
                                         :step (techo-queue-test-step 'children "G" 3 3)))
         (folder (techo-queue-test-folder :id "F" :state 'out :attempt call
                                          :queue (list (techo-queue-test-step 'trash nil 4 3))))
         (records (list (techo-queue-test-folder :id "G")
                        (techo-queue-test-record :id "C1" :base (techo-queue-test-node :parent "F")
                                                 :queue (list (techo-queue-test-step 'replace nil 2)))
                        (techo-queue-test-record :id "C2" :base (techo-queue-test-node :parent "F")
                                                 :state 'dead)
                        (techo-queue-test-record :id "C3" :base (techo-queue-test-node :parent "F")
                                                 :queue (list (techo-queue-test-step 'recheck)))
                        (techo-queue-test-record :id "C4" :base (techo-queue-test-node :parent "G"))
                        (techo-queue-test-record :id "C5" :base (techo-queue-test-node :parent "F")
                                                 :state 'out
                                                 :attempt (techo-queue-test-request 'archive :rid "C51"))))
         (answer (list :rid nil :status 200 :code nil :replayed nil :revision nil :node nil
                       :moved 1 :left 1))
         (context (list :records records :answer answer :sync '(:synced "m0")))
         (taken (techo-queue-test-take folder 'applied :records records :answer answer)))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get taken :others)
                   '(("C1" recheck-queued :folder "F") ("C5" recheck-queued :folder "F"))))
    (should-not (techo-queue-others folder 'applied (append (list :mark-facts '(mark-new)) context)
                                    folder))
    (should-not (techo-queue-others folder 'restored
                                    (list :records records :sync '(:synced "m0")
                                          :answer (list :rid nil :status 412 :code "restored"))
                                    folder))
    (should-not (techo-queue-others (plist-put (copy-sequence folder) :state 'dead) 'applied context
                                    nil))
    (let ((child (techo-queue-test-take (nth 1 records) 'recheck-queued :folder "F")))
      (should (eq (plist-get child :next) 'idle))
      (should (equal (plist-get (plist-get child :record) :queue)
                     (list (techo-queue-test-step 'recheck) (techo-queue-test-step 'replace nil 2)))))
    (dolist (other (list (nth 2 records) (nth 3 records) (nth 4 records) (car records)))
      (should (stringp (plist-get (techo-queue-test-take other 'recheck-queued :folder "F") :stop))))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take (nth 1 records)
                                                                              'recheck-queued)
                                                       :stop)
                                            "")))))

(ert-deftest techo-queue-test-a-carrier-is-a-request-whose-tags-hold-the-old-name ()
  "A tag command's loop finished marks each request of a node whose tags hold the old name: frozen or given up."
  (let* ((carrying (techo-queue-test-request 'replace :rid "N2"
                                             :body (techo-queue-test-content "n2" '("old" "x"))))
         (other (techo-queue-test-request 'replace :rid "N1" :if-match 2
                                          :body (techo-queue-test-content "n1" '("new"))))
         (record (techo-queue-test-record :state 'out :attempt carrying :given-up (list other)
                                          :save (techo-queue-test-content "n2" '("old" "x"))))
         (taken (techo-queue-test-take record 'carrier-marked :old "old")))
    (should (eq (plist-get taken :next) 'out))
    (should (equal (plist-get (plist-get taken :record) :attempt)
                   (plist-put (copy-sequence carrying) :carrier t)))
    (should (equal (plist-get (plist-get taken :record) :given-up) (list other)))
    (should (string-match-p "not given" (or (plist-get (techo-queue-test-take record 'carrier-marked)
                                                       :stop)
                                            "")))))

(ert-deftest techo-queue-test-another-nodes-event-knows-only-a-landing-taken ()
  "An event another node's step raised has one fact, a landing taken, whatever else the record holds."
  (let ((record (techo-queue-test-record :state 'read :base-mark "m9" :held nil
                                         :true-base (techo-queue-test-node :revision 4)
                                         :landing-taken (techo-queue-test-request 'archive))))
    (dolist (event '(orphaned recheck-queued carrier-marked))
      (should (equal (techo-queue-facts record event (list :sync '(:synced "m0") :folder "P"
                                                           :old "old"))
                     '(took-landing))))
    (should (eq (plist-get (techo-queue-test-take record 'carrier-marked :old "old") :next) 'read))))

(ert-deftest techo-queue-test-a-step-changes-nothing-it-is-given ()
  "No event of M3a3's changes the record or the context it is given."
  (let* ((record (techo-queue-test-record
                  :queue (list (techo-queue-test-step 'move "P"))
                  :given-up (list (techo-queue-test-request 'archive
                                                            :body (techo-queue-test-content
                                                                   "n0" '("old"))))))
         (context (list :records (list (techo-queue-test-folder)
                                       (techo-queue-test-record :id "C" :base nil :freezes 0
                                                                :queue (list (techo-queue-test-step
                                                                              'create "P"))))
                        :sync '(:synced "m0") :seq 7 :old "old" :folder "P"
                        :head (techo-queue-test-node :revision 5)
                        :command (list :op 'folder-purge)))
         (copies (copy-tree (list record context))))
    (dolist (event '(make save promote command cancel retry resolve recheck orphaned
                          recheck-queued carrier-marked))
      (techo-queue-take record event context)
      (ignore-errors (techo-queue--outcome record event context))
      (should (equal (list record context) copies)))))

;;;; M3a3, round 2 of the review

(defun techo-queue-test-stop (record event &rest context)
  "Return the stop of EVENT on RECORD with CONTEXT, a string, or nil when taken.
As `techo-queue-test-take', but with no step counter unless CONTEXT
gives one; a signal escaping the take is nil too, so a spec fails by
an assertion."
  (ignore-errors
    (plist-get (techo-queue-take record event
                                 (append context (list :sync '(:synced "m0" :left nil
                                                                        :suspect nil)
                                                       :rid-new "N9")))
               :stop)))

(ert-deftest techo-queue-test-a-command-missing-a-datum-stops ()
  "A command missing a datum the step reads stops: absent is never a value.
A save with no content, a move with no parent named, a promotion with
no Task, a make with no parent named.  A move to the top level names
its parent, nil, and goes."
  (let* ((record (techo-queue-test-record :base (techo-queue-test-node :parent "P")
                                          :save (techo-queue-test-content "n1")
                                          :queue (list (techo-queue-test-step 'replace nil 3))))
         (records (list (techo-queue-test-folder)))
         (context (list :records records :sync '(:synced "m0") :seq 7)))
    (dolist (case (list (list record 'save '(:op save))
                        (list record 'command '(:op move) 'facts)
                        (list record 'promote (list :op 'promote :id "N" :parent "P"
                                                    :save (techo-queue-test-content "s1")
                                                    :task-save (techo-queue-test-content "t0")))
                        (list nil 'make (list :op 'make :id "C" :kind "note" :status nil
                                              :save (techo-queue-test-content "c0"))
                              'facts)
                        (list nil 'make (list :op 'promote :id "N" :parent "P"
                                              :save (techo-queue-test-content "s1")
                                              :task-save (techo-queue-test-content "t0")))))
      (let ((given (append (list :command (nth 2 case)) context)))
        (should (string-match-p "not given" (or (techo-queue-test-stop (nth 0 case) (nth 1 case)
                                                                       :records records :seq 7
                                                                       :command (nth 2 case))
                                                "")))
        ;; The facts of a make read its parent, those of a move its parent too.
        (when (nth 3 case)
          (should (eq (car (condition-case problem
                               (progn (techo-queue-facts (nth 0 case) (nth 1 case) given) nil)
                             (techo-queue-not-given problem)))
                      'techo-queue-not-given)))
        (should (eq (car (condition-case problem
                             (progn (techo-queue--outcome (nth 0 case) (nth 1 case) given) nil)
                           (techo-queue-not-given problem)))
                    'techo-queue-not-given))))
    (let ((taken (techo-queue-test-take record 'command :records records
                                        :command '(:op move :arg nil))))
      (should (eq (plist-get taken :next) 'idle))
      (should (equal (plist-get (plist-get taken :record) :queue)
                     (list (techo-queue-test-step 'replace nil 3)
                           (techo-queue-test-step 'move nil 7)))))))

(ert-deftest techo-queue-test-a-step-queued-with-no-counter-stops ()
  "A step that queues one, given no step counter, stops: never queued at 0.
A command's step, a save's content slot, and a cancelled create's
trash.  A step that queues nothing needs no counter."
  (let ((records (list (techo-queue-test-folder))))
    (dolist (case (list (list (techo-queue-test-record) 'command '(:op archive))
                        (list (techo-queue-test-record) 'save
                              (list :op 'save :save (techo-queue-test-content "n2")))))
      (should (string-match-p "not given" (or (techo-queue-test-stop (nth 0 case) (nth 1 case)
                                                                     :records records
                                                                     :command (nth 2 case))
                                              ""))))
    (should (string-match-p "not given"
                            (or (techo-queue-test-stop
                                 (techo-queue-test-record :base nil :state 'review :reason 'prose
                                                          :cancelled t
                                                          :save (techo-queue-test-content "mine"))
                                 'resolve :head (techo-queue-test-node :revision 2 :text "theirs"))
                                "")))
    (let ((taken (techo-queue-take (techo-queue-test-record) 'save
                                   (list :sync '(:synced "m0")
                                         :command (list :op 'save
                                                        :save (techo-queue-test-content "n0"))))))
      (should (eq (plist-get taken :next) 'idle))
      (should-not (plist-get (plist-get taken :client) :queue-seq)))))

(ert-deftest techo-queue-test-one-answer-may-recheck-and-orphan-one-child ()
  "One answer may raise two events on one node: a re-check, then an orphan.
F's move-children call answered 404: F is gone, so X under it is
re-checked; X's own folder purge waits on F, now lost, so X is
orphaned too.  No model met it, so the take stops: the events are
pinned on `techo-queue-others'."
  (let* ((call (techo-queue-test-request 'children :rid nil
                                         :step (techo-queue-test-step 'children "G" 3 3)))
         (folder (techo-queue-test-folder :id "F" :state 'out :attempt call
                                          :queue (list (techo-queue-test-step 'trash nil 4 3)
                                                       (techo-queue-test-step 'purge "G" 5 3))))
         (child (techo-queue-test-folder :id "X"
                                         :base (techo-queue-test-node :kind "project" :text ""
                                                                      :parent "F")
                                         :queue (list (techo-queue-test-step 'children "F" 6 6)
                                                      (techo-queue-test-step 'trash nil 7 6)
                                                      (techo-queue-test-step 'purge "F" 8 6))))
         (context (list :records (list (techo-queue-test-folder :id "G") child)
                        :answer (list :rid nil :status 404 :code "not_found" :replayed nil
                                      :revision nil :node nil :moved nil :left nil)
                        :sync '(:synced "m0" :left nil :suspect nil) :seq 9))
         (after (car (techo-queue--outcome folder 'not-found context))))
    (should (techo-queue-lost-p "F" after nil))
    (should (equal (techo-queue-others folder 'not-found context after)
                   '(("X" recheck-queued :folder "F") ("X" orphaned))))))

(ert-deftest techo-queue-test-a-late-orphan-stops ()
  "An orphan is taken only while the node depends on a node lost or cancelled.
Lost: dead, purged, watched or dropped; a create cancelled in review
orphans what depends on it, a promoted Note's included.  An orphan
that arrives once the node waited on is back at rest stops: the
model raises none then."
  (let ((waiting (techo-queue-test-record :queue (list (techo-queue-test-step 'move "G" 3))))
        (promoted (techo-queue-test-record :dependency "T")))
    (dolist (state '(dead purged watch))
      (should (eq (plist-get (techo-queue-test-take waiting 'orphaned
                                                    :records (list (techo-queue-test-folder
                                                                    :id "G" :state state)))
                             :next)
                  'review)))
    (should (eq (plist-get (techo-queue-test-take waiting 'orphaned) :next) 'review))
    (should (eq (plist-get (techo-queue-test-take
                            waiting 'orphaned
                            :records (list (techo-queue-test-folder :id "G" :base nil :state 'review
                                                                    :reason 'unresolved
                                                                    :cancelled t)))
                           :next)
                'review))
    (should (eq (plist-get (techo-queue-test-take
                            promoted 'orphaned
                            :records (list (techo-queue-test-record :id "T" :kind "task" :base nil
                                                                    :state 'review :reason 'prose
                                                                    :cancelled t)))
                           :next)
                'review))
    (should (stringp (plist-get (techo-queue-test-take
                                 waiting 'orphaned :records (list (techo-queue-test-folder :id "G")))
                                :stop)))
    (should-error (techo-queue-test-own-step waiting 'orphaned
                                             :records (list (techo-queue-test-folder :id "G")))
                  :type 'techo-queue-no-rule)
    ;; A node busy is no orphan, whatever it waits on.
    (should-error (techo-queue-test-own-step (plist-put (copy-sequence waiting) :state 'out)
                                             'orphaned
                                             :records (list (techo-queue-test-folder
                                                             :id "G" :state 'dead)))
                  :type 'techo-queue-no-rule)))

(ert-deftest techo-queue-test-a-step-finds-each-record-by-its-id ()
  "A step finds each node by its ID, never by a walk of every record.
An answer whose orphan scan asks two hundred nodes what they wait on,
and a cancel in review with two hundred dependants, walk the records
a few times at most, not once a node: so a step stays linear in the
records (the benchmark, `test/techo-queue-bench.el')."
  (let* ((walks 0)
         (real (symbol-function 'seq-find))
         (waiting (cl-loop for i below 200
                           collect (techo-queue-test-record
                                    :id (format "W%03d" i) :base nil :freezes 0
                                    :queue (list (techo-queue-test-step 'create "P" i)))))
         (body (techo-queue-test-content "n2"))
         (out (techo-queue-test-record :state 'out :save body
                                       :attempt (techo-queue-test-request 'replace :body body)))
         (review (techo-queue-test-folder
                  :base nil :state 'review :reason 'unresolved
                  :attempt (techo-queue-test-request 'create :rid "P1" :if-match nil :was nil
                                                     :body (techo-queue-test-content "")))))
    (cl-letf (((symbol-function 'seq-find)
               (lambda (&rest args) (cl-incf walks) (apply real args))))
      (let ((taken (techo-queue-test-take out 'applied
                                          :records (cons (techo-queue-test-folder) waiting)
                                          :answer (techo-queue-test-answer
                                                   :node (techo-queue-test-node :revision 4
                                                                                :text "n2")))))
        (should (eq (plist-get taken :next) 'idle))
        (should-not (plist-get taken :others)))
      (should (< walks 20))
      (setq walks 0)
      (let ((taken (techo-queue-test-take review 'cancel :records waiting)))
        (should (eq (plist-get taken :next) 'watch))
        (should (= (length (plist-get taken :others)) 200)))
      (should (< walks 20)))))

(ert-deftest techo-queue-test-a-cancelled-orphan-keeps-its-other-steps ()
  "An orphaned step cancelled is dropped alone: the node's other steps stay."
  (let ((taken (techo-queue-test-take
                (techo-queue-test-record :state 'review :reason 'orphaned :freezes 0
                                         :queue (list (techo-queue-test-step 'move "G" 3)
                                                      (techo-queue-test-step 'archive nil 4)))
                'cancel :records (list (techo-queue-test-folder :id "G" :state 'dead)))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue)
                   (list (techo-queue-test-step 'archive nil 4))))))

(ert-deftest techo-queue-test-a-cancelled-create-resolved-owes-its-trash ()
  "A cancelled create's review, resolved, takes the head and queues the trash it owes."
  (let ((taken (techo-queue-test-take
                (techo-queue-test-record :base nil :state 'review :reason 'prose :cancelled t
                                         :save (techo-queue-test-content "mine"))
                'resolve :head (techo-queue-test-node :revision 2 :text "theirs"))))
    (should (eq (plist-get taken :next) 'idle))
    (should (equal (plist-get (plist-get taken :record) :queue)
                   (list (techo-queue-test-step 'trash nil 7))))
    (should (equal (plist-get taken :client) '(:queue-seq 8)))))

(ert-deftest techo-queue-test-a-parent-whose-delete-is-out-takes-nothing-into-it ()
  "A parent whose purge is frozen, its DELETE out, takes no move nor make into it."
  (let* ((folder (techo-queue-test-folder :id "F" :state 'out
                                          :base (techo-queue-test-node :kind "project" :text ""
                                                                       :state "trashed")
                                          :attempt (techo-queue-test-request 'purge :rid "F3")))
         (moved (techo-queue-test-take (techo-queue-test-record) 'command :records (list folder)
                                       :command '(:op move :arg "F")))
         (made (techo-queue-test-take nil 'make :records (list folder)
                                      :command (list :op 'make :id "C" :kind "note" :parent "F"
                                                     :save (techo-queue-test-content "c0")
                                                     :status nil))))
    (should (eq (techo-queue-precheck (techo-queue-test-record) 'move "F" (list :records (list folder)))
                'no-parent))
    (should (eq (plist-get moved :next) 'idle))
    (should-not (plist-get (plist-get moved :record) :queue))
    (should (eq (plist-get made :next) 'none))
    (should-not (plist-get made :record))))

(ert-deftest techo-queue-test-a-create-cancelled-in-flight-keeps-its-given-up-ids ()
  "A create cancelled with a copy out keeps every ID given up: each may still land."
  (let* ((given (techo-queue-test-request 'create :rid "N1" :if-match nil :was nil
                                          :body (techo-queue-test-content "n0")))
         (taken (techo-queue-test-take
                 (techo-queue-test-record
                  :base nil :state 'out :freezes 2 :given-up (list given)
                  :attempt (techo-queue-test-request 'create :rid "N2" :if-match nil :was nil
                                                     :body (techo-queue-test-content "n0")))
                 'cancel)))
    (should (eq (plist-get taken :next) 'out))
    (should (equal (plist-get (plist-get taken :record) :given-up) (list given)))))

(ert-deftest techo-queue-test-a-create-dropped-in-review-orphans-its-promoted-note ()
  "A create in review dropped by its cancel orphans a Note promoted to wait on it."
  (let ((taken (techo-queue-test-take
                (techo-queue-test-record :id "T" :kind "task" :base nil :state 'review
                                         :reason 'identity :queue (list (techo-queue-test-step 'create))
                                         :given-up (list (techo-queue-test-request
                                                          'create :rid "T1" :if-match nil :was nil)))
                'cancel :records (list (techo-queue-test-record :id "S" :dependency "T")))))
    (should (eq (plist-get taken :next) 'none))
    (should (equal (plist-get taken :others) '(("S" orphaned))))))

(ert-deftest techo-queue-test-an-event-another-node-raised-twice-stops-the-second-time ()
  "An orphan or a re-check taken twice stops the second time: a retried transaction is safe."
  (let* ((records (list (techo-queue-test-folder :id "G" :state 'dead)))
         (once (plist-get (techo-queue-test-take
                           (techo-queue-test-record :queue (list (techo-queue-test-step 'move "G" 3)))
                           'orphaned :records records)
                          :record))
         (child (plist-get (techo-queue-test-take
                            (techo-queue-test-record :base (techo-queue-test-node :parent "F"))
                            'recheck-queued :folder "F")
                           :record)))
    (should (eq (plist-get once :state) 'review))
    (should (stringp (plist-get (techo-queue-test-take once 'orphaned :records records) :stop)))
    (should (equal (plist-get child :queue) (list (techo-queue-test-step 'recheck))))
    (should (stringp (plist-get (techo-queue-test-take child 'recheck-queued :folder "F") :stop)))))

(ert-deftest techo-queue-test-a-recheck-step-is-never-frozen ()
  "The core's send never freezes a re-check, whatever calls it: a re-check is read."
  (let ((record (techo-queue-test-record :queue (list (techo-queue-test-step 'recheck)))))
    (should-error (techo-queue--dispatched record (list :sync '(:synced "m0") :rid-new "N9"))
                  :type 'techo-queue-no-rule)))

;;;; A Note seen from the queue (slice M3a4)

(defun techo-queue-test-note (&rest fields)
  "Return a Note's node as the shell has it, FIELDS, a plist, changing it."
  (let ((node (list :id "N" :kind "note" :revision 2 :state "active" :parent nil
                    :title "Shopping" :body "* apples\n" :content-type "text/org"
                    :props '((at . "2026-12-18")) :tags ["work"])))
    (while fields (setq node (plist-put node (pop fields) (pop fields))))
    node))

(ert-deftest techo-queue-test-a-note-node-is-the-core-s-node ()
  "A Note's node in the core's form: its title and body one prose value.
Its kind, revision, state, parent, tags, content type and props as the
shell keeps them; no mentions, and, no Task, no status.  No node stays
no node."
  (should (equal (techo-queue-note-node (techo-queue-test-note))
                 (list :kind "note" :revision 2 :state "active" :parent nil
                       :text '("Shopping" "* apples\n") :mentions nil :tags ["work"]
                       :status nil :content-type "text/org" :props '((at . "2026-12-18")))))
  (should (equal (list (techo-queue-note-node nil) (techo-queue-note-node 'gone)) '(nil gone))))

(ert-deftest techo-queue-test-a-task-node-has-its-status ()
  "A Task's node has the status its props name, TODO when they name none.
A Note's has none (slice M3c6)."
  (should (equal (mapcar (lambda (props)
                           (plist-get (techo-queue-note-node
                                       (techo-queue-test-note :kind "task" :props props))
                                      :status))
                         '(((status . "DONE") (closed . 1)) ((status . "WONTDO")) nil))
                 '("DONE" "WONTDO" "TODO")))
  (should-not (plist-get (techo-queue-note-node (techo-queue-test-note :props '((status . "DONE"))))
                         :status)))

(ert-deftest techo-queue-test-a-task-s-status-step-follows-content-and-a-move ()
  "A status step the latest save asks for is queued after content and a move.
Content goes first; a move waiting on its new parent lets the status
step pass (operations.md E); on a base in the server's trash it is
held (C).  Refused, it holds the op the latest save asks for now, as a
refused move holds the save's parent (slice M3c6)."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (task (techo-queue-test-note :kind "task" :props '((status . "TODO"))))
         (view (lambda (pending moving status &optional base move)
                 (techo-queue-note-view (list :id "N" :machine 'upload :state 'idle
                                              :base (or base task) :move move)
                                        pending moving status)))
         (waiting (list :records (list (techo-queue-note-view
                                        (list :id parent :machine 'create :state 'queued
                                              :save (list :id parent :kind "project"))
                                        nil)))))
    (should (equal (plist-get (funcall view t (list parent) '(done)) :queue)
                   (list (techo-queue-note-step 'replace) (techo-queue-note-step 'move parent)
                         (techo-queue-note-step 'done))))
    (should (equal (techo-queue-eligible (funcall view t (list parent) '(done)) waiting)
                   (list (techo-queue-note-step 'replace))))
    (should (equal (techo-queue-eligible (funcall view nil (list parent) '(done)) waiting)
                   (list (techo-queue-note-step 'done))))
    (should (equal (techo-queue-eligible (funcall view nil nil '(wontdo)
                                                  (techo-queue-test-note :kind "task"
                                                                         :state "trashed"))
                                         nil)
                   '(nil . held)))
    (let ((refused (list :state 'refused :queue (list (techo-queue-note-step 'done)) :sends 0)))
      (should (equal (plist-get (funcall view nil nil '(wontdo) nil refused) :queue)
                     (list (techo-queue-note-step 'wontdo))))
      (should (equal (plist-get (funcall view nil nil nil nil refused) :queue)
                     (list (techo-queue-note-step 'done)))))))

(ert-deftest techo-queue-test-same-node-compares-content-type-and-props ()
  "Two Notes' nodes differing in their content type or their props are not the same."
  (let ((node (techo-queue-note-node (techo-queue-test-note))))
    (should (techo-queue--same-node-p node (techo-queue-note-node (techo-queue-test-note))))
    (should-not (techo-queue--same-node-p
                 node (techo-queue-note-node (techo-queue-test-note :content-type "text/plain"))))
    (should-not (techo-queue--same-node-p
                 node (techo-queue-note-node (techo-queue-test-note :props nil))))))

(ert-deftest techo-queue-test-a-note-view-queues-its-create-till-it-is-frozen ()
  "A create not yet answered is a create step, at rest; frozen, it is out.
At rest it may go: a Note has no parent to wait on."
  (let ((queued (techo-queue-note-view '(:id "N" :machine create :state queued) t))
        (out (techo-queue-note-view '(:id "N" :machine create :state creating :rid "r1") t)))
    (should (equal (list (plist-get queued :state) (plist-get queued :base)
                         (plist-get queued :queue) (techo-queue-eligible queued nil))
                   (list 'idle nil (list (techo-queue-note-step 'create))
                         (list (techo-queue-note-step 'create)))))
    (should (equal (list (plist-get out :state) (plist-get out :queue)
                         (plist-get (plist-get out :attempt) :rid)
                         (plist-get (plist-get out :attempt) :step))
                   (list 'out nil "r1" (techo-queue-note-step 'create))))
    (should (equal (techo-queue-eligible out nil) '(nil . out)))
    ;; Answered, a create's record queues its content slot, as an upload's does.
    (should (equal (plist-get (techo-queue-note-view
                               (list :id "N" :machine 'create :state 'established
                                     :base (techo-queue-test-note))
                               t)
                              :queue)
                   (list (techo-queue-note-step 'replace))))))

(ert-deftest techo-queue-test-a-note-view-queues-its-content-slot-while-pending ()
  "An upload at rest queues its content slot while its save is not agreed.
On a base in the server's trash the slot is held; archived, it goes."
  (cl-flet ((view (state pending &optional base)
              (techo-queue-note-view
               (list :id "N" :machine 'upload :state state
                     :base (or base (techo-queue-test-note))
                     :attempt '(:rid "r2" :if-match 2))
               pending)))
    (should (equal (plist-get (view 'idle nil) :queue) nil))
    (should (equal (techo-queue-eligible (view 'idle nil) nil) '(nil . done)))
    (should (equal (techo-queue-eligible (view 'idle t) nil)
                   (list (techo-queue-note-step 'replace))))
    (should (equal (techo-queue-eligible (view 'idle t (techo-queue-test-note :state "trashed")) nil)
                   '(nil . held)))
    (should (equal (techo-queue-eligible (view 'idle t (techo-queue-test-note :state "archived"))
                                         nil)
                   (list (techo-queue-note-step 'replace))))
    (should (equal (list (plist-get (view 'waiting t) :state) (plist-get (view 'waiting t) :queue)
                         (plist-get (plist-get (view 'waiting t) :attempt) :if-match))
                   '(out nil 2)))))

(ert-deftest techo-queue-test-a-note-view-has-its-kind-and-its-create-s-parent ()
  "A view's kind is its record's, and its create names the parent (slice M3b3).
The kind is the base's, else the latest save's: a Project's view is a
Project's.  At rest the create carries the latest save's parent, which
a save may still change; frozen, the parent it was sent with."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (other "019ae000-0000-7000-8000-0000000000f1")
         (save (list :id "N" :kind "project" :title "T" :body "" :parent parent))
         (queued (techo-queue-note-view (list :id "N" :machine 'create :state 'queued :save save) t))
         (out (techo-queue-note-view (list :id "N" :machine 'create :state 'creating :rid "r1"
                                           :frozen save :save (plist-put (copy-sequence save)
                                                                         :parent other))
                                     t)))
    (should (equal (list (plist-get queued :kind) (plist-get queued :queue))
                   (list "project" (list (techo-queue-note-step 'create parent)))))
    (should (equal (list (plist-get out :kind) (plist-get (plist-get out :attempt) :step))
                   (list "project" (techo-queue-note-step 'create parent))))
    (should (equal (plist-get (techo-queue-note-view (list :id "N" :machine 'upload :state 'idle
                                                           :base (techo-queue-test-note :kind "journal")
                                                           :save save)
                                                     t)
                              :kind)
                   "journal"))))

(ert-deftest techo-queue-test-a-note-s-create-waits-on-its-parent-s-create ()
  "A Note's create under P goes once P's create is answered (E, B1).
Till then it waits, naming P; so it does while P is in the server's
trash.  A create at the top level waits on nothing."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (child (techo-queue-note-view
                 (list :id "C" :machine 'create :state 'queued
                       :save (list :id "C" :kind "note" :title "" :body "" :parent parent))
                 t))
         (folder (lambda (&rest fields)
                   (techo-queue-note-view
                    (append (list :id parent :machine 'create :state 'queued
                                  :save (list :id parent :kind "project" :title "P" :body ""))
                            fields)
                    nil))))
    (should (equal (techo-queue-eligible child (list :records (list (funcall folder))))
                   (cons nil parent)))
    (should (equal (techo-queue-eligible child (list :records (list (funcall folder :state 'creating
                                                                             :rid "r1"))))
                   (cons nil parent)))
    (should (equal (techo-queue-eligible child (list :records (list (funcall folder :machine 'upload
                                                                             :state 'idle
                                                                             :base (techo-queue-test-note
                                                                                    :kind "project")))))
                   (list (techo-queue-note-step 'create parent))))
    (should (equal (techo-queue-eligible child (list :records (list (funcall folder :machine 'upload
                                                                             :state 'idle
                                                                             :base (techo-queue-test-note
                                                                                    :kind "project"
                                                                                    :state "trashed")))))
                   (cons nil parent)))
    (should (equal (techo-queue-eligible (techo-queue-note-view
                                          (list :id "C" :machine 'create :state 'queued
                                                :save (list :id "C" :kind "note" :title "" :body ""))
                                          t)
                                         nil)
                   (list (techo-queue-note-step 'create))))))

(ert-deftest techo-queue-test-a-note-view-maps-every-machine-state ()
  "Each state of a Note's two machines is a state of the queue's table."
  (dolist (machine '(create upload))
    (dolist (state (plist-get (if (eq machine 'create) techo-machine-create techo-machine-upload)
                              :states))
      (let ((view (techo-queue-note-view (list :id "N" :machine machine :state state) nil)))
        (should (equal (list machine state
                             (and (memq (plist-get view :state)
                                        (plist-get techo-machine-queue :states))
                                  t))
                       (list machine state t)))))))

;;;; A Note's lifecycle step (slice M3e3): the twins of the model's lifecycle and purge specs

;; Each twin is named for the model's spec in
;; `.plans/check-operations-specs.py' it follows, `test_' left out, as
;; the edges' are.  A Note's lifecycle step runs in its move's
;; queue-table record, after its content, its move and its Task command
;; (A1): the view (`techo-queue-note-view') says what may go, and the
;; move's record (`techo-queue-note-move'), handed the Note's base and
;; mark at each take, takes the person's command, the dispatch and the
;; answer through the table, as the shell takes a move's.

(defun techo-queue-test-upload (&rest fields)
  "Return n.org's upload record at rest, with FIELDS: its base at revision 2."
  (let ((record (list :id "N" :machine 'upload :state 'idle :base (techo-queue-test-note)
                      :base-mark "m0")))
    (while fields (setq record (plist-put record (pop fields) (pop fields))))
    record))

(defun techo-queue-test-life-sent (record op &rest context)
  "Return RECORD, a Note's upload record, once its lifecycle step OP is sent.
OP is the person's command on its move's record handed its base and
mark (`techo-queue-note-move'), then the dispatch freezes it with the
ID N9, through the table, as the shell takes a move; the move's record
kept on RECORD as the shell keeps it (`techo-queue-note-move-kept').
CONTEXT as `techo-queue-test-take' has it.  Fail on a stop."
  (let* ((move (or (techo-queue-note-move record nil nil (list op))
                   (techo-queue-note-move-new record)))
         (queued (apply #'techo-queue-test-take move 'command :command (list :op op) context))
         (frozen (apply #'techo-queue-test-take (plist-get queued :record) 'dispatch context)))
    (should-not (plist-get queued :stop))
    (should-not (plist-get frozen :stop))
    (should (eql (length (plist-get frozen :sends)) 1))
    (plist-put (copy-sequence record) :move
               (techo-queue-note-move-kept (plist-get frozen :record)))))

(defun techo-queue-test-life-answered (record answer &rest context)
  "Return the take of ANSWER, decoded, on RECORD's move record, as the shell's.
The record handed RECORD's base and mark (`techo-queue-note-move'),
the event the answer's (`techo-queue-answer-event').  CONTEXT as
`techo-queue-test-take' has it."
  (apply #'techo-queue-test-take (techo-queue-note-move record)
         (techo-queue-answer-event answer) :answer answer context))

(defun techo-queue-test-bodiless (node)
  "Return NODE with no `:text', as a lifecycle step's answer has no body."
  (let ((out (copy-sequence node)))
    (cl-remf out :text)
    out))

(defun techo-queue-test-life-view (record pending &optional life status)
  "Return RECORD's view with PENDING content, the lifecycle step LIFE and STATUS.
LIFE and STATUS, an op or nil, as the shell's judgements give them."
  (techo-queue-note-view record pending nil (and status (list status)) (and life (list life))))

(ert-deftest techo-queue-test-a-note-s-lifecycle-step-follows-its-content ()
  "A Note's lifecycle step goes after its content (A1, operations.md C).
Content, then a Task command, then the step: each waits for the one
before it, and nothing passes a move waiting on its new parent."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (record (techo-queue-test-upload
                  :base (techo-queue-test-note :kind "task" :props '((status . "TODO")))))
         (waiting (list :records (list (techo-queue-note-view
                                        (list :id parent :machine 'create :state 'queued
                                              :save (list :id parent :kind "project"))
                                        nil)))))
    (should (equal (plist-get (techo-queue-test-life-view record t 'trash 'done) :queue)
                   (list (techo-queue-note-step 'replace) (techo-queue-note-step 'done)
                         (techo-queue-note-step 'trash))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view record t 'trash) nil)
                   (list (techo-queue-note-step 'replace))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view record nil 'trash 'done) nil)
                   (list (techo-queue-note-step 'done))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view record nil 'archive) nil)
                   (list (techo-queue-note-step 'archive))))
    (should (equal (techo-queue-eligible (techo-queue-note-view record nil (list parent) nil
                                                                '(trash))
                                         waiting)
                   (cons nil parent)))))

(ert-deftest techo-queue-test-twin-archived-base-still-takes-writes ()
  "The twin of AnswerRows.test_archived_base_still_takes_writes.
Archived on the server, a Note's edit goes: an archived base holds no
step (the guide, \"Putting a node away\"), and its archive's 200 gives
the base its revision and state."
  (let* ((record (techo-queue-test-life-sent (techo-queue-test-upload) 'archive))
         (taken (techo-queue-test-life-answered
                 record (techo-queue-test-answer
                         :rid "N9" :revision 3
                         :node (techo-queue-test-bodiless
                               (techo-queue-test-node :revision 3 :state "archived"))))))
    (should (eq (plist-get taken :next) 'idle))
    (let ((base (plist-get (plist-get taken :record) :base)))
      (should (equal (list (plist-get base :revision) (plist-get base :state)) '(3 "archived")))
      (should (equal (techo-queue-eligible
                      (techo-queue-test-life-view (techo-queue-test-upload
                                                   :base (techo-queue-test-note :revision 3
                                                                                :state "archived"))
                                                  t)
                      nil)
                     (list (techo-queue-note-step 'replace)))))))

(ert-deftest techo-queue-test-twin-each-if-match-is-the-previous-answer-revision ()
  "The twin of Queue.test_each_if_match_is_the_previous_answer_revision.
A lifecycle step goes on the revision the step before it made: its
`If-Match' the base's revision when it is frozen."
  (let ((record (techo-queue-test-life-sent
                 (techo-queue-test-upload :base (techo-queue-test-note :revision 5)) 'trash)))
    (should (equal (list (plist-get (plist-get (plist-get record :move) :attempt) :if-match)
                         (plist-get (plist-get (plist-get record :move) :attempt) :rid)
                         (plist-get (plist-get (plist-get (plist-get record :move) :attempt) :step)
                                    :op))
                   '(5 "N9" trash)))))

(ert-deftest techo-queue-test-twin-purge-204-ends-purged ()
  "The twin of AnswerRows.test_purge_204_ends_purged.
Our DELETE's 204 ends the record Purged: nothing more is queued or sent."
  (let* ((record (techo-queue-test-life-sent
                  (techo-queue-test-upload :base (techo-queue-test-note :state "trashed")) 'purge))
         (taken (techo-queue-test-life-answered
                 record (techo-queue-test-answer :rid "N9" :status 204 :revision nil))))
    (should (eq (plist-get taken :next) 'purged))
    (should-not (plist-get (plist-get taken :record) :queue))
    (should-not (plist-get taken :sends))))

(ert-deftest techo-queue-test-twin-purge-replay-of-a-purged-node-ends-purged ()
  "The twin of AnswerRows.test_purge_replay_of_a_purged_node_ends_purged.
The DELETE's replay names no node, for it is gone: Purged."
  (let ((record (techo-queue-test-life-sent
                 (techo-queue-test-upload :base (techo-queue-test-note :state "trashed")) 'purge)))
    (should (eq (plist-get (techo-queue-test-life-answered
                            record (techo-queue-test-answer :rid "N9" :replayed t :revision 3
                                                            :node nil))
                           :next)
                'purged))))

(ert-deftest techo-queue-test-twin-purge-404-when-a-peer-purged-first-ends-purged-not-dead ()
  "The twin of the model's spec of this name, in its class AnswerRows.
A peer purged first: our DELETE's echoed 404 is our purge's effect
reached, Purged, never Dead.  A trash's 404 is Dead: the node was
purged elsewhere, and not by a request of ours."
  (let ((answer (techo-queue-test-answer :rid "N9" :status 404 :code "not_found" :revision nil)))
    (should (eq (plist-get (techo-queue-test-life-answered
                            (techo-queue-test-life-sent
                             (techo-queue-test-upload :base (techo-queue-test-note :state "trashed"))
                             'purge)
                            answer)
                           :next)
                'purged))
    (should (eq (plist-get (techo-queue-test-life-answered
                            (techo-queue-test-life-sent (techo-queue-test-upload) 'trash)
                            answer)
                           :next)
                'dead))))

(ert-deftest techo-queue-test-twin-an-echoed-404-to-a-delete-ends-purged-final-or-not ()
  "The twin of Silent.test_an_echoed_404_to_a_delete_ends_purged_final_or_not.
Whether the guide makes a DELETE's 404 final or not, and whatever its
code, the purge's effect is reached: Purged, as after its 204.  Purged,
the record takes no later answer."
  (let ((record (techo-queue-test-life-sent
                 (techo-queue-test-upload :base (techo-queue-test-note :state "trashed")) 'purge)))
    (dolist (code '("not_found" nil))
      (let ((taken (techo-queue-test-life-answered
                    record (techo-queue-test-answer :rid "N9" :status 404 :code code
                                                    :revision nil))))
        (should (equal (list code (plist-get taken :next)) (list code 'purged)))
        (let ((after (plist-get taken :record)))
          (should (equal (car (techo-queue-test-own-step
                               after 'applied
                               :answer (techo-queue-test-answer :rid "N9" :status 204
                                                                :revision nil)))
                         after)))))))

(ert-deftest techo-queue-test-twin-lifecycle-replay-past-its-revision-computes-its-effect ()
  "The twin of the model's spec of this name, in its class AnswerRows.
An archive's replay past the revision it made keeps no copy (the
guide, \"The numbers can skip\"): its true base is the base's state
archived, at the revision the archive made (e+1, operations.md B), to
be read: no copy is asked for.  The shell's upload reads the head
from it (`techo-sync--move-rereadable-p')."
  (let* ((record (techo-queue-test-life-sent (techo-queue-test-upload) 'archive))
         (taken (techo-queue-test-life-answered
                 record (techo-queue-test-answer
                         :rid "N9" :replayed t :revision 3
                         :node (techo-queue-test-bodiless
                                (techo-queue-test-node :revision 4 :state "archived")))))
         (read (plist-get taken :record))
         (true-base (plist-get read :true-base)))
    (should (eq (plist-get taken :next) 'read))
    (should (equal (list (plist-get true-base :revision) (plist-get true-base :state)
                         (plist-get true-base :text) (plist-get read :copy))
                   (list 3 "archived" (plist-get (techo-queue-note-node (techo-queue-test-note)) :text)
                         nil)))))

(ert-deftest techo-queue-test-twin-precheck-refuses-a-move-after-a-queued-trash ()
  "The twin of Queue.test_precheck_refuses_a_move_after_a_queued_trash.
While a Note's trash is out, its node is trashed as the queue projects
it: a move is refused at the command, nothing queued."
  (let* ((record (techo-queue-test-life-sent (techo-queue-test-upload) 'trash))
         (taken (techo-queue-test-take (techo-queue-note-move record) 'command
                                       :command (list :op 'move :arg nil))))
    (should (eq (techo-queue-precheck (techo-queue-note-move record) 'move nil nil) 'trashed))
    (should (equal (list (plist-get taken :next) (plist-get (plist-get taken :record) :queue))
                   '(out nil)))))

(ert-deftest techo-queue-test-twin-nothing-is-queued-after-a-purge ()
  "The twin of Queue.test_nothing_is_queued_after_a_purge.
While a Note's purge is out, every command is refused, an untrash among them."
  (let ((move (techo-queue-note-move
               (techo-queue-test-life-sent
                (techo-queue-test-upload :base (techo-queue-test-note :state "trashed")) 'purge))))
    (should (equal (mapcar (lambda (op) (techo-queue-precheck move op nil nil))
                           '(move untrash trash archive purge))
                   (make-list 5 'purge-queued)))))

(ert-deftest techo-queue-test-twin-a-step-on-a-trashed-base-is-held-and-untrash-releases-it ()
  "The twin of Queue.test_a_step_on_a_trashed_base_is_held_and_untrash_releases_it.
On a base in the server's trash a Note's edit is held, and its Task
command; an untrash behind them passes them and goes, and so does a
purge, for a Note holds no move-children of its own (operations.md C).
Nothing else passes them.  Once the untrash is answered the edit goes."
  (let ((trashed (techo-queue-test-upload
                  :base (techo-queue-test-note :kind "task" :state "trashed"
                                               :props '((status . "TODO"))))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view trashed t) nil) '(nil . held)))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view trashed t nil 'done) nil)
                   '(nil . held)))
    (dolist (op '(archive unarchive trash))
      (should (equal (list op (techo-queue-eligible (techo-queue-test-life-view trashed t op 'done)
                                                    nil))
                     (list op '(nil . held)))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view trashed t 'untrash 'done) nil)
                   (list (techo-queue-note-step 'untrash))))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view trashed t 'purge 'done) nil)
                   (list (techo-queue-note-step 'purge))))
    (let* ((sent (techo-queue-test-life-sent trashed 'untrash))
           (taken (techo-queue-test-life-answered
                   sent (techo-queue-test-answer
                         :rid "N9" :revision 3
                         :node (techo-queue-test-bodiless
                                 (techo-queue-test-node :kind "task" :revision 3
                                                        :status "TODO"))))))
      (should (eq (plist-get taken :next) 'idle))
      (should (equal (plist-get (plist-get (plist-get taken :record) :base) :state) "active"))
      (should (equal (techo-queue-eligible
                      (techo-queue-test-life-view
                       (techo-queue-test-upload :base (techo-queue-test-note :kind "task"
                                                                             :revision 3
                                                                             :props '((status . "TODO"))))
                       t)
                      nil)
                     (list (techo-queue-note-step 'replace)))))))

(ert-deftest techo-queue-test-twin-purged-elsewhere-with-our-purge-queued-is-purged ()
  "The twin of Rebase.test_purged_elsewhere_with_our_purge_queued_is_purged.
Our DELETE meets a 412, for a peer untrashed and trashed the node
again; a peer then purges it.  The head read after the 412 is gone,
and our purge's effect is reached: Purged, not Dead."
  (let* ((record (techo-queue-test-life-sent
                  (techo-queue-test-upload :base (techo-queue-test-note :state "trashed")) 'purge))
         (refused (techo-queue-test-life-answered
                   record (techo-queue-test-answer :rid "N9" :status 412
                                                   :code "precondition_failed" :revision nil)))
         (read (plist-get refused :record)))
    (should (eq (plist-get refused :next) 'read))
    (should (equal (mapcar (lambda (step) (plist-get step :op)) (plist-get read :queue)) '(purge)))
    (should (eq (plist-get (techo-queue-test-take read 'read :head nil :copy nil :found nil) :next)
                'purged))))

(ert-deftest techo-queue-test-twin-a-child-waits-while-our-trash-of-its-parent-is-queued-or-out ()
  "The twin of the model's spec of this name, in its class Dependencies.
A Note's create into P waits while P's own trash is queued or out (E,
finding 4): P's view holds its lifecycle step."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (folder (techo-queue-test-upload :id parent
                                          :base (techo-queue-test-note :kind "project"
                                                                       :revision 1)))
         (child (techo-queue-note-view
                 (list :id "C" :machine 'create :state 'queued
                       :save (list :id "C" :kind "note" :title "" :body "" :parent parent))
                 t)))
    (should (equal (techo-queue-eligible child (list :records (list (techo-queue-note-view
                                                                     folder nil))))
                   (list (techo-queue-note-step 'create parent))))
    (should (equal (techo-queue-eligible child (list :records (list (techo-queue-test-life-view
                                                                     folder nil 'trash))))
                   (cons nil parent)))
    (should (equal (techo-queue-eligible
                    child (list :records (list (techo-queue-note-view
                                                (techo-queue-test-life-sent folder 'trash) nil))))
                   (cons nil parent)))))

(ert-deftest techo-queue-test-twin-a-folder-trash-waits-for-our-create-into-it ()
  "The twin of Dependencies.test_a_folder_trash_waits_for_our_create_into_it.
P's trash waits while a create of ours into P is out, and names it:
sent before the answer, the server could trash P first and refuse the
child (E, finding 4)."
  (let* ((parent "019ae000-0000-7000-8000-0000000000f0")
         (folder (techo-queue-test-upload :id parent
                                          :base (techo-queue-test-note :kind "project"
                                                                       :revision 1)))
         (child (techo-queue-note-view
                 (list :id "C" :machine 'create :state 'creating :rid "c1"
                       :frozen (list :id "C" :kind "note" :title "" :body "" :parent parent)
                       :save (list :id "C" :kind "note" :title "" :body "" :parent parent))
                 nil)))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view folder nil 'trash)
                                         (list :records (list child)))
                   '(nil . "C")))
    (should (equal (techo-queue-eligible (techo-queue-test-life-view folder nil 'trash) nil)
                   (list (techo-queue-note-step 'trash))))))

(ert-deftest techo-queue-test-a-refused-lifecycle-step-is-the-one-the-wish-asks-for ()
  "A refused lifecycle step goes as the wish says now, when it says one.
As a refused move goes where the latest save says, and a refused
command as its keyword does (slice M3e3, A1)."
  (let* ((record (techo-queue-test-upload
                  :move (list :id "N" :state 'refused :reason 'wrong_state
                              :queue (list (techo-queue-note-step 'trash)) :sends 0))))
    (should (equal (plist-get (techo-queue-note-move record nil nil '(archive)) :queue)
                   (list (techo-queue-note-step 'archive))))
    (should (equal (plist-get (techo-queue-note-move record) :queue)
                   (list (techo-queue-note-step 'trash))))))

;;;; Edges (slice M3d3): the twins of the model's named link specs

;; Each twin is named for the model's spec in
;; `.plans/check-operations-specs.py' it follows, `test_' left out.  The
;; three the model builds on a body's `id:' links, which are superseded
;; (operations.md G), take their intents from a link property here.

(defun techo-queue-test-edge (&rest fields)
  "Return the edge A related B, with FIELDS, a plist, and the rest new."
  (let ((edge (techo-queue-edge "A" 'related "B")))
    (while fields
      (setq edge (plist-put edge (pop fields) (pop fields))))
    edge))

(defun techo-queue-test-ends (&rest records)
  "Return an edge's context: RECORDS, the nodes held here; the sync at rest on m0."
  (list :records records :sync '(:synced "m0" :left nil :suspect nil)))

(defun techo-queue-test-end (id &rest fields)
  "Return node ID's record held here, with FIELDS: known, active, at revision 3."
  (apply #'techo-queue-test-record :id id fields))

(defconst techo-queue-test-a-b
  (techo-queue-test-ends (techo-queue-test-end "A") (techo-queue-test-end "B"))
  "The context of A and B, both held here and known, active at revision 3.")

(defun techo-queue-test-edge-sent (edge rid &optional context)
  "Return EDGE with its request frozen as RID, CONTEXT as `techo-queue-test-a-b'."
  (techo-queue-edge-freeze edge (append (list :rid-new rid) (or context techo-queue-test-a-b))))

(defun techo-queue-test-edge-answer (rid status &rest fields)
  "Return a decoded answer to the edge request RID, STATUS, with FIELDS, a plist."
  (append (list :rid rid :status status) fields))

(defun techo-queue-test-edge-fields (edge)
  "Return EDGE's wish, ack, request out, phase and IDs, in that order."
  (mapcar (lambda (key) (plist-get edge key)) '(:want :ack :out :phase :rids)))

(ert-deftest techo-queue-test-twin-a-link-waits-for-both-ends ()
  "The twin of Dependencies.test_a_link_waits_for_both_ends.
A's save lists B in TECHO_MENTIONS (the model's body link, superseded),
B made here and its create not answered: the intent waits on B, and on
A while A's is not; once B's is answered, the link goes.  An end with
no record here is taken as made (A6): it waits on nothing."
  (let* ((edges (techo-queue-edge-born nil "A" nil '(:mentions ("B")) techo-queue-test-a-b))
         (edge (car edges))
         (a (techo-queue-test-end "A"))
         (b (techo-queue-test-end "B" :base nil :freezes 0
                                  :queue (list (techo-queue-test-step 'create)))))
    (should (equal (mapcar (lambda (e) (list (plist-get e :type) (plist-get e :target)
                                             (plist-get e :want)))
                           edges)
                   '((mentions "B" present))))
    (should (equal (techo-queue-edge-condition edge (techo-queue-test-ends a b)) "B"))
    (should-not (techo-queue-edge-next edge (techo-queue-test-ends a b)))
    (should (equal (techo-queue-edge-end edge (techo-queue-test-ends a b)) '(waiting "B")))
    (should (equal (techo-queue-edge-condition
                    edge (techo-queue-test-ends (techo-queue-test-end "A" :base nil) b))
                   "A"))
    (let ((b (techo-queue-test-end "B" :base (techo-queue-test-node :revision 1))))
      (should (eq (techo-queue-edge-next edge (techo-queue-test-ends a b)) 'link))
      (should (eq (techo-queue-edge-end edge (techo-queue-test-ends a b)) 'due)))
    (should (eq (techo-queue-edge-next edge (techo-queue-test-ends a)) 'link))))

(ert-deftest techo-queue-test-twin-a-link-to-a-trashed-end-is-held-or-present-whichever-is-judged-first ()
  "The twin of the model's spec of this name, in its class Silent.
The link is there and B is in the trash on the server, not here: the
link goes; this build keeps it, 200, present; a server that judges the
trash first refuses it, 409 `wrong_state', held.  Either is an end,
and nothing is sent again on its own."
  (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (should (equal (plist-get sent :out) '(:op link :rid "N1")))
    (let ((present (techo-queue-edge-answered sent (techo-queue-test-edge-answer "N1" 200)
                                              techo-queue-test-a-b))
          (held (techo-queue-edge-answered sent (techo-queue-test-edge-answer "N1" 409
                                                                              :code "wrong_state")
                                           techo-queue-test-a-b)))
      (should (equal (list (techo-queue-test-edge-fields present)
                           (techo-queue-test-edge-fields held))
                     '((present present nil idle ("N1")) (present nil nil held ("N1")))))
      (should (equal (list (techo-queue-edge-next present techo-queue-test-a-b)
                           (techo-queue-edge-next held techo-queue-test-a-b)
                           (techo-queue-edge-end present techo-queue-test-a-b)
                           (techo-queue-edge-end held techo-queue-test-a-b))
                     '(nil nil done held))))))

(ert-deftest techo-queue-test-twin-a-link-replay-revision-is-not-read ()
  "The twin of Silent.test_a_link_replay_revision_is_not_read.
A link's replay names some revision; only that it was replayed is read."
  (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (dolist (revision '(1 999))
      (should (equal (list revision
                           (plist-get (techo-queue-edge-answered
                                       sent (techo-queue-test-edge-answer "N1" 200 :replayed t
                                                                          :revision revision)
                                       techo-queue-test-a-b)
                                      :ack))
                     (list revision 'present))))))

(ert-deftest techo-queue-test-twin-mentions-are-born-from-our-create ()
  "The twin of Links.test_mentions_are_born_from_our_create.
The model's mentions are born from a create's body; here at enrolment,
from the link property, every member new: each is a link to make, and
its 201 makes it present."
  (let* ((edges (techo-queue-edge-born nil "A" nil '(:mentions ("B") :blocks ("C"))
                                       techo-queue-test-a-b))
         (edge (car edges)))
    (should (equal (mapcar (lambda (e) (list (plist-get e :type) (plist-get e :target)
                                             (plist-get e :want)))
                           edges)
                   '((mentions "B" present) (blocks "C" present))))
    (let ((sent (techo-queue-test-edge-sent edge "N1")))
      (should (equal (plist-get sent :out) '(:op link :rid "N1")))
      (should (equal (techo-queue-test-edge-fields
                      (techo-queue-edge-answered sent (techo-queue-test-edge-answer "N1" 201)
                                                 techo-queue-test-a-b))
                     '(present present nil idle ("N1")))))))

(ert-deftest techo-queue-test-twin-a-replace-that-drops-a-link-queues-the-unlink ()
  "The twin of Links.test_a_replace_that_drops_a_link_queues_the_unlink.
A save that takes a member out of a link property, here the whole line,
asks for the unlink, and its 204 makes the edge absent.  A link change
is no content: the replace is the shell's, which sends none for it."
  (let* ((made (techo-queue-test-edge :type 'mentions :want 'present :ack 'present :rids '("N1")))
         (edges (techo-queue-edge-born (list made) "A" '(:mentions ("B")) nil techo-queue-test-a-b))
         (edge (car edges)))
    (should (equal (list (length edges) (plist-get edge :want)) '(1 absent)))
    (should (eq (techo-queue-edge-next edge techo-queue-test-a-b) 'unlink))
    (should (equal (techo-queue-test-edge-fields
                    (techo-queue-edge-answered (techo-queue-test-edge-sent edge "N2")
                                               (techo-queue-test-edge-answer "N2" 204)
                                               techo-queue-test-a-b))
                   '(absent absent nil idle ("N1" "N2"))))))

(ert-deftest techo-queue-test-twin-a-head-adopted-from-another-client-gives-no-intents ()
  "The twin of Links.test_a_head_adopted_from_another_client_gives_no_intents.
Intents come from a save's difference from the last save whose steps
were taken (A5), never from what the server holds.  Here the two
differ: A made the link to B, and a peer took it out (the feed's
item); A's next save still lists B, unchanged, so it asks for nothing,
and nothing undoes the peer's removal (D4)."
  (let* ((made (techo-queue-test-edge :want 'present :ack 'present :rids '("N1")))
         (removed (techo-queue-edge-item made '(:op unlink :rid nil) 'absent))
         (saved (techo-queue-edge-born (list removed) "A" '(:related ("B")) '(:related ("B"))
                                       techo-queue-test-a-b)))
    (should (equal (techo-queue-test-edge-fields removed) '(nil absent nil idle ("N1"))))
    (should (equal saved (list removed)))
    (should-not (techo-queue-edge-next (car saved) techo-queue-test-a-b))
    (should (eq (techo-queue-edge-end (car saved) techo-queue-test-a-b) 'done))))

(ert-deftest techo-queue-test-twin-a-link-already-there-is-present-and-an-unlink-404-is-absent ()
  "The twin of the model's spec of this name, in its class Links.
A link's 200, the link there already, is present; a peer took it out,
so the unlink the person then asks for, under a new ID, answers 404:
absent."
  (let* ((present (techo-queue-edge-answered
                   (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")
                   (techo-queue-test-edge-answer "N1" 200) techo-queue-test-a-b))
         (wish (car (techo-queue-edge-born (list present) "A" '(:related ("B")) nil techo-queue-test-a-b)))
         (sent (techo-queue-test-edge-sent wish "N2")))
    (should (eq (plist-get present :ack) 'present))
    (should (equal (plist-get sent :out) '(:op unlink :rid "N2")))
    (should (equal (techo-queue-test-edge-fields
                    (techo-queue-edge-answered sent (techo-queue-test-edge-answer "N2" 404)
                                               techo-queue-test-a-b))
                   '(absent absent nil idle ("N1" "N2"))))))

(ert-deftest techo-queue-test-twin-a-link-refused-wrong-state-is-held-until-an-end-changes ()
  "The twin of Links.test_a_link_refused_wrong_state_is_held_until_an_end_changes.
A peer trashed B: the link's 409 `wrong_state' holds it, and it is not
sent while its ends are as they were here; once B's revision moves
here, it goes again."
  (let ((held (techo-queue-edge-answered
               (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")
               (techo-queue-test-edge-answer "N1" 409 :code "wrong_state") techo-queue-test-a-b)))
    (should (equal (list (plist-get held :phase) (plist-get held :seen))
                   '(held (("active" 3) ("active" 3)))))
    (should-not (techo-queue-edge-next held techo-queue-test-a-b))
    (should (eq (techo-queue-edge-next
                 held (techo-queue-test-ends (techo-queue-test-end "A")
                                             (techo-queue-test-end "B" :base (techo-queue-test-node
                                                                              :revision 4))))
                'link))))

(ert-deftest techo-queue-test-twin-a-new-link-to-a-trashed-base-is-held ()
  "The twin of Links.test_a_new_link_to_a_trashed_base_is_held.
B in the trash in its base here: a new link to it is held, not sent;
from A in the trash, too.  An unlink of an edge to it goes: a link
made before can be removed."
  (let ((trashed (techo-queue-test-end "B" :base (techo-queue-test-node :state "trashed"))))
    (dolist (context (list (techo-queue-test-ends (techo-queue-test-end "A") trashed)
                           (techo-queue-test-ends
                            (techo-queue-test-end "A" :base (techo-queue-test-node :state "trashed"))
                            (techo-queue-test-end "B"))))
      (should (equal (list (techo-queue-edge-condition (techo-queue-test-edge :want 'present) context)
                           (techo-queue-edge-next (techo-queue-test-edge :want 'present) context)
                           (techo-queue-edge-end (techo-queue-test-edge :want 'present) context)
                           (techo-queue-edge-next (techo-queue-test-edge :want 'absent :ack 'present)
                                                  context))
                     '(held nil held unlink))))))

(ert-deftest techo-queue-test-twin-an-edge-to-a-lost-end-is-moot ()
  "The twin of Links.test_an_edge_to_a_lost_end_is_moot.
B's create cancelled and watched, or B dead or purged here: an edge to
it is moot, never waiting for ever, and sends nothing.  An end with no
record here is never lost (A6), and a request out is answered first."
  (dolist (state '(watch dead purged))
    (let ((context (techo-queue-test-ends (techo-queue-test-end "A")
                                          (techo-queue-test-end "B" :state state
                                                                :base (and (not (eq state 'watch))
                                                                           (techo-queue-test-node))))))
      (let ((moot (techo-queue-edge-moot (techo-queue-test-edge :want 'present) context)))
        (should (equal (list state (plist-get moot :phase) (techo-queue-edge-next moot context)
                             (techo-queue-edge-end moot context))
                       (list state 'moot nil 'moot))))
      (should (equal (techo-queue-edge-moot (techo-queue-test-edge :want 'present
                                                                   :out '(:op link :rid "N1"))
                                            context)
                     (techo-queue-test-edge :want 'present :out '(:op link :rid "N1"))))))
  (should (eq (plist-get (techo-queue-edge-moot (techo-queue-test-edge :want 'present)
                                                (techo-queue-test-ends (techo-queue-test-end "A")))
                         :phase)
              'idle)))

(ert-deftest techo-queue-test-twin-a-link-404-makes-the-edge-moot ()
  "The twin of Links.test_a_link_404_makes_the_edge_moot.
A peer purged B: the link's 404 says an end is gone, and the edge is
moot, not present; nothing goes again."
  (let ((moot (techo-queue-edge-answered
               (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")
               (techo-queue-test-edge-answer "N1" 404 :code "not_found") techo-queue-test-a-b)))
    (should (equal (techo-queue-test-edge-fields moot) '(present nil nil moot ("N1"))))
    (should-not (techo-queue-edge-next moot techo-queue-test-a-b))))

(ert-deftest techo-queue-test-twin-the-opposite-request-waits-for-the-answer ()
  "The twin of Links.test_the_opposite_request_waits_for_the_answer.
The link is out when the person takes B out of the line: the unlink
is not frozen till the link's answer, then goes under a new ID."
  (let* ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1"))
         (wish (car (techo-queue-edge-born (list sent) "A" '(:related ("B")) nil techo-queue-test-a-b))))
    (should (equal (list (plist-get wish :want) (plist-get wish :out))
                   '(absent (:op link :rid "N1"))))
    (should-not (techo-queue-edge-next wish techo-queue-test-a-b))
    (should-error (techo-queue-test-edge-sent wish "N2") :type 'techo-queue-no-rule)
    (let ((answered (techo-queue-edge-answered wish (techo-queue-test-edge-answer "N1" 201)
                                               techo-queue-test-a-b)))
      (should (eq (techo-queue-edge-next answered techo-queue-test-a-b) 'unlink))
      (should (equal (techo-queue-test-edge-fields (techo-queue-test-edge-sent answered "N2"))
                     '(absent present (:op unlink :rid "N2") idle ("N1" "N2")))))))

(ert-deftest techo-queue-test-twin-a-late-copy-can-undo-a-later-request-and-its-id-is-recorded ()
  "The twin of the model's spec of this name, in its class Links.
A copy of the link N1 still on its way lands after the unlink N2 took
the edge out: the record keeps both IDs, so the feed's item for N1
is told for ours, a late copy, and the unlink the person wished for is
queued again (the guide, \"What you may rely on\", 4)."
  (let* ((present (techo-queue-edge-answered
                   (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")
                   (techo-queue-test-edge-answer "N1" 200) techo-queue-test-a-b))
         (wish (car (techo-queue-edge-born (list present) "A" '(:related ("B")) nil techo-queue-test-a-b)))
         (absent (techo-queue-edge-answered (techo-queue-test-edge-sent wish "N2")
                                            (techo-queue-test-edge-answer "N2" 204)
                                            techo-queue-test-a-b))
         (late (techo-queue-edge-item absent '(:op link :rid "N1") 'present)))
    (should (equal (techo-queue-test-edge-fields absent) '(absent absent nil idle ("N1" "N2"))))
    (should (equal (techo-queue-test-edge-fields late) '(absent present nil idle ("N1" "N2"))))
    (should (eq (techo-queue-edge-next late techo-queue-test-a-b) 'unlink))
    (should (equal (plist-get (techo-queue-test-edge-sent late "N3") :rids) '("N1" "N2" "N3")))
    ;; Its item read in a page that holds the unlink's too finds the edge as wished.
    (should-not (techo-queue-edge-next (techo-queue-edge-item absent '(:op link :rid "N1") 'absent)
                                       techo-queue-test-a-b))))

(ert-deftest techo-queue-test-twin-related-is-born-at-the-save-and-a-self-link-is-refused ()
  "The twin of Links.test_related_is_born_at_the_save_and_a_self_link_is_refused.
A related intent is born at the save; one naming the node itself asks
for nothing (the projection refuses it first, `links-invalid')."
  (should (equal (techo-queue-edge-born nil "A" nil '(:related ("A")) techo-queue-test-a-b) nil))
  (should (equal (techo-queue-edge-intents "A" '(:blocks ("A")) nil) nil))
  (should (equal (mapcar (lambda (e) (plist-get e :target))
                         (techo-queue-edge-born nil "A" nil '(:related ("A" "B")) techo-queue-test-a-b))
                 '("B"))))

(ert-deftest techo-queue-test-twin-a-write-carries-its-base-mark-and-a-link-the-mark-of-the-last-sync ()
  "The twin of the model's spec of this name, in its class RestoreMark.
A link names no revision: each copy carries the mark of the last sync,
as it is when the copy goes (rule 2)."
  (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (should (equal (techo-queue-edge-request sent techo-queue-test-a-b)
                   '(:op link :source "A" :type related :target "B" :rid "N1" :mark "m0")))
    (should (equal (plist-get (techo-queue-edge-request
                               sent (list :sync '(:synced "m1" :left ("m0") :suspect nil)))
                              :mark)
                   "m1"))))

(ert-deftest techo-queue-test-twin-a-held-edge-is-looked-up-then-sent-again ()
  "The twin of RestoreMark.test_a_held_edge_is_looked_up_then_sent_again.
A restore while the link N1 is out: rule 5 holds it back, unsent,
till its lookup settles it.  `unknown_request': it goes again as it
is, its own ID and the new mark.  Found: it landed, present."
  (let* ((synced (list :sync '(:synced "m1" :left ("m0") :suspect nil) :rid-new "N9"))
         (kept (techo-queue-edge-restore-learned
                (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1"))))
    (should (equal (list (plist-get kept :kept) (plist-get kept :out)) '(t (:op link :rid "N1"))))
    (should-not (techo-queue-edge-request kept synced))
    (should-not (techo-queue-edge-next kept synced))
    (let ((again (techo-queue-edge-looked kept (append '(:found (("N1"))) synced))))
      (should (equal (techo-queue-edge-request again synced)
                     '(:op link :source "A" :type related :target "B" :rid "N1" :mark "m1")))
      (should (equal (plist-get again :rids) '("N1"))))
    (should (equal (techo-queue-test-edge-fields
                    (techo-queue-edge-looked kept (append '(:found (("N1" 3))) synced)))
                   '(present present nil idle ("N1"))))
    (should-error (techo-queue-edge-looked kept synced) :type 'techo-queue-not-given)))

;;;; Edges (slice M3d3): the rules no named spec reaches

(ert-deftest techo-queue-test-edge-a-resend-carries-the-same-id ()
  "Every copy of an edge's request carries the ID it was frozen with.
After a timeout, a crash or anything else, the request sent again is
the frozen one, whatever new ID the context holds; an ID sent for the
edge is never frozen again."
  (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (dolist (rid '("N2" nil))
      (should (equal (list rid (plist-get (techo-queue-edge-request
                                           sent (append (list :rid-new rid) techo-queue-test-a-b))
                                          :rid)
                           (plist-get sent :rids))
                     (list rid "N1" '("N1")))))
    (should-error (techo-queue-test-edge-sent
                   (techo-queue-test-edge :want 'absent :ack 'present :rids '("N1")) "N1")
                  :type 'techo-queue-no-rule)))

(ert-deftest techo-queue-test-edge-intents-are-the-saves-difference ()
  "A save asks for an edge only for each member added or taken out.
By type, then target; a member that did not change asks for nothing,
and its record, whatever it holds, is left as it is, here one whose
wish a peer's item dropped.  A property line taken out takes out every
member it listed."
  (should (equal (techo-queue-edge-intents
                  "A" '(:related ("B" "C") :blocks ("E")) '(:mentions ("D") :related ("C" "D")))
                 '((mentions "D" present) (related "D" present) (related "B" absent)
                   (blocks "E" absent))))
  (let* ((dropped (techo-queue-test-edge :target "C" :want nil :ack 'absent :rids '("N1")))
         (edges (techo-queue-edge-born (list dropped) "A" '(:related ("C")) '(:related ("C" "D"))
                                       techo-queue-test-a-b)))
    (should (equal (car edges) dropped))
    (should (equal (mapcar (lambda (e) (list (plist-get e :target) (plist-get e :want))) edges)
                   '(("C" nil) ("D" present))))))

(ert-deftest techo-queue-test-edge-a-peers-item-is-the-servers-word ()
  "A peer's item tells what the server holds, and the wish is the person's.
A wish the server held, nothing out, that a peer undid is dropped, and
nothing undoes the peer's change (D4).  A wish not met yet stands: a
peer's link to an edge waiting makes it present, and sends nothing; a
peer's unlink of it leaves the link to make."
  (let ((undone (techo-queue-edge-item (techo-queue-test-edge :want 'absent :ack 'absent)
                                       '(:op link :rid "P7") 'present)))
    (should (equal (techo-queue-test-edge-fields undone) '(nil present nil idle nil)))
    (should-not (techo-queue-edge-next undone techo-queue-test-a-b)))
  (let ((made (techo-queue-edge-item (techo-queue-test-edge :want 'present)
                                     '(:op link :rid nil) 'present))
        (taken (techo-queue-edge-item (techo-queue-test-edge :want 'present)
                                      '(:op unlink :rid nil) 'absent)))
    (should (equal (list (techo-queue-test-edge-fields made)
                         (techo-queue-edge-next made techo-queue-test-a-b))
                   '((present present nil idle nil) nil)))
    (should (equal (list (techo-queue-test-edge-fields taken)
                         (techo-queue-edge-next taken techo-queue-test-a-b))
                   '((present absent nil idle nil) link))))
  (let ((out (techo-queue-test-edge-sent (techo-queue-test-edge :want 'absent :ack 'present) "N1")))
    (should (equal (techo-queue-test-edge-fields (techo-queue-edge-item out '(:op link :rid nil)
                                                                        'present))
                   '(absent present (:op unlink :rid "N1") idle ("N1"))))))

(ert-deftest techo-queue-test-edge-its-landing-in-the-feed-settles-it ()
  "An item carrying the frozen request's ID is its landing, and settles it.
The edge is as the request made it.
Rule 5's hold ends with it.  An item of that ID for the other op is no
rule's."
  (let ((sent (techo-queue-edge-restore-learned
               (techo-queue-test-edge-sent (techo-queue-test-edge :want 'absent :ack 'present) "N1"))))
    (should (equal (techo-queue-edge-item sent '(:op unlink :rid "N1") 'absent)
                   (techo-queue-test-edge :want 'absent :ack 'absent :rids '("N1"))))
    (should-error (techo-queue-edge-item sent '(:op link :rid "N1") 'present)
                  :type 'techo-queue-no-rule)))

(ert-deftest techo-queue-test-edge-an-answer-set-aside-changes-nothing ()
  "An answer set aside, to another request, or a 412 `restored', changes nothing.
An answer no rule names stops: 409 `request_id_reused', a 400."
  (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (dolist (case (list (list (techo-queue-test-edge-answer "N0" 201) techo-queue-test-a-b)
                        (list (techo-queue-test-edge-answer "N1" 201)
                              (append '(:mark-facts (mark-old)) techo-queue-test-a-b))
                        (list (techo-queue-test-edge-answer "N1" 412 :code "restored")
                              techo-queue-test-a-b)))
      (should (equal (list case (apply #'techo-queue-edge-answered sent case))
                     (list case sent))))
    (should-not (equal (techo-queue-edge-answered sent (techo-queue-test-edge-answer "N1" 201)
                                                  techo-queue-test-a-b)
                       sent))
    (dolist (answer (list (techo-queue-test-edge-answer "N1" 409 :code "request_id_reused")
                          (techo-queue-test-edge-answer "N1" 400 :code "invalid_request")))
      (should-error (techo-queue-edge-answered sent answer techo-queue-test-a-b)
                    :type 'techo-queue-no-rule))))

(ert-deftest techo-queue-test-edge-nothing-is-frozen-while-a-sync-is-due ()
  "While a sync is due an edge freezes nothing and sends nothing (round 4)."
  (let ((syncing (list :records (plist-get techo-queue-test-a-b :records)
                       :sync '(:synced "m0" :left nil :suspect "m1")))
        (sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
    (should (eq (techo-queue-edge-next (techo-queue-test-edge :want 'present) techo-queue-test-a-b)
                'link))
    (should-not (techo-queue-edge-next (techo-queue-test-edge :want 'present) syncing))
    (should-not (techo-queue-edge-request sent syncing))))

;;;; Edges (slice M3d3's review, round 1)

(defun techo-queue-test-edge-page (edge items state)
  "Return EDGE once each of ITEMS, (OP RID), of one page is taken, in order.
STATE is the edge as the page leaves it."
  (seq-reduce (lambda (edge item)
                (techo-queue-edge-item edge (list :op (car item) :rid (cadr item)) state))
              items edge))

(defun techo-queue-test-edge-answered (edge rid status &rest fields)
  "Return EDGE frozen as RID and answered STATUS, FIELDS more of the answer."
  (techo-queue-edge-answered (techo-queue-test-edge-sent edge rid)
                             (apply #'techo-queue-test-edge-answer rid status fields)
                             techo-queue-test-a-b))

(ert-deftest techo-queue-test-edge-our-own-change-in-the-feed-is-no-news ()
  "Our request's own item, its answer taken first as usual, changes nothing.
Its change is the one the answer told.  So a peer's undo after it in
the same page is seen, and the wish it undid is dropped, not sent
again (D4): a link N1 answered 201, then a page [N1, a peer's unlink];
an unlink N2 answered 204, then [N2, a peer's link].  Judged by the
IDs answered with no change, not by what the ack holds: a link N1
then an unlink N2, both made, then [N1, N2, a peer's link], the ack
of the earlier item no longer its op's."
  (let* ((made (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 201))
         (page (techo-queue-test-edge-page made '((link "N1") (unlink nil)) 'absent)))
    (should (equal (techo-queue-edge-item made '(:op link :rid "N1") 'absent) made))
    (should (equal (list (techo-queue-test-edge-fields page)
                         (techo-queue-edge-next page techo-queue-test-a-b))
                   '((nil absent nil idle ("N1")) nil))))
  (let* ((taken (techo-queue-test-edge-answered
                 (techo-queue-test-edge :want 'absent :ack 'present :rids '("N1")) "N2" 204))
         (page (techo-queue-test-edge-page taken '((unlink "N2") (link nil)) 'present)))
    (should (equal (list (techo-queue-test-edge-fields page)
                         (techo-queue-edge-next page techo-queue-test-a-b))
                   '((nil present nil idle ("N1" "N2")) nil))))
  (let* ((made (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 201))
         (wish (car (techo-queue-edge-born (list made) "A" '(:related ("B")) nil
                                           techo-queue-test-a-b)))
         (taken (techo-queue-test-edge-answered wish "N2" 204))
         (page (techo-queue-test-edge-page taken '((link "N1") (unlink "N2") (link nil)) 'present)))
    (should (equal (list (techo-queue-test-edge-fields page)
                         (techo-queue-edge-next page techo-queue-test-a-b))
                   '((nil present nil idle ("N1" "N2")) nil)))))

(ert-deftest techo-queue-test-edge-an-answer-ends-rule-5-s-hold ()
  "An answer to a request rule 5 holds back ends the hold.
It shows the mark synced to.  Each way it settles: present, moot,
held.  So the edge's next request goes, under a new ID: an unlink
asked for after the link, the link asked for again after its moot,
the link once an end moved after its hold."
  (let* ((kept (techo-queue-edge-restore-learned
                (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
         (answer (lambda (status &rest fields)
                   (techo-queue-edge-answered kept (apply #'techo-queue-test-edge-answer "N1" status
                                                          fields)
                                              techo-queue-test-a-b)))
         (moved (techo-queue-test-ends (techo-queue-test-end "A")
                                       (techo-queue-test-end "B" :base (techo-queue-test-node
                                                                        :revision 4)))))
    (dolist (case (list (list (funcall answer 201) '(:related ("B")) nil techo-queue-test-a-b)
                        (list (funcall answer 404 :code "not_found") nil '(:related ("B"))
                              techo-queue-test-a-b)
                        (list (funcall answer 409 :code "wrong_state") nil nil moved)))
      (pcase-let* ((`(,answered ,before ,after ,context) case)
                   (wished (car (techo-queue-edge-born (list answered) "A" before after context))))
        (should (equal (list (plist-get answered :phase) (plist-get answered :kept)
                             (and (techo-queue-edge-next wished context) t))
                       (list (plist-get answered :phase) nil t)))
        (should (equal (plist-get (techo-queue-edge-request
                                   (techo-queue-edge-freeze wished (append '(:rid-new "N2") context))
                                   context)
                                  :rid)
                       "N2"))))))

(ert-deftest techo-queue-test-edge-a-lookup-found-of-an-unlink-is-absent ()
  "Rule 5's lookup found an unlink landed: the edge is absent, and nothing goes again."
  (let ((found (techo-queue-edge-looked
                (techo-queue-edge-restore-learned
                 (techo-queue-test-edge-sent (techo-queue-test-edge :want 'absent :ack 'present)
                                             "N1"))
                '(:found (("N1" 3)) :sync (:synced "m1" :left ("m0") :suspect nil)))))
    (should (equal (techo-queue-test-edge-fields found) '(absent absent nil idle ("N1"))))
    (should-not (techo-queue-edge-next found techo-queue-test-a-b))))

(ert-deftest techo-queue-test-edge-one-target-of-two-types-is-two-edges ()
  "A target listed by two link properties is two edges, each made and kept apart.
The guide: the same pair with another type is another link."
  (let ((edges (techo-queue-edge-born nil "A" nil '(:related ("B") :blocks ("B"))
                                      techo-queue-test-a-b)))
    (should (equal (mapcar (lambda (e) (list (plist-get e :type) (plist-get e :want))) edges)
                   '((related present) (blocks present))))
    (should (equal (mapcar (lambda (e) (techo-queue-edge-next e techo-queue-test-a-b)) edges)
                   '(link link)))
    (let ((taken (techo-queue-edge-born edges "A" '(:related ("B") :blocks ("B"))
                                        '(:related ("B")) techo-queue-test-a-b)))
      (should (equal (mapcar (lambda (e) (list (plist-get e :type) (plist-get e :want))) taken)
                     '((related present) (blocks absent)))))))

(ert-deftest techo-queue-test-edge-a-moot-link-asked-for-again-goes ()
  "A link moot by its 404, its ends not lost here, goes again when asked for again.
An end with no record here answered 404, no node yet (A6, D5); the
person takes the member out and puts it back: the link is sent again,
under a new ID.  Taken out alone, it sends nothing."
  (let* ((moot (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 404
                                               :code "not_found"))
         (context (techo-queue-test-ends (techo-queue-test-end "A")))
         (off (techo-queue-edge-born (list moot) "A" '(:related ("B")) nil context))
         (on (car (techo-queue-edge-born off "A" nil '(:related ("B")) context))))
    (should (equal (list (plist-get (car off) :phase) (techo-queue-edge-next (car off) context))
                   '(moot nil)))
    (should (equal (list (plist-get on :phase) (techo-queue-edge-next on context))
                   '(idle link)))
    (should (equal (plist-get (techo-queue-edge-freeze on (append '(:rid-new "N2") context)) :rids)
                   '("N1" "N2")))))

(ert-deftest techo-queue-test-edge-an-edge-to-a-lost-end-stays-moot ()
  "An edge moot because an end is lost here stays moot when asked for again.
B dead, purged or watched here: no link is sent to it, and the edge
says moot, not waiting."
  (dolist (state '(dead purged watch))
    (let* ((context (techo-queue-test-ends
                     (techo-queue-test-end "A")
                     (techo-queue-test-end "B" :state state
                                           :base (and (not (eq state 'watch)) (techo-queue-test-node)))))
           (moot (techo-queue-edge-moot (techo-queue-test-edge :want 'present) context))
           (off (techo-queue-edge-born (list moot) "A" '(:related ("B")) nil context))
           (on (car (techo-queue-edge-born off "A" nil '(:related ("B")) context))))
      (should (equal (list state (plist-get on :phase) (techo-queue-edge-next on context)
                           (techo-queue-edge-end on context))
                     (list state 'moot nil 'moot))))))

(ert-deftest techo-queue-test-edge-an-item-while-a-request-is-out-asks-for-a-read ()
  "A feed item that comes while a request is out leaves the server's links to read.
Rule 4: compare the node's links.  A link N1 answered 200 made no
change, so a late copy of it can land; it lands, its item read while
the unlink N2 is out, and N2's 404 cannot say whether it came before
or after.  Nothing goes till the source's links are read; they hold
the link, and the unlink goes again under a new ID.  A peer's item
while a request is out asks for the read too; a read not due, or with
a request out, stops."
  (let* ((there (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 200))
         (wish (car (techo-queue-edge-born (list there) "A" '(:related ("B")) nil
                                           techo-queue-test-a-b)))
         (sent (techo-queue-test-edge-sent wish "N2"))
         (late (techo-queue-edge-item sent '(:op link :rid "N1") 'present))
         (answered (techo-queue-edge-answered late (techo-queue-test-edge-answer "N2" 404)
                                              techo-queue-test-a-b)))
    (should (equal (plist-get there :unchanged) '("N1")))
    (should (equal (list (plist-get late :read-due)
                         (techo-queue-edge-read-due-p late techo-queue-test-a-b))
                   '(t nil)))
    (should-error (techo-queue-edge-links-read late t techo-queue-test-a-b)
                  :type 'techo-queue-no-rule)
    (should (equal (list (plist-get answered :ack) (techo-queue-edge-next answered techo-queue-test-a-b)
                         (techo-queue-edge-read-due-p answered techo-queue-test-a-b)
                         (techo-queue-edge-end answered techo-queue-test-a-b))
                   '(absent nil t read)))
    (let ((read (techo-queue-edge-links-read answered t techo-queue-test-a-b)))
      (should (equal (list (plist-get read :ack) (plist-get read :read-due)
                           (techo-queue-edge-next read techo-queue-test-a-b))
                     '(present nil unlink)))
      (should (equal (plist-get (techo-queue-test-edge-sent read "N3") :out) '(:op unlink :rid "N3")))
      (should-error (techo-queue-edge-links-read read nil techo-queue-test-a-b)
                    :type 'techo-queue-no-rule))
    (should (eq (techo-queue-edge-end (techo-queue-edge-links-read answered nil techo-queue-test-a-b)
                                      techo-queue-test-a-b)
                'done)))
  ;; A peer's item while the link N1 is out, the wish then taken back:
  ;; N1's 201 leaves the wish unmet, and still nothing goes before the read.
  (let* ((peer (techo-queue-edge-item
                (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")
                '(:op unlink :rid nil) 'absent))
         (wish (car (techo-queue-edge-born (list peer) "A" '(:related ("B")) nil
                                           techo-queue-test-a-b)))
         (answered (techo-queue-edge-answered wish (techo-queue-test-edge-answer "N1" 201)
                                              techo-queue-test-a-b)))
    (should (plist-get peer :read-due))
    (should (equal (list (plist-get answered :want) (plist-get answered :ack)
                         (techo-queue-edge-next answered techo-queue-test-a-b))
                   '(absent present nil)))
    (should (eq (techo-queue-edge-next (techo-queue-edge-links-read answered t techo-queue-test-a-b)
                                       techo-queue-test-a-b)
                'unlink))))

(ert-deftest techo-queue-test-edge-its-source-must-be-given ()
  "An edge's source is always held here: a context without its record stops.
An end with no record is taken as made (A6), so a source left out
would send a link before its create is answered.  The target may
have none."
  (let ((target-only (techo-queue-test-ends (techo-queue-test-end "B"))))
    (dolist (call (list (lambda () (techo-queue-edge-condition (techo-queue-test-edge :want 'present)
                                                               target-only))
                        (lambda () (techo-queue-edge-next (techo-queue-test-edge :want 'present)
                                                          target-only))
                        (lambda () (techo-queue-edge-ends (techo-queue-test-edge) target-only))
                        (lambda () (techo-queue-edge-born
                                    (list (techo-queue-test-edge :want 'absent :phase 'moot))
                                    "A" nil '(:related ("B")) target-only))))
      (should-error (funcall call) :type 'techo-queue-not-given))
    (should (eq (techo-queue-edge-next (techo-queue-test-edge :want 'present)
                                       (techo-queue-test-ends (techo-queue-test-end "A")))
                'link))))

(ert-deftest techo-queue-test-edge-a-retry-ends-a-hold-or-a-moot ()
  "A retry makes a held or moot edge go again, under a new ID (slice M3d4, A11).
Held by a 409 `wrong_state', its ends unchanged here: nothing goes
till the retry, then the link does.  Moot by a 404, its ends not lost
here: likewise.  An end in the trash here holds the link again; an end
lost here keeps it moot; an edge neither held nor moot is as it was."
  (let* ((held (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 409
                                               :code "wrong_state"))
         (moot (techo-queue-test-edge-answered (techo-queue-test-edge :want 'present) "N1" 404
                                               :code "not_found")))
    (dolist (edge (list held moot))
      (should-not (techo-queue-edge-next edge techo-queue-test-a-b))
      (let ((again (techo-queue-edge-retry edge techo-queue-test-a-b)))
        (should (equal (list (plist-get again :phase) (plist-get again :seen)
                             (techo-queue-edge-next again techo-queue-test-a-b))
                       '(idle nil link)))
        (should (equal (plist-get (techo-queue-test-edge-sent again "N2") :rids) '("N1" "N2")))))
    (let ((trashed (techo-queue-test-ends (techo-queue-test-end "A")
                                          (techo-queue-test-end
                                           "B" :base (techo-queue-test-node :state "trashed")))))
      (should (eq (techo-queue-edge-end (techo-queue-edge-retry held trashed) trashed) 'held)))
    (let ((lost (techo-queue-test-ends (techo-queue-test-end "A")
                                       (techo-queue-test-end "B" :state 'purged))))
      (should (eq (plist-get (techo-queue-edge-retry moot lost) :phase) 'moot)))
    (let ((idle (techo-queue-test-edge :want 'present)))
      (should (equal (techo-queue-edge-retry idle techo-queue-test-a-b) idle)))))

(ert-deftest techo-queue-test-edge-a-cancel-drops-an-unmet-wish-with-nothing-out ()
  "A cancel drops an edge's wish not yet met with nothing out (slice M3d4, A11).
Then it asks for nothing.  A request out is sent work, and the cancel
leaves it to its answer; a wish met is no work."
  (let* ((waiting (techo-queue-test-edge :want 'present))
         (held (techo-queue-test-edge-answered waiting "N1" 409 :code "wrong_state"))
         (sent (techo-queue-test-edge-sent waiting "N1"))
         (met (techo-queue-test-edge :want 'present :ack 'present)))
    (dolist (edge (list waiting held))
      (let ((cancelled (techo-queue-edge-cancel edge)))
        (should (equal (list (plist-get cancelled :want) (plist-get cancelled :phase)
                             (techo-queue-edge-next cancelled techo-queue-test-a-b)
                             (techo-queue-edge-end cancelled techo-queue-test-a-b))
                       '(nil idle nil done)))))
    (should (equal (techo-queue-edge-cancel sent) sent))
    (should (equal (techo-queue-edge-cancel met) met))))

(ert-deftest techo-queue-test-edge-an-answer-no-rule-takes-rests-it-moot ()
  "An answer no rule takes rests the edge moot, nothing out (slice M3d4's review).
A link's 400 and its 409 `request_id_reused' are no rule's in
`techo-queue-edge-answered'; `techo-queue-edge-refused' takes them:
nothing out or held back, moot, its ID kept as one that made no
change, the answer kept for the words.  Nothing goes; a retry sends
it again under a new ID, a cancel drops its wish, and the member taken
out asks for nothing.  An answer to another request changes nothing."
  (dolist (answer (list (techo-queue-test-edge-answer "N1" 400 :code "invalid_request")
                        (techo-queue-test-edge-answer "N1" 409 :code "request_id_reused")))
    (let ((sent (techo-queue-test-edge-sent (techo-queue-test-edge :want 'present) "N1")))
      (should-error (techo-queue-edge-answered sent answer techo-queue-test-a-b)
                    :type 'techo-queue-no-rule)
      (let ((refused (techo-queue-edge-refused sent answer)))
        (should (equal (list (plist-get refused :out) (plist-get refused :kept)
                             (plist-get refused :phase) (plist-get refused :unchanged)
                             (plist-get refused :refusal)
                             (techo-queue-edge-next refused techo-queue-test-a-b))
                       (list nil nil 'moot '("N1")
                             (list :rid "N1" :op 'link :status (plist-get answer :status)
                                   :code (plist-get answer :code))
                             nil)))
        (should (equal (plist-get (techo-queue-test-edge-sent
                                   (techo-queue-edge-retry refused techo-queue-test-a-b) "N2")
                                  :rids)
                       '("N1" "N2")))
        (should-not (plist-get (techo-queue-edge-cancel refused) :want))
        (should-not (techo-queue-edge-next (car (techo-queue-edge-born (list refused) "A"
                                                                       '(:related ("B")) nil
                                                                       techo-queue-test-a-b))
                                           techo-queue-test-a-b))
        (should (equal (techo-queue-edge-refused refused (techo-queue-test-edge-answer "N9" 400))
                       refused))))))

;;;; Effects

(ert-deftest techo-queue-test-drop-record-leaves-none ()
  "The effect `drop-record' leaves no record."
  (should (equal (techo-queue-apply-effects (techo-queue-test-record) '(drop-record)
                                            '(:event cancel :seq 7))
                 '(nil nil (:queue-seq 7)))))

(provide 'techo-queue-test)

;;; techo-queue-test.el ends here
