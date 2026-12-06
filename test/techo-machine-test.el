;;; techo-machine-test.el --- Tests for techo-machine.el -*- lexical-binding: t; -*-

;;; Commentary:

;; Three kinds of check for each table in `techo-machine-machines'.
;;
;; Static: the vocabulary is declared and used, every state is reached
;; from the initial one, no two rows can take the same event, and every
;; effect is a declared one.
;;
;; Replay: every named trace the models export (`.plans/machine_traces.py',
;; written to test/traces/ by `make machine-traces') goes through
;; `techo-machine-step' step by step, with the same next state and the
;; same effects, and every row is used by some step.  A `restore' entry
;; is the model setting the record outside any transition, a crash
;; restoring the saved record or a spec setting a world by hand: the
;; replay takes its state as given.
;;
;; Evidence: every key, each named step and each key of the models' own
;; explorations (test/traces/NAME-explored.json), matches exactly one
;; row, which takes it as the model did, and every row takes some key;
;; every guard literal has a witness, a key it changes the answer for,
;; or keeps its row exclusive; and `.plans/machines.md' names each
;; table's vocabulary.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'seq)

(eval-and-compile
  (defconst techo-machine-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-machine
         (eval-when-compile
           (expand-file-name "../techo-machine.el"
                             techo-machine-test-directory)))

(defvar techo-machine-test-traces
  (expand-file-name "traces" techo-machine-test-directory)
  "The directory holding each machine's exported traces and keys.")

(defvar techo-machine-test-design
  (expand-file-name "../.plans/machines.md" techo-machine-test-directory)
  "The design note whose vocabulary tables these specs hold to the tables.")

(defconst techo-machine-test-needed-literals nil
  "Guard literals no key witnesses, kept for a reason `machines.md' gives.
Each entry is (MACHINE STATE EVENT GUARD LITERAL REASON), GUARD the row's
guard as written.")

(defun techo-machine-test-symbols (strings)
  "Return STRINGS, a list, as interned symbols."
  (mapcar #'intern strings))

(defun techo-machine-test-json (name)
  "Return the file NAME under `techo-machine-test-traces', parsed."
  (with-temp-buffer
    (insert-file-contents (expand-file-name name techo-machine-test-traces))
    (json-parse-buffer :object-type 'plist :array-type 'list)))

(defun techo-machine-test-key (step)
  "Return STEP, a plist of strings, as a plist of symbols."
  (list :state (intern (plist-get step :state))
        :event (intern (plist-get step :event))
        :facts (techo-machine-test-symbols (plist-get step :facts))
        :next (intern (plist-get step :next))
        :effects (techo-machine-test-symbols (plist-get step :effects))))

(defun techo-machine-test-load (machine)
  "Return the traces exported for MACHINE, each a plist.
A trace has a :name and its :steps.  A step is a key as
`techo-machine-test-key' returns it, or (:restore STATE :why WHY)."
  (let ((data (techo-machine-test-json
               (format "%s.json" (plist-get machine :name)))))
    (should (equal (plist-get data :machine)
                   (symbol-name (plist-get machine :name))))
    (mapcar
     (lambda (trace)
       (list :name (plist-get trace :name)
             :steps
             (mapcar (lambda (step)
                       (if (plist-member step :restore)
                           (list :restore (intern (plist-get step :restore))
                                 :why (plist-get step :why))
                         (techo-machine-test-key step)))
                     (plist-get trace :steps))))
     (plist-get data :traces))))

(defun techo-machine-test-explored (machine)
  "Return the keys of the explorations of MACHINE's model."
  (let ((data (techo-machine-test-json
               (format "%s-explored.json" (plist-get machine :name)))))
    (should (equal (plist-get data :machine)
                   (symbol-name (plist-get machine :name))))
    (mapcar #'techo-machine-test-key (plist-get data :keys))))

(defun techo-machine-test-named-keys (machine)
  "Return every step of MACHINE's named traces, without their restore entries."
  (seq-remove (lambda (step) (plist-member step :restore))
              (mapcan (lambda (trace) (copy-sequence (plist-get trace :steps)))
                      (techo-machine-test-load machine))))

(defun techo-machine-test-event (key)
  "Return KEY's event as `techo-machine-step' takes it."
  (cons (plist-get key :event) (plist-get key :facts)))

(defun techo-machine-test-outcome (key)
  "Return KEY's outcome, (NEXT . EFFECTS)."
  (cons (plist-get key :next) (plist-get key :effects)))

(defun techo-machine-test-guard-facts (guard)
  "Return the facts GUARD names."
  (mapcar (lambda (literal) (if (consp literal) (cadr literal) literal))
          guard))

(defun techo-machine-test-exclusive-p (machine a b)
  "Return non-nil if guards A and B of MACHINE can never both hold.
Either names a fact the other negates, or each names a different fact
of one of MACHINE's exclusive groups."
  (or (seq-some (lambda (literal)
                  (if (consp literal)
                      (member (cadr literal) b)
                    (member (list 'not literal) b)))
                a)
      (seq-some (lambda (group)
                  (let ((x (seq-intersection a group))
                        (y (seq-intersection b group)))
                    (and x y (not (equal x y)))))
                (plist-get machine :exclusive))))

(defun techo-machine-test-reached (machine)
  "Return the states of MACHINE its rows reach from its initial state."
  (let ((reached (list (plist-get machine :initial)))
        (grew t))
    (while grew
      (setq grew nil)
      (dolist (row (plist-get machine :rows))
        (when (and (memq (nth 0 row) reached)
                   (not (memq (nth 3 row) reached)))
          (push (nth 3 row) reached)
          (setq grew t))))
    reached))

(defun techo-machine-test-replay (machine)
  "Replay MACHINE's exported traces.
Return (FAILURES . USED): a list describing each step the table does
not take as the model did, and the rows the steps used."
  (let ((failures nil)
        (used nil))
    (dolist (trace (techo-machine-test-load machine))
      (let ((state nil)
            (index 0))
        (dolist (step (plist-get trace :steps))
          (setq index (1+ index))
          (if (plist-member step :restore)
              (progn
                (unless (member (plist-get step :why) '("crash" "set by hand"))
                  (push (list (plist-get trace :name) index 'restore
                              (plist-get step :why))
                        failures))
                (setq state (plist-get step :restore)))
            (let* ((want (plist-get step :state))
                   (event (techo-machine-test-event step))
                   (rows (techo-machine--matching-rows machine want event))
                   (got (condition-case err
                            (techo-machine-step machine want event)
                          (techo-machine-error err))))
              (when (and state (not (eq state want)))
                (push (list (plist-get trace :name) index 'continuity
                            state want)
                      failures))
              (unless (equal got (techo-machine-test-outcome step))
                (push (list (plist-get trace :name) index want event
                            :model (techo-machine-test-outcome step)
                            :table got)
                      failures))
              (when (= (length rows) 1)
                (cl-pushnew (car rows) used :test #'eq))
              (setq state (plist-get step :next)))))))
    (cons (nreverse failures) used)))

(defun techo-machine-test-mask (bits facts)
  "Return FACTS as an integer, a bit each, from the table BITS, grown as needed."
  (let ((mask 0))
    (dolist (fact facts mask)
      (setq mask (logior mask (or (gethash fact bits)
                                  (puthash fact (ash 1 (hash-table-count bits))
                                           bits)))))))

(defun techo-machine-test-guard-masks (bits guard)
  "Return GUARD as (NEED . NEVER): masks, from BITS, of the facts it names."
  (cons (techo-machine-test-mask bits (seq-remove #'consp guard))
        (techo-machine-test-mask bits (mapcar #'cadr (seq-filter #'consp guard)))))

(defun techo-machine-test-holds-p (masks facts)
  "Return non-nil if the guard MASKS is true of FACTS, a mask."
  (and (= (logand facts (car masks)) (car masks))
       (zerop (logand facts (cdr masks)))))

(defun techo-machine-test-witness (bits row literal keys)
  "Return a key of KEYS for which LITERAL of ROW decides the answer.
The key matches ROW with LITERAL dropped, does not match ROW, and its
outcome is not ROW's: without LITERAL the row would take it wrongly.
KEYS are ROW's state and event's, each (FACTS . OUTCOME), FACTS a mask
from BITS."
  (let ((guard (techo-machine-test-guard-masks bits (nth 2 row)))
        (rest (techo-machine-test-guard-masks bits (remove literal (nth 2 row))))
        (outcome (cons (nth 3 row) (nth 4 row))))
    (seq-find (lambda (key)
                (and (techo-machine-test-holds-p rest (car key))
                     (not (techo-machine-test-holds-p guard (car key)))
                     (not (equal (cdr key) outcome))))
              keys)))

(defun techo-machine-test-separates-p (machine row literal &optional rows)
  "Return non-nil if MACHINE's ROW needs LITERAL to be exclusive of another row.
Dropping it, ROW could take the same event in the same state as a row it
cannot take it with now.  ROWS are the rows to compare, MACHINE's by
default."
  (let ((rest (remove literal (nth 2 row))))
    (seq-some (lambda (other)
                (and (not (eq other row))
                     (eq (nth 0 other) (nth 0 row))
                     (eq (nth 1 other) (nth 1 row))
                     (not (techo-machine-test-exclusive-p
                           machine rest (nth 2 other)))))
              (or rows (plist-get machine :rows)))))

(defun techo-machine-test-unseen-p (machine bits row literal keys)
  "Return non-nil if MACHINE's ROW needs LITERAL to take only facts met.
Every key of KEYS that holds the rest of ROW's guard holds LITERAL too,
and the rest can hold without it: without LITERAL the row would take
a combination no key has (round 5 of the M1r2 review).  Any fact the
keys of ROW's event hold counts, not only those another row of the
event names (slice M1r3); one they never hold is no fact of the
event's, and a literal of it is needed by nothing.  KEYS are as
`techo-machine-test-witness' takes them, their facts masks from BITS."
  (let* ((rest (remove literal (nth 2 row)))
         (fact (if (consp literal) (cadr literal) literal))
         (opposite (if (consp literal) fact (list 'not fact)))
         (masks (techo-machine-test-guard-masks bits rest))
         (own (techo-machine-test-guard-masks bits (list literal))))
    (and (memq fact (techo-machine-test-event-facts machine (nth 1 row)))
         (not (techo-machine-test-exclusive-p machine rest (list opposite)))
         (seq-every-p (lambda (key)
                        (or (not (techo-machine-test-holds-p masks (car key)))
                            (techo-machine-test-holds-p own (car key))))
                      keys))))

(defvar techo-machine-test--event-facts (make-hash-table :test #'equal)
  "Per machine and event, the facts its keys hold, kept once read.")

(defun techo-machine-test-event-facts (machine event)
  "Return the facts the keys of EVENT in MACHINE hold, in any state.
A fact no key of an event holds is one the export never computes for
it, nor the shell (`.plans/machines.md')."
  (let ((cache (or (gethash (plist-get machine :name) techo-machine-test--event-facts)
                   (let ((facts (make-hash-table :test #'eq)))
                     (dolist (key (techo-machine-test-keys machine))
                       (dolist (fact (plist-get key :facts))
                         (cl-pushnew fact (gethash (plist-get key :event) facts))))
                     (puthash (plist-get machine :name) facts
                              techo-machine-test--event-facts)))))
    (gethash event cache)))

(defun techo-machine-test-free (machine row)
  "Return the facts MACHINE's ROW does not decide.
Those of the table's facts any key of ROW's event holds that ROW's guard
neither names nor rules out by an exclusive group, whether or not a row
of the event names them (slice M1r3)."
  (let ((named (techo-machine-test-guard-facts (nth 2 row)))
        (out nil))
    (dolist (fact (seq-intersection (plist-get machine :facts)
                                    (techo-machine-test-event-facts machine (nth 1 row))))
      (unless (or (memq fact named)
                  (techo-machine-test-exclusive-p machine (nth 2 row) (list fact)))
        (push fact out)))
    (sort out #'string<)))

(defun techo-machine-test-neighbours (machine)
  "Return each unmet neighbour of a key of MACHINE that some row takes.
A neighbour is a key with one of its event's facts turned the other
way: its state, event and facts are no key's, named or explored, and
it holds at most one fact of each exclusive group.  No model met it,
so no row may take it (round 5 of the M1r2 review; slice M1r3 found
the rows of many answers taking such a neighbour of the restore mark's
facts)."
  (let* ((keys (techo-machine-test-keys machine))
         (bits (make-hash-table :test #'eq))
         (met (make-hash-table :test #'equal))
         (rows (make-hash-table :test #'equal))
         (out nil))
    ;; A set of facts is an integer, a bit per fact, so a neighbour is one
    ;; `logxor' away and a guard two masks.
    (cl-flet* ((bit (fact) (or (gethash fact bits)
                               (puthash fact (ash 1 (hash-table-count bits)) bits)))
               (mask (facts) (apply #'logior 0 (mapcar #'bit facts))))
      (dolist (key keys)
        (puthash (list (plist-get key :state) (plist-get key :event)
                       (mask (plist-get key :facts)))
                 t met))
      (dolist (row (plist-get machine :rows))
        (push (list (mask (seq-remove #'consp (nth 2 row)))
                    (mask (mapcar #'cadr (seq-filter #'consp (nth 2 row))))
                    row)
              (gethash (cons (nth 0 row) (nth 1 row)) rows)))
      (let ((groups (mapcar #'mask (plist-get machine :exclusive))))
        (dolist (key keys (delete-dups (nreverse out)))
          (let ((state (plist-get key :state)) (event (plist-get key :event))
                (facts (mask (plist-get key :facts))))
            (dolist (fact (seq-intersection (plist-get machine :facts)
                                            (techo-machine-test-event-facts machine event)))
              (let ((other (logxor facts (bit fact))))
                (unless (or (gethash (list state event other) met)
                            (seq-some (lambda (group)
                                        (> (logcount (logand other group)) 1))
                                      groups))
                  (let ((taking (seq-find (lambda (guard)
                                            (and (= (logand other (nth 0 guard))
                                                    (nth 0 guard))
                                                 (zerop (logand other (nth 1 guard)))))
                                          (gethash (cons state event) rows))))
                    (when taking
                      (push (list state event fact :row (nth 2 (nth 2 taking)))
                            out))))))))))))

(defun techo-machine-test-combinations (machine free)
  "Return how many combinations of FREE MACHINE's exclusive groups allow."
  (let ((n 1)
        (grouped nil))
    (dolist (group (plist-get machine :exclusive))
      (let ((in (seq-intersection free group)))
        (setq n (* n (1+ (length in))))
        (setq grouped (append in grouped))))
    (* n (expt 2 (length (seq-difference free grouped))))))

(defun techo-machine-test-by-pair (keys)
  "Return KEYS in a table by their (STATE . EVENT)."
  (let ((by (make-hash-table :test #'equal)))
    (dolist (key keys by)
      (push key (gethash (cons (plist-get key :state) (plist-get key :event)) by)))))

(defun techo-machine-test-unexplored (machine)
  "Return (STATE EVENT GUARD) for each row of MACHINE wider than its keys.
A row takes every combination of its free facts; each must be one some
key it takes has, so a combination no model met has no row."
  (let ((by (techo-machine-test-by-pair (techo-machine-test-keys machine)))
        (out nil))
    (dolist (row (plist-get machine :rows) (nreverse out))
      (let ((free (techo-machine-test-free machine row))
            (seen nil))
        (dolist (key (gethash (cons (nth 0 row) (nth 1 row)) by))
          (when (techo-machine--guard-holds-p (nth 2 row) (plist-get key :facts))
            (cl-pushnew (sort (seq-intersection free (plist-get key :facts))
                              #'string<)
                        seen :test #'equal)))
        (unless (= (length seen) (techo-machine-test-combinations machine free))
          (push (list (nth 0 row) (nth 1 row) (nth 2 row)) out))))))

(defun techo-machine-test-unwitnessed (machine)
  "Return (STATE EVENT GUARD LITERAL) for each unneeded literal of MACHINE.
A literal is needed when a key witnesses it, when it alone keeps its
row exclusive of another (the static determinism spec then holds it),
or when it keeps the row off a combination of facts no model met."
  (let ((by (techo-machine-test-by-pair (techo-machine-test-keys machine)))
        (bits (make-hash-table :test #'eq))
        (rows (make-hash-table :test #'equal))
        (out nil))
    (dolist (row (plist-get machine :rows))
      (push row (gethash (cons (nth 0 row) (nth 1 row)) rows)))
    (maphash (lambda (pair keys)
               (puthash pair (mapcar (lambda (key)
                                       (cons (techo-machine-test-mask
                                              bits (plist-get key :facts))
                                             (techo-machine-test-outcome key)))
                                     keys)
                        by))
             by)
    (dolist (row (plist-get machine :rows) (nreverse out))
      (let ((keys (gethash (cons (nth 0 row) (nth 1 row)) by))
            (others (gethash (cons (nth 0 row) (nth 1 row)) rows)))
        (dolist (literal (nth 2 row))
          (unless (or (techo-machine-test-witness bits row literal keys)
                      (techo-machine-test-separates-p machine row literal others)
                      (techo-machine-test-unseen-p machine bits row literal keys))
            (push (list (nth 0 row) (nth 1 row) (nth 2 row) literal) out)))))))

(defun techo-machine-test-design-region (marker)
  "Return the text of `machines.md' between <!-- MARKER --> and <!-- end -->."
  (with-temp-buffer
    (insert-file-contents techo-machine-test-design)
    (goto-char (point-min))
    (should (search-forward (format "<!-- %s -->" marker) nil t))
    (let ((start (point)))
      (should (search-forward "<!-- end -->" nil t))
      (string-trim (buffer-substring start (match-beginning 0))))))

(defun techo-machine-test-backquoted (text)
  "Return the symbols TEXT names between backquotes, in order."
  (let ((out nil)
        (start 0))
    (while (string-match "`\\([^`]+\\)`" text start)
      (push (intern (match-string 1 text)) out)
      (setq start (match-end 0)))
    (nreverse out)))

(defun techo-machine-test-keys (machine)
  "Return every key of MACHINE, the named ones first, then the explored."
  (append (techo-machine-test-named-keys machine)
          (techo-machine-test-explored machine)))

(defun techo-machine-test-untaken (machine)
  "Return each key MACHINE takes with no row, two, or another outcome."
  (let ((wrong nil))
    (dolist (key (techo-machine-test-keys machine) (nreverse wrong))
      (let ((rows (techo-machine--matching-rows
                   machine (plist-get key :state)
                   (techo-machine-test-event key))))
        (unless (and rows (null (cdr rows))
                     (equal (cons (nth 3 (car rows)) (nth 4 (car rows)))
                            (techo-machine-test-outcome key)))
          (push (list key :rows rows) wrong))))))

(defun techo-machine-test-unused-rows (machine)
  "Return the rows of MACHINE no key takes, named or explored."
  (let ((used nil))
    (dolist (key (techo-machine-test-keys machine))
      (dolist (row (techo-machine--matching-rows
                    machine (plist-get key :state)
                    (techo-machine-test-event key)))
        (cl-pushnew row used :test #'eq)))
    (seq-remove (lambda (row) (memq row used)) (plist-get machine :rows))))

(defun techo-machine-test-listed (name)
  "Return the allow-listed literals of the machine named NAME, as unwitnessed."
  (mapcar (lambda (entry) (seq-take (cdr entry) 4))
          (seq-filter (lambda (entry) (eq (car entry) name))
                      techo-machine-test-needed-literals)))

(defun techo-machine-test-design-vocabulary (name)
  "Return (STATES . EVENTS) as `machines.md' names them for machine NAME.
STATES is the States row's symbols in order; EVENTS, those of every row
naming events or answers."
  (let* ((rows (split-string (techo-machine-test-design-region
                              (format "vocabulary %s" name))
                             "\n" t))
         (states (seq-find (lambda (r) (string-prefix-p "| States |" r)) rows))
         (events (seq-filter (lambda (r)
                               (string-match-p "| .*[Ee]vent\\|| Answers" r))
                             rows)))
    (cons (techo-machine-test-backquoted states)
          (mapcan #'techo-machine-test-backquoted events))))

(defmacro techo-machine-test-define (name)
  "Define the ERT specs for the machine named NAME."
  (let ((machine `(seq-find (lambda (m) (eq (plist-get m :name) ',name))
                            techo-machine-machines)))
    `(progn
       (ert-deftest ,(intern (format "techo-machine-%s-rows-well-formed" name))
           ()
         ,(format "Every row of %s names declared states, events and facts."
                  name)
         (let ((m ,machine))
           (dolist (row (plist-get m :rows))
             (should (= (length row) 5))
             (should (memq (nth 0 row) (plist-get m :states)))
             (should (memq (nth 1 row) (plist-get m :events)))
             (should (memq (nth 3 row) (plist-get m :states)))
             (dolist (literal (nth 2 row))
               (should (or (symbolp literal)
                           (and (eq (car-safe literal) 'not)
                                (= (length literal) 2)
                                (symbolp (cadr literal))))))
             (dolist (fact (techo-machine-test-guard-facts (nth 2 row)))
               (should (memq fact (plist-get m :facts)))))
           (dolist (group (plist-get m :exclusive))
             (dolist (fact group)
               (should (memq fact (plist-get m :facts)))))))
       (ert-deftest ,(intern (format "techo-machine-%s-vocabulary-used" name))
           ()
         ,(format "Every state, event and fact %s declares is in a row." name)
         (let* ((m ,machine)
                (rows (plist-get m :rows)))
           (should (equal (seq-difference (plist-get m :states)
                                          (append (mapcar #'car rows)
                                                  (mapcar (lambda (r) (nth 3 r))
                                                          rows)))
                          nil))
           (should (equal (seq-difference (plist-get m :events)
                                          (mapcar #'cadr rows))
                          nil))
           (should (equal (seq-difference
                           (plist-get m :facts)
                           (mapcan (lambda (r)
                                     (techo-machine-test-guard-facts (nth 2 r)))
                                   (copy-tree rows)))
                          nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-reachable" name)) ()
         ,(format "Every state of %s is reached from its initial state." name)
         (let ((m ,machine))
           (should (memq (plist-get m :initial) (plist-get m :states)))
           (should (equal (seq-difference (plist-get m :states)
                                          (techo-machine-test-reached m))
                          nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-deterministic" name)) ()
         ,(format "No two rows of %s can take one event in one state." name)
         (let ((m ,machine)
               (clashes nil))
           (let ((rows (plist-get m :rows)))
             (while rows
               (let ((a (car rows)))
                 (dolist (b (cdr rows))
                   (when (and (eq (nth 0 a) (nth 0 b))
                              (eq (nth 1 a) (nth 1 b))
                              (not (techo-machine-test-exclusive-p
                                    m (nth 2 a) (nth 2 b))))
                     (push (list a b) clashes))))
               (setq rows (cdr rows))))
           (should (equal clashes nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-effects-declared" name))
           ()
         ,(format "Every effect of %s is declared, and each is used." name)
         (let* ((m ,machine)
                (used (mapcan (lambda (r) (copy-sequence (nth 4 r)))
                              (plist-get m :rows))))
           (should (equal (seq-difference used (plist-get m :effects)) nil))
           (should (equal (seq-difference (plist-get m :effects) used) nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-replay" name)) ()
         ,(format "Every named trace of %s's model replays through the table."
                  name)
         (should (equal (car (techo-machine-test-replay ,machine)) nil)))
       (ert-deftest ,(intern (format "techo-machine-%s-rows-exercised" name)) ()
         ,(format "Every row of %s takes some named step or explored key."
                  name)
         (should (equal (techo-machine-test-unused-rows ,machine) nil)))
       (ert-deftest ,(intern (format "techo-machine-%s-every-key-taken" name))
           ()
         ,(format "Every key of %s, named or explored, is one row's alone."
                  name)
         (should (equal (techo-machine-test-untaken ,machine) nil)))
       (ert-deftest ,(intern (format "techo-machine-%s-no-row-guesses" name))
           ()
         ,(format "No row of %s takes facts no model met together." name)
         (should (equal (techo-machine-test-unexplored ,machine) nil)))
       (ert-deftest ,(intern (format "techo-machine-%s-events-name-their-facts" name))
           ()
         ,(format "Each event of %s names in its rows the facts its keys hold." name)
         ;; The shell stops a step whose event's rows name none of a fact
         ;; it computed (`techo-sync--event-facts'): a fact the models
         ;; never compute for that event.
         (let ((m ,machine) (named (make-hash-table :test #'eq)) (wrong nil))
           (dolist (row (plist-get m :rows))
             (dolist (fact (techo-machine-test-guard-facts (nth 2 row)))
               (cl-pushnew fact (gethash (nth 1 row) named))))
           (dolist (event (plist-get m :events))
             (let ((held (techo-machine-test-event-facts m event))
                   (rows (gethash event named)))
               (unless (and (null (seq-difference held rows))
                            (null (seq-difference rows held)))
                 (push (list event :unnamed (seq-difference held rows)
                             :unheld (seq-difference rows held))
                       wrong))))
           (should (equal wrong nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-no-row-for-an-unmet-neighbour"
                                     name))
           ()
         ,(format "No row of %s takes a key's unmet one-fact neighbour." name)
         (should (equal (techo-machine-test-neighbours ,machine) nil)))
       (ert-deftest ,(intern
                      (format "techo-machine-%s-literals-witnessed" name))
           ()
         ,(format "Every guard literal of %s changes the answer for some key."
                  name)
         (let ((unwitnessed (techo-machine-test-unwitnessed ,machine))
               (listed (techo-machine-test-listed ',name)))
           (should (equal (seq-difference unwitnessed listed) nil))
           (should (equal (seq-difference listed unwitnessed) nil))))
       (ert-deftest ,(intern (format "techo-machine-%s-design-vocabulary" name))
           ()
         ,(format "machines.md names %s's states and events as the table does."
                  name)
         (let ((m ,machine)
               (named (techo-machine-test-design-vocabulary ',name)))
           (should (equal (car named) (plist-get m :states)))
           (should (equal (sort (cdr named) #'string<)
                          (sort (copy-sequence (plist-get m :events))
                                #'string<))))))))

(techo-machine-test-define create)
(techo-machine-test-define upload)
(techo-machine-test-define queue)
(techo-machine-test-define sync)

(ert-deftest techo-machine-every-machine-is-tested ()
  "Each machine in `techo-machine-machines' has its replay test."
  (dolist (m techo-machine-machines)
    (should (ert-test-boundp
             (intern (format "techo-machine-%s-replay" (plist-get m :name)))))))

(ert-deftest techo-machine-undefined-pair-signals ()
  "A state and event no row takes signals `techo-machine-no-transition'."
  (should (equal (should-error (techo-machine-step techo-machine-create
                                                   'empty '(head live))
                               :type 'techo-machine-no-transition)
                 '(techo-machine-no-transition create empty (head live))))
  (should-error (techo-machine-step techo-machine-create 'nowhere 'capture)
                :type 'techo-machine-no-transition))

(ert-deftest techo-machine-two-rows-signal ()
  "Two rows that both take an event signal `techo-machine-ambiguous'."
  (let ((m '(:name toy :rows ((a go () b (x)) (a go (fast) c (y))))))
    (should (equal (techo-machine-step m 'a 'go) '(b x)))
    (should-error (techo-machine-step m 'a '(go fast))
                  :type 'techo-machine-ambiguous)))

(ert-deftest techo-machine-guards ()
  "A guard holds when each fact it names holds and each it negates does not."
  (let ((m '(:name toy :rows ((a go (fast (not late)) b (x))
                              (a go ((not fast)) c ())))))
    (should (equal (techo-machine-step m 'a '(go fast)) '(b x)))
    (should (equal (techo-machine-step m 'a 'go) '(c)))
    (should-error (techo-machine-step m 'a '(go fast late))
                  :type 'techo-machine-no-transition)))

(ert-deftest techo-machine-step-is-pure ()
  "A step changes neither the table nor its event; its effects are fresh."
  (let* ((before (copy-tree techo-machine-create))
         (event (list 'capture))
         (result (techo-machine-step techo-machine-create 'empty event)))
    (should (consp (cdr result)))
    (setcar (cdr result) 'changed)
    (setcdr (cdr result) nil)
    (should (equal techo-machine-create before))
    (should (equal event '(capture)))))

(provide 'techo-machine-test)

;;; techo-machine-test.el ends here
