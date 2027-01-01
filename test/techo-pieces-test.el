;;; techo-pieces-test.el --- Tests for techo-pieces.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The piece-runner (slice M5 G1), a test for each of its rules.  No test
;; waits: the clock is a variable that a job's items move on, and a test
;; runs the timer armed by hand (`techo-pieces-test-go').
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-pieces-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-pieces
         (eval-when-compile (expand-file-name "../techo-pieces.el"
                                              techo-pieces-test-directory)))

(defvar techo-pieces-test-now 1000.0
  "The time the runner's clock gives in a test.")

(defvar techo-pieces-test-did nil
  "What the jobs of a test did, newest first.")

(defmacro techo-pieces-test-with (&rest body)
  "Run BODY with no job there, a clock that stands, and nothing done."
  (declare (indent 0) (debug t))
  `(let ((techo-pieces--queue nil) (techo-pieces--timer nil) (techo-pieces--running nil)
         (techo-pieces-test-now 1000.0) (techo-pieces-test-did nil)
         (techo-pieces-clock-function (lambda () techo-pieces-test-now))
         (techo-pieces-yield-function #'ignore))
     (unwind-protect (progn ,@body)
       (cancel-function-timers #'techo-pieces--timer))))

(defun techo-pieces-test-armed ()
  "Return the runner's timers armed now."
  (seq-filter (lambda (timer) (eq (timer--function timer) #'techo-pieces--timer))
              (append timer-list timer-idle-list)))

(defun techo-pieces-test-go (&optional most)
  "Run the one timer armed, as Emacs would, and each armed after it.
MOST times at most, 50 by default; return how many ran."
  (let ((ran 0) (armed nil))
    (while (and (< ran (or most 50)) (setq armed (techo-pieces-test-armed)))
      (should (= 1 (length armed)))
      (cancel-timer (car armed))
      (setq ran (1+ ran))
      (apply (timer--function (car armed)) (timer--args (car armed))))
    ran))

(defun techo-pieces-test-note (what)
  "Keep WHAT as done."
  (push what techo-pieces-test-did))

(defun techo-pieces-test-done ()
  "Return what was done since this was last asked, in order."
  (prog1 (reverse techo-pieces-test-did)
    (setq techo-pieces-test-did nil)))

(defun techo-pieces-test-step (name seconds)
  "Return a step over a list of items: note (NAME ITEM), which takes SECONDS."
  (lambda (state)
    (when (cdr state)
      (techo-pieces-test-note (list name (cadr state)))
      (setq techo-pieces-test-now (+ techo-pieces-test-now seconds))
      (cons 'left (cddr state)))))

(defun techo-pieces-test-start (name items seconds &rest options)
  "Start the job NAME over ITEMS, each taking SECONDS, its end noted.
OPTIONS are `techo-pieces-start' keywords, and go first."
  (apply #'techo-pieces-start name (techo-pieces-test-step name seconds) (cons 'left items)
         (append options
                 (list :end (lambda (why state)
                              (techo-pieces-test-note (list name why (cdr state))))))))

(ert-deftest techo-pieces-test-a-piece-stops-by-the-clock ()
  "A piece starts no item once 15 ms have passed, however many it did.
So a slow machine does fewer items, not longer pieces."
  (pcase-dolist (`(,seconds ,items) '((0.001 15) (0.004 4) (0.0075 2) (0.014 2) (0.015 1)))
    (techo-pieces-test-with
      (techo-pieces-test-start 'a (number-sequence 1 40) seconds)
      (techo-pieces-test-go 1)
      ;; Binary fractions: a count may be one more, never one fewer.
      (should (equal (list seconds (<= items (length (techo-pieces-test-done)) (1+ items)))
                     (list seconds t))))))

(ert-deftest techo-pieces-test-a-piece-does-an-item-at-least ()
  "An item longer than a piece is done whole, alone, and the job goes on."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2) 7)
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '((a 1))))
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '((a 2))))))

(ert-deftest techo-pieces-test-a-clock-set-back-ends-the-piece ()
  "A clock set back inside a piece ends it: it would run as long as that."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2) -3600)
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '((a 1))))))

(ert-deftest techo-pieces-test-nothing-runs-inside-the-caller ()
  "The first piece is a timer's: no guard, step or end runs in the request."
  (techo-pieces-test-with
    (should-not (techo-pieces-test-start 'a '(1) 0 :guard (lambda ()
                                                            (techo-pieces-test-note 'guard) t)))
    (should-not (techo-pieces-test-done))
    (should (techo-pieces-there-p 'a))
    (let ((armed (techo-pieces-test-armed)))
      (should (= 1 (length armed)))
      ;; Not an idle timer: one armed while Emacs is idle waits for a key.
      (should (memq (car armed) timer-list)))
    (should (= 1 (techo-pieces-test-go)))
    (should (equal (techo-pieces-test-done) '(guard (a 1) (a done nil))))
    (should-not (techo-pieces-there-p 'a))))

(ert-deftest techo-pieces-test-a-timer-cancelled-elsewhere-is-armed-anew ()
  "A timer another hand cancelled stops no job for good: a request arms one."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1) 1)
    (cancel-function-timers #'techo-pieces--timer)
    (techo-pieces-test-start 'b '(2) 1)
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done) '((a 1) (b 2) (a done nil) (b done nil))))))

(ert-deftest techo-pieces-test-a-timer-far-ahead-is-armed-anew ()
  "A clock set back leaves the timer due far ahead: no job waits it out.
Any request arms it for soon, the same job's too, which is kept."
  (dolist (name '(a b))
    (techo-pieces-test-with
      (techo-pieces-test-start 'a '(1) 1)
      (timer-set-time (car (techo-pieces-test-armed)) (time-add nil 3600))
      (techo-pieces-test-start name '(2) 1)
      (let ((armed (techo-pieces-test-armed)))
        (should (= 1 (length armed)))
        (should (time-less-p (timer--time (car armed)) (time-add nil 1))))
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done)
                     (if (eq name 'a) '((a 1) (a done nil) (a 2) (a done nil))
                       '((a 1) (b 2) (a done nil) (b done nil))))))))

(ert-deftest techo-pieces-test-emacs-is-free-between-pieces ()
  "The next piece is not due the moment one ends: what came meanwhile is taken."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2) 1)
    (techo-pieces-test-go 1)
    (should (time-less-p (current-time) (timer--time (car (techo-pieces-test-armed)))))
    (should (< 0 techo-pieces-pause))))

(ert-deftest techo-pieces-test-a-request-is-kept-once ()
  "Asked for twice more while it runs, a job runs once more, by the latest.
It does not start over, and the one kept begins when it has ended."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2) 1)
    (techo-pieces-test-go 1)
    (techo-pieces-test-start 'a '(3) 1)
    (techo-pieces-test-start 'a '(4) 1)
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done)
                   '((a 1) (a 2) (a done nil) (a 4) (a done nil))))))

(ert-deftest techo-pieces-test-a-step-and-an-end-may-ask-again ()
  "A request made by the job's own step, or by its end, is not lost.
Nor does it run inside the one that made it."
  (techo-pieces-test-with
    (let ((asked nil))
      (techo-pieces-start 'a (lambda (state)
                               (techo-pieces-test-note state)
                               (unless asked
                                 (setq asked t)
                                 (techo-pieces-test-start 'a '(5) 0)
                                 (techo-pieces-test-note 'asked))
                               nil)
                          'first
                          :end (lambda (_why _state)
                                 (techo-pieces-test-start 'b '(6) 0)
                                 (techo-pieces-test-note 'ended)))
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done)
                     '(first asked ended (a 5) (a done nil) (b 6) (b done nil)))))))

(ert-deftest techo-pieces-test-a-job-is-cancelled-once ()
  "A job cancelled does nothing more, nor what was kept for it.
Its end runs once, before the cancel returns, with the state it was at."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2 3) 1)
    (techo-pieces-test-go 1)
    (techo-pieces-test-start 'a '(4) 1)
    (should (techo-pieces-cancel 'a))
    (should (equal (techo-pieces-test-done) '((a 1) (a cancelled (2 3)))))
    (should-not (techo-pieces-cancel 'a))
    (should-not (techo-pieces-there-p 'a))
    ;; No timer is left to fire for nothing.
    (should (= 0 (techo-pieces-test-go)))
    (should-not (techo-pieces-test-done))))

(ert-deftest techo-pieces-test-a-cancel-leaves-the-other-jobs ()
  "Cancelling a job takes no other with it."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1) 1)
    (techo-pieces-test-start 'b '(2) 1)
    (techo-pieces-cancel 'a)
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done) '((a cancelled (1)) (b 2) (b done nil))))))

(ert-deftest techo-pieces-test-a-step-may-cancel-its-own-job ()
  "Cancelled by its own step, a job does no further item of the piece.
What the step returns is dropped, and the end runs once, at the state of
the item under way.  Asked for again by that step, it runs anew."
  (dolist (again '(nil t))
    (techo-pieces-test-with
      (techo-pieces-start 'a (lambda (state)
                               (techo-pieces-test-note state)
                               (when (= state 2)
                                 (techo-pieces-cancel 'a)
                                 (when again (techo-pieces-test-start 'a '(9) 0)))
                               (and (< state 5) (1+ state)))
                          1 :end (lambda (why state) (techo-pieces-test-note (list why state))))
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done)
                     (append '(1 2 (cancelled 2)) (and again '((a 9) (a done nil)))))))))

(ert-deftest techo-pieces-test-an-error-ends-its-job-alone ()
  "An error in an item ends the job and goes to its end function, once.
It never reaches the timer, and the other job goes on.  A quit and a
`throw' out of the step do as an error does."
  (pcase-dolist (`(,leave ,problem)
                 `((,(lambda () (error "No item")) (error "No item"))
                   (,(lambda () (signal 'quit nil)) (quit))
                   (,(lambda () (throw 'techo-pieces-test-out t)) nil)))
    (techo-pieces-test-with
      (techo-pieces-start 'a (lambda (state)
                               (techo-pieces-test-note state)
                               (if (= state 2) (funcall leave) (1+ state)))
                          1 :end (lambda (why state) (techo-pieces-test-note (list 'end why state))))
      (techo-pieces-test-start 'b '(3) 1)
      (should-not (eq 'signalled
                      (condition-case nil
                          (catch 'techo-pieces-test-out (techo-pieces-test-go 1))
                        ((error quit) 'signalled))))
      (pcase-let ((`(1 2 (end (failed . ,why) 2)) (techo-pieces-test-done)))
        (if problem (should (equal why problem)) (should why)))
      (should-not (techo-pieces-there-p 'a))
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done) '((b 3) (b done nil)))))))

(ert-deftest techo-pieces-test-an-error-in-an-end-goes-no-further ()
  "An end function that fails is a message, and the other job goes on.
So is the failure of a job with no end function; a cancel never signals."
  (techo-pieces-test-with
    (let ((said nil) (fails (lambda (&rest _) (error "No end"))))
      (cl-letf (((symbol-function 'message)
                 (lambda (format-string &rest args)
                   (push (apply #'format format-string args) said))))
        (techo-pieces-start 'a #'ignore 1 :end fails)
        (techo-pieces-start 'c (lambda (_) (error "No step")) 1)
        (techo-pieces-start 'd #'ignore 1 :end fails)
        (techo-pieces-test-start 'b '(3) 1)
        (should (techo-pieces-cancel 'd))
        (techo-pieces-test-go))
      (should (equal (mapcar (lambda (text) (and (string-match "No \\(end\\|step\\)" text)
                                                 (match-string 1 text)))
                             (reverse said))
                     '("end" "end" "step"))))
    (should (equal (techo-pieces-test-done) '((b 3) (b done nil))))))

(ert-deftest techo-pieces-test-the-guard-is-asked-at-each-piece ()
  "The guard is asked once a piece, before its items; nil ends the job there.
An error in it ends the job as an item's does."
  (pcase-dolist (`(,ends ,why) `((ignore refused)
                                 (,(lambda () (error "No lock")) (failed error "No lock"))))
    (techo-pieces-test-with
      (let ((asked 0))
        (techo-pieces-test-start 'a '(1 2 3 4 5) 0.01
                                 :guard (lambda ()
                                          (setq asked (1+ asked))
                                          (techo-pieces-test-note 'guard)
                                          (if (< asked 3) t (funcall ends))))
        (techo-pieces-test-go)
        (should (equal (techo-pieces-test-done)
                       `(guard (a 1) (a 2) guard (a 3) (a 4) guard (a ,why (5)))))
        (should-not (techo-pieces-there-p 'a))))))

(ert-deftest techo-pieces-test-a-guard-may-cancel-its-own-job ()
  "Cancelled by its own guard, a job does no item, whatever the guard answers.
Its end runs once, and nothing after it, a yield neither.  Asked for
again there, it runs anew."
  (pcase-dolist (`(,answer ,again) '((t nil) (nil nil) (later nil) (t t)))
    (techo-pieces-test-with
      (setq techo-pieces-yield-function (lambda (_name) (techo-pieces-test-note 'yield)))
      (techo-pieces-test-start 'a '(1 2) 0
                               :guard (lambda ()
                                        (techo-pieces-test-note 'guard)
                                        (techo-pieces-cancel 'a)
                                        (when again (techo-pieces-test-start 'a '(9) 0))
                                        answer))
      (techo-pieces-test-go)
      (should (equal (list answer (techo-pieces-test-done))
                     (list answer (append '(guard (a cancelled (1 2)))
                                          (and again '((a 9) yield (a done nil)))))))
      (should-not (techo-pieces-there-p 'a)))))

;;; A guard that answers "not now"

(defun techo-pieces-test-guard (&rest answers)
  "Return a guard that notes it is asked, and gives ANSWERS, the last for good."
  (lambda ()
    (techo-pieces-test-note 'guard)
    (if (cdr answers) (pop answers) (car answers))))

(defun techo-pieces-test-delays (most)
  "Run MOST timers at most; return the delay each timer armed after them had."
  (let ((delays nil) (arm (symbol-function 'run-at-time)))
    (cl-letf (((symbol-function 'run-at-time)
               (lambda (time &rest rest) (push time delays) (apply arm time rest))))
      (techo-pieces-test-go most))
    (nreverse delays)))

(ert-deftest techo-pieces-test-a-job-told-later-goes-on-where-it-was ()
  "A guard's `later' runs no item, calls no end, and loses nothing.
Before the first item and between two pieces: once it may go on, each item
is done once, in order."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2 3) 0.01
                             :guard (techo-pieces-test-guard 'later 'later t 'later t))
    (techo-pieces-test-go 2)
    (should (equal (techo-pieces-test-done) '(guard guard)))
    (should (techo-pieces-there-p 'a))
    (techo-pieces-test-go 2)
    (should (equal (techo-pieces-test-done) '(guard (a 1) (a 2) guard)))
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done) '(guard (a 3) (a done nil))))))

(ert-deftest techo-pieces-test-later-is-not-asked-inside-the-caller ()
  "A job told `later' is asked again by a timer alone, once a timer.
Not by a request for it, which is kept, nor for another job."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1) 0 :guard (techo-pieces-test-guard 'later))
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '(guard)))
    (techo-pieces-test-start 'a '(2) 0)
    (techo-pieces-test-start 'b '(3) 0)
    (should-not (techo-pieces-test-done))
    (should (= 1 (length (techo-pieces-test-armed))))
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '(guard)))))

(ert-deftest techo-pieces-test-a-job-told-later-waits-longer-each-time ()
  "A job only ever told `later' does not spin: each wait is twice the last.
Up to a most, for however long; once it goes on, the waits begin anew."
  (techo-pieces-test-with
    (let ((answer 'later))
      (techo-pieces-test-start 'a (number-sequence 1 9) 1 :guard (lambda () answer))
      (should (equal (techo-pieces-test-delays 8)
                     (list 0.01 0.02 0.04 0.08 0.16 techo-pieces-wait-most
                           techo-pieces-wait-most techo-pieces-wait-most)))
      (should (< 0.16 techo-pieces-wait-most 1))
      (should (equal (seq-uniq (techo-pieces-test-delays 2000)) (list techo-pieces-wait-most)))
      (should-not (techo-pieces-test-done))
      (setq answer t)
      (should (equal (techo-pieces-test-delays 1) (list techo-pieces-pause)))
      (setq answer 'later)
      (should (equal (techo-pieces-test-delays 1) '(0.01))))))

(ert-deftest techo-pieces-test-later-starves-no-other-job ()
  "A job told `later' gives its turn up, and the other goes at the usual pace.
One asked for while only such jobs are there does not sit out their wait."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1) 1 :guard (lambda () 'later))
    (techo-pieces-test-go 20)
    (let ((delays nil) (arm (symbol-function 'run-at-time)))
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (time &rest rest) (push time delays) (apply arm time rest))))
        (techo-pieces-test-start 'b '(2 3) 1)
        ;; A second request puts that timer off no further.
        (techo-pieces-test-start 'c nil 1))
      (should (equal delays (list techo-pieces-pause))))
    (should (equal (seq-uniq (techo-pieces-test-delays 6)) (list techo-pieces-pause)))
    (should (equal (techo-pieces-test-done) '((b 2) (c done nil) (b 3))))
    (techo-pieces-test-go 3)
    (should (equal (techo-pieces-test-done) '((b done nil))))
    (should (techo-pieces-there-p 'a))))

(ert-deftest techo-pieces-test-a-job-told-later-is-cancelled-once ()
  "Cancelled while it waits, a job ends once, at its state, and is asked no more."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2) 1 :guard (techo-pieces-test-guard t 'later))
    (techo-pieces-test-go 3)
    (should (equal (techo-pieces-test-done) '(guard (a 1) guard guard)))
    (should (techo-pieces-cancel 'a))
    (should (equal (techo-pieces-test-done) '((a cancelled (2)))))
    (should-not (techo-pieces-cancel 'a))
    (should (= 0 (techo-pieces-test-go)))
    (should-not (techo-pieces-test-done))))

(ert-deftest techo-pieces-test-later-is-no-piece-for-the-yield-function ()
  "`later' may be said because another holds a transaction: nothing is asserted.
So the caller's assertion, which would fail then, does not end the job."
  (techo-pieces-test-with
    (setq techo-pieces-yield-function (lambda (_name) (error "Held by another")))
    (techo-pieces-test-start 'a '(1) 1 :guard (techo-pieces-test-guard 'later))
    (techo-pieces-test-go 2)
    (should (equal (techo-pieces-test-done) '(guard guard)))
    (should (techo-pieces-there-p 'a))))

(ert-deftest techo-pieces-test-each-step-gets-the-state-before-it ()
  "Items are made as they are reached: a step sees what changed meanwhile.
The state is the step's own, and its end gets the last."
  (techo-pieces-test-with
    (let ((source (list 1 2 3)))
      (techo-pieces-start 'a (lambda (taken)
                               (setq techo-pieces-test-now (1+ techo-pieces-test-now))
                               (when-let* ((item (car (seq-difference source taken))))
                                 (cons item taken)))
                          '(0) :end (lambda (why state) (techo-pieces-test-note (list why state))))
      (techo-pieces-test-go 1)
      ;; Between two pieces 2 goes and 4 comes.
      (setq source (list 1 3 4))
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done) '((done (4 3 1 0))))))))

(ert-deftest techo-pieces-test-two-jobs-take-turns ()
  "A timer runs one piece of one job; the jobs alternate, each in its order.
One asked for later waits its turn."
  (techo-pieces-test-with
    (techo-pieces-test-start 'a '(1 2 3) 0.01)
    (techo-pieces-test-start 'b '(4 5 6) 0.01)
    (techo-pieces-test-go 1)
    (should (equal (techo-pieces-test-done) '((a 1) (a 2))))
    (techo-pieces-test-start 'c '(7) 0.01)
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done)
                   '((b 4) (b 5) (a 3) (a done nil) (c 7) (c done nil) (b 6) (b done nil))))))

(ert-deftest techo-pieces-test-a-step-that-waits-runs-no-other-piece ()
  "A step that lets timers run has no piece inside it, and one timer is armed after."
  (techo-pieces-test-with
    (techo-pieces-start 'a (lambda (state)
                             (techo-pieces-test-start 'b '(1) 1)
                             (should-not (techo-pieces-test-armed))
                             (techo-pieces-test-note state)
                             nil)
                        'waits)
    (techo-pieces-test-go)
    (should (equal (techo-pieces-test-done) '(waits (b 1) (b done nil))))))

(ert-deftest techo-pieces-test-the-yield-function-sees-each-piece-end ()
  "A caller's assertion runs after each piece's items, before Emacs goes on.
One that fails ends the job, so a test that holds a transaction open
across a yield sees it."
  (techo-pieces-test-with
    (let ((held nil))
      (setq techo-pieces-yield-function
            (lambda (name)
              (techo-pieces-test-note (list 'yield name))
              (when held (error "Held"))))
      (techo-pieces-test-start 'a '(1 2 3) 1)
      (techo-pieces-test-go 2)
      (should (equal (techo-pieces-test-done) '((a 1) (yield a) (a 2) (yield a))))
      (setq held t)
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done)
                     '((a 3) (yield a) (a (failed error "Held") nil))))
      ;; A last piece too: its job is not done while something is held.
      (techo-pieces-test-start 'a nil 1)
      (techo-pieces-test-go)
      (should (equal (techo-pieces-test-done) '((yield a) (a (failed error "Held") nil)))))))

(ert-deftest techo-pieces-test-the-queue-is-pure ()
  "The queue's functions return a new queue and leave the one they were given."
  (let* ((job (lambda (name state)
                (techo-pieces-job-make :name name :step #'ignore :state state :token (list name))))
         (a (funcall job 'a 1)) (b (funcall job "b" 2)) (more (funcall job "b" 3))
         (queue (list a b)) (before (copy-tree queue t))
         (shown (lambda (queue)
                  (mapcar (lambda (job)
                            (list (techo-pieces-job-name job) (techo-pieces-job-state job)
                                  (and (techo-pieces-job-again job)
                                       (techo-pieces-job-state (techo-pieces-job-again job)))))
                          queue)))
         (asked (techo-pieces-asked queue more)))
    (should (equal (funcall shown asked) '((a 1 nil) ("b" 2 3))))
    (should (equal (funcall shown (techo-pieces-without asked "b")) '((a 1 nil))))
    (should (equal (funcall shown (techo-pieces-stepped queue (techo-pieces-job-token a) 7))
                   '((a 7 nil) ("b" 2 nil))))
    (should (equal (funcall shown (techo-pieces-settled asked (techo-pieces-job-token a) nil))
                   '(("b" 2 3) (a 1 nil))))
    (should (equal (funcall shown (techo-pieces-settled asked (techo-pieces-job-token b) 'done))
                   '((a 1 nil) ("b" 3 nil))))
    ;; A token is its own request's alone: one that looks the same is not it.
    (should (equal (techo-pieces-settled asked (list 'a) 'done) asked))
    (should (equal queue before))))

(provide 'techo-pieces-test)

;;; techo-pieces-test.el ends here
