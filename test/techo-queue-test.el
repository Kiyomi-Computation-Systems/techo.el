;;; techo-queue-test.el --- Unit specs of the queue core's pure rules -*- lexical-binding: t; -*-

;;; Commentary:

;; The rules of `techo-queue.el' a person can state in a line, each held
;; by a spec of its own: a step's effect on a node
;; (`techo-queue-effect'), the rebase of a node's steps onto the head a
;; read found (`techo-queue-rebase', operations.md D), the event a
;; record takes when a session opens a store an earlier one left
;; (`techo-queue-restart-event') and the event an answer is
;; (`techo-queue-answer-event').
;;
;; `techo-queue-trace-test.el' holds the whole core to the model's named
;; traces.  The rules no named step reaches have specs here too: what
;; may go (`techo-queue-eligible', operations.md E), the content slot
;; (`techo-queue-with-slot', C), and a step of an answer, a restore, a
;; read or a lookup built by hand.  Each such step is a combination of
;; facts some model met (`test/traces/queue-explored.json'), or the spec
;; says that the core stops on it, as on any combination no model met.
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
                   (list :record record :sends nil :next 'read :client '(:queue-seq 7))))))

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

(ert-deftest techo-queue-test-a-lookup-unknown-with-more-to-ask-has-no-row ()
  "A lookup unknown with another given-up ID at the base still to ask: no model met it, so the step stops."
  (let ((record (techo-queue-test-record
                 :state 'look :head (techo-queue-test-node :revision 5)
                 :given-up (list (techo-queue-test-request 'replace :rid "N1")
                                 (techo-queue-test-request 'replace :rid "N2")))))
    (should (equal (techo-queue-facts record 'look (list :found '(("N1")) :sync '(:synced "m0")))
                   '(others-unsettled)))
    (should (string-match-p "no model has met `look' with `others-unsettled'"
                            (or (plist-get (techo-queue-test-take record 'look :found '(("N1")))
                                           :stop)
                                "")))))

;;;; Round 2: a re-check is never sent (item 1)

(ert-deftest techo-queue-test-a-recheck-is-read-not-sent ()
  "A re-check first in the queue is never frozen nor sent: until M3a3 the dispatch stops."
  (let ((taken (techo-queue-test-take
                (techo-queue-test-record :queue (list (techo-queue-test-step 'recheck)))
                'dispatch)))
    (should (stringp (plist-get taken :stop)))
    (should-not (plist-get taken :sends))))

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
                               (remq 'set-head (nth 4 row)))))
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

;;;; Effects

(ert-deftest techo-queue-test-drop-record-leaves-none ()
  "The effect `drop-record' leaves no record."
  (should (equal (techo-queue-apply-effects (techo-queue-test-record) '(drop-record)
                                            '(:event cancel :seq 7))
                 '(nil nil (:queue-seq 7)))))

(provide 'techo-queue-test)

;;; techo-queue-test.el ends here
