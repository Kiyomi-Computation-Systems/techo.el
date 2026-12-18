;;; techo-queue-bench.el --- Time the queue core's steps against many records -*- lexical-binding: t; -*-

;;; Commentary:

;; A benchmark, not a spec: it prints how long one step of the queue
;; core takes when the other nodes are many, some of them waiting on
;; another node.  Run it from the repository root, in the container:
;;
;;   scripts/guix-env emacs -Q --batch -l test/techo-queue-bench.el
;;
;; It byte-compiles `techo-machine.el' and `techo-queue.el' into a
;; scratch directory, which it deletes, and times each step with
;; `benchmark-run'.  The other nodes are Notes at rest; of them, the
;; number the shape names wait on another node, half with a move queued
;; into one of twenty Projects, half promoted, their content queued
;; behind a Task's create (`:dependency').  The steps: a dispatch of a
;; move and of a trash, an applied answer, a save and a command at rest.
;; No make target runs it.

;;; Code:

(require 'bytecomp)
(require 'cl-lib)

(defvar techo-queue-bench-root default-directory
  "The repository root the benchmark is run from.")

(defvar techo-queue-bench-dir (make-temp-file "techo-queue-bench" t)
  "The scratch directory the core is compiled into.")

(unwind-protect
    (progn
      (add-to-list 'load-path techo-queue-bench-dir)
      (dolist (file '("techo-machine.el" "techo-queue.el"))
        (copy-file (expand-file-name file techo-queue-bench-root)
                   (expand-file-name file techo-queue-bench-dir))
        (let ((byte-compile-log-warning-function #'ignore))
          (byte-compile-file (expand-file-name file techo-queue-bench-dir))))
      (require 'techo-machine)
      (require 'techo-queue))
  (delete-directory techo-queue-bench-dir t))

(defun techo-queue-bench-node (&rest fields)
  "Return an active Note at revision 3 with FIELDS."
  (let ((node (list :kind "note" :revision 3 :state "active" :parent nil :text "n0"
                    :mentions nil :tags nil :status nil)))
    (while fields (setq node (plist-put node (pop fields) (pop fields))))
    node))

(defun techo-queue-bench-record (id &rest fields)
  "Return node ID's record at rest, with FIELDS."
  (let ((record (list :id id :machine 'queue :kind "note" :base (techo-queue-bench-node)
                      :save (list :text "n0" :mentions nil :tags nil) :queue nil :state 'idle
                      :attempt nil :sends 0 :given-up nil :reason nil :true-base nil :head nil
                      :copy nil :freezes 1 :dependency nil :task-status nil :cancelled nil
                      :settled nil :loops 0 :base-mark "m0" :held nil :landing-taken nil)))
    (while fields (setq record (plist-put record (pop fields) (pop fields))))
    record))

(defun techo-queue-bench-step (op &optional arg seq)
  "Return a step of OP with ARG at SEQ."
  (list :op op :arg arg :seq (or seq 0) :grp nil))

(defun techo-queue-bench-others (n waiting)
  "Return N Notes, WAITING of them waiting on another node, and the nodes waited on.
Half the waiting have a move queued into one of twenty Projects; the
other half are promoted Notes, their content queued behind one of
twenty Tasks' creates."
  (append
   (cl-loop for i below n
            collect (let ((id (format "R%05d" i)))
                      (cond ((and (< i waiting) (cl-evenp i))
                             (techo-queue-bench-record
                              id :queue (list (techo-queue-bench-step
                                               'move (format "Z%02d" (% i 20)) i))))
                            ((< i waiting)
                             (techo-queue-bench-record
                              id :dependency (format "T%02d" (% i 20))
                              :save (list :text "s1" :mentions nil :tags nil)
                              :queue (list (techo-queue-bench-step 'replace nil i))))
                            (t (techo-queue-bench-record id)))))
   (cl-loop for f below 20
            collect (techo-queue-bench-record
                     (format "Z%02d" f) :kind "project"
                     :base (techo-queue-bench-node :kind "project" :text "")
                     :save (list :text "" :mentions nil :tags nil)))
   (cl-loop for f below 20
            collect (techo-queue-bench-record
                     (format "T%02d" f) :kind "task" :base nil :freezes 0 :task-status "TODO"
                     :save (list :text "t0" :mentions nil :tags nil)
                     :queue (list (techo-queue-bench-step 'create nil 0))))))

(defun techo-queue-bench-time (label record event context)
  "Print the time `techo-queue-take' takes for EVENT on RECORD with CONTEXT, LABEL."
  (let ((taken (techo-queue-take record event context)))
    (when (plist-get taken :stop) (error "%s stopped: %s" label (plist-get taken :stop)))
    (garbage-collect)
    (let* ((runs 5)
           (result (benchmark-run runs (techo-queue-take record event context))))
      (princ (format "  %-30s %9.2f ms a step\n" label (* 1000 (/ (nth 0 result) runs)))))))

(princ (format "techo-queue %s, Emacs %s\n"
               (if (byte-code-function-p (symbol-function 'techo-queue-take))
                   "byte-compiled" "interpreted")
               emacs-version))
(dolist (shape '((1000 0) (1000 100) (1000 1000) (10000 0) (10000 1000) (10000 5000)))
  (let* ((others (techo-queue-bench-others (car shape) (cadr shape)))
         (context (list :records others :sync '(:synced "m0" :left nil :suspect nil) :seq 7
                        :rid-new "N9")))
    (princ (format "%d other records, %d waiting on another node:\n" (car shape) (cadr shape)))
    (techo-queue-bench-time "dispatch of a move"
                            (techo-queue-bench-record "N" :queue (list (techo-queue-bench-step
                                                                        'move "Z00" 1)))
                            'dispatch context)
    (techo-queue-bench-time "dispatch of a trash"
                            (techo-queue-bench-record "N" :queue (list (techo-queue-bench-step
                                                                        'trash nil 1)))
                            'dispatch context)
    (techo-queue-bench-time
     "applied answer to a replace"
     (techo-queue-bench-record
      "N" :state 'out :sends 1 :save (list :text "n1" :mentions nil :tags nil)
      :attempt (list :rid "N2" :step (techo-queue-bench-step 'replace nil 1) :if-match 3
                     :body (list :text "n1" :mentions nil :tags nil) :landed nil :carrier nil
                     :mark "m0" :was (techo-queue-bench-node)))
     'applied
     (append (list :answer (list :rid "N2" :status 200 :code nil :replayed nil :revision 4
                                 :node (techo-queue-bench-node :revision 4 :text "n1")))
             context))
    (techo-queue-bench-time "save at rest" (techo-queue-bench-record "N") 'save
                            (append (list :command (list :op 'save :save (list :text "n2"
                                                                               :mentions nil
                                                                               :tags nil)))
                                    context))
    (techo-queue-bench-time "archive at rest" (techo-queue-bench-record "N") 'command
                            (append (list :command (list :op 'archive)) context))))

(provide 'techo-queue-bench)

;;; techo-queue-bench.el ends here
