;;; probe-responsiveness.el --- What production blocks Emacs for -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice M5 G1.  The client does its work on Emacs's one thread, so each
;; thing it does is a pause for the person.  This probe times those pauses
;; over the production code, byte-compiled, with many Notes at rest, and
;; prints a table.  It fails on no figure: the limit is judged by a later
;; slice.  It does fail when what it timed is not what it says: a poll that
;; asked for no page, a Note not at rest, a save that sent nothing.
;;
;; The rows:
;;
;; - the poll tick, up to its request (`techo-sync--poll-timer');
;; - the answer to an empty page;
;; - the pump with nothing due;
;; - a save of one small Note while another request is out, so that nothing
;;   is sent, and one that is sent;
;; - the status list's rows, none at rest;
;; - a drawing of the marks of one Note's buffer;
;; - the longest piece of a sweep, which judges every record (slice M5 G4);
;; - the restart, a store opened that an earlier session left;
;; - the longest piece of the sweep that restart leaves for later, which
;;   checks every file (slice M5 G5).
;;
;; Each is run `techo-probe-pause-runs' times at each size, first with the
;; store in memory and the files in the temporary directory (in the
;; container a file system in memory too), then with both on the disk this
;; repository is on, every sync to the disk done: batch Emacs leaves a
;; file's own out unless told (.plans/traps.md).
;;
;; The Notes.  The first two are made by the production code: a save, its
;; create, the server's answer.  The rest are the first one's record with
;; its node ID, its request ID, its file's name and hash put in, beside a
;; real file.  That the copies are honest is checked, not supposed: the
;; second Note's record, made the same way from the first's, is the one
;; production made; the status list has no row; the pump sends nothing; a
;; restart names no file as changed.
;;
;; The columns: WALL is the time the person waits.  COLLECT is the part of
;; it in garbage collections, none forced, and how many.  CPU is this
;; process's processor time less those, so the other processes of a loaded
;; machine and the waits for the disk are not in it.  Each is the least
;; and the worst of the runs, by itself.
;;
;; The length of the files' names is printed: till slice M5 G5 the restart
;; read the whole list of them for each record, and took longer the longer
;; they were.  TMPDIR sets the directory of the first table's.
;;
;; Left out: the network, a person's own configuration, native
;; compilation, a screen, and a disk cache that is cold.  The bodies are
;; 2 KB; no large Note, no Task file.  No row writes a Note's file as the
;; worker does, so the sync of a directory is in none.
;;
;; `make probe-responsiveness' runs it.  TECHO_PROBE_SIZES="200 2000" is
;; how many Notes.

;;; Code:

(require 'bytecomp)
(require 'cl-lib)
(require 'org)
(require 'org-id)
(require 'seq)
(require 'subr-x)
(require 'vc-hooks)

(defconst techo-probe-pause-root
  (file-name-directory (directory-file-name (file-name-directory (or load-file-name buffer-file-name))))
  "The repository's root.")

(defconst techo-probe-pause-files
  '("techo-http" "techo-machine" "techo-note" "techo-pieces" "techo-queue" "techo-store"
    "techo-tags" "techo-tree" "techo-sync")
  "The production files, each after those it needs.")

(defconst techo-probe-pause-runs 5
  "How many times each thing is timed.")

(defconst techo-probe-pause-rows
  '("poll tick, to its request" "answer to an empty page" "pump, nothing due"
    "save, nothing sent" "save, and its request" "status list's rows"
    "marks of one Note drawn" "sweep's longest piece" "restart, a store opened"
    "restart's longest piece")
  "The table's rows, in its order.")

(defconst techo-probe-pause-limit 0.05
  "Seconds a pause may take before a line names it.  Nothing fails on it.")

(defconst techo-probe-pause-account "0193e000-0000-7000-8000-00000000000a"
  "The account of the store on the disk.")

(declare-function techo-sync-reset "techo-sync")

(defvar techo-probe-pause-scratch nil
  "The scratch directories of this run there now.")

(defconst techo-probe-pause-old 3600
  "Seconds after which a directory on the disk is taken for a killed run's.")

(defun techo-probe-pause-scratch (prefix)
  "Make a scratch directory, its name PREFIX and more, and return its name.
It goes when the run ends, and when SIGINT, SIGTERM or SIGHUP ends Emacs
\(`techo-probe-pause-sweep').  SIGKILL leaves it, and so may a signal
that meets Emacs in its own code, which then aborts.  One on the disk,
under .plans/, is git-ignored, and a run an hour later removes it."
  (let ((dir (make-temp-file prefix t)))
    (push dir techo-probe-pause-scratch)
    dir))

(defun techo-probe-pause-sweep ()
  "End the session, then remove this run's scratch directories.
In that order: the store refuses to have its lock's file deleted while it
is held."
  (when (fboundp 'techo-sync-reset) (ignore-errors (techo-sync-reset)))
  (dolist (dir techo-probe-pause-scratch)
    (ignore-errors (delete-directory dir t)))
  (setq techo-probe-pause-scratch nil))

(defun techo-probe-pause-sweep-old ()
  "Remove what a killed run left on the disk, but not what may be in use now."
  (dolist (dir (file-expand-wildcards (expand-file-name ".plans/probe-pause-*"
                                                        techo-probe-pause-root)))
    (when (time-less-p techo-probe-pause-old
                       (time-since (file-attribute-modification-time (file-attributes dir))))
      (delete-directory dir t))))

;; A signal that ends Emacs runs no `unwind-protect', but runs this.
(add-hook 'kill-emacs-hook #'techo-probe-pause-sweep)

(defun techo-probe-pause-load ()
  "Byte-compile the production files into a scratch directory; load them from it."
  (let ((scratch (techo-probe-pause-scratch "techo-probe-pause")))
    (unwind-protect
        (let ((load-path (cons scratch load-path)) (byte-compile-verbose nil))
          (dolist (name techo-probe-pause-files)
            (let ((source (expand-file-name (concat name ".el") scratch)))
              (copy-file (expand-file-name (concat name ".el") techo-probe-pause-root) source)
              (unless (byte-compile-file source) (error "%s did not compile" name))
              (load (concat source "c") nil t t))))
      (techo-probe-pause-sweep))))

;; No native code is made meanwhile, in the background, on the same cores.
(setq native-comp-jit-compilation nil)
(techo-probe-pause-load)

(defvar techo-data-directory)
(defvar techo-directory)
(defvar techo-http-transport)
(defvar techo-mode)
(defvar techo-note-sync-function)
(defvar techo-sync--feed)
(defvar techo-sync--key)
(defvar techo-sync--key-server)
(defvar techo-sync--out)
(defvar techo-sync--store)
(defvar techo-sync-allow-plain-http)
(defvar techo-sync-log)
(defvar techo-sync-poll-interval)
(defvar techo-sync-server)
(defvar techo-marks--words)
(declare-function techo-marks--redraw "techo-sync")
(declare-function techo-store-ids "techo-store" (store))
(declare-function techo-store-ids-not-at-rest "techo-store" (store))
(declare-function techo-store-put-sync "techo-store" (store sync))
(declare-function techo-store-record "techo-store" (store id))
(declare-function techo-store-set-field "techo-store" (store name value))
(declare-function techo-store-call-in-transaction "techo-store" (store function))
(declare-function techo-sync--feed-want "techo-sync")
(declare-function techo-sync--mode-settle "techo-sync" (buffer))
(declare-function techo-sync--open "techo-sync")
(declare-function techo-sync--opened "techo-sync" (store lock account))
(declare-function techo-sync--poll-timer "techo-sync")
(declare-function techo-sync--pump "techo-sync")
(declare-function techo-sync--pump-timer "techo-sync")
(declare-function techo-sync--put-record "techo-sync" (id record &optional awake))
(declare-function techo-sync--sweep "techo-sync")
(declare-function techo-pieces-cancel "techo-pieces" (name))
(declare-function techo-pieces-there-p "techo-pieces" (name))
(declare-function techo-pieces--timer "techo-pieces")
(declare-function techo-sync--status-now "techo-sync")
(declare-function techo-sync-record "techo-sync" (id))
(declare-function techo-sync-saved "techo-sync" (file))
(declare-function techo-sync-uuid "techo-sync" (&optional milliseconds))

(defun techo-probe-pause-check (condition format-string &rest args)
  "Signal unless CONDITION, with FORMAT-STRING and ARGS."
  (unless condition (error "%s" (apply #'format format-string args))))

;;;; The fake wire

(defvar techo-probe-pause-wire nil
  "The one request out, (REQUEST . CALLBACK), or nil.")

(defun techo-probe-pause-transport (request callback)
  "Keep REQUEST and CALLBACK till the probe answers."
  (techo-probe-pause-check (null techo-probe-pause-wire) "Two requests out")
  (setq techo-probe-pause-wire (cons request callback)))

(defun techo-probe-pause-out (method part)
  "Fail unless the request out is METHOD, PART in its URL; nil for none out."
  (let ((request (car techo-probe-pause-wire)))
    (techo-probe-pause-check (if method (and (equal (plist-get request :method) method)
                                             (string-search part (plist-get request :url)))
                               (null request))
                             "Expected %s %s on the wire: %S" method part
                             (and request (list (plist-get request :method)
                                                (plist-get request :url))))))

(defun techo-probe-pause-answer (status json)
  "Answer the request out with STATUS and JSON, its request ID echoed."
  (pcase-let* ((`(,request . ,callback) techo-probe-pause-wire)
               (rid (cdr (assoc "Techo-Request-Id" (plist-get request :headers)))))
    (setq techo-probe-pause-wire nil)
    (funcall callback (list :status status
                            :headers (and rid (list (cons "techo-request-id" rid)))
                            :body (decode-coding-string (json-serialize json) 'utf-8)))))

(defconst techo-probe-pause-page '((items . []) (cursor . "c0") (latest . ((seq . 0))))
  "An empty page: nothing changed.")

(defun techo-probe-pause-node (n revision body)
  "Return Note N at REVISION with BODY, as the server sends one."
  `((id . ,(techo-probe-pause-id n)) (kind . "note") (state . "active") (parent . :null)
    (title . "A Note") (body . ,body) (content_type . "text/org")
    (props . ,(make-hash-table)) (tags . []) (revision . ,revision) (created . 1)
    (updated . ,revision)))

;;;; The Notes

(defun techo-probe-pause-id (n)
  "Return the node ID of Note N."
  (format "019ae000-0000-7000-8000-%012d" n))

(defun techo-probe-pause-file (n)
  "Return the truename of Note N's file."
  (expand-file-name (format "n%05d.org" n) (file-truename default-directory)))

(defun techo-probe-pause-body (&optional word)
  "Return a body of 2 KB: headings, prose in lines, WORD in its first line."
  (let ((line "The pears by the wall are ripe before the plums, most years.\n"))
    (concat "* " (or word "Apples") "\n"
            (mapconcat (lambda (heading) (concat heading (apply #'concat (make-list 11 line))))
                       '("" "* Pears\n" "** Plums\n") ""))))

(defun techo-probe-pause-text (n &optional word)
  "Return the text of Note N's file, WORD in its body."
  (concat ":PROPERTIES:\n:ID: " (techo-probe-pause-id n) "\n:TECHO_KIND: note\n"
          ":TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: A Note\n" (techo-probe-pause-body word)))

(defun techo-probe-pause-write (n &optional word)
  "Write Note N's file, WORD in its body, as the person's save does."
  (let ((coding-system-for-write 'utf-8-unix))
    (write-region (techo-probe-pause-text n word) nil (techo-probe-pause-file n) nil 'silent)))

(defun techo-probe-pause-make (n)
  "Have production make Note N: its save, its create, the server's answer."
  (techo-probe-pause-write n)
  (techo-sync-saved (techo-probe-pause-file n))
  ;; A create too is a PUT, at the node's own ID.
  (techo-probe-pause-out "PUT" (techo-probe-pause-id n))
  (techo-probe-pause-answer 201 (techo-probe-pause-node n 1 (techo-probe-pause-body)))
  (techo-probe-pause-out nil nil))

(defun techo-probe-pause-mapped (tree strings)
  "Return a copy of TREE, lists and vectors, by STRINGS, an alist of whole strings."
  (cond ((stringp tree) (or (cdr (assoc tree strings)) tree))
        ((consp tree) (cons (techo-probe-pause-mapped (car tree) strings)
                            (techo-probe-pause-mapped (cdr tree) strings)))
        ((vectorp tree) (vconcat (mapcar (lambda (each) (techo-probe-pause-mapped each strings))
                                         tree)))
        (t tree)))

(defun techo-probe-pause-copied (record n rid)
  "Return RECORD, Note 0's at rest, as Note N's, its create's request ID RID."
  (let ((hash (secure-hash 'sha256 (encode-coding-string (techo-probe-pause-text n) 'utf-8))))
    (techo-probe-pause-mapped
     record (list (cons (techo-probe-pause-id 0) (techo-probe-pause-id n))
                  (cons (techo-probe-pause-file 0) (techo-probe-pause-file n))
                  (cons (plist-get record :hash) hash)
                  (cons (car (plist-get record :ids)) rid)))))

(defun techo-probe-pause-fill (size)
  "Have SIZE Notes at rest in the session's store, each enrolled, with its file."
  (techo-probe-pause-make 0)
  (techo-probe-pause-make 1)
  (let* ((first (techo-sync-record (techo-probe-pause-id 0)))
         (second (techo-sync-record (techo-probe-pause-id 1)))
         (copied (techo-probe-pause-copied first 1 (car (plist-get second :ids)))))
    ;; `:live' counts the events of a session: the one thing not alike.
    (techo-probe-pause-check
     (equal (plist-put (copy-sequence copied) :live nil)
            (plist-put (copy-sequence second) :live nil))
     "A copied record is not as production makes it:\n%S\n%S" copied second)
    (techo-store-call-in-transaction
     techo-sync--store
     (lambda ()
       (cl-loop for n from 2 below size
                do (techo-probe-pause-write n)
                ;; As the shell puts one: marked at rest, with its file.
                (techo-sync--put-record (techo-probe-pause-id n)
                                        (techo-probe-pause-copied first n (techo-sync-uuid))))
       (techo-store-set-field techo-sync--store :enrolled
                              (cl-loop for n from 0 below size
                                       collect (techo-probe-pause-file n))))))
  (techo-probe-pause-check (= size (length (techo-store-ids techo-sync--store)))
                           "Not %d records" size)
  (techo-probe-pause-check (null (techo-store-ids-not-at-rest techo-sync--store))
                           "A Note is not marked at rest"))

;;;; Timing

(defun techo-probe-pause-time (function)
  "Call FUNCTION; return (WALL CPU COLLECT COLLECTIONS), seconds and a count."
  (let ((collect gc-elapsed) (count gcs-done) (cpu (float-time (get-internal-run-time)))
        (wall (float-time)))
    (funcall function)
    (let ((wall (- (float-time) wall)) (cpu (- (float-time (get-internal-run-time)) cpu))
          (collect (- gc-elapsed collect)))
      (list wall (max 0.0 (- cpu collect)) collect (- gcs-done count)))))

(defun techo-probe-pause-range (timed place &optional counts)
  "Return the least and the worst of PLACE in TIMED, in ms, or as COUNTS are."
  (let ((values (mapcar (lambda (run) (nth place run)) timed)))
    (if counts (format "%d-%d" (apply #'min values) (apply #'max values))
      (format "%.1f-%.1f" (* 1000 (apply #'min values)) (* 1000 (apply #'max values))))))

(defun techo-probe-pause-runs (times)
  "Time what a session does, in the session open; push each run on TIMES.
TIMES is a hash table, a row's name to its runs."
  (let ((time (lambda (name function)
                (push (techo-probe-pause-time function) (gethash name times)))))
    (dotimes (run techo-probe-pause-runs)
      (funcall time "poll tick, to its request" #'techo-sync--poll-timer)
      (techo-probe-pause-out "GET" "/v1/changes?")
      (funcall time "answer to an empty page"
               (lambda () (techo-probe-pause-answer 200 techo-probe-pause-page)))
      (techo-probe-pause-out nil nil)
      (funcall time "pump, nothing due" #'techo-sync--pump)
      (techo-probe-pause-out nil nil)
      ;; Another request out: the save is taken, and waits.
      (techo-sync--feed-want)
      (techo-sync--pump)
      (techo-probe-pause-out "GET" "/v1/changes?")
      (let* ((n 2) (word (format "Waits%d" run)) (revision (+ 2 run)))
        (techo-probe-pause-write n word)
        (funcall time "save, nothing sent"
                 (lambda () (techo-sync-saved (techo-probe-pause-file n))))
        (techo-probe-pause-out "GET" "/v1/changes?")
        (techo-probe-pause-answer 200 techo-probe-pause-page)
        (techo-probe-pause-out "PUT" (techo-probe-pause-id n))
        (techo-probe-pause-answer 200 (techo-probe-pause-node n revision
                                                              (techo-probe-pause-body word))))
      (let* ((n 3) (word (format "Goes%d" run)) (revision (+ 2 run)))
        (techo-probe-pause-write n word)
        (funcall time "save, and its request"
                 (lambda () (techo-sync-saved (techo-probe-pause-file n))))
        (techo-probe-pause-out "PUT" (techo-probe-pause-id n))
        (techo-probe-pause-answer 200 (techo-probe-pause-node n revision
                                                              (techo-probe-pause-body word))))
      (techo-probe-pause-out nil nil)
      (funcall time "status list's rows"
               (lambda ()
                 (let ((rows (techo-sync--status-now)))
                   (techo-probe-pause-check (null rows) "Not at rest: %S" (car rows))))))
    (let ((buffer (find-file-noselect (techo-probe-pause-file 4))))
      (unwind-protect
          (with-current-buffer buffer
            (techo-sync--mode-settle buffer)
            (techo-probe-pause-check techo-mode "The Note's buffer has no techo-mode")
            (dotimes (_ techo-probe-pause-runs)
              (funcall time "marks of one Note drawn" #'techo-marks--redraw)
              (techo-probe-pause-check
               (string-search "links 0 out" (or techo-marks--words ""))
               "No mark drawn: %S" techo-marks--words)))
        (kill-buffer buffer)))))

(defun techo-probe-pause-longest ()
  "Run the sweep there to its end, and return the run of its longest piece."
  (let ((longest nil))
    (while (techo-pieces-there-p 'techo-sync-sweep)
      (let ((run (techo-probe-pause-time #'techo-pieces--timer)))
        (when (or (null longest) (> (car run) (car longest))) (setq longest run))))
    (techo-probe-pause-check longest "No sweep ran")
    longest))

(defun techo-probe-pause-sweeps (times)
  "Time the pieces of the sweep of every record; push each sweep's longest on TIMES."
  (dotimes (_ techo-probe-pause-runs)
    ;; The first poll asked for one already.
    (techo-pieces-cancel 'techo-sync-sweep)
    (techo-sync--sweep)
    (push (techo-probe-pause-longest) (gethash "sweep's longest piece" times))))

(defun techo-probe-pause-restarts (times)
  "Time the restart of the session's store; push each run on TIMES.
On the disk the session ends and its store is opened again, its lock
too.  In memory ending it would lose the store: it is taken as one just
opened (`techo-sync--opened')."
  (dotimes (_ techo-probe-pause-runs)
    (setq techo-sync-log nil)
    (when techo-data-directory (techo-sync-reset))
    (push (techo-probe-pause-time
           (if techo-data-directory #'techo-sync--open
             (lambda () (techo-sync--opened techo-sync--store nil nil))))
          (gethash "restart, a store opened" times))
    (push (techo-probe-pause-longest) (gethash "restart's longest piece" times))
    (let ((told (seq-find (lambda (line) (memq (nth 1 line) '(stop wait refused user)))
                          techo-sync-log)))
      (techo-probe-pause-check (null told) "The restart told the person: %S" told))))

(defvar techo-probe-pause-length nil
  "How many characters the file names of the last session had.")

(defun techo-probe-pause-session (size disk)
  "Time a session with SIZE Notes; DISK non-nil: on the disk, each sync done.
Return the runs of each row, a hash table."
  (let* ((dir (file-name-as-directory
               (if disk
                   (techo-probe-pause-scratch
                    (expand-file-name ".plans/probe-pause-" techo-probe-pause-root))
                 (techo-probe-pause-scratch "techo-probe-pause"))))
         (default-directory dir)
         (process-environment (cons (concat "HOME=" dir) process-environment))
         (org-id-locations-file (expand-file-name "org-id-locations"))
         (org-id-locations nil) (org-id-files nil) (org-id--locations-checksum nil)
         ;; The repository's own git is not asked about the files: the
         ;; container has none.
         (make-backup-files nil) (vc-handled-backends nil)
         (write-region-inhibit-fsync (not disk))
         (techo-note-sync-function (if disk techo-note-sync-function #'ignore))
         (techo-data-directory (and disk (expand-file-name "data" dir)))
         (techo-directory (expand-file-name "techo" dir))
         (techo-http-transport #'techo-probe-pause-transport)
         (techo-probe-pause-wire nil)
         (techo-sync-server "http://techo.test") (techo-sync-allow-plain-http t)
         (techo-sync-poll-interval nil)
         (times (make-hash-table :test #'equal)))
    (when disk
      (make-directory techo-data-directory t)
      (make-directory techo-directory)
      (write-region (concat techo-probe-pause-account "\n") nil
                    (expand-file-name "account" techo-data-directory) nil 'silent))
    (unwind-protect
        (progn
          (techo-sync-reset)
          (techo-sync--open)
          (setq techo-sync--key "techo_k" techo-sync--key-server techo-sync-server)
          (techo-store-set-field techo-sync--store :cursor "c0")
          (techo-store-set-field techo-sync--store :seq 0)
          (techo-store-put-sync techo-sync--store
                                (list :synced "00000000000000a0" :left nil :suspect nil
                                      :sends 0 :round 0 :stalled nil))
          (techo-probe-pause-fill size)
          (setq techo-probe-pause-length (length (techo-probe-pause-file 0)))
          (techo-sync--pump)
          (techo-probe-pause-out nil nil)
          (techo-probe-pause-runs times)
          (techo-probe-pause-sweeps times)
          (techo-probe-pause-restarts times)
          times)
      (techo-probe-pause-sweep)
      (cancel-function-timers #'techo-sync--pump-timer))))

(defun techo-probe-pause-disk-kind (dir)
  "Return the name of the file system DIR is on, as `stat' gives it."
  (with-temp-buffer
    (if (eq 0 (ignore-errors (call-process "stat" nil t nil "-f" "-c" "%T" (expand-file-name dir))))
        (string-trim (buffer-string))
      "unknown")))

(defun techo-probe-responsiveness ()
  "Print what each thing blocks Emacs for, with few and with many Notes."
  (let ((began (float-time)) (slow nil)
        (sizes (mapcar #'string-to-number
                       (split-string (or (getenv "TECHO_PROBE_SIZES") "200 2000")))))
    (techo-probe-pause-check (byte-code-function-p (symbol-function 'techo-sync--pump))
                             "The production code is not compiled")
    (techo-probe-pause-check (and sizes (seq-every-p (lambda (size) (>= size 5)) sizes))
                             "TECHO_PROBE_SIZES: at least 5 Notes each")
    (techo-probe-pause-sweep-old)
    (princ (format "RESPONSIVENESS Emacs %s, %d runs each, least-worst, in ms\n" emacs-version
                   techo-probe-pause-runs))
    (dolist (disk '(nil t))
      (princ (format "\nStore %s, files on %s\n" (if disk "on the disk, syncs done" "in memory")
                     (techo-probe-pause-disk-kind
                      (if disk techo-probe-pause-root temporary-file-directory))))
      (princ (format "%-27s %6s %17s %17s %15s %6s\n" "" "Notes" "WALL" "CPU" "COLLECT" "times"))
      (dolist (size sizes)
        (let ((times (techo-probe-pause-session size disk)))
          (dolist (name techo-probe-pause-rows)
            (let* ((runs (gethash name times)) (worst (apply #'max (mapcar #'car runs))))
              (princ (format "%-27s %6d %17s %17s %15s %6s\n" name size
                             (techo-probe-pause-range runs 0) (techo-probe-pause-range runs 1)
                             (techo-probe-pause-range runs 2)
                             (techo-probe-pause-range runs 3 t)))
              (when (> worst techo-probe-pause-limit)
                (push (format "OVER %.0f ms: %s, %d Notes, %s: %.1f ms\n"
                              (* 1000 techo-probe-pause-limit) name size
                              (if disk "disk" "memory") (* 1000 worst))
                      slow))))))
      (princ (format "File names of %d characters\n" techo-probe-pause-length)))
    (princ "\n")
    (mapc #'princ (nreverse slow))
    (princ (format "RESPONSIVENESS took %.0f s; nothing fails on a figure yet\n"
                   (- (float-time) began)))))

;;; probe-responsiveness.el ends here
