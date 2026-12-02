;;; identity-machine.el --- Techo identity and ownership, a pure prototype -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0f of M0: the identity machine of `.plans/identity.md'.
;;
;; `techo-id-step' takes a state and an event and returns the next
;; state and a list of effects, as data.  It does no I/O.  The shell
;; reads the tree's marker, takes the locks, opens the store, talks to
;; the server and to auth-source, runs the effects in order, and feeds
;; each result back as an event.
;;
;; No event or state holds a secret.  Keys are named by their key IDs;
;; the shell keeps a secret beside its ID until the machine saves the
;; key, revokes it, records it for revoking, or forgets it.  Off, the
;; state names no host, so no request can be made to one.
;;
;; Every (phase, event) pair is either a row of the table or listed in
;; `techo-id-ignored'.  An ignored event changes nothing.  A pair that is
;; neither signals `techo-id-unhandled', so a missing row is loud.

;;; Code:

(require 'cl-lib)

(defconst techo-id-phases
  '(disabled starting no-scope marker-invalid failed not-owner tree-conflict
             signed-out verifying signed-in logging-in rotating)
  "Every phase of the identity machine.")

(defconst techo-id-events
  '(enable disable retry login logout rotate repair adopt tick wait-over
           marker-none marker marker-invalid marker-failed
           lock-acquired lock-refused lock-failed
           store-opened store-other-tree store-failed
           key-found key-missing key-failed login-ok login-refused
           account account-401 account-lost bound bind-refused bind-failed
           key-saved key-save-failed
           regenerate-ok regenerate-401 regenerate-refused regenerate-lost
           revoke-failed lock-lost http-401)
  "Every event name.  An event is a list (NAME . ARGS).")

(defconst techo-id-effects
  '(read-marker set-marker-aside acquire-lock release-lock open-store read-key
                get-account post-login save-key forget-key drop-key revoke
                record-pending revoke-pending bind-tree new-session dispatch
                stop-dispatch record-rotation clear-rotation send-regenerate
                retry-later record-wait tell)
  "Every effect name.  An effect is a list (NAME . ARGS).")

(defconst techo-id-persistent
  '(open-store save-key drop-key record-pending bind-tree record-rotation
               clear-rotation)
  "Effects that write the scope's store, its tree or auth-source.
Only the holder of the scope's lock may emit them.")

(defconst techo-id-network
  '(post-login get-account revoke revoke-pending send-regenerate dispatch)
  "Effects that send a request.  Each names the host it goes to, last.")

(defconst techo-id-login-codes
  '(credentials key-cap rate-limited unavailable invalid lost)
  "Why a login made no key: the guide's refusals, and a lost answer.")

(defconst techo-id-messages
  '((disabled . "Techo is off.")
    (busy . "Techo is busy with another step; try again in a moment.")
    (no-scope . "This Techo directory belongs to no account yet: log in.")
    (marker-invalid . "The directory's .techo-account is not an account ID: run techo-repair-marker.")
    (marker-failed . "The directory's .techo-account could not be read: fix it, then techo-retry.")
    (lock-failed . "The lock could not be taken (not busy, an error): fix it, then techo-retry.")
    (store-failed . "The store could not be opened: fix it, then techo-retry.")
    (bind-failed . "The directory could not be bound: fix it, then techo-retry.")
    (failed . "Techo stopped on an error: fix it, then techo-retry.")
    (tree-conflict . "This account syncs another directory on this machine: techo-adopt moves it here.")
    (signed-out . "Signed out: edits are kept and sent after you log in.")
    (owner-elsewhere . "Another Emacs syncs this account or directory; this one only edits.")
    (owner-now . "This Emacs now syncs here: techo-retry reads the key, or log in.")
    (key-unreadable . "The key could not be read from auth-source: techo-retry, or log in.")
    (new-address . "The server's address changed: log in there; the old key will be revoked.")
    (wait . "Too many login tries: wait, then log in again.")
    (signed-in . "Signed in.")
    (already-signed-in . "Already signed in.")
    (wrong-account . "That key or login is another account's; nothing was sent.")
    (rejected . "The server refused the key: log in again.  Edits are kept.")
    (key-not-saved . "The key could not be stored in auth-source.")
    (tree-bound-elsewhere . "This Techo directory now belongs to another account.")
    (lock-lost . "The lock was lost; Techo stopped.  Enable it again.")
    (rotated . "The key's secret was replaced.")
    (rotation-refused . "The server did not replace the key's secret.")
    (rotation-not-applied . "The key's secret was not replaced; the old one works.")
    (key-lost . "The key was replaced but its new secret was lost: log in again.")
    (orphan-key . "A key made for this Emacs may still work: revoke it by its name.")
    (credentials . "Wrong email or password.")
    (key-cap . "The account has 100 keys: revoke one, then log in.")
    (rate-limited . "Too many login tries: wait, then log in again.")
    (unavailable . "The server is busy: log in again in a few seconds.")
    (invalid . "The server refused the login request.")
    (lost . "No answer to the login: a key may have been made; it is revoked if it comes."))
  "What each `tell' effect shows the user.")

(defconst techo-id-fields
  '(:phase :host :scope :owner :verified :key :new-key :login :stage :wait
           :quiet :adopt)
  "The fields of a state, in order.")

(define-error 'techo-id-unhandled "No row and no ignore entry for this event")

(defun techo-id-get (state field)
  "Return FIELD of STATE."
  (plist-get state field))

(defun techo-id--put (state changes)
  "Return a copy of STATE with some fields replaced.
CHANGES is a plist of fields and their new values."
  (let ((out (copy-sequence state)))
    (cl-loop for (field value) on changes by #'cddr
             do (unless (memq field techo-id-fields)
                  (error "No field %s" field))
             (setq out (plist-put out field value)))
    out))

(defun techo-id-state (&rest changes)
  "Return the initial state, every field present.
CHANGES, a plist, gives some fields other values."
  (techo-id--put (cl-loop for field in techo-id-fields
                          append (list field (and (eq field :phase) 'disabled)))
                 changes))

(defun techo-id--go (state changes &rest effects)
  "Return (NEXT . EFFECTS), the next state and what to do.
NEXT is STATE with CHANGES put in; nils are removed from EFFECTS."
  (cons (techo-id--put state changes) (delq nil effects)))

(defvar techo-id--rows (make-hash-table :test #'equal)
  "Map (PHASE . EVENT) to the function that makes that transition.")

(defmacro techo-id--row (phases events &rest body)
  "Make BODY the transition for each of PHASES and EVENTS.
BODY sees the state as `s' and the event as `e', and returns
\(NEXT . EFFECTS)."
  (declare (indent 2))
  `(let ((fn (lambda (s e) (ignore s e) ,@body)))
     (dolist (phase ',phases)
       (dolist (event ',events)
         (puthash (cons phase event) fn techo-id--rows)))))

(defconst techo-id-ignored
  '((disabled disable tick marker-none marker marker-invalid marker-failed
              lock-acquired lock-refused lock-failed store-opened
              store-other-tree store-failed key-found key-missing key-failed
              login-refused account account-401 account-lost bound
              bind-refused bind-failed key-saved key-save-failed regenerate-ok
              regenerate-401 regenerate-refused regenerate-lost lock-lost
              http-401)
    (starting enable tick login-refused account account-401 account-lost bound
              bind-refused bind-failed key-saved key-save-failed regenerate-ok
              regenerate-401 regenerate-refused regenerate-lost http-401)
    (no-scope enable tick marker-none marker marker-invalid marker-failed
              lock-acquired lock-refused lock-failed store-opened
              store-other-tree store-failed key-found key-missing key-failed
              login-refused account account-401 account-lost bound
              bind-refused bind-failed key-saved key-save-failed regenerate-ok
              regenerate-401 regenerate-refused regenerate-lost lock-lost
              http-401)
    (marker-invalid enable tick marker-none marker marker-invalid marker-failed
                    lock-acquired lock-refused lock-failed store-opened
                    store-other-tree store-failed key-found key-missing
                    key-failed login-refused account account-401 account-lost
                    bound bind-refused bind-failed key-saved key-save-failed
                    regenerate-ok regenerate-401 regenerate-refused
                    regenerate-lost lock-lost http-401)
    (failed enable tick marker-none marker marker-invalid marker-failed
            lock-acquired lock-refused lock-failed store-opened store-other-tree
            store-failed key-found key-missing key-failed login-refused account
            account-401 account-lost bound bind-refused bind-failed key-saved
            key-save-failed regenerate-ok regenerate-401 regenerate-refused
            regenerate-lost lock-lost http-401)
    (not-owner enable marker-none marker marker-invalid marker-failed
               lock-acquired lock-refused lock-failed store-opened
               store-other-tree store-failed key-found key-missing key-failed
               login-refused account account-401 account-lost bound
               bind-refused bind-failed key-saved key-save-failed regenerate-ok
               regenerate-401 regenerate-refused regenerate-lost lock-lost
               http-401)
    (tree-conflict enable tick marker-none marker marker-invalid marker-failed
                   lock-acquired lock-refused lock-failed store-opened
                   store-other-tree store-failed key-found key-missing
                   key-failed login-refused account account-401 account-lost
                   bound bind-refused bind-failed key-saved key-save-failed
                   regenerate-ok regenerate-401 regenerate-refused
                   regenerate-lost lock-lost http-401)
    (signed-out enable tick marker-none marker marker-invalid marker-failed
                lock-acquired lock-refused lock-failed store-opened
                store-other-tree store-failed key-found key-missing key-failed
                login-refused account account-401 account-lost bound
                bind-refused bind-failed key-saved key-save-failed
                regenerate-ok regenerate-401 regenerate-refused regenerate-lost
                http-401)
    (verifying enable marker-none marker marker-invalid marker-failed
               lock-acquired lock-refused lock-failed store-opened
               store-other-tree store-failed key-found key-missing key-failed
               login-refused bound bind-refused bind-failed key-saved
               key-save-failed regenerate-ok regenerate-401 regenerate-refused
               regenerate-lost http-401)
    (signed-in enable tick marker-none marker marker-invalid marker-failed
               lock-acquired lock-refused lock-failed store-opened
               store-other-tree store-failed key-found key-missing key-failed
               login-refused account account-401 account-lost bound
               bind-refused bind-failed key-saved key-save-failed regenerate-ok
               regenerate-401 regenerate-refused regenerate-lost)
    (logging-in enable marker-none marker marker-invalid marker-failed
                key-found key-missing key-failed regenerate-ok regenerate-401
                regenerate-refused regenerate-lost http-401)
    (rotating enable marker-none marker marker-invalid marker-failed
              lock-acquired lock-refused lock-failed store-opened
              store-other-tree store-failed key-found key-missing key-failed
              login-refused bound bind-refused bind-failed http-401))
  "For each phase, the events it ignores: they change nothing.")

(defun techo-id-step (state event)
  "Return (NEXT . EFFECTS) for EVENT in STATE.
Signal `techo-id-unhandled' for a pair with no row and no ignore entry."
  (let* ((phase (techo-id-get state :phase))
         (name (car event))
         (row (gethash (cons phase name) techo-id--rows)))
    (cond (row (funcall row state event))
          ((memq name (alist-get phase techo-id-ignored)) (list state))
          (t (signal 'techo-id-unhandled (list phase name))))))

;;;; Shared transitions

(defun techo-id--own-key-p (state key)
  "Non-nil when KEY is known to be STATE's scope's.
The stored key was saved only after its account check; a fresh key
is known once its account answered as the scope's."
  (and key
       (techo-id-get state :scope)
       (or (equal key (techo-id-get state :key))
           (and (equal key (techo-id-get state :new-key))
                (equal (techo-id-get state :verified) (techo-id-get state :scope))))))

(defun techo-id--off (state why)
  "Leave STATE for `disabled', because of WHY: `disable' or `lock-lost'.
Nothing is sent on the way.  A fresh key the scope knows is recorded
for revoking while the lock is held; otherwise the user is told."
  (let ((key (techo-id-get state :key))
        (fresh (techo-id-get state :new-key))
        (owner (techo-id-get state :owner))
        (lost (eq why 'lock-lost)))
    (cons (techo-id-state)
          (delq nil (list (and (eq (techo-id-get state :phase) 'signed-in)
                               '(stop-dispatch))
                          '(new-session)
                          (and key `(forget-key ,key))
                          (and fresh
                               (if (and owner (not lost) (techo-id--own-key-p state fresh))
                                   `(record-pending ,fresh)
                                 `(tell orphan-key ,fresh)))
                          (and owner '(release-lock))
                          (and lost '(tell lock-lost)))))))

(defun techo-id--signed-in (state changes &rest effects)
  "Enter `signed-in' from STATE, run EFFECTS, then resume the queue.
CHANGES are put in the state too.  A rotation record left by a crash
is cleared: the key in hand works."
  (let ((host (techo-id-get state :host)))
    (cons (techo-id--put state (append '(:phase signed-in :new-key nil :login nil
                                                :stage nil :quiet nil :adopt nil)
                                       changes))
          (append (delq nil effects)
                  `((clear-rotation) (new-session) (revoke-pending ,host)
                    (dispatch ,host))))))

(defun techo-id--signed-out (state &rest effects)
  "Enter `signed-out' from STATE with no key, and EFFECTS."
  (cons (techo-id--put state '(:phase signed-out :key nil :verified nil :new-key nil
                                      :login nil :stage nil :quiet nil :adopt nil))
        (delq nil effects)))

(defun techo-id--dead-key (state &rest effects)
  "Sign out of STATE because its key no longer works, with EFFECTS first.
The key is forgotten and dropped for good, and left for revoking."
  (let ((key (techo-id-get state :key)))
    (apply #'techo-id--signed-out state
           (append effects
                   `((forget-key ,key) (drop-key ,key) (clear-rotation)
                     (record-pending ,key))))))

(defun techo-id--back (state &rest effects)
  "Leave `logging-in' from STATE, with EFFECTS.
Holding the lock means the scope is open: `signed-out'; else `no-scope'."
  (cons (techo-id--put state (list :phase (if (techo-id-get state :owner)
                                              'signed-out
                                            'no-scope)
                                   :new-key nil :verified nil :login nil :stage nil))
        (delq nil effects)))

(defun techo-id--start (state changes &rest effects)
  "Start again from STATE by reading the marker.
CHANGES are put in the state, and EFFECTS run first."
  (cons (techo-id--put state (append '(:phase starting :scope nil :owner nil
                                              :verified nil :key nil :new-key nil
                                              :login nil :stage marker :quiet nil
                                              :adopt nil)
                                     changes))
        (append (delq nil effects) '((read-marker)))))

(techo-id--row (starting no-scope marker-invalid failed not-owner tree-conflict
                         signed-out verifying signed-in logging-in rotating)
    (disable)
  (techo-id--off s 'disable))

(techo-id--row (starting signed-out verifying signed-in logging-in rotating)
    (lock-lost)
  (if (techo-id-get s :owner) (techo-id--off s 'lock-lost) (list s)))

(techo-id--row (disabled starting no-scope marker-invalid failed not-owner
                         tree-conflict signed-out verifying signed-in logging-in
                         rotating)
    (wait-over)
  (techo-id--go s '(:wait nil)))

(techo-id--row (disabled starting no-scope marker-invalid failed not-owner
                         tree-conflict signed-out verifying signed-in logging-in
                         rotating)
    (revoke-failed)
  (pcase-let ((`(,_ ,key ,kind) e))
    (techo-id--go s nil (if (and (eq kind 'own) (techo-id-get s :owner))
                            `(record-pending ,key)
                          `(tell orphan-key ,key)))))

(techo-id--row (disabled starting no-scope marker-invalid failed not-owner
                         tree-conflict signed-out verifying signed-in logging-in
                         rotating)
    (login-ok)
  (pcase-let ((`(,_ ,token ,key ,host) e))
    (cond ((and (eq (techo-id-get s :phase) 'logging-in)
                (eq (techo-id-get s :stage) 'login)
                (equal token (techo-id-get s :login)))
           (techo-id--go s (list :new-key key :stage 'account)
                         `(get-account ,(techo-id-get s :host))))
          ((equal host (techo-id-get s :host))
           (techo-id--go s nil `(revoke ,key foreign ,host)))
          (t (techo-id--go s nil `(tell orphan-key ,key))))))

;;;; Off, starting

(techo-id--row (disabled) (enable)
  (let ((waiting (eq (nth 2 e) 'waiting)))
    (cons (techo-id-state :phase 'starting :host (nth 1 e) :stage 'marker :wait waiting)
          (delq nil (list '(new-session) '(read-marker)
                          (and waiting '(retry-later wait-over)))))))

(techo-id--row (disabled) (login logout rotate retry repair adopt)
  (techo-id--go s nil '(tell disabled)))

(techo-id--row (starting logging-in rotating) (login logout rotate repair adopt)
  (techo-id--go s nil '(tell busy)))

(techo-id--row (starting) (retry)
  (techo-id--go s nil '(tell busy)))

(defun techo-id--at (state stage)
  "Non-nil when STATE waits at STAGE."
  (eq (techo-id-get state :stage) stage))

(techo-id--row (starting) (marker-none)
  (if (techo-id--at s 'marker)
      (techo-id--go s '(:phase no-scope :stage nil :quiet nil :adopt nil) '(tell no-scope))
    (list s)))

(techo-id--row (starting) (marker)
  (if (techo-id--at s 'marker)
      (techo-id--go s (list :scope (cadr e) :stage 'lock) `(acquire-lock ,(cadr e)))
    (list s)))

(techo-id--row (starting) (marker-invalid)
  (if (techo-id--at s 'marker)
      (techo-id--go s '(:phase marker-invalid :stage nil :quiet nil :adopt nil)
                    '(tell marker-invalid))
    (list s)))

(techo-id--row (starting) (marker-failed)
  (if (techo-id--at s 'marker)
      (techo-id--go s '(:phase failed :stage nil :quiet nil :adopt nil) '(tell marker-failed))
    (list s)))

(techo-id--row (starting) (lock-acquired)
  (if (techo-id--at s 'lock)
      (let ((scope (techo-id-get s :scope)))
        (techo-id--go s '(:owner t :stage store)
                      (if (techo-id-get s :adopt) `(open-store ,scope adopt) `(open-store ,scope))))
    (list s)))

(techo-id--row (starting) (lock-refused)
  (if (techo-id--at s 'lock)
      (techo-id--go s '(:phase not-owner :stage nil :quiet nil :adopt nil)
                    '(tell owner-elsewhere) '(retry-later lock))
    (list s)))

(techo-id--row (starting) (lock-failed)
  (if (techo-id--at s 'lock)
      (techo-id--go s '(:phase failed :scope nil :stage nil :quiet nil :adopt nil)
                    '(tell lock-failed))
    (list s)))

(techo-id--row (starting) (store-opened)
  (cond ((not (techo-id--at s 'store)) (list s))
        ((techo-id-get s :quiet)
         (techo-id--go s '(:phase signed-out :stage nil :quiet nil :adopt nil) '(tell owner-now)))
        (t (techo-id--go s '(:stage key :adopt nil) '(read-key)))))

(techo-id--row (starting) (store-other-tree)
  (if (techo-id--at s 'store)
      (techo-id--go s '(:phase tree-conflict :owner nil :stage nil :quiet nil :adopt nil)
                    '(release-lock) '(tell tree-conflict))
    (list s)))

(techo-id--row (starting) (store-failed)
  (if (techo-id--at s 'store)
      (techo-id--go s '(:phase failed :owner nil :scope nil :stage nil :quiet nil :adopt nil)
                    '(release-lock) '(tell store-failed))
    (list s)))

(techo-id--row (starting) (key-found)
  (pcase-let ((`(,_ ,key ,host) e))
    (cond ((not (techo-id--at s 'key)) (list s))
          ((equal host (techo-id-get s :host))
           (techo-id--go s (list :phase 'verifying :key key :stage nil)
                         `(get-account ,host)))
          (t (techo-id--go s '(:phase signed-out :stage nil)
                           `(drop-key ,key) '(clear-rotation) `(record-pending ,key)
                           '(tell new-address))))))

(techo-id--row (starting) (key-missing)
  (if (techo-id--at s 'key)
      (techo-id--go s '(:phase signed-out :stage nil) '(tell signed-out))
    (list s)))

(techo-id--row (starting) (key-failed)
  (if (techo-id--at s 'key)
      (techo-id--go s '(:phase signed-out :stage nil) '(tell key-unreadable))
    (list s)))

;;;; Resting without a key: no scope, an unreadable marker, an error,
;;;; another owner, another tree

(techo-id--row (no-scope signed-out) (login)
  (if (techo-id-get s :wait)
      (techo-id--go s nil '(tell wait))
    (techo-id--go s (list :phase 'logging-in :login (cadr e) :stage 'login)
                  `(post-login ,(cadr e) ,(techo-id-get s :host)))))

(techo-id--row (no-scope signed-out) (logout rotate)
  (techo-id--go s nil '(tell signed-out)))

(techo-id--row (no-scope) (repair adopt)
  (techo-id--go s nil '(tell no-scope)))

(techo-id--row (no-scope failed) (retry)
  (techo-id--start s nil))

(techo-id--row (marker-invalid) (repair)
  (techo-id--start s nil '(set-marker-aside)))

(techo-id--row (marker-invalid) (retry)
  (techo-id--start s nil))

(techo-id--row (marker-invalid) (login logout rotate adopt)
  (techo-id--go s nil '(tell marker-invalid)))

(techo-id--row (failed) (login logout rotate repair adopt)
  (techo-id--go s nil '(tell failed)))

(techo-id--row (not-owner) (tick)
  (if (eq (cadr e) 'lock)
      (techo-id--start s '(:quiet t))
    (list s)))

(techo-id--row (not-owner) (retry)
  (techo-id--start s nil))

(techo-id--row (not-owner) (login logout rotate repair adopt)
  (techo-id--go s nil '(tell owner-elsewhere)))

(techo-id--row (tree-conflict) (adopt)
  (techo-id--start s '(:adopt t)))

(techo-id--row (tree-conflict) (retry)
  (techo-id--start s nil))

(techo-id--row (tree-conflict) (login logout rotate repair)
  (techo-id--go s nil '(tell tree-conflict)))

;;;; Signed out, verifying, signed in

(techo-id--row (signed-out) (retry)
  (techo-id--go s '(:phase starting :stage key) '(read-key)))

(techo-id--row (signed-out) (repair adopt)
  (techo-id--go s nil '(tell signed-out)))

(techo-id--row (verifying) (account)
  (if (equal (cadr e) (techo-id-get s :scope))
      (techo-id--signed-in s (list :verified (cadr e)) '(tell signed-in))
    (techo-id--dead-key s '(tell wrong-account))))

(techo-id--row (verifying) (account-401)
  (techo-id--dead-key s '(tell rejected)))

(techo-id--row (verifying) (account-lost)
  (techo-id--go s nil '(retry-later account)))

(techo-id--row (verifying) (tick)
  (if (eq (cadr e) 'account)
      (techo-id--go s nil `(get-account ,(techo-id-get s :host)))
    (list s)))

(techo-id--row (verifying) (retry)
  (techo-id--go s nil `(get-account ,(techo-id-get s :host))))

(techo-id--row (verifying) (login rotate repair adopt)
  (techo-id--go s nil '(tell busy)))

(techo-id--row (verifying signed-in) (logout)
  (let ((key (techo-id-get s :key)))
    (techo-id--signed-out s (and (eq (techo-id-get s :phase) 'signed-in)
                                 '(stop-dispatch))
                          `(revoke ,key own ,(techo-id-get s :host))
                          `(forget-key ,key) `(drop-key ,key) '(clear-rotation)
                          '(tell signed-out))))

(techo-id--row (signed-in) (http-401)
  (techo-id--dead-key s '(stop-dispatch) '(tell rejected)))

(techo-id--row (signed-in) (rotate)
  (let ((key (techo-id-get s :key)))
    (techo-id--go s '(:phase rotating :stage regenerate) '(stop-dispatch)
                  `(record-rotation ,key)
                  `(send-regenerate ,key ,(techo-id-get s :host)))))

(techo-id--row (signed-in) (login retry repair adopt)
  (techo-id--go s nil '(tell already-signed-in)))

;;;; Logging in

(techo-id--row (logging-in) (login-refused)
  (pcase-let ((`(,_ ,token ,code) e))
    (cond ((not (and (techo-id--at s 'login) (equal token (techo-id-get s :login))))
           (list s))
          ((eq code 'rate-limited)
           (techo-id--back (techo-id--put s '(:wait t)) `(tell ,code)
                           '(record-wait) '(retry-later wait-over)))
          (t (techo-id--back s `(tell ,code))))))

(techo-id--row (logging-in) (account)
  (let ((account (cadr e))
        (key (techo-id-get s :new-key))
        (scope (techo-id-get s :scope)))
    (cond ((not (techo-id--at s 'account)) (list s))
          ((null scope)
           (techo-id--go s (list :verified account :stage 'lock) `(acquire-lock ,account)))
          ((equal account scope)
           (techo-id--go s (list :verified account :stage 'save)
                         `(record-pending ,key) `(save-key ,key)))
          (t (techo-id--back s `(revoke ,key foreign ,(techo-id-get s :host))
                             '(tell wrong-account))))))

(techo-id--row (logging-in) (account-401)
  (if (techo-id--at s 'account)
      (techo-id--back s `(forget-key ,(techo-id-get s :new-key)) '(tell rejected))
    (list s)))

(techo-id--row (logging-in) (account-lost)
  (if (techo-id--at s 'account)
      (techo-id--go s nil '(retry-later account))
    (list s)))

(techo-id--row (logging-in) (tick)
  (if (and (eq (cadr e) 'account) (techo-id--at s 'account))
      (techo-id--go s nil `(get-account ,(techo-id-get s :host)))
    (list s)))

(techo-id--row (logging-in) (retry)
  (if (techo-id--at s 'account)
      (techo-id--go s nil `(get-account ,(techo-id-get s :host)))
    (techo-id--go s nil '(tell busy))))

(techo-id--row (logging-in) (lock-acquired)
  (if (techo-id--at s 'lock)
      (let ((account (techo-id-get s :verified)))
        (techo-id--go s (list :owner t :scope account :stage 'store) `(open-store ,account)))
    (list s)))

(techo-id--row (logging-in) (lock-refused lock-failed)
  (if (techo-id--at s 'lock)
      (techo-id--go s (list :phase (if (eq (car e) 'lock-refused) 'no-scope 'failed)
                            :new-key nil :verified nil :login nil :stage nil)
                    `(revoke ,(techo-id-get s :new-key) foreign ,(techo-id-get s :host))
                    (if (eq (car e) 'lock-refused) '(tell owner-elsewhere) '(tell lock-failed)))
    (list s)))

(techo-id--row (logging-in) (store-opened)
  (if (techo-id--at s 'store)
      (techo-id--go s '(:stage bind) `(bind-tree ,(techo-id-get s :scope)))
    (list s)))

(techo-id--row (logging-in) (store-other-tree)
  (if (techo-id--at s 'store)
      (techo-id--go s '(:phase no-scope :owner nil :scope nil :new-key nil :verified nil
                               :login nil :stage nil)
                    `(record-pending ,(techo-id-get s :new-key)) '(release-lock)
                    '(tell tree-conflict))
    (list s)))

(techo-id--row (logging-in) (store-failed)
  (if (techo-id--at s 'store)
      (techo-id--go s '(:phase failed :owner nil :scope nil :new-key nil :verified nil
                               :login nil :stage nil)
                    '(release-lock)
                    `(revoke ,(techo-id-get s :new-key) own ,(techo-id-get s :host))
                    '(tell store-failed))
    (list s)))

(techo-id--row (logging-in) (bound)
  (if (techo-id--at s 'bind)
      (let ((key (techo-id-get s :new-key)))
        (techo-id--go s '(:stage save) `(record-pending ,key) `(save-key ,key)))
    (list s)))

(techo-id--row (logging-in) (bind-refused bind-failed)
  (if (techo-id--at s 'bind)
      (let ((pending `(record-pending ,(techo-id-get s :new-key))))
        (if (eq (car e) 'bind-refused)
            (techo-id--start s nil pending '(release-lock) '(tell tree-bound-elsewhere))
          (techo-id--go s '(:phase failed :owner nil :scope nil :new-key nil :verified nil
                                   :login nil :stage nil)
                        pending '(release-lock) '(tell bind-failed))))
    (list s)))

(techo-id--row (logging-in) (key-saved)
  (if (techo-id--at s 'save)
      (techo-id--signed-in s (list :key (techo-id-get s :new-key)) '(tell signed-in))
    (list s)))

(techo-id--row (logging-in) (key-save-failed)
  (if (techo-id--at s 'save)
      (techo-id--back s `(revoke ,(techo-id-get s :new-key) own ,(techo-id-get s :host))
                      '(tell key-not-saved))
    (list s)))

;;;; Rotating: regenerate the key's secret

(techo-id--row (rotating) (regenerate-ok)
  (if (techo-id--at s 'regenerate)
      (techo-id--go s '(:stage save) `(save-key ,(techo-id-get s :key)))
    (list s)))

(techo-id--row (rotating) (key-saved key-save-failed)
  (if (techo-id--at s 'save)
      (techo-id--signed-in s nil (if (eq (car e) 'key-saved)
                                     '(tell rotated)
                                   '(tell key-not-saved)))
    (list s)))

(techo-id--row (rotating) (regenerate-401)
  (if (techo-id--at s 'regenerate)
      (techo-id--dead-key s '(tell rejected))
    (list s)))

(techo-id--row (rotating) (regenerate-refused)
  (if (techo-id--at s 'regenerate)
      (techo-id--signed-in s nil '(tell rotation-refused))
    (list s)))

(techo-id--row (rotating) (regenerate-lost)
  (if (techo-id--at s 'regenerate)
      (techo-id--go s '(:stage probe) `(get-account ,(techo-id-get s :host)))
    (list s)))

(techo-id--row (rotating) (account)
  (cond ((not (techo-id--at s 'probe)) (list s))
        ((equal (cadr e) (techo-id-get s :scope))
         (techo-id--signed-in s (list :verified (cadr e)) '(tell rotation-not-applied)))
        (t (techo-id--dead-key s '(tell wrong-account)))))

(techo-id--row (rotating) (account-401)
  (if (techo-id--at s 'probe)
      (techo-id--dead-key s '(tell key-lost))
    (list s)))

(techo-id--row (rotating) (account-lost)
  (if (techo-id--at s 'probe)
      (techo-id--go s nil '(retry-later account))
    (list s)))

(techo-id--row (rotating) (tick)
  (if (and (eq (cadr e) 'account) (techo-id--at s 'probe))
      (techo-id--go s nil `(get-account ,(techo-id-get s :host)))
    (list s)))

(techo-id--row (rotating) (retry)
  (if (techo-id--at s 'probe)
      (techo-id--go s nil `(get-account ,(techo-id-get s :host)))
    (techo-id--go s nil '(tell busy))))

(provide 'identity-machine)

;;; identity-machine.el ends here
