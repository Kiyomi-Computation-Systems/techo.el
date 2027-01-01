;;; techo-pieces.el --- Long work done in short pieces, from a timer -*- lexical-binding: t; -*-

;; Copyright (c) 2027, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; The piece-runner (slice M5 G1).  Work over many items, a pass over
;; every record say, is a job (`techo-pieces-start'): a step function
;; that does one item and returns the state for the next.  A timer runs
;; it a piece at a time, and Emacs is the person's between two pieces.
;;
;; - A piece stops by the clock, never by a count: once
;;   `techo-pieces-budget' seconds have passed, no further item starts.
;;   A slow machine does fewer items, not longer pieces.  One item is
;;   never cut, so an item must be short; a piece does at least one.
;; - Nothing runs inside the caller: the first piece too is a timer's.
;; - One timer call runs one piece, of one job.  Jobs take turns; the
;;   items of a job keep their order.
;; - A job is asked for by its name.  Asked for again while it is there,
;;   it runs once more after it ends, however often it was asked.
;; - Its guard is asked before each piece; nil ends the job, and `later'
;;   puts the piece off: the job gives up its turn, and is asked again.
;;   While every job there is told so, the waits double, up to
;;   `techo-pieces-wait-most'.
;; - However a job ends, its end function is called once, with why.  No
;;   error of a step, a guard or an end function reaches the timer.
;;
;; Between two pieces anything may happen: a save, a command, an answer.
;; So a step reads what it needs afresh, and its state holds names, not
;; what was read.
;;
;; The runner knows no store and opens no transaction.  That none is
;; open across a yield is the caller's rule: a timer could run a save
;; inside it.  `techo-pieces-yield-function' is where a test holds a
;; caller to it.
;;
;; The queue's functions are pure (`techo-pieces-asked',
;; `techo-pieces-without', `techo-pieces-stepped' and
;; `techo-pieces-settled'); the shell keeps the queue and the timer.

;;; Code:

(require 'cl-lib)
(require 'seq)

(defconst techo-pieces-budget 0.015
  "Seconds after which a piece starts no further item (the plan's P5).")

(defconst techo-pieces-pause 0.005
  "Seconds from the end of a piece to the next one.
Above 0, so that the next timer is not due at once, and Emacs takes what
came meanwhile: a key, a process's output.")

(defconst techo-pieces-wait-most 0.25
  "The most seconds to the next piece while every job is told `later'.
The first such wait is twice `techo-pieces-pause', and each is twice the
one before (`techo-pieces-delay').")

(defvar techo-pieces-clock-function #'float-time
  "The function that returns the time now, in seconds.  Tests set it.")

(defvar techo-pieces-yield-function #'ignore
  "Called with a job's name after each of its pieces, before Emacs goes on.
Tests set it, to assert that nothing is held across the yield: an open
transaction, say.  An error in it ends the job, as an error in an item
does.  Not called when the guard put the piece off or ended the job.")

;;;; The queue, pure

(cl-defstruct (techo-pieces-job (:constructor techo-pieces-job-make)
                                (:copier techo-pieces-job-copy))
  "A job: NAME, its STEP function and STATE, its GUARD and END functions.
TOKEN is this request's own, compared by `eq': a job of the same name
asked for later has another.  AGAIN is the job to run after this one, or
nil.  WAITS is how many times in a row its guard last answered `later'."
  name step state guard end token again (waits 0))

(defun techo-pieces-find (queue name)
  "Return the job NAME, compared by `equal', of QUEUE, or nil.  Pure."
  (seq-find (lambda (job) (equal (techo-pieces-job-name job) name)) queue))

(defun techo-pieces-asked (queue job)
  "Return QUEUE, a list of jobs, the next first, with JOB asked for.  Pure.
Last, when no job there has its name.  Else the one there keeps its
place and its state, and JOB is its `again', in the place of any kept
before: a request is kept once, the latest, never stacked."
  (let ((there (techo-pieces-find queue (techo-pieces-job-name job))))
    (if (null there)
        (append queue (list job))
      (let ((kept (techo-pieces-job-copy there)))
        (setf (techo-pieces-job-again kept) job)
        (seq-map (lambda (each) (if (eq each there) kept each)) queue)))))

(defun techo-pieces-without (queue name)
  "Return QUEUE without the job NAME, nor the request kept for it.  Pure."
  (seq-remove (lambda (job) (equal (techo-pieces-job-name job) name)) queue))

(defun techo-pieces-of-token (queue token)
  "Return the job of TOKEN in QUEUE, or nil.  Pure."
  (seq-find (lambda (job) (eq (techo-pieces-job-token job) token)) queue))

(defun techo-pieces-stepped (queue token state)
  "Return QUEUE with STATE the state of the job of TOKEN, in its place.  Pure.
With no job of TOKEN, QUEUE as it is."
  (seq-map (lambda (job)
             (if (eq (techo-pieces-job-token job) token)
                 (let ((next (techo-pieces-job-copy job)))
                   (setf (techo-pieces-job-state next) state)
                   next)
               job))
           queue))

(defun techo-pieces-settled (queue token ended)
  "Return QUEUE after a piece of the job of TOKEN.  Pure.
ENDED nil: the job has more to do, and goes last, its waits over.
`later': its guard put the piece off, and it goes last, with one wait
more.  Else it goes, and the request kept for it, when there is one, goes
last.  With no job of TOKEN, cancelled meanwhile, QUEUE as it is."
  (if-let* ((job (techo-pieces-of-token queue token)))
      (append (remq job queue)
              (if (memq ended '(nil later))
                  (let ((next (techo-pieces-job-copy job)))
                    (setf (techo-pieces-job-waits next)
                          (if ended (1+ (techo-pieces-job-waits job)) 0))
                    (list next))
                (and (techo-pieces-job-again job) (list (techo-pieces-job-again job)))))
    queue))

(defun techo-pieces-delay (queue)
  "Return the seconds to the next piece of QUEUE.  Pure.
`techo-pieces-pause' while any job was not just told `later'.  Else twice
that for each wait of the job that had the fewest, and never more than
`techo-pieces-wait-most'."
  (let ((waits (if queue (apply #'min (mapcar #'techo-pieces-job-waits queue)) 0)))
    (if (zerop waits) techo-pieces-pause
      ;; A count that grows for days stays a small power.
      (min techo-pieces-wait-most (* techo-pieces-pause (expt 2 (min waits 20)))))))

(defun techo-pieces-over-p (began now)
  "Return non-nil when a piece begun at BEGAN is over at NOW: no item follows.
`techo-pieces-budget' has passed, or the clock was set back: how long
the piece took is then not known.  Pure."
  (not (and (<= began now) (< (- now began) techo-pieces-budget))))

;;;; The shell: the queue held, and the timer

(defvar techo-pieces--queue nil
  "The jobs there, the next to run first (`techo-pieces-asked').")

(defvar techo-pieces--timer nil
  "The timer of the next piece, while it is armed (`techo-pieces--arm').")

(defvar techo-pieces--running nil
  "Non-nil during a piece, which arms the next timer itself as it ends.")

(defun techo-pieces-there-p (name)
  "Return non-nil while there is a job NAME, its turn come or not."
  (and (techo-pieces-find techo-pieces--queue name) t))

(cl-defun techo-pieces-start (name step state &key guard end)
  "Ask for the job NAME: STEP called on STATE, then on each state it gives.
Return nil, with nothing of the job run yet: a timer runs it.

STEP does one item.  It is called with the state and returns the state
for the next item, or nil once it finds nothing left to do.  GUARD, a
function of no arguments, is asked before each piece: nil ends the job;
`later', for a time the piece may not run, puts it off, the job and its
state kept, and GUARD is asked again (`techo-pieces-delay'); anything else
goes on.
END is called once, with WHY the job ended and the last state STEP was
given:

- `done': STEP returned nil;
- `refused': GUARD returned nil;
- `cancelled': `techo-pieces-cancel';
- (failed . PROBLEM): STEP, GUARD or `techo-pieces-yield-function'
  signalled PROBLEM.

With no END, a failure is a message.  NAME is compared by `equal'.  While
a job NAME is there, this request is kept, and runs from STATE once that
job has ended, unless it is cancelled; of several, only the latest, and
the END of one never begun is not called."
  (setq techo-pieces--queue
        (techo-pieces-asked techo-pieces--queue
                            (techo-pieces-job-make :name name :step step :state state
                                                   :guard guard :end end :token (list name))))
  (techo-pieces--arm)
  nil)

(defun techo-pieces-cancel (name)
  "End the job NAME now, and forget the request kept for it.
Its END is called, with `cancelled', before this returns.  Return
non-nil when there was such a job.  It may be called from a step or a
guard, its own job's too: what that returns is dropped."
  (when-let* ((job (techo-pieces-find techo-pieces--queue name)))
    (setq techo-pieces--queue (techo-pieces-without techo-pieces--queue name))
    (unless techo-pieces--queue (techo-pieces--disarm))
    (techo-pieces--ended job 'cancelled)
    t))

(defun techo-pieces--armed-p (delay)
  "Return non-nil when a timer is armed, and due in DELAY seconds at most.
Armed means in `timer-list': one cancelled by another hand is not.  One
due later waits for jobs told `later', or was armed before the clock was
set back."
  (and (memq techo-pieces--timer timer-list)
       (not (time-less-p (time-add nil delay) (timer--time techo-pieces--timer)))))

(defun techo-pieces--arm ()
  "Have the next piece run in `techo-pieces-delay', unless one comes sooner.
A timer due later is armed anew (`techo-pieces--armed-p'); one due sooner
stays, so requests that keep coming never put it off.  No piece is due
with no job there; while one runs, its end arms the next."
  (unless (or techo-pieces--running (null techo-pieces--queue))
    (let ((delay (techo-pieces-delay techo-pieces--queue)))
      (unless (techo-pieces--armed-p delay)
        (techo-pieces--disarm)
        (setq techo-pieces--timer (run-at-time delay nil #'techo-pieces--timer))))))

(defun techo-pieces--disarm ()
  "Cancel the timer of the next piece, when one is armed."
  (when techo-pieces--timer
    (cancel-timer techo-pieces--timer)
    (setq techo-pieces--timer nil)))

(defun techo-pieces--ended (job why)
  "Call JOB's end function with WHY it ended and its state; never signal.
An error in it is a message, and so is a failure of a job with none."
  (condition-case problem
      (cond ((techo-pieces-job-end job)
             (funcall (techo-pieces-job-end job) why (techo-pieces-job-state job)))
            ((eq (car-safe why) 'failed) (signal (cadr why) (cddr why))))
    ((error quit) (message "Techo: an error in the job %s: %s" (techo-pieces-job-name job)
                           (error-message-string problem)))))

(defun techo-pieces--timer ()
  "Run one piece of the first job, for the timer; then arm the next.
Never signals."
  (setq techo-pieces--timer nil)
  (unwind-protect
      (when techo-pieces--queue
        (let ((techo-pieces--running t))
          (techo-pieces--piece (car techo-pieces--queue))))
    (techo-pieces--arm)))

(defun techo-pieces--items (job)
  "Ask JOB's guard, then do its items till the piece is over.
Return why the job ended, `refused' or `done'; `later' when the guard put
the piece off; or nil when the job has more to do.  The state each step
returns is kept in the queue at once (`techo-pieces-stepped').  A job its
own guard or step cancelled does no further item.  Last, when a step ran,
`techo-pieces-yield-function' is called.  What any of them signals goes
on up."
  (pcase (if (techo-pieces-job-guard job) (funcall (techo-pieces-job-guard job)) t)
    ('nil 'refused)
    ('later 'later)
    (_ (let* ((began (funcall techo-pieces-clock-function)) (token (techo-pieces-job-token job))
              (there (lambda () (techo-pieces-of-token techo-pieces--queue token)))
              (state (techo-pieces-job-state job)) (over nil) (why nil))
         ;; The guard may have cancelled the job, and so may each step.
         (when (funcall there)
           (while (and (not over) (funcall there))
             (setq state (funcall (techo-pieces-job-step job) state))
             (if (null state)
                 (setq why 'done over t)
               (setq techo-pieces--queue (techo-pieces-stepped techo-pieces--queue token state)
                     over (techo-pieces-over-p began (funcall techo-pieces-clock-function)))))
           (funcall techo-pieces-yield-function (techo-pieces-job-name job)))
         why))))

(defun techo-pieces--piece (job)
  "Run a piece of JOB (`techo-pieces--items'), then settle the queue.
What is signalled ends the job, and so does a `throw' out of a step.  The
queue is settled before the end function is called, which may ask for the
job again.  A job put off has not ended; one cancelled meanwhile has had
its end."
  (let ((token (techo-pieces-job-token job))
        (why '(failed error "A step was left by a throw")))
    (unwind-protect
        (setq why (condition-case problem (techo-pieces--items job)
                    ((error quit) (cons 'failed problem))))
      (when-let* ((now (techo-pieces-of-token techo-pieces--queue token)))
        (setq techo-pieces--queue (techo-pieces-settled techo-pieces--queue token why))
        (unless (memq why '(nil later)) (techo-pieces--ended now why))))))

(provide 'techo-pieces)

;;; techo-pieces.el ends here
