;;; techo-tree-test.el --- Tests for techo-tree.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The Techo directory's rules (`techo-tree.el', slice M5 A1): where it
;; may stand, its account's marker, its lock against other Emacs
;; processes, and the file system under it.  Twins of the prototypes'
;; cases in `.plans/check-identity.el' and `.plans/probe-owner-lock.el'.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'subr-x)

(eval-and-compile
  (defconst techo-tree-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-store
         (eval-when-compile (expand-file-name "../techo-store.el"
                                              techo-tree-test-directory)))
(require 'techo-tree
         (eval-when-compile (expand-file-name "../techo-tree.el"
                                              techo-tree-test-directory)))

(defvar org-directory)

(defconst techo-tree-test-a "0193a5c0-7b1e-7000-8000-00000000000a"
  "An account.")

(defconst techo-tree-test-b "0193a5c0-7b1e-7000-8000-00000000000b"
  "Another account.")

(defmacro techo-tree-test-in-dir (&rest body)
  "Run BODY with `dir' a fresh directory, by its true name, removed afterwards."
  (declare (indent 0) (debug t))
  `(let ((dir (file-name-as-directory
               (file-truename (make-temp-file "techo-tree-test" t)))))
     (unwind-protect (progn ,@body)
       (delete-directory dir t))))

(defun techo-tree-test-write (file text)
  "Make FILE hold TEXT, byte for byte."
  (let ((coding-system-for-write 'no-conversion) (create-lockfiles nil))
    (write-region text nil file nil 'silent)))

(defun techo-tree-test-bytes (file)
  "Return the bytes of FILE."
  (with-temp-buffer
    (insert-file-contents-literally file)
    (buffer-string)))

(defun techo-tree-test-names (directory)
  "Return the names in DIRECTORY, sorted, but for the two every one has."
  (directory-files directory nil directory-files-no-dot-files-regexp))

(defconst techo-tree-test-link (symbol-function 'add-name-to-file)
  "Emacs's own `add-name-to-file', for the specs that stand in for it.")

;;;; The option

(ert-deftest techo-tree-test-the-directory-is-under-orgs-and-not-made ()
  "Unset, the tree is `techo' under `org-directory' as it is when asked.
Set, it is what it says, from the home directory when relative.  Asking
makes nothing."
  (techo-tree-test-in-dir
    (let ((techo-directory nil) (org-directory (expand-file-name "org" dir)))
      (should (equal (techo-tree-directory) (expand-file-name "org/techo/" dir)))
      (let ((techo-directory (expand-file-name "mine" dir)))
        (should (equal (techo-tree-directory) (expand-file-name "mine/" dir))))
      (let ((techo-directory "notes") (default-directory dir))
        (should (equal (techo-tree-directory) (expand-file-name "~/notes/")))))
    (should-not (techo-tree-test-names dir))))

;;;; Where the two directories may be

(ert-deftest techo-tree-test-inside-is-by-whole-names ()
  "A directory is inside itself and those above it, not beside a longer name.
Neither need exist, and a slash at the end changes nothing."
  (cl-letf (((symbol-function 'file-name-case-insensitive-p) #'ignore))
    (should (equal (mapcar (lambda (pair) (and (apply #'techo-tree-inside-p pair) t))
                           '(("/no/org/techo" "/no/org/techo") ("/no/org/techo/" "/no/org/techo")
                             ("/no/org/techo" "/no/org/techo/") ("/no/org/techo/a/b" "/no/org/techo")
                             ("/no/org" "/")
                             ("/no/org" "/no/org/techo") ("/no/org/techo-old" "/no/org/techo")
                             ("/no/org/Techo/a" "/no/org/techo")))
                   '(t t t t t nil nil nil)))))

(ert-deftest techo-tree-test-inside-ignores-case-where-the-disk-does ()
  "On a file system that ignores case, two cases of a name are one directory."
  (cl-letf (((symbol-function 'file-name-case-insensitive-p) (lambda (_) t)))
    (should (techo-tree-inside-p "/no/org/Techo/a" "/no/Org/techo"))
    (should-not (techo-tree-inside-p "/no/org/Techo-old" "/no/org/techo"))))

(ert-deftest techo-tree-test-the-data-directory-stands-apart-from-the-tree ()
  "The data directory is refused inside the tree, as the tree, or around it.
By true names: dots, a slash at the end and a link change nothing.  Twin
of `techo-id-data-dir-placement' and `techo-id-tree-overlap'."
  (techo-tree-test-in-dir
    (let ((data (expand-file-name ".local/share/techo" dir))
          (tree (expand-file-name "org/techo" dir)))
      (make-directory data t)
      (make-directory tree t)
      (make-symbolic-link tree (expand-file-name "link" dir))
      (should-not (techo-tree-pair-refusal data tree))
      (should-not (techo-tree-pair-refusal (concat data "/") (concat tree "/")))
      (should-not (techo-tree-pair-refusal (concat tree "-data") tree))
      (should (equal (techo-tree-pair-refusal tree tree) '(in-tree)))
      (should (equal (techo-tree-pair-refusal (expand-file-name "data" tree) tree) '(in-tree)))
      (should (equal (techo-tree-pair-refusal
                      (concat dir "org/techo/../techo/data") tree)
                     '(in-tree)))
      (should (equal (techo-tree-pair-refusal (expand-file-name "link/data" dir) tree)
                     '(in-tree)))
      (should (equal (techo-tree-pair-refusal tree (expand-file-name "link" dir)) '(in-tree)))
      (should (equal (techo-tree-pair-refusal dir tree) '(holds-tree))))))

(ert-deftest techo-tree-test-a-remote-directory-is-refused-unseen ()
  "A remote name is refused by which of the two it is, and never looked at."
  (cl-letf (((symbol-function 'file-truename)
             (lambda (file &rest _) (ert-fail (list "looked at" file)))))
    (should (equal (techo-tree-pair-refusal "/ssh:host.invalid:/data" "/no/tree") '(remote data)))
    (should (equal (techo-tree-pair-refusal "/no/data" "/ssh:host.invalid:/tree")
                   '(remote tree)))))

;;;; The marker

(ert-deftest techo-tree-test-a-marker-is-read-strictly ()
  "A marker is one account ID and a newline; nothing else names an account.
Nothing there is `no-marker'; anything else there is not, a link to
nothing and a device too.  Twin of `techo-id-marker-is-read-strictly'."
  (techo-tree-test-in-dir
    (should (eq (techo-tree-read-marker dir) 'no-marker))
    (let ((file (expand-file-name ".techo-account" dir)))
      (dolist (text (list "" "\n" "../../../org/techo\n" techo-tree-test-a
                          (concat techo-tree-test-a "\r\n") (concat " " techo-tree-test-a "\n")
                          (concat techo-tree-test-a "\nx\n") (concat techo-tree-test-a "\n\n")
                          (concat techo-tree-test-a "\n" (make-string 100 ?x))))
        (techo-tree-test-write file text)
        (should (equal (techo-tree-read-marker dir) '(marker-invalid text))))
      (techo-tree-test-write file (concat techo-tree-test-a "\n"))
      (should (equal (techo-tree-read-marker dir) (list 'account techo-tree-test-a)))
      (delete-file file)
      (make-directory file)
      (should (equal (techo-tree-read-marker dir) '(marker-invalid not-a-file)))
      (delete-directory file)
      (dolist (target '("/dev/zero" "/no/such/file"))
        (make-symbolic-link target file)
        (should (equal (techo-tree-read-marker dir) '(marker-invalid not-a-file)))
        (delete-file file)))))

(ert-deftest techo-tree-test-a-marker-that-cannot-be-read-is-not-absent ()
  "An error in looking for the marker, or in reading it, is no absence."
  (techo-tree-test-in-dir
    (cl-letf (((symbol-function 'file-attributes)
               (lambda (file &rest _) (signal 'permission-denied (list "Denied" file)))))
      (should (pcase (techo-tree-read-marker dir)
                (`(marker-invalid (unreadable (permission-denied . ,_))) t))))
    (techo-tree-test-write (expand-file-name ".techo-account" dir) (concat techo-tree-test-a "\n"))
    (cl-letf (((symbol-function 'insert-file-contents-literally)
               (lambda (file &rest _) (signal 'file-error (list "Input/output error" file)))))
      (should (pcase (techo-tree-read-marker dir)
                (`(marker-invalid (unreadable (file-error . ,_))) t))))))

(ert-deftest techo-tree-test-a-tree-that-is-not-there-is-not-unmarked ()
  "No directory at the tree's name is not a tree with no marker.
Its volume may be away: a known account is not told to bind it.  A first
login goes on, as a new machine has no tree yet."
  (techo-tree-test-in-dir
    (make-symbolic-link "/no/such/volume" (expand-file-name "link" dir))
    (dolist (name '("missing" "missing/techo" "link"))
      (should (eq (techo-tree-read-marker (expand-file-name name dir)) 'no-tree)))
    (should (eq (techo-tree-read-marker dir) 'no-marker)))
  (should (equal (techo-tree-judge-accounts (list 'account techo-tree-test-a) 'no-tree)
                 (list 'no-tree techo-tree-test-a)))
  (should (equal (techo-tree-judge-accounts 'no-scope 'no-tree) '(first-login)))
  (should (equal (techo-tree-judge-accounts 'account-invalid 'no-tree)
                 '(refuse account-invalid))))

(ert-deftest techo-tree-test-a-tree-is-bound-once ()
  "The marker gets the ID and a newline, and is never written again.
Bound again to its own account it is bound; to another, it is refused by
that account's name.  A stale Emacs lock file is no hindrance, and
nothing is left beside the marker.  Twin of `techo-id-marker-binds-once'."
  (techo-tree-test-in-dir
    (let ((file (expand-file-name ".techo-account" dir)))
      (make-symbolic-link "someone@elsewhere.example.4242:1700000000"
                          (expand-file-name ".#.techo-account" dir))
      (should (equal (techo-tree-bind-marker dir techo-tree-test-a) '(bound)))
      (should (equal (techo-tree-test-bytes file) (concat techo-tree-test-a "\n")))
      (let ((made (file-attributes file)))
        (should (equal (techo-tree-bind-marker dir techo-tree-test-a) '(bound)))
        (should (equal (techo-tree-bind-marker dir techo-tree-test-b)
                       (list 'other-account techo-tree-test-a)))
        (should (equal (file-attribute-file-identifier (file-attributes file))
                       (file-attribute-file-identifier made))))
      (should (equal (techo-tree-test-bytes file) (concat techo-tree-test-a "\n")))
      (should (equal (techo-tree-test-names dir) '(".#.techo-account" ".techo-account"))))))

(ert-deftest techo-tree-test-a-marker-that-names-none-is-not-written-over ()
  "A torn or edited marker stays as it is, and binds nothing."
  (techo-tree-test-in-dir
    (let ((file (expand-file-name ".techo-account" dir)))
      (dolist (text '("" "0193a5c0" "mine\n"))
        (techo-tree-test-write file text)
        (should (equal (techo-tree-bind-marker dir techo-tree-test-a)
                       '(bind-failed (marker-invalid text))))
        (should (equal (techo-tree-test-bytes file) text)))
      (should (equal (techo-tree-test-names dir) '(".techo-account"))))))

(ert-deftest techo-tree-test-of-two-binders-one-wins ()
  "A marker that appears just before ours is linked is kept, and wins.
Twin of the probe's `bind-race-has-one-winner', with the race placed."
  (techo-tree-test-in-dir
    (let ((file (expand-file-name ".techo-account" dir)))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (techo-tree-test-write file (concat techo-tree-test-b "\n"))
                   (apply techo-tree-test-link args))))
        (should (equal (techo-tree-bind-marker dir techo-tree-test-a)
                       (list 'other-account techo-tree-test-b))))
      (should (equal (techo-tree-test-bytes file) (concat techo-tree-test-b "\n")))
      (should (equal (techo-tree-test-names dir) '(".techo-account"))))))

(ert-deftest techo-tree-test-a-bind-that-fails-leaves-nothing ()
  "No ID, no tree, no second names: each is told, and no file is left."
  (techo-tree-test-in-dir
    (should (equal (techo-tree-bind-marker dir "../x") '(bind-failed account-invalid)))
    (should (equal (techo-tree-bind-marker dir (concat techo-tree-test-a "\n"))
                   '(bind-failed account-invalid)))
    (should (pcase (techo-tree-bind-marker (expand-file-name "missing" dir) techo-tree-test-a)
              (`(bind-failed (file-missing . ,_)) t)))
    (cl-letf (((symbol-function 'add-name-to-file)
               (lambda (file &rest _)
                 (signal 'file-error (list "Adding new name" "Operation not permitted" file)))))
      (should (pcase (techo-tree-bind-marker dir techo-tree-test-a)
                (`(bind-failed (file-error . ,_)) t))))
    (should-not (techo-tree-test-names dir))))

(ert-deftest techo-tree-test-the-two-accounts-agree-or-nothing-opens ()
  "What the data directory and the tree name, judged as a pair (P14)."
  (let ((a (list 'account techo-tree-test-a)) (b (list 'account techo-tree-test-b)))
    (should (equal (techo-tree-judge-accounts 'no-scope 'no-marker) '(first-login)))
    (should (equal (techo-tree-judge-accounts a 'no-marker) (list 'bind-tree techo-tree-test-a)))
    (should (equal (techo-tree-judge-accounts 'no-scope a) (list 'login-as techo-tree-test-a)))
    (should (equal (techo-tree-judge-accounts a a) (list 'open techo-tree-test-a)))
    (should (equal (techo-tree-judge-accounts a b)
                   (list 'refuse 'other-account techo-tree-test-b techo-tree-test-a)))))

(ert-deftest techo-tree-test-an-account-that-cannot-be-told-opens-nothing ()
  "An invalid file on either side is refused by name, whatever the other says.
So is anything of no known form."
  (let ((a (list 'account techo-tree-test-a)))
    (dolist (marker (list a 'no-marker '(marker-invalid text) nil))
      (dolist (data '(account-invalid nil (account) something))
        (should (equal (techo-tree-judge-accounts data marker) '(refuse account-invalid)))))
    (dolist (data (list a 'no-scope))
      (should (equal (techo-tree-judge-accounts data '(marker-invalid text))
                     '(refuse marker-invalid text)))
      (dolist (marker '(nil (account) something))
        (should (equal (techo-tree-judge-accounts data marker) '(refuse marker-invalid nil)))))))

;;;; The lock, against child Emacs processes

(defvar techo-tree-test-children nil
  "The child Emacs processes the running spec started.")

(defun techo-tree-test-emacs (form)
  "Return the command line of a child Emacs: the tree loaded, then FORM."
  (list (expand-file-name invocation-name invocation-directory) "-Q" "--batch"
        "-l" (expand-file-name "../techo-store.el" techo-tree-test-directory)
        "-l" (expand-file-name "../techo-tree.el" techo-tree-test-directory)
        "--eval" (prin1-to-string form)))

(defun techo-tree-test-holder (tree ready)
  "Start a child Emacs to take TREE's lock and keep it until it is killed.
It makes the file READY once it does.  Return the process."
  (let* ((deadline (+ (float-time) 30))
         (proc (make-process
                :name "techo-tree-test-child" :noquery t :connection-type 'pipe
                :buffer (generate-new-buffer " *techo-tree-test-child*")
                :command (techo-tree-test-emacs
                          `(let ((taken (techo-tree-lock-take ,tree)))
                             (princ (car taken))
                             (when (eq (car taken) 'lock)
                               (write-region "" nil ,ready nil 'silent)
                               (sleep-for 120)
                               (techo-tree-lock-release (cadr taken))))))))
    (push proc techo-tree-test-children)
    (while (and (not (file-exists-p ready)) (process-live-p proc) (< (float-time) deadline))
      (accept-process-output proc 0.05))
    (unless (file-exists-p ready)
      (ert-fail (list "the child never held the lock"
                      (with-current-buffer (process-buffer proc) (buffer-string)))))
    proc))

(defun techo-tree-test-kill (proc)
  "SIGKILL PROC and wait until it is gone."
  (when (process-live-p proc) (signal-process proc 9))
  (while (process-live-p proc) (accept-process-output proc 0.05))
  (kill-buffer (process-buffer proc)))

(defun techo-tree-test-try (tree)
  "Return what a new child Emacs is told when it takes TREE's lock, a symbol."
  (with-temp-buffer
    (let ((command (techo-tree-test-emacs `(princ (car (techo-tree-lock-take ,tree))))))
      (apply #'call-process (car command) nil '(t nil) nil (cdr command)))
    (intern (string-trim (buffer-string)))))

(defmacro techo-tree-test-locks (&rest body)
  "Run BODY with `tree' a fresh tree and `ready' a file's name outside it.
Afterwards kill every child it started, and take off any guard left."
  (declare (indent 0) (debug t))
  `(techo-tree-test-in-dir
     (let ((tree (expand-file-name "techo" dir)) (ready (expand-file-name "ready" dir))
           (techo-tree-test-children nil))
       (ignore ready)
       (make-directory tree)
       (unwind-protect (progn ,@body)
         (mapc #'techo-tree-test-kill techo-tree-test-children)
         (setq file-name-handler-alist
               (cl-remove #'techo-store--guard file-name-handler-alist :key #'cdr))))))

(defun techo-tree-test-take (tree)
  "Take TREE's lock here and return it; fail the spec if it is refused."
  (pcase (techo-tree-lock-take tree)
    (`(lock ,lock) lock)
    (other (ert-fail (list "the lock was not taken" other)))))

(ert-deftest techo-tree-test-a-tree-has-one-emacs-till-sigkill ()
  "While another Emacs holds the tree, a take here is refused by the lock's name.
Killed, it leaves the lock file, which holds nothing: the next take is
an ordinary one.  Twin of the probe's `one-owner-per-tree'."
  (techo-tree-test-locks
    (let ((holder (techo-tree-test-holder tree ready))
          (file (expand-file-name ".techo-lock" tree)))
      (should (equal (techo-tree-lock-take tree) (list 'held-elsewhere file)))
      (signal-process holder 9)
      (while (process-live-p holder) (accept-process-output holder 0.05))
      (should (file-exists-p file))
      (let ((lock (techo-tree-test-take tree)))
        (should (techo-tree-lock-held-p lock))
        (should (eq (techo-tree-test-try tree) 'held-elsewhere))
        (techo-tree-lock-release lock))
      (should (eq (techo-tree-test-try tree) 'lock)))))

(ert-deftest techo-tree-test-a-second-take-here-is-refused-and-frees-nothing ()
  "In the Emacs that holds the tree, a second take is refused, by a link too.
Another Emacs is still refused after it."
  (techo-tree-test-locks
    (let ((lock (techo-tree-test-take tree)) (alias (expand-file-name "alias" dir)))
      (make-symbolic-link tree alias)
      (should (eq (car (techo-tree-lock-take tree)) 'held-elsewhere))
      (should (eq (car (techo-tree-lock-take alias)) 'held-elsewhere))
      (should (eq (techo-tree-test-try tree) 'held-elsewhere))
      (should (techo-tree-lock-held-p lock))
      (techo-tree-lock-release lock))))

(ert-deftest techo-tree-test-the-lock-writes-nothing ()
  "A take and a release leave the lock file empty and its time unchanged.
No other file is made in the tree, not even for a moment: the tree's own
time stays.  Twin of the probe's `tree-lock-writes-nothing'."
  (techo-tree-test-locks
    (let ((file (expand-file-name ".techo-lock" tree)) (old (seconds-to-time 1700000000)))
      (techo-tree-lock-release (techo-tree-test-take tree))
      (set-file-times file old)
      (set-file-times tree old)
      (let ((lock (techo-tree-test-take tree)))
        (should (equal (techo-tree-test-names tree) '(".techo-lock")))
        (techo-tree-lock-release lock))
      (should (= (file-attribute-size (file-attributes file)) 0))
      (dolist (each (list file tree))
        (should (time-equal-p (file-attribute-modification-time (file-attributes each)) old))))))

(ert-deftest techo-tree-test-getting-ready-to-take-the-lock-holds-nothing ()
  "Up to the statement that takes the lock, another Emacs can still take it.
Else two that start together refuse each other far more often."
  (techo-tree-test-locks
    (let ((execute (symbol-function 'techo-store--lock-execute)) (asked nil))
      (cl-letf (((symbol-function 'techo-store--lock-execute)
                 (lambda (conn sql)
                   (when (and (equal sql "BEGIN EXCLUSIVE") (not asked))
                     (setq asked t)
                     (techo-tree-test-holder tree ready))
                   (funcall execute conn sql))))
        (should (eq (car (techo-tree-lock-take tree)) 'held-elsewhere)))
      (should asked))))

(ert-deftest techo-tree-test-nothing-here-opens-the-held-lock-file ()
  "In the Emacs that holds it, opening or removing the lock file is refused.
Closing it would free the lock.  Released, it is an ordinary file."
  (techo-tree-test-locks
    (let ((lock (techo-tree-test-take tree)) (file (expand-file-name ".techo-lock" tree)))
      (dolist (try (list (lambda () (with-temp-buffer (insert-file-contents file)))
                         (lambda () (copy-file file (concat file "-copy")))
                         (lambda () (delete-file file))))
        (should-error (funcall try) :type 'techo-store-guarded))
      (should (eq (techo-tree-test-try tree) 'held-elsewhere))
      (techo-tree-lock-release lock)
      (should (equal (techo-tree-test-bytes file) "")))))

(ert-deftest techo-tree-test-the-lock-file-is-guarded-by-its-name-as-configured ()
  "A tree reached through a link: its lock file is refused by both names.
Opened by either, it would free the lock, and another Emacs take the
tree while this one thinks it has it."
  (techo-tree-test-locks
    (make-symbolic-link dir (expand-file-name "alias" dir))
    (let* ((configured (expand-file-name "alias/techo" dir))
           (lock (techo-tree-test-take configured)))
      (dolist (each (list configured tree))
        (should (eq (condition-case problem
                        (with-temp-buffer
                          (insert-file-contents (expand-file-name ".techo-lock" each))
                          'opened)
                      (techo-store-guarded (car problem)))
                    'techo-store-guarded)))
      (should (eq (techo-tree-test-try tree) 'held-elsewhere))
      (should (eq (techo-tree-test-try configured) 'held-elsewhere))
      (techo-tree-lock-release lock)
      (should (eq (techo-tree-test-try configured) 'lock)))))

(ert-deftest techo-tree-test-a-lock-let-go-is-not-held ()
  "Released, or its connection closed some other way, a lock is not held.
Nor is it once this Emacs has taken the tree again with another."
  (techo-tree-test-locks
    (let ((lock (techo-tree-test-take tree)))
      (should (techo-tree-lock-held-p lock))
      (techo-tree-lock-release lock)
      (should-not (techo-tree-lock-held-p lock))
      (let ((again (techo-tree-test-take tree)))
        (should-not (techo-tree-lock-held-p lock))
        (should (techo-tree-lock-held-p again))
        (sqlite-close (techo-store--db (techo-store-lock--conn again)))
        (should-not (techo-tree-lock-held-p again))))))

(ert-deftest techo-tree-test-a-replaced-lock-file-is-noticed ()
  "A lock file deleted from outside, and taken anew there: the holder sees it."
  (techo-tree-test-locks
    (let ((lock (techo-tree-test-take tree)))
      (should (techo-tree-lock-held-p lock))
      (should (eql 0 (call-process "rm" nil nil nil (expand-file-name ".techo-lock" tree))))
      (should-not (techo-tree-lock-held-p lock))
      (techo-tree-test-holder tree ready)
      (should-not (techo-tree-lock-held-p lock))
      (techo-tree-lock-release lock))))

(ert-deftest techo-tree-test-a-lock-that-cannot-be-taken-is-not-held-elsewhere ()
  "No tree, or a lock file that is no lock file: the error is told, and nothing made."
  (techo-tree-test-locks
    (should (eq (car (techo-tree-lock-take (expand-file-name "missing" dir))) 'lock-failed))
    (should (equal (techo-tree-test-names dir) '("techo")))
    (let ((file (expand-file-name ".techo-lock" tree)) (text (make-string 4096 ?x)))
      (techo-tree-test-write file text)
      (should (eq (car (techo-tree-lock-take tree)) 'lock-failed))
      (should (equal (techo-tree-test-bytes file) text)))))

;;;; The file system

(ert-deftest techo-tree-test-a-network-file-system-by-place ()
  "On a network the data directory is refused and the tree asked about (P12).
A type in neither list is allowed, and told; so is one not known."
  (dolist (type '("nfs" "nfs4" "cifs" "smb3" "9p" "afs" "ceph" "fuse.sshfs" "fuse.rclone" "smbfs"
                  "fuse.gvfsd-fuse" "vboxsf"))
    (should (equal (techo-tree-network-verdict 'data type) (list 'refuse 'network type)))
    (should (equal (techo-tree-network-verdict 'tree type) (list 'ask 'network type))))
  (dolist (place '(data tree))
    (dolist (type '("ext4" "btrfs" "tmpfs" "apfs"))
      (should (equal (techo-tree-network-verdict place type) '(allow))))
    (dolist (type '("fuse.new" "autofs" nil))
      (should (equal (techo-tree-network-verdict place type) (list 'allow 'unknown type)))))
  (should-not (cl-intersection techo-tree-network-types techo-tree-local-types :test #'equal)))

(ert-deftest techo-tree-test-linuxs-mounts-are-read ()
  "Options may be none or many; a point's escapes are undone; junk is passed over."
  (should (equal (techo-tree-mounts
                  'mountinfo
                  (concat
                   "35 2 252:1 / / rw,noatime shared:1 - ext4 /dev/mapper/data-root rw\n"
                   "1804 1774 0:81 / /tmp ro,relatime - tmpfs none rw\n"
                   "90 35 0:50 / /mnt/a rw shared:5 master:2 propagate_from:1 - nfs4 nas:/x rw\n"
                   "not a mount\n"
                   "\n"
                   "91 35 0:51 / /mnt/My\\040Files\\134x\\011y rw - fuse.sshfs me@host:/ rw\n"
                   "92 35 0:52 /a\\040-\\040b /mnt/- rw shared:6 - cifs //nas/a\\040-\\040b rw"))
                 '(("/" . "ext4") ("/tmp" . "tmpfs") ("/mnt/a" . "nfs4")
                   ("/mnt/My Files\\x\ty" . "fuse.sshfs") ("/mnt/-" . "cifs"))))
  (should-not (techo-tree-mounts 'mountinfo "")))

(ert-deftest techo-tree-test-macoss-mounts-are-read ()
  "A point may hold spaces, parentheses and ` on '; the last parenthesis is the type's."
  (should (equal (techo-tree-mounts
                  'mount
                  (concat
                   "/dev/disk3s1s1 on / (apfs, sealed, local, read-only, journaled)\n"
                   "/dev/disk3s5 on /System/Volumes/Data (apfs, local, journaled, nobrowse)\n"
                   "map auto_home on /System/Volumes/Data/home (autofs, automounted, nobrowse)\n"
                   "//me@nas._smb._tcp.local/Share on /Volumes/Share (1) (smbfs, nodev, nosuid)\n"
                   "nas:/x on /Volumes/work on hold (nfs)\n"
                   "junk\n"))
                 '(("/" . "apfs") ("/System/Volumes/Data" . "apfs")
                   ("/System/Volumes/Data/home" . "autofs") ("/Volumes/Share (1)" . "smbfs")
                   ("/Volumes/work on hold" . "nfs")))))

(ert-deftest techo-tree-test-a-file-is-on-the-longest-mount-above-it ()
  "Whole names count, and the later of two mounts on one point."
  (let ((mounts '(("/home/me/net" . "nfs") ("/" . "ext4") ("/home" . "autofs") ("/home" . "xfs")
                  ("/home/me/net/deep" . "tmpfs"))))
    (should (equal (mapcar (lambda (file) (techo-tree-mount-of file mounts))
                           '("/etc/x" "/" "/home" "/home/" "/home/me/network/x" "/home/me/net"
                             "/home/me/net/org/techo/" "/home/me/net/deep/a" "/homes"))
                   '(("/" . "ext4") ("/" . "ext4") ("/home" . "xfs") ("/home" . "xfs")
                     ("/home" . "xfs") ("/home/me/net" . "nfs") ("/home/me/net" . "nfs")
                     ("/home/me/net/deep" . "tmpfs") ("/" . "ext4"))))
    (should-not (techo-tree-mount-of "/etc" '(("/home" . "xfs"))))))

(ert-deftest techo-tree-test-a-mount-under-a-later-one-is-passed-over ()
  "A mount over a directory hides the mounts that were inside it.
Both hang on one parent.  What hangs on a hidden mount is hidden too;
what is mounted inside the later one is not.  A root that is its own
parent hides nothing."
  (should (equal (techo-tree-mounts
                  'mountinfo
                  (concat "1 1 8:1 / / rw - ext4 a rw\n"
                          "2 1 8:2 / /mnt/x rw - xfs b rw\n"
                          "4 2 8:3 / /mnt/x/deep rw - btrfs d rw\n"
                          "3 1 0:9 / /mnt rw - nfs4 n:/ rw\n"
                          "5 3 0:8 / /mnt/y rw - tmpfs t rw\n"
                          "6 1 8:4 / /mnt-old rw - ext3 e rw\n"))
                 '(("/" . "ext4") ("/mnt" . "nfs4") ("/mnt/y" . "tmpfs") ("/mnt-old" . "ext3")))))

(ert-deftest techo-tree-test-macos-names-a-mount-in-any-case ()
  "A file there is on its mount whatever the case of its name; on Linux not."
  (cl-letf (((symbol-function 'file-truename) #'identity))
    (cl-flet ((type (format)
                (cl-letf (((symbol-function 'techo-tree--mount-table)
                           (lambda ()
                             (if (eq format 'mount)
                                 '(mount "/dev/d on / (apfs, local)\n//n/s on /Volumes/NAS (smbfs)\n")
                               '(mountinfo "1 0 8:1 / / rw - ext4 a rw\n\
2 1 0:9 / /Volumes/NAS rw - cifs n rw\n")))))
                  (techo-tree-file-system-type "/volumes/nas/data"))))
      (should (equal (type 'mount) "smbfs"))
      (should (equal (type 'mountinfo) "ext4")))))

(ert-deftest techo-tree-test-a-directorys-type-is-read-from-this-machines-table ()
  "A file is judged by its true name, one not there yet too.
No table is no type, and a remote file is not looked at."
  (techo-tree-test-in-dir
    (make-symbolic-link "/net/share" (expand-file-name "link" dir))
    (cl-letf (((symbol-function 'techo-tree--mount-table)
               (lambda () '(mountinfo "1 0 0:1 / / rw - ext4 x rw\n2 1 0:2 / /net rw - nfs x rw\n"))))
      (should (equal (techo-tree-file-system-type (expand-file-name "new/file" dir)) "ext4"))
      (should (equal (techo-tree-file-system-type (expand-file-name "link/new" dir)) "nfs")))
    (cl-letf (((symbol-function 'techo-tree--mount-table) #'ignore))
      (should-not (techo-tree-file-system-type dir))))
  (cl-letf (((symbol-function 'file-truename)
             (lambda (file &rest _) (ert-fail (list "looked at" file)))))
    (should-not (techo-tree-file-system-type "/ssh:host.invalid:/tree"))))

(ert-deftest techo-tree-test-linuxs-own-table-is-found ()
  "On Linux the table has a line for the root; an unknown system has none."
  (skip-unless (eq system-type 'gnu/linux))
  (pcase-let ((`(,format ,text) (techo-tree--mount-table)))
    (should (eq format 'mountinfo))
    (should (string-match-p "^[0-9]+ [0-9]+ [0-9]+:[0-9]+ [^ ]+ / " text)))
  (let ((system-type 'plan9))
    (should-not (techo-tree--mount-table))))

(ert-deftest techo-tree-test-the-whole-table-is-read ()
  "A file of /proc is read to its end, and so is the table.
Emacs 30.2 stops at 16,384 bytes of one when asked for all of it, and a
network's mount, made last, is at the table's end."
  (skip-unless (eq system-type 'gnu/linux))
  (should (> (length (techo-tree--read-whole "/proc/self/smaps")) 20000))
  (should (equal (cadr (techo-tree--mount-table))
                 (with-temp-buffer
                   (call-process "cat" "/proc/self/mountinfo" t)
                   (buffer-string)))))

(ert-deftest techo-tree-test-a-hard-link-is-tried-and-leaves-nothing ()
  "Where a file can have two names, nothing is refused and nothing left."
  (techo-tree-test-in-dir
    (let ((linked 0))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args) (cl-incf linked) (apply techo-tree-test-link args))))
        (should-not (techo-tree-hard-link-refusal dir)))
      (should (= linked 1)))
    (should-not (techo-tree-test-names dir))))

(ert-deftest techo-tree-test-no-hard-links-is-told-and-leaves-nothing ()
  "A file system that refuses the link, as exFAT does, is named as such.
A directory where no file can be made is another reason."
  (techo-tree-test-in-dir
    (cl-letf (((symbol-function 'add-name-to-file)
               (lambda (file &rest _)
                 (signal 'file-error (list "Adding new name" "Operation not permitted" file)))))
      (should (pcase (techo-tree-hard-link-refusal dir)
                (`(no-hard-links (file-error . ,_)) t))))
    (should (pcase (techo-tree-hard-link-refusal (expand-file-name "missing" dir))
              (`(not-writable (file-missing . ,_)) t)))
    (should-not (techo-tree-test-names dir))))

(ert-deftest techo-tree-test-an-error-midway-leaves-no-file ()
  "Whatever stops the trial, before the link or just after it, no file is left.
Nor does one deletion that fails keep the other file."
  (techo-tree-test-in-dir
    (dolist (made '(nil t))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (when made (apply techo-tree-test-link args))
                   (error "Stopped midway"))))
        (should-error (techo-tree-hard-link-refusal dir)))
      (should-not (techo-tree-test-names dir)))
    (let ((delete (symbol-function 'delete-file)) (calls 0))
      (cl-letf (((symbol-function 'delete-file)
                 (lambda (&rest args)
                   (if (= (cl-incf calls) 1)
                       (signal 'file-error (list "Removing old name" "Busy" (car args)))
                     (apply delete args)))))
        (techo-tree-hard-link-refusal dir))
      (should (= calls 2))
      (should (= (length (techo-tree-test-names dir)) 1)))))

(ert-deftest techo-tree-test-anothers-file-at-the-trials-name-is-kept ()
  "A file another program puts at the second name is not deleted."
  (techo-tree-test-in-dir
    (cl-letf (((symbol-function 'add-name-to-file)
               (lambda (file name &rest _)
                 (techo-tree-test-write name "theirs")
                 (signal 'file-already-exists (list "File exists" file name)))))
      (techo-tree-hard-link-refusal dir))
    (let ((names (techo-tree-test-names dir)))
      (should (= (length names) 1))
      (should (equal (techo-tree-test-bytes (expand-file-name (car names) dir)) "theirs")))))

(provide 'techo-tree-test)

;;; techo-tree-test.el ends here
