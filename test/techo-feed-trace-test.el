;;; techo-feed-trace-test.el --- The shell's feed held to the model's named specs -*- lexical-binding: t; -*-

;;; Commentary:

;; Every call of `accept_page' that the incoming core's named specs
;; for pages, heads and purges make (test/traces/feed.json, written by
;; `.plans/machine_traces.py'), replayed through the shell's own pure
;; feed functions, as `techo-sync-trace-test.el' replays the sync's.
;; The specs that are not replayed are excused in the file itself, each
;; by name with its reason, and the export holds each excuse: the spec
;; makes no call, or one the projection cannot hold, or it differs from
;; the shell by design, its calls kept apart (`differs') and replayed
;; here to show that it differs as the export says.
;;
;; Each call starts from what the shell holds before it: its stored
;; cursor and seq, and a clean record for each node the model holds
;; (`techo-feed-trace-test-record').  The page is read as the
;; transport reads one off the wire.  Then:
;;
;; - the shell refuses the page when the model does, for the same
;;   class of reason (`techo-sync-page-problem',
;;   `techo-feed-trace-test-problems');
;; - on a page the model takes, the shell is caught up when the model
;;   is (`techo-sync-caught-up-p'), and keeps the cursor and the seq the
;;   model keeps (`techo-sync-page-position');
;; - for each node's item the export names, the shell's action is the
;;   model's: applied, passed over, or gone; a Note gone that the item
;;   shows alive comes back first, and is then taken afresh, as
;;   `techo-sync--feed-next' takes it (`techo-sync-item-action').
;;   Whether the node is read is compared only where the export says
;;   (`fetch'): where the model holds a body to judge the read by.
;;
;; Where the shell may differ from the model, an entry of
;; `techo-feed-trace-test-exceptions' says so, why, and which slice
;; closes the gap; an entry that excuses nothing fails the specs.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-feed-trace-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile (expand-file-name "../techo-machine.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-http
         (eval-when-compile (expand-file-name "../techo-http.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-note
         (eval-when-compile (expand-file-name "../techo-note.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-pieces
         (eval-when-compile (expand-file-name "../techo-pieces.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-queue
         (eval-when-compile (expand-file-name "../techo-queue.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-tags
         (eval-when-compile (expand-file-name "../techo-tags.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-tree
         (eval-when-compile (expand-file-name "../techo-tree.el"
                                              techo-feed-trace-test-directory)))
(require 'techo-sync
         (eval-when-compile (expand-file-name "../techo-sync.el"
                                              techo-feed-trace-test-directory)))

;; Org's ID table is the suite's, never a person's (R12, slice M4b3): a
;; rescan outside a session of these specs has no directory to save it in.
(require 'org-id)
(setq org-id-locations-file (expand-file-name "techo-no-such-directory/org-id-locations"
                                              temporary-file-directory))

(defvar techo-feed-trace-test-file
  (expand-file-name "traces/feed.json" techo-feed-trace-test-directory)
  "The incoming core's calls for pages, heads and purges, projected.")

(defconst techo-feed-trace-test-problems
  '((cursor . "cursor") (sequence . "was next\\|has no seq") (latest . "latest")
    (node . "node"))
  "Each class of a page the model refuses, with a regexp of the shell's words.
The first class whose regexp matches the shell's reason is its class.")

(defconst techo-feed-trace-test-exceptions nil
  "Where the shell may differ from a call of the model's, and why.
Each entry is (NAME COMPARISON SLICE REASON PREDICATE).  PREDICATE, a
function of a call as `techo-feed-trace-test-calls' returns it and of
a difference as `techo-feed-trace-test-compare' gives it, says whether
that difference in COMPARISON is excused, for REASON, until SLICE
closes the gap.  COMPARISON is `refused', `caught-up', `kept' or
`action'.  An entry that excuses no difference fails the specs, so
none outlives its gap.  None: the shell agrees with every call.")

;;;; From the export to the shell

(defun techo-feed-trace-test-data ()
  "Return the export, parsed with the options of `techo-http-json'.
So each page is what the shell takes off the wire."
  (with-temp-buffer
    (insert-file-contents techo-feed-trace-test-file)
    (json-parse-buffer :object-type 'alist :null-object :null :false-object :false)))

(defun techo-feed-trace-test-calls ()
  "Return every call of the export, each an alist as the file has it."
  (let ((data (techo-feed-trace-test-data)))
    (should (equal (alist-get 'core data) "feed"))
    (append (alist-get 'calls data) nil)))

(defun techo-feed-trace-test-null (value)
  "Return VALUE, or nil for JSON's null and false."
  (if (memq value '(:null :false)) nil value))

(defun techo-feed-trace-test-record (entry)
  "Return the shell's record of a node, as a call's ENTRY for it describes it.
A Note at rest: the upload machine idle, its save the one agreed, and
its base an active Note at the top level at the revision ENTRY gives,
or none when it gives none.  The base holds no body: the export says
when the model holds one, by comparing the read (`fetch').  Gone on
the server when ENTRY says so."
  (let ((revision (techo-feed-trace-test-null (alist-get 'base entry)))
        (value (list :body "b\n" :title "t" :tags [])))
    (list :machine 'upload :state 'idle
          :base (and revision (list :revision revision :state "active" :parent nil))
          :save value :agreed (copy-sequence value)
          :gone (and (eq (alist-get 'gone entry) t) "gone on the server"))))

(defun techo-feed-trace-test-class (problem)
  "Return the class of PROBLEM, the shell's reason to refuse a page, or nil."
  (and problem
       (or (car (seq-find (lambda (class) (string-match-p (cdr class) problem))
                          techo-feed-trace-test-problems))
           (error "No class for the reason %S" problem))))

;;;; The shell on one call

(defun techo-feed-trace-test-action (item record fetch)
  "Return the shell's action on ITEM given RECORD, in the export's terms.
A list (SEQ ACTION BACK), ACTION a name and BACK non-nil when the
record was gone and the item brought it back, to be taken afresh as
`techo-sync--feed-next' takes it.  With FETCH non-nil, a fourth
element, non-nil when the node is to be read."
  (let* ((action (techo-sync-item-action item record))
         (back (eq (car action) 'back)))
    (when back
      (setq action (techo-sync-item-action item (plist-put (copy-sequence record)
                                                           :gone nil))))
    (append (list (alist-get 'seq item) (symbol-name (car action)) back)
            (and fetch (list (and (eq (car action) 'apply) (cdr action) t))))))

(defun techo-feed-trace-test-compare (call)
  "Return where the shell differs from the model at CALL.
Each difference is (COMPARISON WANT GOT), WANT the model's and GOT the
shell's; COMPARISON is `refused', `caught-up', `kept' or `action'."
  (let* ((page (alist-get 'page call))
         (seq (alist-get 'seq call))
         (cursor (techo-feed-trace-test-null (alist-get 'cursor call)))
         (records (alist-get 'records call))
         (refused (alist-get 'refused call))
         (differences nil))
    (cl-flet ((compare (comparison want got)
                (unless (equal want got)
                  (push (list comparison want got) differences))))
      (compare 'refused (and refused (intern refused))
               (techo-feed-trace-test-class (techo-sync-page-problem page seq)))
      (unless refused
        (compare 'caught-up (eq (alist-get 'caught_up call) t)
                 (and (techo-sync-caught-up-p page) t))
        (let ((kept (alist-get 'kept call)))
          (compare 'kept (cons (alist-get 'cursor kept) (alist-get 'seq kept))
                   (techo-sync-page-position page cursor seq)))
        (seq-doseq (want (alist-get 'actions call))
          (let* ((at (alist-get 'seq want))
                 (fetch (assq 'fetch want))
                 (item (seq-find (lambda (i) (eql (alist-get 'seq i) at))
                                 (alist-get 'items page))))
            ;; No `fetch' in the export: the model holds no body to judge
            ;; the read by, so the read is not compared.
            (compare 'action
                     (append (list at (alist-get 'action want)
                                   (eq (alist-get 'back want) t))
                             (and fetch (list (eq (cdr fetch) t))))
                     (techo-feed-trace-test-action
                      item (techo-feed-trace-test-record
                            (alist-get (intern (alist-get 'id item)) records))
                      fetch))))))
    (nreverse differences)))

;;;; Every call

(defun techo-feed-trace-test-replay ()
  "Replay every call; return (REPLAYED DIFFERENCES STALE).
REPLAYED are the calls replayed.  DIFFERENCES are those no exception
excuses, each (SPEC CALL COMPARISON WANT GOT).  STALE are the
exceptions that excused no difference, each (NAME . COMPARISON)."
  (let ((calls (techo-feed-trace-test-calls)) (differences nil) (used nil))
    (dolist (call calls)
      (dolist (difference (techo-feed-trace-test-compare call))
        (let ((excuse (seq-find (lambda (exception)
                                  (and (eq (nth 1 exception) (car difference))
                                       (funcall (nth 4 exception) call difference)))
                                techo-feed-trace-test-exceptions)))
          (if excuse
              (cl-pushnew (car excuse) used)
            (push (append (list (alist-get 'spec call) (alist-get 'call call))
                          difference)
                  differences)))))
    (list calls (nreverse differences)
          (cl-loop for exception in techo-feed-trace-test-exceptions
                   unless (memq (car exception) used)
                   collect (cons (car exception) (nth 1 exception))))))

(defun techo-feed-trace-test-describe (difference)
  "Return DIFFERENCE, as `techo-feed-trace-test-replay' gives it, in words."
  (pcase-let ((`(,spec ,call ,comparison ,want ,got) difference))
    (format "%s, call %d: %s is %S in the model, %S in the shell"
            spec call comparison want got)))

(defun techo-feed-trace-test-check (comparison compared)
  "Fail unless the shell agrees with every call in COMPARISON.
COMPARED, a function of a call, says whether the call compares it;
some call must.  A difference an exception excuses is no failure; an
exception for COMPARISON that excused none is one.  A failure shows
how many differences there are and the first five."
  (pcase-let ((`(,calls ,differences ,stale) (techo-feed-trace-test-replay)))
    (should (seq-some compared calls))
    (let ((ours (seq-filter (lambda (d) (eq (nth 2 d) comparison)) differences)))
      (should (equal (and ours (cons (length ours)
                                     (mapcar #'techo-feed-trace-test-describe
                                             (seq-take ours 5))))
                     nil)))
    (should-not (seq-filter (lambda (s) (eq (cdr s) comparison)) stale))))

(defun techo-feed-trace-test-taken-p (call)
  "Return non-nil when the model takes CALL's page."
  (not (alist-get 'refused call)))

(ert-deftest techo-feed-trace-test-refusals ()
  "The shell refuses each page the model refuses, for the same reason, and no other."
  (techo-feed-trace-test-check 'refused (lambda (call) (alist-get 'refused call))))

(ert-deftest techo-feed-trace-test-caught-up ()
  "On each page the model takes, the shell is caught up when the model is."
  (techo-feed-trace-test-check 'caught-up #'techo-feed-trace-test-taken-p))

(ert-deftest techo-feed-trace-test-kept ()
  "On each page the model takes, the shell keeps the model's cursor and seq."
  (techo-feed-trace-test-check 'kept #'techo-feed-trace-test-taken-p))

(ert-deftest techo-feed-trace-test-actions ()
  "The shell does with each node's item what the model does with the node."
  (techo-feed-trace-test-check 'action (lambda (call) (alist-get 'actions call))))

(ert-deftest techo-feed-trace-test-differs-by-design ()
  "Each spec the export says differs from the shell by design does differ.
Its calls differ in the comparison it names, and in no other."
  (let ((specs (append (alist-get 'differs (techo-feed-trace-test-data)) nil)))
    (should specs)
    (dolist (spec specs)
      (should (equal (list (alist-get 'spec spec)
                           (seq-uniq (mapcan (lambda (call)
                                               (mapcar #'car (techo-feed-trace-test-compare call)))
                                             (append (alist-get 'calls spec) nil))))
                     (list (alist-get 'spec spec)
                           (list (intern (alist-get 'comparison spec)))))))))

(provide 'techo-feed-trace-test)

;;; techo-feed-trace-test.el ends here
