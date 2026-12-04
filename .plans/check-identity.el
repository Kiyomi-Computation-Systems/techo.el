;;; check-identity.el --- ERT specifications for the identity machine and shell -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Specifications for `identity-machine.el' and `identity-shell.el',
;; slice 0f of M0.
;;
;; Most machine specifications run on an exploration of a world: the
;; machine and what the shell holds for it.  The shell answers only
;; requests the machine made (a result never comes unasked), keeps
;; login answers and revokes across sessions, stores the key the
;; machine saved, and remembers a 429's wait across starts.  Commands
;; and a lost lock come at any time.  The server's address is `h1'; one
;; starting world stores its key for `h2', an address the client has
;; since left.  The supervisor tables in identity.md are read and held
;; to the exploration.
;;
;;   emacs -Q --batch -l .plans/check-identity.el -f ert-run-tests-batch-and-exit

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'subr-x)

(defconst techo-id-test--dir
  (file-name-directory (or load-file-name buffer-file-name)))

(load (expand-file-name "identity-machine.el" techo-id-test--dir) nil t)
(load (expand-file-name "identity-shell.el" techo-id-test--dir) nil t)

;;;; The world

(defconst techo-id-test-bound 60000
  "More worlds than this means the exploration does not close.")

(defun techo-id-test--key-of (token)
  "The key a login with TOKEN makes."
  (if (eq token 't1) 'k1 'k2))

(defun techo-id-test--sort (items)
  "ITEMS without duplicates, in a fixed order."
  (sort (delete-dups (copy-sequence items))
        (lambda (x y) (string< (prin1-to-string x) (prin1-to-string y)))))

(defun techo-id-test--world (state &rest env)
  "A world: the machine's STATE and the shell's ENV, a plist."
  (cons state (list :out (techo-id-test--sort (plist-get env :out))
                    :slot (plist-get env :slot)
                    :waiting (plist-get env :waiting))))

(defun techo-id-test--initial ()
  "Off, with key `k0' stored for host `h1', or for `h2'."
  (list (techo-id-test--world (techo-id-state) :slot '(k0 . h1))
        (techo-id-test--world (techo-id-state) :slot '(k0 . h2))))

(defun techo-id-test--request (effect)
  "The outstanding request EFFECT makes, or nil."
  (pcase (car effect)
    ((or 'read-marker 'acquire-lock 'open-store 'read-key 'get-account 'post-login
         'bind-tree 'save-key 'send-regenerate 'revoke 'dispatch)
     effect)
    ('retry-later (list 'timer (cadr effect)))))

(defconst techo-id-test-wanted
  '((starting (marker read-marker) (lock acquire-lock) (store open-store) (key read-key))
    (verifying (nil get-account))
    (logging-in (login post-login) (account get-account) (lock acquire-lock)
                (store open-store) (bind bind-tree) (save save-key))
    (rotating (regenerate send-regenerate) (save save-key) (probe get-account)))
  "For each phase that waits, by stage, the request whose answer it awaits.")

(defun techo-id-test--awaited-p (state request)
  "Non-nil when the shell still delivers REQUEST's answer to STATE.
Answers to a login or a revoke are never dropped; a timer or a request
the machine no longer waits for is fenced off, as request tokens do."
  (let ((phase (techo-id-test--phase state)) (stage (techo-id-get state :stage)))
    (pcase request
      ((or `(post-login . ,_) `(revoke . ,_)) t)
      (`(timer wait-over) (techo-id-get state :wait))
      (`(timer lock) (eq phase 'not-owner))
      (`(timer account) (eq (cadr (assq stage (cdr (assq phase techo-id-test-wanted))))
                            'get-account))
      (`(dispatch . ,_) (eq phase 'signed-in))
      (_ (eq (car request) (cadr (assq stage (cdr (assq phase techo-id-test-wanted)))))))))

(defun techo-id-test--apply (state env effects)
  "ENV after the shell runs EFFECTS of a step into STATE."
  (let ((out (plist-get env :out))
        (slot (plist-get env :slot))
        (waiting (plist-get env :waiting)))
    (dolist (effect effects)
      (pcase (car effect)
        ('new-session (setq out (cl-remove-if-not
                                 (lambda (r) (memq (car r) '(post-login revoke))) out)))
        ('stop-dispatch (setq out (cl-remove-if (lambda (r) (eq (car r) 'dispatch)) out)))
        ('record-wait (setq waiting t))
        ('drop-key (when (equal (car slot) (cadr effect)) (setq slot nil))))
      (let ((request (techo-id-test--request effect)))
        (when request (push request out))))
    (list :out (cl-remove-if-not (lambda (r) (techo-id-test--awaited-p state r)) out)
          :slot slot :waiting waiting)))

(defun techo-id-test--answers (request state env)
  "The results the shell may give for REQUEST: ((EVENT . ENV-CHANGES) ...).
A nil EVENT settles the request with no event: a revoke that worked."
  (progn
    (pcase request
      (`(read-marker) '(((marker-none)) ((marker a)) ((marker-invalid)) ((marker-failed))))
      (`(acquire-lock . ,_) '(((lock-acquired)) ((lock-refused)) ((lock-failed))))
      (`(open-store . ,_) '(((store-opened)) ((store-other-tree)) ((store-failed))))
      (`(read-key) (let ((slot (plist-get env :slot)))
                     (append (if slot `(((key-found ,(car slot) ,(cdr slot)))) '(((key-missing))))
                             '(((key-failed))))))
      (`(get-account . ,_) '(((account a)) ((account b)) ((account-401)) ((account-lost))))
      (`(post-login ,token ,host)
       (cons `((login-ok ,token ,(techo-id-test--key-of token) ,host))
             (mapcar (lambda (code) `((login-refused ,token ,code))) '(credentials rate-limited))))
      (`(bind-tree . ,_) '(((bound)) ((bind-refused)) ((bind-failed))))
      (`(save-key ,k) `(((key-saved) :slot (,k . ,(techo-id-get state :host))) ((key-save-failed))))
      (`(send-regenerate . ,_) '(((regenerate-ok)) ((regenerate-401))
                                 ((regenerate-refused)) ((regenerate-lost))))
      (`(revoke ,k ,kind . ,_) `((nil) ((revoke-failed ,k ,kind))))
      (`(timer lock) '(((tick lock))))
      (`(timer account) '(((tick account))))
      (`(timer wait-over) '(((wait-over) :waiting nil))))))

(defun techo-id-test--moves (world)
  "Every move from WORLD: ((EVENT NEXT-ENV-BEFORE-STEP) ...).
Commands and a lost lock come at any time; results only for requests
the machine made; a 401 only while the queue runs."
  (let* ((state (car world)) (env (cdr world)) (out (plist-get env :out)) moves)
    (dolist (event `((enable h1 ,@(and (plist-get env :waiting) '(waiting)))
                     (disable) (logout) (rotate) (retry) (repair) (adopt)))
      (push (list event env) moves))
    (dolist (token '(t1 t2))
      (unless (cl-find-if (lambda (r) (memq (cadr r) (list token (techo-id-test--key-of token))))
                          out)
        (push (list `(login ,token) env) moves)))
    (when (techo-id-get state :owner)
      (push (list '(lock-lost) env) moves))
    (dolist (request out)
      (if (eq (car request) 'dispatch)
          (push (list '(http-401) env) moves)
        (dolist (answer (techo-id-test--answers request state env))
          (let ((next (copy-sequence env)))
            (setq next (plist-put next :out (remove request out)))
            (cl-loop for (field value) on (cdr answer) by #'cddr
                     do (setq next (plist-put next field value)))
            (push (list (car answer) next) moves)))))
    (nreverse moves)))

(defun techo-id-test--explore ()
  "Every world reachable from the initial one, and every move.
Return (:worlds :edges :errors); an edge is (WORLD EVENT NEXT EFFECTS),
EVENT nil for a request settled without one."
  (let* ((seen (make-hash-table :test #'equal))
         (todo (techo-id-test--initial))
         edges errors)
    (dolist (first todo) (puthash first t seen))
    (while (and todo (or (<= (hash-table-count seen) techo-id-test-bound)
                         (progn (push (list :unbounded (hash-table-count seen)) errors)
                                nil)))
      (let ((world (pop todo)))
        (dolist (move (techo-id-test--moves world))
          (pcase-let ((`(,event ,env) move))
            (condition-case err
                (let* ((out (if event (techo-id-step (car world) event) (list (car world))))
                       (next (apply #'techo-id-test--world (car out)
                                    (techo-id-test--apply (car out) env (cdr out)))))
                  (push (list world event next (cdr out)) edges)
                  (unless (gethash next seen)
                    (puthash next t seen)
                    (push next todo)))
              (error (push (list (car world) event err) errors)))))))
    (list :worlds (hash-table-keys seen) :edges edges :errors errors)))

(defvar techo-id-test--graph nil
  "The exploration, once computed.")

(defun techo-id-test--graph ()
  "Return the exploration, computing it once."
  (or techo-id-test--graph
      (setq techo-id-test--graph (techo-id-test--explore))))

(defvar techo-id-test--delivered nil
  "The explored moves that delivered an event, once computed.")

(defun techo-id-test--edges ()
  "Every explored move that delivered an event: (WORLD EVENT NEXT EFFECTS)."
  (or techo-id-test--delivered
      (setq techo-id-test--delivered
            (cl-remove-if-not #'cadr (plist-get (techo-id-test--graph) :edges)))))

(defun techo-id-test--worlds ()
  "Every explored world."
  (plist-get (techo-id-test--graph) :worlds))

(defun techo-id-test--phase (state)
  "STATE's phase."
  (techo-id-get state :phase))

(defun techo-id-test--handled-p (state event)
  "Non-nil when EVENT has a row in STATE's phase."
  (gethash (cons (techo-id-get state :phase) (car event)) techo-id--rows))

(defun techo-id-test--violations (predicate)
  "Explored moves for which PREDICATE, called with STATE EVENT NEXT EFFECTS
and the worlds before and after, is nil."
  (cl-loop for (world event next effects) in (techo-id-test--edges)
           unless (funcall predicate (car world) event (car next) effects world next)
           collect (list (techo-id-test--phase (car world)) event
                         (techo-id-test--phase (car next)) effects)))

(defun techo-id-test--run (events &optional state)
  "Step EVENTS from STATE, or the initial state; return (FINAL . EFFECTS)."
  (let ((now (or state (techo-id-state)))
        effects)
    (dolist (event events)
      (let ((out (techo-id-step now event)))
        (setq now (car out)
              effects (append effects (cdr out)))))
    (cons now effects)))

(defconst techo-id-test-signed-in
  '((enable h1) (marker a) (lock-acquired) (store-opened) (key-found k0 h1) (account a))
  "From off to signed in, in the scope of account `a', with key `k0'.")

(defun techo-id-test--signed-in ()
  "The state after `techo-id-test-signed-in'."
  (car (techo-id-test--run techo-id-test-signed-in)))

(defun techo-id-test--signed-out ()
  "Owner of `a''s scope, host `h1', with no key."
  (car (techo-id-test--run '((enable h1) (marker a) (lock-acquired) (store-opened)
                             (key-missing)))))

(defun techo-id-test--named (effects name)
  "The EFFECTS called NAME."
  (cl-remove-if-not (lambda (e) (eq (car e) name)) effects))

;;;; The table is total

(ert-deftest techo-id-every-pair-handled-or-ignored ()
  "Each phase either has a row for an event or ignores it, never both."
  (let (missing doubled)
    (dolist (phase techo-id-phases)
      (dolist (event techo-id-events)
        (let ((row (gethash (cons phase event) techo-id--rows))
              (ignored (memq event (alist-get phase techo-id-ignored))))
          (unless (or row ignored) (push (list phase event) missing))
          (when (and row ignored) (push (list phase event) doubled)))))
    (should (equal nil missing))
    (should (equal nil doubled))
    (should (equal (techo-id-test--sort (mapcar #'car techo-id-ignored))
                   (techo-id-test--sort techo-id-phases)))))

(ert-deftest techo-id-exploration-closes ()
  "The exploration closes, every phase is reached, every event delivered."
  (should (equal nil (plist-get (techo-id-test--graph) :errors)))
  (should (equal (techo-id-test--sort techo-id-phases)
                 (techo-id-test--sort (mapcar (lambda (w) (techo-id-test--phase (car w)))
                                              (techo-id-test--worlds)))))
  (should (equal (techo-id-test--sort techo-id-events)
                 (techo-id-test--sort (mapcar (lambda (e) (car (nth 1 e)))
                                              (techo-id-test--edges))))))

(ert-deftest techo-id-unknown-event-signals ()
  "An event outside the alphabet is an error, never silently ignored."
  (should-error (techo-id-step (techo-id-state) '(frobnicate)) :type 'techo-id-unhandled)
  (should-error (techo-id-step (techo-id-state :phase 'signed-in) '(frobnicate))
                :type 'techo-id-unhandled))

(ert-deftest techo-id-ignored-events-change-nothing ()
  "An ignored event leaves the state as it was and does nothing."
  (dolist (phase techo-id-phases)
    (let ((state (techo-id-state :phase phase)))
      (dolist (event (alist-get phase techo-id-ignored))
        (should (equal (techo-id-step state (list event)) (list state)))))))

(ert-deftest techo-id-step-is-pure ()
  "Stepping never changes the state it was given."
  (dolist (world (techo-id-test--worlds))
    (let* ((state (car world)) (before (copy-tree state)))
      (dolist (move (techo-id-test--moves world))
        (when (car move) (techo-id-step state (car move))))
      (should (equal before state)))))

(ert-deftest techo-id-effects-are-named ()
  "Every effect is in the vocabulary and names what it needs."
  (should (equal nil (techo-id-test--violations
                      (lambda (_state _event _next effects &rest _)
                        (cl-every
                         (lambda (effect)
                           (let ((name (car effect)) (arg (cadr effect)))
                             (and (memq name techo-id-effects)
                                  (or (not (eq name 'tell)) (assq arg techo-id-messages))
                                  (or (not (eq name 'retry-later))
                                      (memq arg '(lock account wait-over)))
                                  (or (not (memq name '(save-key forget-key drop-key revoke
                                                                 record-pending record-rotation
                                                                 send-regenerate)))
                                      (memq arg '(k0 k1 k2)))
                                  (or (not (memq name '(acquire-lock open-store bind-tree)))
                                      (memq arg '(a b)))
                                  (or (not (eq name 'revoke)) (memq (nth 2 effect) '(own foreign))))))
                         effects)))))
  (dolist (code techo-id-login-codes)
    (should (assq code techo-id-messages))))

;;;; Safety

(ert-deftest techo-id-dispatch-needs-owner-and-account ()
  "The queue runs only signed in, holding the lock, with the scope's account."
  (dolist (world (techo-id-test--worlds))
    (let ((state (car world)))
      (when (eq (techo-id-test--phase state) 'signed-in)
        (should (techo-id-get state :owner))
        (should (techo-id-get state :scope))
        (should (techo-id-get state :key))
        (should (equal (techo-id-get state :verified) (techo-id-get state :scope))))))
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (and (or (not (assq 'dispatch effects))
                                 (eq (techo-id-test--phase next) 'signed-in))
                             (or (eq (techo-id-test--phase state) 'signed-in)
                                 (not (eq (techo-id-test--phase next) 'signed-in))
                                 (equal (car (last effects)) `(dispatch ,(techo-id-get next :host))))))))))

(ert-deftest techo-id-phases-agree-with-the-lock ()
  "Phases with a store hold the lock; phases without one do not."
  (dolist (world (techo-id-test--worlds))
    (let* ((state (car world)) (phase (techo-id-test--phase state)))
      (when (memq phase '(signed-out verifying signed-in rotating))
        (should (techo-id-get state :owner))
        (should (techo-id-get state :scope)))
      (when (memq phase '(disabled no-scope marker-invalid failed not-owner tree-conflict))
        (should-not (techo-id-get state :owner)))
      (when (memq phase '(not-owner tree-conflict))
        (should (techo-id-get state :scope)))
      (when (techo-id-get state :key)
        (should (memq phase '(verifying signed-in rotating)))))))

(ert-deftest techo-id-leaving-signed-in-stops-dispatch ()
  "Every way out of signed-in stops the queue first."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (or (not (eq (techo-id-test--phase state) 'signed-in))
                            (eq (techo-id-test--phase next) 'signed-in)
                            (equal (car effects) '(stop-dispatch))))))))

(ert-deftest techo-id-persistent-effects-need-the-lock ()
  "Nothing is written to the store, the tree or auth-source without the lock."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (let ((writes (cl-remove-if-not
                                       (lambda (e) (memq (car e) techo-id-persistent))
                                       effects))
                              (release (cl-position '(release-lock) effects :test #'equal)))
                          (or (null writes)
                              (and (or (techo-id-get state :owner) (techo-id-get next :owner))
                                   (or (null release)
                                       (cl-every (lambda (w) (< (cl-position w effects :test #'equal)
                                                                release))
                                                 writes))))))))))

(ert-deftest techo-id-requests-go-to-the-key-host ()
  "Every request goes to the configured host, and none on the way into or out of off."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (cl-every (lambda (e)
                                    (or (not (memq (car e) techo-id-network))
                                        (and (equal (car (last e)) (techo-id-get state :host))
                                             (not (eq (techo-id-test--phase state) 'disabled))
                                             (not (eq (techo-id-test--phase next) 'disabled)))))
                                  effects))))))

(ert-deftest techo-id-login-only-on-command ()
  "A login is sent only for the login command, never while a 429's wait runs."
  (should (equal nil (techo-id-test--violations
                      (lambda (state event _next effects world _next-world)
                        (or (not (assq 'post-login effects))
                            (and (eq (car event) 'login)
                                 (not (techo-id-get state :wait))
                                 (not (plist-get (cdr world) :waiting)))))))))

(ert-deftest techo-id-keys-are-saved-for-the-scope-only ()
  "A key is stored only for the scope's account, under the lock, and a
fresh key is recorded for revoking before its secret is stored."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (let ((save (car (techo-id-test--named effects 'save-key))))
                          (or (null save)
                              (and (techo-id-get next :owner)
                                   (techo-id-get next :scope)
                                   (equal (techo-id-get next :verified) (techo-id-get next :scope))
                                   (or (equal (cadr save) (techo-id-get state :key))
                                       (< (or (cl-position `(record-pending ,(cadr save)) effects
                                                           :test #'equal)
                                              most-positive-fixnum)
                                          (cl-position save effects :test #'equal)))))))))))

(ert-deftest techo-id-every-login-answer-is-settled ()
  "A key a login made is kept, revoked with itself, or named to the user."
  (should (equal nil (techo-id-test--violations
                      (lambda (_state event next effects &rest _)
                        (or (not (eq (car event) 'login-ok))
                            (let ((key (nth 2 event)))
                              (or (equal (techo-id-get next :new-key) key)
                                  (member `(revoke ,key foreign ,(nth 3 event)) effects)
                                  (member `(tell orphan-key ,key) effects))))))))
  (let ((out (techo-id-test--run '((login t1) (login-refused t1 lost) (login t2)
                                   (login-ok t1 k1 h1) (login-ok t2 k2 h1))
                                 (techo-id-test--signed-out))))
    (should (equal (techo-id-get (car out) :new-key) 'k2))
    (should (member '(revoke k1 foreign h1) (cdr out))))
  (let ((out (techo-id-test--run '((login t1) (disable) (login-ok t1 k1 h1))
                                 (techo-id-test--signed-out))))
    (should (member '(tell orphan-key k1) (cdr out)))
    (should-not (techo-id-test--named (cdr out) 'revoke)))
  (let ((out (techo-id-test--run '((login t1) (disable) (enable h2) (marker-none)
                                   (login-ok t1 k1 h1))
                                 (techo-id-test--signed-out))))
    (should (member '(tell orphan-key k1) (cdr out)))
    (should-not (techo-id-test--named (cdr out) 'revoke)))
  (let ((out (techo-id-test--run '((login t1) (disable) (enable h1) (marker-none) (login t2)
                                   (login-refused t1 credentials))
                                 (techo-id-test--signed-out))))
    (should (eq (techo-id-test--phase (car out)) 'logging-in))
    (should (equal (techo-id-get (car out) :login) 't2))
    (should-not (member '(tell credentials) (cdr out)))))

(ert-deftest techo-id-abandoned-keys-are-revoked-or-told ()
  "A fresh key the login does not keep is revoked, left for revoking, or named."
  (should (equal nil (techo-id-test--violations
                      (lambda (state event next effects &rest _)
                        (let ((key (techo-id-get state :new-key)))
                          (or (null key)
                              (equal (techo-id-get next :new-key) key)
                              (equal (techo-id-get next :key) key)
                              (eq (car event) 'account-401)
                              (cl-find-if (lambda (e) (and (eq (car e) 'revoke) (equal (cadr e) key)))
                                          effects)
                              (member `(record-pending ,key) effects)
                              (member `(tell orphan-key ,key) effects)))))))
  (should (equal nil (techo-id-test--violations
                      (lambda (_state event _next effects &rest _)
                        (or (not (equal event '(revoke-failed k1 foreign)))
                            (member '(tell orphan-key k1) effects)))))))

(defun techo-id-test--known-own-p (state key)
  "Non-nil when STATE knows KEY is its scope's: the stored key, or a
fresh one whose account answered as the scope's."
  (and key (techo-id-get state :scope)
       (or (equal key (techo-id-get state :key))
           (and (equal key (techo-id-get state :new-key))
                (equal (techo-id-get state :verified) (techo-id-get state :scope))))))

(ert-deftest techo-id-pending-holds-only-this-accounts-keys ()
  "Only a key known to be the scope's is left for the next key to revoke."
  (should (equal nil (techo-id-test--violations
                      (lambda (state event next effects &rest _)
                        (cl-every (lambda (e)
                                    (or (not (eq (car e) 'record-pending))
                                        (techo-id-test--known-own-p state (cadr e))
                                        (techo-id-test--known-own-p next (cadr e))
                                        (equal event `(revoke-failed ,(cadr e) own))
                                        (equal (car event) 'key-found)))
                                  effects)))))
  (let ((out (techo-id-test--run '((login t1) (login-ok t1 k1 h1) (account b)
                                   (revoke-failed k1 foreign))
                                 (techo-id-test--signed-out))))
    (should-not (techo-id-test--named (cdr out) 'record-pending))
    (should (member '(tell orphan-key k1) (cdr out)))))

(ert-deftest techo-id-dropped-keys-are-forgotten ()
  "Whenever the machine lets go of its key, the shell drops the secret."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (let ((key (techo-id-get state :key)))
                          (or (null key)
                              (equal (techo-id-get next :key) key)
                              (member `(forget-key ,key) effects))))))))

(ert-deftest techo-id-a-refused-key-is-never-sent-again ()
  "After a 401 a key leaves the store, so no later start reads it again."
  (should (equal nil (techo-id-test--violations
                      (lambda (state event _next _effects _world next-world)
                        (or (not (memq (car event) '(http-401 account-401 regenerate-401)))
                            (eq (techo-id-test--phase state) 'logging-in)
                            (not (equal (car (plist-get (cdr next-world) :slot))
                                        (techo-id-get state :key))))))))
  (let ((out (techo-id-step (techo-id-test--signed-in) '(http-401))))
    (should (member '(drop-key k0) (cdr out)))
    (should (member '(record-pending k0) (cdr out)))))

(ert-deftest techo-id-a-wait-survives-a-restart ()
  "A 429's wait is recorded outside the scope and read back at enable."
  (let ((out (techo-id-test--run '((login t1) (login-refused t1 rate-limited))
                                 (techo-id-test--signed-out))))
    (should (member '(record-wait) (cdr out)))
    (should (techo-id-get (car out) :wait)))
  (let ((again (techo-id-test--run '((enable h1 waiting) (marker-none) (login t2)))))
    (should (member '(tell wait) (cdr again)))
    (should-not (techo-id-test--named (cdr again) 'post-login))))

(ert-deftest techo-id-no-wait-without-a-request ()
  "A phase that waits for an answer always has the request out."
  (let ((wanted techo-id-test-wanted)
        bad)
    (dolist (world (techo-id-test--worlds))
      (let* ((state (car world))
             (need (cadr (assq (techo-id-get state :stage)
                               (cdr (assq (techo-id-test--phase state) wanted)))))
             (out (plist-get (cdr world) :out)))
        (when (and need
                   (not (cl-find-if (lambda (r)
                                      (or (and (eq (car r) need)
                                               (or (not (eq need 'post-login))
                                                   (equal (cadr r) (techo-id-get state :login))))
                                          (and (eq need 'get-account) (equal r '(timer account)))))
                                    out)))
          (push (list (techo-id-test--phase state) (techo-id-get state :stage) out) bad))))
    (should (equal nil bad))))

(ert-deftest techo-id-waiting-ends-by-answers-alone ()
  "From a phase that waits, answers and timers alone lead to rest."
  (let ((next (make-hash-table :test #'equal))
        (waiting '(starting verifying logging-in rotating))
        bad)
    (dolist (edge (plist-get (techo-id-test--graph) :edges))
      (pcase-let ((`(,world ,event ,to ,_) edge))
        (when (or (null event)
                  (not (memq (car event) '(enable disable retry login logout rotate repair
                                                  adopt lock-lost))))
          (push to (gethash world next)))))
    (dolist (world (techo-id-test--worlds))
      (when (memq (techo-id-test--phase (car world)) waiting)
        (let ((seen (make-hash-table :test #'equal)) (todo (list world)) found)
          (puthash world t seen)
          (while (and todo (not found))
            (let ((w (pop todo)))
              (if (not (memq (techo-id-test--phase (car w)) waiting))
                  (setq found t)
                (dolist (n (gethash w next))
                  (unless (gethash n seen) (puthash n t seen) (push n todo))))))
          (unless found (push (car world) bad)))))
    (should (equal nil bad))))

(ert-deftest techo-id-every-state-has-a-way-out ()
  "From every reachable world, both signed-in and disabled can be reached."
  (let ((back (make-hash-table :test #'equal)))
    (dolist (edge (plist-get (techo-id-test--graph) :edges))
      (push (car edge) (gethash (nth 2 edge) back)))
    (dolist (goal '(signed-in disabled))
      (let ((reached (make-hash-table :test #'equal))
            (todo (cl-remove-if-not (lambda (w) (eq (techo-id-test--phase (car w)) goal))
                                    (techo-id-test--worlds))))
        (dolist (w todo) (puthash w t reached))
        (while todo
          (dolist (before (gethash (pop todo) back))
            (unless (gethash before reached)
              (puthash before t reached)
              (push before todo))))
        (should (equal nil (cl-loop for w in (techo-id-test--worlds)
                                    unless (gethash w reached)
                                    collect (list goal (car w)))))))))

(ert-deftest techo-id-disable-from-every-phase ()
  "Disable ends every phase, frees a held lock, fences old answers, sends nothing."
  (should (equal nil (techo-id-test--violations
                      (lambda (state event next effects &rest _)
                        (or (not (eq (car event) 'disable))
                            (eq (techo-id-test--phase state) 'disabled)
                            (and (equal next (techo-id-state))
                                 (member '(new-session) effects)
                                 (eq (and (member '(release-lock) effects) t)
                                     (and (techo-id-get state :owner) t))
                                 (not (cl-find-if (lambda (e) (memq (car e) techo-id-network))
                                                  effects)))))))))

(ert-deftest techo-id-rotation-record-is-cleared ()
  "The rotation record is made before the regenerate, and cleared on every
way to signed-in and with every dropped key."
  (should (equal nil (techo-id-test--violations
                      (lambda (state _event next effects &rest _)
                        (and (or (not (assq 'send-regenerate effects))
                                 (< (cl-position 'record-rotation (mapcar #'car effects))
                                    (cl-position 'send-regenerate (mapcar #'car effects))))
                             (or (eq (techo-id-test--phase state) 'signed-in)
                                 (not (eq (techo-id-test--phase next) 'signed-in))
                                 (member '(clear-rotation) effects))
                             (or (not (assq 'drop-key effects))
                                 (member '(clear-rotation) effects))))))))

;;;; The paths of the design

(ert-deftest techo-id-first-login-binds-the-tree ()
  "A first login takes the lock, binds the tree, records then stores the key."
  (let* ((out (techo-id-test--run '((enable h1) (marker-none) (login t1) (login-ok t1 k1 h1)
                                    (account a) (lock-acquired) (store-opened) (bound) (key-saved))))
         (effects (cdr out))
         (at (mapcar (lambda (effect) (cl-position effect effects :test #'equal))
                     '((post-login t1 h1) (acquire-lock a) (open-store a) (bind-tree a)
                       (record-pending k1) (save-key k1) (dispatch h1)))))
    (should (eq (techo-id-test--phase (car out)) 'signed-in))
    (should (equal (techo-id-get (car out) :scope) 'a))
    (should (equal (techo-id-get (car out) :key) 'k1))
    (should (cl-every #'numberp at))
    (should (equal at (sort (copy-sequence at) #'<)))))

(ert-deftest techo-id-first-login-meets-an-owner ()
  "A first login whose scope or tree another Emacs owns revokes its key, writes nothing."
  (let ((out (techo-id-test--run '((enable h1) (marker-none) (login t1) (login-ok t1 k1 h1)
                                   (account a) (lock-refused)))))
    (should (eq (techo-id-test--phase (car out)) 'no-scope))
    (should (member '(revoke k1 foreign h1) (cdr out)))
    (should-not (cl-some (lambda (e) (memq (car e) techo-id-persistent)) (cdr out)))))

(ert-deftest techo-id-bind-refused-starts-again ()
  "A tree bound to another account meanwhile frees the lock and starts again."
  (let ((out (techo-id-test--run '((enable h1) (marker-none) (login t1) (login-ok t1 k1 h1)
                                   (account a) (lock-acquired) (store-opened) (bind-refused)))))
    (should (eq (techo-id-test--phase (car out)) 'starting))
    (should-not (techo-id-get (car out) :owner))
    (should (equal (last (cdr out) 4) '((record-pending k1) (release-lock)
                                       (tell tree-bound-elsewhere) (read-marker))))))

(ert-deftest techo-id-failures-have-a-way-out ()
  "Each failure to read, lock, open or bind rests in a phase that retry leaves."
  (dolist (path '(((enable h1) (marker-failed))
                  ((enable h1) (marker a) (lock-failed))
                  ((enable h1) (marker a) (lock-acquired) (store-failed))
                  ((enable h1) (marker-none) (login t1) (login-ok t1 k1 h1) (account a)
                   (lock-acquired) (store-opened) (bind-failed))))
    (let ((out (techo-id-test--run path)))
      (should (eq (techo-id-test--phase (car out)) 'failed))
      (should-not (techo-id-get (car out) :owner))
      (should (equal (cdr (techo-id-step (car out) '(retry))) '((read-marker))))))
  (let ((out (techo-id-test--run '((enable h1) (marker a) (lock-acquired) (store-opened) (key-failed)))))
    (should (eq (techo-id-test--phase (car out)) 'signed-out))
    (should (equal (cdr (techo-id-step (car out) '(retry))) '((read-key))))))

(ert-deftest techo-id-marker-invalid-and-repair ()
  "An unreadable marker waits for the user's repair, which sets it aside."
  (let ((out (techo-id-test--run '((enable h1) (marker-invalid)))))
    (should (eq (techo-id-test--phase (car out)) 'marker-invalid))
    (should (equal (cdr (techo-id-step (car out) '(login t1))) '((tell marker-invalid))))
    (should (equal (cdr (techo-id-step (car out) '(repair))) '((set-marker-aside) (read-marker))))))

(ert-deftest techo-id-tree-conflict-and-adopt ()
  "An account syncing another tree here is refused until the user adopts this one."
  (let ((out (techo-id-test--run '((enable h1) (marker a) (lock-acquired) (store-other-tree)))))
    (should (eq (techo-id-test--phase (car out)) 'tree-conflict))
    (should (member '(release-lock) (cdr out)))
    (let ((adopt (techo-id-test--run '((adopt) (marker a) (lock-acquired)) (car out))))
      (should (member '(open-store a adopt) (cdr adopt))))))

(ert-deftest techo-id-new-address-keeps-the-scope ()
  "A key stored for another host is never sent; the next login's key revokes it."
  (let ((start (techo-id-test--run '((enable h2) (marker a) (lock-acquired) (store-opened)
                                     (key-found k0 h1)))))
    (should (eq (techo-id-test--phase (car start)) 'signed-out))
    (should (member '(record-pending k0) (cdr start)))
    (should (member '(drop-key k0) (cdr start)))
    (should-not (techo-id-test--named (cdr start) 'get-account))
    (let ((relogin (techo-id-test--run '((login t1) (login-ok t1 k1 h2) (account a) (key-saved))
                                       (car start))))
      (should (eq (techo-id-test--phase (car relogin)) 'signed-in))
      (should (equal (techo-id-get (car relogin) :scope) 'a))
      (should (member '(revoke-pending h2) (cdr relogin))))))

(ert-deftest techo-id-offline-start ()
  "Offline at start: local work goes on, nothing is sent until the account answers."
  (let* ((start (techo-id-test--run '((enable h1) (marker a) (lock-acquired) (store-opened)
                                      (key-found k0 h1) (account-lost))))
         (state (car start)))
    (should (eq (techo-id-test--phase state) 'verifying))
    (should (member '(retry-later account) (cdr start)))
    (should-not (assq 'dispatch (cdr start)))
    (should (equal (cdr (techo-id-step state '(tick account))) '((get-account h1))))
    (should (eq (techo-id-test--phase (car (techo-id-step state '(account a)))) 'signed-in))))

(ert-deftest techo-id-other-account-is-refused ()
  "A key or a login for another account sends nothing and is not kept."
  (let ((start (techo-id-test--run (append (butlast techo-id-test-signed-in) '((account b))))))
    (should (eq (techo-id-test--phase (car start)) 'signed-out))
    (should (member '(drop-key k0) (cdr start)))
    (should-not (assq 'dispatch (cdr start))))
  (let ((relogin (techo-id-test--run '((login t1) (login-ok t1 k1 h1) (account b))
                                     (techo-id-test--signed-out))))
    (should (eq (techo-id-test--phase (car relogin)) 'signed-out))
    (should (member '(revoke k1 foreign h1) (cdr relogin)))
    (should-not (assq 'save-key (cdr relogin)))))

(ert-deftest techo-id-password-reset ()
  "Every key revoked: 401, then the old password fails, then a login resumes."
  (let ((out (techo-id-test--run '((http-401) (login t1) (login-refused t1 credentials)
                                   (login t2) (login-ok t2 k2 h1) (account a) (key-saved))
                                 (techo-id-test--signed-in))))
    (should (eq (techo-id-test--phase (car out)) 'signed-in))
    (should (member '(tell credentials) (cdr out)))
    (should (member '(record-pending k0) (cdr out)))))

(ert-deftest techo-id-key-cap ()
  "At 100 keys the login goes back and says how to get out."
  (let ((out (techo-id-test--run '((login t1) (login-refused t1 key-cap)) (techo-id-test--signed-out))))
    (should (eq (techo-id-test--phase (car out)) 'signed-out))
    (should (equal (cdr out) '((post-login t1 h1) (tell key-cap))))
    (should-not (techo-id-get (car out) :wait)))
  (let ((out (techo-id-test--run '((enable h1) (marker-none) (login t1) (login-refused t1 key-cap)))))
    (should (eq (techo-id-test--phase (car out)) 'no-scope))))

(ert-deftest techo-id-logout ()
  "Logout revokes the key with itself and drops it; a failed revoke is left pending."
  (let ((out (techo-id-step (techo-id-test--signed-in) '(logout))))
    (should (eq (techo-id-test--phase (car out)) 'signed-out))
    (should (equal (cdr out) '((stop-dispatch) (revoke k0 own h1) (forget-key k0) (drop-key k0)
                               (clear-rotation) (tell signed-out))))
    (should (equal (cdr (techo-id-step (car out) '(revoke-failed k0 own)))
                   '((record-pending k0))))))

(ert-deftest techo-id-rotation-reply-lost ()
  "A lost regenerate answer: try the old secret once; right either way."
  (let ((rotating (car (techo-id-test--run '((rotate) (regenerate-lost))
                                           (techo-id-test--signed-in)))))
    (let ((works (techo-id-step rotating '(account a))))
      (should (eq (techo-id-test--phase (car works)) 'signed-in))
      (should (member '(tell rotation-not-applied) (cdr works))))
    (let ((dead (techo-id-step rotating '(account-401))))
      (should (eq (techo-id-test--phase (car dead)) 'signed-out))
      (should (member '(record-pending k0) (cdr dead)))
      (should (member '(tell key-lost) (cdr dead))))
    (should (equal (techo-id-step rotating '(http-401)) (list rotating)))))

(ert-deftest techo-id-rotation-answered ()
  "A regenerate answer stores the new secret; signed in whether or not it is saved."
  (let ((rotated (car (techo-id-test--run '((rotate) (regenerate-ok))
                                          (techo-id-test--signed-in)))))
    (should (member '(tell rotated) (cdr (techo-id-step rotated '(key-saved)))))
    (should (member '(tell key-not-saved) (cdr (techo-id-step rotated '(key-save-failed)))))
    (should (eq (techo-id-test--phase (car (techo-id-step rotated '(key-save-failed))))
                'signed-in)))
  (let ((out (techo-id-test--run '((rotate) (regenerate-401)) (techo-id-test--signed-in))))
    (should (eq (techo-id-test--phase (car out)) 'signed-out))
    (should (member '(record-pending k0) (cdr out))))
  (let ((out (techo-id-test--run '((rotate) (regenerate-refused)) (techo-id-test--signed-in))))
    (should (member '(clear-rotation) (cdr out)))))

(ert-deftest techo-id-unsaved-login-key-is-revoked ()
  "A key auth-source cannot store is revoked, and the login refused."
  (let ((out (techo-id-test--run '((login t1) (login-ok t1 k1 h1) (account a) (key-save-failed))
                                 (techo-id-test--signed-out))))
    (should (eq (techo-id-test--phase (car out)) 'signed-out))
    (should (member '(revoke k1 own h1) (cdr out)))
    (should (member '(tell key-not-saved) (cdr out)))
    (should-not (assq 'dispatch (cdr out)))))

(ert-deftest techo-id-not-owner-retries-quietly ()
  "A second Emacs edits only; the timer takes a free lock without asking for the key."
  (let* ((out (techo-id-test--run '((enable h1) (marker a) (lock-refused))))
         (state (car out)))
    (should (eq (techo-id-test--phase state) 'not-owner))
    (should (member '(retry-later lock) (cdr out)))
    (should (equal (cdr (techo-id-step state '(login t1))) '((tell owner-elsewhere))))
    (let ((timer (techo-id-test--run '((tick lock) (marker a) (lock-acquired) (store-opened)) state)))
      (should (eq (techo-id-test--phase (car timer)) 'signed-out))
      (should-not (techo-id-test--named (cdr timer) 'read-key))
      (should (member '(tell owner-now) (cdr timer)))
      (should (equal (cdr (techo-id-step (car timer) '(retry))) '((read-key)))))
    (let ((user (techo-id-test--run '((retry) (marker a) (lock-acquired) (store-opened)) state)))
      (should (member '(read-key) (cdr user))))))

(ert-deftest techo-id-lock-lost-stops-everything ()
  "A lost lock stops the owner at once and writes nothing more."
  (let ((out (techo-id-step (techo-id-test--signed-in) '(lock-lost))))
    (should (equal (car out) (techo-id-state)))
    (should (equal (cdr out) '((stop-dispatch) (new-session) (forget-key k0) (release-lock)
                               (tell lock-lost)))))
  (should (equal nil (techo-id-test--violations
                      (lambda (state event next effects &rest _)
                        (or (not (eq (car event) 'lock-lost))
                            (not (techo-id-get state :owner))
                            (and (equal next (techo-id-state))
                                 (member '(release-lock) effects)
                                 (not (cl-some (lambda (e) (memq (car e) techo-id-persistent))
                                               effects)))))))))

;;;; The document

(defun techo-id-test--doc-rows (header)
  "The cells of each row of identity.md's table whose header is HEADER."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "identity.md" techo-id-test--dir))
    (goto-char (point-min))
    (unless (search-forward header nil t) (error "No table %S" header))
    (forward-line 2)
    (let (rows)
      (while (looking-at "|")
        (push (mapcar #'string-trim
                      (butlast (cdr (split-string (buffer-substring (point) (line-end-position))
                                                  "|"))))
              rows)
        (forward-line 1))
      (nreverse rows))))

(defun techo-id-test--names (cell)
  "The backticked names in CELL, as symbols."
  (let (names (start 0))
    (while (string-match "`\\([a-z0-9-]+\\)`" cell start)
      (push (intern (match-string 1 cell)) names)
      (setq start (match-end 0)))
    (nreverse names)))

(defun techo-id-test--machine-table ()
  "From the exploration: (PHASE . EVENT) to (NEXT-PHASES . EFFECT-NAMES)."
  (let ((table (make-hash-table :test #'equal)))
    (dolist (edge (techo-id-test--edges))
      (pcase-let ((`(,world ,event ,next ,effects) edge))
        (when (techo-id-test--handled-p (car world) event)
          (let* ((pair (cons (techo-id-test--phase (car world)) (car event)))
                 (old (gethash pair table)))
            (puthash pair (cons (cons (techo-id-test--phase (car next)) (car old))
                                (append (mapcar #'car effects) (cdr old)))
                     table)))))
    table))

(ert-deftest techo-id-doc-table-matches ()
  "identity.md's transition table is the machine's: next phases and effects."
  (let ((doc (make-hash-table :test #'equal))
        (machine (techo-id-test--machine-table))
        doubled differ)
    (dolist (row (techo-id-test--doc-rows "| In | Event | What happens | Next |"))
      (let ((nexts (techo-id-test--names (nth 3 row)))
            (effects (cl-remove-if-not (lambda (n) (memq n techo-id-effects))
                                       (techo-id-test--names (nth 2 row)))))
        (dolist (phase (techo-id-test--names (nth 0 row)))
          (dolist (event (techo-id-test--names (nth 1 row)))
            (when (gethash (cons phase event) doc) (push (list phase event) doubled))
            (puthash (cons phase event)
                     (cons (techo-id-test--sort (if (string-match-p "same" (nth 3 row))
                                                    (cons phase nexts)
                                                  nexts))
                           (techo-id-test--sort effects))
                     doc)))))
    (should (equal nil doubled))
    (maphash (lambda (pair value)
               (let ((want (cons (techo-id-test--sort (car value))
                                 (techo-id-test--sort (cdr value)))))
                 (unless (equal want (gethash pair doc))
                   (push (list pair :machine want :doc (gethash pair doc)) differ))))
             machine)
    (maphash (lambda (pair value)
               (unless (gethash pair machine) (push (list pair :doc-only value) differ)))
             doc)
    (should (equal nil differ)))
  (let ((ignored (mapcar (lambda (row)
                           (cons (car (techo-id-test--names (nth 0 row)))
                                 (techo-id-test--sort (techo-id-test--names (nth 1 row)))))
                         (techo-id-test--doc-rows "| Phase | Ignored events |"))))
    (should (equal (techo-id-test--sort (mapcar #'car ignored))
                   (techo-id-test--sort techo-id-phases)))
    (dolist (entry techo-id-ignored)
      (should (equal (cons (car entry) (techo-id-test--sort (cdr entry)))
                     (assq (car entry) ignored))))))

(ert-deftest techo-id-doc-phase-table-matches ()
  "identity.md's phase table: what each phase sends, and whether it holds the lock."
  (let ((sends (make-hash-table)) (owner (make-hash-table)) differ)
    (dolist (edge (techo-id-test--edges))
      (let ((phase (techo-id-test--phase (car (car edge)))))
        (dolist (e (nth 3 edge))
          (when (memq (car e) techo-id-network)
            (push (car e) (gethash phase sends))))))
    (dolist (world (techo-id-test--worlds))
      (push (and (techo-id-get (car world) :owner) t)
            (gethash (techo-id-test--phase (car world)) owner)))
    (dolist (row (techo-id-test--doc-rows "| Phase | What it is | Sends | Lock |"))
      (let* ((phase (car (techo-id-test--names (nth 0 row))))
             (values (delete-dups (copy-sequence (gethash phase owner))))
             (lock (cond ((equal values '(t)) "yes") ((equal values '(nil)) "no") (t "either"))))
        (unless (equal (techo-id-test--sort (techo-id-test--names (nth 2 row)))
                       (techo-id-test--sort (gethash phase sends)))
          (push (list phase :sends (techo-id-test--sort (gethash phase sends))) differ))
        (unless (equal (nth 3 row) lock)
          (push (list phase :lock lock) differ))))
    (should (equal nil differ))
    (should (= (length (techo-id-test--doc-rows "| Phase | What it is | Sends | Lock |"))
               (length techo-id-phases)))))

;;;; The shell

(defmacro techo-id-test--in-dir (var &rest body)
  "Run BODY with VAR a fresh temporary directory, removed after."
  (declare (indent 1))
  `(let ((,var (file-name-as-directory (make-temp-file "techo-id-" t))))
     (unwind-protect (progn ,@body)
       (delete-directory ,var t))))

(defconst techo-id-test-a "0193a5c0-7b1e-7000-8000-00000000000a")
(defconst techo-id-test-b "0193a5c0-7b1e-7000-8000-00000000000b")

(ert-deftest techo-id-account-id-form ()
  "Only a UUID is an account ID, and only one is ever made into a path."
  (should (techo-shell-account-id-p techo-id-test-a))
  (should (techo-shell-account-id-p (upcase techo-id-test-a)))
  (dolist (bad (list "" "../../org/techo" (concat techo-id-test-a "\n") (concat " " techo-id-test-a)
                     "0193a5c0-7b1e-7000-8000-00000000000" "0193a5c0/7b1e-7000-8000-00000000000a"
                     nil 42))
    (should-not (techo-shell-account-id-p bad))))

(ert-deftest techo-id-marker-is-read-strictly ()
  "A marker is one account ID and a newline; anything else is invalid."
  (techo-id-test--in-dir tree
    (should (equal (techo-shell-read-marker tree) '(marker-none)))
    (let ((file (expand-file-name ".techo-account" tree)))
      (dolist (text (list "" "../../../org/techo\n" techo-id-test-a (concat techo-id-test-a "\nx\n")))
        (write-region text nil file nil 'silent)
        (should (equal (techo-shell-read-marker tree) '(marker-invalid))))
      (write-region (concat techo-id-test-a "\n") nil file nil 'silent)
      (should (equal (techo-shell-read-marker tree) (list 'marker techo-id-test-a))))))

(ert-deftest techo-id-marker-binds-once ()
  "The marker is linked into place once; a second account is refused by name."
  (techo-id-test--in-dir tree
    (make-symbolic-link "someone@elsewhere.example.4242:1700000000"
                        (expand-file-name ".#.techo-account" tree))
    (should (equal (techo-shell-bind tree techo-id-test-a) '(bound)))
    (should (equal (techo-shell-bind tree techo-id-test-a) '(bound)))
    (should (equal (techo-shell-bind tree techo-id-test-b) (list 'bind-refused techo-id-test-a)))
    (should (equal (techo-shell-read-marker tree) (list 'marker techo-id-test-a)))
    (should (equal (directory-files tree nil "\\`\\.techo-account")
                   '(".techo-account"))))
  (techo-id-test--in-dir tree
    (write-region "" nil (expand-file-name ".techo-account" tree) nil 'silent)
    (should (equal (techo-shell-bind tree techo-id-test-a) '(bind-failed marker-invalid))))
  (techo-id-test--in-dir root
    (should (eq (car (techo-shell-bind (expand-file-name "missing" root) techo-id-test-a))
                'bind-failed))
    (should (equal (techo-shell-bind root "../x") '(bind-failed account-invalid)))))

(ert-deftest techo-id-data-dir-placement ()
  "The data directory is refused inside or around the tree, remote, or synced."
  (techo-id-test--in-dir home
    (let ((data (expand-file-name ".local/share/techo" home))
          (tree (expand-file-name "org/techo" home)))
      (make-directory data t) (make-directory tree t)
      (should-not (techo-shell-data-dir-refusal data tree))
      (should-not (techo-shell-data-dir-refusal (concat data "/") (concat tree "/")))
      (should (eq (techo-shell-data-dir-refusal (expand-file-name "data" tree) tree) 'in-tree))
      (should (eq (techo-shell-data-dir-refusal (expand-file-name "org/techo/../techo/d" home) tree)
                  'in-tree))
      (should (eq (techo-shell-data-dir-refusal home tree) 'holds-tree))
      (make-symbolic-link tree (expand-file-name "link" home))
      (should (eq (techo-shell-data-dir-refusal (expand-file-name "link/data" home) tree) 'in-tree))
      (should (eq (techo-shell-data-dir-refusal "/ssh:host:/data" tree) 'remote))
      (make-directory (expand-file-name ".stfolder" (expand-file-name ".local" home)))
      (should (eq (techo-shell-data-dir-refusal data tree) 'synced)))))

(ert-deftest techo-id-tree-overlap ()
  "Two scopes' Techo directories may not overlap, either way, by truename."
  (techo-id-test--in-dir root
    (let ((a (expand-file-name "org/techo" root)) (b (expand-file-name "notes" root)))
      (make-directory a t) (make-directory b t)
      (make-symbolic-link a (expand-file-name "alias" root))
      (should-not (techo-shell-tree-overlap a (list b)))
      (should (equal (techo-shell-tree-overlap (expand-file-name "sub" a) (list b a)) a))
      (should (equal (techo-shell-tree-overlap (expand-file-name "org" root) (list a)) a))
      (should (techo-shell-tree-overlap (expand-file-name "alias" root) (list a))))))

(ert-deftest techo-id-version-floor ()
  "Emacs 30.1, built-in SQLite 3.39.3 and Org 9.7, or a refusal naming both versions."
  (should-not (techo-shell-floor-refusal "30.1" "3.39.3" "9.7.11"))
  (should (equal (techo-shell-floor-refusal "29.4" "3.45.1" "9.6.15") '(emacs "29.4" "30.1")))
  (should (equal (condition-case err (techo-shell-floor-refusal "30.2" nil "9.7.11")
                   (error (car err)))
                 '(sqlite nil "3.39.3")))
  (should (equal (techo-shell-floor-refusal "30.2" "3.39.2" "9.7.11") '(sqlite "3.39.2" "3.39.3")))
  (should (equal (techo-shell-floor-refusal "30.2" "3.39.3" "9.6.15") '(org "9.6.15" "9.7"))))

(ert-deftest techo-id-login-outcomes ()
  "Each login answer has one meaning; one that may have made a key is lost."
  (dolist (case '((201 nil ok) (401 "invalid_credentials" credentials) (401 nil lost)
                  (409 "too_many_keys" key-cap) (429 "rate_limited" rate-limited)
                  (503 "unavailable" unavailable) (400 "invalid_request" invalid)
                  (413 nil invalid) (415 nil invalid) (500 "internal" lost) (502 nil lost)
                  (504 "timeout" lost) (nil nil lost)))
    (should (equal (techo-shell-login-outcome (nth 0 case) (nth 1 case)) (nth 2 case)))))

(defmacro techo-id-test--with-netrc (file &rest body)
  "Run BODY with `auth-sources' one fresh netrc FILE, saved without asking."
  (declare (indent 1))
  `(techo-id-test--in-dir dir
     (let* ((,file (expand-file-name "authinfo" dir))
            (auth-sources (list ,file))
            (auth-source-save-behavior t))
       (auth-source-forget-all-cached)
       ,@body)))

(ert-deftest techo-id-key-by-id ()
  "One entry per key: a new key's line never meets an old one."
  (techo-id-test--with-netrc file
    (should (eq (techo-shell-key-save "techo.example" "443" "k1" "techo_one") 'saved))
    (should (eq (techo-shell-key-save "techo.example" "443" "k2" "techo_two") 'saved))
    (should (equal (techo-shell-key-read "techo.example" "443" "k1") "techo_one"))
    (should (equal (techo-shell-key-read "techo.example" "443" "k2") "techo_two"))
    (ignore file)))

(ert-deftest techo-id-key-read-back ()
  "A key counts as stored only when a fresh search returns it."
  (techo-id-test--with-netrc file
    (should (eq (techo-shell-key-save "h" "443" "k1" "techo_old") 'saved))
    (should (equal (techo-shell-key-save "h" "443" "k1" "techo_new") '(not-saved entry-exists)))
    (write-region "" nil (concat file "-ro") nil 'silent)
    (set-file-modes (concat file "-ro") #o400)
    (let ((auth-sources (list (concat file "-ro"))))
      (should (eq (car (techo-shell-key-save "h" "443" "k9" "techo_ro")) 'not-saved)))
    (set-file-modes (concat file "-ro") #o600)))

(ert-deftest techo-id-key-never-logged ()
  "With every auth-source debug on, the secret reaches no message and no cache."
  (techo-id-test--with-netrc file
    (let ((auth-source-debug t)
          (auth-source-do-cache t)
          (secret "techo_SECRET_NEVER_SHOWN")
          (cached nil))
      (with-current-buffer (messages-buffer)
        (let ((inhibit-read-only t)) (erase-buffer)))
      (cl-letf* ((add (symbol-function 'password-cache-add))
                 ((symbol-function 'password-cache-add)
                  (lambda (key value)
                    (when (string-search secret (format "%S" key)) (push key cached))
                    (funcall add key value))))
        (techo-shell-key-save "h" "443" "k3" secret)
        (techo-shell-key-read "h" "443" "k3")
        (techo-shell-key-drop "h" "443" "k3"))
      (should (equal nil cached))
      (should-not (with-current-buffer (messages-buffer) (string-search secret (buffer-string))))
      (let (held)
        (maphash (lambda (k _v) (when (string-search secret (format "%S" k)) (push k held)))
                 password-data)
        (should (equal nil held))))
    (ignore file)))

(ert-deftest techo-id-key-drop-is-truthful ()
  "Netrc cannot delete: the drop says where the line stays."
  (techo-id-test--with-netrc file
    (techo-shell-key-save "h" "443" "k1" "techo_one")
    (should (equal (techo-shell-key-drop "h" "443" "k1") (list 'left file)))
    (should (eq (techo-shell-key-drop "h" "443" "k-none") 'deleted))))

(ert-deftest techo-id-plaintext-target ()
  "Where a new key would be written in the clear, given `auth-sources'."
  (should (equal (techo-shell-plaintext-target '("~/.authinfo" "~/.authinfo.gpg" "~/.netrc"))
                 "~/.authinfo"))
  (should-not (techo-shell-plaintext-target '("~/.authinfo.gpg" "~/.authinfo")))
  (should-not (techo-shell-plaintext-target '("secrets:Login" "~/.authinfo")))
  (should-not (techo-shell-plaintext-target '(default "~/.authinfo")))
  (should-not (techo-shell-plaintext-target '((:source "~/.authinfo.gpg"))))
  (should (equal (techo-shell-plaintext-target '(password-store (:source "~/x"))) "~/x"))
  (should-not (techo-shell-plaintext-target '("~/.emacs.d/secrets.plist"))))

;;;; Speed

;; The exploration walks some hundred thousand moves; interpreted, the
;; suite takes several times longer.  Compile, in memory, every
;; function of the machine, its rows, the shell and this file's helpers.
(mapatoms (lambda (symbol)
            (when (and (fboundp symbol)
                       (string-match-p "\\`techo-\\(?:id\\|shell\\)-" (symbol-name symbol))
                       (not (macrop symbol))
                       (not (byte-code-function-p (symbol-function symbol))))
              (byte-compile symbol))))
(maphash (lambda (pair fn) (puthash pair (byte-compile fn) techo-id--rows)) techo-id--rows)

(provide 'check-identity)

;;; check-identity.el ends here
