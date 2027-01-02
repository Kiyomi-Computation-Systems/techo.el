;;; techo-e2e.el --- One Note, end to end, against a real Techo server -*- lexical-binding: t; -*-

;;; Commentary:

;; `test/check-e2e.py' runs this in batch Emacs, against a disposable
;; Techo server at the pin, through its measuring proxy, once per
;; transport.  It is the round trip of slice 0k (`.plans/one-note.md'):
;; log in; a second session from the stored key; enrol a Note whose
;; text is in every script; a save creates it; a later save replaces
;; it; a remote edit polled from `/v1/changes' is written into the
;; closed file, byte for byte; a server value that only normalises
;; differently sends nothing; then every stop, a Note held back while
;; another's change is applied and caught up once freed (M2a1a), a
;; Note open in an unmodified buffer that takes the server's version
;; into it (M2b1), the race of a save against the feed's read, the
;; feed's wire facts and the measurements.
;;
;; Every check is named.  The first that fails prints "E2E FAILED" and
;; Emacs exits 1.  At the end one line, "TECHO_E2E_RESULT {json}",
;; carries what was measured.  "The other device" is a second key of
;; the same account, talking to the server directly.
;;
;; The restore mark (slice M1r3): a new store holds no mark, so its
;; sync is due from the start, and its own read, sent once signed in,
;; gives the first mark before any write; then a real `techo restore', twice, the second behind a
;; proxy that strips the mark from the sync's own read; the harness's
;; proxy runs them (`techo-e2e-control').  A known gap, a right end not
;; reached yet, is printed "E2E KNOWN GAP" and counted apart, never as
;; a pass; once reached, it fails the run until it is made a check.
;;
;; Starting again (slice M2a2): a slice-8 cursor's 410 (what this build
;; does, not the guide's promise) starts the feed again, `latest' then a
;; read of each Note at rest then the page, and so does every restore
;; the sync learns; an edit of a Note at rest waits for that read.  A
;; fourth restore, which the feed's page shows first, leaves each Note
;; confirmed, taken, in review or gone.  The kill sweep plants a
;; slice-8 cursor once.
;;
;; Resolving a review (slice M2b2): keep.org, in review after the first
;; restore, keeps its file, which one PUT sends; r3.org, in review
;; after the fourth, takes the server's version, and nothing is sent.
;;
;; Decide after a final 412 (slice M2b3): m.org's save and the other
;; device's change, on separate lines, merge, and the merge lands; the
;; race's save and a.org's, on the same lines, go to review, which the
;; person resolves after making the file hold both; a.org, moved by
;; the other device while an edit here is unsent, takes the move after
;; its 412: the edit lands on the moved node, and the file's
;; TECHO_PARENT follows (M3b3b).  A 413 the proxy gives with no echo
;; then stops it, its write kept, for the restore phases.
;;
;; Parents from the server (slice M3b3b): mn.org, moved by the other
;; device under mp.org, a Project held here, takes the move by the
;; feed, its TECHO_PARENT naming the Project by its title; an edit then
;; syncs as before.
;;
;; A Note's move (slice M3b4a): vn.org, filed here under a Project, is
;; moved on the server; its answer lost, the same request is replayed;
;; refused for a trashed target, it is retried after the untrash, sent
;; to a parent re-pointed meanwhile, or cancelled, the file agreeing;
;; and a move into a Project whose create the proxy holds waits for it
;; (`techo-e2e-moves').
;;
;; A folder in the server's trash (slice M3b5): tc.org, under a Project
;; the other device trashes, is listed in the trash with it, told once,
;; and still syncs an edit; tn.org filed into the Project is held at its
;; save, saying which folder; untrashed, the row goes, and tn.org saved
;; again is made (`techo-e2e-trashed-folder').
;;
;; Local-only text kept in place (slice M3c1): lt.org's LOGBOOK under a
;; heading and clock after a line stay in its file, byte for byte,
;; through a clock-in that sends nothing, the other device's edit around
;; them, and a 412's merge; the other device never sees them
;; (`techo-e2e-local-text').
;;
;; Notes meet the queue through a seam (slice M3a4): ar.org, archived
;; by the other device, takes its 412's head, and the merge lands in
;; the archived Note; h.org and h2.org, trashed there, hold their
;; edits, send nothing, and are told; untrashed, a resume sends one and
;; a save the other; p2.org's PUT, held at the proxy while the other
;; device trashes it, meets a 412, not a 409; rt.org's refused save is
;; sent again by `techo-sync-retry' with a new request ID; c.org's
;; create, which never left, is cancelled with nothing on the wire.
;;
;; Projects and Journals as files (slice M3b2): pr.org, enrolled as a
;; Project, and jr.org, a Journal by its drawer, are made with their
;; kind and no props; the Journal's TECHO_AT is its file's own and never
;; sent.  The other device edits, trashes and untrashes each: the edit
;; lands in its file, which moves to its local trash and back
;; (`techo-e2e-folders').
;;
;; Undoing a merge (slice M2b4): m.org's merge, landed, is undone: the
;; file holds the person's text again, in review, and nothing is sent
;; till the person resolves, keeping the file, which one PUT sends.
;;
;; The client backs off as a whole (slice M2c2): the proxy fails a run of
;; requests on every route, 503s with `Retry-After', then 500s with none;
;; a.org's save waits them out, one probe at a time, and never stalls.
;;
;; The local trash (slice M2d1): the other device trashes, untrashes and
;; deletes; a closed Note's file moves to NAME_trash and back, and a
;; purged one's stays there; one open in a buffer waits till it is
;; closed; one holding a refused save stays where it is.  The kill
;; sweep's second trip (`techo-e2e-kills-trash-trip') takes a Note
;; through the same, killed after each commit, write and move.
;;
;; The kill sweep crosses a merge: its third trip
;; (`techo-e2e-kills-merge-trip') takes km.org through two merges after
;; a final 412, the second after a request given up, a settle read
;; after a 410 that writes the other device's edit, and a restore whose
;; settle read takes the server's version; killed after each commit and
;; write, and with each applied write's answer lost.  Its fourth trip
;; (`techo-e2e-kills-tags-trip', slice M4a2) writes a tag's stored
;; spelling back, then a line taken out, and has a save follow a tag's
;; rename (`techo-e2e-kills-rename', slice M4a8).  The harness's
;; proxy logs the Note's node requests across the kill; the end checks
;; the order of the writes in it, and the bytes and the revision.
;;
;; The missing list and restore (slice M2d2): a Note's file deleted here
;; is listed, never trashed, and nothing is sent for it; restored, one
;; read brings the server's version back as the file.  The trash trip
;; then deletes and restores rd.org, killed at each step too.
;;
;; Local pre-checks and a Note's props (slice M3a1): the other device
;; sends a request at each limit, or one past it, raw, and the server
;; answers each (`techo-e2e-limits'); a save of l.org one past the
;; title's, the body's or the request's limit puts nothing on the wire,
;; the proxy's log says, and its save at the limit lands.  A TECHO_AT
;; set here reaches the other device; set on both sides, it goes to
;; review and a resolve sends the file's (`techo-e2e-techo-at').  A title
;; changed on both sides is shown, then the server's taken from the view, the
;; person's text kept (`techo-e2e-review-shown', slice M4c1).  A
;; content type the other device made text/markdown is reviewed
;; (`techo-e2e-content-type').  The phases that need a save the server
;; refuses send an empty tag now, which the client does not judge.
;;
;; A body that is not Org (slice M3d2): md.org, made Markdown by the
;; other device, at rest, is written as a read-only source block; a tag
;; changed here, `delete-trailing-whitespace' at its save, goes with the
;; server's body and type byte for byte; an edit of the block made
;; anyway is held and sends nothing; `techo-sync-revert-body' puts the
;; block back, and the next save goes (`techo-e2e-markdown').
;;
;; Contact files (slice M3d8): contacts.org, enrolled as a Contact file,
;; makes Maya at point, her block in a form this build stores otherwise;
;; a title changed here sends no props; the other device's phone is
;; written into her block; her email changed here goes whole; both sides'
;; changes are reviewed, kept and taken (`techo-e2e-contacts').
;;
;; The key's life (slice M3e8b): the keys are listed, this client's
;; marked; the key is rotated, the old secret refused; the other device
;; revokes it, and the next save's 401 drops it; a logout revokes it; each
;; edit kept meanwhile goes once after a login (`techo-e2e-keys').
;;
;; A tag on every node (slice M4a7): renamed on bulk.org, held here, and
;; on two nodes that are not; removed from them, after a save made before
;; it; and a rename the server fails, cancelled, that is sent no more
;; (`techo-e2e-bulk-tags').  A save here that adds the old name while the
;; rename is out goes with the new one, and a write that lands with it
;; after the rename ended is renamed too (`techo-e2e-rewrite', slice M4a8).
;;
;; The poll runs by itself (slice M2c3): the round trip and the kill
;; sweep poll by hand, the interval nil, but for one phase near the end,
;; with the timer on and no call to `techo-sync-poll': an edit of the
;; other device lands in an open buffer, then another through three
;; 503s.  Batch Emacs runs the timer while it waits in
;; `accept-process-output', as every wait here does.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'org-id)
(require 'seq)
(require 'techo-sync)

(defvar techo-e2e-other-key nil "The other device's key.")
(defvar techo-e2e-checks 0 "How many checks passed.")
(defvar techo-e2e-pages nil
  "Each page the shell took, newest first: (:after CURSOR :json PAGE).")
(defvar techo-e2e--after nil
  "The cursor the shell sent its last page request after.")
(defvar techo-e2e--waiting nil
  "Non-nil while waiting for the shell, so gaps are measured.")
(defvar techo-e2e--last-tick nil "When the gap timer last ran.")
(defvar techo-e2e-max-gap 0
  "The longest gap between two gap-timer runs while waiting, in seconds.")
(defvar techo-e2e-save-times nil "Seconds each `techo-sync-saved' took.")
(defvar techo-e2e-measures nil "What was measured, an alist.")
(defvar techo-e2e-sent nil
  "Each request the shell sent, newest first.
\(LABEL METHOD PATH MARK TIME RID H I): TIME is when the shell sent
it, by `float-time'; RID its request ID, H the SHA-256 of its body
\(slice M3a4); I its `If-Match', or nil (slice M3d4).")
(defvar techo-e2e-gaps nil "The known gaps met, newest first: not passes.")

(defconst techo-e2e-scripts
  (concat "café 日本語 " (string #x1F600) " e" (string #x301))
  "Latin, CJK, an emoji and a combining sequence, in every Note's text.")

(define-error 'techo-e2e-failed "End-to-end check failed")

(defun techo-e2e-getenv (name)
  "Return the harness's environment variable TECHO_E2E_NAME."
  (or (getenv (concat "TECHO_E2E_" name)) (error "No TECHO_E2E_%s" name)))

(defmacro techo-e2e-check (name form &rest context)
  "Fail the run, as NAME, unless FORM is true; CONTEXT is printed on failure."
  (declare (indent 1))
  `(if ,form
       (cl-incf techo-e2e-checks)
     (signal 'techo-e2e-failed (list ,name ',form (list ,@context)))))

(defmacro techo-e2e-known-gap (name form &rest context)
  "Record NAME, a known gap: FORM, the right end, does not hold yet.
Once FORM holds the run fails, so the gap's closing is seen and the
gap made a check.  CONTEXT is printed either way."
  (declare (indent 1))
  `(if ,form
       (signal 'techo-e2e-failed (list (concat "a known gap closed: " ,name) ',form
                                       (list ,@context)))
     (push ,name techo-e2e-gaps)
     (princ (format "E2E KNOWN GAP: %s: %S\n" ,name (list ,@context)))))

(defun techo-e2e-measure (key value)
  "Record VALUE as the measurement KEY."
  (push (cons key value) techo-e2e-measures))

(defun techo-e2e-control (what &optional object)
  "Ask the harness's proxy for WHAT, with the JSON OBJECT; return what it said.
`backup' and `restore' name a backup; `strip' a route, or null."
  (let ((answer nil) (deadline (+ (float-time) 150)))
    (techo-http-send
     (techo-http-make-request "POST" (concat (techo-e2e-getenv "URL") "/__e2e/" what)
                              nil (or object '((none . t))))
     (lambda (got) (setq answer got)))
    (while (not answer)
      (when (> (float-time) deadline)
        (signal 'techo-e2e-failed (list "control" 'timed-out what)))
      (accept-process-output nil 0.02))
    (techo-e2e-check (concat "the harness's " what)
      (eql (plist-get answer :status) 200)
      answer)
    (alist-get 'said (techo-http-json answer))))

(defun techo-e2e-sync (key)
  "Return KEY of the shell's sync record of the restore mark."
  (plist-get (techo-store-sync techo-sync--store) key))

(defun techo-e2e-marks-sent (mark)
  "Return the shell's requests since MARK, oldest first: (METHOD PATH TECHO-MARK)."
  (mapcar (lambda (s) (list (nth 1 s)
                            (replace-regexp-in-string "[0-9a-f-]\\{36\\}" "ID" (nth 2 s))
                            (nth 3 s)))
          (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) mark)))))

;;;; Waiting and the other device

(defun techo-e2e-tick ()
  "The gap timer: note the longest time the main thread did not come back."
  (let ((now (float-time)))
    (when (and techo-e2e--waiting techo-e2e--last-tick)
      (setq techo-e2e-max-gap (max techo-e2e-max-gap (- now techo-e2e--last-tick))))
    (setq techo-e2e--last-tick now)))

(defun techo-e2e-wait (&optional seconds)
  "Wait until the shell has nothing out and nothing due, at most SECONDS."
  (let ((deadline (+ (float-time) (or seconds 60))))
    (setq techo-e2e--waiting t techo-e2e--last-tick (float-time))
    (unwind-protect
        (while (techo-sync-busy-p)
          (when (> (float-time) deadline)
            (signal 'techo-e2e-failed (list "wait" 'timed-out techo-sync--out)))
          (accept-process-output nil 0.02))
      (setq techo-e2e--waiting nil))))

(defun techo-e2e-other (method path &optional object headers)
  "Send METHOD PATH as the other device, directly, and return the answer.
OBJECT is the JSON body; HEADERS more headers."
  (let ((answer nil) (deadline (+ (float-time) 30)))
    (techo-http-send
     (techo-http-make-request
      method (concat (techo-e2e-getenv "DIRECT") path)
      (append (and techo-e2e-other-key
                   (list (cons "Authorization" (concat "Bearer " techo-e2e-other-key))))
              headers)
      object)
     (lambda (got) (setq answer got)))
    (while (not answer)
      (when (> (float-time) deadline)
        (signal 'techo-e2e-failed (list "other device" 'timed-out path)))
      (accept-process-output nil 0.02))
    answer))

(defun techo-e2e-node (id)
  "Return node ID as the server has it now, read by the other device."
  (techo-http-json (techo-e2e-other "GET" (concat "/v1/nodes/" id))))

(defun techo-e2e-edit (id title body &optional rid tags)
  "As the other device, replace node ID's TITLE and BODY at its revision.
RID is a request ID to send; TAGS, a vector, the tags.  Return the new
revision."
  (let* ((revision (alist-get 'revision (techo-e2e-node id)))
         (answer (techo-e2e-other
                  "PUT" (concat "/v1/nodes/" id)
                  (append `((title . ,title) (body . ,body) (content_type . "text/org"))
                          (and tags `((tags . ,tags))))
                  (append (list (cons "If-Match" (format "\"%d\"" revision)))
                          (and rid (list (cons "Techo-Request-Id" rid)))))))
    (techo-e2e-check "the other device's write applies"
      (eql (plist-get answer :status) 200)
      answer)
    (alist-get 'revision (techo-http-json answer))))

(defun techo-e2e-mark ()
  "Return a mark in the shell's request log."
  (length techo-sync-requests))

(defun techo-e2e-labelled-since (mark)
  "Return the requests since MARK, oldest first: (LABEL METHOD PATH STATUS)."
  (cl-mapcar #'cons
             (mapcar (lambda (r) (plist-get r :label))
                     (reverse (seq-take techo-sync-requests
                                        (- (length techo-sync-requests) mark))))
             (techo-e2e-since mark)))

(defun techo-e2e-since (mark)
  "Return the shell's requests since MARK, oldest first: (METHOD PATH STATUS)."
  (mapcar (lambda (r) (list (plist-get r :method)
                            (replace-regexp-in-string
                             "[0-9a-f-]\\{36\\}" "ID"
                             (car (split-string (plist-get r :path) "?")))
                            (plist-get r :status)))
          (reverse (seq-take techo-sync-requests (- (length techo-sync-requests) mark)))))

;;;; Files

(defun techo-e2e-file (name)
  "Return the path of the Note file NAME in the test's directory."
  (expand-file-name name (expand-file-name "notes" (techo-e2e-getenv "DIR"))))

(defun techo-e2e-bytes (file)
  "Return FILE's bytes as text decoded from UTF-8."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (decode-coding-string (buffer-string) 'utf-8)))

(defun techo-e2e-new-note (name text)
  "Write TEXT to the new file NAME, visit, enrol and save it; return its ID.
The buffer is killed after the save is sent."
  (let ((file (techo-e2e-file name)))
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil file nil 'silent))
    (with-current-buffer (find-file-noselect file)
      (techo-sync-enrol)
      ;; A drawer already whole is not changed by the enrolment: saved
      ;; all the same, as the person saves it.
      (set-buffer-modified-p t)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id)))

(defun techo-e2e-replace-externally (file text)
  "Replace FILE with TEXT by a rename, as another program would."
  (let ((temp (concat file ".other")))
    (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil temp nil 'silent))
    (rename-file temp file t)))

(defconst techo-e2e-refused-tags "[\"\\u0301\"]"
  "A TECHO_TAGS value the server refuses with a 400, and the client sends.
A combining mark alone, U+0301, as a JSON escape: the guide, \"Tags\",
lists it as refused.  The client cannot prove a combining mark comes
first once the word is stored (tags.md, \"Proven, refused, unproven\"),
so it holds nothing back: the save goes, and is refused.  An empty tag
did that before slice M4a3; the client holds one now, and sends it only
as the person asks (`techo-e2e-refused-word').")

(defun techo-e2e-set-property (key value)
  "Make the drawer at the top of the current buffer hold KEY as VALUE.
VALUE nil takes KEY out; a KEY not there goes last, before `:END:'.
Return the value KEY had, nil when it had none."
  (save-excursion
    (goto-char (point-min))
    (let ((case-fold-search nil) (end (save-excursion (re-search-forward "^:END:$"))))
      (if (re-search-forward (concat "^:" (regexp-quote key) ": \\(.*\\)\n") end t)
          (prog1 (match-string 1)
            (replace-match (if value (concat ":" key ": " value "\n") "") t t))
        (when value
          (goto-char end)
          (beginning-of-line)
          (insert ":" key ": " value "\n"))
        nil))))

(defun techo-e2e-wire ()
  "Return how many requests the harness's proxy has logged: its own count."
  (alist-get 'count (techo-e2e-control "wire" '((since . 1000000000)))))

(defun techo-e2e-wire-since (count)
  "Return the requests the proxy logged after its first COUNT, oldest first.
Each (METHOD PATH STATUS BODY-BYTES), an ID in PATH as ID: what reached
the server, seen from outside the client."
  (mapcar (lambda (entry)
            (list (aref entry 0) (replace-regexp-in-string "[0-9a-f-]\\{36\\}" "ID" (aref entry 1))
                  (aref entry 2) (aref entry 3)))
          (alist-get 'entries (techo-e2e-control "wire" `((since . ,count))))))

(defun techo-e2e-feed-stop (name)
  "Check the feed stopped for NAME; return the stop."
  (let ((why (techo-sync-feed-stop)))
    (techo-e2e-check (concat "the feed stops: " name) why)
    why))

(defun techo-e2e-behind (id name)
  "Check that node ID's Note is behind for NAME, the feed not stopped.
Return why it is behind."
  (let ((why (plist-get (plist-get (techo-sync-record id) :behind) :why)))
    (techo-e2e-check (concat "the Note is behind, and the feed goes on: " name)
      (and why (null (techo-sync-feed-stop)))
      (techo-sync-record id) (techo-sync-feed-stop))
    why))

;;;; The round trip

(defun techo-e2e-password ()
  "Return the account's password from the harness's file."
  (with-temp-buffer (insert-file-contents (techo-e2e-getenv "PASSWORD_FILE"))
                    (buffer-string)))

(defun techo-e2e-login ()
  "Log in: a wrong password, a login, a later session, the other device."
  (let ((start (float-time)) (password (techo-e2e-password)) (mark nil))
    (techo-e2e-check "a wrong password is told, not lost"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") "not the password")
          'credentials))
    (techo-e2e-check "a refused login answers at once" (< (- (float-time) start) 5)
      (- (float-time) start))
    (techo-e2e-check "signed in"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") password) 'signed-in)
      techo-sync-log)
    ;; A new store holds no mark: its sync is due, and its own read, sent
    ;; once signed in, gives the first mark before any write (rule 2).
    (techo-e2e-wait)
    (let ((synced (techo-e2e-sync :synced)))
      (techo-e2e-check "a new store's sync reads the first mark: 16 hex digits"
        (and (stringp synced) (string-match-p "\\`[0-9a-f]\\{16\\}\\'" synced)
             (null (techo-e2e-sync :left)) (null (techo-e2e-sync :suspect))
             (equal (car (last (techo-e2e-since 0))) '("GET" "/v1/changes/latest" 200)))
        (techo-store-sync techo-sync--store) (techo-e2e-since 0)))
    (techo-e2e-check "the account is a UUID"
      (techo-sync-account-id-p (techo-sync-field :account)))
    (techo-e2e-check "the feed's end is kept"
      (and (stringp (techo-sync-field :cursor)) (eql (techo-sync-field :seq) 0)))
    (let* ((address (techo-sync--server-address))
           (stored (techo-sync--key-read (car address) (cdr address))))
      (techo-e2e-check "the key is in auth-source under its ID"
        (equal stored (cons (techo-sync-field :key-id) techo-sync--key))))
    ;; A later session: the stored key, and no new one; the store's
    ;; cursor, and no new one either (slice M1a).
    (let ((cursor (techo-sync-field :cursor)))
      (techo-sync-reset)
      (setq mark (techo-e2e-mark))
      (techo-e2e-check "a later session signs in with the stored key"
        (eq (techo-sync-login) 'signed-in))
      (techo-e2e-check "a later session makes no new key, and keeps the cursor"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/account" 200)))
             (equal (techo-sync-field :cursor) cursor))
        (techo-e2e-since mark) cursor))
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,password) (name . "other device")))))
      (techo-e2e-check "the other device logs in" (eql (plist-get answer :status) 201))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (clear-string password)))

(defun techo-e2e-create-and-replace ()
  "Enrol a Note; check that a save sends it, and a later save too.
Return its ID."
  (let* ((file (techo-e2e-file "a.org")) (mark (techo-e2e-mark)) id sent)
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (concat "#+title: Shopping " techo-e2e-scripts "\n* apples "
                            techo-e2e-scripts "\n")
                    nil file nil 'silent))
    (with-current-buffer (find-file-noselect file)
      (techo-sync-enrol)
      (techo-e2e-check "enrolment writes the drawer into the buffer"
        (string-match-p "\\`:PROPERTIES:\n:ID: [0-9a-f-]\\{36\\}\n:TECHO_KIND: note\n"
                        (buffer-string)))
      (setq sent (length techo-e2e-sent))
      (save-buffer)
      (setq id (plist-get (plist-get (techo-note-project (buffer-string)) :value) :id))
      (techo-e2e-wait)
      ;; The first mark was read at the sign-in: the create goes at once.
      (techo-e2e-check "the save creates, the mark already held"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
        (techo-e2e-since mark))
      (techo-e2e-check "the create carries the mark synced to"
        (equal (techo-e2e-marks-sent sent)
               (list (list "PUT" "/v1/nodes/ID" (techo-e2e-sync :synced))))
        (techo-e2e-marks-sent sent))
      (techo-e2e-check "the create's answer carried our request ID back"
        (plist-get (car techo-sync-requests) :echo)
        (car techo-sync-requests))
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "created: the upload machine holds revision 1"
          (and (eq (plist-get record :machine) 'upload)
               (eq (plist-get record :state) 'idle)
               (eql (plist-get (plist-get record :base) :revision) 1))
          record))
      (let ((node (techo-e2e-node id)))
        (techo-e2e-check "the server holds the Note, every script byte for byte"
          (and (equal (alist-get 'title node) (concat "Shopping " techo-e2e-scripts))
               (equal (alist-get 'body node) (concat "* apples " techo-e2e-scripts "\n"))
               (eql (alist-get 'revision node) 1))
          node))
      (setq mark (techo-e2e-mark))
      (goto-char (point-max))
      (insert "* pears " techo-e2e-scripts "\n")
      (save-buffer)
      (techo-e2e-wait)
      (techo-e2e-check "a later save replaces it"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
        (techo-e2e-since mark))
      (techo-e2e-check "the base is revision 2"
        (eql (plist-get (plist-get (techo-sync-record id) :base) :revision) 2))
      (techo-e2e-check "the server holds the replacement, byte for byte"
        (equal (alist-get 'body (techo-e2e-node id))
               (concat "* apples " techo-e2e-scripts "\n* pears " techo-e2e-scripts "\n")))
      (kill-buffer))
    id))

(defun techo-e2e-page-check (page after)
  "Check the feed's wire facts on PAGE, asked after the cursor AFTER."
  (let ((items (alist-get 'items page)) (latest (alist-get 'seq (alist-get 'latest page))))
    (techo-e2e-check "a page's cursor is never null" (stringp (alist-get 'cursor page)) page)
    (techo-e2e-check "an empty page gives the after back"
      (or (> (length items) 0) (equal (alist-get 'cursor page) after))
      page after)
    (seq-doseq (item items)
      (let ((node (alist-get 'node item)))
        (techo-e2e-check "an item's revision is at most its node's"
          (or (eq node :null) (<= (alist-get 'revision item) (alist-get 'revision node)))
          item)
        (techo-e2e-check "a node's snapshot is in 1..revision"
          (or (eq node :null)
              (<= 1 (alist-get 'snapshot node) (alist-get 'revision node)))
          item)))
    (techo-e2e-check "no item is past latest.seq"
      (or (zerop (length items))
          (<= (alist-get 'seq (aref items (1- (length items)))) latest))
      page)))

(defun techo-e2e-remote-edit (id)
  "Close the Note ID, edit it as the other device, poll, and check the file."
  (let* ((file (techo-e2e-file "a.org")) (cursor (techo-sync-field :cursor))
         (mark (techo-e2e-mark)) (rids (plist-get (techo-sync-record id) :ids))
         (title (concat "Errands " techo-e2e-scripts))
         (body (concat "* apples\n* pears\n* bread " techo-e2e-scripts "\n")))
    (techo-e2e-edit id title body)
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "the poll reads one page, then the node"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark) (techo-sync-feed-stop))
    (techo-e2e-check "the remote edit is in the closed file, byte for byte"
      (equal (techo-e2e-bytes file)
             (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n"
                     ":TECHO_CONTENT_TYPE: text/org\n:TECHO_TAGS: []\n:END:\n"
                     "#+title: " title "\n" body))
      (techo-e2e-bytes file))
    (techo-e2e-check "the base is revision 3"
      (eql (plist-get (plist-get (techo-sync-record id) :base) :revision) 3))
    (techo-e2e-check "the cursor moved on" (not (equal cursor (techo-sync-field :cursor))))
    (let* ((page (plist-get (car techo-e2e-pages) :json)) (items (alist-get 'items page)))
      (techo-e2e-page-check page (plist-get (car techo-e2e-pages) :after))
      (techo-e2e-check "seqs start at 1, none skipped"
        (equal (mapcar (lambda (i) (alist-get 'seq i)) items) '(1 2 3))
        items)
      (techo-e2e-check "ops and revisions"
        (equal (mapcar (lambda (i) (list (alist-get 'op i) (alist-get 'revision i))) items)
               '(("create" 1) ("update" 2) ("update" 3)))
        items)
      (techo-e2e-check "our own writes carry our request IDs; the other device's none"
        (equal (mapcar (lambda (i) (techo-sync--null (alist-get 'request i))) items)
               (append rids '(nil)))
        items rids)
      (techo-e2e-check "an item's node is the node as it is now"
        (cl-every (lambda (i) (eql (alist-get 'revision (alist-get 'node i)) 3)) items))
      (techo-e2e-check "caught up by latest.seq"
        (and (techo-sync-caught-up-p page)
             (eql (alist-get 'seq (alist-get 'latest page)) 3))))))

(defun techo-e2e-normal-form (id)
  "Check the Note ID: a value that only normalises differently sends nothing.
A body with no final newline and a title with spaces at its ends are
written in Org's form."
  (let ((file (techo-e2e-file "a.org")) (mark nil) (revision nil))
    (setq revision (techo-e2e-edit id (concat "  Spaced " techo-e2e-scripts " ")
                                   (concat "* no final newline " techo-e2e-scripts)))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "normal form: a page and a read, and no write"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "normal form: the file holds the normalised text"
      (string-suffix-p (concat "#+title: Spaced " techo-e2e-scripts "\n* no final newline "
                               techo-e2e-scripts "\n")
                       (techo-e2e-bytes file))
      (techo-e2e-bytes file))
    (techo-e2e-check "normal form: the server's revision is unchanged"
      (eql (alist-get 'revision (techo-e2e-node id)) revision))
    (techo-e2e-check "normal form: the Note has no local edit"
      (not (techo-sync-pending-p (techo-sync-record id))))))

(defun techo-e2e-empty-page ()
  "Poll again: an empty page gives the cursor back, and all stays."
  (let ((cursor (techo-sync-field :cursor)) (mark (techo-e2e-mark)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "one request for an empty page"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200))))
    (let ((page (plist-get (car techo-e2e-pages) :json)))
      (techo-e2e-page-check page cursor)
      (techo-e2e-check "an empty page" (zerop (length (alist-get 'items page))))
      (techo-e2e-check "its cursor is the after, byte for byte"
        (equal (alist-get 'cursor page) cursor))
      (techo-e2e-check "the stored cursor stays" (equal (techo-sync-field :cursor) cursor)))))

(defun techo-e2e-outage-trip (fail line)
  "Have the proxy fail requests by FAIL, then append LINE to a.org, and wait.
Return (SINCE GAPS TOLD): the requests answered since, oldest first,
as (LABEL METHOD PATH STATUS); the seconds between each send and the
one before it; and the lines shown to the person meanwhile, oldest
first."
  (let ((mark (techo-e2e-mark)) (sent (length techo-e2e-sent)) (start (float-time)))
    (techo-e2e-control "fail" fail)
    (techo-e2e-append "a.org" line)
    (let ((times (mapcar (lambda (s) (nth 4 s))
                         (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent))))))
      (list (techo-e2e-labelled-since mark)
            (cl-mapcar #'- (cdr times) times)
            (mapcar (lambda (l) (nth 2 l))
                    (reverse (seq-filter (lambda (l) (and (>= (car l) start) (eq (nth 1 l) 'user)))
                                         techo-sync-log)))))))

(defun techo-e2e-outage-checks (name trip wire waits start id line)
  "Check TRIP, as `techo-e2e-outage-trip' gives it, for the outage NAME.
WIRE is the requests expected; WAITS the least gap, in seconds, before
each send after the first that the wait held back; START a regexp of
the one line said when the wait began.  ID, a.org's node, holds LINE at
the end, at rest: never stalled."
  (let ((since (nth 0 trip)) (gaps (nth 1 trip)) (told (nth 2 trip))
        (record (techo-sync-record id)))
    (techo-e2e-check (concat name ": the write's failure, the probes, then the write again")
      (equal since wire)
      since)
    ;; Measured on the client, with 0.05 s of slack.
    (techo-e2e-check (concat name ": each probe waits out the wait before it")
      (cl-every (lambda (pair) (>= (car pair) (- (cdr pair) 0.05)))
                (cl-mapcar #'cons gaps waits))
      gaps waits)
    (techo-e2e-check (concat name ": a.org never stalls, and the server holds its line")
      (and (eq (plist-get record :state) 'idle) (null (plist-get record :stopped))
           (not (techo-sync-pending-p record))
           (string-suffix-p (concat line "\n") (alist-get 'body (techo-e2e-node id))))
      record)
    (techo-e2e-check (concat name ": the feed is not stopped") (null (techo-sync-feed-stop))
      (techo-sync-feed-stop))
    (techo-e2e-check (concat name ": one line when the wait starts, one when it ends")
      (and (= (length told) 2) (string-match-p start (car told))
           (equal (cadr told) "the server answers again: syncing goes on"))
      told)
    (techo-e2e-check (concat name ": the wait is over")
      (and (null (techo-sync-down)) (null techo-sync--down))
      techo-sync--down)))

(defun techo-e2e-outage (id)
  "The server fails, and the client backs off as a whole (slice M2c2).
The proxy fails the next four requests, on any route, with a 503 and
`Retry-After: 1', and a.org, the Note ID, is saved: its PUT's 503
starts the client-wide wait; three probes fail, each a second or more
after the last, the server's wait a floor on the client's own (0.1 s
here, doubling); the fourth is answered, and the PUT goes again and
lands.  Then two 500s with no `Retry-After': the client's own waits,
1 s, then 2 s.  a.org never stalls, the feed never stops, and the
person is told once when each wait starts and once when it ends.  A
poll then takes the feed past a.org's writes."
  (let ((wire (lambda (status probes)
                (append (list (list "put a.org" "PUT" "/v1/nodes/ID" status))
                        (mapcar (lambda (s) (list "probe" "GET" "/v1/changes/latest" s)) probes)
                        (list (list "put a.org" "PUT" "/v1/nodes/ID" 200))))))
    (techo-e2e-outage-checks
     "503s" (let ((techo-sync-backoff 0.1))
              (techo-e2e-outage-trip '((prefix . "/") (count . 4) (status . 503)
                                       (retry_after . 1))
                                     "* the server was busy"))
     (funcall wire 503 '(503 503 503 200)) '(1 1 1 1)
     "\\`the server answered 503 unavailable and asked Techo to wait 1 s: nothing is sent \
till [0-9:]+, then one request tries the server again\\.  Edits are kept\\'"
     id "* the server was busy")
    (techo-e2e-outage-checks
     "500s" (techo-e2e-outage-trip '((prefix . "/") (count . 2) (status . 500))
                                   "* the server failed")
     (funcall wire 500 '(500 200)) '(1 2)
     "\\`the server answered 500 internal: nothing is sent till [0-9:]+, then one request \
tries the server again\\.  Edits are kept\\'"
     id "* the server failed"))
  (techo-sync-poll)
  (techo-e2e-wait))

(defun techo-e2e-tags (id)
  "Check the Note ID: a tag edit is content; a rename is not, so no read."
  (let ((file (techo-e2e-file "a.org")) mark)
    (techo-e2e-edit id "Errands" "* apples\n" nil ["errands"])
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "tags written"
      (string-match-p ":TECHO_TAGS: \\[\"errands\"\\]" (techo-e2e-bytes file)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-check "the rename answers"
      (eql (plist-get (techo-e2e-other "POST" "/v1/tags/rename"
                                       '((from . "errands") (to . "shopping")))
                      :status)
           200))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "a rename costs no node read: its snapshot stays"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
      (techo-e2e-since mark))
    (let ((item (aref (alist-get 'items (plist-get (car techo-e2e-pages) :json)) 0)))
      (techo-e2e-check "the rename's item is op tags, revision up, snapshot not"
        (and (equal (alist-get 'op item) "tags")
             (< (alist-get 'snapshot (alist-get 'node item))
                (alist-get 'revision (alist-get 'node item))))
        item))
    (techo-e2e-check "the renamed tag is in the file"
      (string-match-p ":TECHO_TAGS: \\[\"shopping\"\\]" (techo-e2e-bytes file)))
    (techo-e2e-check "the base is the server's revision"
      (eql (plist-get (plist-get (techo-sync-record id) :base) :revision)
           (alist-get 'revision (techo-e2e-node id))))))

(defun techo-e2e-exact-limit (id)
  "Check paging on the Note ID: caught up by latest.seq, not by the limit."
  (let ((techo-sync-page-limit 2) mark)
    (techo-e2e-edit id "Errands" "one\n")
    (techo-e2e-edit id "Errands" "two\n")
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "an exact-limit page is caught up: no second page"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "the page held the limit"
      (= 2 (length (alist-get 'items (plist-get (car techo-e2e-pages) :json))))))
  (let ((techo-sync-page-limit 1) mark)
    (techo-e2e-edit id "Errands" "three\n")
    (techo-e2e-edit id "Errands" "four\n")
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "a full page short of latest.seq asks again, then stops"
      (equal (techo-e2e-since mark)
             '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)
               ("GET" "/v1/changes" 200)))
      (techo-e2e-since mark)))
  (techo-e2e-check "the file holds the last edit"
    (string-suffix-p "#+title: Errands\nfour\n" (techo-e2e-bytes (techo-e2e-file "a.org")))))

(defun techo-e2e-open-buffer (id)
  "Check the Note ID open in a buffer: unmodified, it takes the server's version.
The other device edits the Note: the poll writes its buffer and its
file, the buffer's point kept, not modified, with nothing to undo,
though an edit was undone and saved before, and marked saved (slice
M2b1).  Then, with an unsaved edit in the
buffer, a second Note is made, and the other device edits both: in one
page, the second Note's change, after the open Note's in it, is
applied and the cursor moves on, while the open Note is behind for its
unsaved edits, its file and buffer as they were.  Reverted, the buffer
is the file again, and the next poll reads the Note before the page
and writes it into both."
  (let* ((file (techo-e2e-file "a.org")) (buffer (find-file-noselect file))
         (two nil) (bytes nil) (cursor nil) (mark nil) (point nil))
    (with-current-buffer buffer
      ;; Something to undo: an edit undone, and saved, the bytes the same.
      (goto-char (point-max))
      (insert "x")
      (delete-char -1)
      (let ((make-backup-files nil)) (save-buffer))
      (techo-e2e-check "open buffer: an edit to undo before the poll"
        (and buffer-undo-list (not (buffer-modified-p)))
        buffer-undo-list)
      ;; Before the change, which is the body's.
      (goto-char (point-min))
      (search-forward ":ID:")
      (setq point (point)))
    (techo-e2e-edit id "Errands" "five\n")
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "open buffer: a page, then the Note's read"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (with-current-buffer buffer
      (techo-e2e-check "open buffer: the file and the unmodified buffer take the edit, its point kept"
        (and (string-suffix-p "#+title: Errands\nfive\n" (techo-e2e-bytes file))
             (equal (buffer-string) (techo-e2e-bytes file))
             (eql (point) point))
        (buffer-string) (techo-e2e-bytes file) (point) point)
      (techo-e2e-check "open buffer: not modified, nothing to undo, marked saved"
        (and (not (buffer-modified-p)) (null buffer-undo-list) (verify-visited-file-modtime))
        (buffer-modified-p) buffer-undo-list)
      (goto-char (point-max))
      (insert "* unsaved\n"))
    (setq two (techo-e2e-new-note "two.org" (concat "#+title: Two " techo-e2e-scripts
                                                    "\n* one\n"))
          bytes (techo-e2e-bytes file))
    ;; Past the second Note's create: an item shows the node as it is
    ;; now, so a create item still to come would carry its change
    ;; before the open Note's.
    (techo-sync-poll)
    (techo-e2e-wait)
    (setq cursor (techo-sync-field :cursor))
    (techo-e2e-edit id "Errands" "five and more\n")
    (techo-e2e-edit two "Two" "* two\n")
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "unsaved edits: a page, then the second Note's read, and none for the open one"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "unsaved edits: the second Note's change, later in the page, is applied"
      (string-suffix-p "#+title: Two\n* two\n" (techo-e2e-bytes (techo-e2e-file "two.org")))
      (techo-e2e-bytes (techo-e2e-file "two.org")))
    (techo-e2e-check "unsaved edits: the open Note is behind, saying so"
      (string-match-p "unsaved edits" (or (techo-e2e-behind id "unsaved edits") "")))
    (techo-e2e-check "unsaved edits: its file and its buffer stay, and the cursor moves on"
      (and (equal (techo-e2e-bytes file) bytes)
           (with-current-buffer buffer
             (and (buffer-modified-p) (string-suffix-p "five\n* unsaved\n" (buffer-string))))
           (not (equal (techo-sync-field :cursor) cursor))))
    (with-current-buffer buffer (revert-buffer t t))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "reverted, it catches up: its read, then the page"
      (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200) ("GET" "/v1/changes" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "reverted, the edit is in the file and the buffer, and the Note is not behind"
      (and (null (techo-sync-feed-stop)) (null (plist-get (techo-sync-record id) :behind))
           (string-suffix-p "five and more\n" (techo-e2e-bytes file))
           (with-current-buffer buffer
             (and (equal (buffer-string) (techo-e2e-bytes file)) (not (buffer-modified-p)))))
      (techo-sync-record id))
    (kill-buffer buffer)
    (techo-sync-forget (techo-e2e-file "two.org"))))

(defun techo-e2e-changed-on-disk (id)
  "Check the Note ID: a file changed outside Emacs is not written till put back."
  (let* ((file (techo-e2e-file "a.org")) (bytes (techo-e2e-bytes file))
         (cursor (techo-sync-field :cursor)))
    (techo-e2e-replace-externally file (concat bytes "a line from another program\n"))
    (techo-e2e-edit id "Errands" "six\n")
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "changed on disk: the Note is behind, saying so"
      (string-match-p "changed on disk" (or (techo-e2e-behind id "changed on disk") "")))
    (techo-e2e-check "changed on disk: the other program's line stays; the cursor moves on"
      (and (string-suffix-p "a line from another program\n" (techo-e2e-bytes file))
           (not (equal (techo-sync-field :cursor) cursor))))
    (techo-e2e-replace-externally file bytes)
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "put back, it catches up: the edit is applied"
      (and (null (techo-sync-feed-stop)) (null (plist-get (techo-sync-record id) :behind))
           (string-suffix-p "six\n" (techo-e2e-bytes file)))
      (techo-sync-record id))))

(defun techo-e2e-race ()
  "Check a save made during the feed's node read: nothing is lost.
The file keeps it, the Note is behind, the save is sent and meets a
412.  The head it reads changed the lines the save changed: the Note
is in review, nothing sent.  The person makes the file hold both and
saves it, then resolves: one PUT, on top of the server's version."
  (let* ((id (techo-e2e-new-note "d.org" (concat "#+title: Race\n* " techo-e2e-scripts "\n")))
         (file (techo-e2e-file "d.org")) (done nil) (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-edit id "Race" "* the other device's line\n")
    (advice-add 'techo-sync--send :after
                (lambda (_request label &rest _)
                  (when (and (not done) (equal label "read d.org"))
                    (setq done t)
                    (with-current-buffer (find-file-noselect file)
                      (goto-char (point-max))
                      (insert "* MY LOCAL LINE\n")
                      (save-buffer)
                      (kill-buffer))))
                '((name . techo-e2e-race)))
    (setq mark (techo-e2e-mark))
    (unwind-protect (progn (techo-sync-poll) (techo-e2e-wait))
      (advice-remove 'techo-sync--send 'techo-e2e-race))
    (techo-e2e-check "race: the save came during the read" done)
    (techo-e2e-check "race: the Note is behind, naming the save"
      (string-match-p "saved while" (or (techo-e2e-behind id "race") "")))
    (techo-e2e-check "race: the file keeps the local line"
      (string-search "MY LOCAL LINE" (techo-e2e-bytes file)))
    (techo-e2e-check "race: the save is sent, meets the server's newer version, and reads it"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)
                                      ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "race: the server keeps the other device's line"
      (string-search "the other device's line" (alist-get 'body (techo-e2e-node id))))
    (let ((record (techo-sync-record id)))
      (techo-e2e-check "race: both changed the same line: in review, nothing sent, the file kept"
        (and (eq (plist-get record :state) 'review) (null (plist-get record :stopped))
             (eq (plist-get (techo-sync-review-of record) :kind) 'prose)
             (string-search "MY LOCAL LINE" (techo-e2e-bytes file)))
        record))
    ;; The person makes the file hold both lines, saves, and resolves.
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-max))
      (insert "* the other device's line\n")
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (setq mark (techo-e2e-mark))
    (techo-sync-resolve file)
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
      (techo-e2e-check "race: resolved, keeping the file: one PUT; the server holds both lines"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (string-search "MY LOCAL LINE" (alist-get 'body node))
             (string-search "the other device's line" (alist-get 'body node))
             (eq (plist-get record :state) 'idle) (null (plist-get record :review))
             (not (techo-sync-pending-p record)))
        (techo-e2e-since mark) record node))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-merge ()
  "Check a save over an unseen version that changed other lines: both are kept.
The save's PUT meets a 412; the head is read; the file takes both
sides' lines; the merge goes as a new request, `If-Match' the head's
revision, and lands.  Then the person undoes it (M2b4): the file holds
their text again, in review, and nothing is sent; resolved keeping the
file, one PUT sends it, and the server holds their text.  The Note is
then forgotten."
  (let* ((head (concat "#+title: Merge\n"))
         (lines (lambda (two five)
                  (concat "* one " techo-e2e-scripts "\n* " two "\n* three\n* four\n* " five
                          "\n")))
         (id (techo-e2e-new-note "m.org" (concat head (funcall lines "two" "five"))))
         (file (techo-e2e-file "m.org")) (mark nil) (theirs nil))
    (setq theirs (techo-e2e-edit id "Merge" (funcall lines "two" "FIVE, theirs")))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward "* two\n")
      (replace-match "* TWO, mine\n")
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (let ((body (funcall lines "TWO, mine" "FIVE, theirs")) (node (techo-e2e-node id))
          (record (techo-sync-record id)))
      (techo-e2e-check "merge: the PUT meets a 412, the head is read, the merge is sent and lands"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                                        ("PUT" "/v1/nodes/ID" 200)))
        (techo-e2e-since mark) record)
      (techo-e2e-check "merge: both sides' lines are on the server, one revision past theirs"
        (and (equal (alist-get 'body node) body) (eql (alist-get 'revision node) (1+ theirs)))
        node)
      (techo-e2e-check "merge: both sides' lines are in the file"
        (string-suffix-p (concat head body) (techo-e2e-bytes file))
        (techo-e2e-bytes file))
      (techo-e2e-check "merge: the Note rests on the server's revision, its undo record kept"
        (and (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
             (eql (plist-get (plist-get record :base) :revision) (1+ theirs))
             (eql (plist-get (plist-get record :merge) :revision) theirs)
             (cl-some (lambda (l) (string-match-p "m\\.org: the server's revision [0-9]+ is merged"
                                                  (nth 2 l)))
                      techo-sync-log))
        record))
    ;; M2b4: the person undoes the merge, then resolves keeping the file.
    (let ((mine (funcall lines "TWO, mine" "five")))
      (setq mark (techo-e2e-mark))
      (techo-sync-undo-merge file)
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "undo: the file holds the person's text again, in review; nothing sent"
          (and (string-suffix-p (concat head mine) (techo-e2e-bytes file))
               (eq (plist-get (techo-sync-review-of record) :kind) 'undone)
               (eql (plist-get (plist-get (techo-sync-review-of record) :node) :revision)
                    (1+ theirs))
               (null (plist-get record :merge))
               (string-search "techo-sync-resolve" (or (techo-sync-behind file) ""))
               (null (techo-e2e-since mark)))
          record (techo-e2e-bytes file) (techo-e2e-since mark)))
      (techo-sync-resolve file)
      (techo-e2e-wait)
      (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
        (techo-e2e-check "undo: resolved, keeping the file: one PUT; the server holds the person's text"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (equal (alist-get 'body node) mine) (eql (alist-get 'revision node) (+ 2 theirs))
               (eq (plist-get record :state) 'idle) (null (plist-get record :review))
               (not (techo-sync-pending-p record)))
          (techo-e2e-since mark) record node)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-merge-tag-taken-off ()
  "Check a tag added here offline and another taken off there: one merged PUT.
Rule 5 of tags.md, where the client cannot tell if `東京' is the tag
taken off.  The Note holds `fruit' and `old'; offline, `東京' is added
here; the other device takes `old' off and edits a line.  Back online,
after the 412 the server is asked once what `東京' is stored as, then the
head read: `東京' and `fruit' are on the server and in the file, `old' on
neither, nobody asked (slice M4a4).  The word is one no step before
asked about: a stored form is kept.  Then the account's tags, read when
asked for, hold both.  The Note is then forgotten."
  (let* ((head "#+title: Asked\n")
         (lines (lambda (two) (concat "* one " techo-e2e-scripts "\n* " two "\n* three\n")))
         (id (techo-e2e-new-note "asked.org" (concat head (funcall lines "two"))))
         (file (techo-e2e-file "asked.org")) (mark nil) (theirs nil))
    (techo-e2e-edit id "Asked" (funcall lines "two") nil ["fruit" "old"])
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-control "fail" '((prefix . "/") (count . 1) (status . 503) (retry_after . 2)))
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" "[\"fruit\",\"old\",\"東京\"]")
      (save-buffer)
      (kill-buffer))
    (with-timeout (30 (signal 'techo-e2e-failed (list "asked" 'never-offline)))
      (while (not (techo-sync-down)) (accept-process-output nil 0.02)))
    (setq theirs (techo-e2e-edit id "Asked" (funcall lines "TWO, theirs") nil ["fruit"]))
    (techo-e2e-check "asked: the other device's edit came while the client was offline"
      (techo-sync-down)
      (techo-e2e-since mark))
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)) (record (techo-sync-record id))
          (sent (seq-filter (lambda (r) (member (car r) '("PUT" "POST"))) (techo-e2e-since mark))))
      (techo-e2e-check "asked: one 412, one ask, one merged PUT, no review"
        (and (equal sent '(("PUT" "/v1/nodes/ID" 503) ("PUT" "/v1/nodes/ID" 412)
                           ("POST" "/v1/tags/normalise" 200) ("PUT" "/v1/nodes/ID" 200)))
             (eq (plist-get record :state) 'idle) (null (plist-get record :review))
             (not (techo-sync-pending-p record)))
        (techo-e2e-since mark) record)
      (techo-e2e-check "asked: the tag taken off stays off, the one added is there"
        (and (equal (alist-get 'tags node) ["fruit" "東京"])
             (equal (alist-get 'body node) (funcall lines "TWO, theirs"))
             (eql (alist-get 'revision node) (1+ theirs))
             (string-search ":TECHO_TAGS: [\"fruit\",\"東京\"]\n" (techo-e2e-bytes file))
             (string-suffix-p (concat head (funcall lines "TWO, theirs")) (techo-e2e-bytes file)))
        node (techo-e2e-bytes file)))
    (techo-sync-refresh-tags)
    (techo-e2e-wait)
    (techo-e2e-check "asked: the account's tags are read, with their counts"
      (let ((tags (techo-sync-field :account-tags)))
        (and (natnump (cdr (assoc "fruit" tags))) (eql (cdr (assoc "東京" tags)) 1)))
      (techo-sync-field :account-tags))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

;;;; A tag renamed and removed on every node (slice M4a7)

(defun techo-e2e-command (question function &rest args)
  "Call FUNCTION, a tag command, with ARGS, agreeing to what it asks.
Check that it asks once, matching QUESTION, or nothing when that is nil.
Return its value."
  (let ((asked nil))
    (prog1 (cl-letf (((symbol-function 'y-or-n-p) (lambda (words) (push words asked) t)))
             (apply function args))
      (techo-e2e-check "bulk: the command asks what it should"
        (if question (and (= (length asked) 1) (string-match-p question (car asked))) (null asked))
        asked question))))

(defun techo-e2e-bulk-tags ()
  "Check a tag renamed, then removed, on every node, and a rename cancelled.
bulk.org is held here; two nodes of the other device's are not.  All
three have the tag `bulkold', and each a tag of its own that stays.  The
new name is one whose stored form is asked first; each call carries the
mark synced to, no request ID and no `If-Match'; the file takes the new
name by the poll the command asks for, and nothing else is written.  Two
names of one tag are asked about and not issued.  The removal goes after
the save made before it.  The cancelled rename met a 503: it is sent no
more.  The Note is then forgotten."
  (let* ((body (concat "* one " techo-e2e-scripts "\n")) (head "#+title: Bulk\n") (new "新しい")
         (id (techo-e2e-new-note "bulk.org" (concat head body)))
         (file (techo-e2e-file "bulk.org"))
         (others (mapcar (lambda (n) (techo-sync-uuid (+ n (truncate (* 1000 (float-time))))))
                         '(1 2)))
         (tags (lambda () (mapcar (lambda (one) (append (alist-get 'tags (techo-e2e-node one)) nil))
                                  (cons id others))))
         (mark nil) (sent nil))
    (dolist (other others)
      (techo-e2e-check "bulk: the other device makes a node"
        (eql (plist-get (techo-e2e-other "PUT" (concat "/v1/nodes/" other)
                                         '((kind . "note") (title . "Elsewhere") (body . "x\n")
                                           (content_type . "text/org") (tags . ["bulkold" "stay"]))
                                         '(("If-None-Match" . "*")))
                        :status)
             201)))
    (techo-e2e-edit id "Bulk" body nil ["bulkold" "mine"])
    (techo-e2e-poll)
    (techo-sync-refresh-tags)
    (techo-e2e-wait)
    ;; Two names of one tag: asked about, and not issued.
    (setq mark (techo-e2e-mark))
    (techo-e2e-command nil #'techo-tags-rename "ｂulkold" "bulkold")
    (techo-e2e-wait)
    (techo-e2e-check "bulk: two names of one tag are not issued"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/tags/normalise" 200)))
           (null (techo-sync-field :tag-commands)))
      (techo-e2e-since mark) (techo-sync-field :tag-commands))
    ;; The rename.
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-e2e-command "\"bulkold\" to .*every node.*(3, when last read)"
                       #'techo-tags-rename "bulkold" new)
    (techo-e2e-wait)
    (techo-e2e-check "bulk: renamed on the nodes held here and not, their other tags kept"
      (equal (mapcar (lambda (all) (sort all #'string<)) (funcall tags))
             (list (list "mine" new) (list "stay" new) (list "stay" new)))
      (funcall tags) (techo-e2e-since mark))
    (techo-e2e-check "bulk: one ask, one call, and reads alone after them"
      (and (equal (seq-take (techo-e2e-since mark) 2)
                  '(("POST" "/v1/tags/normalise" 200) ("POST" "/v1/tags/rename" 200)))
           (cl-every (lambda (one) (equal (car one) "GET")) (nthcdr 2 (techo-e2e-since mark))))
      (techo-e2e-since mark))
    (let ((call (seq-find (lambda (one) (equal (nth 2 one) "/v1/tags/rename"))
                          (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent)))))
      (techo-e2e-check "bulk: the call carries the mark synced to, no request ID, no If-Match"
        (equal (list (nth 3 call) (nth 5 call) (nth 7 call)) (list (techo-e2e-sync :synced) nil nil))
        call))
    (techo-e2e-check "bulk: the file took the new name by the poll, and the command is over"
      (and (string-search new (techo-e2e-bytes file))
           (not (string-search "bulkold" (techo-e2e-bytes file)))
           (string-suffix-p (concat head body) (techo-e2e-bytes file))
           (null (techo-sync-field :tag-commands)))
      (techo-e2e-bytes file) (techo-sync-field :tag-commands))
    ;; A rename the server fails, cancelled.
    (techo-e2e-control "fail" '((prefix . "/v1/tags/rename") (count . 1) (status . 503)
                                (retry_after . 1)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-command "every node" #'techo-tags-rename new "bulkagain")
    (with-timeout (30 (signal 'techo-e2e-failed (list "bulk" 'never-failed)))
      (while (not (techo-sync-down)) (accept-process-output nil 0.02)))
    (techo-e2e-command nil #'techo-tags-cancel)
    (techo-e2e-poll)
    (techo-e2e-check "bulk: cancelled, the rename is not sent again"
      (and (equal (seq-filter (lambda (one) (equal (car one) "POST")) (techo-e2e-since mark))
                  '(("POST" "/v1/tags/rename" 503)))
           (null (techo-sync-field :tag-commands))
           (cl-every (lambda (all) (member new all)) (funcall tags)))
      (techo-e2e-since mark) (funcall tags) (techo-sync-field :tag-commands))
    ;; The removal, behind a save.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-max))
      (insert "* two\n")
      (save-buffer)
      (kill-buffer))
    (techo-e2e-command "every node" #'techo-tags-remove new)
    (techo-e2e-wait)
    (techo-e2e-check "bulk: the save goes, then the removal"
      (equal (seq-remove (lambda (one) (equal (car one) "GET")) (techo-e2e-since mark))
             '(("PUT" "/v1/nodes/ID" 200) ("POST" "/v1/tags/remove" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "bulk: removed from every node, in the file too, the save kept"
      (and (equal (funcall tags) '(("mine") ("stay") ("stay")))
           (not (string-search new (techo-e2e-bytes file)))
           (string-suffix-p (concat head body "* two\n") (techo-e2e-bytes file))
           (equal (alist-get 'body (techo-e2e-node id)) (concat body "* two\n"))
           (null (techo-sync-field :tag-commands)))
      (funcall tags) (techo-e2e-bytes file) (techo-sync-field :tag-commands))
    (techo-sync-forget file)
    (techo-e2e-poll)))

(defun techo-e2e-tagged-save (file tags line)
  "Give FILE, a Note's, the TAGS, a JSON array's text, and LINE last; save it."
  (with-current-buffer (find-file-noselect file)
    (techo-e2e-set-property "TECHO_TAGS" tags)
    (goto-char (point-max))
    (insert line)
    (save-buffer)
    (kill-buffer)))

(defun techo-e2e-rewrite ()
  "Check a save with a tag's old name, made around its rename (slice M4a8).
Saved while the rename's call is out, it is sent once, with the new
name.  Then a PUT with an old name, failed and held here till the next
rename is done, lands after it: one call more is made, and the name is
on no node.  The Note is then forgotten."
  (let* ((id (techo-e2e-new-note "rw.org" (concat "#+title: Rewrite\n* one " techo-e2e-scripts "\n")))
         (file (techo-e2e-file "rw.org")) (mark nil)
         (other (techo-sync-uuid (+ 3 (truncate (* 1000 (float-time))))))
         (writes (lambda () (seq-remove (lambda (one) (equal (car one) "GET")) (techo-e2e-since mark))))
         (tags (lambda (id) (append (alist-get 'tags (techo-e2e-node id)) nil))))
    (techo-e2e-check "rewrite: the other device makes a node"
      (eql (plist-get (techo-e2e-other "PUT" (concat "/v1/nodes/" other)
                                       '((kind . "note") (title . "Elsewhere") (body . "x\n")
                                         (content_type . "text/org") (tags . ["rwone"]))
                                       '(("If-None-Match" . "*")))
                      :status)
           201))
    (techo-e2e-poll)
    ;; Saved while the call is out.
    (techo-e2e-control "hold" '((method . "POST") (prefix . "/v1/tags/rename")))
    (setq mark (techo-e2e-mark))
    (techo-e2e-command "every node" #'techo-tags-rename "rwone" "rwtwo")
    (techo-e2e-tagged-save file "[\"keep\",\"RWone\"]" "* two\n")
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (techo-e2e-poll)
    (techo-e2e-check "rewrite: one call, then one PUT, with the new name"
      (and (equal (funcall writes) '(("POST" "/v1/tags/rename" 200) ("PUT" "/v1/nodes/ID" 200)))
           (equal (funcall tags id) '("keep" "rwtwo")) (equal (funcall tags other) '("rwtwo"))
           (string-search "* two\n" (alist-get 'body (techo-e2e-node id))))
      (funcall writes) (funcall tags id) (funcall tags other))
    (techo-e2e-check "rewrite: the file says so, its other tag and its lines kept"
      (and (string-search ":TECHO_TAGS: [\"keep\",\"rwtwo\"]\n" (techo-e2e-bytes file))
           (string-suffix-p (concat techo-e2e-scripts "\n* two\n") (techo-e2e-bytes file))
           (null (techo-sync-field :tag-commands))
           (null (plist-get (techo-sync-record id) :tag-rewrites)))
      (techo-e2e-bytes file) (techo-sync-field :tag-commands))
    ;; A PUT that lands after the rename is done.
    (techo-e2e-control "fail" '((method . "PUT") (prefix . "/v1/nodes/") (count . 1) (status . 503)
                                (retry_after . 1)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-tagged-save file "[\"keep\",\"rwtwo\",\"rwlate\"]" "* three\n")
    (with-timeout (30 (signal 'techo-e2e-failed (list "rewrite" 'never-failed)))
      (while (not (techo-sync-down)) (accept-process-output nil 0.02)))
    (techo-sync--stop id "held by the round trip")
    (techo-e2e-command "every node" #'techo-tags-rename "rwlate" "rwend")
    (with-timeout (30 (signal 'techo-e2e-failed (list "rewrite" 'never-called)))
      (while (not (assoc "POST" (funcall writes))) (accept-process-output nil 0.02)))
    (techo-e2e-poll)
    (techo-e2e-check "rewrite: done, the rename is kept while that PUT may land"
      (equal (mapcar (lambda (one) (list (plist-get one :phase) (length (plist-get one :carriers))))
                     (techo-sync-field :tag-commands))
             '((finished 1)))
      (techo-sync-field :tag-commands) (funcall writes))
    (techo-sync-resume file)
    (techo-e2e-wait)
    (techo-e2e-poll)
    (techo-e2e-check "rewrite: it landed as it was, and one call more was made"
      (and (equal (seq-count (lambda (one) (equal one '("POST" "/v1/tags/rename" 200)))
                             (funcall writes))
                  2)
           (equal (seq-take (funcall writes) 3)
                  '(("PUT" "/v1/nodes/ID" 503) ("POST" "/v1/tags/rename" 200)
                    ("PUT" "/v1/nodes/ID" 200)))
           (null (techo-sync-field :tag-commands)))
      (funcall writes) (techo-sync-field :tag-commands))
    (techo-e2e-check "rewrite: the old name is nowhere, and the save is whole"
      (and (equal (funcall tags id) '("keep" "rwend" "rwtwo"))
           (not (string-search "rwlate" (techo-e2e-bytes file)))
           (string-suffix-p "* two\n* three\n" (techo-e2e-bytes file))
           (string-suffix-p "* two\n* three\n" (alist-get 'body (techo-e2e-node id)))
           (not (techo-sync-pending-p (techo-sync-record id))))
      (funcall tags id) (techo-e2e-bytes file) (techo-sync-record id))
    (techo-sync-forget file)
    (techo-e2e-poll)))

(defun techo-e2e-tags-resume ()
  "Check that `techo-tags-resume' alone restarts a rename a `401' stopped (M4a9).
resume.org is held here, a node of the other device's is not; both have
the tag `resold'.  The other device revokes this client's key, so the
rename's first call meets the server's own `401' and it stops.  Nothing
more of it is sent, and a login alone leaves it stopped, polled and
pushed (M4a7).  Resumed, one call goes, both nodes and the file have
`resnew', and the command is over.  The Note is then forgotten."
  (let* ((body "* one\n") (id (techo-e2e-new-note "resume.org" (concat "#+title: Resume\n" body)))
         (file (techo-e2e-file "resume.org"))
         (other (techo-sync-uuid (+ 5 (truncate (* 1000 (float-time))))))
         (tags (lambda () (mapcar (lambda (one) (append (alist-get 'tags (techo-e2e-node one)) nil))
                                  (list id other))))
         (stands (lambda () (mapcar (lambda (one) (list (plist-get one :phase) (plist-get one :why)))
                                    (techo-sync-field :tag-commands))))
         (settle (lambda () (techo-e2e-poll) (techo-sync-push) (techo-e2e-wait)))
         (mark nil) (wire nil))
    (techo-e2e-check "resume: the other device makes a node"
      (eql (plist-get (techo-e2e-other "PUT" (concat "/v1/nodes/" other)
                                       '((kind . "note") (title . "Elsewhere") (body . "x\n")
                                         (content_type . "text/org") (tags . ["resold" "stay"]))
                                       '(("If-None-Match" . "*")))
                      :status)
           201))
    (techo-e2e-edit id "Resume" body nil ["mine" "resold"])
    (techo-e2e-poll)
    (techo-e2e-check "resume: the file holds the old name before"
      (string-search ":TECHO_TAGS: [\"mine\",\"resold\"]\n" (techo-e2e-bytes file))
      (techo-e2e-bytes file))
    (techo-e2e-check "resume: the other device revokes this client's key"
      (eql (plist-get (techo-e2e-other "POST" (format "/v1/keys/%s/revoke" (techo-sync-field :key-id)))
                      :status)
           200))
    (setq mark (techo-e2e-mark))
    (techo-e2e-command "every node" #'techo-tags-rename "resold" "resnew")
    (techo-e2e-wait)
    (techo-e2e-check "resume: the rename's call meets a 401, and it is stopped"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/tags/rename" 401)))
           (equal (funcall stands) '((stalled unauthorized))))
      (techo-e2e-since mark) (techo-sync-field :tag-commands))
    (setq wire (techo-e2e-wire))
    (funcall settle)
    (techo-e2e-check "resume: stopped, it sends nothing more, and no tag is changed"
      (and (null (techo-e2e-wire-since wire))
           (equal (funcall stands) '((stalled unauthorized)))
           (equal (funcall tags) '(("mine" "resold") ("resold" "stay"))))
      (techo-e2e-wire-since wire) (techo-sync-field :tag-commands) (funcall tags))
    (setq mark (techo-e2e-mark))
    (techo-e2e-check "resume: a login signs in" (eq (techo-e2e-login-again) 'signed-in))
    (funcall settle)
    ;; The new key revokes the dead one again, as after any revoke elsewhere.
    (techo-e2e-check "resume: after the login alone it is still stopped, and not sent"
      (and (equal (techo-e2e-changes-since mark)
                  '(("POST" "/v1/login" 201) ("POST" "/v1/keys/ID/revoke" 200)))
           (equal (funcall stands) '((stalled unauthorized)))
           (equal (funcall tags) '(("mine" "resold") ("resold" "stay"))))
      (techo-e2e-since mark) (techo-sync-field :tag-commands) (funcall tags))
    (setq mark (techo-e2e-mark))
    (techo-tags-resume)
    (techo-e2e-wait)
    (techo-e2e-poll)
    (techo-e2e-check "resume: resumed, one call goes, and the command is over"
      (and (equal (techo-e2e-changes-since mark) '(("POST" "/v1/tags/rename" 200)))
           (null (techo-sync-field :tag-commands)))
      (techo-e2e-since mark) (techo-sync-field :tag-commands))
    (techo-e2e-check "resume: the new name is on the node held here, on the other, and in the file"
      (and (equal (funcall tags) '(("mine" "resnew") ("resnew" "stay")))
           (string-search ":TECHO_TAGS: [\"mine\",\"resnew\"]\n" (techo-e2e-bytes file)))
      (funcall tags) (techo-e2e-bytes file))
    (techo-sync-forget file)
    (techo-e2e-poll)))

(defun techo-e2e-merge-tags ()
  "Check a tag added here offline and another added there: both are kept.
The Note holds the tag `fruit'.  The proxy fails one request, so the
client is offline, waiting; `日本', whose stored form it cannot tell, is
added here meanwhile, and the other device adds `home' and edits a
line.  Back online: one 412, one merged PUT, nobody asked, and both
tags and the line are on the server and in the file (slice M4a1, rule
4 of tags.md).  The Note is then forgotten."
  (let* ((head "#+title: Tagged\n")
         (lines (lambda (two) (concat "* one " techo-e2e-scripts "\n* " two "\n* three\n")))
         (id (techo-e2e-new-note "tagged.org" (concat head (funcall lines "two"))))
         (file (techo-e2e-file "tagged.org")) (mark nil) (theirs nil))
    (techo-e2e-edit id "Tagged" (funcall lines "two") nil ["fruit"])
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-control "fail" '((prefix . "/") (count . 1) (status . 503) (retry_after . 2)))
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-check "tags: the file holds the server's tag before"
        (equal (techo-e2e-set-property "TECHO_TAGS" "[\"fruit\",\"日本\"]") "[\"fruit\"]")
        (buffer-string))
      (save-buffer)
      (kill-buffer))
    (with-timeout (30 (signal 'techo-e2e-failed (list "tags" 'never-offline)))
      (while (not (techo-sync-down)) (accept-process-output nil 0.02)))
    (setq theirs (techo-e2e-edit id "Tagged" (funcall lines "TWO, theirs") nil ["fruit" "home"]))
    (techo-e2e-check "tags: the other device's edit came while the client was offline"
      (techo-sync-down)
      (techo-e2e-since mark))
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)) (record (techo-sync-record id))
          (puts (seq-filter (lambda (r) (equal (car r) "PUT")) (techo-e2e-since mark))))
      (techo-e2e-check "tags: offline once, one 412, one merged PUT, no review"
        (and (equal puts '(("PUT" "/v1/nodes/ID" 503) ("PUT" "/v1/nodes/ID" 412)
                           ("PUT" "/v1/nodes/ID" 200)))
             (eq (plist-get record :state) 'idle) (null (plist-get record :review))
             (not (techo-sync-pending-p record)))
        (techo-e2e-since mark) record)
      (techo-e2e-check "tags: both tags and the other device's line are on the server"
        (and (equal (alist-get 'tags node) ["fruit" "home" "日本"])
             (equal (alist-get 'body node) (funcall lines "TWO, theirs"))
             (eql (alist-get 'revision node) (1+ theirs)))
        node)
      (techo-e2e-check "tags: both tags and the other device's line are in the file"
        (and (string-search ":TECHO_TAGS: [\"fruit\",\"home\",\"日本\"]\n" (techo-e2e-bytes file))
             (string-suffix-p (concat head (funcall lines "TWO, theirs")) (techo-e2e-bytes file)))
        (techo-e2e-bytes file)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-metadata ()
  "Check the metadata write (slice M4a2): the file takes the server's form, unsent.
A Note saved with the tag `Work' has `work' in its file once it rests,
no second PUT; the other device's edit is then written.  Its tags line
taken out comes back, nothing sent but the page.  A line of the body
changed, then the tag typed `WORK' while that PUT is out: one PUT, the
file ends `work' and agreed, and the other device's next edit is
written.  The Note is then forgotten."
  (let* ((lines (lambda (one) (concat "* " one " " techo-e2e-scripts "\n* two\n")))
         (file (techo-e2e-file "spelled.org")) (mark (techo-e2e-mark)) (id nil)
         (settle (lambda () (techo-e2e-wait) (techo-sync-poll) (techo-e2e-wait)))
         (puts (lambda () (seq-remove (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))))
         (holds (lambda (tags one)
                  (let ((text (techo-e2e-bytes file)) (record (techo-sync-record id)))
                    (and (string-search (concat ":TECHO_TAGS: " tags "\n") text)
                         (string-suffix-p (concat "#+title: Spelled\n" (funcall lines one)) text)
                         (equal (plist-get record :agreed-hash) (plist-get record :hash))
                         (equal (plist-get record :hash)
                                (secure-hash 'sha256 (encode-coding-string text 'utf-8-unix)))
                         (not (or (plist-get record :intent) (plist-get record :behind)
                                  (techo-sync-local-edit-p record))))))))
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (concat "#+title: Spelled\n" (funcall lines "one")) nil file nil 'silent))
    (with-current-buffer (find-file-noselect file)
      (techo-sync-enrol)
      (techo-e2e-set-property "TECHO_TAGS" "[\"Work\"]")
      (save-buffer)
      (kill-buffer))
    (funcall settle)
    (setq id (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))
    (techo-e2e-check "metadata: `Work' saved is `work' in the file and there, one PUT"
      (and (funcall holds "[\"work\"]" "one")
           (equal (funcall puts) '(("PUT" "/v1/nodes/ID" 201)))
           (equal (alist-get 'tags (techo-e2e-node id)) ["work"]))
      (techo-e2e-bytes file) (funcall puts) (techo-sync-record id))
    (techo-e2e-edit id "Spelled" (funcall lines "one, theirs") nil ["work"])
    (setq mark (techo-e2e-mark))
    (funcall settle)
    (techo-e2e-check "metadata: the other device's edit is written over it"
      (funcall holds "[\"work\"]" "one, theirs")
      (techo-e2e-bytes file) (techo-sync-record id))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" nil)
      (save-buffer)
      (kill-buffer))
    (funcall settle)
    (techo-e2e-check "metadata: its tags line taken out comes back, nothing sent"
      (and (funcall holds "[\"work\"]" "one, theirs") (null (funcall puts))
           (eql (alist-get 'revision (techo-e2e-node id)) 2))
      (techo-e2e-bytes file) (funcall puts) (techo-sync-record id))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward "* one, theirs")
      (replace-match "* one, mine" t t)
      (save-buffer)
      (techo-e2e-check "metadata: that edit's PUT is out" (techo-sync-busy-p))
      (techo-e2e-set-property "TECHO_TAGS" "[\"WORK\"]")
      (save-buffer)
      (kill-buffer))
    (funcall settle)
    (techo-e2e-check "metadata: a spelling saved while a PUT was out ends agreed, one PUT"
      (and (funcall holds "[\"work\"]" "one, mine")
           (equal (funcall puts) '(("PUT" "/v1/nodes/ID" 200))))
      (techo-e2e-bytes file) (funcall puts) (techo-sync-record id))
    (techo-e2e-edit id "Spelled" (funcall lines "one, last") nil ["home" "work"])
    (funcall settle)
    (techo-e2e-check "metadata: the other device's next version is written"
      (funcall holds "[\"home\",\"work\"]" "one, last")
      (techo-e2e-bytes file) (techo-sync-record id))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-given-up ()
  "Check the give-up rule after a final 412.
A request given up is looked up first.
A save the server refuses (400), for its tag
\(`techo-e2e-refused-tags'), gives its request up.  The other device
changes another line; the person takes the tag out and changes a line
of their own, and that save's PUT meets a 412.  The
head is read, then the request given up is looked up, and only once
the server says `unknown_request' does the merge go, `If-Match' the
head's revision, with both sides' lines.  The Note is then forgotten."
  (let* ((head "#+title: Rule nine\n")
         (lines (lambda (two five)
                  (concat "* one " techo-e2e-scripts "\n* " two "\n* three\n* four\n* " five
                          "\n")))
         (id (techo-e2e-new-note "g.org" (concat head (funcall lines "two" "five"))))
         (file (techo-e2e-file "g.org")) (mark nil) (given nil) (theirs nil))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags)
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (let ((record (techo-sync-record id)))
        (setq given (plist-get (car (plist-get record :given-up)) :rid))
        (techo-e2e-check "The give-up rule: the refused save's request is \
given up"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 400)))
               (eq (plist-get record :state) 'refused) (stringp given))
          (techo-e2e-since mark) record))
      (setq theirs (techo-e2e-edit id "Rule nine" (funcall lines "two" "FIVE, theirs")))
      (techo-e2e-set-property "TECHO_TAGS" nil)
      (goto-char (point-min))
      (search-forward "* two\n")
      (replace-match "* TWO, mine\n")
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (kill-buffer))
    (let ((node (techo-e2e-node id)) (record (techo-sync-record id))
          (asked (seq-take techo-sync-requests (- (length techo-sync-requests) mark))))
      (techo-e2e-check "The give-up rule: the PUT meets a 412; the head is \
read, then the request given up is looked up; then the merge lands"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                                        ("GET" "/v1/requests/ID" 404) ("PUT" "/v1/nodes/ID" 200)))
        (techo-e2e-since mark) record)
      (techo-e2e-check "The give-up rule: the lookup asked the request given up"
        (cl-some (lambda (r) (equal (plist-get r :path) (concat "/v1/requests/" given))) asked)
        given (mapcar (lambda (r) (plist-get r :path)) asked))
      (techo-e2e-check "The give-up rule: both sides' lines are on the server, \
one revision past theirs"
        (and (equal (alist-get 'body node) (funcall lines "TWO, mine" "FIVE, theirs"))
             (equal (alist-get 'title node) "Rule nine")
             (eql (alist-get 'revision node) (1+ theirs)))
        node)
      (techo-e2e-check "The give-up rule: at rest on the merge, nothing \
given up any more"
        (and (eq (plist-get record :state) 'idle) (null (plist-get record :given-up))
             (not (techo-sync-pending-p record))
             (string-suffix-p (concat head (funcall lines "TWO, mine" "FIVE, theirs"))
                              (techo-e2e-bytes file)))
        record (techo-e2e-bytes file)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-pending-edit ()
  "A refused local save is a local edit: the Note is behind a newer version."
  (let* ((id (techo-e2e-new-note "e.org" "#+title: Pending\n* body\n"))
         (file (techo-e2e-file "e.org")) (cursor nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "pending: the save is refused"
      (eq (plist-get (techo-sync-record id) :state) 'refused))
    (setq cursor (techo-sync-field :cursor))
    (techo-e2e-edit id "Pending" "* theirs\n")
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "pending: the Note is behind on the local edit"
      (string-match-p "local edit" (or (techo-e2e-behind id "pending") "")))
    (techo-e2e-check "pending: the file stays, and the cursor moves on"
      (and (string-search (concat ":TECHO_TAGS: " techo-e2e-refused-tags "\n")
                          (techo-e2e-bytes file))
           (not (equal (techo-sync-field :cursor) cursor))))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "pending: forgotten, the feed goes on" (null (techo-sync-feed-stop)))))

(defun techo-e2e-given-up-at-rest ()
  "Check the give-up rule from rest: a refused edit, taken out again (slice M4a2b).
Tags the server refuses are saved, and the old ones typed back: nothing
is pending, and the request stays given up.  The other device then
edits the Note.  The poll that shows its edit writes nothing; the next
asks what became of the request, `unknown_request', reads the node and
writes that edit into the file.  No write of ours goes."
  (let* ((id (techo-e2e-new-note "r.org" "#+title: At rest\n* body\n"))
         (file (techo-e2e-file "r.org")) (given nil) (mark nil))
    (with-current-buffer (find-file-noselect file)
      (dolist (tags (list "[\"home\"]" techo-e2e-refused-tags "[\"home\"]"))
        (techo-e2e-set-property "TECHO_TAGS" tags)
        (save-buffer)
        (techo-e2e-wait))
      (kill-buffer))
    (let ((record (techo-sync-record id)))
      (setq given (plist-get (car (plist-get record :given-up)) :rid))
      (techo-e2e-check "given up at rest: the edit taken out leaves nothing pending, its \
request given up"
        (and (stringp given) (eq (plist-get record :state) 'idle)
             (not (techo-sync-pending-p record)))
        record))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-edit id "At rest" "* theirs\n")
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "given up at rest: the edit shown waits for the refused request"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
           (string-match-p "refused" (or (techo-e2e-behind id "given up at rest") ""))
           (string-search "* body\n" (techo-e2e-bytes file)))
      (techo-e2e-since mark))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((record (techo-sync-record id))
          (asked (seq-take techo-sync-requests (- (length techo-sync-requests) mark))))
      (techo-e2e-check "given up at rest: the lookup, the node's read, the page; no write"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/requests/ID" 404) ("GET" "/v1/nodes/ID" 200)
                                             ("GET" "/v1/changes" 200)))
             (cl-some (lambda (r) (equal (plist-get r :path) (concat "/v1/requests/" given))) asked))
        (techo-e2e-since mark) record)
      (techo-e2e-check "given up at rest: their edit is in the file, nothing given up"
        (and (string-suffix-p "#+title: At rest\n* theirs\n" (techo-e2e-bytes file))
             (string-search ":TECHO_TAGS: [\"home\"]\n" (techo-e2e-bytes file))
             (null (plist-get record :given-up)) (null (plist-get record :behind)))
        record (techo-e2e-bytes file)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-unknown-op ()
  "Check that an op the guide does not list is taken as \"this node changed\".
The Note's node is read and its edit written; the feed goes on."
  (let* ((id (techo-e2e-new-note "b.org" "#+title: Canary\nbody\n"))
         (file (techo-e2e-file "b.org")) (cursor nil) (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (setq cursor (techo-sync-field :cursor))
    (techo-e2e-edit id "Canary" "changed\n" (techo-e2e-getenv "CANARY"))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "unknown op: the page came through HTTP with the word"
      (equal (alist-get 'op (aref (alist-get 'items (plist-get (car techo-e2e-pages) :json)) 0))
             (techo-e2e-getenv "UNKNOWN_OP")))
    (techo-e2e-check "unknown op: this node changed: a page, then the node read"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark) (techo-sync-feed-stop))
    (techo-e2e-check "unknown op: the edit is in the file, and the feed goes on past it"
      (and (null (techo-sync-feed-stop))
           (string-suffix-p "#+title: Canary\nchanged\n" (techo-e2e-bytes file))
           (not (equal (techo-sync-field :cursor) cursor)))
      (techo-sync-feed-stop) (techo-e2e-bytes file))
    (techo-sync-forget file)))

;;;; Local pre-checks and a Note's props (slice M3a1)

(defun techo-e2e-raw-create (name object &optional id)
  "As the other device, make a node from OBJECT, sent raw with a request ID.
OBJECT is the JSON body; ID the node's, a new version 7 one unless
given.  NAME says what the request is.  Return (NAME STATUS CODE
ECHOED): the server's status and code, and ECHOED non-nil when the
answer carries the request ID back."
  (let* ((rid (techo-sync-uuid))
         (answer (techo-e2e-other
                  "PUT" (concat "/v1/nodes/" (or id (techo-sync-uuid (truncate (* 1000 (float-time))))))
                  object `(("If-None-Match" . "*") ("Techo-Request-Id" . ,rid))))
         (json (techo-http-json answer)))
    (list name (plist-get answer :status) (or (and (consp json) (alist-get 'code json)) "")
          (equal (techo-http-header answer "techo-request-id") rid))))

(defun techo-e2e-escaped (skeleton most)
  "Return a body for SKELETON's request, so that it is MOST bytes as JSON.
SKELETON is the request as text with an empty body.  The body is
U+0001s, each six bytes as JSON escapes it and one as UTF-8, then
x's: an inflated request with a small body."
  (let* ((room (- most (string-bytes (encode-coding-string skeleton 'utf-8))))
         (controls (/ room 6)))
    (concat (make-string controls 1) (make-string (- room (* 6 controls)) ?x))))

(defun techo-e2e-contact-props (most)
  "Return a Contact's props of MOST bytes as JSON: emails only.
Addresses of thirty-two bytes, then one sized to fit, its local part
at most sixty-four, as plain an address as the guide takes."
  (let ((entries nil) (n 0))
    (cl-flet ((with-last (local)
                (append entries `((last (address . ,(concat (make-string local ?b)
                                                            "@example.com"))))))
              (size (emails) (string-bytes (json-serialize `((emails . ,emails))))))
      (while (< (+ (size (with-last 1)) 63) most)
        (setq n (1+ n))
        (setq entries (append entries `((,(intern (format "e%d" n))
                                         (address . ,(concat (make-string 20 ?a)
                                                             "@example.com")))))))
      `((emails . ,(with-last (- most (size (with-last 1)) -1)))))))

(defun techo-e2e-limit-save (file edit)
  "Make EDIT, a function, in a buffer visiting FILE; save it, and wait.
Return (SHELL PROXY): the requests the shell sent since, as
`techo-e2e-since' gives them, and those the proxy saw, as
`techo-e2e-wire-since' does."
  (let ((mark (techo-e2e-mark)) (wire (techo-e2e-wire)))
    (with-current-buffer (find-file-noselect file)
      (funcall edit)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (list (techo-e2e-since mark) (techo-e2e-wire-since wire))))

(defun techo-e2e-retitled (title &optional body)
  "Return an edit of a buffer: its title TITLE, and its body BODY if given."
  (lambda ()
    (goto-char (point-min))
    (re-search-forward "^#\\+title: .*\n")
    (replace-match (concat "#+title: " title "\n") t t)
    (when body
      (delete-region (point) (point-max))
      (insert body))))

(defun techo-e2e-limits ()
  "The server's limits, each held to it, and the client's pre-checks (M3a1).
First the other device sends each limit's request raw, one past it,
and at it where the client cannot show it or the unit is in doubt: a
title, a body, a whole request inflated by escapes, a Contact's props,
a Note's props, 51 tags, a tag of 257 characters, U+0000, an ID not
version 7.  Each past its limit gets a 400 or a 413, the request ID
echoed; each at it, a 201.  The props are the server's alone to judge,
as it stores them: the client checks none.  Then l.org, made by
enrolment: a save past
the title, the body or the request's limit puts nothing on the wire,
in the shell's log nor the proxy's, is held and said once, and `M-x
techo-sync-behind' says why; one at it lands, the request at 2 MiB as
the proxy measures it.  A save of 51 tags, a tag of 257 characters,
or U+0000 is not taken, and a TECHO_ID not version 7 is not enrolled
\(an Org ID may be any, slice M4b2): nothing goes either.  Its Notes are then forgotten."
  (let* ((grin (string #x1F600)) (results nil)
         (note (lambda (title body &rest more)
                 (append `((kind . "note") (title . ,title) (body . ,body)
                           (content_type . "text/org"))
                         more)))
         (raw "{\"kind\":\"note\",\"title\":\"t\",\"body\":\"\",\"content_type\":\"text/org\"}"))
    ;; 1. The server, raw: each past its limit refused, each at it made.
    (dolist (case
             `((past "a title of 1,001 characters" ,(funcall note (make-string 1001 ?x) ""))
               (at "a title of 1,000 emoji, 2,000 UTF-16 units"
                   ,(funcall note (apply #'concat (make-list 1000 grin)) ""))
               (past "a body of 1,048,577 bytes of UTF-8, 524,289 characters"
                     ,(funcall note "t" (concat (make-string 524288 ?é) "x")))
               (at "a body of 1,048,576 bytes of UTF-8" ,(funcall note "t" (make-string 524288 ?é)))
               (past "a request of 2,097,153 bytes, its body a third of a MiB"
                     ,(funcall note "t" (techo-e2e-escaped raw 2097153)))
               (at "a request of 2,097,152 bytes" ,(funcall note "t" (techo-e2e-escaped raw 2097152)))
               (past "a Contact's props of 4,097 bytes"
                     ((kind . "contact") (title . "Ada") (body . "") (content_type . "text/org")
                      (props . ,(techo-e2e-contact-props 4097))))
               (at "a Contact's props of 4,096 bytes"
                   ((kind . "contact") (title . "Ada") (body . "") (content_type . "text/org")
                    (props . ,(techo-e2e-contact-props 4096))))
               (past "a Note's props of 4,097 bytes, its at no When"
                     ,(funcall note "t" "" `(props . ((at . ,(make-string 4088 ?x))))))
               (past "51 tags" ,(funcall note "t" "" `(tags . ,(vconcat
                                                               (mapcar (lambda (i) (format "t%d" i))
                                                                       (number-sequence 1 51))))))
               (past "a tag of 257 characters" ,(funcall note "t" "" `(tags . [,(make-string 257 ?t)])))
               (past "U+0000 in the body" ,(funcall note "t" "a\0b"))
               (past "an ID that is not version 7" ,(funcall note "t" "") ,(techo-sync-uuid))))
      (let ((result (techo-e2e-raw-create (nth 1 case) (nth 2 case) (nth 3 case))))
        (push result results)
        (princ (format "E2E LIMIT: %S\n" result))
        (techo-e2e-check (format "limits: the server answers %s %s" (nth 1 case)
                                 (if (eq (car case) 'past) "with a 400 or a 413, echoed"
                                   "with a 201, echoed"))
          (and (nth 3 result)
               (if (eq (car case) 'past) (memql (nth 1 result) '(400 413)) (eql (nth 1 result) 201)))
          result)))
    (techo-e2e-measure 'server-limits (vconcat (mapcar #'vconcat (reverse results))))
    ;; 2. The client.
    (let* ((start (float-time))
           (id (techo-e2e-new-note "l.org" (techo-e2e-plain-text "Limits")))
           (file (techo-e2e-file "l.org"))
           (cjk (make-string 349525 ?日))
           (skeleton "{\"title\":\"Limits\",\"body\":\"\",\"content_type\":\"text/org\"}"))
      (pcase-dolist (`(,what ,edit ,rule ,size ,check)
                     `(("the title's limit" ,(techo-e2e-retitled (make-string 1001 ?x))
                        title-too-long 1001
                        ,(lambda (node) (equal (alist-get 'title node)
                                               (apply #'concat (make-list 1000 grin)))))
                       ("the body's limit"
                        ,(techo-e2e-retitled "Limits" (concat cjk "x\n")) body-too-large 1048577
                        ,(lambda (node) (equal (alist-get 'body node) (concat cjk "\n"))))
                       ("the request's limit"
                        ,(techo-e2e-retitled "Limits" (concat (techo-e2e-escaped skeleton 2097151)
                                                              "\n"))
                        request-too-large 2097153
                        ,(lambda (node) (equal (alist-get 'body node)
                                               (concat (techo-e2e-escaped skeleton 2097150) "\n"))))))
        ;; One past the limit: nothing on the wire, held, said once.
        (let ((sent (techo-e2e-limit-save file edit)) (record (techo-sync-record id)))
          (techo-e2e-check (format "limits: l.org's save one past %s puts nothing on the wire" what)
            (equal sent '(nil nil))
            sent)
          (techo-e2e-check (format "limits: l.org's save one past %s is held, said once, and \
M-x techo-sync-behind says why" what)
            (and (equal (techo-sync-precheck-hold record)
                        (list :rule rule :limit (pcase rule ('title-too-long 1000)
                                                  ('body-too-large 1048576)
                                                  (_ 2097152))
                              :size size :hash (plist-get record :hash)))
                 (= 1 (techo-e2e-told-since start (format "\\`l\\.org is saved here but not \
sent: its [a-z]+ is %d [a-z]+, more than the server's [0-9]+\\.  No save of it is sent till one \
is within that limit\\'" size)))
                 (string-prefix-p "not sent: " (or (techo-sync-behind file) "")))
            record (techo-sync-behind file)))
        ;; At the limit: one PUT, which lands.
        (let ((sent (techo-e2e-limit-save
                     file (pcase rule
                            ('title-too-long (techo-e2e-retitled (apply #'concat
                                                                        (make-list 1000 grin))))
                            ('body-too-large (techo-e2e-retitled "Limits" (concat cjk "\n")))
                            (_ (techo-e2e-retitled "Limits" (concat (techo-e2e-escaped
                                                                     skeleton 2097150)
                                                                    "\n"))))))
              (record (techo-sync-record id)) (node (techo-e2e-node id)))
          (techo-e2e-check (format "limits: l.org's save at %s lands: one PUT" what)
            (and (equal (car sent) '(("PUT" "/v1/nodes/ID" 200)))
                 (equal (mapcar (lambda (e) (seq-take e 3)) (cadr sent))
                        '(("PUT" "/v1/nodes/ID" 200)))
                 (or (not (eq rule 'request-too-large)) (eql (nth 3 (car (cadr sent))) 2097152))
                 (funcall check node) (null (techo-sync-precheck-hold record))
                 (not (techo-sync-pending-p record)))
            sent record)))
      ;; What the projection refuses: never taken, nothing sent.
      (dolist (case `(("51 tags" ,(lambda () (techo-e2e-set-property
                                              "TECHO_TAGS"
                                              (json-encode (mapcar (lambda (i) (format "t%d" i))
                                                                   (number-sequence 1 51)))))
                       "tags-invalid")
                      ("a tag of 257 characters"
                       ,(lambda () (techo-e2e-set-property
                                    "TECHO_TAGS" (format "[\"%s\"]" (make-string 257 ?t))))
                       "tags-invalid")))
        (let* ((now (float-time)) (sent (techo-e2e-limit-save file (nth 1 case))))
          (techo-e2e-check (format "limits: l.org's save of %s is not taken: nothing on the wire"
                                   (car case))
            (and (equal sent '(nil nil))
                 (= 1 (techo-e2e-told-since now (concat "\\`l\\.org was not sent: " (nth 2 case)))))
            sent (seq-take techo-sync-log 3))))
      (techo-e2e-limit-save file (lambda () (techo-e2e-set-property "TECHO_TAGS" nil)))
      (let ((bytes (techo-e2e-raw file)) (mark (techo-e2e-mark)) (wire (techo-e2e-wire))
            (now (float-time)))
        (techo-e2e-replace-externally
         file (concat (decode-coding-string bytes 'utf-8) "* a NUL: \0\n"))
        (techo-sync-saved file)
        (techo-e2e-wait)
        (techo-e2e-check "limits: a save of U+0000 is not taken: nothing on the wire"
          (and (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire))
               (= 1 (techo-e2e-told-since now "\\`l\\.org was not sent: file-encoding nul")))
          (seq-take techo-sync-log 3))
        (let ((coding-system-for-write 'no-conversion)) (write-region bytes nil file nil 'silent)))
      (let ((nv (techo-e2e-file "nv.org")) (mark (techo-e2e-mark)) (wire (techo-e2e-wire)))
        (let ((coding-system-for-write 'utf-8-unix))
          (write-region (concat ":PROPERTIES:\n:ID: " (techo-sync-uuid) "\n:TECHO_ID: "
                                (techo-sync-uuid) "\n:TECHO_KIND: note\n"
                                ":TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: Not seven\n")
                        nil nv nil 'silent))
        (with-current-buffer (find-file-noselect nv)
          (techo-e2e-check "limits: a node ID not version 7 is not enrolled, and nothing goes"
            (and (condition-case problem (progn (techo-sync-enrol) nil)
                   (user-error (string-match-p "id-not-v7" (cadr problem))))
                 (not (member (file-truename nv) (techo-sync-field :enrolled)))
                 (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire))))
          (set-buffer-modified-p nil)
          (kill-buffer)))
      (techo-sync-forget file)
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "limits: forgotten, the feed goes on" (null (techo-sync-feed-stop))
        (techo-sync-feed-stop)))))

(defun techo-e2e-techo-at ()
  "TECHO_AT is sent, merged and resolved, against the real server (M3a1).
at.org, made by enrolment: a TECHO_AT set here is one PUT, its props,
and the other device reads it; taken out, the node has none.  The
other device then sets one and the person another: the PUT meets a
412, the head is read, and the Note is in review, `at', nothing
written; resolved keeping the file, one PUT on the server's version
sends the person's.  The Note is then forgotten."
  (let* ((id (techo-e2e-new-note "at.org" (techo-e2e-plain-text "When")))
         (file (techo-e2e-file "at.org")) (mark nil) (theirs nil))
    (cl-flet ((save-at (at)
                (setq mark (techo-e2e-mark))
                (with-current-buffer (find-file-noselect file)
                  (techo-e2e-set-property "TECHO_AT" at)
                  (save-buffer)
                  (kill-buffer))
                (techo-e2e-wait)))
      (save-at "2026-12-01T15:00")
      (techo-e2e-check "at: a TECHO_AT set here is one PUT, and the other device reads it"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'props (techo-e2e-node id)) '((at . "2026-12-01T15:00")))
             (not (techo-sync-pending-p (techo-sync-record id))))
        (techo-e2e-since mark) (techo-e2e-node id))
      (save-at nil)
      (techo-e2e-check "at: taken out here, one PUT, and the node has none"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (null (alist-get 'props (techo-e2e-node id))))
        (techo-e2e-since mark) (techo-e2e-node id))
      (let* ((node (techo-e2e-node id))
             (answer (techo-e2e-other
                      "PUT" (concat "/v1/nodes/" id)
                      `((title . ,(alist-get 'title node)) (body . ,(alist-get 'body node))
                        (content_type . "text/org") (props . ((at . "2026-12-02"))))
                      (list (cons "If-Match" (format "\"%d\"" (alist-get 'revision node)))))))
        (techo-e2e-check "at: the other device sets its own TECHO_AT"
          (eql (plist-get answer :status) 200) answer)
        (setq theirs (alist-get 'revision (techo-http-json answer))))
      (save-at "2026-12-03")
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "at: changed on both sides: a 412, the head read, a review `at'; \
nothing written or sent more"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
               (eq (plist-get (techo-sync-review-of record) :kind) 'at)
               (string-search ":TECHO_AT: 2026-12-03\n" (techo-e2e-bytes file))
               (equal (alist-get 'props (techo-e2e-node id)) '((at . "2026-12-02")))
               (string-search "both changed the TECHO_AT" (or (techo-sync-behind file) "")))
          (techo-e2e-since mark) record))
      (setq mark (techo-e2e-mark))
      (techo-sync-resolve file)
      (techo-e2e-wait)
      (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
        (techo-e2e-check "at: resolved keeping the file: one PUT on the server's version sends \
the person's TECHO_AT"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (equal (alist-get 'props node) '((at . "2026-12-03")))
               (eql (alist-get 'revision node) (1+ theirs))
               (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record)))
          (techo-e2e-since mark) node record)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-review-shown ()
  "A review `title' shown, then taken from its view, on the real server (M4c1).
shown.org's title is changed on both sides: a 412, the head read, a
review.  The view shows both titles, and asks the server nothing.  Its
key takes the server's version: the file holds the server's title, the
kept copy the person's text byte for byte, and nothing is sent.  Then
forgotten."
  (let* ((id (techo-e2e-new-note "shown.org" (techo-e2e-plain-text "Shown")))
         (file (techo-e2e-file "shown.org")) (mark nil) (theirs nil) (mine nil))
    (setq theirs (techo-e2e-edit id "Shown, theirs" (alist-get 'body (techo-e2e-node id))))
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward "#+title: Shown ")
      (replace-match "#+title: Shown, mine ")
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (setq mine (techo-e2e-bytes file))
    (techo-e2e-check "review shown: the title changed on both sides: a 412, the head read, a review"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
           (eq (plist-get (techo-sync-review-of (techo-sync-record id)) :kind) 'title)
           (string-search "techo-sync-show-review" (or (techo-sync-behind file) "")))
      (techo-e2e-since mark) (techo-sync-record id))
    (setq mark (techo-e2e-mark))
    (techo-sync-show-review file)
    (with-current-buffer techo-review-buffer
      (let ((shown (buffer-string)))
        (techo-e2e-check "review shown: the view holds both titles; nothing is asked or written"
          (and (string-search "-#+title: Shown, mine " shown)
               (string-search "+#+title: Shown, theirs\n" shown)
               (null (techo-e2e-since mark)) (equal (techo-e2e-bytes file) mine))
          shown (techo-e2e-since mark)))
      (let ((this-command 'techo-review-take)) (call-interactively this-command)))
    (techo-e2e-wait)
    (let ((bytes (techo-e2e-bytes file)) (record (techo-sync-record id)))
      (techo-e2e-check "review shown: taken from the view: the server's title in the file, the \
person's text kept, nothing sent"
        (and (null (techo-e2e-since mark))
             (string-search "\n#+title: Shown, theirs\n" bytes)
             (equal (mapcar (lambda (kept) (list (plist-get kept :text) (plist-get kept :revision)))
                            (techo-sync-show-replaced file))
                    (list (list mine theirs)))
             (null (plist-get record :review)) (not (techo-sync-pending-p record))
             (eql (plist-get (plist-get record :base) :revision) theirs))
        (techo-e2e-since mark) bytes record))
    (kill-buffer techo-review-buffer)
    (kill-buffer techo-replaced-buffer)
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-made-markdown (id body)
  "As the other device, make node ID's content text/markdown, its BODY.
Return the revision it made."
  (let* ((node (techo-e2e-node id))
         (answer (techo-e2e-other
                  "PUT" (concat "/v1/nodes/" id)
                  `((title . ,(alist-get 'title node)) (body . ,body)
                    (content_type . "text/markdown"))
                  (list (cons "If-Match" (format "\"%d\"" (alist-get 'revision node)))))))
    (techo-e2e-check "the other device makes its content text/markdown"
      (eql (plist-get answer :status) 200) answer)
    (alist-get 'revision (techo-http-json answer))))

(defun techo-e2e-content-type ()
  "Check a head whose content type is not Org, against a body edited here (M3a1).
ct.org, made by enrolment; the other device makes its content
text/markdown, the body as it was; a save here meets a 412, the head
is read, and the Note is in review, `content-type', nothing written.
Keeping the file sends it on the server's version as text/org.  The
other device makes it text/markdown again, and a save here is in
review again: taking the server's version writes its body into the
file as a read-only source block, and sends nothing (slice M3d2).
Then forgotten."
  (let* ((id (techo-e2e-new-note "ct.org" (techo-e2e-plain-text "Kind of text")))
         (file (techo-e2e-file "ct.org")) (mark nil) (theirs nil))
    (cl-flet ((reviewed (line)
                (setq theirs (techo-e2e-made-markdown id (alist-get 'body (techo-e2e-node id)))
                      mark (techo-e2e-mark))
                (with-current-buffer (find-file-noselect file)
                  (goto-char (point-max))
                  (insert line)
                  (save-buffer)
                  (kill-buffer))
                (techo-e2e-wait)
                (let ((record (techo-sync-record id)))
                  (techo-e2e-check "content type: a save here meets a 412, the head is read, a \
review `content-type'; nothing written or sent more"
                    (and (equal (techo-e2e-since mark)
                                '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
                         (eq (plist-get (techo-sync-review-of record) :kind) 'content-type)
                         (string-suffix-p line (techo-e2e-bytes file))
                         (equal (alist-get 'content_type (techo-e2e-node id)) "text/markdown")
                         (string-search "is text/markdown on the server since its revision"
                                        (or (techo-sync-behind file) "")))
                    (techo-e2e-since mark) record))))
      (reviewed "* mine\n")
      (setq mark (techo-e2e-mark))
      (techo-sync-resolve file)
      (techo-e2e-wait)
      (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
        (techo-e2e-check "content type: kept, the file goes on the server's version as text/org"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (equal (alist-get 'content_type node) "text/org")
               (string-suffix-p "* mine\n" (alist-get 'body node))
               (eql (alist-get 'revision node) (1+ theirs))
               (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record)))
          (techo-e2e-since mark) node record))
      (reviewed "* mine again\n")
      (setq mark (techo-e2e-mark))
      (techo-sync-resolve file t)
      (techo-e2e-wait)
      (let ((bytes (techo-e2e-bytes file)) (record (techo-sync-record id)))
        (techo-e2e-check "content type: taking the server's version writes its body as a \
read-only source block; nothing is sent"
          (and (null (techo-e2e-since mark))
               (string-search ":TECHO_CONTENT_TYPE: text/markdown\n" bytes)
               (string-search "\n#+begin_src markdown\n,* body " bytes)
               (string-suffix-p "\n,* mine\n#+end_src\n" bytes)
               (null (plist-get record :review)) (not (techo-sync-pending-p record))
               (eql (plist-get (plist-get record :base) :revision) theirs))
          (techo-e2e-since mark) bytes record)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defconst techo-e2e-markdown-body
  (concat "# Plums " techo-e2e-scripts "\n\nRipe now,  \nnot later\n* not a heading\n#+end_src")
  "A Markdown body of the other device's.
A hard break's trailing spaces, lines Org would read as its own, and
no final newline.")

(defun techo-e2e-markdown ()
  "The done-when's Markdown half (slice M3d2, the owner's D9(a)).
md.org, made here; the other device makes it Markdown, at rest: the
poll writes it as a source block, escaped, and sends nothing.  Visited,
the block is read-only.  A tag changed here, `delete-trailing-whitespace'
at the save, goes in one PUT, and the server's body and content type
are byte for byte the other device's, the trailing spaces and the
missing final newline kept.  An edit of the block made anyway is held
with words, and nothing reaches the server; `techo-sync-revert-body'
puts the block back and releases the Note, sending nothing; the next
save, a title, goes, the server's body exact again.  Then forgotten."
  (let* ((id (techo-e2e-new-note "md.org" (techo-e2e-plain-text "Plums")))
         (file (techo-e2e-file "md.org"))
         (block (concat "#+begin_src markdown\n# Plums " techo-e2e-scripts
                        "\n\nRipe now,  \nnot later\n,* not a heading\n,#+end_src\n#+end_src\n"))
         (mark nil) (wire nil) (start (float-time)))
    (techo-e2e-made-markdown id techo-e2e-markdown-body)
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((bytes (techo-e2e-bytes file)))
      (techo-e2e-check "markdown: at rest, the file takes it as a source block; nothing is sent"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
             (string-search ":TECHO_CONTENT_TYPE: text/markdown\n" bytes)
             (string-suffix-p block bytes)
             (not (techo-sync-pending-p (techo-sync-record id)))
             (= 1 (techo-e2e-told-since start "\\`md\\.org is text/markdown on the server since \
its revision")))
        (techo-e2e-since mark) bytes))
    ;; A tag changed here, `delete-trailing-whitespace' at the save (R1).
    (let ((sent (techo-e2e-limit-save
                 file (lambda ()
                        (techo-e2e-check "markdown: visited, the block is read-only"
                          (save-excursion
                            (goto-char (point-min))
                            (search-forward "Ripe now")
                            (equal (get-text-property (match-beginning 0) 'read-only)
                                   techo-note-read-only-words)))
                        (add-hook 'before-save-hook #'delete-trailing-whitespace nil t)
                        (techo-e2e-set-property "TECHO_TAGS" "[\"fruit\"]"))))
          (there (techo-e2e-node id)))
      (techo-e2e-check "markdown: a tag changed here goes in one PUT, the server's body and type \
byte for byte"
        (and (equal (car sent) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'body there) techo-e2e-markdown-body)
             (equal (alist-get 'content_type there) "text/markdown")
             (equal (alist-get 'tags there) ["fruit"])
             (string-suffix-p block (techo-e2e-bytes file))
             (null (techo-sync-precheck-hold (techo-sync-record id))))
        sent there))
    ;; An edit of the block made anyway: held, nothing sent.
    (setq start (float-time))
    (let ((sent (techo-e2e-limit-save file (lambda ()
                                             (goto-char (point-min))
                                             (search-forward "not later")
                                             (let ((inhibit-read-only t)) (insert ", or now"))))))
      (techo-e2e-check "markdown: an edit of the block is held with words; nothing reaches the server"
        (and (equal sent '(nil nil))
             (eq (plist-get (techo-sync-precheck-hold (techo-sync-record id)) :rule) 'read-only-body)
             (= 1 (techo-e2e-told-since start "\\`md\\.org is saved here but not sent: its body is \
text/markdown"))
             (string-search "read-only-body" (or (techo-sync-behind file) "")))
        sent (techo-sync-record id)))
    ;; Put back: the block as agreed, the Note released, nothing sent.
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire))
    (techo-sync-revert-body file)
    (techo-e2e-wait)
    (techo-e2e-check "markdown: the revert puts the block back and releases the Note; nothing is sent"
      (and (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire))
           (string-suffix-p block (techo-e2e-bytes file))
           (null (techo-sync-precheck-hold (techo-sync-record id)))
           (not (techo-sync-pending-p (techo-sync-record id))))
      (techo-e2e-since mark) (techo-sync-record id))
    ;; The next save goes.
    (let ((sent (techo-e2e-limit-save file (techo-e2e-retitled "Plums later")))
          (there (techo-e2e-node id)))
      (techo-e2e-check "markdown: the next save goes, the server's body and type byte for byte"
        (and (equal (car sent) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'title there) "Plums later")
             (equal (alist-get 'body there) techo-e2e-markdown-body)
             (equal (alist-get 'content_type there) "text/markdown"))
        sent there))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

(defun techo-e2e-plain-text (title)
  "Return a new Note's text, TITLE its title: enrolment gives it its drawer.
Enrolment writes no tags line, which a write of the server's version
would add: the bytes show that a change of state writes nothing."
  (format "#+title: %s %s\n* body %s\n" title techo-e2e-scripts techo-e2e-scripts))

(defun techo-e2e-inode (file)
  "Return FILE's inode and device."
  (file-attribute-file-identifier (file-attributes file)))

(defun techo-e2e-put-away (id route)
  "As the other device, put node ID away by ROUTE at its revision; return status.
ROUTE is \"trash\" or \"untrash\", a POST, or \"delete\", the DELETE."
  (let ((revision (alist-get 'revision (techo-e2e-node id))))
    (plist-get (if (equal route "delete")
                   (techo-e2e-other "DELETE" (concat "/v1/nodes/" id) nil
                                    (list (cons "If-Match" (format "\"%d\"" revision))))
                 (techo-e2e-other "POST" (concat "/v1/nodes/" id "/" route) nil
                                  (list (cons "If-Match" (format "\"%d\"" revision)))))
               :status)))

(defun techo-e2e-told-since (start regexp)
  "Return how many lines shown to the person since START match REGEXP."
  (seq-count (lambda (l) (and (>= (car l) start) (memq (nth 1 l) '(stop wait refused user))
                              (string-match-p regexp (nth 2 l))))
             techo-sync-log))

(defun techo-e2e-trash ()
  "The local trash (slice M2d1): the other device trashes, untrashes and purges.
t.org, at rest and closed, is trashed: the poll reads the page only,
and the file moves to t.org_trash, its bytes whole; untrashed, it
moves back, enrolled again, and an edit then lands; trashed and
deleted, null items come and the text is kept in t.org_trash, gone and
purged.  u.org, open in a buffer, is trashed: the move waits, the
words naming the buffer; killed, the next poll moves it.  p.org holds
a refused save when it is trashed and deleted: it stays, with its
edit, gone and purged, saying so.  Nothing is ever sent but reads and
p.org's refused save.  Its Notes are kept for the missing phase
\(`techo-e2e-missing'), which lists them and then forgets them, so no
later listing holds them.  Return them, (NAME ID FILE) each: FILE is
where the Note's text is now."
  (let* ((start (float-time))
         (t-id (techo-e2e-new-note "t.org" (techo-e2e-plain-text "Trash")))
         (t-file (techo-e2e-file "t.org")) (t-trash (concat (techo-e2e-file "t.org") "_trash"))
         (t-text (techo-e2e-bytes t-file)) (t-inode (techo-e2e-inode t-file))
         (u-id (techo-e2e-new-note "u.org" (techo-e2e-plain-text "Open")))
         (u-file (techo-e2e-file "u.org")) (u-trash (concat (techo-e2e-file "u.org") "_trash"))
         (p-id (techo-e2e-new-note "p.org" (techo-e2e-plain-text "Purged")))
         (p-file (techo-e2e-file "p.org"))
         (mark nil) (wire (techo-e2e-mark)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "trash: t.org is as enrolment made it, with no tags line"
      (and (string-prefix-p ":PROPERTIES:\n:ID: " t-text)
           (not (string-search ":TECHO_TAGS:" t-text)))
      t-text)
    ;; 1. Trashed, closed: the page only; the file moves whole.
    (techo-e2e-check "trash: the other device trashes t.org" (eql (techo-e2e-put-away t-id "trash") 200))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((record (techo-sync-record t-id)))
      (techo-e2e-check "trash: the poll reads the page only"
        (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
        (techo-e2e-since mark))
      (techo-e2e-check "trash: t.org is gone, t.org_trash holds its bytes and inode exactly, the \
base trashed"
        (and (not (file-exists-p t-file)) (equal (techo-e2e-bytes t-trash) t-text)
             (equal (techo-e2e-inode t-trash) t-inode)
             (equal (plist-get (plist-get record :base) :state) "trashed")
             (equal (plist-get record :file) (file-truename t-trash))
             (equal (plist-get record :trash) (list :from (file-truename t-file)))
             (not (member (file-truename t-file) (techo-sync-field :enrolled)))
             (null (techo-sync-feed-stop)))
        record (techo-sync-field :enrolled))
      (techo-e2e-check "trash: the person is told where the text is, by the Note's name"
        (= 1 (techo-e2e-told-since start "\\`t\\.org was trashed on the server: its text is in \
.*t\\.org_trash, and it comes back if untrashed\\'"))))
    ;; 2. Untrashed: back byte for byte, enrolled again; an edit then lands.
    (techo-e2e-check "trash: the other device untrashes t.org" (eql (techo-e2e-put-away t-id "untrash") 200))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((record (techo-sync-record t-id)))
      (techo-e2e-check "untrash: t.org is back byte for byte, its inode kept, t.org_trash gone, \
enrolled again, the person told"
        (and (equal (techo-e2e-bytes t-file) t-text) (not (file-exists-p t-trash))
             (equal (techo-e2e-inode t-file) t-inode)
             (= 1 (techo-e2e-told-since start "\\`t\\.org is on the server again: it is back \
from t\\.org_trash\\'"))
             (equal (plist-get (plist-get record :base) :state) "active")
             (equal (plist-get record :file) (file-truename t-file))
             (null (plist-get record :trash))
             (member (file-truename t-file) (techo-sync-field :enrolled)))
        record))
    (techo-e2e-edit t-id (concat "Trash " techo-e2e-scripts) "* edited after the untrash\n")
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "untrash: an edit of the other device then lands in t.org"
      (string-suffix-p "\n* edited after the untrash\n" (techo-e2e-bytes t-file))
      (techo-e2e-bytes t-file))
    ;; 3. Trashed and deleted: null items; the text kept in t.org_trash.
    (let ((bytes (techo-e2e-bytes t-file)))
      (techo-e2e-check "purge: the other device trashes t.org" (eql (techo-e2e-put-away t-id "trash") 200))
      (techo-e2e-check "purge: the other device deletes t.org" (eql (techo-e2e-put-away t-id "delete") 204))
      (setq mark (techo-e2e-mark))
      (techo-sync-poll)
      (techo-e2e-wait)
      (let ((record (techo-sync-record t-id)))
        (techo-e2e-check "purge: null items came, and the page only was asked"
          (and (cl-some (lambda (i) (eq (alist-get 'node i) :null))
                        (alist-get 'items (plist-get (car techo-e2e-pages) :json)))
               (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200))))
          (techo-e2e-since mark))
        (techo-e2e-check "purge: the text is in t.org_trash; gone and purged; the feed not stopped"
          (and (not (file-exists-p t-file)) (equal (techo-e2e-bytes t-trash) bytes)
               (plist-get record :gone) (plist-get record :purged)
               (equal (plist-get record :trash) (list :from (file-truename t-file)))
               (null (techo-sync-feed-stop)))
          record)
        (techo-e2e-check "purge: the person is told the text is kept"
          (= 1 (techo-e2e-told-since start "\\`t\\.org was purged on the server: its text is kept \
in .*t\\.org_trash\\'")))))
    ;; 4. Open in a buffer with undo history: nothing done to it; the move
    ;; waits, naming it; closed, it moves.
    (let* ((buffer (find-file-noselect u-file))
           (undo (with-current-buffer buffer
                   (save-excursion (goto-char (point-max)) (insert "x") (delete-char -1))
                   (let ((after-save-hook nil) (make-backup-files nil)) (save-buffer))
                   buffer-undo-list))
           (bytes (techo-e2e-bytes u-file)) (inode (techo-e2e-inode u-file)))
      (techo-e2e-check "open: the other device trashes u.org" (eql (techo-e2e-put-away u-id "trash") 200))
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "open: u.org stays while open in its buffer, nothing written into it or \
the file, its undo history kept, the words naming it"
        (and (file-exists-p u-file) (not (file-exists-p u-trash)) undo
             (equal (techo-e2e-bytes u-file) bytes) (equal (techo-e2e-inode u-file) inode)
             (equal (plist-get (plist-get (techo-sync-record u-id) :base) :state) "trashed")
             (with-current-buffer buffer
               (and (not (buffer-modified-p)) (eq buffer-undo-list undo)
                    (equal (buffer-string) bytes)))
             (= 1 (techo-e2e-told-since start "\\`u\\.org was trashed on the server: u\\.org is \
open in buffer u\\.org: close it, then poll, and u\\.org moves to .*u\\.org_trash\\'")))
        (techo-sync-record u-id))
      (kill-buffer buffer)
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "open: closed, the next poll moves u.org"
        (and (not (file-exists-p u-file)) (equal (techo-e2e-bytes u-trash) bytes))))
    ;; 5. A refused save, then trashed and deleted: it stays, saying so.
    (with-current-buffer (find-file-noselect p-file)
      (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "kept: p.org's save is refused"
      (eq (plist-get (techo-sync-record p-id) :state) 'refused))
    (let ((bytes (techo-e2e-bytes p-file)))
      (techo-e2e-check "kept: the other device trashes p.org" (eql (techo-e2e-put-away p-id "trash") 200))
      (techo-e2e-check "kept: the other device deletes p.org" (eql (techo-e2e-put-away p-id "delete") 204))
      (techo-sync-poll)
      (techo-e2e-wait)
      (let ((record (techo-sync-record p-id)))
        (techo-e2e-check "kept: p.org stays with its edit, gone and purged, saying so"
          (and (equal (techo-e2e-bytes p-file) bytes)
               (not (file-exists-p (concat p-file "_trash")))
               (plist-get record :gone) (plist-get record :purged)
               (= 1 (techo-e2e-told-since start "\\`p\\.org was purged on the server: it holds an \
edit not sent; its text is kept here, and nothing of it is sent: M-x techo-rekey sends it as \
a new node, and M-x techo-keep-local keeps it here only (k or l in M-x techo-missing)\\'"))
               (null (techo-sync-feed-stop)))
          record)))
    (techo-e2e-check "trash: nothing was sent but reads and p.org's refused save"
      (cl-every (lambda (r) (or (equal (car r) "GET") (equal r '("PUT" "/v1/nodes/ID" 400))))
                (techo-e2e-since wire))
      (techo-e2e-since wire))
    (list (list "t.org" t-id t-trash) (list "u.org" u-id u-trash) (list "p.org" p-id p-file))))

(defun techo-e2e-missing (trashed)
  "The missing list and restore (slice M2d2).
d.org, made by enrolment and at rest, is deleted here, and the other
device edits it: the poll reads the page only, the node stays active
on the server, and `techo-missing' lists d.org as deleted.  Restored:
one GET, labelled a restore; the file holds the server's version, the
edit in it, under enrolment's drawer; the Note rests on that revision,
no longer listed nor behind.  Nothing of the phase is sent for d.org's
node but its create and reads: no POST, no DELETE.  TRASHED is the
trash phase's Notes, (NAME ID FILE) each: t.org and p.org are listed
purged, u.org trashed.  Then every Note of both phases is forgotten,
so no later listing holds them."
  (let* ((wire (techo-e2e-mark))
         (d-id (techo-e2e-new-note "d.org" (techo-e2e-plain-text "Deleted")))
         (d-file (techo-e2e-file "d.org"))
         (title (concat "Deleted here " techo-e2e-scripts))
         (body "* edited by the other device while deleted here\n")
         (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "missing: d.org is at rest, as enrolment made it, with no tags line"
      (let ((record (techo-sync-record d-id)))
        (and (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
             (not (string-search ":TECHO_TAGS:" (techo-e2e-bytes d-file)))))
      (techo-sync-record d-id))
    ;; 1. Deleted here, edited there: the page only; listed, not trashed.
    (delete-file d-file)
    (techo-e2e-edit d-id title body)
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "missing: the poll reads the page only"
      (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
      (techo-e2e-since mark))
    (let ((node (techo-e2e-node d-id)))
      (techo-e2e-check "missing: the node is still active on the server, the edit in it"
        (and (equal (alist-get 'state node) "active") (equal (alist-get 'body node) body))
        node))
    (techo-e2e-check "missing: d.org is behind, its words naming the restore"
      (string-search "M-x techo-restore-local-copy" (or (techo-sync-behind d-file) ""))
      (techo-sync-behind d-file))
    (let ((entry (assoc d-id (techo-missing))))
      (techo-e2e-check "missing: techo-missing lists d.org as deleted"
        (equal entry (list d-id "d.org" (plist-get (techo-sync-record d-id) :file) 'deleted
                           "missing here (deleted, renamed or moved); the server keeps it"))
        entry))
    ;; 2. Restored: one read, then the server's version, at rest.
    (setq mark (techo-e2e-mark))
    (techo-e2e-check "restore: the read is asked" (techo-restore-local-copy d-file))
    (techo-e2e-wait)
    (techo-e2e-check "restore: one GET, labelled a restore"
      (equal (techo-e2e-labelled-since mark) '(("restore d.org" "GET" "/v1/nodes/ID" 200)))
      (techo-e2e-labelled-since mark))
    (let ((record (techo-sync-record d-id)) (node (techo-e2e-node d-id)))
      (techo-e2e-check "restore: d.org holds the server's version, the edit in it, under \
enrolment's drawer"
        (equal (techo-e2e-bytes d-file)
               (format ":PROPERTIES:\n:ID: %s\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: \
text/org\n:END:\n#+title: %s\n%s" d-id title body))
        (techo-e2e-bytes d-file))
      (techo-e2e-check "restore: the Note rests on the server's revision, no longer listed nor behind"
        (and (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
             (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
             (null (plist-get record :intent)) (null (plist-get record :behind))
             (equal (plist-get record :agreed-hash)
                    (secure-hash 'sha256 (encode-coding-string (techo-e2e-bytes d-file)
                                                               'utf-8-unix)))
             (null (assoc d-id (techo-missing))) (null (techo-sync-behind d-file)))
        record))
    (techo-e2e-check "missing: no POST or DELETE went: d.org's create, the pages, the restore's read"
      (equal (techo-e2e-since wire) '(("PUT" "/v1/nodes/ID" 201) ("GET" "/v1/changes" 200)
                                      ("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since wire))
    ;; 3. The trash phase's Notes, listed before they are forgotten.
    (let ((listed (techo-missing)))
      (techo-e2e-check "missing: t.org and p.org are listed purged, u.org trashed"
        (equal (mapcar (lambda (note) (cons (car note) (nth 3 (assoc (nth 1 note) listed))))
                       trashed)
               '(("t.org" . purged) ("u.org" . trashed) ("p.org" . purged)))
        listed))
    (dolist (file (cons d-file (mapcar (lambda (note) (nth 2 note)) trashed)))
      (techo-sync-forget file))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "missing: forgotten, the feed goes on, nothing listed"
      (and (null (techo-sync-feed-stop))
           (cl-notany #'techo-sync-record (cons d-id (mapcar #'cadr trashed)))
           (null (techo-missing)))
      (techo-sync-feed-stop) (techo-missing))))

(defun techo-e2e-missing-key (id key)
  "Press KEY on node ID's row of the missing list, shown anew.
Return the row's entry, or nil when ID has none."
  (techo-missing)
  (with-current-buffer techo-missing-buffer
    (goto-char (point-min))
    (while (not (or (eobp) (equal (car (tabulated-list-get-id)) id)))
      (forward-line 1))
    (let ((entry (tabulated-list-get-id)))
      (when entry (call-interactively (key-binding (kbd key))))
      entry)))

(defun techo-e2e-missing-trash ()
  "The missing list's one-key trash (slice M3e9b).
dt.org, at rest, is deleted here: `techo-missing' lists it deleted.
The key t on its row sends one `POST .../trash', on the node's
revision; the server holds it trashed, its text whole; no file is
made here, and its row is `held' then, its move to the local trash
having no file to move.  The key again, and a poll, send nothing.
Then it is forgotten."
  (let* ((id (techo-e2e-new-note "dt.org" (techo-e2e-plain-text "Deleted, then trashed")))
         (file (techo-e2e-file "dt.org"))
         (node (techo-e2e-node id))
         (mark nil) (wire nil) (sent nil) (entry nil))
    (techo-e2e-poll)
    (delete-file file)
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire) sent (length techo-e2e-sent)
          entry (techo-e2e-missing-key id "t"))
    (techo-e2e-wait)
    (techo-e2e-check "missing: dt.org, deleted here, has its row, as deleted"
      (eq (nth 3 entry) 'deleted)
      entry)
    (techo-e2e-check "missing: the key t there is the list's one-key trash"
      (eq (with-current-buffer techo-missing-buffer (key-binding (kbd "t")))
          #'techo-missing-trash)
      (with-current-buffer techo-missing-buffer (key-binding (kbd "t"))))
    (techo-e2e-check "missing: t on its row is one POST .../trash, 200, on the node's revision"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/trash" 200)))
           (equal (mapcar (lambda (r) (seq-take r 3)) (techo-e2e-wire-since wire))
                  '(("POST" "/v1/nodes/ID/trash" 200)))
           (equal (mapcar (lambda (r) (nth 3 r)) (techo-e2e-sent-since sent))
                  (list (format "\"%d\"" (alist-get 'revision node)))))
      (techo-e2e-since mark) (techo-e2e-wire-since wire) (techo-e2e-sent-since sent))
    (let ((now (techo-e2e-node id)))
      (techo-e2e-check "missing: the server has it trashed, its title and body as they were"
        (and (equal (alist-get 'state now) "trashed")
             (equal (list (alist-get 'title now) (alist-get 'body now))
                    (list (alist-get 'title node) (alist-get 'body node))))
        now))
    (setq mark (techo-e2e-mark) entry (techo-e2e-missing-key id "t"))
    (techo-e2e-poll)
    (techo-e2e-check "missing: its row is held after; t again and a poll send nothing, no file made"
      (and (eq (nth 3 entry) 'held)
           (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (not (file-exists-p file)) (not (file-exists-p (concat file "_trash"))))
      entry (techo-e2e-since mark) (techo-sync-record id))
    (techo-sync-forget file)
    (kill-buffer techo-missing-buffer)
    (techo-e2e-check "missing: dt.org forgotten" (null (techo-sync-record id)))))

;;;; Re-key and keep-local (slice M3e2)

(defconst techo-e2e-rekey-line "* an edit kept through a purge\n"
  "The line p.org and q.org hold when the other device purges them (slice M3e2).")

(defun techo-e2e-rekey-edit (file line tags)
  "Visit FILE: make its TECHO_TAGS TAGS, nil none, add LINE when given, then save.
The buffer is killed after the save."
  (with-current-buffer (find-file-noselect file)
    (techo-e2e-set-property "TECHO_TAGS" tags)
    (when line (goto-char (point-max)) (insert line))
    (set-buffer-modified-p t)
    (save-buffer)
    (kill-buffer)))

(defun techo-e2e-id-opens (id file)
  "Return the truename of the file an Org link to ID opens, FILE scanned for IDs.
Org's own lookup, `org-id-update-id-locations' then the link opened,
in a table of this run's: the file a re-key wrote keeps its Org `ID'."
  (let ((org-id-locations-file (expand-file-name "org-id-locations" (techo-e2e-getenv "DIR")))
        (org-id-locations nil) (org-id-files nil) (opened nil))
    (org-id-update-id-locations (list file) t)
    (save-window-excursion
      (with-temp-buffer
        (org-link-open-from-string (concat "[[id:" id "]]"))
        (setq opened (and (buffer-file-name) (file-truename (buffer-file-name))))
        (when (buffer-file-name) (kill-buffer))))
    opened))

(defun techo-e2e-rekey ()
  "Re-key and keep-local (slice M3e2): p.org and q.org, purged with an edit unsent.
Each, made by enrolment, gets an edit the server refuses, for a tag it
refuses; the other device trashes and deletes both, and a poll shows
them purged, kept in place, the choice named.  The tag put right and
saved, nothing is sent (D4).  p.org is re-keyed: one create, of a new
node N that holds the edit; its drawer keeps `ID' O and gains
`TECHO_ID' N; O stays deleted, and an Org link to O still opens p.org;
an edit of p.org then goes to N.  q.org is kept here only: nothing is
sent for it, at a retry, across a restart and at a save after it, and
it stays kept.
Both are then forgotten, so no later phase holds them."
  (let* ((start (float-time))
         (p-id (techo-e2e-new-note "rekey/p.org" (techo-e2e-plain-text "Re-keyed")))
         (q-id (techo-e2e-new-note "rekey/q.org" (techo-e2e-plain-text "Kept here")))
         (p-file (techo-e2e-file "rekey/p.org")) (q-file (techo-e2e-file "rekey/q.org"))
         (mark nil) (wire nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    ;; 1. An edit the server refuses, then both purged on the other device.
    (dolist (file (list p-file q-file))
      (techo-e2e-rekey-edit file techo-e2e-rekey-line techo-e2e-refused-tags))
    (techo-e2e-wait)
    (techo-e2e-check "rekey: the edits of p.org and q.org are refused"
      (equal (mapcar (lambda (id) (plist-get (techo-sync-record id) :state)) (list p-id q-id))
             '(refused refused))
      (techo-sync-record p-id) (techo-sync-record q-id))
    (dolist (id (list p-id q-id))
      (techo-e2e-check "rekey: the other device trashes it" (eql (techo-e2e-put-away id "trash") 200))
      (techo-e2e-check "rekey: the other device deletes it" (eql (techo-e2e-put-away id "delete") 204)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "rekey: both purged, kept in place, and offered the choice by name"
      (and (cl-every (lambda (id)
                       (let ((record (techo-sync-record id)))
                         (and (plist-get record :purged)
                              (equal (techo-sync-rekey-offer record) '(rekey keep)))))
                     (list p-id q-id))
           (file-exists-p p-file) (file-exists-p q-file)
           (= 2 (techo-e2e-told-since start "was purged on the server: it holds an edit not sent; \
.*M-x techo-rekey .*M-x techo-keep-local")))
      (techo-sync-record p-id) (techo-sync-record q-id))
    ;; 2. The tag put right and saved: nothing goes till the person chooses (D4).
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire))
    (dolist (file (list p-file q-file)) (techo-e2e-rekey-edit file nil nil))
    (techo-e2e-wait)
    (techo-e2e-check "rekey: a save before the choice sends nothing"
      (and (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire)))
      (techo-e2e-since mark) (techo-e2e-wire-since wire))
    ;; 3. p.org re-keyed: one new node holds the edit; its drawer keeps ID O.
    (setq mark (techo-e2e-mark))
    (techo-rekey p-file)
    (techo-e2e-wait)
    (let* ((new (plist-get (techo-sync-record p-id) :rekeyed))
           (node (and new (techo-e2e-node new)))
           (bytes (techo-e2e-bytes p-file)))
      (techo-e2e-check "rekey: one create, the new node's, and nothing else"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
        (techo-e2e-since mark))
      (techo-e2e-check "rekey: the new node holds the edit, its tag put right"
        (and node (string-suffix-p techo-e2e-rekey-line (alist-get 'body node))
             (eql (alist-get 'revision node) 1) (equal (alist-get 'tags node) []))
        node)
      (techo-e2e-check "rekey: p.org keeps ID O and gains TECHO_ID N, once"
        (and (string-search (concat "\n:ID: " p-id "\n:TECHO_ID: " new "\n") (concat "\n" bytes))
             (= 1 (techo-e2e-count ":TECHO_ID:" bytes))
             (string-suffix-p techo-e2e-rekey-line bytes))
        bytes)
      (techo-e2e-check "rekey: the old node stays deleted on the server"
        (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" p-id)) :status) 404))
      (techo-e2e-check "rekey: an Org link to O still opens p.org"
        (equal (techo-e2e-id-opens p-id p-file) (file-truename p-file)))
      (techo-e2e-check "rekey: N's record is p.org's, at rest, agreed; O's retired, offered nothing"
        (let ((n (techo-sync-record new)) (o (techo-sync-record p-id)))
          (and (eq (plist-get n :machine) 'upload) (eq (plist-get n :state) 'idle)
               (not (techo-sync-pending-p n)) (equal (plist-get n :rekey-of) p-id)
               (equal (plist-get (techo-sync--record-of-file p-file) :id) new)
               (null (plist-get o :intent)) (equal (plist-get o :rekeyed) new)
               (null (techo-sync-rekey-offer o)) (null (assoc p-id (techo-missing)))))
        (techo-sync-record new) (techo-sync-record p-id))
      (setq mark (techo-e2e-mark))
      (techo-e2e-rekey-edit p-file "* after the re-key\n" nil)
      (techo-e2e-wait)
      (techo-e2e-check "rekey: an edit of p.org then goes to the new node"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (string-suffix-p "* after the re-key\n" (alist-get 'body (techo-e2e-node new))))
        (techo-e2e-since mark)))
    ;; 4. q.org kept here only: nothing is sent for it, across a restart.
    (setq wire (techo-e2e-wire))
    (techo-keep-local q-file)
    (techo-e2e-check "keep: q.org is kept here only, listed so"
      (and (techo-sync-kept-local-p (techo-sync-record q-id))
           (eq (nth 3 (assoc q-id (techo-missing))) 'kept))
      (techo-sync-record q-id) (assoc q-id (techo-missing)))
    ;; A retry of it sends nothing either (M3e2's fix round).
    (techo-sync-retry q-file)
    (techo-e2e-wait)
    (techo-sync-reset)
    (techo-e2e-check "keep: a later session signs in" (eq (techo-sync-login) 'signed-in))
    (techo-e2e-wait)
    (techo-e2e-rekey-edit q-file "* kept, after a restart\n" nil)
    (techo-e2e-wait)
    (techo-sync-resume q-file)
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((sent (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire))))))
      (techo-e2e-check "keep: nothing was sent for q.org, at a retry, across a restart and a save"
        (and sent (cl-notany (lambda (entry) (string-search q-id (aref entry 1))) sent))
        sent))
    (techo-e2e-check "keep: q.org holds its edits, still kept here only"
      (let ((record (techo-sync-record q-id)) (bytes (techo-e2e-bytes q-file)))
        (and (techo-sync-kept-local-p record) (string-search techo-e2e-rekey-line bytes)
             (string-suffix-p "* kept, after a restart\n" bytes)
             (not (or (plist-get record :in-flight) (plist-get record :owed)))
             (eq (nth 3 (assoc q-id (techo-missing))) 'kept)))
      (techo-sync-record q-id))
    ;; 5. Both forgotten, so no later phase holds them.
    (let ((new (plist-get (techo-sync-record p-id) :rekeyed)))
      (techo-sync-forget p-file)
      (techo-sync-forget q-file)
      (techo-e2e-check "rekey: p.org and q.org forgotten, nothing of them listed"
        (and (null (techo-sync-record new)) (null (techo-sync-record q-id))
             (null (assoc q-id (techo-missing))) (null (assoc p-id (techo-missing))))
        (techo-sync-record new) (techo-sync-record q-id)))))

(defun techo-e2e-tags-after-a-rekey ()
  "Check that a tag command ends though a re-keyed node left a write given up.
The write of p.org's old node O, refused for a tag not proven, is still
on O's record, its fate never learnt, and could carry any name.  O is
deleted for good, so the command does not watch it: a tag no node has
is removed, one call, and the command is over at its page (slice
M4a10)."
  (let ((left (seq-filter (lambda (record)
                            (and (plist-get record :rekeyed)
                                 (seq-some #'techo-sync--unsettled-p (plist-get record :given-up))))
                          (mapcar #'techo-sync-record (techo-store-ids techo-sync--store))))
        (mark (techo-e2e-mark)))
    (techo-e2e-check "after a re-key: the old node's write is still given up, not settled"
      (= (length left) 1)
      left)
    (techo-e2e-command "every node" #'techo-tags-remove "rkgone")
    (techo-e2e-wait)
    (techo-e2e-poll)
    (techo-e2e-check "after a re-key: a tag command makes one call, and is over"
      (and (equal (techo-e2e-changes-since mark) '(("POST" "/v1/tags/remove" 200)))
           (null (techo-sync-field :tag-commands)))
      (techo-e2e-since mark) (techo-sync-field :tag-commands))))

;;;; Trash, untrash and purge from here (slice M3e4)

(defun techo-e2e-state (id)
  "Return the state of node ID on the server now, or 404 for no such node."
  (let ((answer (techo-e2e-other "GET" (concat "/v1/nodes/" id))))
    (if (eql (plist-get answer :status) 404) 404
      (alist-get 'state (techo-http-json answer)))))

(defmacro techo-e2e-answering-yes (&rest body)
  "Run BODY, `yes-or-no-p' answering yes; return what it asked, oldest first."
  (declare (indent 0) (debug t))
  `(let ((asked nil))
     (cl-letf (((symbol-function 'yes-or-no-p) (lambda (prompt) (push prompt asked) t)))
       ,@body)
     (nreverse asked)))

(defun techo-e2e-put-away-here ()
  "Trash, untrash and purge from here (slice M3e4): a Note, then a Task.
w.org, at rest: `techo-trash' sends one `POST .../trash', the server
holds it trashed, and the file moves whole to w.org_trash;
`techo-untrash', by its own name, one `POST .../untrash', active, the
file back, enrolled again.  Trashed again, then `techo-purge', which
asks once: one `DELETE', the server holds no node, the text is kept in
w.org_trash, not enrolled, and nothing is offered; the feed's purge
item sends nothing more.  A Task, Wash, in wt.org: trashed at its
heading, which stays where it is; untrashed; trashed and purged, its
TECHO_KIND line taken out, its ID kept, and a save of the file then
sends nothing.  Each command sends its one request and nothing else."
  (let* ((start (float-time))
         (w-id (techo-e2e-new-note "away/w.org" (techo-e2e-plain-text "Away")))
         (w-file (techo-e2e-file "away/w.org")) (w-trash (concat (techo-e2e-file "away/w.org") "_trash"))
         (w-text (techo-e2e-bytes w-file))
         (wt-file (techo-e2e-write "away/wt.org"
                                   (concat "#+title: Away errands\n* TODO Wash " techo-e2e-scripts
                                           "\nThe car.\n* Notes\nplain text\n")))
         (t-id nil) (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    ;; 1. Trashed from here: one POST; the file moves to its local trash.
    (setq mark (techo-e2e-mark))
    (techo-trash w-file)
    (techo-e2e-wait)
    (let ((record (techo-sync-record w-id)))
      (techo-e2e-check "away: a trash from here is one POST, the node trashed on the server"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/trash" 200)))
             (equal (techo-e2e-state w-id) "trashed"))
        (techo-e2e-since mark))
      (techo-e2e-check "away: w.org moves whole to w.org_trash, the wish made and gone"
        (and (not (file-exists-p w-file)) (equal (techo-e2e-bytes w-trash) w-text)
             (equal (plist-get (plist-get record :base) :state) "trashed")
             (null (plist-get record :life)) (null (plist-get record :move))
             (not (member (file-truename w-file) (techo-sync-field :enrolled))))
        record))
    ;; 2. Untrashed from here, by its own name: one POST; the file back.
    (setq mark (techo-e2e-mark))
    (techo-untrash w-file)
    (techo-e2e-wait)
    (techo-e2e-check "away: an untrash from here is one POST, the file back and enrolled"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/untrash" 200)))
           (equal (techo-e2e-state w-id) "active")
           (equal (techo-e2e-bytes w-file) w-text) (not (file-exists-p w-trash))
           (member (file-truename w-file) (techo-sync-field :enrolled)))
      (techo-e2e-since mark))
    ;; 3. Trashed again, then purged: asked once, one DELETE; the text kept.
    (techo-trash w-file)
    (techo-e2e-wait)
    (setq mark (techo-e2e-mark))
    (let ((asked (techo-e2e-answering-yes (techo-purge w-file))))
      (techo-e2e-wait)
      (let ((record (techo-sync-record w-id)))
        (techo-e2e-check "away: a purge asks once, naming the node, and sends one DELETE"
          (and (= 1 (length asked)) (string-search "w.org" (car asked))
               (string-search "cannot be undone" (car asked))
               (equal (techo-e2e-since mark) '(("DELETE" "/v1/nodes/ID" 204)))
               (eql (techo-e2e-state w-id) 404))
          asked (techo-e2e-since mark))
        (techo-e2e-check "away: purged, its text kept in w.org_trash, not enrolled, offered nothing"
          (and (techo-sync--purged-here-p record) (equal (techo-e2e-bytes w-trash) w-text)
               (null (techo-sync-rekey-offer record))
               (not (member (file-truename w-trash) (techo-sync-field :enrolled)))
               (= 1 (techo-e2e-told-since start "\\`w\\.org is purged on the server, for good, \
as asked: its text is kept in ")))
          record)))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "away: the feed's purge items send nothing, and offer no re-key"
      (and (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (null (techo-sync-rekey-offer (techo-sync-record w-id)))
           (zerop (techo-e2e-told-since start "w\\.org.*techo-rekey")))
      (techo-e2e-since mark))
    ;; 4. A Task: trashed at its heading, which stays; untrashed; purged.
    (techo-e2e-enrol-tasks wt-file)
    (techo-e2e-in-tasks wt-file (lambda () (techo-e2e-enrol-heading "* TODO Wash")))
    (setq t-id (car (techo-e2e-task-ids wt-file)))
    (let ((bytes (techo-e2e-bytes wt-file)))
      (dolist (step '((trash "trashed") (untrash "active") (trash "trashed")))
        (setq mark (techo-e2e-mark))
        (with-current-buffer (find-file-noselect wt-file)
          (goto-char (point-min))
          (search-forward "* TODO Wash")
          (funcall (if (eq (car step) 'trash) #'techo-trash #'techo-untrash) wt-file (point))
          (kill-buffer))
        (techo-e2e-wait)
        (techo-e2e-check (format "away: a Task's %s from here is one POST, its heading in place"
                                 (car step))
          (and (equal (techo-e2e-since mark)
                      (list (list "POST" (format "/v1/nodes/ID/%s" (car step)) 200)))
               (equal (techo-e2e-state t-id) (cadr step))
               (equal (techo-e2e-bytes wt-file) bytes))
          (techo-e2e-since mark)))
      (setq mark (techo-e2e-mark))
      (with-current-buffer (find-file-noselect wt-file)
        (goto-char (point-min))
        (search-forward "* TODO Wash")
        (ignore (techo-e2e-answering-yes (techo-purge wt-file (point))))
        (kill-buffer))
      (techo-e2e-wait)
      (techo-e2e-check "away: a Task purged from here loses its TECHO_KIND line, its ID kept"
        (and (equal (techo-e2e-since mark) '(("DELETE" "/v1/nodes/ID" 204)))
             (eql (techo-e2e-state t-id) 404)
             (equal (techo-e2e-bytes wt-file)
                    (string-replace (concat ":ID: " t-id "\n:TECHO_KIND: task\n")
                                    (concat ":ID: " t-id "\n") bytes))
             (null (techo-e2e-task-ids wt-file)))
        (techo-e2e-since mark) (techo-e2e-bytes wt-file)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks wt-file (lambda () (search-forward "The car.") (replace-match "The van." t t)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "away: a save of the Task's file after its purge sends nothing"
      (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
      (techo-e2e-since mark))))

(defun techo-e2e-folder-under (id title parent)
  "Return a Project file's text for node ID with TITLE, filed under PARENT, Spring."
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: project\n:TECHO_PARENT: [[id:" parent
          "][Spring]]\n:TECHO_CONTENT_TYPE: text/org\n:END:\n" (techo-e2e-plain-text title)))

(defun techo-e2e-sent-since (count)
  "Return the requests sent since COUNT of `techo-e2e-sent', oldest first.
As (METHOD PATH REQUEST-ID IF-MATCH), node IDs in the path as ID."
  (mapcar (lambda (s) (list (nth 1 s) (replace-regexp-in-string "[0-9a-f-]\\{36\\}" "ID" (nth 2 s))
                            (nth 5 s) (nth 7 s)))
          (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) count)))))

(defun techo-e2e-folder-purge ()
  "A folder's purge from here (slice M3e5): two nodes in it, one of them trashed.
fg.org, Spring, a Project, holds fp.org, Winter edition, a Project,
which holds fa.org and fb.org, Notes; fb.org is trashed from here.
`techo-purge' on fp.org asks once, naming it and where its nodes go;
then move-children calls, fp.org's `If-Match' and no request ID, till
one moves none: fa.org goes under fg.org, and fb.org, in the trash, is
left: the review has_children, and nothing more goes.  A poll reads
fa.org again, and its TECHO_PARENT names fg.org.  fb.org is purged from
here; then `techo-sync-resolve' on fp.org goes on: a call that moves
none and leaves none, fp.org's trash, its `DELETE'.  The server holds
no fp.org, its text is kept in fp.org_trash, and fa.org is under
fg.org.  Then fg.org and fa.org are forgotten."
  (let* ((start (float-time)) (stamp (truncate (* 1000 (float-time))))
         (gid (techo-sync-uuid stamp)) (fid (techo-sync-uuid (1+ stamp)))
         (aid (techo-sync-uuid (+ 2 stamp))) (bid (techo-sync-uuid (+ 3 stamp)))
         (gfile (techo-e2e-write "purge/fg.org" (techo-e2e-folder-text gid "project" "Spring")))
         (ffile (techo-e2e-write "purge/fp.org" (techo-e2e-folder-under fid "Winter edition" gid)))
         (afile (techo-e2e-write "purge/fa.org" (techo-e2e-child-text aid fid "Kept")))
         (bfile (techo-e2e-write "purge/fb.org" (techo-e2e-child-text bid fid "Binned")))
         (ftext nil) (mark nil) (sent nil))
    (dolist (file (list gfile ffile afile bfile))
      (techo-e2e-enrol file)
      (techo-e2e-wait))
    (techo-e2e-check "folder purge: fp.org is under fg.org, fa.org and fb.org under fp.org"
      (and (equal (alist-get 'parent (techo-e2e-node fid)) gid)
           (equal (mapcar (lambda (id) (alist-get 'parent (techo-e2e-node id))) (list aid bid))
                  (list fid fid)))
      (techo-e2e-node fid))
    (techo-trash bfile)
    (techo-e2e-wait)
    (techo-e2e-check "folder purge: fb.org is trashed from here" (equal (techo-e2e-state bid) "trashed"))
    (setq ftext (techo-e2e-bytes ffile))
    ;; 1. The question, then the calls till one moves none: the review.
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (let ((asked (techo-e2e-answering-yes (techo-purge ffile))))
      (techo-e2e-wait)
      (techo-e2e-check "folder purge: one question, naming fp.org, where its nodes go, for good"
        (and (= 1 (length asked)) (string-search "fp.org" (car asked))
             (string-search "under Spring" (car asked)) (string-search "cannot be undone" (car asked)))
        asked))
    (techo-e2e-check "folder purge: move-children till one moves none, no request ID, nothing more"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move-children" 200)
                                           ("POST" "/v1/nodes/ID/move-children" 200)))
           (equal (techo-e2e-sent-since sent)
                  '(("POST" "/v1/nodes/ID/move-children" nil "\"1\"")
                    ("POST" "/v1/nodes/ID/move-children" nil "\"1\""))))
      (techo-e2e-since mark) (techo-e2e-sent-since sent))
    (techo-e2e-check "folder purge: fa.org is under fg.org, fb.org left in fp.org, fp.org active"
      (and (equal (alist-get 'parent (techo-e2e-node aid)) gid)
           (equal (alist-get 'parent (techo-e2e-node bid)) fid)
           (equal (techo-e2e-state fid) "active"))
      (techo-e2e-node aid) (techo-e2e-node bid))
    (techo-e2e-check "folder purge: the review has_children, told once and listed"
      (and (techo-sync--children-review-p (techo-sync-record fid))
           (= 1 (techo-e2e-told-since start "\\`fp\\.org's purge waits for you: it still holds 1 \
node on the server"))
           (string-prefix-p "in review has_children" (techo-sync-behind ffile)))
      (techo-sync-record fid))
    ;; 2. A poll reads fa.org again: its TECHO_PARENT names fg.org.
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "folder purge: fa.org, read again, names fg.org, nothing of it waits"
      (and (equal (techo-e2e-file-parent afile) gid)
           (equal (plist-get (plist-get (techo-sync-record aid) :base) :parent) gid)
           (null (plist-get (techo-sync-record aid) :recheck))
           (null (plist-get (techo-sync-record bid) :recheck)))
      (techo-e2e-bytes afile) (techo-sync-record aid))
    ;; 3. fb.org purged; resolved, the purge goes on and ends.
    (ignore (techo-e2e-answering-yes (techo-purge bfile)))
    (techo-e2e-wait)
    (techo-e2e-check "folder purge: fb.org is purged" (eql (techo-e2e-state bid) 404))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-sync-resolve ffile)
    (techo-e2e-wait)
    (techo-e2e-check "folder purge: resolved, a call that moves none, the trash, the DELETE"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move-children" 200)
                                           ("POST" "/v1/nodes/ID/trash" 200)
                                           ("DELETE" "/v1/nodes/ID" 204)))
           (null (nth 2 (car (techo-e2e-sent-since sent))))
           (nth 2 (nth 1 (techo-e2e-sent-since sent)))
           (equal (nth 3 (nth 2 (techo-e2e-sent-since sent))) "\"2\""))
      (techo-e2e-since mark) (techo-e2e-sent-since sent))
    (let ((record (techo-sync-record fid)))
      (techo-e2e-check "folder purge: fp.org is gone, its text kept in fp.org_trash, fa.org in fg.org"
        (and (eql (techo-e2e-state fid) 404) (techo-sync--purged-here-p record)
             (null (plist-get record :life)) (null (plist-get record :life-folder))
             (not (file-exists-p ffile)) (equal (techo-e2e-bytes (concat ffile "_trash")) ftext)
             (not (member (file-truename (concat ffile "_trash")) (techo-sync-field :enrolled)))
             (equal (alist-get 'parent (techo-e2e-node aid)) gid)
             (= 1 (techo-e2e-told-since start "\\`fp\\.org is purged on the server, for good, as \
asked: .*its nodes went under Spring .* first\\'")))
        record))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "folder purge: the feed's items after it send nothing but reads"
      (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
      (techo-e2e-since mark))
    (techo-sync-forget afile)
    (techo-sync-forget gfile)))

(defun techo-e2e-refusal (id)
  "Check the Note ID: a refused save stops with a message; a new save is sent.
Return its buffer."
  (let* ((file (techo-e2e-file "a.org")) (buffer (find-file-noselect file))
         (before (alist-get 'revision (techo-e2e-node id))) (mark (techo-e2e-mark)) refused tags)
    (with-current-buffer buffer
      (setq tags (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags))
      (save-buffer)
      (techo-e2e-wait)
      (setq refused (techo-sync-record id))
      (techo-e2e-check "refused: one PUT, answered 400"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 400)))
        (techo-e2e-since mark))
      (techo-e2e-check "refused: the record says so"
        (and (eq (plist-get refused :state) 'refused)
             (equal (plist-get refused :refusal-code) "invalid_request")
             (= 1 (length (plist-get refused :given-up))))
        refused)
      (techo-e2e-check "refused: the user is told"
        (cl-some (lambda (l) (string-match-p "refused the save" (nth 2 l)))
                 (seq-take techo-sync-log 5)))
      (techo-e2e-check "refused: the server is unchanged"
        (eql (alist-get 'revision (techo-e2e-node id)) before))
      (techo-e2e-set-property "TECHO_TAGS" tags)
      (goto-char (point-min))
      (re-search-forward "^#\\+title: .*$")
      (replace-match "#+title: Errands again")
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "a save that differs is sent with a new request ID"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (not (equal (plist-get (car (plist-get refused :given-up)) :rid)
                           (car (last (plist-get record :ids)))))
               (null (plist-get record :given-up)) (eq (plist-get record :state) 'idle))
          (techo-e2e-since mark) record)))
    buffer))

(defun techo-e2e-precondition-failed (id buffer)
  "Check the Note ID in BUFFER: a save over an unseen version meets a 412.
The head is read: the other device replaced the lines the save
changed, so the Note is in review, nothing written or sent.  The
person makes the file hold both and saves, then resolves: one PUT, on
top of the server's version.  Then the other device moves the Note into
a Project it makes, not synced here, while an edit here is unsaved;
saved, it meets a 412 again: its head is under another parent, which
is taken (M3b3b).  The edit is merged and lands on the moved node, a
replace with no parent, and the file's TECHO_PARENT names the Project
by its ID.  An archive is taken since slice M3a4
\(`techo-e2e-archived').  The later phases want a.org stopped with a
write out: the proxy answers its next PUT 413, with no echo, which
stops it, its request kept."
  (let ((mark nil) (theirs nil))
    (techo-e2e-edit id "Theirs" "their body\n")
    (setq theirs (techo-e2e-node id))
    (with-current-buffer buffer
      (goto-char (point-max))
      (insert "* mine\n")
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (techo-e2e-check "412: one PUT, answered 412, then the head read"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
        (techo-e2e-since mark))
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "412: both changed the same lines: the Note is in review, saying so"
          (and (eq (plist-get record :state) 'review) (null (plist-get record :stopped))
               (eq (plist-get (techo-sync-review-of record) :kind) 'prose)
               (eql (plist-get (plist-get record :review) :revision) (alist-get 'revision theirs))
               (string-match-p "techo-sync-resolve"
                               (or (techo-sync-behind (buffer-file-name)) "")))
          record))
      (techo-e2e-check "412: the file keeps the local save"
        (string-suffix-p "* mine\n" (techo-e2e-bytes (buffer-file-name))))
      (techo-e2e-check "412: the server keeps theirs" (equal (techo-e2e-node id) theirs))
      ;; The person makes the file hold both, saves, and resolves.
      (goto-char (point-min))
      (re-search-forward "^#\\+title: .*\n")
      (delete-region (point) (point-max))
      (insert "their body\n* mine\n")
      (save-buffer)
      (techo-e2e-wait)
      (setq mark (techo-e2e-mark))
      (techo-sync-resolve (buffer-file-name))
      (techo-e2e-wait)
      (let ((record (techo-sync-record id)) (node (techo-e2e-node id)))
        (techo-e2e-check "412: resolved, keeping the file: one PUT on the server's version"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (equal (alist-get 'body node) "their body\n* mine\n")
               (eql (alist-get 'revision node) (1+ (alist-get 'revision theirs)))
               (eq (plist-get record :state) 'idle) (null (plist-get record :review))
               (not (techo-sync-pending-p record)))
          (techo-e2e-since mark) record node))
      ;; Moved by the other device while an edit here is unsaved: taken.
      (let ((now (alist-get 'revision (techo-e2e-node id)))
            (project (techo-sync-uuid (truncate (* 1000 (float-time)))))
            (sent (length techo-e2e-sent)))
        (techo-e2e-check "412: the other device makes a Project"
          (eql (plist-get (techo-e2e-other "PUT" (concat "/v1/nodes/" project)
                                           '((kind . "project") (title . "Elsewhere")
                                             (body . "") (content_type . "text/org"))
                                           '(("If-None-Match" . "*")))
                          :status)
               201))
        (goto-char (point-max))
        (insert "* after the move\n")
        (techo-e2e-check "412: the other device moves the Note into it while an edit is unsaved"
          (eql (plist-get (techo-e2e-other "POST" (concat "/v1/nodes/" id "/move")
                                           `((parent . ,project))
                                           (list (cons "If-Match" (format "\"%d\"" now))))
                          :status)
               200))
        (setq mark (techo-e2e-mark))
        (save-buffer)
        (techo-e2e-wait)
        (let* ((record (techo-sync-record id)) (node (techo-e2e-node id))
               (bytes (techo-e2e-bytes (buffer-file-name)))
               (puts (seq-filter (lambda (s) (equal (nth 1 s) "PUT"))
                                 (reverse (seq-take techo-e2e-sent
                                                    (- (length techo-e2e-sent) sent))))))
          (techo-e2e-check "412 on a moved Note: the head is read, the move taken, the edit sent \
once on it"
            (and (equal (techo-e2e-since mark)
                        '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                          ("PUT" "/v1/nodes/ID" 200)))
                 (= 2 (length puts))
                 (eq (plist-get record :state) 'idle) (null (plist-get record :stopped))
                 (not (techo-sync-pending-p record)))
            (techo-e2e-since mark) puts record)
          (techo-e2e-check "412 on a moved Note: the edit lands on the moved node, which stays moved"
            (and (equal (alist-get 'parent node) project)
                 (string-suffix-p "* after the move\n" (alist-get 'body node))
                 (equal (plist-get (plist-get record :base) :parent) project)
                 (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node)))
            node record)
          (techo-e2e-check "412 on a moved Note: the file's TECHO_PARENT names the Project, its own \
text kept"
            (and (string-search (concat "\n:TECHO_PARENT: [[id:" project "]]\n") bytes)
                 (string-suffix-p "* after the move\n" bytes)
                 (equal (buffer-substring-no-properties (point-min) (point-max)) bytes))
            bytes)))
      ;; Stopped with its write kept, for the restore phases: the proxy
      ;; answers 413 with no echo, which is never sent again.
      (techo-e2e-control "fail" '((method . "PUT") (prefix . "/v1/nodes/") (status . 413)))
      (goto-char (point-max))
      (insert "* refused by the proxy\n")
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "413 with no echo: one PUT, then a.org stops, its write kept"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 413)))
               (plist-get record :attempt)
               (string-match-p "too large (413), with no request-ID echo"
                               (or (plist-get record :stopped) "")))
          (techo-e2e-since mark) record))
      (kill-buffer))))

(defconst techo-e2e-old-cursor "000000000000000100000000000000010000000000000000"
  "A slice-8 cursor, 48 digits: this build answers it with a 410.
What the server at the pin does, not the guide's promise: the guide
after the pin no longer says such a cursor gets one.  The 410 the
guide promises is the one to a cursor kept from before a restore.")

(defun techo-e2e-expired ()
  "Check that a slice-8 cursor (48 digits) gets a 410: the feed begins again.
That 410 is what this build does, not the guide's promise
\(`techo-e2e-old-cursor').  The mark is the one synced to: no sync.
The feed asks `latest', reads each Note at rest once, a Note made for
it here, and asks the page; the Note is confirmed, its file
unchanged, and the cursor is a new one of 64 characters.  The Note
made here is then forgotten.

The replay (slice M3d5, D6): before the poll that starts the feed
again, the other device links rb.org, held here, and A2, a Note it
made and never held here, to rest.org.  The start again forgets the
store's links, and the live feed starts at `latest', past both: only
the replay, from the account's first change, brings them back.  After
it the store holds both, names A2, and agrees with the server."
  (let* ((id (techo-e2e-new-note "rest.org" (concat "#+title: Rest " techo-e2e-scripts
                                                    "\n* one\n")))
         (file (techo-e2e-file "rest.org")) (bytes (techo-e2e-bytes file))
         (b (techo-e2e-new-note "rb.org" (techo-e2e-plain-text "Rest linked")))
         (a2-title (concat "Never held " techo-e2e-scripts))
         (a2 (techo-e2e-other-note a2-title))
         (synced (techo-e2e-sync :synced)) (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-store-set-field techo-sync--store :cursor techo-e2e-old-cursor)
    (techo-e2e-check "replay: the other device links rb.org and A2 to rest.org"
      (equal (list (techo-e2e-other-link "PUT" b "related" id)
                   (techo-e2e-other-link "PUT" a2 "mentions" id))
             '(201 201)))
    (setq mark (techo-e2e-mark))
    (let ((start (float-time)))
      (techo-sync-poll)
      (techo-e2e-wait 120)
      (techo-e2e-measure 'start-again-and-replay-s (- (float-time) start)))
    (techo-e2e-check "410 (what this build does to a 48-character cursor, not the guide's \
promise): the feed starts again: latest, each Note at rest read once, the page"
      (equal (techo-e2e-live-since mark)
             '(("GET" "/v1/changes" 410) ("GET" "/v1/changes/latest" 200)
               ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/changes" 200)))
      (techo-e2e-live-since mark) (techo-sync-feed-stop))
    (let* ((replayed (seq-filter (lambda (r) (equal (plist-get r :label) "replay"))
                                 (seq-take techo-sync-requests (- (techo-e2e-mark) mark))))
           (first (car (last replayed))))
      (techo-e2e-measure 'replay-pages (length replayed))
      (techo-e2e-check "replay: after the live page, from no `after', a page at a time, to the end; \
it wrote nothing"
        (and replayed
             (equal (plist-get first :path) (format "/v1/changes?limit=%d" techo-sync-replay-limit))
             (cl-every (lambda (r) (eql (plist-get r :status) 200)) replayed)
             (equal (car (last (techo-e2e-labelled-since mark))) (list "replay" "GET" "/v1/changes" 200))
             (null (techo-store-replay techo-sync--store))
             (equal (techo-e2e-bytes file) bytes))
        (mapcar (lambda (r) (plist-get r :path)) replayed) (techo-store-replay techo-sync--store)))
    (techo-e2e-check "replay: the store holds both links into rest.org, made there before the feed \
started again, and names A2, never held here; it agrees with the server"
      (and (equal (techo-e2e-sorted-links (techo-store-links-in techo-sync--store id))
                  (techo-e2e-sorted-links (list (cons "mentions" a2) (cons "related" b))))
           (equal (plist-get (techo-store-head techo-sync--store a2) :title) a2-title)
           (null (techo-sync-record a2))
           (null (techo-e2e-edges-agree (list id b a2))))
      (techo-store-links-in techo-sync--store id) (techo-store-head techo-sync--store a2)
      (techo-e2e-edges-agree (list id b a2)))
    (techo-sync-forget (techo-e2e-file "rb.org"))
    (techo-e2e-check "410: the feed is not stopped, and its cursor is a new one of 64 characters"
      (and (null (techo-sync-feed-stop))
           (stringp (techo-sync-field :cursor)) (= 64 (length (techo-sync-field :cursor)))
           (equal (techo-e2e-sync :synced) synced))
      (techo-sync-feed-stop) (techo-sync-field :cursor))
    (let ((record (techo-sync-record id)))
      (techo-e2e-check "410: the Note at rest is confirmed, its file unchanged"
        (and (null (plist-get record :settle)) (null (plist-get record :review))
             (equal (plist-get record :base-mark) synced)
             (eq (plist-get record :state) 'idle)
             (equal (techo-e2e-bytes file) bytes))
        record))
    (techo-e2e-check "410: no Note is left to settle"
      (cl-notany (lambda (other) (plist-get (techo-sync-record other) :settle))
                 (techo-store-ids techo-sync--store))
      (mapcar (lambda (other) (techo-sync-record other)) (techo-store-ids techo-sync--store)))
    (techo-sync-forget file)))

(defun techo-e2e-store-bytes ()
  "Return the bytes of every file under the data directory, the store's among them.
Read by a child process, the scope's lock.db among them: opened and
closed in this Emacs, it would free the lock (`techo-store--guard')."
  (let ((files (seq-filter #'file-regular-p
                           (directory-files-recursively techo-data-directory ""))))
    (unless (member (file-truename (techo-store-file techo-sync--store))
                    (mapcar #'file-truename files))
      (error "The store's file is not under the data directory"))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (let* ((coding-system-for-read 'no-conversion)
             (status (apply #'call-process "cat" nil '(t nil) nil files)))
        (unless (eql status 0) (error "The data directory's files could not be read")))
      (buffer-string))))

(defun techo-e2e-raw (file)
  "Return FILE's bytes, raw."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(defun techo-e2e-no-secret-logged ()
  "Neither the key nor the password is in any log or message, nor in the store."
  (let ((logs (concat (with-current-buffer (messages-buffer) (buffer-string))
                      (format "%S %S %S" techo-sync-log techo-sync-requests
                              techo-e2e-pages)))
        (store (techo-e2e-store-bytes)))
    (techo-e2e-check "no key in a log" (not (string-search techo-sync--key logs)))
    (techo-e2e-check "no other key in a log" (not (string-search techo-e2e-other-key logs)))
    (techo-e2e-check "no key prefix in a log" (not (string-search "techo_" logs)))
    (techo-e2e-check "the store's files hold records"
      (string-search (encode-coding-string (techo-sync-field :account) 'utf-8) store))
    (techo-e2e-check "no key in the store's files"
      (not (or (string-search (encode-coding-string techo-sync--key 'utf-8) store)
               (string-search (encode-coding-string techo-e2e-other-key 'utf-8) store)
               (string-search "techo_" store))))))

;;;; Notes meet the queue through a seam (slice M3a4)

(defun techo-e2e-told (start name words)
  "Return how many lines told since START say WORDS, after the Note's NAME.
WORDS is a regexp; NAME a file name, quoted."
  (techo-e2e-told-since start (concat "\\`" (regexp-quote name) words)))

(defun techo-e2e-trash-held ()
  "A save to a Note in the server's trash is held, never sent (slice M3a4).
h.org and h2.org, made by enrolment, are trashed by the other device.
An edit of each here, saved before a poll: its PUT meets a 412 (a
stale revision is refused first, the guide's \"Putting a node away\"),
the head is read, trashed: the base takes it, and the edit is held,
kept in the file, which stays where it is.  Nothing more goes, a poll
neither; `techo-sync-behind' and `techo-missing' say so.  The other
device untrashes both: a poll tells each, once, and each edit goes by
itself (D9, slice M3e8a): it meets a 412, its head read, then lands.
A resume and a save of the file as it is send nothing more.  Then both
are forgotten."
  (let* ((start (float-time))
         (h (techo-e2e-new-note "h.org" (techo-e2e-plain-text "Held")))
         (h2 (techo-e2e-new-note "h2.org" (techo-e2e-plain-text "Held two")))
         (notes (list (cons "h.org" h) (cons "h2.org" h2)))
         (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (dolist (note notes)
      (techo-e2e-check (concat "held: the other device trashes " (car note))
        (eql (techo-e2e-put-away (cdr note) "trash") 200)))
    (setq mark (techo-e2e-mark))
    (dolist (note notes) (techo-e2e-append (car note) "* mine, held"))
    (techo-e2e-check "held: each save's PUT meets a 412, its head is read, and nothing more goes"
      (equal (techo-e2e-since mark)
             '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
               ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (dolist (note notes)
      (let ((record (techo-sync-record (cdr note))) (file (techo-e2e-file (car note)))
            (words " is in the server's trash: its edit is kept here, and nothing is sent while \
it is there\\.  When it is out of the trash you are told, and the edit goes by itself\\'"))
        (techo-e2e-check (concat "held: " (car note) " rests on the trashed head, its edit kept and held")
          (and (eq (plist-get record :state) 'idle) (techo-sync-pending-p record)
               (equal (plist-get (plist-get record :base) :state) "trashed")
               (eq (techo-sync-held record) 'held)
               (string-suffix-p "* mine, held\n" (techo-e2e-bytes file)))
          record)
        (techo-e2e-check (concat "held: " (car note) " is told once; behind and the missing list say so")
          (and (= 1 (techo-e2e-told start (car note) words))
               (string-match-p (concat "\\`" (regexp-quote (car note)) words)
                               (or (techo-sync-behind file) ""))
               (equal (nth 3 (assoc (cdr note) (techo-missing))) 'trashed)
               (string-match-p (concat "\\`" (regexp-quote (car note)) words)
                               (or (nth 4 (assoc (cdr note) (techo-missing))) "")))
          (techo-sync-behind file) (assoc (cdr note) (techo-missing)))))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "held: a poll reads the page only, and moves no file"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
           (cl-every (lambda (note) (and (file-exists-p (techo-e2e-file (car note)))
                                         (not (file-exists-p (concat (techo-e2e-file (car note))
                                                                     "_trash")))))
                     notes))
      (techo-e2e-since mark))
    (dolist (note notes)
      (techo-e2e-check (concat "held: the other device untrashes " (car note))
        (eql (techo-e2e-put-away (cdr note) "untrash") 200)))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "held: the untrash is polled, each told once, and each edit goes by itself: a \
412, the head read, then it lands"
      (and (equal (techo-e2e-since mark)
                  '(("GET" "/v1/changes" 200)
                    ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200) ("PUT" "/v1/nodes/ID" 200)
                    ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200) ("PUT" "/v1/nodes/ID" 200)))
           (cl-every (lambda (note)
                       (= 1 (techo-e2e-told start (car note) " is out of the server's trash: its held \
edit is sent\\'")))
                     notes)
           (null (assoc h (techo-missing))))
      (techo-e2e-since mark))
    (setq mark (techo-e2e-mark))
    (dolist (note notes)
      (let ((node (techo-e2e-node (cdr note))) (record (techo-sync-record (cdr note))))
        (techo-sync-resume (techo-e2e-file (car note)))
        (techo-sync-saved (techo-e2e-file (car note)))
        (techo-e2e-wait)
        (techo-e2e-check (concat "held: " (car note) "'s edit is on the active node, and nothing more goes")
          (and (null (techo-e2e-since mark))
               (equal (alist-get 'state node) "active")
               (string-suffix-p "* mine, held\n" (alist-get 'body node))
               (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
               (null (plist-get record :untrashed)) (null (plist-get record :behind)))
          (techo-e2e-since mark) node record)))
    (dolist (note notes) (techo-sync-forget (techo-e2e-file (car note))))))

(defun techo-e2e-held-at-the-proxy ()
  "A PUT held at the proxy while the other device trashes its Note (slice M3a4).
p2.org's save goes; the proxy holds the PUT, unsent, while the other
device trashes p2.org; released, the server answers 412, not 409
`wrong_state': a stale revision is refused first (the guide, \"Putting
a node away\").  The head is read, trashed, and the edit is held.
Untrashed and polled, the edit goes by itself (D9, slice M3e8a), two
PUTs with request IDs of their own, the last landing; then
`techo-sync-retry' sends nothing, no save being refused, and says so.
Then p2.org is forgotten."
  (let* ((start (float-time))
         (id (techo-e2e-new-note "p2.org" (techo-e2e-plain-text "Proxy")))
         (file (techo-e2e-file "p2.org")) (mark nil) (sent nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-control "hold" '((method . "PUT") (prefix . "/v1/nodes/")))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-max))
      (insert "* mine, held at the proxy\n")
      (save-buffer)
      (kill-buffer))
    (techo-e2e-check "proxy: the other device trashes p2.org while its PUT is held"
      (eql (techo-e2e-put-away id "trash") 200))
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (techo-e2e-check "proxy: released, the PUT meets a 412, the head is read; nothing more goes"
      (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)))
      (techo-e2e-since mark))
    (techo-e2e-check "proxy: the edit is held on the trashed head"
      (eq (techo-sync-held (techo-sync-record id)) 'held)
      (techo-sync-record id))
    (techo-e2e-check "proxy: the other device untrashes p2.org" (eql (techo-e2e-put-away id "untrash") 200))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((puts (seq-filter (lambda (s) (equal (nth 1 s) "PUT"))
                            (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent)))))
          (node (techo-e2e-node id)))
      (techo-e2e-check "proxy: the poll sends it: a 412, the head read, then it lands, each PUT \
with a request ID of its own"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)
                                            ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                                            ("PUT" "/v1/nodes/ID" 200)))
             (= 3 (length puts)) (= 3 (length (seq-uniq (mapcar (lambda (s) (nth 5 s)) puts))))
             (equal (alist-get 'state node) "active")
             (string-suffix-p "* mine, held at the proxy\n" (alist-get 'body node)))
        puts node))
    (setq mark (techo-e2e-mark))
    (techo-sync-retry file)
    (techo-e2e-wait)
    (techo-e2e-check "proxy: a retry sends nothing, saying no save was refused"
      (and (null (techo-e2e-since mark))
           (= 1 (techo-e2e-told start "p2.org" " has no refused save to send again\\'")))
      (techo-e2e-since mark))
    (techo-sync-forget file)))

(defun techo-e2e-archived ()
  "An archived head after a 412 is taken (slice M3a4): the edit merges and lands.
ar.org, made by enrolment: the other device retitles it, then archives
it.  An edit here, saved: its PUT meets a 412, the head is read,
archived; the other device's title merges into the file with the
edit, and the merge goes to the archived Note, which stays archived on
the server, holding both.  The person is told once.  Then ar.org is
forgotten."
  (let* ((start (float-time))
         (id (techo-e2e-new-note "ar.org" (techo-e2e-plain-text "Archive")))
         (file (techo-e2e-file "ar.org"))
         (theirs (concat "Archived elsewhere " techo-e2e-scripts))
         (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-edit id theirs (alist-get 'body (techo-e2e-node id)))
    (techo-e2e-check "archived: the other device archives ar.org"
      (eql (techo-e2e-put-away id "archive") 200))
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "ar.org" "* mine, after the archive")
    (let ((record (techo-sync-record id)) (node (techo-e2e-node id)) (bytes (techo-e2e-bytes file)))
      (techo-e2e-check "archived: one PUT, answered 412, the head read, then the merge's PUT lands"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                                        ("PUT" "/v1/nodes/ID" 200)))
        (techo-e2e-since mark))
      (techo-e2e-check "archived: the server holds both, and the Note is archived there still"
        (and (equal (alist-get 'state node) "archived") (equal (alist-get 'title node) theirs)
             (string-suffix-p "* mine, after the archive\n" (alist-get 'body node)))
        node)
      (techo-e2e-check "archived: the file holds both; the record rests on the archived node"
        (and (string-search (concat "#+title: " theirs "\n") bytes)
             (string-suffix-p "* mine, after the archive\n" bytes)
             (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
             (equal (plist-get (plist-get record :base) :state) "archived")
             (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node)))
        record bytes)
      (techo-e2e-check "archived: the person is told once"
        (= 1 (techo-e2e-told start "ar.org" " is archived on the server: its edit is sent to the \
archived Note\\'"))))
    (techo-sync-forget file)))

(defun techo-e2e-refused-word ()
  "A word the client proves refused is held, and its ways out (slice M4a3).
rw.org's tag is a heart as an emoji picker makes it, U+2764 and U+FE0F:
saved with a line, nothing goes.  Sent as typed, the server refuses it,
a 400: the client's list is right.  Stripped, the buffer alone changes;
saved, the tag and the line land.  Then rw.org is forgotten."
  (let* ((id (techo-e2e-new-note "rw.org" (techo-e2e-plain-text "Refused word")))
         (file (techo-e2e-file "rw.org")) (mark (techo-e2e-mark)))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" "[\"\u2764\uFE0F\"]")
      (goto-char (point-max))
      (insert "* with the word\n")
      (save-buffer)
      (techo-e2e-wait)
      (techo-e2e-check "refused word: the save is held for it, and nothing is sent"
        (and (null (techo-e2e-since mark))
             (eq (plist-get (techo-sync-precheck-hold (techo-sync-record id)) :rule) 'tag-refused))
        (techo-e2e-since mark) (techo-sync-record id))
      (techo-sync-send-tag-as-typed file)
      (techo-e2e-wait)
      (techo-e2e-check "refused word: sent as typed, the server refuses it, 400"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 400)))
             (eq (plist-get (techo-sync-record id) :state) 'refused))
        (techo-e2e-since mark) (techo-sync-record id))
      (let ((bytes (techo-e2e-bytes file)))
        (techo-sync-strip-tag file)
        (techo-e2e-check "refused word: stripped in the buffer, the file as it was"
          (and (buffer-modified-p) (equal (techo-e2e-bytes file) bytes)
               (string-search ":TECHO_TAGS: [\"\u2764\"]\n" (buffer-string)))
          (buffer-string)))
      (setq mark (techo-e2e-mark))
      (save-buffer)
      (techo-e2e-wait)
      (kill-buffer))
    (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
      (techo-e2e-check "refused word: saved, the tag and the line land, and no mark stays"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'tags node) ["\u2764"])
             (string-suffix-p "* with the word\n" (alist-get 'body node))
             (null (plist-get record :tag-marks)) (null (plist-get record :given-up)))
        (techo-e2e-since mark) node record))
    (techo-sync-forget file)))

(defun techo-e2e-retry-and-cancel ()
  "A refused save sent again; a create that never left taken back (slice M3a4).
rt.org's save of a lone accent for a tag is refused (400); `techo-sync-retry'
sends the same save again, its body the same bytes, with a new request
ID, and the server refuses it again; the person takes the tag out,
adds a line and saves, and it lands.  c.org's first save is past the
title's limit, so it makes no create; `techo-sync-cancel' forgets it,
its file kept, and the proxy's log shows no request for its node.
Then rt.org is forgotten."
  (let* ((start (float-time))
         (id (techo-e2e-new-note "rt.org" (techo-e2e-plain-text "Retry")))
         (file (techo-e2e-file "rt.org")) (mark (techo-e2e-mark)) (sent (length techo-e2e-sent)))
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-sync-retry file)
    (techo-e2e-wait)
    (let ((puts (seq-filter (lambda (s) (equal (nth 1 s) "PUT"))
                            (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent))))))
      (techo-e2e-check "retry: the refused save goes again, the same bytes, a new request ID; \
refused again"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 400) ("PUT" "/v1/nodes/ID" 400)))
             (= 2 (length puts))
             (not (equal (nth 5 (car puts)) (nth 5 (cadr puts))))
             (equal (nth 6 (car puts)) (nth 6 (cadr puts)))
             (= 1 (techo-e2e-told start "rt.org" ": its refused save goes again, with a new \
request ID\\'")))
        puts (techo-e2e-since mark)))
    (setq mark (techo-e2e-mark))
    ;; The tag out alone is the text the server holds: nothing would be due.
    (with-current-buffer (find-file-noselect file)
      (techo-e2e-set-property "TECHO_TAGS" nil)
      (goto-char (point-max))
      (insert "* fixed\n")
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "retry: the tag taken out and a line added, the save lands"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (eq (plist-get (techo-sync-record id) :state) 'idle))
      (techo-e2e-since mark) (techo-sync-record id))
    (techo-sync-forget file)
    (let* ((wire (techo-e2e-wire)) (cfile (techo-e2e-file "c.org"))
           (cid (techo-e2e-new-note "c.org" (concat "#+title: " (make-string 1001 ?x) "\n* body\n")))
           (bytes (techo-e2e-bytes cfile)))
      (techo-e2e-check "cancel: c.org's create is held for its title, never sent"
        (let ((record (techo-sync-record cid)))
          (and (eq (plist-get record :state) 'queued) (null (plist-get record :ids))))
        (techo-sync-record cid))
      (techo-sync-cancel cfile)
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "cancel: c.org is forgotten, its file kept as it was, the person told"
        (and (null (techo-sync-record cid)) (equal (techo-e2e-bytes cfile) bytes)
             (not (member (file-truename cfile) (techo-sync-field :enrolled)))
             (= 1 (techo-e2e-told start "c.org" " is cancelled: its create never left, so nothing \
was sent; it is no longer synced, and its file is kept as it is\\'")))
        (techo-sync-record cid))
      (let ((entries (append (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire)))) nil)))
        (techo-e2e-check "cancel: the proxy's log shows no request for c.org's node"
          (and entries (cl-notany (lambda (e) (string-search cid (aref e 1))) entries))
          entries)))))

;;;; The status list (slice M4c3)

(defun techo-e2e-status-row (id)
  "Return the status list's row of node ID now, or nil when it has none."
  (seq-find (lambda (row) (equal (plist-get row :id) id)) (techo-status)))

(defun techo-e2e-status-act (id command)
  "Run COMMAND by `techo-status-act' on node ID's line of the status list.
The list is as `techo-status' drew it last.  Return the names it offered."
  (let ((offered nil))
    (with-current-buffer techo-status-buffer
      (goto-char (point-min))
      (while (and (not (eobp))
                  (not (equal (plist-get (get-text-property (point) 'techo-status-row) :id) id)))
        (forward-line 1))
      (techo-e2e-check "status list: the node has a line to act on"
        (not (eobp))
        id (buffer-string))
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (_prompt collection &rest _)
                   (setq offered (all-completions "" collection))
                   (symbol-name command))))
        (techo-status-act)))
    offered))

(defun techo-e2e-status-list ()
  "The status list and its ways out, against the server (slice M4c3).
1. sq.org, a Project, made on the server.  2. sp.org, a Project tagged
with a lone accent: its create is refused (400).  3. s1.org and s2.org,
Notes under sp.org: each waits, and no request names either.  4. sp.org
is forgotten: both are orphaned, `techo-sync-cancel' first; the list and
the tags view, drawn, send nothing.  5. s1.org is filed under sq.org:
one create, and no row.  6. s2.org is cancelled from its row: nothing of
its node ever reached the proxy.  7. s1.org is made read-only and its
node edited on the other device: the write is blocked, the file as it
was; writable again, a poll writes it.  8. sf.org, a Project holding
sx.org, trashed: its purge ends in the review has_children, cancelled
from its row, only reads sent.  Then the files are forgotten and the
views' buffers killed."
  (let* ((stamp (truncate (* 1000 (float-time))))
         (qid (techo-sync-uuid stamp)) (pid (techo-sync-uuid (1+ stamp)))
         (aid (techo-sync-uuid (+ 2 stamp))) (bid (techo-sync-uuid (+ 3 stamp)))
         (fid (techo-sync-uuid (+ 4 stamp))) (xid (techo-sync-uuid (+ 5 stamp)))
         (qfile (techo-e2e-write "sq.org" (techo-e2e-folder-text qid "project" "Filed here")))
         (pfile (techo-e2e-write
                 "sp.org" (string-replace ":TECHO_CONTENT_TYPE:"
                                          (concat ":TECHO_TAGS: " techo-e2e-refused-tags
                                                  "\n:TECHO_CONTENT_TYPE:")
                                          (techo-e2e-folder-text pid "project" "Refused folder"))))
         (afile (techo-e2e-write "s1.org" (techo-e2e-child-text aid pid "First orphan")))
         (bfile (techo-e2e-write "s2.org" (techo-e2e-child-text bid pid "Second orphan")))
         (ffile (techo-e2e-write "sf.org" (techo-e2e-folder-text fid "project" "Purged folder")))
         (xfile (techo-e2e-write "sx.org" (techo-e2e-child-text xid fid "Binned")))
         (mark nil) (wire nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    ;; 1. and 2. A folder on the server, and one refused.
    (techo-e2e-enrol qfile)
    (techo-e2e-wait)
    (techo-e2e-check "status list: sq.org is on the server"
      (equal (techo-e2e-state qid) "active")
      (techo-e2e-state qid))
    (setq mark (techo-e2e-mark))
    (techo-e2e-enrol pfile)
    (techo-e2e-wait)
    (techo-e2e-check "status list: sp.org's create is refused, 400, and it is not on the server"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 400)))
           (eql (techo-e2e-state pid) 404))
      (techo-e2e-since mark) (techo-sync-record pid))
    ;; 3. Two Notes under it wait.
    (setq wire (techo-e2e-wire))
    (techo-e2e-enrol afile)
    (techo-e2e-enrol bfile)
    (techo-e2e-wait)
    (let ((entries (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire)))))
          (rows (mapcar #'techo-e2e-status-row (list aid bid))))
      (techo-e2e-check "status list: s1.org and s2.org wait, and no request names either"
        (and (cl-notany (lambda (e) (or (string-search aid (aref e 1)) (string-search bid (aref e 1))))
                        entries)
             (equal (mapcar (lambda (row) (plist-get row :state)) rows) '(waiting waiting)))
        rows entries))
    ;; 4. Their parent forgotten, both are orphaned.
    (techo-sync-forget pfile)
    (techo-e2e-wait)
    (let ((rows (mapcar #'techo-e2e-status-row (list aid bid))))
      (techo-e2e-check "status list: sp.org forgotten, both are orphaned creates, cancel first"
        (and (null (techo-sync-record pid))
             (cl-every (lambda (row)
                         (and (eq (plist-get row :state) 'orphaned)
                              (eq (plist-get row :kind) 'create)
                              (eq (car (plist-get row :commands)) 'techo-sync-cancel)))
                       rows))
        rows (techo-sync-record pid)))
    ;; The list and the tags view send nothing.
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire))
    (let ((rows (techo-status))
          (view (techo-tags-view "status")))
      (techo-e2e-check "status list: the list and the tags view send nothing, in the shell's log or \
the proxy's"
        (and (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire)))
        (techo-e2e-since mark) (techo-e2e-wire-since wire) rows view))
    ;; 5. s1.org given a parent on the server.
    (setq mark (techo-e2e-mark))
    (techo-e2e-refile afile qid)
    (techo-e2e-wait)
    (let ((row (techo-e2e-status-row aid)) (node (techo-e2e-node aid)))
      (techo-e2e-check "status list: s1.org filed under sq.org is created there, once, and has no row"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
             (equal (alist-get 'parent node) qid)
             (null row))
        (techo-e2e-since mark) node row))
    ;; 6. s2.org cancelled from its row.
    (let ((bytes (techo-e2e-bytes bfile)) (row (techo-e2e-status-row bid)))
      (let ((offered (techo-e2e-status-act bid 'techo-sync-cancel)))
        (techo-sync-poll)
        (techo-e2e-wait)
        (techo-e2e-check "status list: s2.org cancelled from its row: no record, its file as it was"
          (and (member "techo-sync-cancel" offered)
               (null (techo-sync-record bid))
               (equal (techo-e2e-bytes bfile) bytes))
          row offered (techo-sync-record bid) (techo-e2e-bytes bfile))))
    ;; The log is taken before the other device asks for the node.
    (let ((entries (append (alist-get 'entries (techo-e2e-control "wire" '((since . 0)))) nil)))
      (techo-e2e-check "status list: the proxy's whole log names s2.org's node nowhere"
        (and entries (cl-notany (lambda (e) (string-search bid (aref e 1))) entries))
        (seq-filter (lambda (e) (string-search bid (aref e 1))) entries))
      (techo-e2e-check "status list: the server has no node of s2.org"
        (eql (techo-e2e-state bid) 404)
        (techo-e2e-state bid)))
    ;; 7. A read-only file: the write into it is blocked, then made.
    (let ((bytes (techo-e2e-bytes afile))
          (title (alist-get 'title (techo-e2e-node aid)))
          (theirs (concat "* body " techo-e2e-scripts "\n* edited there\n")))
      (unwind-protect
          (progn
            (set-file-modes afile #o444)
            (techo-e2e-edit aid title theirs)
            (setq mark (techo-e2e-mark))
            (techo-sync-poll)
            (techo-e2e-wait)
            (let ((row (techo-e2e-status-row aid)))
              (techo-e2e-check "status list: s1.org read-only: blocked, the file as it was, nothing \
written to the server"
                (and (eq (plist-get row :state) 'blocked)
                     (eq (plist-get row :kind) 'file-unwritable)
                     (equal (techo-e2e-bytes afile) bytes)
                     (cl-notany (lambda (r) (member (car r) '("PUT" "POST"))) (techo-e2e-since mark)))
                row (techo-e2e-bytes afile) (techo-e2e-since mark)))
            (set-file-modes afile #o644)
            (techo-sync-poll)
            (techo-e2e-wait)
            (let ((row (techo-e2e-status-row aid)))
              (techo-e2e-check "status list: writable again, the poll writes the other device's line, \
and s1.org has no row"
                (and (string-search "* edited there\n" (techo-e2e-bytes afile))
                     (null row))
                row (techo-e2e-bytes afile))))
        (set-file-modes afile #o644)))
    ;; 8. A folder's purge, cancelled from its row.
    (dolist (file (list ffile xfile))
      (techo-e2e-enrol file)
      (techo-e2e-wait))
    (techo-trash xfile)
    (techo-e2e-wait)
    (techo-e2e-check "status list: sx.org is in sf.org, trashed from here"
      (and (equal (alist-get 'parent (techo-e2e-node xid)) fid)
           (equal (techo-e2e-state xid) "trashed"))
      (techo-e2e-node xid))
    (ignore (techo-e2e-answering-yes (techo-purge ffile)))
    (techo-e2e-wait)
    (let ((row (techo-e2e-status-row fid)))
      (techo-e2e-check "status list: sf.org's purge is in review has_children, resolve or cancel"
        (and (eq (plist-get row :state) 'review)
             (eq (plist-get row :kind) 'has-children)
             (equal (plist-get row :commands)
                    '(techo-sync-show-review techo-sync-resolve techo-sync-cancel)))
        row (techo-sync-record fid)))
    (setq mark (techo-e2e-mark))
    (let ((offered (techo-e2e-status-act fid 'techo-sync-cancel)))
      (techo-sync-poll)
      (techo-e2e-wait)
      (let ((row (techo-e2e-status-row fid)))
        (techo-e2e-check "status list: the purge cancelled from its row: only reads, sf.org active, \
no row, its file there"
          (and (member "techo-sync-cancel" offered)
               (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
               (equal (techo-e2e-state fid) "active")
               (null row)
               (file-exists-p ffile))
          offered (techo-e2e-since mark) (techo-e2e-state fid) row (techo-sync-record fid))))
    ;; Nothing is left behind.
    (dolist (file (list afile qfile xfile ffile))
      (techo-sync-forget file))
    (techo-e2e-check "status list: each of its nodes is forgotten"
      (cl-notany #'techo-sync-record (list qid pid aid bid fid xid))
      (mapcar #'techo-sync-record (list qid pid aid bid fid xid)))
    (dolist (file (list bfile ffile))
      (when-let* ((buffer (find-buffer-visiting file)))
        (kill-buffer buffer)))
    (kill-buffer techo-status-buffer)
    (kill-buffer techo-tags-view-buffer)))

;;;; A write landed, read back; a create's ID another's (slice M3b1)

(defun techo-e2e-node-paths (mark)
  "Return the shell's requests on Notes' nodes since MARK: (METHOD PATH STATUS).
Each ID reads `ID'; the client-wide wait's probe and the feed's are left out."
  (seq-filter (lambda (r) (string-prefix-p "/v1/nodes/" (nth 1 r))) (techo-e2e-since mark)))

(defun techo-e2e-read-back ()
  "A write that landed with its answer lost is read back, and decided from (M3b1).
rb.org's edit is saved: the proxy sends its PUT on and drops the
answer, and holds the PUT sent again for it.  The other device changes
another line meanwhile.  Released, the same request, its ID the same,
is replayed at the revision it made, the node past it: the client reads
that revision's copy (`GET /v1/nodes/{id}/revisions/{r}'), then the
head, and merges the other device's line into the file from it.  The
server holds the edit exactly once, and nothing more is sent.  Then
rb.org is forgotten."
  (let* ((id (techo-e2e-new-note "rb.org" (concat (techo-e2e-plain-text "Read back")
                                                  "* two\n* three\n")))
         (file (techo-e2e-file "rb.org")) (mark nil) (sent nil) (landed nil)
         (mine "* mine, its answer lost\n"))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-control "lose" '((method . "PUT") (prefix . "/v1/nodes/") (hold_next . t)
                                (seconds . 45)))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    ;; Saved with no wait: the PUT sent again stays out, held at the proxy.
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-max))
      (insert mine)
      (save-buffer)
      (kill-buffer))
    ;; The client's timeout, the client-wide wait and its probe come first.
    (techo-e2e-until "read back: the PUT sent again is held at the proxy" 120
                     (lambda () (>= (seq-count (lambda (s) (equal (nth 1 s) "PUT"))
                                               (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent)))
                                    2)))
    (setq landed (alist-get 'revision (techo-e2e-node id)))
    (techo-e2e-check "read back: the lost PUT landed, its edit on the server"
      (string-search mine (alist-get 'body (techo-e2e-node id)))
      (techo-e2e-node id))
    (let ((node (techo-e2e-node id)))
      (techo-e2e-edit id (alist-get 'title node)
                      (string-replace "* two\n" "* TWO, theirs\n" (alist-get 'body node))))
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (let* ((node (techo-e2e-node id)) (record (techo-sync-record id)) (bytes (techo-e2e-bytes file))
           (puts (seq-filter (lambda (s) (equal (nth 1 s) "PUT"))
                             (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent))))))
      (techo-e2e-check "read back: the same request sent again, replayed; the copy read, then the \
head; nothing more sent"
        (and (equal (cdr (techo-e2e-node-paths mark))
                    (list '("PUT" "/v1/nodes/ID" 200)
                          (list "GET" (format "/v1/nodes/ID/revisions/%d" landed) 200)
                          '("GET" "/v1/nodes/ID" 200)))
             (= 2 (length puts)) (equal (nth 5 (car puts)) (nth 5 (cadr puts))))
        (techo-e2e-node-paths mark) puts)
      (techo-e2e-check "read back: the server holds the edit exactly once, and the other line"
        (and (= 1 (techo-e2e-count mine (alist-get 'body node)))
             (string-search "* TWO, theirs\n" (alist-get 'body node)))
        node)
      (techo-e2e-check "read back: the file holds both; the record rests on the server's revision"
        (and (= 1 (techo-e2e-count mine bytes)) (string-search "* TWO, theirs\n" bytes)
             (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record))
             (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node)))
        record bytes))
    (techo-sync-forget file)))

(defun techo-e2e-count (needle haystack)
  "Return how many times NEEDLE is in HAYSTACK."
  (let ((count 0) (start 0))
    (while (setq start (string-search needle haystack start))
      (setq count (1+ count) start (+ start (length needle))))
    count))

(defun techo-e2e-identity ()
  "A create whose ID another device used first: a review `identity' (M3b1).
The other device makes a node under an ID; then id.org, holding that
ID in its drawer, is enrolled and saved here.  Its create meets an
echoed 412, and no ID of this Note's was given up: the node is not
ours.  The Note goes to review, told once, and nothing more is sent;
the other device's node is untouched, and a resolve sends nothing.
Forget gives the file a new ID, nothing else in it changed; enrolled
and saved again, it is made under that ID with its text, and the
other device's node is still untouched.  Then id.org is forgotten."
  (let* ((start (float-time)) (id (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (file (techo-e2e-file "id.org"))
         (theirs (concat "Theirs first " techo-e2e-scripts)) (mark nil))
    (let ((answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                   `((kind . "note") (title . ,theirs) (body . "* theirs\n")
                                     (content_type . "text/org"))
                                   '(("If-None-Match" . "*")))))
      (techo-e2e-check "identity: the other device makes a node under the ID"
        (eql (plist-get answer :status) 201)
        answer))
    (setq mark (techo-e2e-mark))
    (techo-e2e-new-note "id.org" (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n"
                                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                         "#+title: Mine, same ID\n* mine\n"))
    (let ((record (techo-sync-record id)) (node (techo-e2e-node id)))
      (techo-e2e-check "identity: one create, answered 412; nothing more sent"
        (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412)))
        (techo-e2e-since mark))
      (techo-e2e-check "identity: the Note is in review, the node not ours; the other device's \
node untouched"
        (and (eq (plist-get record :state) 'review)
             (eq (plist-get (techo-sync-review-of record) :kind) 'identity)
             (equal (alist-get 'title node) theirs) (eql (alist-get 'revision node) 1))
        record node)
      (techo-e2e-check "identity: the person is told once"
        (= 1 (techo-e2e-told start "id.org" " is in review: id.org's ID is already used on \
the server"))))
    (setq mark (techo-e2e-mark))
    (techo-sync-resolve file)
    (techo-e2e-wait)
    (techo-e2e-check "identity: a resolve sends nothing"
      (null (techo-e2e-since mark))
      (techo-e2e-since mark))
    ;; The way out: forget gives the file a new ID, nothing else changed;
    ;; enrolled and saved again, it is made under that ID.
    (let ((before (techo-e2e-bytes file)))
      (techo-sync-forget file)
      (let* ((bytes (techo-e2e-bytes file))
             (new (plist-get (plist-get (techo-note-project bytes) :value) :id)))
        (techo-e2e-check "identity: forget gives the file a new ID, nothing else in it changed"
          (and new (not (equal new id)) (null (techo-sync-record id))
               (equal bytes (string-replace id new before)))
          bytes)
        (setq mark (techo-e2e-mark))
        (with-current-buffer (find-file-noselect file)
          (techo-sync-enrol)
          (set-buffer-modified-p t)
          (save-buffer)
          (kill-buffer))
        (techo-e2e-wait)
        (let ((node (techo-e2e-node new)))
          (techo-e2e-check "identity: enrolled again, it is made under its new ID, with its text"
            (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
                 (equal (alist-get 'body node) "* mine\n")
                 (eq (plist-get (techo-sync-record new) :machine) 'upload)
                 (equal (alist-get 'title (techo-e2e-node id)) theirs))
            (techo-e2e-since mark) node))))
    (techo-sync-forget file)))

;;;; Projects and Journals as files, at the top level (slice M3b2)

;;;; A node beside its own Org ID (slice M4b2)

(defconst techo-e2e-org-ids '("5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2a01"
                              "5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2a02"
                              "5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2a03")
  "The Org IDs of the phase's file, heading and TODO, version 4 as Org makes them.")

(defun techo-e2e-pair-id (file org-id)
  "Return the node ID beside ORG-ID in FILE, or nil when it is not there once."
  (let ((bytes (techo-e2e-bytes file)))
    (and (= 1 (techo-e2e-count (concat ":ID: " org-id "\n") bytes))
         (string-match (concat "^:ID: " org-id "\n:TECHO_ID: \\([0-9a-f-]+\\)\n") bytes)
         (let ((id (match-string 1 bytes)))
           (and (= 1 (techo-e2e-count id bytes)) id)))))

(defun techo-e2e-links-batch ()
  "In an Emacs of its own, open an Org link to each ID TECHO_E2E_LINKS names.
A session is open, as after any Techo command, and nothing is visited or
scanned first (slice M4b3).  Print TECHO_E2E_LINKS and, for each ID, the
truename of the file its link opened and the line there, or the error;
then how often Org scanned its files."
  (techo-e2e-settings)
  (let ((scans 0) (opened nil))
    (advice-add 'org-id-update-id-locations :before (lambda (&rest _) (cl-incf scans)))
    (techo-sync--open)
    (dolist (id (split-string (techo-e2e-getenv "LINKS") ","))
      (push (condition-case problem
                (with-temp-buffer
                  (org-link-open-from-string (concat "[[id:" id "]]"))
                  (prog1 (list (file-truename (buffer-file-name))
                               (buffer-substring-no-properties (line-beginning-position)
                                                               (line-end-position)))
                    (kill-buffer)))
              (error (list "error" (error-message-string problem))))
            opened))
    (techo-sync-reset)
    (princ (format "\nTECHO_E2E_LINKS %S\n" (list (nreverse opened) scans)))))

(defun techo-e2e-links-opened (ids)
  "Return what a fresh Emacs with a session opens by an Org link to each of IDS.
As `techo-e2e-links-batch' prints it, or all it printed.  This Emacs has
no session open.  Org's ID table is saved first, as Org saves it when
Emacs exits: the other Emacs has the table and no more."
  (org-id-locations-save)
  (with-temp-buffer
    (let ((process-environment (cons (concat "TECHO_E2E_LINKS=" (string-join ids ","))
                                     process-environment)))
      (call-process "timeout" nil t nil "60" (expand-file-name invocation-name invocation-directory)
                    "-Q" "--batch" "-L" (file-name-directory (locate-library "techo-sync"))
                    "-l" (symbol-file 'techo-e2e-links-batch 'defun) "-f" "techo-e2e-links-batch"))
    (goto-char (point-min))
    (if (re-search-forward "^TECHO_E2E_LINKS " nil t)
        (read (current-buffer))
      (buffer-string))))

(defun techo-e2e-org-ids ()
  "A file and a heading that have an Org ID already (slice M4b2).
roam.org, an org-roam file's drawer, version 4 `ID' and ROAM_ALIASES,
is enrolled as a Note, and a TODO of roamtasks.org with an Org ID as a
Task: each is created once, under the node ID put beside its own.  Each
is edited here, by one replace, and by the other device, whose version
a poll writes into the text.  A fresh Emacs with a session opens each by
a link to either ID, no file scanned (slice M4b3).  After a restart, one
more edit of each goes to the same node.  Both lines of each are there at
the end, with the drawer's others.  The Task is then forgotten and
attached again (slice M4b4): one read, its text as it was, and a later
edit goes to the same node, no other made.  A TODO of roam.org with an
Org ID is then promoted into roamtasks.org (slice M4b5): its Task is
created once, then the Note replaced, each file keeps both its IDs, a
link by either ID opens the Task, and its next edit goes to its node.
Then all three are forgotten."
  (let* ((note-org (nth 0 techo-e2e-org-ids)) (task-org (nth 1 techo-e2e-org-ids))
         (todo-org (nth 2 techo-e2e-org-ids))
         (file (techo-e2e-write "roam.org"
                                (concat ":PROPERTIES:\n:ID: " note-org "\n:ROAM_ALIASES: larder\n"
                                        ":END:\n#+title: Roam " techo-e2e-scripts "\n* one\n")))
         (tasks (techo-e2e-write "roamtasks.org"
                                 (concat "* TODO Rye\n:PROPERTIES:\n:ID: " task-org
                                         "\n:CLIENT: Maya\n:END:\nOne loaf.\n")))
         (mark (techo-e2e-mark)) (id nil) (task-id nil))
    (techo-e2e-in-tasks file #'techo-sync-enrol)
    (techo-e2e-enrol-tasks tasks)
    (techo-e2e-in-tasks tasks (lambda () (techo-e2e-enrol-heading "Rye")))
    (setq id (techo-e2e-pair-id file note-org) task-id (techo-e2e-pair-id tasks task-org))
    (techo-e2e-check "org IDs: a file and a heading are created once each, a node ID beside each's own"
      (and id task-id
           (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201) ("PUT" "/v1/nodes/ID" 201)))
           (equal (alist-get 'body (techo-e2e-node id)) "* one\n")
           (equal (alist-get 'body (techo-e2e-node task-id)) "One loaf.\n"))
      (techo-e2e-since mark) (techo-e2e-bytes file) (techo-e2e-bytes tasks))
    (techo-e2e-check "org IDs: the server has no node under either Org ID"
      ;; An ID not version 7 is refused there, or found nowhere.
      (cl-every (lambda (org-id) (memql (techo-e2e-status org-id) '(400 404))) techo-e2e-org-ids)
      (mapcar #'techo-e2e-status techo-e2e-org-ids))
    ;; Edited here.
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda () (goto-char (point-max)) (insert "* two\n")))
    (techo-e2e-in-tasks tasks (lambda () (goto-char (point-max)) (insert "And rolls.\n")))
    (techo-e2e-check "org IDs: an edit of each is one replace of its node"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200) ("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node id)) "* one\n* two\n")
           (equal (alist-get 'body (techo-e2e-node task-id)) "One loaf.\nAnd rolls.\n"))
      (techo-e2e-since mark))
    ;; Edited by the other device.
    (techo-e2e-edit id (concat "Roam " techo-e2e-scripts) "* theirs\n")
    (techo-e2e-edit-task task-id "Rye" "Their loaf.\n" '((status . "TODO")))
    (techo-e2e-poll)
    (techo-e2e-check "org IDs: the other device's edits are written in, both IDs and the drawer kept"
      (and (string-suffix-p "\n* theirs\n" (techo-e2e-bytes file))
           (string-search "\n:ROAM_ALIASES: larder\n" (techo-e2e-bytes file))
           (string-suffix-p "\nTheir loaf.\n" (techo-e2e-bytes tasks))
           (string-search "\n:CLIENT: Maya\n" (techo-e2e-bytes tasks))
           (equal (techo-e2e-pair-id file note-org) id)
           (equal (techo-e2e-pair-id tasks task-org) task-id))
      (techo-e2e-bytes file) (techo-e2e-bytes tasks))
    ;; A later session: the store knows each pair.
    (techo-sync-reset)
    ;; Org's own ID and the node's (slice M4b3).
    (let ((opened (techo-e2e-links-opened (list note-org id task-org task-id)))
          (note-at (list (file-truename file) ":PROPERTIES:"))
          (task-at (list (file-truename tasks) "* TODO Rye")))
      (techo-e2e-check "org IDs: a fresh Emacs opens the file and the heading by either ID, with no scan"
        (equal opened (list (list note-at note-at task-at task-at) 0))
        opened))
    (techo-e2e-check "org IDs: a later session signs in" (eq (techo-sync-login) 'signed-in))
    (techo-e2e-wait)
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda () (goto-char (point-max)) (insert "* three\n")))
    (techo-e2e-in-tasks tasks (lambda () (goto-char (point-max)) (insert "And buns.\n")))
    (techo-e2e-check "org IDs: after a restart each edit goes to the same node, both IDs there"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200) ("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node id)) "* theirs\n* three\n")
           (equal (alist-get 'body (techo-e2e-node task-id)) "Their loaf.\nAnd buns.\n")
           (equal (techo-e2e-pair-id file note-org) id)
           (equal (techo-e2e-pair-id tasks task-org) task-id))
      (techo-e2e-since mark) (techo-e2e-bytes file) (techo-e2e-bytes tasks))
    ;; Forgotten, then attached by the pair in its drawer (slice M4b4).
    (let ((before (string-replace ":TECHO_KIND: task\n" "" (techo-e2e-bytes tasks))))
      (setq mark (techo-e2e-mark))
      (techo-e2e-forget-heading tasks "Rye")
      (techo-e2e-check "org IDs: the Task forgotten keeps both lines; nothing is sent"
        (and (null (techo-sync-record task-id)) (null (techo-e2e-since mark))
             (equal (techo-e2e-bytes tasks) before))
        (techo-e2e-since mark) (techo-e2e-bytes tasks))
      (techo-e2e-attach tasks "Rye")
      ;; Its TECHO_KIND line is back, last in the drawer.
      (techo-e2e-check "org IDs: attached again it rests: one read, its text as it was"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
             (string-search "\n:TECHO_KIND: task\n" (techo-e2e-bytes tasks))
             (equal (string-replace ":TECHO_KIND: task\n" "" (techo-e2e-bytes tasks)) before)
             (null (plist-get (techo-sync-record task-id) :review)))
        (techo-e2e-since mark) (techo-e2e-bytes tasks) (techo-sync-record task-id)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks tasks (lambda () (goto-char (point-max)) (insert "And flour.\n")))
    (techo-e2e-check "org IDs: attached, a later edit goes to the same node, and no other is made"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node task-id)) "Their loaf.\nAnd buns.\nAnd flour.\n")
           (equal (techo-e2e-pair-id tasks task-org) task-id)
           (memql (techo-e2e-status task-org) '(400 404)))
      (techo-e2e-since mark) (techo-e2e-bytes tasks) (techo-sync-record task-id))
    ;; A TODO with an Org ID, promoted out of a Note with a pair into a file
    ;; that ends in a Task with one (slice M4b5).
    (techo-e2e-in-tasks file (lambda ()
                               (goto-char (point-max))
                               (insert "* TODO Oats\n:PROPERTIES:\n:ID: " todo-org
                                       "\n:CLIENT: Maya\n:END:\nRolled.\n* four\n")))
    (let ((techo-capture-file tasks) (since (techo-e2e-wire-count)) (oats nil))
      (techo-e2e-check "org IDs: a TODO with an Org ID is promoted out of a Note with a pair"
        (eq (techo-e2e-promote file "Oats") 'done))
      (techo-e2e-wait)
      (setq oats (techo-e2e-pair-id tasks todo-org))
      (techo-e2e-check "org IDs: the Task's create, then the Note's replace, and nothing else"
        (and oats
             (equal (techo-e2e-wire-puts since)
                    (list (list (concat "/v1/nodes/" oats) 201) (list (concat "/v1/nodes/" id) 200)))
             (memql (techo-e2e-status todo-org) '(400 404)))
        (techo-e2e-wire-puts since) (techo-e2e-bytes tasks))
      (techo-e2e-check "org IDs: the link names the node; each file keeps all its IDs"
        (and (string-suffix-p (concat "\n* three\n[[id:" oats "][Oats]]\n* four\n")
                              (techo-e2e-bytes file))
             (equal (alist-get 'body (techo-e2e-node id))
                    (concat "* theirs\n* three\n[[id:" oats "][Oats]]\n* four\n"))
             (equal (alist-get 'body (techo-e2e-node oats)) "Rolled.\n")
             (string-search "\n:CLIENT: Maya\n" (techo-e2e-subtree tasks oats))
             (equal (techo-e2e-pair-id file note-org) id)
             (equal (techo-e2e-pair-id tasks task-org) task-id))
        (techo-e2e-bytes file) (techo-e2e-bytes tasks))
      (techo-sync-reset)
      (let ((opened (techo-e2e-links-opened (list todo-org oats)))
            (at (list (file-truename tasks) "* TODO Oats")))
        (techo-e2e-check "org IDs: a fresh Emacs opens the promoted Task by either ID, with no scan"
          (equal opened (list (list at at) 0))
          opened))
      (techo-e2e-check "org IDs: signed in once more" (eq (techo-sync-login) 'signed-in))
      (techo-e2e-wait)
      (setq mark (techo-e2e-mark))
      (techo-e2e-in-tasks tasks (lambda () (goto-char (point-max)) (insert "And bran.\n")))
      (techo-e2e-check "org IDs: the promoted Task's next edit is one replace of its node"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'body (techo-e2e-node oats)) "Rolled.\nAnd bran.\n")
             (equal (techo-e2e-pair-id tasks todo-org) oats))
        (techo-e2e-since mark) (techo-e2e-bytes tasks) (techo-sync-record oats))
      ;; Forgotten, as the other phases' are: a later one counts the Notes at rest.
      (techo-sync-forget file)
      (dolist (title '("Rye" "Oats"))
        (techo-e2e-in-tasks tasks (lambda ()
                                    (search-forward title)
                                    (techo-sync-forget tasks nil (point)))))
      (techo-e2e-check "org IDs: forgotten, none is synced"
        (cl-notany #'techo-sync-record (list id task-id oats))))))

(defun techo-e2e-start ()
  "End the session, run `techo-start' as a new Emacs does, and save a Note.
The save comes before the server answered whose the key is: it is sent
once, after the sign-in, with no command (slice M5 G5)."
  (let* ((id (techo-e2e-new-note "start.org" "#+title: Start\n* one\n"))
         (file (techo-e2e-file "start.org")) (mark nil))
    (techo-e2e-wait)
    (techo-sync-reset)
    (setq mark (techo-e2e-mark))
    (techo-e2e-check "start: the store opens, and the sign-in is under way"
      (and (eq (techo-start) 'signing-in) techo-sync--store (null techo-sync--key)))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-max))
      (insert "* two\n")
      (save-buffer)
      ;; Before anything waits: the server's answer comes in a wait.
      (techo-e2e-check "start: a save before the sign-in is kept, not sent"
        (and (null techo-sync--key) (techo-sync-pending-p (techo-sync-record id)))
        (techo-sync-record id))
      (kill-buffer))
    (let ((deadline (+ (float-time) 30)))
      (while (and (techo-sync-pending-p (techo-sync-record id)) (< (float-time) deadline))
        (accept-process-output nil 0.02)))
    (techo-e2e-wait)
    (techo-e2e-check "start: signed in with the stored key, the save went once"
      (and techo-sync--key
           (equal (seq-filter (lambda (sent) (equal (car sent) "PUT")) (techo-e2e-since mark))
                  '(("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node id)) "* one\n* two\n"))
      (techo-e2e-since mark) (techo-e2e-node id) techo-sync-log)
    (techo-sync-forget file)))

(defun techo-e2e-folder-text (id kind title &optional at)
  "Return a KIND file's text for node ID with TITLE: its drawer, title and body.
AT, when given, is a TECHO_AT line's value, the file's own in a folder."
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: " kind "\n"
          (if at (concat ":TECHO_AT: " at "\n") "")
          ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
          (techo-e2e-plain-text title)))

(defun techo-e2e-folders ()
  "A Project and a Journal made here, edited, trashed and untrashed there (M3b2).
pr.org, a plain file, is enrolled as a Project, the kind the prefix's
question asks; jr.org holds a Journal's drawer already, and a TECHO_AT
line, a property of the file's own.  Each save makes its node, of its
kind, and no create carries props: the server, which refuses an `at'
in a Journal's, holds `{}'.  A save of the Journal's TECHO_AT alone
sends nothing, and a line added to the Project is sent with no props.
The other device edits each, and a poll writes the edit into its file,
the drawer kept, the Journal's TECHO_AT as it was saved here.  It
trashes each: a poll reads the page only, and moves each file to its
local trash, whole; untrashed, each comes back, enrolled again.
Nothing is sent but the creates, the Project's replace and reads.
Then both are forgotten."
  (let* ((pr-file (techo-e2e-file "pr.org")) (jr-file (techo-e2e-file "jr.org"))
         (pr-id nil) (jr-id (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (title (concat "Spring " techo-e2e-scripts)) (edit "* edited by the other device\n")
         (bodies nil) (mark nil) (wire nil)
         (keep (lambda (request &rest _)
                 (when (equal (plist-get request :method) "PUT")
                   (push (json-parse-string (decode-coding-string (plist-get request :body) 'utf-8)
                                            :object-type 'alist)
                         bodies)))))
    ;; Anything the earlier phases left for the feed is taken first.
    (techo-sync-poll)
    (techo-e2e-wait)
    (setq wire (techo-e2e-mark))
    (advice-add 'techo-sync--send :before keep)
    (unwind-protect
        (progn
          ;; 1. Made here: a Project by the kind asked, a Journal by its drawer.
          (make-directory (file-name-directory pr-file) t)
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region (techo-e2e-plain-text "Winter edition") nil pr-file nil 'silent)
            (write-region (techo-e2e-folder-text jr-id "journal" "Diary" "2026-12-01") nil jr-file
                          nil 'silent))
          (with-current-buffer (find-file-noselect pr-file)
            (techo-sync-enrol "project")
            (save-buffer)
            (kill-buffer))
          (with-current-buffer (find-file-noselect jr-file)
            (techo-sync-enrol)
            ;; Its drawer whole, enrolment changed nothing: saved all the same.
            (set-buffer-modified-p t)
            (save-buffer)
            (kill-buffer))
          (techo-e2e-wait)
          (setq pr-id (plist-get (plist-get (techo-note-project (techo-e2e-bytes pr-file)) :value) :id))
          (dolist (made (list (list "pr.org" pr-id "project") (list "jr.org" jr-id "journal")))
            (let ((node (techo-e2e-node (nth 1 made))) (record (techo-sync-record (nth 1 made))))
              (techo-e2e-check (format "folders: %s is made a %s, at the top level, its props {}"
                                       (car made) (nth 2 made))
                (and (equal (alist-get 'kind node) (nth 2 made)) (assq 'props node)
                     (null (alist-get 'props node)) (eq (alist-get 'parent node) :null)
                     (eql (alist-get 'revision node) 1)
                     (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle))
                node record)))
          (techo-e2e-check "folders: two creates, each of its kind, neither with props"
            (and (equal (techo-e2e-node-paths wire) '(("PUT" "/v1/nodes/ID" 201) ("PUT" "/v1/nodes/ID" 201)))
                 (equal (sort (mapcar (lambda (b) (alist-get 'kind b)) bodies) #'string<)
                        '("journal" "project"))
                 (cl-notany (lambda (b) (assq 'props b)) bodies))
            (techo-e2e-node-paths wire) bodies)
          ;; 2. The Journal's TECHO_AT alone, its file's own: nothing sent,
          ;; nothing pending.  A line added to the Project: sent, no props.
          (setq mark (techo-e2e-mark) bodies nil)
          (with-current-buffer (find-file-noselect jr-file)
            (techo-e2e-set-property "TECHO_AT" "2027-01-01")
            (save-buffer)
            (kill-buffer))
          (techo-e2e-wait)
          (techo-e2e-check "folders: a save of the Journal's TECHO_AT alone sends nothing"
            (and (null (techo-e2e-since mark)) (not (techo-sync-pending-p (techo-sync-record jr-id))))
            (techo-e2e-since mark))
          (with-current-buffer (find-file-noselect pr-file)
            (goto-char (point-max))
            (insert "* dates\n")
            (save-buffer)
            (kill-buffer))
          (techo-e2e-wait)
          (techo-e2e-check "folders: a line added to the Project is sent, with no props"
            (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                 (= 1 (length bodies)) (null (assq 'props (car bodies)))
                 (string-suffix-p "* dates\n" (alist-get 'body (techo-e2e-node pr-id)))
                 (null (alist-get 'props (techo-e2e-node pr-id))))
            (techo-e2e-since mark) bodies)
          ;; 3. Edited on the other device: each edit lands, the drawer kept,
          ;; the Journal's TECHO_AT as saved here.
          (techo-e2e-edit pr-id title edit)
          (techo-e2e-edit jr-id title edit)
          (setq mark (techo-e2e-mark))
          (techo-sync-poll)
          (techo-e2e-wait)
          (techo-e2e-check "folders: the poll reads each node once"
            (equal (techo-e2e-node-paths mark) '(("GET" "/v1/nodes/ID" 200) ("GET" "/v1/nodes/ID" 200)))
            (techo-e2e-node-paths mark))
          (dolist (file (list (list pr-file pr-id "project" nil) (list jr-file jr-id "journal" "2027-01-01")))
            (let ((bytes (techo-e2e-bytes (car file))))
              (techo-e2e-check (format "folders: the other device's edit is in %s, its drawer kept"
                                       (file-name-nondirectory (car file)))
                (and (string-prefix-p (concat ":PROPERTIES:\n:ID: " (nth 1 file) "\n:TECHO_KIND: "
                                              (nth 2 file) "\n"
                                              (if (nth 3 file) (concat ":TECHO_AT: " (nth 3 file) "\n") ""))
                                      bytes)
                     (string-suffix-p (concat "#+title: " title "\n" edit) bytes)
                     (not (techo-sync-pending-p (techo-sync-record (nth 1 file)))))
                bytes)))
          ;; 4. Trashed there: each file moves to its local trash, whole.
          (let ((texts (mapcar #'techo-e2e-bytes (list pr-file jr-file))))
            (dolist (id (list pr-id jr-id))
              (techo-e2e-check "folders: the other device trashes it" (eql (techo-e2e-put-away id "trash") 200)))
            (setq mark (techo-e2e-mark))
            (techo-sync-poll)
            (techo-e2e-wait)
            (techo-e2e-check "folders: trashed there, the poll reads the page only; each file is in \
its local trash, whole"
              (and (null (techo-e2e-node-paths mark))
                   (not (file-exists-p pr-file)) (not (file-exists-p jr-file))
                   (equal (mapcar #'techo-e2e-bytes (list (concat pr-file "_trash") (concat jr-file "_trash")))
                          texts)
                   (equal (mapcar (lambda (id) (plist-get (plist-get (techo-sync-record id) :base) :state))
                                  (list pr-id jr-id))
                          '("trashed" "trashed"))
                   (null (techo-sync-feed-stop)))
              (techo-e2e-since mark))
            ;; 5. Untrashed there: each comes back, enrolled again.
            (dolist (id (list pr-id jr-id))
              (techo-e2e-check "folders: the other device untrashes it" (eql (techo-e2e-put-away id "untrash") 200)))
            (setq mark (techo-e2e-mark))
            (techo-sync-poll)
            (techo-e2e-wait)
            (techo-e2e-check "folders: untrashed there, each file is back, whole, and enrolled again"
              (and (null (techo-e2e-node-paths mark))
                   (equal (mapcar #'techo-e2e-bytes (list pr-file jr-file)) texts)
                   (not (file-exists-p (concat pr-file "_trash")))
                   (not (file-exists-p (concat jr-file "_trash")))
                   (cl-every (lambda (file) (member (file-truename file) (techo-sync-field :enrolled)))
                             (list pr-file jr-file)))
              (techo-e2e-since mark) (techo-sync-field :enrolled))))
      (advice-remove 'techo-sync--send keep))
    (techo-e2e-check "folders: nothing was sent but the creates, the Project's replace and reads"
      (cl-every (lambda (r) (or (equal (car r) "GET")
                                (member r '(("PUT" "/v1/nodes/ID" 201) ("PUT" "/v1/nodes/ID" 200)))))
                (techo-e2e-since wire))
      (techo-e2e-since wire))
    (techo-sync-forget pr-file)
    (techo-sync-forget jr-file)))

;;;; Parents at create (slice M3b3)

(defun techo-e2e-write (name text)
  "Write TEXT to the new file NAME in the test's directory; return its path."
  (let ((file (techo-e2e-file name)))
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil file nil 'silent))
    file))

(defun techo-e2e-enrol (file)
  "Visit FILE, enrol it and close it; with its drawer, it is sent at once (O1)."
  (with-current-buffer (find-file-noselect file)
    (techo-sync-enrol)
    (kill-buffer)))

(defun techo-e2e-child-text (id parent title)
  "Return a Note file's text for node ID with TITLE, under the folder PARENT."
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:TECHO_PARENT: [[id:" parent
          "][Winter edition]]\n:TECHO_CONTENT_TYPE: text/org\n:END:\n" (techo-e2e-plain-text title)))

(defun techo-e2e-parents ()
  "B1, the done-when; a kind refused at the command; a create found landed (M3b3).
1. pp.org, a Project, and pc.org, a Note filed in it, both made here,
each with its drawer, enrolled: each goes at once (O1).  The proxy
holds the Project's create; the Note waits, naming it, and nothing of
the Note reaches the proxy.  Released, the Project's create lands,
then the Note's, once, carrying `parent'; the other device lists the
Note under the Project.  2. A Project filed into a Journal is refused
at the command: held, nothing of it reaches the proxy.  3. A create
found landed: pf.org's create under pp.org is held at the proxy; the
other device trashes pp.org; the client's own timeout sends the create
again, and the server refuses it, `invalid_parent'.  Untrashed, the
held copy is released and lands.  A retry meets a 412: the lookup
finds the first copy, revision 1 is read under the parent it was sent
with, then the head, and the Note rests made under pp.org, nothing
more sent.  Then the files are forgotten."
  (let* ((start (float-time)) (stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (cid (techo-sync-uuid (1+ stamp)))
         (jid (techo-sync-uuid (+ 2 stamp))) (xid (techo-sync-uuid (+ 3 stamp)))
         (fid (techo-sync-uuid (+ 4 stamp)))
         (pfile (techo-e2e-write "pp.org" (techo-e2e-folder-text pid "project" "Winter edition")))
         (cfile (techo-e2e-write "pc.org" (techo-e2e-child-text cid pid "Filed")))
         (bodies nil) (mark nil) (wire nil)
         (keep (lambda (request &rest _)
                 (when (equal (plist-get request :method) "PUT")
                   (push (cons (plist-get request :url)
                               (json-parse-string (decode-coding-string (plist-get request :body)
                                                                        'utf-8)
                                                  :object-type 'alist))
                         bodies)))))
    (techo-sync-poll)
    (techo-e2e-wait)
    (advice-add 'techo-sync--send :before keep)
    (unwind-protect
        (progn
          ;; 1. B1: the Project's create held at the proxy; the Note waits on it.
          (setq mark (techo-e2e-mark) wire (techo-e2e-wire))
          (techo-e2e-control "hold" `((method . "PUT") (prefix . ,(concat "/v1/nodes/" pid))))
          (techo-e2e-enrol pfile)
          (techo-e2e-enrol cfile)
          (techo-e2e-check "parents: the Note waits on the Project, naming it"
            (and (eq (techo-sync-held (techo-sync-record cid)) 'waiting)
                 (equal (techo-sync--waits-on (techo-sync-record cid)) pid)
                 (= 1 (techo-e2e-told start "pc.org" " is waiting: Winter edition .*, its parent, \
is not on the server yet")))
            (techo-sync-record cid))
          (techo-e2e-check "parents: nothing of the Note reaches the proxy while the Project's create \
is held"
            (cl-notany (lambda (e) (string-search cid (aref e 1)))
                       (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire)))))
            (techo-e2e-control "wire" `((since . ,wire))))
          (techo-e2e-control "release")
          (techo-e2e-wait)
          (let ((node (techo-e2e-node cid))
                (listed (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" (concat "/v1/nodes?parent=" pid)))))
                (puts (reverse bodies)))
            (techo-e2e-check "parents: the Project's create lands, then the Note's, once"
              (and (equal (techo-e2e-node-paths mark) '(("PUT" "/v1/nodes/ID" 201)
                                                         ("PUT" "/v1/nodes/ID" 201)))
                   (equal (mapcar (lambda (b) (car (last (split-string (car b) "/")))) puts)
                          (list pid cid)))
              (techo-e2e-node-paths mark) puts)
            (techo-e2e-check "parents: the Note's create carries the Project as its parent; the \
Project's none"
              (and (equal (alist-get 'parent (cdr (nth 1 puts))) pid)
                   (null (assq 'parent (cdr (nth 0 puts)))))
              puts)
            (techo-e2e-check "parents: the other device lists the Note under the Project"
              (and (equal (alist-get 'parent node) pid)
                   (seq-find (lambda (item) (equal (alist-get 'id item) cid)) listed)
                   (equal (plist-get (plist-get (techo-sync-record cid) :base) :parent) pid))
              node listed (techo-sync-record cid)))
          ;; 2. A Project filed into a Journal: refused at the command.
          (let ((jfile (techo-e2e-write "jj.org" (techo-e2e-folder-text jid "journal" "Diary")))
                (xfile (techo-e2e-write "jx.org"
                                        (concat ":PROPERTIES:\n:ID: " xid "\n:TECHO_KIND: project\n"
                                                ":TECHO_PARENT: [[id:" jid "]]\n"
                                                ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                                (techo-e2e-plain-text "Inner")))))
            (techo-e2e-enrol jfile)
            (techo-e2e-wait)
            (setq wire (techo-e2e-wire))
            (techo-e2e-enrol xfile)
            (techo-e2e-wait)
            (techo-e2e-check "parents: a Project into a Journal is held at the command, nothing sent"
              (and (eq (plist-get (techo-sync-precheck-hold (techo-sync-record xid)) :rule) 'parent-kind)
                   (cl-notany (lambda (e) (string-search xid (aref e 1)))
                              (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire)))))
                   (= 1 (techo-e2e-told start "jx.org" " is saved here but not sent: its parent, \
Diary .*, is a journal, which cannot hold a project")))
              (techo-sync-record xid))
            (techo-sync-forget xfile)
            (techo-sync-forget jfile))
          ;; 3. A create found landed under its parent.
          (let ((ffile (techo-e2e-write "pf.org" (techo-e2e-child-text fid pid "Landed")))
                (sent (length techo-e2e-sent)))
            (techo-e2e-control "hold" `((method . "PUT") (prefix . ,(concat "/v1/nodes/" fid))))
            (setq mark (techo-e2e-mark))
            (techo-e2e-enrol ffile)
            (techo-e2e-check "found landed: the other device trashes pp.org while the create is held"
              (eql (techo-e2e-put-away pid "trash") 200))
            (techo-e2e-until "found landed: the create sent again is refused" 120
                             (lambda () (eq (plist-get (techo-sync-record fid) :state) 'refused)))
            (techo-e2e-check "found landed: the other device untrashes pp.org"
              (eql (techo-e2e-put-away pid "untrash") 200))
            (techo-e2e-control "release")
            (techo-e2e-until "found landed: the held copy lands" 60
                             (lambda () (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" fid))
                                                        :status)
                                             200)))
            (setq mark (techo-e2e-mark))
            (techo-sync-retry ffile)
            (techo-e2e-wait)
            (let ((record (techo-sync-record fid)) (node (techo-e2e-node fid))
                  (puts (seq-filter (lambda (s) (equal (nth 1 s) "PUT"))
                                    (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) sent))))))
              (techo-e2e-check "found landed: the retry meets a 412; the lookup finds the first copy; \
revision 1 is read, then the head"
                (and (equal (techo-e2e-node-paths mark)
                            (list '("PUT" "/v1/nodes/ID" 412) '("GET" "/v1/nodes/ID/revisions/1" 200)
                                  '("GET" "/v1/nodes/ID" 200)))
                     (member "/v1/requests/ID" (mapcar #'cadr (techo-e2e-since mark))))
                (techo-e2e-since mark))
              (techo-e2e-check "found landed: the Note rests made under pp.org, revision 1, nothing to send"
                (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
                     (null (plist-get record :stopped)) (not (techo-sync-pending-p record))
                     (equal (plist-get (plist-get record :base) :parent) pid)
                     (equal (alist-get 'parent node) pid) (eql (alist-get 'revision node) 1)
                     (= 3 (length puts)))
                record node puts))
            (techo-sync-forget ffile)))
      (advice-remove 'techo-sync--send keep))
    (techo-sync-forget cfile)
    (techo-sync-forget pfile)))

;;;; Parents from the server (slice M3b3b)

(defun techo-e2e-moved-elsewhere ()
  "A Note filed under a Project on the other device takes the move here.
mp.org, a Project, and mn.org, a Note at the top level, both made here.
The other device moves mn.org under mp.org; the next poll's page shows
it, and the feed writes the file's TECHO_PARENT, naming the Project by
its title, with no read and nothing sent: the Note rests on the moved
node.  Then an edit here goes, a replace with no parent, and the server
keeps the Note under the Project.  Then the files are forgotten."
  (let* ((stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (nid (techo-sync-uuid (1+ stamp)))
         (pfile (techo-e2e-write "mp.org" (techo-e2e-folder-text pid "project" "Moved into")))
         (nfile (techo-e2e-write "mn.org" (concat ":PROPERTIES:\n:ID: " nid
                                                  "\n:TECHO_KIND: note\n"
                                                  ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                                  (techo-e2e-plain-text "Filed elsewhere"))))
         (mark nil) (put nil)
         (keep (lambda (request &rest _)
                 (when (and (equal (plist-get request :method) "PUT")
                            (string-suffix-p nid (plist-get request :url)))
                   (setq put (json-parse-string (decode-coding-string (plist-get request :body)
                                                                      'utf-8)
                                                :object-type 'alist))))))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-enrol pfile)
    (techo-e2e-enrol nfile)
    (techo-e2e-wait)
    (techo-e2e-check "moved elsewhere: the Project and the Note are made here, the Note at the top \
level"
      (and (eq (plist-get (techo-sync-record pid) :machine) 'upload)
           (eq (plist-get (techo-sync-record nid) :machine) 'upload)
           (eq (alist-get 'parent (techo-e2e-node nid)) :null))
      (techo-sync-record nid))
    (techo-e2e-check "moved elsewhere: the other device moves the Note under the Project"
      (eql (plist-get (techo-e2e-other "POST" (concat "/v1/nodes/" nid "/move") `((parent . ,pid))
                                       (list (cons "If-Match"
                                                   (format "\"%d\"" (alist-get 'revision
                                                                               (techo-e2e-node nid))))))
                      :status)
           200))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((record (techo-sync-record nid)) (bytes (techo-e2e-bytes nfile)))
      (techo-e2e-check "moved elsewhere: the feed writes TECHO_PARENT, naming the Project by its \
title; nothing read for the Note, nothing sent"
        (and (string-search (concat "\n:TECHO_PARENT: [[id:" pid "][Moved into " techo-e2e-scripts
                                    "]]\n")
                            bytes)
             (string-suffix-p (techo-e2e-plain-text "Filed elsewhere") bytes)
             (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
             (not (member '("GET" "/v1/nodes/ID" 200) (techo-e2e-since mark)))
             (equal (plist-get (plist-get record :base) :parent) pid)
             (equal (plist-get record :agreed-hash)
                    (secure-hash 'sha256 (encode-coding-string bytes 'utf-8-unix)))
             (null (plist-get record :behind)))
        (techo-e2e-since mark) record bytes))
    (advice-add 'techo-sync--send :before keep)
    (unwind-protect
        (progn
          (setq mark (techo-e2e-mark))
          (techo-e2e-append "mn.org" "* edited here")
          (let ((node (techo-e2e-node nid)) (record (techo-sync-record nid)))
            (techo-e2e-check "moved elsewhere: an edit here still syncs: one PUT, with no parent; \
the server keeps the Note under the Project"
              (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                   put (null (assq 'parent put))
                   (string-suffix-p "* edited here\n" (alist-get 'body node))
                   (equal (alist-get 'parent node) pid)
                   (null (plist-get record :stopped)) (not (techo-sync-pending-p record)))
              (techo-e2e-since mark) put node record)))
      (advice-remove 'techo-sync--send keep))
    (techo-sync-forget nfile)
    (techo-sync-forget pfile)))

;;;; A Note's move (slice M3b4a)

(defun techo-e2e-moved-to (file id parent)
  "Save FILE, Note ID titled Moving, filed under PARENT, nil for the top level."
  (techo-e2e-write (file-name-nondirectory file)
                   (if parent (techo-e2e-child-text id parent "Moving")
                     (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n"
                             ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                             (techo-e2e-plain-text "Moving"))))
  (techo-sync-saved file))

(defun techo-e2e-posts-since (count)
  "Return each move the shell sent since COUNT of `techo-e2e-sent', oldest first."
  (seq-filter (lambda (s) (and (equal (nth 1 s) "POST") (string-suffix-p "/move" (nth 2 s))))
              (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) count)))))

(defun techo-e2e-file-parent (file)
  "Return the parent FILE's TECHO_PARENT names, nil for none."
  (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :parent))

(defun techo-e2e-agreed-p (file id)
  "Return non-nil when FILE's bytes are node ID's agreement and nothing is pending."
  (let ((record (techo-sync-record id)))
    (and (equal (plist-get record :agreed-hash)
                (secure-hash 'sha256 (encode-coding-string (techo-e2e-bytes file) 'utf-8-unix)))
         (not (techo-sync-pending-p record)) (null (plist-get record :move))
         (null (plist-get record :stopped)))))

(defun techo-e2e-moves ()
  "A Note's move made here, on the straightforward answers (slice M3b4a).
vp.org, vq.org and vw.org, Projects, and vn.org, a Note at the top
level, made here.  1. vn.org filed under vp.org: one `POST .../move',
and the other device finds it there.  2. Its answer lost at the proxy:
the same request, its ID the same, is sent again and replayed, and the
Note rests under vq.org.  3. The other device trashes vp.org; vn.org
filed under it is refused (409), kept and said; untrashed, a retry
sends it with a new ID, and it lands.  4. Refused again under vq.org,
then re-pointed to vw.org: a retry sends the move to vw.org.  5.
Refused under vp.org, then cancelled: the file names vw.org again, as
the server does, and agrees; nothing is sent.  6. vx.org, a Project,
its create held at the proxy: vn.org filed under it waits, nothing of
the move on the wire; released, the create lands, then the move.  Then
the files are forgotten."
  (let* ((start (float-time)) (stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (qid (techo-sync-uuid (1+ stamp)))
         (wid (techo-sync-uuid (+ 2 stamp))) (nid (techo-sync-uuid (+ 3 stamp)))
         (xid (techo-sync-uuid (+ 4 stamp)))
         (pfile (techo-e2e-write "vp.org" (techo-e2e-folder-text pid "project" "Move here")))
         (qfile (techo-e2e-write "vq.org" (techo-e2e-folder-text qid "project" "Or here")))
         (wfile (techo-e2e-write "vw.org" (techo-e2e-folder-text wid "project" "Or there")))
         (xfile (techo-e2e-write "vx.org" (techo-e2e-folder-text xid "project" "Made offline")))
         (nfile (techo-e2e-write "vn.org" (concat ":PROPERTIES:\n:ID: " nid "\n:TECHO_KIND: note\n"
                                                  ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                                  (techo-e2e-plain-text "Moving"))))
         (mark nil) (sent nil) (wire nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (dolist (file (list pfile qfile wfile nfile)) (techo-e2e-enrol file))
    (techo-e2e-wait)
    ;; 1. A move reaches the other device.
    (setq mark (techo-e2e-mark))
    (techo-e2e-moved-to nfile nid pid)
    (techo-e2e-wait)
    (techo-e2e-check "moves: vn.org filed under vp.org is one move; the other device finds it there"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 200)))
           (equal (alist-get 'parent (techo-e2e-node nid)) pid)
           (equal (plist-get (plist-get (techo-sync-record nid) :base) :parent) pid)
           (techo-e2e-agreed-p nfile nid))
      (techo-e2e-since mark) (techo-sync-record nid))
    ;; 2. A lost answer: the same ID sent again, and replayed.
    (techo-e2e-control "lose" `((method . "POST") (prefix . ,(concat "/v1/nodes/" nid "/move"))
                                (seconds . 45)))
    (setq sent (length techo-e2e-sent))
    (techo-e2e-moved-to nfile nid qid)
    (techo-e2e-until "moves: the move sent again is answered" 150
                     (lambda () (equal (plist-get (plist-get (techo-sync-record nid) :base) :parent)
                                       qid)))
    (techo-e2e-wait)
    (let ((posts (techo-e2e-posts-since sent)) (node (techo-e2e-node nid)))
      (techo-e2e-check "moves: a lost answer: the same move, its ID the same, sent again and \
replayed; the Note rests under vq.org"
        (and (= 2 (length posts)) (equal (nth 5 (car posts)) (nth 5 (cadr posts)))
             (equal (alist-get 'parent node) qid)
             (eql (plist-get (plist-get (techo-sync-record nid) :base) :revision)
                  (alist-get 'revision node))
             (techo-e2e-agreed-p nfile nid))
        posts node (techo-sync-record nid)))
    ;; 3. Refused: the other device trashed the target; retried after the untrash.
    (techo-e2e-check "moves: the other device trashes vp.org" (eql (techo-e2e-put-away pid "trash") 200))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-e2e-moved-to nfile nid pid)
    (techo-e2e-wait)
    (techo-e2e-check "moves: the move into the trashed vp.org is refused, kept and said"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 409)))
           (eq (plist-get (plist-get (techo-sync-record nid) :move) :state) 'refused)
           (equal (techo-e2e-file-parent nfile) pid)
           (= 1 (techo-e2e-told start "vn.org" " was not moved under ")))
      (techo-e2e-since mark) (techo-sync-record nid))
    (techo-e2e-check "moves: the other device untrashes vp.org" (eql (techo-e2e-put-away pid "untrash") 200))
    (techo-sync-retry nfile)
    (techo-e2e-wait)
    (let ((posts (techo-e2e-posts-since sent)))
      (techo-e2e-check "moves: retried, the move goes again with a new ID, and lands"
        (and (equal (cdr (techo-e2e-since mark)) '(("POST" "/v1/nodes/ID/move" 200)))
             (= 2 (length posts)) (not (equal (nth 5 (car posts)) (nth 5 (cadr posts))))
             (equal (alist-get 'parent (techo-e2e-node nid)) pid)
             (techo-e2e-agreed-p nfile nid))
        posts (techo-e2e-since mark) (techo-sync-record nid)))
    ;; 4. Refused, re-pointed, retried: the move goes to the new parent.
    (techo-e2e-check "moves: the other device trashes vq.org" (eql (techo-e2e-put-away qid "trash") 200))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-e2e-moved-to nfile nid qid)
    (techo-e2e-wait)
    (techo-e2e-moved-to nfile nid wid)
    (techo-e2e-wait)
    (techo-sync-retry nfile)
    (techo-e2e-wait)
    (let ((posts (techo-e2e-posts-since sent)))
      (techo-e2e-check "moves: refused, re-pointed to vw.org and retried, the move goes to vw.org"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 409)
                                             ("POST" "/v1/nodes/ID/move" 200)))
             (equal (mapcar (lambda (p) (nth 2 p)) posts)
                    (list (concat "/v1/nodes/" nid "/move") (concat "/v1/nodes/" nid "/move")))
             (equal (alist-get 'parent (techo-e2e-node nid)) wid)
             (techo-e2e-agreed-p nfile nid))
        posts (techo-e2e-since mark) (techo-sync-record nid)))
    (techo-e2e-check "moves: the other device untrashes vq.org" (eql (techo-e2e-put-away qid "untrash") 200))
    ;; 5. Refused, then cancelled: the file and the server agree.
    (techo-e2e-check "moves: the other device trashes vp.org again"
      (eql (techo-e2e-put-away pid "trash") 200))
    (techo-e2e-moved-to nfile nid pid)
    (techo-e2e-wait)
    (setq mark (techo-e2e-mark))
    (techo-sync-cancel nfile)
    (techo-e2e-wait)
    (techo-e2e-check "moves: a refused move cancelled: the file names vw.org again, as the server \
does, and agrees; nothing sent"
      (and (null (techo-e2e-since mark))
           (equal (techo-e2e-file-parent nfile) wid)
           (equal (alist-get 'parent (techo-e2e-node nid)) wid)
           (equal (plist-get (plist-get (techo-sync-record nid) :base) :parent) wid)
           (equal (plist-get (techo-sync-record nid) :agreed-hash)
                  (secure-hash 'sha256 (encode-coding-string (techo-e2e-bytes nfile) 'utf-8-unix)))
           (= 1 (techo-e2e-told start "vn.org" "'s move is cancelled")))
      (techo-e2e-since mark) (techo-sync-record nid) (techo-e2e-bytes nfile))
    (techo-e2e-check "moves: the other device untrashes vp.org again"
      (eql (techo-e2e-put-away pid "untrash") 200))
    ;; 6. A move into a Project made offline waits for its create.
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire))
    (techo-e2e-control "hold" `((method . "PUT") (prefix . ,(concat "/v1/nodes/" xid))))
    (techo-e2e-enrol xfile)
    (techo-e2e-moved-to nfile nid xid)
    (techo-e2e-check "moves: the move into vx.org waits on its create, naming it"
      (and (eq (techo-sync-held (techo-sync-record nid)) 'waiting)
           (equal (techo-sync--waits-on (techo-sync-record nid)) xid)
           (= 1 (techo-e2e-told start "vn.org" "'s move waits: Made offline .*, its new parent")))
      (techo-sync-record nid))
    (techo-e2e-check "moves: nothing of the move reaches the proxy while vx.org's create is held"
      (cl-notany (lambda (e) (string-search (concat nid "/move") (aref e 1)))
                 (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire)))))
      (techo-e2e-control "wire" `((since . ,wire))))
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (techo-e2e-check "moves: released, vx.org's create lands, then the move"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201) ("POST" "/v1/nodes/ID/move" 200)))
           (equal (alist-get 'parent (techo-e2e-node nid)) xid)
           (techo-e2e-agreed-p nfile nid))
      (techo-e2e-since mark) (techo-sync-record nid))
    (dolist (file (list nfile xfile wfile qfile pfile)) (techo-sync-forget file))))

;;;; A folder in the server's trash above a node (slice M3b5)

(defun techo-e2e-trashed-folder ()
  "A Note under a Project the other device trashed is listed, and syncs (M3b5).
tp.org, a Project, and tc.org, a Note filed in it, both made here.
1. The other device trashes tp.org: a poll reads the page only, moves
tp.org to its local trash and lists tc.org in `techo-missing', naming
the Project, and tells it once; tc.org's file stays where it is.
2. An edit of tc.org is sent, one PUT, and lands; the next page, its
item, tells nothing again.  3. tn.org, a new Note filed into the
Project, is held at its save, `parent-trashed', and says which folder;
nothing of it reaches the proxy.  4. The other device untrashes
tp.org: tc.org's row is gone, and that is told once.  5. tn.org saved
again goes: its create lands under the Project.  Then the files are
forgotten."
  (let* ((start (float-time)) (stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (cid (techo-sync-uuid (1+ stamp)))
         (nid (techo-sync-uuid (+ 2 stamp)))
         (pfile (techo-e2e-write "tp.org" (techo-e2e-folder-text pid "project" "Winter edition")))
         (cfile (techo-e2e-write "tc.org" (techo-e2e-child-text cid pid "Under the trash")))
         (nfile nil) (mark nil) (wire nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-enrol pfile)
    (techo-e2e-enrol cfile)
    (techo-e2e-wait)
    (techo-e2e-check "trashed folder: tp.org and tc.org are made here, tc.org under tp.org"
      (and (equal (alist-get 'parent (techo-e2e-node cid)) pid)
           (eq (plist-get (techo-sync-record cid) :machine) 'upload)
           (eq (plist-get (techo-sync-record pid) :machine) 'upload))
      (techo-sync-record cid))
    ;; 1. Trashed there: tc.org is listed, told once, and stays where it is.
    (techo-e2e-check "trashed folder: the other device trashes tp.org"
      (eql (techo-e2e-put-away pid "trash") 200))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (let ((entry (assoc cid (techo-missing))))
      (techo-e2e-check "trashed folder: tc.org is listed in the trash with tp.org and told once; its \
file stays, tp.org's moves to its local trash; the page only read"
        (and (eq (nth 3 entry) 'folder-trashed)
             (string-search "in the trash with Winter edition" (nth 4 entry))
             (= 1 (techo-e2e-told start "tc.org" " is in the trash with Winter edition"))
             (file-exists-p cfile) (not (file-exists-p (concat cfile "_trash")))
             (not (file-exists-p pfile)) (file-exists-p (concat pfile "_trash"))
             (equal (plist-get (plist-get (techo-sync-record cid) :base) :state) "active")
             (null (techo-e2e-node-paths mark)))
        entry (techo-e2e-since mark) (techo-sync-record cid)))
    ;; 2. It still syncs.
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "tc.org" "* edited while its folder is in the trash")
    (let ((node (techo-e2e-node cid)))
      (techo-e2e-check "trashed folder: an edit of tc.org is one PUT, and lands"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (string-suffix-p "* edited while its folder is in the trash\n" (alist-get 'body node))
             (equal (alist-get 'state node) "active") (equal (alist-get 'parent node) pid)
             (techo-e2e-agreed-p cfile cid))
        (techo-e2e-since mark) node))
    ;; The edit's own item is the next page's: it tells nothing again.
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "trashed folder: the next page, the edit's item, tells nothing again"
      (and (= 1 (techo-e2e-told start "tc.org" " is in the trash with "))
           (eq (nth 3 (assoc cid (techo-missing))) 'folder-trashed)))
    ;; 3. A new Note filed into the trashed Project: held at its save.
    (setq nfile (techo-e2e-write "tn.org" (techo-e2e-child-text nid pid "Filed into the trash"))
          wire (techo-e2e-wire))
    (techo-e2e-enrol nfile)
    (techo-e2e-wait)
    (techo-e2e-check "trashed folder: tn.org filed into tp.org is held at its save, saying which \
folder; nothing of it reaches the proxy"
      (and (eq (plist-get (techo-sync-precheck-hold (techo-sync-record nid)) :rule) 'parent-trashed)
           (= 1 (techo-e2e-told start "tn.org" " is saved here but not sent: its parent, Winter \
edition .*, is in the server's trash"))
           (cl-notany (lambda (e) (string-search nid (aref e 1)))
                      (alist-get 'entries (techo-e2e-control "wire" `((since . ,wire))))))
      (techo-sync-record nid))
    ;; 4. Untrashed there: the row goes, told once.
    (techo-e2e-check "trashed folder: the other device untrashes tp.org"
      (eql (techo-e2e-put-away pid "untrash") 200))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "trashed folder: untrashed, tc.org is no longer listed, and that is told once"
      (and (null (assoc cid (techo-missing)))
           (file-exists-p pfile)
           (= 1 (techo-e2e-told start "tc.org" " is out of the trash with Winter edition")))
      (techo-missing))
    ;; 5. tn.org saved again: its create goes, under the Project.
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "tn.org" "* filed again")
    (let ((node (techo-e2e-node nid)))
      (techo-e2e-check "trashed folder: tn.org saved again goes, made under tp.org"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
             (equal (alist-get 'parent node) pid)
             (null (techo-sync-precheck-hold (techo-sync-record nid)))
             (techo-e2e-agreed-p nfile nid))
        (techo-e2e-since mark) node (techo-sync-record nid)))
    (when (get-buffer techo-missing-buffer) (kill-buffer techo-missing-buffer))
    (dolist (file (list nfile cfile pfile)) (techo-sync-forget file))))

;;;; Local-only text kept in place (slice M3c1)

(defconst techo-e2e-local-logbook
  ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n"
  "A LOGBOOK drawer with one clock, under lt.org's first heading.")

(defconst techo-e2e-local-clock
  "CLOCK: [2026-12-01 Tue 14:00]--[2026-12-01 Tue 14:30] =>  0:30\n"
  "A clock line, after a line under lt.org's second heading.")

(defun techo-e2e-clocked (logbook clock)
  "Return the LOGBOOK drawer with the CLOCK line put first in it, as Org clocks in."
  (concat ":LOGBOOK:\n" clock (string-remove-prefix ":LOGBOOK:\n" logbook)))

(defun techo-e2e-local-text ()
  "Check that local-only text stays in its file, byte for byte (M3c1).
lt.org holds a LOGBOOK under its first heading and a clock after a
line under its second.  1. Enrolled and saved: its create's body holds
neither.  2. A clock-in here, alone, sends nothing and is the
agreement.  3. The other device edits the lines around them: the poll
writes its version into the file, each run where it was.  4. Both
edit, lines apart, and the person clocks in again: the PUT meets a
412, the head is read, the merge goes into the file and to the
server, and lands; the file keeps every run, and the other device
sees none.  Then the file is forgotten."
  (let* ((head "#+title: Local text\n")
         (agenda (concat "Agenda " techo-e2e-scripts))
         (body (lambda (agenda zeroth second &optional logbook clock)
                 (concat "* Meeting\n" (or logbook "") agenda "\n* Notes\n" zeroth "first\n"
                         (or clock "") second "\n")))
         (logbook techo-e2e-local-logbook) (clock techo-e2e-local-clock)
         (again (techo-e2e-clocked logbook "CLOCK: [2026-12-02 Wed 09:00]--[2026-12-02 Wed 09:45] =>  0:45\n"))
         (thrice (techo-e2e-clocked again "CLOCK: [2026-12-03 Thu 09:00]--[2026-12-03 Thu 09:15] =>  0:15\n"))
         (id (techo-e2e-new-note "lt.org" (concat head (funcall body agenda "" "second" logbook clock))))
         (file (techo-e2e-file "lt.org"))
         (mark nil))
    ;; 1. Made: its body alone.
    (techo-e2e-check "local text: the create's body holds no LOGBOOK and no clock"
      (and (equal (alist-get 'body (techo-e2e-node id)) (funcall body agenda "" "second"))
           (techo-e2e-agreed-p file id))
      (techo-e2e-node id) (techo-sync-record id))
    ;; 2. A clock-in, alone.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward logbook)
      (replace-match again t t)
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "local text: a clock-in alone sends nothing, and its bytes are agreed"
      (and (null (techo-e2e-since mark)) (techo-e2e-agreed-p file id)
           (string-search again (techo-e2e-bytes file)))
      (techo-e2e-since mark) (techo-sync-record id))
    ;; 3. The other device edits the lines around them.
    (let ((theirs (concat agenda ", theirs")))
      (techo-e2e-edit id "Local text" (funcall body theirs "zeroth, theirs\n" "second, theirs"))
      (setq mark (techo-e2e-mark))
      (techo-sync-poll)
      (techo-e2e-wait)
      (let ((bytes (techo-e2e-bytes file)))
        (techo-e2e-check "local text: the other device's edit around them is written, each run \
where it was, byte for byte"
          (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)))
               (string-prefix-p (concat ":PROPERTIES:\n:ID: " id "\n") bytes)
               (string-suffix-p (concat ":END:\n" head (funcall body theirs "zeroth, theirs\n"
                                                                "second, theirs" again clock))
                                bytes)
               (techo-e2e-agreed-p file id))
          (techo-e2e-since mark) bytes)))
    ;; 4. Both edit, lines apart, and the person clocks in again: a 412 and a merge.
    (let* ((theirs (concat agenda ", theirs again"))
           (revision (techo-e2e-edit id "Local text"
                                     (funcall body theirs "zeroth, theirs\n" "second, theirs"))))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min))
        (search-forward again)
        (replace-match thrice t t)
        (search-forward "second, theirs\n")
        (replace-match "second, mine\n" t t)
        (setq mark (techo-e2e-mark))
        (save-buffer)
        (kill-buffer))
      (techo-e2e-wait)
      (let ((node (techo-e2e-node id)) (record (techo-sync-record id))
            (bytes (techo-e2e-bytes file)))
        (techo-e2e-check "local text: both edit: the PUT meets a 412, the head is read, the merge \
is sent and lands"
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                                              ("PUT" "/v1/nodes/ID" 200)))
               (equal (alist-get 'body node) (funcall body theirs "zeroth, theirs\n" "second, mine"))
               (eql (alist-get 'revision node) (1+ revision))
               (eq (plist-get record :state) 'idle) (not (techo-sync-pending-p record)))
          (techo-e2e-since mark) node record)
        (techo-e2e-check "local text: the merge in the file keeps the LOGBOOK and the clock, byte \
for byte"
          (string-suffix-p (concat ":END:\n" head (funcall body theirs "zeroth, theirs\n"
                                                           "second, mine" thrice clock))
                           bytes)
          bytes)
        (techo-e2e-check "local text: the other device never sees a clock or a LOGBOOK"
          (not (string-match-p "CLOCK\\|LOGBOOK" (alist-get 'body node)))
          node)))
    (techo-sync-forget file)
    (techo-sync-poll)
    (techo-e2e-wait)))

;;;; Task files (slice M3c4)

(defun techo-e2e-task-ids (file)
  "Return the IDs of FILE's managed headings, in order, as its bytes hold them."
  (mapcar (lambda (node) (plist-get node :id)) (techo-note-file-nodes (techo-e2e-bytes file))))

(defun techo-e2e-task-agreed-p (file id)
  "Return non-nil when Task ID's subtree in FILE is its agreement, nothing pending."
  (let* ((text (techo-e2e-bytes file))
         (node (seq-find (lambda (node) (equal (plist-get node :id) id))
                         (techo-note-file-nodes text)))
         (record (techo-sync-record id)))
    (and node
         (equal (plist-get record :agreed-hash)
                (techo-note-node-hash text (plist-get node :start) (plist-get node :end)))
         (not (techo-sync-pending-p record)) (null (plist-get record :stopped)))))

(defun techo-e2e-enrol-tasks (file)
  "Visit FILE and enrol it as a Task file, as enrolment with a prefix does.
The kind asked is answered \"tasks\", and F9's question yes.  The
buffer is saved and killed."
  (with-current-buffer (find-file-noselect file)
    (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
              ((symbol-function 'y-or-n-p) (lambda (_) t)))
      (let ((current-prefix-arg '(4)))
        (call-interactively #'techo-sync-enrol)))
    (save-buffer)
    (kill-buffer)))

(defun techo-e2e-in-tasks (file function)
  "Visit FILE, call FUNCTION there, then save it and kill the buffer."
  (with-current-buffer (find-file-noselect file)
    (goto-char (point-min))
    (funcall function)
    (set-buffer-modified-p t)
    (save-buffer)
    (kill-buffer))
  (techo-e2e-wait))

(defun techo-e2e-enrol-heading (title)
  "Enrol the heading TITLE names, in the current buffer, as a Task at point."
  (goto-char (point-min))
  (search-forward title)
  (techo-sync-enrol nil (point)))

(defun techo-e2e-tasks ()
  "Check Task files (M3c4): Tasks made, edited and read by the other device.
1. tasks.org, with no drawer, is enrolled as a Task file, F9's
question answered yes: its #+TODO line takes CANCELLED, and nothing
is sent.  2. Two headings enrolled at point and saved: two creates of
kind `task', with their status; a deadline with a repeater is read as
a plain date.  3. Each edited in turn: one PUT each, the other device
reads it, and the sibling is untouched on the server and agreed here.
4. A heading enrolled already DONE: the other device reads its
`closed' as its CLOSED: time here.  5 to 8, into a heading
\(`techo-e2e-into-tasks'); 9 to 12, Task commands
\(`techo-e2e-task-commands'); 13 to 15, a Task command's 412
\(`techo-e2e-command-met'); 16, a tag set by Org's tags key
\(`techo-e2e-task-tagged').  Then each Task is forgotten at its
heading."
  (let* ((title (concat "Milk " techo-e2e-scripts))
         (file (techo-e2e-write "tasks.org"
                                (concat "#+title: Errands\n* TODO " title
                                        "\nDEADLINE: <2026-12-04 Fri +1w>\nTwo litres.\n"
                                        "* Notes\nplain text\n* TODO Bread\nA loaf.\n"
                                        "* DONE Jam\nCLOSED: [2026-11-30 Mon 10:00]\nPlum.\n")))
         (mark (techo-e2e-mark))
         (ids nil))
    ;; 1. A Task file, with CANCELLED.
    (techo-e2e-enrol-tasks file)
    (techo-e2e-wait)
    (techo-e2e-check "tasks: a Task file is enrolled with CANCELLED, no drawer, nothing sent"
      (and (string-prefix-p "#+title: Errands\n#+TODO: TODO | DONE CANCELLED\n* TODO Milk"
                            (techo-e2e-bytes file))
           (techo-sync--task-file-p file) (null (techo-e2e-since mark)))
      (techo-e2e-bytes file) (techo-e2e-since mark))
    ;; 2. Two headings enrolled and created.
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda () (techo-e2e-enrol-heading title)
                               (techo-e2e-enrol-heading "Bread")))
    (setq ids (techo-e2e-task-ids file))
    (let ((milk (techo-e2e-node (nth 0 ids))) (bread (techo-e2e-node (nth 1 ids))))
      (techo-e2e-check "tasks: two headings enrolled are two Tasks, each created once"
        (and (= 2 (length ids))
             (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201) ("PUT" "/v1/nodes/ID" 201)))
             (equal (list (alist-get 'kind milk) (alist-get 'title milk) (alist-get 'body milk))
                    (list "task" title "Two litres.\n"))
             (equal (list (alist-get 'kind bread) (alist-get 'title bread) (alist-get 'body bread))
                    '("task" "Bread" "A loaf.\n")))
        (techo-e2e-since mark) milk bread)
      (techo-e2e-check "tasks: a Task's status and its deadline, its repeater kept here"
        (and (equal (alist-get 'status (alist-get 'props milk)) "TODO")
             (equal (alist-get 'deadline (alist-get 'props milk)) "2026-12-04")
             (null (alist-get 'closed (alist-get 'props milk)))
             (string-search "<2026-12-04 Fri +1w>" (techo-e2e-bytes file)))
        milk))
    ;; 3. Each edited in turn; the sibling is untouched.
    (dolist (edit (list (list (nth 0 ids) (nth 1 ids) "Two litres." "Three litres.")
                        (list (nth 1 ids) (nth 0 ids) "A loaf." "Two loaves.")))
      (pcase-let ((`(,id ,sibling ,old ,new) edit))
        (let ((before (alist-get 'revision (techo-e2e-node sibling))))
          (setq mark (techo-e2e-mark))
          (techo-e2e-in-tasks file (lambda () (search-forward old) (replace-match new t t)))
          (let ((node (techo-e2e-node id)))
            (techo-e2e-check "tasks: a Task edited goes alone; the other device reads it"
              (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                   (equal (alist-get 'body node) (concat new "\n"))
                   (eql (alist-get 'revision (techo-e2e-node sibling)) before)
                   ;; The sibling is agreed here, as it was.
                   (techo-e2e-task-agreed-p file sibling)
                   (techo-e2e-task-agreed-p file id))
              (techo-e2e-since mark) node (techo-sync-record sibling))))))
    ;; 4. A Task made finished: its closed is its CLOSED: time.
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda () (techo-e2e-enrol-heading "Jam")))
    (setq ids (techo-e2e-task-ids file))
    (let ((jam (techo-e2e-node (nth 2 ids))))
      (techo-e2e-check "tasks: a Task enrolled DONE is made with its CLOSED: time"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
             (equal (alist-get 'status (alist-get 'props jam)) "DONE")
             (eql (alist-get 'closed (alist-get 'props jam))
                  (* 1000 (time-convert (encode-time '(0 0 10 30 11 2026 nil -1 nil)) 'integer))))
        (techo-e2e-since mark) jam))
    ;; 5 to 8, into a heading (slice M3c5).
    (techo-e2e-into-tasks file (nth 0 ids) (nth 1 ids))
    ;; 9 to 12, Task commands (slice M3c6).
    (setq ids (append ids (list (techo-e2e-task-commands file))))
    ;; 13 to 15, a Task command's 412 (slice M3c7).
    (setq ids (append ids (techo-e2e-command-met file)))
    ;; 16, a tag set by Org's key (slice M4a5).
    (techo-e2e-task-tagged file title (nth 0 ids))
    ;; The Tasks forgotten, each at its heading: nothing is sent.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (dolist (heading (list title "Bread" "Jam" "Eggs" "Figs" "Kale" "Sage" "Leek"))
        (goto-char (point-min))
        (search-forward heading)
        (techo-sync-forget file nil (point)))
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "tasks: each Task forgotten at its heading; nothing sent"
      (and (null (techo-e2e-since mark)) (null (techo-e2e-task-ids file))
           (cl-notany #'techo-sync-record ids))
      (techo-e2e-since mark) (techo-e2e-bytes file))))

;;;; Saves that send nothing (slice M4c2)

(defun techo-e2e-saves-that-send-nothing ()
  "Check that local text, and a refused save, send nothing (slice M4c2).
quiet.org, a Task file with NEXT a keyword, its Tasks \"Quiet milk\"
and \"Quiet bread\", and a plain heading \"Later\".  Each step is saved
and pushed: only GETs, no line told as `stop' or `refused', the edit in
the file, the server's revisions as they were.  1. TODO to NEXT.  2. A
priority cookie.  3. A native Org tag.  4. \"Quiet milk\" refiled under
\"Later\".  quiet-n.org, a Note: each is refused by its rule and sends
nothing, though its title is edited in the same save.  5. Its
TECHO_CONTENT_TYPE made text/markdown and its body one source block:
`content-type-changed'; its first text saved again, at rest; the type
alone edited: `foreign-body-malformed'; put back.  6. Its TECHO_KIND
made project: stopped with `identity-changed'; the line put back is not
enough; resumed, at rest, nothing written on the server.  Then the
files are forgotten."
  (let* ((file (techo-e2e-write "quiet.org"
                                (concat "#+title: Quiet\n#+TODO: TODO NEXT | DONE CANCELLED\n"
                                        "* TODO Quiet milk\nTwo litres.\n"
                                        "* TODO Quiet bread\nA loaf.\n* Later\n")))
         (stamp (truncate (* 1000 (float-time))))
         (nid (techo-sync-uuid stamp))
         (nfile (techo-e2e-write "quiet-n.org"
                                 (concat ":PROPERTIES:\n:ID: " nid "\n:TECHO_KIND: note\n"
                                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                         (techo-e2e-plain-text "Quiet note"))))
         (ids nil) (revisions nil) (mark nil) (start nil) (first nil) (revision nil) (title nil))
    (cl-flet* ((quiet (since) (cl-every (lambda (r) (equal (car r) "GET")) since))
               (revisions () (mapcar (lambda (id) (alist-get 'revision (techo-e2e-node id))) ids))
               (save (edit)
                 (techo-e2e-limit-save nfile edit)
                 (techo-sync-push)
                 (techo-e2e-wait))
               (put-back ()
                 (save (lambda ()
                         (let ((inhibit-read-only t))
                           (erase-buffer)
                           (insert first))))))
      (techo-e2e-enrol-tasks file)
      (techo-e2e-wait)
      (setq mark (techo-e2e-mark))
      (techo-e2e-in-tasks file (lambda () (techo-e2e-enrol-heading "Quiet milk")
                                 (techo-e2e-enrol-heading "Quiet bread")))
      (setq ids (techo-e2e-task-ids file))
      (techo-e2e-check "quiet saves: the two Tasks are made"
        (and (= 2 (length ids))
             (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201) ("PUT" "/v1/nodes/ID" 201))))
        (techo-e2e-since mark) ids)
      (setq revisions (revisions))
      ;; 1 to 4: local text, each (NAME EDIT WHAT-THE-FILE-HOLDS).
      (dolist (step (list
                     (list "quiet saves: TODO to NEXT sends nothing"
                           (lambda ()
                             (search-forward "* TODO Quiet milk")
                             (replace-match "* NEXT Quiet milk" t t))
                           "^\\* NEXT Quiet milk$")
                     (list "quiet saves: a priority cookie sends nothing"
                           (lambda ()
                             (search-forward "* NEXT ")
                             (insert "[#A] "))
                           "^\\* NEXT \\[#A\\] Quiet milk$")
                     (list "quiet saves: a native Org tag sends nothing"
                           (lambda ()
                             (search-forward "Quiet milk")
                             (end-of-line)
                             (insert " :home:"))
                           "^\\* NEXT \\[#A\\] Quiet milk[ \t]+:home:$")
                     (list "quiet saves: a refile within the file sends nothing"
                           (lambda ()
                             (re-search-forward "^\\* Later$")
                             (let ((later (match-beginning 0))
                                   (org-bookmark-names-plist nil))
                               (goto-char (point-min))
                               (search-forward "Quiet milk")
                               (org-refile nil nil (list "Later" (buffer-file-name) nil later))))
                           "^\\* Later\n\n*\\*\\* NEXT \\[#A\\] Quiet milk[ \t]+:home:$")))
        (pcase-let ((`(,name ,edit ,holds) step))
          (setq start (float-time) mark (techo-e2e-mark))
          (techo-e2e-in-tasks file edit)
          (techo-sync-push)
          (techo-e2e-wait)
          (let ((told (seq-filter (lambda (l) (and (>= (car l) start)
                                                   (memq (nth 1 l) '(stop refused))))
                                  techo-sync-log))
                (now (revisions)))
            (techo-e2e-check name
              (and (quiet (techo-e2e-since mark))
                   (null told)
                   (string-match-p holds (techo-e2e-bytes file))
                   (equal now revisions))
              (techo-e2e-since mark) told (techo-e2e-bytes file) revisions now))))
      ;; 5. A type line edited, the body made one block of it.
      (techo-e2e-enrol nfile)
      (techo-e2e-wait)
      (setq first (techo-e2e-bytes nfile))
      (let ((node (techo-e2e-node nid)))
        (setq revision (alist-get 'revision node) title (alist-get 'title node)))
      (techo-e2e-check "quiet saves: the Note is made and at rest"
        (and revision (techo-e2e-agreed-p nfile nid))
        (techo-sync-record nid))
      (setq start (float-time) mark (techo-e2e-mark))
      (save (lambda ()
              (techo-e2e-set-property "TECHO_CONTENT_TYPE" "text/markdown")
              (funcall (techo-e2e-retitled "Quiet turned"
                                           "#+begin_src markdown\nA line.\n#+end_src\n"))))
      (techo-e2e-check "quiet saves: a type and its block edited is told content-type-changed, \
and sends nothing"
        (and (quiet (techo-e2e-since mark))
             (< 0 (techo-e2e-told-since start "quiet-n\\.org.*content-type-changed"))
             (eql (alist-get 'revision (techo-e2e-node nid)) revision))
        (techo-e2e-since mark) (seq-take techo-sync-log 6) (techo-sync-record nid))
      (setq mark (techo-e2e-mark))
      (put-back)
      (techo-e2e-check "quiet saves: the first text saved again sends nothing, at rest"
        (and (quiet (techo-e2e-since mark))
             (null (techo-sync-precheck-hold (techo-sync-record nid)))
             (techo-e2e-agreed-p nfile nid))
        (techo-e2e-since mark) (techo-sync-record nid))
      (setq start (float-time) mark (techo-e2e-mark))
      (save (lambda ()
              (techo-e2e-set-property "TECHO_CONTENT_TYPE" "text/markdown")
              (funcall (techo-e2e-retitled "Quiet retyped"))))
      (techo-e2e-check "quiet saves: the type alone edited is told foreign-body-malformed, and \
sends nothing"
        (and (quiet (techo-e2e-since mark))
             (< 0 (techo-e2e-told-since start "quiet-n\\.org.*foreign-body-malformed"))
             (eql (alist-get 'revision (techo-e2e-node nid)) revision))
        (techo-e2e-since mark) (seq-take techo-sync-log 6) (techo-sync-record nid))
      (setq mark (techo-e2e-mark))
      (put-back)
      (techo-e2e-check "quiet saves: the type put back sends nothing, at rest"
        (and (quiet (techo-e2e-since mark)) (techo-e2e-agreed-p nfile nid))
        (techo-e2e-since mark) (techo-sync-record nid))
      ;; 6. Last: the Note stays stopped until it is resumed.
      (setq start (float-time) mark (techo-e2e-mark))
      (save (lambda ()
              (techo-e2e-set-property "TECHO_KIND" "project")
              (funcall (techo-e2e-retitled "Quiet rekinded"))))
      (techo-e2e-check "quiet saves: a kind edited is told, the Note stopped with \
identity-changed, nothing sent"
        (and (quiet (techo-e2e-since mark))
             (< 0 (techo-e2e-told-since start "quiet-n\\.org.*identity-changed"))
             (string-search "identity-changed"
                            (or (plist-get (techo-sync-record nid) :stopped) "")))
        (techo-e2e-since mark) (seq-take techo-sync-log 6) (techo-sync-record nid))
      (put-back)
      (techo-e2e-check "quiet saves: the line put back is not enough: still stopped, nothing sent"
        (and (quiet (techo-e2e-since mark))
             (plist-get (techo-sync-record nid) :stopped))
        (techo-e2e-since mark) (techo-sync-record nid))
      (techo-sync-resume nfile)
      (techo-e2e-wait)
      (let ((node (techo-e2e-node nid)))
        (techo-e2e-check "quiet saves: resumed, the Note is at rest and nothing was written on \
the server"
          (and (quiet (techo-e2e-since mark))
               (techo-e2e-agreed-p nfile nid)
               (eql (alist-get 'revision node) revision)
               (equal (alist-get 'title node) title))
          (techo-e2e-since mark) node (techo-sync-record nid)))
      (with-current-buffer (find-file-noselect file)
        (dolist (heading '("Quiet milk" "Quiet bread"))
          (goto-char (point-min))
          (search-forward heading)
          (techo-sync-forget file nil (point)))
        (save-buffer)
        (kill-buffer))
      (techo-e2e-wait)
      (techo-sync-forget nfile))))

;;;; The tag editor (slice M4a5)

(defun techo-e2e-task-tagged (file title id)
  "Set a tag on Task ID, titled TITLE in FILE, by Org's tags key.
The key is run as `techo-mode' binds it, on the Task's heading, the
buffer narrowed to it.  Nothing but the read of the account's tags goes
till the save; then one PUT, with the tag."
  (let ((mark (techo-e2e-mark)) (answers (list "Set By Key")) (tags nil)
        (before (alist-get 'tags (techo-e2e-node id))))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward title)
      (org-narrow-to-subtree)
      (cl-letf (((symbol-function 'techo-sync--read-tag)
                 (lambda (&rest _) (or (pop answers) ""))))
        (call-interactively (key-binding (kbd "C-c C-q"))))
      (techo-e2e-wait)
      (setq tags (seq-remove (lambda (sent) (equal (cadr sent) "/v1/tags")) (techo-e2e-since mark)))
      (techo-e2e-check "tasks: a tag set by its key is in the buffer, and nothing is written"
        (and techo-mode (buffer-modified-p) (null tags))
        tags (buffer-string))
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)))
      (techo-e2e-check "tasks: saved, one PUT carries the tag, and the Task is agreed"
        (and (equal (seq-remove (lambda (sent) (equal (cadr sent) "/v1/tags"))
                                (techo-e2e-since mark))
                    '(("PUT" "/v1/nodes/ID" 200)))
             (equal (append (alist-get 'tags node) nil)
                    (sort (append before '("set-by-key")) #'string<))
             (techo-e2e-task-agreed-p file id))
        (techo-e2e-since mark) node (techo-sync-record id)))))

;;;; Into a heading (slice M3c5)

(defun techo-e2e-subtree (file id)
  "Return Task ID's subtree as FILE's bytes hold it, or nil."
  (let* ((text (techo-e2e-bytes file))
         (node (seq-find (lambda (node) (equal (plist-get node :id) id))
                         (techo-note-file-nodes text))))
    (and node (substring text (plist-get node :start) (plist-get node :end)))))

(defun techo-e2e-edit-task (id title body props)
  "As the other device, replace Task ID's TITLE, BODY and PROPS at its revision."
  (let* ((revision (alist-get 'revision (techo-e2e-node id)))
         (answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                  `((title . ,title) (body . ,body) (content_type . "text/org")
                                    (props . ,props))
                                  (list (cons "If-Match" (format "\"%d\"" revision))))))
    (techo-e2e-check "the other device's write of a Task applies"
      (eql (plist-get answer :status) 200)
      answer)))

(defun techo-e2e-task-command (id route)
  "As the other device, send Task ID the command ROUTE: done, wontdo or reopen."
  (let ((answer (techo-e2e-other "POST" (concat "/v1/nodes/" id "/" route) nil
                                 (list (cons "If-Match"
                                             (format "\"%d\""
                                                     (alist-get 'revision (techo-e2e-node id))))))))
    (techo-e2e-check (format "the other device's %s of a Task applies" route)
      (eql (plist-get answer :status) 200)
      answer)))

(defun techo-e2e-poll ()
  "Poll, and wait until the shell has nothing out."
  (techo-sync-poll)
  (techo-e2e-wait))

(defun techo-e2e-into-tasks (file milk bread)
  "Check the writes into a heading (M3c5), Tasks MILK and BREAD of FILE.
5. The other device edits Milk's body and deadline and marks it done:
one poll writes each into Milk's heading alone, the repeater kept, the
keyword DONE, Bread and the text around them byte for byte, Milk agreed,
and nothing is sent.  6. Both devices edit Bread, its title there, its
body here: the 412's merge goes into Bread's heading and is sent once,
on the head.  7. Both change Milk's deadline: a review `deadline', and
resolve with a prefix takes the server's into Milk's heading, sending
nothing.
8. The other device trashes Bread: its heading stays, the file byte
for byte, and `techo-missing' lists it trashed; untrashed again."
  (let ((mark (techo-e2e-mark))
        (around (lambda (text) (string-replace (techo-e2e-subtree file milk) "" text))))
    ;; 5. The feed into one Task.
    (let ((before (funcall around (techo-e2e-bytes file)))
          (bread-before (techo-e2e-subtree file bread)))
      (techo-e2e-edit-task milk (concat "Milk " techo-e2e-scripts) "Four litres.\n"
                           '((deadline . "2026-12-11")))
      (techo-e2e-task-command milk "done")
      (setq mark (techo-e2e-mark))
      (techo-e2e-poll)
      (let ((subtree (techo-e2e-subtree file milk)))
        (techo-e2e-check "into a heading: the other device's body, deadline and status, in \
Milk alone"
          (and (string-prefix-p (concat "* DONE Milk " techo-e2e-scripts
                                        "\nDEADLINE: <2026-12-11 Fri +1w>\n")
                                subtree)
               (string-suffix-p ":END:\nFour litres.\n" subtree)
               (equal (funcall around (techo-e2e-bytes file)) before)
               (equal (techo-e2e-subtree file bread) bread-before)
               (techo-e2e-task-agreed-p file milk)
               (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
          subtree (techo-e2e-since mark))))
    ;; 6. Both edit Bread: merged.
    (techo-e2e-edit-task bread "Rye bread" "Two loaves.\n" '((status . "TODO")))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda ()
                               (search-forward "Two loaves.")
                               (replace-match "Two loaves, sliced." t t)))
    (techo-e2e-wait)
    (let ((node (techo-e2e-node bread)) (subtree (techo-e2e-subtree file bread)))
      (techo-e2e-check "into a heading: both edited Bread, merged into its heading and sent once"
        (and (string-prefix-p "* TODO Rye bread\n" subtree)
             (string-suffix-p ":END:\nTwo loaves, sliced.\n" subtree)
             (equal (list (alist-get 'title node) (alist-get 'body node))
                    '("Rye bread" "Two loaves, sliced.\n"))
             (equal (seq-filter (lambda (r) (equal (car r) "PUT")) (techo-e2e-since mark))
                    '(("PUT" "/v1/nodes/ID" 412) ("PUT" "/v1/nodes/ID" 200)))
             (techo-e2e-task-agreed-p file bread))
        subtree node (techo-e2e-since mark)))
    ;; 7. Both change Milk's deadline: a review, the server's taken.
    (techo-e2e-edit-task milk (concat "Milk " techo-e2e-scripts) "Four litres.\n"
                         '((deadline . "2026-12-18")))
    (techo-e2e-in-tasks file (lambda () (search-forward "<2026-12-11 Fri +1w>")
                               (replace-match "<2026-12-25 Fri +1w>" t t)))
    (techo-e2e-wait)
    (techo-e2e-check "into a heading: both changed Milk's deadline, a review"
      (eq (plist-get (techo-sync-review-of (techo-sync-record milk)) :kind) 'deadline)
      (techo-sync-record milk))
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward "Milk")
      (techo-sync-resolve file t (point))
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "into a heading: C-u resolve takes the server's deadline, its repeater kept"
      (and (string-search "DEADLINE: <2026-12-18 Fri +1w>" (techo-e2e-subtree file milk))
           (null (techo-sync-review-of (techo-sync-record milk)))
           (null (techo-e2e-since mark))
           (techo-e2e-task-agreed-p file milk))
      (techo-e2e-subtree file milk) (techo-e2e-since mark))
    ;; 8. Bread trashed on the other device: held in place, listed.
    (let ((bytes (techo-e2e-bytes file)))
      (techo-e2e-put-away bread "trash")
      (techo-e2e-poll)
      (techo-e2e-poll)
      (techo-e2e-check "into a heading: a Task trashed elsewhere stays in its file, listed"
        (and (equal (techo-e2e-bytes file) bytes)
             (not (file-exists-p (concat file "_trash")))
             (eq (nth 3 (assoc bread (techo-missing))) 'trashed))
        (techo-e2e-bytes file) (assoc bread (techo-missing)))
      (techo-e2e-put-away bread "untrash")
      (techo-e2e-poll)
      (techo-e2e-check "into a heading: untrashed, Bread leaves the missing list, its file as \
it was"
        (and (equal (techo-e2e-bytes file) bytes) (null (assoc bread (techo-missing))))
        (techo-e2e-bytes file) (assoc bread (techo-missing))))))

;;;; Task commands (slice M3c6)

(defun techo-e2e-keyword (file title from to)
  "In FILE, change the keyword FROM of the heading TITLE to TO; save it.
No wait for the shell: the caller waits, or checks while a request is
held at the proxy."
  (with-current-buffer (find-file-noselect file)
    (goto-char (point-min))
    (re-search-forward (concat "^\\* " (regexp-quote from) " " (regexp-quote title) "$"))
    (replace-match (concat "* " to " " title) t t)
    (save-buffer)
    (kill-buffer)))

(defun techo-e2e-task-commands (file)
  "Check Task commands (M3c6) in FILE, a Task file, with a new Task, Eggs.
9. The milestone's done-when, part one: Eggs enrolled and created; the
proxy holds writes; the person marks Eggs DONE; nothing reaches the
server while held; released, `POST .../done' goes once, and the other
device reads `status' DONE with a `closed'.  10. The other device
reopens Eggs: a poll writes TODO into its keyword here, and nothing is
sent.  11. The other device trashes Eggs, and a poll shows it; marked
CANCELLED here, nothing goes, the command held for the trash; untrashed
there, a poll moves the base, and `POST .../wontdo' goes once: the
other device reads WONTDO.  12. Both devices edit Eggs, the other its
title, this one its body, marking it DONE in the same save: the edit
meets a 412, the merge keeps the keyword (the status rebase, slice
M3c6's review) and goes once, then `done': Eggs ends merged and DONE
on both.  Last, reopened from here (M3e9b): its keyword set to TODO
and saved, `POST .../reopen' goes once, on the revision `done' made;
the server holds it TODO with no `closed', and the next poll sends
nothing.  Return Eggs's ID."
  (let ((mark (techo-e2e-mark)) (eggs nil))
    ;; 9. The done-when.
    (techo-e2e-in-tasks file (lambda ()
                               (goto-char (point-max))
                               (insert "* TODO Eggs\nA dozen.\n")
                               (techo-e2e-enrol-heading "Eggs")))
    (setq eggs (car (last (techo-e2e-task-ids file))))
    (techo-e2e-check "commands: Eggs enrolled and created"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
           (equal (alist-get 'status (alist-get 'props (techo-e2e-node eggs))) "TODO"))
      (techo-e2e-since mark))
    (techo-e2e-poll)
    (setq mark (techo-e2e-mark))
    (techo-e2e-control "hold" '((method . "POST") (prefix . "/v1/nodes/")))
    (techo-e2e-keyword file "Eggs" "TODO" "DONE")
    (let ((deadline (+ (float-time) 2)))
      (while (< (float-time) deadline) (accept-process-output nil 0.05)))
    (let ((node (techo-e2e-node eggs)))
      (techo-e2e-check "commands: held at the proxy, nothing of Eggs's DONE reaches the server"
        (and (null (techo-e2e-since mark)) techo-sync--out
             (equal (alist-get 'status (alist-get 'props node)) "TODO")
             (null (alist-get 'closed (alist-get 'props node))))
        (techo-e2e-since mark) node))
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (let ((node (techo-e2e-node eggs)))
      (techo-e2e-check "commands: released, done goes once; the other device reads DONE, closed"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/done" 200)))
             (equal (alist-get 'status (alist-get 'props node)) "DONE")
             (natnump (alist-get 'closed (alist-get 'props node)))
             (string-search "* DONE Eggs\n" (techo-e2e-subtree file eggs))
             (techo-e2e-task-agreed-p file eggs))
        (techo-e2e-since mark) node (techo-sync-record eggs)))
    ;; 10. Reopened on the other device: the keyword goes back here.
    (techo-e2e-task-command eggs "reopen")
    (setq mark (techo-e2e-mark))
    (techo-e2e-poll)
    (techo-e2e-check "commands: reopened there, TODO here; nothing sent"
      (and (string-prefix-p "* TODO Eggs\n" (techo-e2e-subtree file eggs))
           (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (techo-e2e-task-agreed-p file eggs)
           (equal (techo-sync--server-status (techo-sync-record eggs)) "TODO"))
      (techo-e2e-subtree file eggs) (techo-e2e-since mark))
    ;; 11. A wontdo held while Eggs is in the trash, sent after the untrash.
    (techo-e2e-check "commands: the other device trashes Eggs" (eql (techo-e2e-put-away eggs "trash") 200))
    (techo-e2e-poll)
    (setq mark (techo-e2e-mark))
    (techo-e2e-keyword file "Eggs" "TODO" "CANCELLED")
    (techo-e2e-wait)
    (techo-e2e-check "commands: CANCELLED on a Task in the trash: held, nothing sent"
      (and (null (seq-remove (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
           (eq (techo-sync-held (techo-sync-record eggs)) 'held))
      (techo-e2e-since mark) (techo-sync-record eggs))
    (techo-e2e-check "commands: the other device untrashes Eggs"
      (eql (techo-e2e-put-away eggs "untrash") 200))
    (techo-e2e-poll)
    (let ((node (techo-e2e-node eggs)))
      (techo-e2e-check "commands: untrashed, wontdo goes once; the other device reads WONTDO"
        (and (equal (seq-remove (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
                    '(("POST" "/v1/nodes/ID/wontdo" 200)))
             (equal (alist-get 'status (alist-get 'props node)) "WONTDO")
             (string-search "* CANCELLED Eggs\n" (techo-e2e-subtree file eggs))
             (techo-e2e-task-agreed-p file eggs))
        (techo-e2e-since mark) node (techo-sync-record eggs)))
    ;; 12. Both edit Eggs, this one marking it DONE: merged, then done.
    (techo-e2e-edit-task eggs "Eggs, brown" "A dozen.\n" '((status . "WONTDO")))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda ()
                               (re-search-forward "^\\* CANCELLED Eggs$")
                               (replace-match "* DONE Eggs" t t)
                               (search-forward "A dozen.")
                               (replace-match "Two dozen." t t)))
    (techo-e2e-wait)
    (let ((node (techo-e2e-node eggs)) (subtree (techo-e2e-subtree file eggs)))
      (techo-e2e-check "commands: both edited Eggs, this one DONE: merged, then done, once each"
        (and (equal (techo-e2e-since mark)
                    '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                      ("PUT" "/v1/nodes/ID" 200) ("POST" "/v1/nodes/ID/done" 200)))
             (equal (list (alist-get 'title node) (alist-get 'body node)
                          (alist-get 'status (alist-get 'props node)))
                    '("Eggs, brown" "Two dozen.\n" "DONE"))
             (string-prefix-p "* DONE Eggs, brown\n" subtree)
             (string-suffix-p ":END:\nTwo dozen.\n" subtree)
             (techo-e2e-task-agreed-p file eggs))
        (techo-e2e-since mark) node subtree))
    ;; Reopened from here (slice M3e9b).
    (techo-e2e-reopen-here file eggs)
    eggs))

;;;; Reopen sent from here (slice M3e9b)

(defun techo-e2e-reopen-here (file eggs)
  "Reopen Task EGGS of FILE from here.
Its keyword, DONE, is set to TODO and saved: `POST .../reopen' goes
once, on the revision `done' made; the server holds it TODO with no
`closed', and the next poll sends nothing."
  (let ((done (techo-e2e-node eggs)) (sent (length techo-e2e-sent)) (wire (techo-e2e-wire))
        (mark nil))
    (techo-e2e-check "commands: before the reopen, the server has Eggs DONE with a closed"
      (and (equal (alist-get 'status (alist-get 'props done)) "DONE")
           (natnump (alist-get 'closed (alist-get 'props done))))
      done)
    (setq mark (techo-e2e-mark))
    (techo-e2e-keyword file "Eggs, brown" "DONE" "TODO")
    (techo-e2e-wait)
    (techo-e2e-check "commands: TODO set here on a DONE Task: one reopen, 200, on done's revision"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/reopen" 200)))
           (equal (mapcar (lambda (r) (seq-take r 3)) (techo-e2e-wire-since wire))
                  '(("POST" "/v1/nodes/ID/reopen" 200)))
           (equal (mapcar (lambda (r) (nth 3 r)) (techo-e2e-sent-since sent))
                  (list (format "\"%d\"" (alist-get 'revision done)))))
      (techo-e2e-since mark) (techo-e2e-wire-since wire) (techo-e2e-sent-since sent) done)
    (let ((node (techo-e2e-node eggs)))
      (techo-e2e-check "commands: reopened from here, the server has it TODO, with no closed"
        (and (equal (alist-get 'status (alist-get 'props node)) "TODO")
             (null (assq 'closed (alist-get 'props node)))
             (eql (alist-get 'revision node) (1+ (alist-get 'revision done)))
             (equal (list (alist-get 'title node) (alist-get 'body node))
                    '("Eggs, brown" "Two dozen.\n")))
        node))
    (setq mark (techo-e2e-mark))
    (techo-e2e-poll)
    (techo-e2e-check "commands: reopened from here, at rest: the next poll sends nothing"
      (and (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (string-prefix-p "* TODO Eggs, brown\n" (techo-e2e-subtree file eggs))
           (techo-e2e-task-agreed-p file eggs))
      (techo-e2e-since mark) (techo-e2e-subtree file eggs) (techo-sync-record eggs))))

;;;; A Task command's 412 (slice M3c7)

(defun techo-e2e-commands-since (count route)
  "Return the request IDs of the commands ROUTE since COUNT of `techo-e2e-sent'."
  (mapcar (lambda (s) (nth 5 s))
          (seq-filter (lambda (s) (and (equal (nth 1 s) "POST")
                                       (string-suffix-p (concat "/" route) (nth 2 s))))
                      (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) count))))))

(defun techo-e2e-command-met (file)
  "Check a Task command's 412 (M3c7) in FILE, a Task file, with four new Tasks.
Figs, Kale, Sage and Leek are enrolled and made, TODO.  13. The other
device edits Figs's body; marked DONE here, `done' meets a 412: the
head is read at once, merged into Figs's heading, DONE kept, and
`done' goes again on it with a new request ID; both agree.  14. The
other device marks Kale done; marked DONE here, `done' meets a 412,
the head read shows it made, and nothing more goes.  15. The other
device marks Sage and Leek won't-do; marked DONE here, each `done'
meets a 412 and its head is a review `status', nothing more sent.
Sage kept: the head is read again and `done' goes, the server DONE.
Leek taken: CANCELLED is written into its keyword, the head is read
again, and nothing is sent, the server WONTDO.  Return the four IDs."
  (let ((start (float-time)) (mark nil) (sent nil) (ids nil)
        (names '("Figs" "Kale" "Sage" "Leek")))
    (techo-e2e-in-tasks file (lambda ()
                               (goto-char (point-max))
                               (dolist (name names)
                                 (insert "* TODO " name "\nA few.\n"))
                               (dolist (name names) (techo-e2e-enrol-heading name))))
    (setq ids (last (techo-e2e-task-ids file) 4))
    (techo-e2e-check "command met: four Tasks made, TODO"
      (and (= 4 (length ids))
           (cl-every (lambda (id) (equal (alist-get 'status (alist-get 'props (techo-e2e-node id)))
                                         "TODO"))
                     ids))
      ids)
    (techo-e2e-poll)
    (pcase-let ((`(,figs ,kale ,sage ,leek) ids))
      ;; 13. An edit elsewhere: the command's 412 read, merged, sent again.
      (techo-e2e-edit-task figs "Figs" "A few, ripe.\n" '((status . "TODO")))
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (techo-e2e-keyword file "Figs" "TODO" "DONE")
      (techo-e2e-wait)
      (let ((node (techo-e2e-node figs)) (rids (techo-e2e-commands-since sent "done")))
        (techo-e2e-check "command met: an edit elsewhere, the done's 412 read at once, merged, and \
the done sent again with a new ID"
          (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/done" 412)
                                               ("GET" "/v1/nodes/ID" 200)
                                               ("POST" "/v1/nodes/ID/done" 200)))
               (= 2 (length rids)) (not (equal (car rids) (cadr rids)))
               (equal (list (alist-get 'body node) (alist-get 'status (alist-get 'props node)))
                      '("A few, ripe.\n" "DONE"))
               (string-prefix-p "* DONE Figs\n" (techo-e2e-subtree file figs))
               (string-suffix-p ":END:\nA few, ripe.\n" (techo-e2e-subtree file figs))
               (techo-e2e-task-agreed-p file figs))
          (techo-e2e-since mark) rids node (techo-e2e-subtree file figs))
        (techo-e2e-check "command met: the person is told why the done went again"
          (= 1 (techo-e2e-told start (file-name-nondirectory file)
                               ": Figs.s done met revision [0-9]+ on the server, edited elsewhere"))
          (seq-take techo-sync-log 6)))
      ;; 14. The same change elsewhere: taken as made.
      (techo-e2e-task-command kale "done")
      (setq mark (techo-e2e-mark))
      (techo-e2e-keyword file "Kale" "TODO" "DONE")
      (techo-e2e-wait)
      (techo-e2e-check "command met: done elsewhere too, the done's 412 read, taken as made, \
nothing more sent"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/done" 412)
                                             ("GET" "/v1/nodes/ID" 200)))
             (equal (alist-get 'status (alist-get 'props (techo-e2e-node kale))) "DONE")
             (string-prefix-p "* DONE Kale\n" (techo-e2e-subtree file kale))
             (techo-e2e-task-agreed-p file kale)
             (= 1 (techo-e2e-told start (file-name-nondirectory file)
                                  ": Kale is DONE on the server already")))
        (techo-e2e-since mark) (techo-sync-record kale))
      ;; 15. DONE here, WONTDO there, on two Tasks: the review `status'.
      (dolist (id (list sage leek)) (techo-e2e-task-command id "wontdo"))
      (setq mark (techo-e2e-mark))
      (techo-e2e-keyword file "Sage" "TODO" "DONE")
      (techo-e2e-wait)
      (techo-e2e-keyword file "Leek" "TODO" "DONE")
      (techo-e2e-wait)
      (techo-e2e-check "command met: both changed the status, each to another: a review `status' \
for each, nothing more sent, the keyword kept"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/done" 412)
                                             ("GET" "/v1/nodes/ID" 200)
                                             ("POST" "/v1/nodes/ID/done" 412)
                                             ("GET" "/v1/nodes/ID" 200)))
             (cl-every (lambda (id) (eq (plist-get (techo-sync-review-of (techo-sync-record id)) :kind)
                                        'status))
                       (list sage leek))
             (string-prefix-p "* DONE Sage\n" (techo-e2e-subtree file sage))
             (= 2 (techo-e2e-told start (file-name-nondirectory file)
                                  ": \\(Sage\\|Leek\\) is in review: .* is DONE here and WONTDO \
on the server")))
        (techo-e2e-since mark) (techo-sync-record sage))
      (setq mark (techo-e2e-mark))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min))
        (search-forward "Sage")
        (techo-sync-resolve file nil (point))
        (kill-buffer))
      (techo-e2e-wait)
      (techo-e2e-check "command met: kept, the head is read again and the done goes: the server \
has Sage DONE"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)
                                             ("POST" "/v1/nodes/ID/done" 200)))
             (equal (alist-get 'status (alist-get 'props (techo-e2e-node sage))) "DONE")
             (null (techo-sync-review-of (techo-sync-record sage)))
             (techo-e2e-task-agreed-p file sage))
        (techo-e2e-since mark) (techo-sync-record sage))
      (setq mark (techo-e2e-mark))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min))
        (search-forward "Leek")
        (techo-sync-resolve file t (point))
        (kill-buffer))
      (techo-e2e-wait)
      (techo-e2e-check "command met: taken, CANCELLED is written, the head is read again and \
nothing is sent: the server has Leek WONTDO"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
             (equal (alist-get 'status (alist-get 'props (techo-e2e-node leek))) "WONTDO")
             (string-prefix-p "* CANCELLED Leek\n" (techo-e2e-subtree file leek))
             (null (techo-sync-review-of (techo-sync-record leek)))
             (techo-e2e-task-agreed-p file leek))
        (techo-e2e-since mark) (techo-e2e-subtree file leek) (techo-sync-record leek)))
    ids))

;;;; Promotion (slice M3c8b)

(defun techo-e2e-wire-count ()
  "Return how many requests are in the proxy's own log."
  (alist-get 'count (techo-e2e-control "wire" '((since . 0)))))

(defun techo-e2e-wire-puts (since)
  "Return the PUTs in the proxy's log from entry SINCE on: (PATH STATUS)."
  (mapcar (lambda (entry) (list (aref entry 1) (aref entry 2)))
          (seq-filter (lambda (entry) (equal (aref entry 0) "PUT"))
                      (alist-get 'entries (techo-e2e-control "wire" `((since . ,since)))))))

(defun techo-e2e-promote (file title)
  "Run `techo-promote' in a buffer visiting FILE, point in the heading TITLE.
F9's question, for a capture file not enrolled yet, is answered yes.
The buffer is killed after."
  (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) t)))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward title)
      (prog1 (techo-promote (point))
        (kill-buffer)))))

(defun techo-e2e-promotion ()
  "Check promotion (M3c8b): the milestone's done-when, part two.
16. pn.org, enrolled and created, holds two TODOs, and the capture
file, inbox.org, is missing.  `techo-promote' on the first: inbox.org
is made, a Task file holding the Task with its ID; pn.org holds the
link where the TODO was; the proxy's log shows the Task's create PUT
before the Note's PUT; the other device reads both.  17. The second
TODO, its ID its own: the proxy holds its create, and the Note's PUT
waits, unsent; released, the create goes, then the Note's PUT.  Then
the two Tasks and the Note are forgotten."
  (let* ((own (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (title (concat "Call the plumber " techo-e2e-scripts))
         (note (techo-e2e-new-note "pn.org" (concat "#+title: Plumbing\nThe house.\n* TODO " title
                                                    "\nAbout the sink.\n* TODO Fix the tap\n"
                                                    ":PROPERTIES:\n:ID: " own
                                                    "\n:END:\nIt drips.\n")))
         (file (techo-e2e-file "pn.org"))
         (techo-capture-file (techo-e2e-file "inbox.org"))
         (task nil) (since nil))
    ;; 16. The done-when.
    (setq since (techo-e2e-wire-count))
    (techo-e2e-check "promotion: M-x techo-promote ends done"
      (eq (techo-e2e-promote file title) 'done))
    (techo-e2e-wait)
    (setq task (car (techo-e2e-task-ids techo-capture-file)))
    (let ((link (concat "[[id:" task "][" title "]]\n"))
          (server-task (techo-e2e-node task)) (server-note (techo-e2e-node note)))
      (techo-e2e-check "promotion: the capture file holds the Task with its ID, the Note the link"
        (and (techo-sync--task-file-p techo-capture-file)
             (equal (techo-e2e-task-ids techo-capture-file) (list task))
             (string-prefix-p (concat "* TODO " title "\n:PROPERTIES:\n:ID: " task "\n")
                              (techo-e2e-subtree techo-capture-file task))
             (string-search (concat "The house.\n" link "* TODO Fix the tap\n")
                            (techo-e2e-bytes file)))
        (techo-e2e-bytes file) (techo-e2e-bytes techo-capture-file))
      (techo-e2e-check "promotion: the proxy's log shows the Task's create PUT, then the Note's PUT"
        (equal (techo-e2e-wire-puts since)
               (list (list (concat "/v1/nodes/" task) 201) (list (concat "/v1/nodes/" note) 200)))
        (techo-e2e-wire-puts since))
      (techo-e2e-check "promotion: the other device reads the Task, and the link in the Note"
        (and (equal (list (alist-get 'kind server-task) (alist-get 'title server-task)
                          (alist-get 'body server-task)
                          (alist-get 'status (alist-get 'props server-task)))
                    (list "task" title "About the sink.\n" "TODO"))
             (string-search link (alist-get 'body server-note))
             (not (string-search "Call the plumber" (replace-regexp-in-string
                                                     (regexp-quote link) ""
                                                     (alist-get 'body server-note)))))
        server-task server-note))
    ;; 17. The Task's create held at the proxy: the Note's PUT waits.
    (setq since (techo-e2e-wire-count))
    (techo-e2e-control "hold" `((method . "PUT") (prefix . ,(concat "/v1/nodes/" own))))
    (techo-e2e-check "promotion: the second TODO promoted, its own ID kept"
      (eq (techo-e2e-promote file "Fix the tap") 'done))
    (let ((deadline (+ (float-time) 2)))
      (while (< (float-time) deadline) (accept-process-output nil 0.05)))
    (techo-e2e-check "promotion: the Task's create held at the proxy, the Note's PUT waits unsent"
      (and techo-sync--out (null (techo-e2e-wire-puts since))
           (eq (techo-sync-held (techo-sync-record note)) 'waiting)
           (equal (plist-get (techo-sync-record note) :dependency) own))
      (techo-e2e-wire-puts since) (techo-sync-record note))
    (techo-e2e-control "release")
    (techo-e2e-wait)
    (techo-e2e-check "promotion: released, the Task's create, then the Note's PUT"
      (and (equal (techo-e2e-wire-puts since)
                  (list (list (concat "/v1/nodes/" own) 201) (list (concat "/v1/nodes/" note) 200)))
           (string-search (concat "[[id:" own "][Fix the tap]]")
                          (alist-get 'body (techo-e2e-node note)))
           (equal (alist-get 'title (techo-e2e-node own)) "Fix the tap"))
      (techo-e2e-wire-puts since))
    ;; Forgotten, so the later phases meet none of them: nothing is sent.
    (let ((mark (techo-e2e-mark)))
      (with-current-buffer (find-file-noselect techo-capture-file)
        (dolist (heading (list title "Fix the tap"))
          (goto-char (point-min))
          (search-forward heading)
          (techo-sync-forget techo-capture-file nil (point)))
        (save-buffer)
        (kill-buffer))
      (techo-sync-forget file)
      (techo-e2e-wait)
      (techo-e2e-check "promotion: the Tasks and the Note forgotten; nothing sent"
        (and (null (techo-e2e-since mark))
             (cl-notany #'techo-sync-record (list note task own)))
        (techo-e2e-since mark)))))

;;;; A Task made on another device (slice M3c8c)

(defun techo-e2e-other-task (title body props)
  "As the other device, make a Task of TITLE, BODY and PROPS; return its ID."
  (let* ((id (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                  `((kind . "task") (title . ,title) (body . ,body)
                                    (content_type . "text/org") (props . ,props))
                                  (list (cons "If-None-Match" "*")))))
    (techo-e2e-check "the other device makes a Task"
      (eql (plist-get answer :status) 201)
      answer)
    id))

(defun techo-e2e-arrivals ()
  "Check Tasks made on another device (M3c8c), appended to the capture file.
18. arrivals.org, enrolled as a Task file, is `techo-capture-file'.
The other device makes Jam with a body, a deadline and DONE: a poll
appends it at the end of arrivals.org, once, its keyword DONE and its
planning line, agreed; only reads are sent.  19. Jam edited here and
saved: one PUT; the other device reads the edit.  20. The other device
makes Kale while arrivals.org has unsaved edits in a buffer: a poll
writes nothing, the buffer as it was; once it is saved, the next poll
appends Kale, once, through the buffer.  Then both are forgotten."
  (let* ((techo-capture-file (techo-e2e-write "arrivals.org" "#+title: Arrivals\n"))
         (title (concat "Jam " techo-e2e-scripts))
         (mark nil) (jam nil) (kale nil))
    (with-current-buffer (find-file-noselect techo-capture-file)
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
                ((symbol-function 'y-or-n-p) (lambda (_) nil)))
        (let ((current-prefix-arg '(4)))
          (call-interactively #'techo-sync-enrol)))
      (kill-buffer))
    (techo-e2e-wait)
    ;; 18. Made on the other device: appended once.
    (setq jam (techo-e2e-other-task title "Plum.\n" '((status . "DONE") (deadline . "2026-12-04"))))
    (setq mark (techo-e2e-mark))
    (techo-e2e-poll)
    (techo-e2e-check "arrivals: the other device's Task is appended once, DONE, its deadline, \
agreed; only reads sent"
      (and (equal (techo-e2e-task-ids techo-capture-file) (list jam))
           (equal (techo-e2e-bytes techo-capture-file)
                  (concat "#+title: Arrivals\n\n* DONE " title
                          "\nDEADLINE: <2026-12-04 Fri>\n:PROPERTIES:\n:ID: " jam
                          "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n"
                          ":END:\nPlum.\n"))
           (techo-e2e-task-agreed-p techo-capture-file jam)
           (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
      (techo-e2e-bytes techo-capture-file) (techo-e2e-since mark) (techo-sync-record jam))
    ;; 19. Edited here: the other device reads it.
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks techo-capture-file (lambda () (search-forward "Plum.")
                                             (replace-match "Plums." t t)))
    (let ((node (techo-e2e-node jam)))
      (techo-e2e-check "arrivals: edited here, one PUT; the other device reads the edit"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (list (alist-get 'body node) (alist-get 'status (alist-get 'props node)))
                    '("Plums.\n" "DONE"))
             (techo-e2e-task-agreed-p techo-capture-file jam))
        (techo-e2e-since mark) node))
    ;; 20. Made while the capture file has unsaved edits: held, then appended.
    (let ((buffer (find-file-noselect techo-capture-file)) (before nil))
      (with-current-buffer buffer
        (goto-char (point-min))
        (forward-line 1)
        (insert "A line of mine.\n"))
      (setq before (techo-e2e-bytes techo-capture-file))
      (setq kale (techo-e2e-other-task "Kale" "A bunch.\n" '((status . "TODO"))))
      (techo-e2e-poll)
      (techo-e2e-check "arrivals: made while the capture file has unsaved edits: nothing written"
        (and (equal (techo-e2e-bytes techo-capture-file) before)
             (with-current-buffer buffer
               (and (buffer-modified-p)
                    (string-prefix-p "#+title: Arrivals\nA line of mine.\n" (buffer-string))))
             (not (member kale (techo-e2e-task-ids techo-capture-file))))
        (techo-e2e-bytes techo-capture-file) (techo-sync-record kale))
      (setq mark (techo-e2e-mark))
      (with-current-buffer buffer (save-buffer))
      (techo-e2e-wait)
      (techo-e2e-poll)
      (let ((bytes (techo-e2e-bytes techo-capture-file)))
        (techo-e2e-check "arrivals: saved, the next poll appends it once, through the buffer; \
nothing sent"
          (and (equal (techo-e2e-task-ids techo-capture-file) (list jam kale))
               (string-prefix-p "#+title: Arrivals\nA line of mine.\n" bytes)
               (string-suffix-p (concat "* TODO Kale\n:PROPERTIES:\n:ID: " kale
                                        "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n"
                                        ":TECHO_CONTENT_TYPE: text/org\n:END:\nA bunch.\n")
                                bytes)
               (with-current-buffer buffer
                 (and (not (buffer-modified-p)) (equal (buffer-string) bytes)))
               (techo-e2e-task-agreed-p techo-capture-file kale)
               (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
          bytes (techo-e2e-since mark) (techo-sync-record kale)))
      (kill-buffer buffer))
    ;; Forgotten, so the later phases meet neither: nothing is sent.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect techo-capture-file)
      (dolist (heading (list title "Kale"))
        (goto-char (point-min))
        (search-forward heading)
        (techo-sync-forget techo-capture-file nil (point)))
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "arrivals: both forgotten; nothing sent"
      (and (null (techo-e2e-since mark)) (cl-notany #'techo-sync-record (list jam kale)))
      (techo-e2e-since mark))))

;;;; A Task fetched again (slice M3e9)

(defun techo-e2e-forget-heading (file title)
  "Forget the Task TITLE of FILE; save FILE, kill its buffer."
  (techo-e2e-in-tasks file (lambda ()
                             (search-forward title)
                             (techo-sync-forget file nil (point)))))

(defun techo-e2e-attach (file title)
  "Attach the heading TITLE of FILE; wait, save FILE, kill its buffer."
  (with-current-buffer (find-file-noselect file)
    (goto-char (point-min))
    (search-forward title)
    (techo-sync-attach nil (point))
    (techo-e2e-wait)
    (save-buffer)
    (kill-buffer))
  (techo-e2e-wait))

(defun techo-e2e-forget-gone (file id)
  "Forget Task ID, its heading gone from FILE, point in no heading there.
Return the choices offered: Tasks gone from FILE, by title and ID."
  (let ((offered nil))
    (cl-letf (((symbol-function 'completing-read)
               (lambda (_prompt choices &rest _)
                 (setq offered choices)
                 (seq-find (lambda (choice) (string-search id choice)) choices))))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min))
        (techo-sync-forget file nil (point))
        (kill-buffer)))
    (techo-e2e-wait)
    offered))

(defun techo-e2e-heading-restored (file title id)
  "Check a heading's restore, forget then attach (M3e9b): Task ID, TITLE, in FILE.
24. The heading, managed and at rest, is deleted and FILE saved: it is
listed missing, and nothing is sent.  Forgotten with point in no
heading, chosen by its ID; attached by its ID: one `GET' in all, the
heading appended once, as it was, its record at rest on the server's
revision.  An edit after is one PUT on that revision."
  (let ((mark (techo-e2e-mark)) (wire (techo-e2e-wire)) (sent nil) (rest nil)
        (subtree (techo-e2e-subtree file id)) (node (techo-e2e-node id)))
    (techo-e2e-in-tasks file (lambda ()
                               (search-forward (concat "* TODO " title))
                               (delete-region (match-beginning 0) (point-max))))
    (setq rest (techo-e2e-bytes file))
    (techo-e2e-check "restored: its heading deleted and saved, it is listed missing; nothing sent"
      (and subtree (null (techo-e2e-task-ids file))
           (eq (nth 3 (assoc id (techo-missing))) 'deleted)
           (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire)))
      (assoc id (techo-missing)) (techo-e2e-since mark) (techo-e2e-bytes file))
    (let ((offered (techo-e2e-forget-gone file id)))
      (techo-e2e-check "restored: forgotten with point in no heading, offered by its ID; nothing sent"
        (and (seq-find (lambda (choice) (string-search id choice)) offered)
             (null (techo-sync-record id)) (null (assoc id (techo-missing)))
             (equal (techo-e2e-bytes file) rest) (null (techo-e2e-wire-since wire)))
        offered (techo-sync-record id) (techo-e2e-wire-since wire)))
    (techo-sync-attach id)
    (techo-e2e-wait)
    (techo-e2e-check "restored: attached by its ID, one GET, 200, and no write"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
           (equal (mapcar (lambda (r) (seq-take r 3)) (techo-e2e-wire-since wire))
                  '(("GET" "/v1/nodes/ID" 200))))
      (techo-e2e-since mark) (techo-e2e-wire-since wire))
    (techo-e2e-poll)
    (let ((bytes (techo-e2e-bytes file)) (record (techo-sync-record id)))
      (techo-e2e-check "restored: the heading is appended once, as it was, the rest untouched"
        (and (string-prefix-p rest bytes) (string-suffix-p subtree bytes)
             (string-blank-p (substring bytes (length rest) (- (length subtree))))
             (equal (techo-e2e-task-ids file) (list id)))
        bytes rest subtree)
      (techo-e2e-check "restored: its record is at rest on the server's revision; only reads went"
        (and (techo-e2e-task-agreed-p file id) (null (techo-sync-review-of record))
             (null (plist-get record :missing)) (null (assoc id (techo-missing)))
             (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
             (equal (techo-e2e-node id) node)
             (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-wire-since wire)))
        record node (techo-e2e-wire-since wire)))
    (setq mark (techo-e2e-mark) wire (techo-e2e-wire) sent (length techo-e2e-sent))
    (techo-e2e-in-tasks file (lambda () (search-forward "Four.") (replace-match "Five." t t)))
    (let ((now (techo-e2e-node id)))
      (techo-e2e-check "restored: a later edit is one PUT, 200, on the revision fetched"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (mapcar (lambda (r) (seq-take r 3)) (techo-e2e-wire-since wire))
                    '(("PUT" "/v1/nodes/ID" 200)))
             (equal (mapcar (lambda (r) (nth 3 r)) (techo-e2e-sent-since sent))
                    (list (format "\"%d\"" (alist-get 'revision node))))
             (equal (alist-get 'body now) "Five.\n")
             (eql (alist-get 'revision now) (1+ (alist-get 'revision node)))
             (techo-e2e-task-agreed-p file id))
        (techo-e2e-since mark) (techo-e2e-wire-since wire) (techo-e2e-sent-since sent) now))))

(defun techo-e2e-attaches ()
  "Check a Task forgotten here and fetched again (M3e9).
21. Leek, synced from again.org, the capture file, is forgotten, then
attached: one read, the file byte for byte as it was, agreed; edited
after, one PUT.  22. Forgotten, edited, attached: in review, one read
and nothing written; kept, one PUT, which the other device reads.
23. Forgotten, its heading deleted: attached by its ID, it is appended
once, one read.  An ID the server holds no node of keeps nothing.
24. A heading's restore (M3e9b, `techo-e2e-heading-restored').  Then
it is forgotten."
  (let* ((title (concat "Leek " techo-e2e-scripts))
         (file (techo-e2e-write "again.org" (concat "#+title: Again\n* TODO " title "\nTwo.\n")))
         (techo-capture-file file)
         (mark nil) (id nil) (before nil))
    (techo-e2e-enrol-tasks file)
    (techo-e2e-in-tasks file (lambda () (techo-e2e-enrol-heading title)))
    (setq id (car (techo-e2e-task-ids file)) before (techo-e2e-bytes file))
    ;; 21. As the server has it: at rest.
    (techo-e2e-forget-heading file title)
    (techo-e2e-check "attach: forgotten first, no record and no Task in the file"
      (and id (null (techo-sync-record id)) (null (techo-e2e-task-ids file)))
      (techo-e2e-bytes file))
    (setq mark (techo-e2e-mark))
    (techo-e2e-attach file title)
    (techo-e2e-check "attach: the heading as the server has it rests; one read, the file as it was"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
           (equal (techo-e2e-bytes file) before)
           (null (plist-get (techo-sync-record id) :review))
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-since mark) (techo-e2e-bytes file) (techo-sync-record id))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda () (search-forward "Two.") (replace-match "Three." t t)))
    (techo-e2e-check "attach: a later edit lands once"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node id)) "Three.\n")
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-since mark) (techo-e2e-node id))
    ;; 22. Changed while forgotten: in review, then kept.
    (techo-e2e-forget-heading file title)
    (techo-e2e-in-tasks file (lambda () (search-forward "Three.") (replace-match "Four." t t)))
    (setq before (techo-e2e-bytes file) mark (techo-e2e-mark))
    (techo-e2e-attach file title)
    (techo-e2e-check "attach: a heading that differs is in review; one read, nothing sent or written"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
           (eq (plist-get (techo-sync-review-of (techo-sync-record id)) :kind) 'prose)
           (equal (string-replace ":TECHO_KIND: task\n" "" (techo-e2e-bytes file)) before)
           (equal (alist-get 'body (techo-e2e-node id)) "Three.\n"))
      (techo-e2e-since mark) (techo-e2e-bytes file) (techo-sync-record id))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks file (lambda ()
                               (search-forward title)
                               (techo-sync-resolve file nil (point))))
    (techo-e2e-check "attach: kept, one PUT; the other device reads the heading's text"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (equal (alist-get 'body (techo-e2e-node id)) "Four.\n")
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-since mark) (techo-e2e-node id) (techo-sync-record id))
    ;; 23. Its heading missing here: appended once.
    (setq before (techo-e2e-subtree file id))
    (techo-e2e-forget-heading file title)
    (techo-e2e-in-tasks file (lambda ()
                               (search-forward (concat "* TODO " title))
                               (delete-region (match-beginning 0) (point-max))))
    ;; The append puts a blank line before the heading.
    (setq before (concat (techo-e2e-bytes file) "\n" before) mark (techo-e2e-mark))
    (techo-sync-attach id)
    (techo-e2e-wait)
    (techo-e2e-poll)
    (techo-e2e-check "attach: missing here, it is appended once, as it was; nothing but reads"
      (and (equal (techo-e2e-bytes file) before)
           (equal (car (techo-e2e-since mark)) '("GET" "/v1/nodes/ID" 200))
           (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-since mark) (techo-e2e-bytes file) (techo-sync-record id))
    (let ((none (techo-sync-uuid (truncate (* 1000 (float-time)))))
          (bytes (techo-e2e-bytes file)))
      (setq mark (techo-e2e-mark))
      (techo-sync-attach none)
      (techo-e2e-wait)
      (techo-e2e-check "attach: an ID the server has no node of keeps nothing"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 404)))
             (null (techo-sync-record none)) (equal (techo-e2e-bytes file) bytes))
        (techo-e2e-since mark)))
    ;; 24. Its heading deleted, then forgotten and attached: a restore.
    (techo-e2e-heading-restored file title id)
    ;; Forgotten, so the later phases do not meet it.
    (setq mark (techo-e2e-mark))
    (techo-e2e-forget-heading file title)
    (techo-e2e-check "attach: forgotten; nothing sent"
      (and (null (techo-e2e-since mark)) (null (techo-sync-record id)))
      (techo-e2e-since mark))))

;;;; Contact files (slice M3d8)

(defun techo-e2e-contact-sent (bodies)
  "Return BODIES, the PUTs' JSON bodies a phase kept, each its props or `absent'."
  (mapcar (lambda (body) (if (assq 'props body) (alist-get 'props body) 'absent)) bodies))

(defun techo-e2e-edit-contact (id title props &optional body)
  "As the other device, replace Contact ID's TITLE, PROPS and BODY, if given."
  (let* ((node (techo-e2e-node id))
         (answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                  `((title . ,title) (body . ,(or body (alist-get 'body node)))
                                    (content_type . "text/org") (props . ,props))
                                  (list (cons "If-Match"
                                              (format "\"%d\"" (alist-get 'revision node)))))))
    (techo-e2e-check "the other device's write of a Contact applies"
      (eql (plist-get answer :status) 200)
      answer)))

(defun techo-e2e-contact-block (file id)
  "Return the JSON line of Contact ID's block in FILE, or nil."
  (let ((subtree (techo-e2e-subtree file id)))
    (and subtree (string-match ":TECHO_CONTACT:\n\\(.*\\)\n:END:\n" subtree)
         (match-string 1 subtree))))

(defun techo-e2e-contacts ()
  "Check Contact files (M3d8): a Contact made here, read there, edited each side.
1. contacts.org, with no drawer, is enrolled as a Contact file, and
nothing is sent.  2. Maya, enrolled at point, her block written with
an explicit default and a nested `@type', which this build stores
without (what this build does: the guide says Techo may rewrite what
you send): one create of kind contact; the other device reads her
props equal as JSON to that form; her block is as written, nothing
pending.  3. Her title changed here: one PUT, no props in it: the
server's rewrite causes no second replace.  4. The other device adds
a phone and a member this client never reads: one poll writes them
into her block, rewritten once, her prose kept, only reads sent.  5.
Her email changed here: one PUT, her props whole, the other device's
members kept.  (A member the guide does not list is a 400 there, so
no `x-' member can make the round trip: checked.)  6. Both change her
props: the review `contact'; resolved keeping the file, one PUT; then
again, taking the server's, nothing sent.  7. Her heading killed: the
missing list lists her deleted; put back, she syncs.  Then she is
forgotten, and the file."
  (let* ((title (concat "Maya Chen " techo-e2e-scripts))
         (file (techo-e2e-write "contacts.org"
                                (concat "#+title: People\n* " title "\nMet at the fair.\n")))
         (mark (techo-e2e-mark)) (id nil) (bodies nil)
         (keep (lambda (request &rest _)
                 (when (and (equal (plist-get request :method) "PUT")
                            (string-search "/v1/nodes/" (plist-get request :url))
                            (not (string-search "/links/" (plist-get request :url))))
                   (push (json-parse-string (decode-coding-string (plist-get request :body) 'utf-8)
                                            :object-type 'alist)
                         bodies)))))
    (advice-add 'techo-sync--send :before keep)
    (unwind-protect
        (progn
          ;; 1. A Contact file.
          (with-current-buffer (find-file-noselect file)
            (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "contacts")))
              (let ((current-prefix-arg '(4)))
                (call-interactively #'techo-sync-enrol)))
            (kill-buffer))
          (techo-e2e-wait)
          (techo-e2e-check "contacts: a Contact file is enrolled, no drawer, nothing sent"
            (and (techo-sync--contact-file-p file) (null (techo-e2e-since mark))
                 (string-prefix-p "#+title: People\n* Maya" (techo-e2e-bytes file)))
            (techo-e2e-bytes file) (techo-e2e-since mark))
          ;; 2. Maya made, her block in a form this build stores otherwise.
          (setq mark (techo-e2e-mark) bodies nil)
          (techo-e2e-in-tasks
           file (lambda ()
                  (techo-e2e-enrol-heading "Maya")
                  (goto-char (point-min))
                  (search-forward ":TECHO_CONTACT:\n{}")
                  (replace-match (concat ":TECHO_CONTACT:\n{\"kind\":\"individual\",\"emails\":"
                                         "{\"e1\":{\"@type\":\"EmailAddress\","
                                         "\"address\":\"maya@example.com\"}}}")
                                 t t)))
          (setq id (car (techo-e2e-task-ids file)))
          (let ((node (techo-e2e-node id)) (record (techo-sync-record id))
                (stored '((emails (e1 (address . "maya@example.com"))))))
            (techo-e2e-check "contacts: Maya is made once, of kind contact, her title the heading"
              (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 201)))
                   (equal (list (alist-get 'kind node) (alist-get 'title node) (alist-get 'body node))
                          (list "contact" title "Met at the fair.\n")))
              (techo-e2e-since mark) node)
            (techo-e2e-check "contacts: the other device reads her props as this build stores them, \
no default, no @type (what this build does)"
              (techo-note--json-equal (alist-get 'props node) stored)
              (alist-get 'props node))
            (techo-e2e-check "contacts: her block as she wrote it, acknowledged, nothing pending"
              (and (string-search "{\"kind\":\"individual\"" (techo-e2e-contact-block file id))
                   (techo-note--json-equal (cdr (plist-get record :props-ack)) stored)
                   (techo-e2e-task-agreed-p file id))
              (techo-e2e-contact-block file id) record))
          ;; 3. Her title here: no props, one PUT.
          (setq mark (techo-e2e-mark) bodies nil)
          (techo-e2e-in-tasks file (lambda () (search-forward "* Maya Chen")
                                     (replace-match "* Maya L. Chen" t t)))
          (techo-e2e-check "contacts: her title changed here is one PUT with no props: the \
server's rewrite causes no second replace"
            (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                 (equal (techo-e2e-contact-sent bodies) '(absent))
                 (string-prefix-p "Maya L. Chen" (alist-get 'title (techo-e2e-node id)))
                 (techo-e2e-task-agreed-p file id))
            (techo-e2e-since mark) bodies)
          ;; 4. A phone and a member never read here, added there.
          (let* ((prose (string-match "\nMet at the fair.\n\\'" (techo-e2e-subtree file id)))
                 (theirs `((emails (e1 (address . "maya@example.com")))
                           (phones (p1 (number . "+1 555 0100") (features (mobile . t))
                                       (label . "cell")))
                           (speakToAs (pronouns (k1 (pronouns . "she/her")))))))
            (techo-e2e-edit-contact id (alist-get 'title (techo-e2e-node id)) theirs)
            (setq mark (techo-e2e-mark))
            (techo-e2e-poll)
            (techo-e2e-check "contacts: their phone written into her block, once, on one line, her \
prose kept; only reads sent"
              (and prose (techo-note--json-equal
                          (json-parse-string (techo-e2e-contact-block file id) :object-type 'alist
                                             :false-object :false)
                          theirs)
                   (string-suffix-p ":END:\nMet at the fair.\n" (techo-e2e-subtree file id))
                   (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
                   (techo-e2e-task-agreed-p file id))
              (techo-e2e-subtree file id) (techo-e2e-since mark)))
          ;; 5. Her email here: her props whole.
          (setq mark (techo-e2e-mark) bodies nil)
          (techo-e2e-in-tasks file (lambda () (search-forward "maya@example.com")
                                     (replace-match "maya@home.example" t t)))
          (let ((props (alist-get 'props (techo-e2e-node id))))
            (techo-e2e-check "contacts: her email changed here goes whole, the members of the other \
device's kept"
              (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                   (equal (alist-get 'address (alist-get 'e1 (alist-get 'emails props)))
                          "maya@home.example")
                   (equal (alist-get 'label (alist-get 'p1 (alist-get 'phones props))) "cell")
                   (alist-get 'speakToAs props)
                   (not (eq (car (techo-e2e-contact-sent bodies)) 'absent)))
              props bodies))
          (let ((answer (techo-e2e-other
                         "PUT" (concat "/v1/nodes/" id)
                         `((title . "x") (body . "") (content_type . "text/org")
                           (props . ((x-later . "y"))))
                         (list (cons "If-Match" (format "\"%d\"" (alist-get 'revision
                                                                             (techo-e2e-node id))))))))
            (techo-e2e-check "contacts: a member the guide does not list is a 400 (the guide)"
              (eql (plist-get answer :status) 400)
              answer))
          ;; 6. Both change her props: a review, kept; then again, taken.
          (dolist (theirs '(nil t))
            (let* ((node (techo-e2e-node id))
                   (props (alist-get 'props node))
                   (there (if theirs "maya@work2.example" "maya@work.example"))
                   (here (if theirs "maya@here2.example" "maya@here.example")))
              (techo-e2e-edit-contact id (alist-get 'title node)
                                      (cons `(emails (e1 (address . ,there)))
                                            (assq-delete-all 'emails (copy-alist props))))
              (techo-e2e-in-tasks file (lambda () (re-search-forward "maya@[a-z0-9.]+")
                                         (replace-match here t t)))
              (techo-e2e-wait)
              (techo-e2e-check "contacts: both changed her props: the review contact, nothing \
written"
                (and (eq (plist-get (techo-sync-review-of (techo-sync-record id)) :kind) 'contact)
                     (string-search here (techo-e2e-contact-block file id)))
                (techo-sync-record id) (techo-e2e-contact-block file id))
              (setq mark (techo-e2e-mark) bodies nil)
              (with-current-buffer (find-file-noselect file)
                (goto-char (point-min))
                (search-forward "Maya")
                (techo-sync-resolve file theirs (point))
                (kill-buffer))
              (techo-e2e-wait)
              (techo-e2e-check (if theirs "contacts: C-u resolve takes their props into her block, \
nothing sent"
                                 "contacts: resolve keeps her block, one PUT, her props whole")
                (and (null (techo-sync-review-of (techo-sync-record id)))
                     (techo-e2e-task-agreed-p file id)
                     (if theirs
                         (and (null (techo-e2e-since mark))
                              (string-search there (techo-e2e-contact-block file id)))
                       (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
                            (equal (alist-get 'address (alist-get 'e1 (alist-get 'emails
                                                                                (alist-get 'props (techo-e2e-node id)))))
                                   here))))
                (techo-e2e-since mark) (techo-e2e-contact-block file id))))
          ;; 7. Her heading killed: listed; put back.
          (let ((bytes (techo-e2e-bytes file)))
            (setq mark (techo-e2e-mark))
            (techo-e2e-in-tasks file (lambda () (delete-region (point-min) (point-max))
                                       (insert "#+title: People\n")))
            (techo-e2e-check "contacts: her heading killed, she is missing, deleted; nothing sent"
              (and (null (techo-e2e-since mark)) (eq (nth 3 (assoc id (techo-missing))) 'deleted))
              (techo-e2e-since mark) (assoc id (techo-missing)))
            (techo-e2e-in-tasks file (lambda () (delete-region (point-min) (point-max))
                                       (insert bytes)))
            (techo-e2e-check "contacts: put back, she leaves the missing list, agreed; nothing sent"
              (and (null (techo-e2e-since mark)) (null (assoc id (techo-missing)))
                   (techo-e2e-task-agreed-p file id))
              (techo-e2e-since mark) (assoc id (techo-missing)))))
      (advice-remove 'techo-sync--send keep))
    ;; Forgotten, she and the file, so the later phases meet neither.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min))
      (search-forward "Maya")
      (techo-sync-forget file nil (point))
      (save-buffer)
      (goto-char (point-min))
      (techo-sync-forget file nil (point))
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "contacts: she and her file forgotten; nothing sent"
      (and (null (techo-e2e-since mark)) (null (techo-sync-record id))
           (not (techo-sync--contact-file-p file)))
      (techo-e2e-since mark))))

;;;; Contacts made elsewhere (slice M3d8b)

(defun techo-e2e-other-contact (title props)
  "As the other device, make a Contact of TITLE and PROPS; return its ID."
  (let* ((id (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                  `((kind . "contact") (title . ,title) (body . "")
                                    (content_type . "text/org") (props . ,props))
                                  (list (cons "If-None-Match" "*")))))
    (techo-e2e-check "the other device makes a Contact"
      (eql (plist-get answer :status) 201)
      answer)
    id))

(defun techo-e2e-contact-arrivals ()
  "Check Contacts made on another device (M3d8b), appended to the contacts file.
1. people.org, enrolled as a Contact file, is `techo-contacts-file',
and `techo-capture-file' is not set.  The other device makes Ada, her
props holding members this client never reads (a phone's features and
label, her pronouns): a poll appends her to people.org, once, a
Contact heading with no keyword, her block the props as the server
holds them, agreed, no props acknowledgment; only reads are sent.
The file then holds exactly three Contacts, each ID once: Ada; the
limits phase's Contact, made there and waiting since; and Maya, whom
the contacts phase forgot with her file before the feed showed the
other device's last change of her.  2.  Her email changed here and
saved: one PUT; the other device reads the edit, the members never
read here intact.  Then each Contact the file
took is forgotten, and the file: nothing is sent."
  (let* ((techo-contacts-file (techo-e2e-write "people.org" "#+title: People\n"))
         (techo-capture-file nil)
         (title (concat "Ada Lovelace " techo-e2e-scripts))
         (theirs '((emails (e1 (address . "ada@example.com")))
                   (phones (p1 (number . "+1 555 0142") (features (mobile . t)) (label . "cell")))
                   (speakToAs (pronouns (k1 (pronouns . "she/her"))))))
         (mark nil) (ada nil))
    (with-current-buffer (find-file-noselect techo-contacts-file)
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "contacts")))
        (let ((current-prefix-arg '(4)))
          (call-interactively #'techo-sync-enrol)))
      (kill-buffer))
    (techo-e2e-wait)
    ;; 1. Made on the other device: appended once.
    (setq ada (techo-e2e-other-contact title theirs))
    (setq mark (techo-e2e-mark))
    (techo-e2e-poll)
    (let* ((subtree (techo-e2e-subtree techo-contacts-file ada))
           (block (techo-e2e-contact-block techo-contacts-file ada))
           (ids (techo-e2e-task-ids techo-contacts-file))
           (titles (let ((bytes (techo-e2e-bytes techo-contacts-file)) (at 0) (found nil))
                     (while (string-match "^\\* \\(.*\\)$" bytes at)
                       (push (match-string 1 bytes) found)
                       (setq at (match-end 0)))
                     (sort found #'string<))))
      (techo-e2e-check "contact arrivals: the other device's Contact is appended once, her block \
its props whole, the members never read here among them, agreed; only reads sent"
        (and (= 1 (cl-count ada ids :test #'equal))
             (string-prefix-p (concat "* " title "\n:PROPERTIES:\n:ID: " ada "\n:TECHO_KIND: contact\n")
                              subtree)
             block
             (techo-note--json-equal (json-parse-string block :object-type 'alist :null-object :null
                                                        :false-object :false)
                                     (alist-get 'props (techo-e2e-node ada)))
             (techo-e2e-task-agreed-p techo-contacts-file ada)
             (null (plist-get (techo-sync-record ada) :props-ack))
             ;; No Contact waits, and the file holds exactly these, each ID
             ;; once: Ada; the limits phase's Contact, titled Ada, waiting
             ;; since; and Maya, the contacts phase's.  Maya comes back by
             ;; M3c8c's rule: forgotten with her file, her ID stands in no
             ;; enrolled file, and the other device's last change of her,
             ;; made before the forget, reached this device's feed after it.
             (cl-notany (lambda (entry) (equal (plist-get entry :kind) "contact"))
                        (techo-sync-field :arrivals))
             (equal ids (seq-uniq ids))
             (equal titles (sort (list "Ada" title (concat "Maya L. Chen " techo-e2e-scripts))
                                 #'string<))
             (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
        (techo-e2e-bytes techo-contacts-file) titles (techo-e2e-since mark) (techo-sync-record ada)
        (techo-sync-field :arrivals)))
    ;; 2. Edited here: the other device reads it.
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks techo-contacts-file (lambda () (search-forward "ada@example.com")
                                              (replace-match "ada@home.example" t t)))
    (let* ((node (techo-e2e-node ada)) (props (alist-get 'props node))
           (phone (alist-get 'p1 (alist-get 'phones props))))
      (techo-e2e-check "contact arrivals: her email changed here, one PUT; the other device reads \
it, the members never read here intact"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (alist-get 'address (alist-get 'e1 (alist-get 'emails props))) "ada@home.example")
             (equal (alist-get 'label phone) "cell")
             (eq (alist-get 'mobile (alist-get 'features phone)) t)
             (equal (alist-get 'pronouns (alist-get 'k1 (alist-get 'pronouns (alist-get 'speakToAs props))))
                    "she/her")
             (techo-e2e-task-agreed-p techo-contacts-file ada))
        (techo-e2e-since mark) node))
    ;; Forgotten, each Contact the file took and the file, so the later
    ;; phases meet none: nothing is sent.
    (setq mark (techo-e2e-mark))
    (with-current-buffer (find-file-noselect techo-contacts-file)
      (dolist (id (techo-e2e-task-ids techo-contacts-file))
        (goto-char (point-min))
        (search-forward (concat ":ID: " id))
        (techo-sync-forget techo-contacts-file nil (point)))
      (save-buffer)
      (goto-char (point-min))
      (techo-sync-forget techo-contacts-file nil (point))
      (kill-buffer))
    (techo-e2e-wait)
    (techo-e2e-check "contact arrivals: each forgotten, and the file; nothing sent"
      (and (null (techo-e2e-since mark)) (null (techo-sync-record ada))
           (not (techo-sync--contact-file-p techo-contacts-file)))
      (techo-e2e-since mark))))

;;;; Link steps in the shell (slice M3d4)

(defun techo-e2e-links-of (id)
  "Return node ID's links out as the other device lists them, sorted.
Each (TYPE . TARGET)."
  (sort (mapcar (lambda (item) (cons (alist-get 'type item) (alist-get 'id (alist-get 'node item))))
                (append (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" (concat "/v1/nodes/" id "/links"))))
                        nil))
        (lambda (a b) (string< (format "%s" a) (format "%s" b)))))

(defun techo-e2e-other-note (title)
  "As the other device, make a Note of TITLE, never held here; return its ID."
  (let ((id (techo-sync-uuid (truncate (* 1000 (float-time))))))
    (techo-e2e-check (concat "the other device makes " title)
      (eql 201 (nth 1 (techo-e2e-raw-create title `((kind . "note") (title . ,title) (body . "")
                                                    (content_type . "text/org"))
                                            id))))
    id))

(defun techo-e2e-link-lines (file lines)
  "Make FILE's drawer hold LINES, each (PROPERTY . VALUE), VALUE nil for none.
Then save it, kill its buffer, and wait."
  (with-current-buffer (find-file-noselect file)
    (dolist (line lines) (techo-e2e-set-property (car line) (cdr line)))
    (save-buffer)
    (kill-buffer))
  (techo-e2e-wait))

(defun techo-e2e-links-sent (count)
  "Return the link requests sent since COUNT of `techo-e2e-sent', oldest first.
Each (METHOD MARK RID IF), IF its `If-Match' or nil."
  (mapcar (lambda (s) (list (nth 1 s) (nth 3 s) (nth 5 s) (nth 7 s)))
          (seq-filter (lambda (s) (string-search "/links/" (nth 2 s)))
                      (reverse (seq-take techo-e2e-sent (- (length techo-e2e-sent) count))))))

(defun techo-e2e-sorted-links (links)
  "Return LINKS, each (TYPE . ID), sorted by type then ID."
  (sort (copy-sequence links) (lambda (x y) (string< (format "%s" x) (format "%s" y)))))

(defun techo-e2e-server-links (id)
  "Return node ID's links out as the other device lists them, every page.
Each (TYPE . TARGET), sorted; nil for a node the server answers 404."
  (let ((links nil) (after nil) (more t))
    (while more
      (let* ((answer (techo-e2e-other "GET" (concat "/v1/nodes/" id "/links?limit=100"
                                                    (if after (concat "&after=" after) ""))))
             (json (techo-http-json answer)))
        (if (not (eql (plist-get answer :status) 200))
            (setq more nil)
          (dolist (item (append (alist-get 'items json) nil))
            (push (cons (alist-get 'type item) (alist-get 'id (alist-get 'node item))) links))
          (setq after (let ((next (alist-get 'next json))) (and (stringp next) next))
                more after))))
    (techo-e2e-sorted-links links)))

(defun techo-e2e-edges-agree (ids)
  "Return the nodes among IDS whose links out the store and the server differ on.
Each (ID SERVER STORE): the other device's list of ID's links, every
type and every page, a 404 as none (`techo-e2e-server-links'), against
`techo-store-links-out' (slice M3d5)."
  (delq nil (mapcar (lambda (id)
                      (let ((server (techo-e2e-server-links id))
                            (store (techo-e2e-sorted-links (techo-store-links-out techo-sync--store id))))
                        (unless (equal server store) (list id server store))))
                    ids)))

(defun techo-e2e-other-link (method source type target)
  "As the other device, METHOD, PUT or DELETE, SOURCE's link of TYPE to TARGET.
Return the status."
  (plist-get (techo-e2e-other method (format "/v1/nodes/%s/links/%s/%s" source type target)) :status))

(defun techo-e2e-live-since (mark)
  "Return the shell's requests since MARK but the replay's, as `techo-e2e-since'.
The replay (slice M3d5) reads the feed from its start after a start
again, a page at a time, once nothing else is due."
  (mapcar #'cdr (seq-remove (lambda (entry) (equal (car entry) "replay"))
                            (techo-e2e-labelled-since mark))))

(defun techo-e2e-view-rows (view part)
  "Return VIEW's rows in PART, as `techo-links' gives them: (TYPE ID STATE HELD)."
  (mapcar (lambda (row) (list (plist-get row :type) (plist-get row :id) (plist-get row :state)
                              (plist-get row :held)))
          (plist-get view part)))

(defun techo-e2e-links-view (file a b c)
  "`techo-links' on FILE, node A's: the done-when's \"there to here\" (slice M3d6).
B blocks A, a link the other device made; A's mention of C, held
nowhere here, was removed there, and its line stays.  B's body is
given an Org `id:' link to A, its ID in upper case, and saved.  The
view shows B's link in, the related link to B made, the mention
removed elsewhere and still listed, and B as linked from its text;
neither the shell's log nor the proxy's shows a request for it.  RET
on B's line visits lb.org."
  (let ((bfile (techo-e2e-file "lb.org")))
    (with-current-buffer (find-file-noselect bfile)
      (goto-char (point-max))
      (insert (format "See [[id:%s][Linked]].\n" (upcase a)))
      (save-buffer)
      (kill-buffer))
    (techo-e2e-wait)
    (let* ((mark (techo-e2e-mark)) (wire (techo-e2e-wire))
           (view (save-window-excursion (save-current-buffer (techo-links file nil t)))))
      (unwind-protect
          (progn
            (techo-e2e-check "view: la.org's links in show lb.org's blocks link, made there"
              (equal (techo-e2e-view-rows view :in) (list (list "blocks" b nil t)))
              view)
            (techo-e2e-check "view: la.org's links out: lb.org made; C's mention removed there, \
still listed"
              (equal (techo-e2e-view-rows view :out) (list (list "mentions" c 'removed nil)
                                                           (list "related" b 'made t)))
              view)
            (techo-e2e-check "view: lb.org's body links to la.org: la.org is linked from its text"
              (equal (techo-e2e-view-rows view :text) (list (list nil b nil t)))
              view)
            (techo-e2e-check "view: no request is made for it, in the shell's log or the proxy's"
              (and (null (techo-e2e-since mark)) (null (techo-e2e-wire-since wire)))
              (techo-e2e-since mark) (techo-e2e-wire-since wire))
            (with-current-buffer techo-links-buffer
              (goto-char (point-min))
              (search-forward "Linked from the text of")
              (forward-line 1)
              (save-window-excursion
                (save-current-buffer
                  (techo-links-visit)
                  (techo-e2e-check "view: RET on lb.org's line visits lb.org"
                    (equal (buffer-file-name) (file-truename bfile))
                    (buffer-file-name))
                  (kill-buffer)))))
        (kill-buffer techo-links-buffer)))))

(defun techo-e2e-link-save (file line request server ids name)
  "Save FILE with LINE in its drawer; check the one link request it sends.
LINE is (PROPERTY . VALUE), VALUE nil to take it out.  REQUEST is the
request, (METHOD PATH STATUS), in the shell's log and the proxy's;
SERVER the links out the server lists after for the first of IDS.
Once a poll has read the feed, the store agrees with the server on
each of IDS, and nothing more is sent.  NAME names the checks."
  (let ((mark (techo-e2e-mark)) (wire (techo-e2e-wire)))
    (techo-e2e-link-lines file (list line))
    (techo-e2e-check (concat "links: " name ", one request")
      (and (equal (techo-e2e-since mark) (list request))
           (equal (mapcar (lambda (r) (seq-take r 3)) (techo-e2e-wire-since wire)) (list request)))
      (techo-e2e-since mark) (techo-e2e-wire-since wire))
    (techo-e2e-check (concat "links: " name ", the server's links route agrees")
      (equal (techo-e2e-server-links (car ids)) server)
      (techo-e2e-server-links (car ids)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-poll)
    (techo-e2e-check (concat "links: " name ", the next poll sends nothing, the store agrees")
      (and (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
           (null (techo-e2e-edges-agree ids)))
      (techo-e2e-since mark) (techo-e2e-edges-agree ids))))

(defun techo-e2e-links-by-hand (file a b c)
  "Links of FILE, node A's, made and taken out here, one a save (M3e9b).
A TECHO_BLOCKS line naming B is one PUT, 201; taken out, one DELETE,
204.  A TECHO_MENTIONS line naming C the same: a link the server
holds, taken out here.  The server's links route agrees each time."
  (dolist (link (list (list "TECHO_BLOCKS" "blocks" b) (list "TECHO_MENTIONS" "mentions" c)))
    (pcase-let ((`(,property ,type ,target) link))
      (let ((path (format "/v1/nodes/ID/links/%s/ID" type)))
        (techo-e2e-link-save file (cons property (format "[\"%s\"]" target))
                             (list "PUT" path 201) (list (cons type target)) (list a b c)
                             (concat "a " property " line added here"))
        (techo-e2e-link-save file (list property) (list "DELETE" path 204) nil (list a b c)
                             (concat "the " property " line taken out here"))))))

(defun techo-e2e-links ()
  "Links made and removed here, and one held for the trash (slice M3d4).
la.org lists lb.org, held here, in TECHO_RELATED, and a Note the other
device made, never held here, in TECHO_MENTIONS: one save, two PUTs,
each 201, and no replace; each carries its request ID and the mark
synced to, no `If-Match'; the other device's `GET .../links' lists
both.  Both lines taken out: two DELETEs, each 204, and the list is
empty.  A blocks link and a mention made and taken out, one a save
\(`techo-e2e-links-by-hand').
Then a Note the other device made and put in its trash:
listed, its PUT is refused 409 and held, the person told; nothing
more goes for it; untrashed there, `techo-sync-retry' sends it, and
the other device's list shows it.  Then la.org and lb.org are
forgotten."
  (let* ((start (float-time))
         (a (techo-e2e-new-note "la.org" (techo-e2e-plain-text "Linked")))
         (b (techo-e2e-new-note "lb.org" (techo-e2e-plain-text "Related")))
         (c (techo-e2e-other-note (concat "Mentioned " techo-e2e-scripts)))
         (file (techo-e2e-file "la.org"))
         (mark (techo-e2e-mark)) (sent (length techo-e2e-sent)))
    (techo-e2e-link-lines file `(("TECHO_RELATED" . ,(format "[\"%s\"]" b))
                                 ("TECHO_MENTIONS" . ,(format "[\"%s\"]" c))))
    (techo-e2e-check "links: A related B and mentioning C, held nowhere here, is two PUTs, no replace"
      (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID/links/mentions/ID" 201)
                                      ("PUT" "/v1/nodes/ID/links/related/ID" 201)))
      (techo-e2e-since mark))
    (let ((links (techo-e2e-links-sent sent)) (synced (techo-e2e-sync :synced)))
      (techo-e2e-check "links: each PUT carries its own request ID and the mark synced to, no If-Match"
        (and (= 2 (length links))
             (cl-every (lambda (l) (and (equal (nth 1 l) synced) (stringp (nth 2 l)) (null (nth 3 l))))
                       links)
             (not (equal (nth 2 (car links)) (nth 2 (cadr links)))))
        links synced))
    (techo-e2e-check "links: the other device lists both"
      (equal (techo-e2e-links-of a) (sort (list (cons "mentions" c) (cons "related" b))
                                          (lambda (x y) (string< (format "%s" x) (format "%s" y)))))
      (techo-e2e-links-of a))
    ;; Slice M3d5: links from the feed, each way.
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "edges: the feed's items of the two links made here are in the store, one page read"
      (and (equal (techo-e2e-sorted-links (techo-store-links-out techo-sync--store a))
                  (techo-e2e-sorted-links (list (cons "mentions" c) (cons "related" b))))
           (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200))))
      (techo-store-links-out techo-sync--store a) (techo-e2e-since mark))
    (techo-e2e-check "edges: the other device links lb.org to la.org, and removes la.org's mention of C"
      (equal (list (techo-e2e-other-link "PUT" b "blocks" a) (techo-e2e-other-link "DELETE" a "mentions" c))
             '(201 204)))
    (let ((bytes (techo-e2e-bytes file)) (sent (length techo-e2e-sent)))
      (setq mark (techo-e2e-mark))
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "edges: a link made there into la.org is in the store; the mention removed there is not"
        (and (equal (techo-store-links-in techo-sync--store a) (list (cons "blocks" b)))
             (equal (techo-store-links-out techo-sync--store a) (list (cons "related" b))))
        (techo-store-links-in techo-sync--store a) (techo-store-links-out techo-sync--store a))
      (techo-e2e-check "edges: a link made here and removed there is not made again: its wish dropped, the \
file's line kept, nothing sent but the page"
        (and (null (plist-get (techo-sync--edge-of (techo-sync-record a) 'mentions c) :want))
             (equal (techo-e2e-bytes file) bytes)
             (null (techo-e2e-links-sent sent))
             (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200)))
             (null (techo-sync-behind file)))
        (techo-sync--edge-of (techo-sync-record a) 'mentions c) (techo-e2e-since mark)))
    ;; Slice M3d6: the view shows them, there to here.
    (techo-e2e-links-view file a b c)
    (setq mark (techo-e2e-mark))
    (techo-e2e-link-lines file '(("TECHO_RELATED") ("TECHO_MENTIONS")))
    (techo-e2e-check "links: both lines taken out, one DELETE, 204: the mention is gone already"
      (equal (techo-e2e-since mark) '(("DELETE" "/v1/nodes/ID/links/related/ID" 204)))
      (techo-e2e-since mark))
    (techo-e2e-check "links: the other device sees them gone"
      (null (techo-e2e-links-of a))
      (techo-e2e-links-of a))
    (techo-e2e-check "edges: the other device removes its link into la.org"
      (eql 204 (techo-e2e-other-link "DELETE" b "blocks" a)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "edges: a link removed there, into la.org, is gone from the store; the store agrees \
with the server"
      (and (null (techo-store-links-in techo-sync--store a))
           (null (techo-e2e-edges-agree (list a b c))))
      (techo-store-links-in techo-sync--store a) (techo-e2e-edges-agree (list a b c)))
    (techo-e2e-links-by-hand file a b c)
    (let ((trashed (techo-e2e-other-note (concat "Trashed " techo-e2e-scripts))))
      (techo-e2e-check "links: the other device trashes the target" (eql 200 (techo-e2e-put-away
                                                                               trashed "trash")))
      (setq mark (techo-e2e-mark))
      (techo-e2e-link-lines file `(("TECHO_RELATED" . ,(format "[\"%s\"]" trashed))))
      (techo-e2e-check "links: a link to a node in the trash there is refused, 409, held and told"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID/links/related/ID" 409)))
             (= 1 (techo-e2e-told start "la.org" "'s related link to [0-9a-f-]+ was not made: the \
server refused it (409 wrong_state)"))
             (string-search "409 wrong_state" (techo-sync-behind file)))
        (techo-e2e-since mark) (techo-sync-behind file))
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "links: nothing more goes for it while it is held"
        (equal (seq-filter (lambda (r) (string-search "/links/" (nth 1 r))) (techo-e2e-since mark))
               '(("PUT" "/v1/nodes/ID/links/related/ID" 409)))
        (techo-e2e-since mark))
      (techo-e2e-check "links: the other device untrashes the target"
        (eql 200 (techo-e2e-put-away trashed "untrash")))
      (setq mark (techo-e2e-mark))
      (techo-sync-retry file)
      (techo-e2e-wait)
      (techo-e2e-check "links: a retry sends it, 201, and the other device lists it"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID/links/related/ID" 201)))
             (equal (techo-e2e-links-of a) (list (cons "related" trashed)))
             (null (techo-sync-behind file)))
        (techo-e2e-since mark) (techo-e2e-links-of a))
      ;; Slice M3d5: a purge there drops its edges here.
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "edges: the link to the node untrashed there is in the store"
        (equal (techo-store-links-out techo-sync--store a) (list (cons "related" trashed)))
        (techo-store-links-out techo-sync--store a))
      (techo-e2e-check "edges: the other device trashes the target and deletes it"
        (equal (list (techo-e2e-put-away trashed "trash") (techo-e2e-put-away trashed "delete"))
               '(200 204)))
      (setq mark (techo-e2e-mark))
      (techo-sync-poll)
      (techo-e2e-wait)
      (techo-e2e-check "edges: a node deleted there takes every link to it from the store, for good; \
la.org's link to it is moot, and nothing is sent"
        (and (null (techo-store-links-out techo-sync--store a))
             (techo-store-purged-p techo-sync--store trashed)
             (eq (plist-get (techo-sync--edge-of (techo-sync-record a) 'related trashed) :phase) 'moot)
             (equal (techo-e2e-since mark) '(("GET" "/v1/changes" 200))))
        (techo-store-links-out techo-sync--store a) (techo-e2e-since mark)
        (techo-sync--edge-of (techo-sync-record a) 'related trashed)))
    ;; Forgotten, as the phases before leave their Notes: a later phase
    ;; counts the Notes at rest a start again reads.
    (techo-sync-forget file)
    (techo-sync-forget (techo-e2e-file "lb.org"))))

;;;; A move's 412 (slice M3b4b)

(defun techo-e2e-refile (file parent)
  "Save FILE with its TECHO_PARENT naming PARENT, nothing else of it changed."
  (let* ((text (techo-e2e-bytes file))
         (line (concat ":TECHO_PARENT: [[id:" parent "][Winter edition]]\n"))
         (new (if (string-match "^:TECHO_PARENT: .*\n" text)
                  (replace-match line t t text)
                (replace-regexp-in-string "^:TECHO_CONTENT_TYPE:"
                                          (concat line ":TECHO_CONTENT_TYPE:") text t t))))
    (techo-e2e-write (file-name-nondirectory file) new)
    (techo-sync-saved file)))

(defun techo-e2e-moved-there (id parent)
  "As the other device, move node ID under PARENT at its revision; return status."
  (plist-get (techo-e2e-other "POST" (concat "/v1/nodes/" id "/move") `((parent . ,parent))
                              (list (cons "If-Match"
                                          (format "\"%d\"" (alist-get 'revision (techo-e2e-node id))))))
             :status))

(defun techo-e2e-move-met ()
  "A move's 412, read and decided at once (slice M3b4b).
xp.org, xq.org and xw.org, Projects, and xn.org, a Note at the top
level, made here.  1. The other device edits xn.org; filed under xp.org
here, the move meets a 412: the head is read at once, its edit merged
into the file, and the move goes again on its revision, with a new
request ID; both devices agree, the edit kept.  2. The other device
moves xn.org under xq.org; filed under xw.org here, only its line
changed, the move meets a 412 and the head is under a third parent: a
review `parent', nothing more sent.  Kept, the head is read again and
the move goes: the server has it under xw.org.  3. The other device
moves it under xp.org; filed under xq.org here, the review again;
taking the server's parent writes xp.org into the file, the head is
read again, and nothing more is sent.  Then the files are forgotten."
  (let* ((start (float-time)) (stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (qid (techo-sync-uuid (1+ stamp)))
         (wid (techo-sync-uuid (+ 2 stamp))) (nid (techo-sync-uuid (+ 3 stamp)))
         (pfile (techo-e2e-write "xp.org" (techo-e2e-folder-text pid "project" "Met here")))
         (qfile (techo-e2e-write "xq.org" (techo-e2e-folder-text qid "project" "Met there")))
         (wfile (techo-e2e-write "xw.org" (techo-e2e-folder-text wid "project" "Met elsewhere")))
         (nfile (techo-e2e-write "xn.org" (concat ":PROPERTIES:\n:ID: " nid "\n:TECHO_KIND: note\n"
                                                  ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                                  (techo-e2e-plain-text "Moving"))))
         (theirs (concat "* body " techo-e2e-scripts "\n* edited there\n"))
         (mark nil) (sent nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (dolist (file (list pfile qfile wfile nfile)) (techo-e2e-enrol file))
    (techo-e2e-wait)
    ;; 1. Edited on the other device: the move's 412, read, merged, sent again.
    (techo-e2e-edit nid (concat "Moving " techo-e2e-scripts) theirs)
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-e2e-moved-to nfile nid pid)
    (techo-e2e-wait)
    (let ((posts (techo-e2e-posts-since sent)) (node (techo-e2e-node nid)))
      (techo-e2e-check "move met: the move meets a 412, the head is read at once, and the move \
goes again on it with a new ID; nothing stops"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 412)
                                             ("GET" "/v1/nodes/ID" 200)
                                             ("POST" "/v1/nodes/ID/move" 200)))
             (= 2 (length posts)) (not (equal (nth 5 (car posts)) (nth 5 (cadr posts))))
             (null (plist-get (techo-sync-record nid) :stopped)))
        (techo-e2e-since mark) posts (techo-sync-record nid))
      (techo-e2e-check "move met: both devices agree, the other device's edit kept, under xp.org"
        (and (equal (alist-get 'parent node) pid) (equal (alist-get 'body node) theirs)
             (equal (techo-e2e-file-parent nfile) pid)
             (string-suffix-p theirs (techo-e2e-bytes nfile))
             (techo-e2e-agreed-p nfile nid))
        node (techo-e2e-bytes nfile) (techo-sync-record nid))
      (techo-e2e-check "move met: the person is told why the move went again"
        (= 1 (techo-e2e-told start "xn.org" "'s move under Met here .* met revision [0-9]+ on the \
server, edited elsewhere"))
        (seq-take techo-sync-log 6)))
    ;; 2. Both moved it: a review of the parent, resolved keeping the file.
    (techo-e2e-check "move met: the other device moves xn.org under xq.org"
      (eql (techo-e2e-moved-there nid qid) 200))
    (setq mark (techo-e2e-mark))
    (techo-e2e-refile nfile wid)
    (techo-e2e-wait)
    (let ((record (techo-sync-record nid)) (bytes (techo-e2e-bytes nfile)))
      (techo-e2e-check "move met: both moved it, a review of the parent, not a stop; nothing more \
sent, the file keeps its line, the person told where each put it"
        (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 412)
                                             ("GET" "/v1/nodes/ID" 200)))
             (eq (plist-get (techo-sync-review-of record) :kind) 'parent)
             (null (plist-get record :stopped))
             (equal (techo-e2e-file-parent nfile) wid)
             (= 1 (techo-e2e-told start "xn.org" " is in review: xn.org is under Met there .* on the \
server.*puts it under Met elsewhere")))
        (techo-e2e-since mark) record bytes))
    (setq mark (techo-e2e-mark))
    (techo-sync-resolve nfile)
    (techo-e2e-wait)
    (let ((node (techo-e2e-node nid)))
      (techo-e2e-check "move met: kept, the head is read again and the move goes: the server has \
xn.org under xw.org, the file agreeing"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)
                                             ("POST" "/v1/nodes/ID/move" 200)))
             (equal (alist-get 'parent node) wid) (equal (alist-get 'body node) theirs)
             (equal (techo-e2e-file-parent nfile) wid)
             (techo-e2e-agreed-p nfile nid))
        (techo-e2e-since mark) node (techo-sync-record nid)))
    ;; 3. Both moved it again: resolved taking the server's parent.
    (techo-e2e-check "move met: the other device moves xn.org under xp.org"
      (eql (techo-e2e-moved-there nid pid) 200))
    (setq mark (techo-e2e-mark))
    (techo-e2e-refile nfile qid)
    (techo-e2e-wait)
    (techo-e2e-check "move met: both moved it again, the review of the parent again"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/move" 412)
                                           ("GET" "/v1/nodes/ID" 200)))
           (eq (plist-get (techo-sync-review-of (techo-sync-record nid)) :kind) 'parent))
      (techo-e2e-since mark) (techo-sync-record nid))
    (setq mark (techo-e2e-mark))
    (techo-sync-resolve nfile t)
    (techo-e2e-wait)
    (let ((node (techo-e2e-node nid)) (bytes (techo-e2e-bytes nfile)))
      (techo-e2e-check "move met: the server's parent taken, the file names xp.org by its title, \
the head is read again, and nothing more is sent; both agree"
        (and (equal (techo-e2e-since mark) '(("GET" "/v1/nodes/ID" 200)))
             (equal (alist-get 'parent node) pid) (equal (alist-get 'body node) theirs)
             (string-search (concat "\n:TECHO_PARENT: [[id:" pid "][Met here " techo-e2e-scripts
                                    "]]\n")
                            bytes)
             (string-suffix-p theirs bytes)
             (techo-e2e-agreed-p nfile nid))
        (techo-e2e-since mark) node bytes (techo-sync-record nid)))
    (dolist (file (list nfile wfile qfile pfile)) (techo-sync-forget file))))

;;;; A move by command (slice M4c2)

(defun techo-e2e-move-by-command ()
  "A Note moved by `techo-move', its folder chosen by title (slice M4c2).
mc-p.org, a Project titled \"Chosen here\", and mc-n.org, a Note at
the top level, made here and at rest.  1. mc-n.org visited, `techo-move'
with \"Chosen here\" chosen: a push sends no write, the file's bytes are
as before, and the buffer, modified, holds the TECHO_PARENT line.
2. Saved: one `POST .../move'; the other device finds it under the
Project, and the Note agrees.  3. The same with \"Top level (no
parent)\": one more move, the server's parent null.  Then the files are
forgotten."
  (let* ((stamp (truncate (* 1000 (float-time))))
         (pid (techo-sync-uuid stamp)) (nid (techo-sync-uuid (1+ stamp)))
         ;; Its title exact: it is the label chosen.
         (pfile (techo-e2e-write "mc-p.org"
                                 (concat ":PROPERTIES:\n:ID: " pid "\n:TECHO_KIND: project\n"
                                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                         "#+title: Chosen here\n* body " techo-e2e-scripts "\n")))
         (nfile (techo-e2e-write "mc-n.org" (concat ":PROPERTIES:\n:ID: " nid "\n:TECHO_KIND: note\n"
                                                    ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                                                    (techo-e2e-plain-text "Moved by command"))))
         (mark nil) (sent nil) (before nil) (buffer nil))
    (cl-flet ((writes (since) (seq-remove (lambda (r) (equal (car r) "GET")) since))
              (choose (label)
                (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) label)))
                  (with-current-buffer buffer
                    (goto-char (point-min))
                    (call-interactively #'techo-move)))))
      (techo-sync-poll)
      (techo-e2e-wait)
      (dolist (file (list pfile nfile)) (techo-e2e-enrol file))
      (techo-e2e-wait)
      (techo-e2e-check "move by command: the Project and the Note are made and at rest"
        (and (techo-e2e-agreed-p pfile pid) (techo-e2e-agreed-p nfile nid))
        (techo-sync-record pid) (techo-sync-record nid))
      ;; 1. Chosen, not saved: nothing is written anywhere but the buffer.
      (setq mark (techo-e2e-mark) before (techo-e2e-bytes nfile)
            buffer (find-file-noselect nfile))
      (choose "Chosen here")
      (techo-sync-push)
      (techo-e2e-wait)
      (techo-e2e-check "move by command: unsaved, no write is sent; the file as it was, the \
buffer modified and naming the Project"
        (and (null (writes (techo-e2e-since mark)))
             (equal (techo-e2e-bytes nfile) before)
             (buffer-modified-p buffer)
             (string-search (concat "\n:TECHO_PARENT: [[id:" pid "]")
                            (with-current-buffer buffer (buffer-string))))
        (techo-e2e-since mark) (with-current-buffer buffer (buffer-string)))
      ;; 2. Saved: one move.
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (with-current-buffer buffer (save-buffer))
      (techo-e2e-wait)
      (let ((node (techo-e2e-node nid)))
        (techo-e2e-check "move by command: saved, one move; the other device finds the Note \
under the Project, the file agreeing"
          (and (equal (writes (techo-e2e-since mark)) '(("POST" "/v1/nodes/ID/move" 200)))
               (= 1 (length (techo-e2e-posts-since sent)))
               (equal (alist-get 'parent node) pid)
               (techo-e2e-agreed-p nfile nid))
          (techo-e2e-since mark) node (techo-sync-record nid)))
      ;; 3. The top level, chosen.
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (choose techo-sync-move-top)
      (with-current-buffer buffer (save-buffer))
      (techo-e2e-wait)
      (let ((node (techo-e2e-node nid)))
        (techo-e2e-check "move by command: the top level chosen and saved, one more move; the \
server's parent is null"
          (and (equal (writes (techo-e2e-since mark)) '(("POST" "/v1/nodes/ID/move" 200)))
               (= 1 (length (techo-e2e-posts-since sent)))
               (eq (alist-get 'parent node) :null)
               (techo-e2e-agreed-p nfile nid))
          (techo-e2e-since mark) node (techo-sync-record nid))))
    (kill-buffer buffer)
    (dolist (file (list nfile pfile)) (techo-sync-forget file))))

;;;; The restore mark: a real techo restore

(defun techo-e2e-append (name line)
  "Append LINE to the Note file NAME in a buffer, save it, close it, wait."
  (with-current-buffer (find-file-noselect (techo-e2e-file name))
    (goto-char (point-max))
    (insert line "\n")
    (save-buffer)
    (kill-buffer))
  (techo-e2e-wait))

(defun techo-e2e-status (id)
  "Return the status of node ID's read by the other device."
  (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" id)) :status))

(defun techo-e2e-restore (stopped)
  "A real `techo restore' mid-run: one sync for every Note, by its own read.
twice.org's write learns it: a write whose node is as it was goes
again with the new mark, even when its hold's read fails once.  The
Notes at rest are then to settle (M2a2): each edit waits for its
Note's read, and the next poll reads them.  same.org, as it was, is
confirmed and its edit goes with the new mark; keep.org, which the
restore took back, is in review, sending nothing, till resolved by
keeping its file (M2b2), which then goes on the revision the review
read; late.org, made after the backup, is gone.  STOPPED, a Note
stopped before, takes the restore
and owes its read till resumed.  Return the IDs of the Notes made:
\(KEEP SAME LATE AFTER)."
  (let* ((m0 (techo-e2e-sync :synced))
         (keep (techo-e2e-new-note "keep.org" "#+title: Keep\n* one\n"))
         (same (techo-e2e-new-note "same.org" "#+title: Same\n* one\n"))
         (twice (techo-e2e-new-note "twice.org" "#+title: Twice\n* one\n"))
         late after mark sent old pages)
    (techo-e2e-control "backup" '((name . "b1")))
    ;; After the backup: keep.org goes to revision 2, late.org is made.
    (techo-e2e-append "keep.org" "* two")
    (techo-e2e-check "restore: keep.org at revision 2 before it"
      (eql (alist-get 'revision (techo-e2e-node keep)) 2))
    (setq late (techo-e2e-new-note "late.org" "#+title: Late\n* one\n"))
    (techo-e2e-check "restore: late.org made by the database the restore replaces"
      (eq (plist-get (techo-sync-record late) :machine) 'upload))
    (setq old (techo-sync-field :cursor) pages (length techo-e2e-pages))
    (techo-e2e-control "restore" '((name . "b1")))
    (techo-e2e-check "restore: the server holds keep.org at revision 1 again, and no late.org"
      (and (eql (alist-get 'revision (techo-e2e-node keep)) 1)
           (eql (techo-e2e-status late) 404)))
    ;; twice.org (M1r4): the first answer after the restore, its PUT's
    ;; refusal, shows the new mark.  The proxy fails its hold's node read
    ;; once: the Note stays held and reads its node again, once the
    ;; client-wide wait the 503 started is over and a probe is answered
    ;; (M2c2); the hold has spent the request's budget, so it stalls,
    ;; saying so, and a resume sends the request again.
    (techo-e2e-control "fail" '((method . "GET") (prefix . "/v1/nodes/")))
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (techo-e2e-append "twice.org" "* two")
    (let ((m1 (techo-e2e-sync :synced)))
      (techo-e2e-check "restore: the refusal brings one sync; the hold's failed read waits, a \
probe is answered, then it is read again, then the lookup"
        (and (equal (techo-e2e-since mark)
                    '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/changes/latest" 200)
                      ("GET" "/v1/nodes/ID" 503) ("GET" "/v1/changes/latest" 200)
                      ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/requests/ID" 404)))
             (equal (mapcar #'car (techo-e2e-labelled-since mark))
                    '("put twice.org" "sync" "get twice.org" "probe" "get twice.org"
                      "lookup twice.org"))
             (eq (plist-get (techo-sync-record twice) :state) 'stalled)
             (string-match-p "budget of [0-9]+ requests is spent; resume"
                             (or (plist-get (techo-sync-record twice) :stopped) "")))
        (techo-e2e-since mark) (techo-sync-record twice))
      (techo-e2e-check "restore: the PUT carried the old mark"
        (equal (nth 2 (car (techo-e2e-marks-sent sent))) m0)
        (techo-e2e-marks-sent sent))
      (techo-e2e-check "restore: the sync's own read gives the new mark, the old one left"
        (and (stringp m1) (not (equal m1 m0)) (equal (techo-e2e-sync :left) (list m0)))
        (techo-store-sync techo-sync--store))
      (setq mark (techo-e2e-mark))
      (techo-sync-resume (techo-e2e-file "twice.org"))
      (techo-e2e-wait)
      (techo-e2e-check "interrupted hold: resumed, the same request goes with the new mark"
        (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
             (equal (mapcar (lambda (s) (nth 2 s))
                            (seq-filter (lambda (s) (equal (car s) "PUT"))
                                        (techo-e2e-marks-sent sent)))
                    (list m0 m1))
             (eql (alist-get 'revision (techo-e2e-node twice)) 2)
             (eq (plist-get (techo-sync-record twice) :state) 'idle)
             (not (plist-get (techo-sync-record twice) :stopped)))
        (techo-e2e-since mark) (techo-sync-record twice))
      (techo-e2e-check "restore: a Note at rest takes it unchanged, its base now stale, to settle"
        (let ((record (techo-sync-record same)))
          (and (eq (plist-get record :state) 'idle) (equal (plist-get record :base-mark) m0)
               (eq (plist-get record :settle) t)))
        (techo-sync-record same))
      (techo-e2e-check "restore: a stopped Note is held, its read owed till resumed"
        (let ((record (techo-sync-record stopped)))
          (and (plist-get record :held) (eq (plist-get record :owed) 'get)
               (plist-get record :stopped)))
        (techo-sync-record stopped))
      ;; keep.org, same.org and late.org: their bases were read before
      ;; the sync, so their edits wait for their reads.
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (techo-e2e-append "keep.org" "* three")
      (techo-e2e-append "same.org" "* two")
      (techo-e2e-append "late.org" "* two")
      (techo-e2e-check "restore: a Note to settle sends no edit before its read"
        (null (techo-e2e-since mark))
        (techo-e2e-since mark))
      ;; A create after the restore carries the new mark.
      (setq sent (length techo-e2e-sent))
      (setq after (techo-e2e-new-note "after.org" "#+title: After\n* one\n"))
      (techo-e2e-check "restore: a create after it carries the new mark"
        (and (equal (techo-e2e-marks-sent sent) (list (list "PUT" "/v1/nodes/ID" m1)))
             (eql (alist-get 'revision (techo-e2e-node after)) 1))
        (techo-e2e-marks-sent sent))
      ;; The feed started again when the sync learnt the restore: its
      ;; cursor from before the restore is never sent again.  The poll
      ;; reads each Note to settle.
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (techo-sync-poll)
      (techo-e2e-wait)
      ;; Then the replay, from the feed's first change (slice M3d5).
      (let ((since (techo-e2e-live-since mark)))
        ;; In the store's order: keep.org read (review), same.org read
        ;; (confirmed) and its edit sent, late.org read (404: gone); then
        ;; late.org's edit, from its base before the restore, is refused
        ;; and its hold reads 404; then the page.
        (techo-e2e-check "restore: the feed starts again: latest, the Notes at rest read, the page"
          (and (equal since '(("GET" "/v1/changes/latest" 200) ("GET" "/v1/nodes/ID" 200)
                              ("GET" "/v1/nodes/ID" 200) ("PUT" "/v1/nodes/ID" 200)
                              ("GET" "/v1/nodes/ID" 404) ("PUT" "/v1/nodes/ID" 412)
                              ("GET" "/v1/nodes/ID" 404) ("GET" "/v1/changes" 200)))
               (null (techo-sync-feed-stop)))
          since (techo-sync-feed-stop)))
      (techo-e2e-check "restore: the cursor from before it is never sent again"
        (and (stringp old)
             (not (member old (mapcar (lambda (p) (plist-get p :after))
                                      (seq-take techo-e2e-pages
                                                (- (length techo-e2e-pages) pages))))))
        old techo-e2e--after)
      (techo-e2e-check "restore: same.org, as it was, is confirmed; its edit then goes, new mark only"
        (let ((record (techo-sync-record same)) (node (techo-e2e-node same)))
          (and (null (plist-get record :settle)) (equal (plist-get record :base-mark) m1)
               (eq (plist-get record :state) 'idle)
               (eql (alist-get 'revision node) 2)
               (string-search "* two" (alist-get 'body node))
               ;; same.org's PUT, then late.org's, gone, from its old base.
               (equal (mapcar (lambda (s) (nth 2 s))
                              (seq-filter (lambda (s) (equal (car s) "PUT"))
                                          (techo-e2e-marks-sent sent)))
                      (list m1 m0))))
        (techo-sync-record same) (techo-e2e-marks-sent sent))
      (techo-e2e-check "restore: keep.org, lost to the restore, is in review: its edit kept, nothing sent"
        (let ((record (techo-sync-record keep)))
          (and (eql (plist-get (plist-get record :review) :revision) 1)
               (null (plist-get record :settle))
               (string-suffix-p "* three\n" (techo-e2e-bytes (techo-e2e-file "keep.org")))
               (eql (alist-get 'revision (techo-e2e-node keep)) 1)
               (string-search "techo-sync-resolve"
                              (or (techo-sync-behind (techo-e2e-file "keep.org")) ""))))
        (techo-sync-record keep))
      ;; M2b2: its review resolved by keeping the file, which goes on top
      ;; of the revision the review's read showed, under its mark.
      (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
      (techo-sync-resolve (techo-e2e-file "keep.org"))
      (techo-e2e-wait)
      (techo-e2e-check "restore: keep.org resolved, keeping the file: one PUT on revision 1, \
the new mark; the server holds the file's text"
        (let ((record (techo-sync-record keep)) (node (techo-e2e-node keep)))
          (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
               (equal (techo-e2e-marks-sent sent) (list (list "PUT" "/v1/nodes/ID" m1)))
               (eql (alist-get 'revision node) 2)
               (equal (alist-get 'body node) "* one\n* two\n* three\n")
               (null (plist-get record :review)) (eq (plist-get record :state) 'idle)
               (eql (plist-get (plist-get record :base) :revision) 2)
               (equal (plist-get record :base-mark) m1)
               (not (techo-sync-pending-p record))
               (null (techo-sync-behind (techo-e2e-file "keep.org")))))
        (techo-e2e-since mark) (techo-sync-record keep) (techo-e2e-node keep))
      (techo-e2e-check "restore: twice.org, its write landed under the new mark, is not to settle"
        (let ((record (techo-sync-record twice)))
          (and (null (plist-get record :settle)) (equal (plist-get record :base-mark) m1)
               (eq (plist-get record :state) 'idle)))
        (techo-sync-record twice))
      ;; late.org: made by the replaced database before any sign of the
      ;; restore.  Its read answers 404: gone, its edit kept.
      (techo-e2e-check "restore: late.org, made after the backup, is gone; its file keeps its edit"
        (and (string-match-p "404" (or (plist-get (techo-sync-record late) :gone) ""))
             (string-suffix-p "* two\n" (techo-e2e-bytes (techo-e2e-file "late.org")))
             (eql (techo-e2e-status late) 404))
        (techo-sync-record late))
      (techo-e2e-known-gap "a create the replaced database established ends gone, and its edit \
dead in upload; it should be reviewed (restore-mark.md, \"One end is not yet right\")"
        (eq (plist-get (techo-sync-record late) :state) 'review)
        (plist-get (techo-sync-record late) :state)
        (plist-get (techo-sync-record late) :stopped)))
    (list keep same late after)))

(defun techo-e2e-restore-stripped (same)
  "A second restore, behind a proxy that strips the mark from the sync's read.
The refusal of SAME's write brings a sync whose reads show no mark:
four, then it stalls for the person, and nothing else is sent.  Once
the proxy is fixed, a resume reads again and the second restore is
learnt.  SAME's node is not as it was: the Note is in review,
`restored', for the person (M2b5)."
  (let ((m0 (car (techo-e2e-sync :left))) (m1 (techo-e2e-sync :synced))
        (techo-sync-backoff 0.1) (mark nil))
    (techo-e2e-control "backup" '((name . "b2")))
    (techo-e2e-append "same.org" "* three")
    (techo-e2e-check "stripped: same.org at revision 3 before the restore"
      (eql (alist-get 'revision (techo-e2e-node same)) 3))
    (techo-e2e-control "strip" '((route . "/v1/changes/latest")))
    (techo-e2e-control "restore" '((name . "b2")))
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "same.org" "* four")
    (techo-e2e-check "stripped: the refusal brings a sync; four reads show no mark"
      (equal (techo-e2e-since mark)
             (cons '("PUT" "/v1/nodes/ID" 412)
                   (make-list techo-sync-attempt-budget '("GET" "/v1/changes/latest" 200))))
      (techo-e2e-since mark))
    (techo-e2e-check "stripped: the sync stalls, with the words for the person"
      (and (equal (techo-e2e-sync :stalled) "unanswered")
           (string-match-p "no answer to the sync's read showed the restore mark"
                           (or (techo-sync-sync-stop) ""))
           (equal (techo-e2e-sync :synced) m1))
      (techo-store-sync techo-sync--store))
    (techo-e2e-check "stripped: nothing waits for the wire while it stalls"
      (not (techo-sync-busy-p)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "same.org" "* five")
    (techo-e2e-check "stripped: a save while it stalls sends nothing"
      (equal (techo-e2e-since mark) nil)
      (techo-e2e-since mark))
    (techo-e2e-control "strip" '((route . :null)))
    (setq mark (techo-e2e-mark))
    (techo-sync-resume (techo-e2e-file "same.org"))
    (techo-e2e-wait)
    (let ((m2 (techo-e2e-sync :synced)))
      (techo-e2e-check "resumed: the sync's read gives the second restore's mark"
        (and (stringp m2) (not (member m2 (list m0 m1)))
             (equal (techo-e2e-sync :left) (sort (list m0 m1) #'string<))
             (null (techo-e2e-sync :stalled)))
        (techo-store-sync techo-sync--store))
      (techo-e2e-check "resumed: same.org's node read again and looked up; not as it was, \
it is in review, nothing sent"
        (let ((record (techo-sync-record same)))
          (and (equal (techo-e2e-since mark)
                      '(("GET" "/v1/changes/latest" 200) ("GET" "/v1/nodes/ID" 200)
                        ("GET" "/v1/requests/ID" 404)))
               (eq (plist-get (techo-sync-review-of record) :kind) 'restored)
               (equal (plist-get (techo-sync-review-of record) :mark) m2)
               (null (plist-get record :stopped))
               (eql (alist-get 'revision (techo-e2e-node same)) 2)))
        (techo-e2e-since mark) (techo-sync-record same)))))

(defun techo-e2e-restore-keys (after)
  "A restore from a backup made before any key: a 401 everywhere.
A 401 shows no mark, so no sync falls due.  The feed, started again by
the second restore, asks `latest' and meets the 401: the key is ended,
and nothing more is sent.  AFTER's edit, its base in doubt since that
restore, waits for its read and sends nothing.  After a login with a
new key, a new Note's create meets the third restore: its refusal
brings the sync, the create is held, its node read and its ID looked
up, and it is made again with the new mark.  The restore ends
same.org's review: its hold reads its node, which the backup never
held, so it is dead (M2b5)."
  (let ((m2 (techo-e2e-sync :synced)) (mark nil) (sent nil) (made nil))
    (techo-e2e-control "restore" '((name . "b0")))
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "after.org" "* two")
    (techo-e2e-check "keys rolled back: after.org, to settle, sends no edit before its read"
      (and (null (techo-e2e-since mark)) (eq (plist-get (techo-sync-record after) :settle) t))
      (techo-e2e-since mark) (techo-sync-record after))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "keys rolled back: the feed's latest meets a 401, which shows no mark: no sync"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/changes/latest" 401)))
           (null (techo-e2e-sync :suspect)) (equal (techo-e2e-sync :synced) m2))
      (techo-e2e-since mark) (techo-store-sync techo-sync--store))
    (techo-e2e-check "keys rolled back: the key is ended, and nothing more is sent"
      (and (null techo-sync--key) (not (techo-sync-busy-p)))
      techo-sync--key)
    (techo-e2e-check "keys rolled back: a login makes a new key"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password)) 'signed-in)
      techo-sync-log)
    ;; The other device's key went with the rollback too.
    (techo-e2e-check "keys rolled back: the other device's key is gone too"
      (eql (techo-e2e-status after) 401))
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,(techo-e2e-password))
                                     (name . "other device")))))
      (techo-e2e-check "keys rolled back: the other device logs in again"
        (eql (plist-get answer :status) 201))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (techo-e2e-check "keys rolled back: no after.org on the server"
      (eql (techo-e2e-status after) 404))
    ;; A create meets the third restore: held, read, looked up, made again.
    (setq mark (techo-e2e-mark) sent (length techo-e2e-sent))
    (setq made (techo-e2e-new-note "held.org" "#+title: Held\n* one\n"))
    (let ((m3 (techo-e2e-sync :synced)))
      (techo-e2e-check "keys rolled back: the create's refusal brings the sync to a third mark"
        (and (stringp m3) (not (equal m3 m2)) (member m2 (techo-e2e-sync :left)))
        (techo-store-sync techo-sync--store))
      ;; same.org's read first, in the store's order.
      (techo-e2e-check "keys rolled back: the create is held, its node read, its ID looked up"
        (equal (techo-e2e-since mark)
               '(("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/changes/latest" 200)
                 ("GET" "/v1/nodes/ID" 404) ("GET" "/v1/nodes/ID" 404)
                 ("GET" "/v1/requests/ID" 404) ("PUT" "/v1/nodes/ID" 201)))
        (techo-e2e-since mark))
      (let ((same (techo-sync--record-of-file (techo-e2e-file "same.org"))))
        (techo-e2e-check "keys rolled back: same.org's review ended; its node is gone: dead"
          (and (null (plist-get same :review)) (eq (plist-get same :state) 'dead)
               (plist-get same :stopped))
          same))
      (techo-e2e-check "keys rolled back: the same create again, with the new mark"
        (let ((puts (seq-filter (lambda (s) (equal (car s) "PUT"))
                                (techo-e2e-marks-sent sent))))
          (equal (mapcar (lambda (s) (nth 2 s)) puts) (list m2 m3)))
        (techo-e2e-marks-sent sent))
      (techo-e2e-check "keys rolled back: held.org is made, at revision 1"
        (and (eql (alist-get 'revision (techo-e2e-node made)) 1)
             (eq (plist-get (techo-sync-record made) :machine) 'upload)
             (equal (plist-get (techo-sync-record made) :base-mark) m3))
        (techo-sync-record made)))))

(defun techo-e2e-status-of (record synced)
  "Return what RECORD's Note is, the restore mark SYNCED synced to.
`review', `gone', `stopped', `settle' (read again, not yet settled),
`synced' (at rest on a base read under SYNCED: confirmed or taken),
or its state."
  (cond ((plist-get record :review) 'review)
        ((plist-get record :gone) 'gone)
        ((plist-get record :stopped) 'stopped)
        ((plist-get record :settle) 'settle)
        ((and (eq (plist-get record :state) 'idle)
              (equal (plist-get record :base-mark) synced))
         'synced)
        (t (plist-get record :state))))

(defun techo-e2e-restore-polled ()
  "A fourth restore, the feed's page the first to show it: every Note read again.
First a poll ends the start again the third restore left.  Then R1,
R2 and R3 are made, and a backup taken; R2 is edited after it, R3
edited and then changed on disk, and R4 made.  Once restored, a poll
meets the page's 410 with the new mark: one sync, then the feed
starts again, `latest', each Note at rest read, then the page.  R1 is
confirmed; R2 takes the backup's version; R3 is in review, and nothing
is sent, till resolved by taking the server's version (M2b2); R4 is
gone.  Every Note is then as listed: confirmed or taken, gone, or
stopped."
  (techo-sync-poll)
  (techo-e2e-wait)
  (let* ((r1 (techo-e2e-new-note "r1.org" "#+title: R1\n* one\n"))
         (r2 (techo-e2e-new-note "r2.org" "#+title: R2\n* one\n"))
         (r3 (techo-e2e-new-note "r3.org" "#+title: R3\n* one\n"))
         (m3 (techo-e2e-sync :synced)) (r1-bytes nil) (r3-bytes nil) (r4 nil) (mark nil))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-control "backup" '((name . "b3")))
    (techo-e2e-append "r2.org" "* two")
    (techo-e2e-append "r3.org" "* two")
    (techo-e2e-check "polled restore: r2.org and r3.org at revision 2 before it"
      (and (eql (alist-get 'revision (techo-e2e-node r2)) 2)
           (eql (alist-get 'revision (techo-e2e-node r3)) 2)))
    (setq r3-bytes (concat (techo-e2e-bytes (techo-e2e-file "r3.org"))
                           "a line from another program\n"))
    (techo-e2e-replace-externally (techo-e2e-file "r3.org") r3-bytes)
    (setq r4 (techo-e2e-new-note "r4.org" "#+title: R4\n* one\n")
          r1-bytes (techo-e2e-bytes (techo-e2e-file "r1.org")))
    (techo-e2e-control "restore" '((name . "b3")))
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    ;; Then the replay, from the feed's first change (slice M3d5).
    (let ((m4 (techo-e2e-sync :synced)) (since (techo-e2e-live-since mark)))
      (techo-e2e-check "polled restore: the page's 410, one sync, latest, the reads, the page"
        (and (equal (seq-take since 3) '(("GET" "/v1/changes" 410)
                                         ("GET" "/v1/changes/latest" 200)
                                         ("GET" "/v1/changes/latest" 200)))
             (equal (car (last since)) '("GET" "/v1/changes" 200))
             (cl-every (lambda (r) (equal (seq-take r 2) '("GET" "/v1/nodes/ID")))
                       (butlast (nthcdr 3 since)))
             (= 2 (seq-count (lambda (r) (equal (seq-take r 2) '("GET" "/v1/changes/latest")))
                             since))
             (null (techo-sync-feed-stop)))
        since (techo-sync-feed-stop))
      (techo-e2e-check "polled restore: the sync's read gives the new mark"
        (and (stringp m4) (not (equal m4 m3)) (member m3 (techo-e2e-sync :left)))
        (techo-store-sync techo-sync--store))
      (let ((record (techo-sync-record r1)))
        (techo-e2e-check "polled restore: r1.org, untouched since the backup, is confirmed"
          (and (eq (techo-e2e-status-of record m4) 'synced)
               (eql (plist-get (plist-get record :base) :revision) 1)
               (equal (techo-e2e-bytes (techo-e2e-file "r1.org")) r1-bytes))
          record))
      (let ((record (techo-sync-record r2)) (bytes (techo-e2e-bytes (techo-e2e-file "r2.org"))))
        (techo-e2e-check "polled restore: r2.org, edited after the backup, takes its version"
          (and (eq (techo-e2e-status-of record m4) 'synced)
               (eql (plist-get (plist-get record :base) :revision) 1)
               (string-suffix-p "#+title: R2\n* one\n" bytes)
               (not (techo-sync-pending-p record))
               (cl-some (lambda (l) (string-prefix-p "r2.org: the server no longer holds revision 2"
                                                     (nth 2 l)))
                        techo-sync-log))
          record bytes))
      (let ((record (techo-sync-record r3)))
        (techo-e2e-check "polled restore: r3.org, changed on disk, is in review, its file kept"
          (and (eq (techo-e2e-status-of record m4) 'review)
               (eql (plist-get (plist-get record :review) :revision) 1)
               (equal (techo-e2e-bytes (techo-e2e-file "r3.org")) r3-bytes)
               (string-prefix-p "in review, revision 1: "
                                (or (techo-sync-behind (techo-e2e-file "r3.org")) "")))
          record))
      ;; M2b2: its review resolved by taking the server's version, which
      ;; replaces the file's; nothing is sent.
      (let ((before (techo-e2e-mark)))
        (techo-sync-resolve (techo-e2e-file "r3.org") t)
        (techo-e2e-wait)
        (let ((record (techo-sync-record r3)) (bytes (techo-e2e-bytes (techo-e2e-file "r3.org"))))
          (techo-e2e-check "polled restore: r3.org resolved, taking the server's version: the \
file holds it, nothing is sent"
            (and (null (techo-e2e-since before))
                 (string-suffix-p "#+title: R3\n* one\n" bytes)
                 (not (string-search "another program" bytes))
                 (eq (techo-e2e-status-of record m4) 'synced)
                 (eql (plist-get (plist-get record :base) :revision) 1)
                 (not (techo-sync-pending-p record))
                 (equal (plist-get record :agreed-hash)
                        (secure-hash 'sha256 (encode-coding-string bytes 'utf-8-unix)))
                 (null (techo-sync-behind (techo-e2e-file "r3.org"))))
            (techo-e2e-since before) record bytes)))
      (techo-e2e-check "polled restore: nothing was sent but reads"
        (cl-every (lambda (r) (equal (car r) "GET")) since)
        since)
      (techo-e2e-check "polled restore: r4.org, made after the backup, is gone"
        (and (eq (techo-e2e-status-of (techo-sync-record r4) m4) 'gone)
             (null (plist-get (techo-sync-record r4) :settle)))
        (techo-sync-record r4))
      (let ((listed (sort (mapcar (lambda (id)
                                    (let ((record (techo-sync-record id)))
                                      (cons (techo-sync--name record)
                                            (techo-e2e-status-of record m4))))
                                  (techo-store-ids techo-sync--store))
                          (lambda (a b) (string< (car a) (car b))))))
        (techo-e2e-check "polled restore: every Note is confirmed, taken, gone or stopped"
          ;; a.org (a 413 with no echo) stopped with a write out, same.org dead (its
          ;; node gone at the third restore, which ended its review); r3.org resolved
          ;; by taking the server's version; after.org, keep.org (resolved
          ;; at the first restore), late.org and twice.org gone, read
          ;; after a restore that holds no node.  p.org's old node, re-keyed
          ;; and its new node forgotten (slice M3e2), keeps its record, gone,
          ;; read no more; so do w.org and the Task Wash, purged from here
          ;; (slice M3e4), and fp.org, a folder, and fb.org, one of its
          ;; Notes, purged from here (slice M3e5).
          (equal listed `(("a.org" . stopped) ("after.org" . gone) ("fb.org" . gone)
                          ("fp.org" . gone) ("held.org" . synced)
                          ("keep.org" . gone) ("late.org" . gone) ("p.org" . gone)
                          ("r1.org" . synced)
                          ("r2.org" . synced) ("r3.org" . synced) ("r4.org" . gone)
                          ("same.org" . stopped) ("twice.org" . gone) ("w.org" . gone)
                          (,(concat "wt.org: Wash " techo-e2e-scripts) . gone)))
          listed)))))

;;;; The poll runs by itself (slice M2c3)

(defun techo-e2e-until (name seconds predicate)
  "Wait till PREDICATE is true, at most SECONDS; past them, fail as NAME.
Emacs waits in `accept-process-output', which runs timers: the poll's."
  (let ((deadline (+ (float-time) seconds)))
    (setq techo-e2e--waiting t techo-e2e--last-tick (float-time))
    (unwind-protect
        (while (not (funcall predicate))
          (when (> (float-time) deadline)
            (signal 'techo-e2e-failed (list name 'timed-out techo-sync--out
                                            (seq-take techo-sync-log 6))))
          (accept-process-output nil 0.02))
      (setq techo-e2e--waiting nil))))

(defun techo-e2e-poll-timers ()
  "Return the poll timers armed now."
  (seq-filter (lambda (timer) (eq (timer--function timer) #'techo-sync--poll-timer))
              timer-list))

(defun techo-e2e-unattended ()
  "Check the timer's own polls (slice M2c3), with no call of `techo-sync-poll'.
r1.org, at rest since the polled restore and no later phase's, is
open in an unmodified buffer.  The interval is set to half a second,
as the person sets it, which arms the timer.  The other device edits
r1.org: the timer's polls, two or more, write the edit into the file
and the buffer.  Then the interval is set to 30 s, longer than the
outage, so no tick can mark the feed wanted again during it; the proxy
fails the next three requests with a 503 and `Retry-After: 1', and the
other device edits r1.org again.  The timer's first tick, a second
later, sends a page that meets the first 503 and starts the
client-wide wait; two probes fail, each a second or more after the
request before it; the third is answered, and the page the 503 left
wanted goes with no tick between, and the edit lands.  The feed never
stops, no Note stalls, and the person is told once when the wait
starts and once when it ends.  Set back to nil, the interval disarms
the timer.  The client's own first wait is 0.1 s, so the server's
second is the wait."
  (let* ((file (techo-e2e-file "r1.org"))
         (id (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))
         (buffer (find-file-noselect file))
         (stopped (lambda ()
                    (seq-filter (lambda (note) (plist-get (techo-sync-record note) :stopped))
                                (techo-store-ids techo-sync--store))))
         (before (funcall stopped))
         (polled 0) (ticks nil) (mark (techo-e2e-mark)) (start (float-time))
         (holds (lambda (line)
                  (let ((bytes (techo-e2e-bytes file)))
                    (and (string-suffix-p line bytes)
                         (with-current-buffer buffer
                           (and (equal (buffer-string) bytes) (not (buffer-modified-p))))))))
         (count (lambda () (setq polled (1+ polled))))
         (tick (lambda () (push (float-time) ticks))))
    (techo-e2e-check "unattended: r1.org is at rest, open and unmodified; no poll timer"
      (and (eq (plist-get (techo-sync-record id) :state) 'idle)
           (null (plist-get (techo-sync-record id) :stopped))
           (with-current-buffer buffer (not (buffer-modified-p)))
           (null techo-sync--timer) (null (techo-e2e-poll-timers)))
      (techo-sync-record id) techo-sync--timer)
    (advice-add 'techo-sync-poll :before count '((name . techo-e2e-unattended)))
    (advice-add 'techo-sync--poll-timer :before tick '((name . techo-e2e-unattended)))
    (unwind-protect
        (let ((techo-sync-backoff 0.1))
          (customize-set-variable 'techo-sync-poll-interval 0.5)
          (techo-e2e-check "unattended: the interval arms the poll timer"
            (equal (techo-e2e-poll-timers) (list techo-sync--timer))
            techo-sync--timer)
          (techo-e2e-edit id "R1" "* one\n* by itself\n")
          (techo-e2e-until "unattended: the edit lands in r1.org and its buffer, two ticks or more"
                           10 (lambda () (and (funcall holds "\n* by itself\n")
                                              (>= (length ticks) 2))))
          ;; Nothing out, so each answer after the marks is of a send after them.
          (techo-e2e-until "unattended: the wire is free" 10 (lambda () (null techo-sync--out)))
          (let ((fail-mark (techo-e2e-mark)) (sent (length techo-e2e-sent))
                (fail-start (float-time)))
            ;; No tick in the outage but the first: only the page the 503
            ;; left wanted can go after the probe.
            (customize-set-variable 'techo-sync-poll-interval 30)
            (techo-e2e-check "unattended: the timer armed again, every 30 s"
              (and (equal (techo-e2e-poll-timers) (list techo-sync--timer))
                   (eql (timer--repeat-delay techo-sync--timer) 30))
              techo-sync--timer)
            (techo-e2e-control "fail" '((prefix . "/") (count . 3) (status . 503)
                                        (retry_after . 1)))
            (techo-e2e-edit id "R1" "* one\n* by itself\n* through an outage\n")
            (techo-e2e-until "unattended: the edit lands through the outage" 20
                             (lambda () (funcall holds "\n* through an outage\n")))
            (let* ((all (techo-e2e-labelled-since fail-mark))
                   (first (cl-position 503 all :key (lambda (r) (nth 3 r))))
                   (since (nthcdr (or first 0) all))
                   (times (nthcdr (or first 0)
                                  (mapcar (lambda (s) (nth 4 s))
                                          (reverse (seq-take techo-e2e-sent
                                                             (- (length techo-e2e-sent) sent))))))
                   (told (mapcar (lambda (l) (nth 2 l))
                                 (reverse (seq-filter
                                           (lambda (l) (and (>= (car l) fail-start)
                                                            (memq (nth 1 l) '(stop wait refused user))))
                                           techo-sync-log)))))
              (techo-e2e-check "unattended: a tick's page meets a 503, three probes, the page, the read"
                (and first
                     (cl-every (lambda (r) (equal (seq-take r 3) '("page" "GET" "/v1/changes")))
                               (seq-take all first))
                     (equal (seq-take since 6)
                            '(("page" "GET" "/v1/changes" 503)
                              ("probe" "GET" "/v1/changes/latest" 503)
                              ("probe" "GET" "/v1/changes/latest" 503)
                              ("probe" "GET" "/v1/changes/latest" 200)
                              ("page" "GET" "/v1/changes" 200)
                              ("read r1.org" "GET" "/v1/nodes/ID" 200))))
                all)
              ;; Measured on the client, with 0.05 s of slack.
              (techo-e2e-check "unattended: after each 503 a probe, a second or more later"
                (cl-every (lambda (i)
                            (or (not (eql (nth 3 (nth i since)) 503))
                                (and (equal (car (nth (1+ i) since)) "probe")
                                     (>= (- (nth (1+ i) times) (nth i times)) 0.95))))
                          (number-sequence 0 (- (min (length since) (length times)) 2)))
                since (cl-mapcar #'- (cdr times) times))
              (techo-e2e-check "unattended: no tick between the failed page and the page after the probe"
                (zerop (seq-count (lambda (at) (< (nth 0 times) at (nth 4 times))) ticks))
                times ticks)
              (techo-e2e-check "unattended: one line when the wait starts, one when it ends"
                (and (= (length told) 2)
                     (string-match-p "\\`the server answered 503 unavailable and asked Techo to \
wait 1 s: nothing is sent till [0-9:]+, then one request tries the server again\\.  Edits are \
kept\\'" (car told))
                     (equal (cadr told) "the server answers again: syncing goes on"))
                told)))
          (techo-e2e-check "unattended: the timer sent the pages, and nothing polled by hand"
            (and (>= (seq-count (lambda (r) (equal (car r) "page")) (techo-e2e-labelled-since mark))
                     2)
                 (zerop polled))
            polled (techo-e2e-labelled-since mark))
          (techo-e2e-check "unattended: the feed never stopped, no Note stalled, the wait is over"
            (and (not (cl-some (lambda (l) (and (>= (car l) start)
                                                (string-prefix-p "the feed stopped" (nth 2 l))))
                               techo-sync-log))
                 (null (techo-sync-feed-stop))
                 (equal (funcall stopped) before) (null (techo-e2e-sync :stalled))
                 (eq (plist-get (techo-sync-record id) :state) 'idle)
                 (null (techo-sync-down)))
            (techo-sync-feed-stop) (funcall stopped) before (techo-sync-record id))
          (customize-set-variable 'techo-sync-poll-interval nil)
          (techo-e2e-check "unattended: the interval set back to nil disarms the timer"
            (and (null techo-sync--timer) (null (techo-e2e-poll-timers)))
            techo-sync--timer))
      (advice-remove 'techo-sync-poll 'techo-e2e-unattended)
      (advice-remove 'techo-sync--poll-timer 'techo-e2e-unattended)
      (customize-set-variable 'techo-sync-poll-interval nil)
      (kill-buffer buffer))
    (techo-e2e-wait)
    (techo-e2e-measure 'unattended-seconds (- (float-time) start))))

;;;; The key's life (slice M3e8b)

(defun techo-e2e-key-status (key)
  "Return the status `GET /v1/account' gets under KEY, asked directly."
  (let ((techo-e2e-other-key key))
    (plist-get (techo-e2e-other "GET" "/v1/account") :status)))

(defun techo-e2e-changes-since (mark)
  "Return the shell's requests since MARK that are no read: (METHOD PATH STATUS)."
  (seq-remove (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))

(defun techo-e2e-in-store-p (secret)
  "Return non-nil when SECRET is in a file under the data directory."
  (string-search (encode-coding-string secret 'utf-8) (techo-e2e-store-bytes)))

(defun techo-e2e-login-again ()
  "Log in with the account's password, wait, and return the outcome."
  (prog1 (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password))
    (techo-e2e-wait)))

(defun techo-e2e-keys-listed ()
  "List the keys: this client's is marked, and no secret is shown."
  (let* ((mark (techo-e2e-mark)) (keys (techo-sync-keys))
         (own (techo-sync-field :key-id))
         (lines (with-current-buffer "*Techo keys*"
                  (split-string (buffer-string) "\n" t))))
    (kill-buffer "*Techo keys*")
    (techo-e2e-wait)
    (techo-e2e-check "keys: one read lists them, this client's and the other device's working"
      (and (equal (techo-e2e-since mark) '(("GET" "/v1/keys" 200)))
           (consp keys) (= (length lines) (length keys))
           (cl-some (lambda (l) (string-match-p (concat "\\`" own "  Emacs on .* works") l)) lines)
           (cl-some (lambda (l) (string-match-p "  other device .* works\\'" l)) lines))
      (techo-e2e-since mark) lines)
    (techo-e2e-check "keys: this client's key alone is marked as this Emacs's"
      (equal (mapcar (lambda (l) (substring l 0 36))
                     (seq-filter (lambda (l) (string-search "(this Emacs)" l)) lines))
             (list own))
      own lines)
    (techo-e2e-check "keys: no secret in the listing, nor in what the server answered"
      (not (or (string-search "techo_" (format "%S %S" keys lines))
               (cl-some (lambda (key) (assq 'key key)) keys))))))

(defun techo-e2e-keys-rotated (id)
  "Rotate the key (I7): the new secret is stored and used, the old one dead.
ID is keys.org's."
  (let ((old techo-sync--key) (own (techo-sync-field :key-id))
        (address (techo-sync--server-address)) (mark (techo-e2e-mark)) (start (float-time)))
    (techo-e2e-check "keys: the key is rotated, with one request, the old line told"
      (and (eq (techo-sync-rotate-key) 'rotated)
           (= 1 (techo-e2e-told-since start "still in auth-source"))
           (equal (techo-e2e-since mark) '(("POST" "/v1/keys/ID/regenerate" 200))))
      (techo-e2e-since mark))
    (techo-e2e-check "keys: the old secret is refused, the new one works"
      (and (not (equal old techo-sync--key))
           (eql (techo-e2e-key-status old) 401)
           (eql (techo-e2e-key-status techo-sync--key) 200)))
    (techo-e2e-check "keys: the store names the new secret, in auth-source; it holds neither"
      (and (equal (techo-sync-field :key-id) own)
           (equal (techo-sync--key-read (car address) (cdr address) (techo-sync-field :key-user))
                  (cons (techo-sync-field :key-user) techo-sync--key))
           (not (techo-e2e-in-store-p old)) (not (techo-e2e-in-store-p techo-sync--key)))
      own (techo-sync-field :key-user))
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "keys.org" "* after the rotation")
    (techo-e2e-check "keys: an edit lands under the new secret"
      (and (equal (techo-e2e-changes-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (string-suffix-p "* after the rotation\n" (alist-get 'body (techo-e2e-node id))))
      (techo-e2e-since mark))
    ;; Signed in from auth-source alone, as a later session is.
    (setq techo-sync--key nil techo-sync--key-server nil mark (techo-e2e-mark))
    (techo-e2e-check "keys: a later sign-in reads the new secret, and asks for no password"
      (and (eq (techo-sync-login) 'signed-in)
           (equal (car (techo-e2e-since mark)) '("GET" "/v1/account" 200))
           (null (techo-e2e-changes-since mark))
           (not (equal techo-sync--key old)))
      (techo-e2e-since mark))
    (techo-e2e-wait)))

(defun techo-e2e-kept-edit-goes-once (id name line requests)
  "Log in again; the edit kept in keys.org, LINE, lands once.
ID is its node's, NAME what kept the edit.  REQUESTS are those that
change something, the login's first: the dead key is not tried."
  (let ((revision (alist-get 'revision (techo-e2e-node id))) (mark (techo-e2e-mark)))
    (techo-e2e-check (concat "keys: a login after " name " signs in, its secret not in the store")
      (and (eq (techo-e2e-login-again) 'signed-in)
           (not (techo-e2e-in-store-p techo-sync--key))))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-sync-push)
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)))
      (techo-e2e-check (concat "keys: the edit kept through " name " goes once")
        (and (equal (car (techo-e2e-since mark)) '("POST" "/v1/login" 201))
             (equal (techo-e2e-changes-since mark) requests)
             (eql (alist-get 'revision node) (1+ revision))
             (= 1 (techo-e2e-count line (alist-get 'body node)))
             (not (techo-sync-pending-p (techo-sync-record id))))
        (techo-e2e-since mark) node))))

(defun techo-e2e-keys-revoked (id)
  "The other device revokes this client's key (I12); ID is keys.org's.
An edit meets the `401': the key is dropped for good, told once, the
edit kept; a login for the same account sends it once."
  (let ((old techo-sync--key) (own (techo-sync-field :key-id))
        (revision (alist-get 'revision (techo-e2e-node id)))
        (start (float-time)) (mark (techo-e2e-mark)) (wire nil))
    (techo-e2e-check "keys: the other device revokes this client's key"
      (eql (plist-get (techo-e2e-other "POST" (format "/v1/keys/%s/revoke" own)) :status) 200))
    (techo-e2e-append "keys.org" "* while revoked")
    (techo-e2e-check "keys: the next request's 401 drops the key for good"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 401)))
           (null techo-sync--key) (null (techo-sync-field :key-user))
           ;; After any a restore rolled back.
           (equal (techo-sync--key-id-of (car (techo-sync-field :dead))) own)
           (not (techo-e2e-in-store-p old)))
      (techo-e2e-since mark) (techo-sync-field :dead))
    (setq wire (techo-e2e-wire))
    (techo-sync-poll)
    (techo-sync-push)
    (techo-e2e-wait)
    ;; Once for the client, and once for the Note whose request it was.
    (techo-e2e-check "keys: told once, the Note it stopped named, and nothing more is sent"
      (and (= 1 (techo-e2e-told-since start "\\`The server refused the key"))
           (= 1 (techo-e2e-told-since start "\\`keys\\.org: the server refused the key"))
           (= 2 (techo-e2e-told-since start "refused the key"))
           (null (techo-e2e-wire-since wire)))
      (seq-take techo-sync-log 6) (techo-e2e-wire-since wire))
    (techo-e2e-check "keys: the edit is kept, not on the server"
      (and (techo-sync-pending-p (techo-sync-record id))
           (string-suffix-p "* while revoked\n" (techo-e2e-bytes (techo-e2e-file "keys.org")))
           (eql (alist-get 'revision (techo-e2e-node id)) revision))
      (techo-sync-record id))
    ;; The new key revokes the dead one again: the client cannot know it was.
    (techo-e2e-kept-edit-goes-once id "a revoke elsewhere" "* while revoked\n"
                                   '(("POST" "/v1/login" 201) ("POST" "/v1/keys/ID/revoke" 200)
                                     ("PUT" "/v1/nodes/ID" 200)))))

(defun techo-e2e-keys-logged-out (id)
  "Log out (I4): the key is revoked and gone, and nothing is sent.
ID is keys.org's: its edit saved meanwhile goes once after a login."
  (let ((old techo-sync--key) (mark (techo-e2e-mark)) (wire nil))
    (techo-e2e-check "keys: logged out, with one request"
      (and (eq (techo-sync-logout) 'signed-out)
           (equal (techo-e2e-since mark) '(("POST" "/v1/keys/ID/revoke" 200))))
      (techo-e2e-since mark))
    (techo-e2e-check "keys: the key is revoked on the server, and gone from the store"
      (and (eql (techo-e2e-key-status old) 401)
           (null techo-sync--key) (null (techo-sync-field :key-id))
           (null (techo-sync-field :key-user)) (null (techo-sync-field :revoke))
           (not (techo-e2e-in-store-p old)))
      (techo-sync-field :key-id) (techo-sync-field :revoke))
    (setq wire (techo-e2e-wire))
    (techo-e2e-append "keys.org" "* while logged out")
    (techo-sync-poll)
    (techo-sync-push)
    (techo-e2e-wait)
    (techo-e2e-check "keys: logged out, an edit is kept and nothing is sent"
      (and (null (techo-e2e-wire-since wire))
           (techo-sync-pending-p (techo-sync-record id)))
      (techo-e2e-wire-since wire) (techo-sync-record id))
    (techo-e2e-kept-edit-goes-once id "a logout" "* while logged out\n"
                                   '(("POST" "/v1/login" 201) ("PUT" "/v1/nodes/ID" 200)))))

(defun techo-e2e-keys ()
  "The key commands against the server (slice M3e8b; identity.md, I4, I7, I12).
Last of the phases, on a Note of its own, keys.org: `techo-sync-keys',
`techo-sync-rotate-key', this client's key revoked by the other device,
`techo-sync-logout'.  In no kill trip: a kill between the server's
regenerate and the store's record of it, no kill point of the sweep's,
costs one login, which ERT holds (one-note.md)."
  (let ((id (techo-e2e-new-note "keys.org" "#+title: Keys\n* one\n")))
    (techo-e2e-keys-listed)
    (techo-e2e-keys-rotated id)
    (techo-e2e-keys-revoked id)
    (techo-e2e-keys-logged-out id)
    (techo-sync-forget (techo-e2e-file "keys.org"))))

;;;; Measurements

(defun techo-e2e-time (function)
  "Return how long FUNCTION took to run, in milliseconds."
  (let ((start (float-time))) (funcall function) (* 1000 (- (float-time) start))))

(defun techo-e2e-measurements ()
  "Latency and pause of the transport, and the cost of decoding and parsing."
  ;; Twenty account reads, straight to the server, through the transport.
  (let ((times nil) (techo-e2e-max-gap 0))
    (dotimes (_ 20)
      (let ((start (float-time)) (answer nil))
        (techo-http-send (techo-http-make-request
                          "GET" (concat (techo-e2e-getenv "DIRECT") "/v1/account")
                          `(("Authorization" . ,(concat "Bearer " techo-e2e-other-key)))
                          nil)
                         (lambda (got) (setq answer got)))
        (setq techo-e2e--waiting t techo-e2e--last-tick (float-time))
        (while (not answer) (accept-process-output nil 0.005))
        (setq techo-e2e--waiting nil)
        (push (* 1000 (- (float-time) start)) times)))
    (techo-e2e-measure 'account-read-ms (list :median (nth 10 (sort (copy-sequence times) #'<))
                                              :max (apply #'max times)))
    (techo-e2e-measure 'account-read-gap-ms (* 1000 techo-e2e-max-gap)))
  ;; A Note of about 1 MiB, in every script: read it back, decode, parse,
  ;; project.
  (let* ((line (concat "A line of prose, " techo-e2e-scripts ", and a few more words.\n"))
         (body (apply #'concat (make-list (/ 1000000 (string-bytes line)) line)))
         (id (techo-sync-uuid (truncate (* 1000 (float-time)))))
         (made (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                `((kind . "note") (title . "Large") (body . ,body)
                                  (content_type . "text/org"))
                                '(("If-None-Match" . "*"))))
         (answer (progn (techo-e2e-check "the large Note is made"
                          (eql (plist-get made :status) 201) made)
                        (techo-e2e-other "GET" (concat "/v1/nodes/" id))))
         (raw (encode-coding-string (plist-get answer :body) 'utf-8))
         (text (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:END:\n"
                       "#+title: Large\n" body)))
    (techo-e2e-check "the large Note comes back byte for byte"
      (equal (alist-get 'body (techo-http-json answer)) body))
    (techo-e2e-measure 'large-body-bytes (length raw))
    (techo-e2e-measure 'large-decode-ms
                       (techo-e2e-time (lambda () (decode-coding-string raw 'utf-8))))
    (techo-e2e-measure 'large-json-parse-ms (techo-e2e-time (lambda () (techo-http-json answer))))
    (techo-e2e-measure 'large-json-serialize-ms
                       (techo-e2e-time (lambda () (json-serialize `((title . "Large")
                                                                    (body . ,body))))))
    (techo-e2e-measure 'large-org-project-ms (techo-e2e-time (lambda () (techo-note-project text))))
    (techo-e2e-measure 'large-org-inject-ms
                       (techo-e2e-time (lambda ()
                                         (techo-note-inject text (list :id id :kind "note"
                                                                       :title "L"
                                                                       :body (concat body "x\n")
                                                                       :content-type "text/org"
                                                                       :tags :keep :props nil))))))
  ;; A page of 100 items: 100 writes of one Note the shell does not hold.
  (let* ((id (techo-sync-uuid (truncate (* 1000 (float-time))))) (mark nil))
    (techo-e2e-other "PUT" (concat "/v1/nodes/" id) '((kind . "note") (title . "Many")
                                                      (body . "0\n") (content_type . "text/org"))
                     '(("If-None-Match" . "*")))
    (dotimes (i 99) (techo-e2e-edit id "Many" (format "%d %s\n" (1+ i) techo-e2e-scripts)))
    (setq mark (techo-e2e-mark))
    (let ((techo-sync-page-limit 100))
      (techo-sync-poll)
      (techo-e2e-wait))
    (let ((request (cl-find "page" (seq-take techo-sync-requests
                                             (- (length techo-sync-requests) mark))
                            :key (lambda (r) (plist-get r :label)) :test #'equal :from-end t))
          (page (cl-find-if (lambda (p) (= 100 (length (alist-get 'items (plist-get p :json)))))
                            techo-e2e-pages)))
      (techo-e2e-check "a page of 100 items" page)
      (techo-e2e-measure 'page-100-bytes (plist-get request :received))
      (techo-e2e-measure 'page-100-handled-ms (plist-get request :handled-ms))
      (techo-e2e-measure 'page-100-parse-ms (plist-get page :parse-ms)))))

(defun techo-e2e-summary ()
  "Return the run's measurements as an alist."
  (let ((requests (reverse techo-sync-requests)))
    (append (reverse techo-e2e-measures)
            `((checks . ,techo-e2e-checks)
              (known-gaps . ,(vconcat (reverse techo-e2e-gaps)))
              (gcs-done . ,gcs-done)
              (gc-elapsed-ms . ,(* 1000 gc-elapsed))
              (worst-gap-while-waiting-ms . ,(* 1000 techo-e2e-max-gap))
              (worst-handler-ms . ,(apply #'max (mapcar (lambda (r) (plist-get r :handled-ms))
                                                         requests)))
              (worst-save-hook-ms . ,(* 1000 (apply #'max techo-e2e-save-times)))
              (median-request-ms . ,(nth (/ (length requests) 2)
                                         (sort (mapcar (lambda (r) (plist-get r :ms)) requests)
                                               #'<)))
              (requests . ,(vconcat
                            (mapcar (lambda (r)
                                      (vector (plist-get r :label) (plist-get r :method)
                                              (replace-regexp-in-string
                                               "[0-9a-f-]\\{36\\}" "ID"
                                               (car (split-string (plist-get r :path) "?")))
                                              (format "%s" (plist-get r :status))
                                              (plist-get r :sent) (plist-get r :received)
                                              (round (plist-get r :ms))
                                              (round (plist-get r :handled-ms))))
                                    requests)))))))

(defun techo-e2e-settings ()
  "Point the shell at the harness's server, transport, key file and directories.
No poll timer: the round trip polls by hand."
  (setq techo-sync-server (techo-e2e-getenv "URL")
        techo-http-transport (if (equal (techo-e2e-getenv "TRANSPORT") "curl")
                                 #'techo-http-curl-transport
                               #'techo-http-url-transport)
        auth-sources (list (expand-file-name "authinfo" (techo-e2e-getenv "DIR")))
        auth-source-save-behavior t
        techo-data-directory (expand-file-name "data" (techo-e2e-getenv "DIR"))
        ;; The first login makes it; the run's notes are beside it (M5 A3).
        techo-directory (expand-file-name "techo" (techo-e2e-getenv "DIR"))
        techo-sync-log-size 5000
        ;; Polled by hand: exact wire lists would race a timer (M2c3).
        techo-sync-poll-interval nil)
  ;; Org's ID table is this run's, never a person's (R12, slice M4b3).
  (setq org-id-locations-file (expand-file-name "org-id-table" (techo-e2e-getenv "DIR"))
        org-id-locations nil org-id-files nil))

(defun techo-e2e-run ()
  "The whole round trip, every stop and the measurements."
  (techo-e2e-settings)
  (advice-add 'techo-sync--send-page :before
              (lambda (&rest _) (setq techo-e2e--after (techo-sync-field :cursor))))
  (advice-add 'techo-sync--page-answer :before
              (lambda (answer)
                (let* ((json nil)
                       (ms (techo-e2e-time (lambda () (setq json (techo-http-json answer))))))
                  (push (list :after techo-e2e--after :json json :parse-ms ms)
                        techo-e2e-pages))))
  (advice-add 'techo-sync-saved :around
              (lambda (saved file)
                (let ((start (float-time)))
                  (prog1 (funcall saved file)
                    (push (- (float-time) start) techo-e2e-save-times)))))
  (advice-add 'techo-sync--send :before
              (lambda (request label &rest _)
                (push (list label (plist-get request :method)
                            ;; The path the server sees: the run may be under a base path.
                            (car (split-string (techo-sync-request-path techo-sync-server
                                                                        (plist-get request :url))
                                               "?"))
                            (cdr (assoc "Techo-Mark" (plist-get request :headers)))
                            (float-time)
                            (cdr (assoc "Techo-Request-Id" (plist-get request :headers)))
                            (secure-hash 'sha256 (or (plist-get request :body) ""))
                            (cdr (assoc "If-Match" (plist-get request :headers))))
                      techo-e2e-sent)))
  (run-at-time 0 0.002 #'techo-e2e-tick)
  ;; Before any key: the backup a restore that rolls the keys back takes.
  (techo-e2e-control "backup" '((name . "b0")))
  (techo-e2e-login)
  (let ((id (techo-e2e-create-and-replace)))
    (techo-e2e-remote-edit id)
    (techo-e2e-normal-form id)
    (techo-e2e-empty-page)
    (techo-e2e-outage id)
    (techo-e2e-tags id)
    (techo-e2e-exact-limit id)
    (techo-e2e-open-buffer id)
    (techo-e2e-changed-on-disk id)
    (techo-e2e-race)
    (techo-e2e-merge)
    ;; Slice M4a1: tags added on both sides.
    (techo-e2e-merge-tags)
    ;; Slice M4a4: one added here, one taken off there.
    (techo-e2e-merge-tag-taken-off)
    ;; Slice M4a7: a tag renamed and removed on every node.
    (techo-e2e-bulk-tags)
    (techo-e2e-rewrite)
    ;; Slice M4a9: a stopped command resumed.  Before any phase that leaves a write
    ;; whose tags may be any name's: a command watches such a one, and is not over.
    (techo-e2e-tags-resume)
    ;; Slice M4a2: the metadata write.
    (techo-e2e-metadata)
    (techo-e2e-given-up)
    (techo-e2e-pending-edit)
    ;; Slice M4a2b: the give-up rule from rest.
    (techo-e2e-given-up-at-rest)
    (techo-e2e-unknown-op)
    (techo-e2e-limits)
    (techo-e2e-techo-at)
    ;; Slice M4c1: a review shown, and taken from its view.
    (techo-e2e-review-shown)
    (techo-e2e-content-type)
    (techo-e2e-markdown)
    (techo-e2e-missing (techo-e2e-trash))
    ;; Slice M3e9b: the missing list's one-key trash.
    (techo-e2e-missing-trash)
    (techo-e2e-rekey)
    ;; Slice M4a10: the write its old node leaves given up holds no command.
    (techo-e2e-tags-after-a-rekey)
    ;; Slice M3e4: trash, untrash and purge from here.
    (techo-e2e-put-away-here)
    ;; Slice M3e7: archive, by Org and by hand.
    (techo-e2e-archive-here)
    ;; Slice M3e5: a folder's purge.
    (techo-e2e-folder-purge)
    (techo-e2e-trash-held)
    (techo-e2e-held-at-the-proxy)
    (techo-e2e-archived)
    (techo-e2e-refused-word)
    (techo-e2e-retry-and-cancel)
    (techo-e2e-read-back)
    (techo-e2e-identity)
    ;; Slice M4b2: a file and a heading with an Org ID of their own.
    (techo-e2e-org-ids)
    ;; Slice M5 G5: the start from the init file.
    (techo-e2e-start)
    (techo-e2e-folders)
    (techo-e2e-parents)
    (techo-e2e-moved-elsewhere)
    (techo-e2e-moves)
    (techo-e2e-move-met)
    ;; Slice M4c2: a move by command, the folder chosen by title.
    (techo-e2e-move-by-command)
    ;; Slice M4c3: the status list.
    (techo-e2e-status-list)
    (techo-e2e-trashed-folder)
    (techo-e2e-local-text)
    (techo-e2e-tasks)
    ;; Slice M4c2: saves of local text, and refused ones, send nothing.
    (techo-e2e-saves-that-send-nothing)
    (techo-e2e-promotion)
    (techo-e2e-arrivals)
    (techo-e2e-attaches)
    (techo-e2e-contacts)
    (techo-e2e-contact-arrivals)
    (techo-e2e-links)
    (let ((buffer (techo-e2e-refusal id)))
      (techo-e2e-precondition-failed id buffer))
    (techo-e2e-expired)
    (let ((made (techo-e2e-restore id)))
      (techo-e2e-restore-stripped (nth 1 made))
      (techo-e2e-restore-keys (nth 3 made)))
    (techo-e2e-restore-polled)
    (techo-e2e-unattended)
    (techo-e2e-measurements)
    ;; Slice M3e8b: before the last check, which reads its logs too.
    (techo-e2e-keys)
    (techo-e2e-no-secret-logged)))

(defun techo-e2e-batch ()
  "Run the round trip in batch.
Print the result and exit 0, or the failure and exit 1."
  (condition-case problem
      (progn
        (techo-e2e-run)
        (princ (format "TECHO_E2E_RESULT %s\n"
                       (json-encode `((ok . t) (transport . ,(techo-e2e-getenv "TRANSPORT"))
                                      (summary . ,(techo-e2e-summary))))))
        (kill-emacs 0))
    (error
     (princ (format "E2E FAILED: %S\n" (cdr problem)))
     (princ (format "last log: %S\n" (seq-take techo-sync-log 6)))
     (kill-emacs 1))))

;;;; The kill sweep (slice M1a)

;; `test/check-e2e.py --kills' runs the round trip of slice 0k once for
;; each kill point K: this Emacs kills itself with SIGKILL right after
;; its K-th, from advice this file installs when TECHO_E2E_KILL_AT is
;; set; a second Emacs, on the same store, files and key, does every
;; step again that is not done yet, and checks the end.  A point is a
;; commit that writes, or a worker's write of a Note file (M1c1): a kill
;; there lands between the write and its acknowledgement's commit.  The
;; requests a commit records go out after it, so no such kill finds a
;; request on the wire; a point of its own does: the answer to a PUT the
;; server applied, arrived and not yet taken, a write that landed with
;; its answer lost.  No hook for any of it is in the production code.

(defconst techo-e2e-kills-remote
  (cons (concat "Errands " techo-e2e-scripts)
        (concat "* apples\n* pears\n* bread " techo-e2e-scripts "\n"))
  "The other device's title and body.")

(defvar techo-e2e-kills-points 0
  "How many kill points this Emacs passed: commits that wrote, and file writes.")

(defvar techo-e2e-kills-wrote nil "Non-nil once the open transaction wrote.")

(defun techo-e2e-kills-point (at &optional lost)
  "Count a kill point; at the AT-th, SIGKILL this Emacs.
Before the kill the file killed in TECHO_E2E_DIR names AT.  LOST, the
request ID of a write whose answer the kill takes, goes on a line of
the file lost there first."
  (cl-incf techo-e2e-kills-points)
  (when (eql techo-e2e-kills-points at)
    (when lost
      (write-region (concat lost "\n") nil (expand-file-name "lost" (techo-e2e-getenv "DIR"))
                    t 'silent))
    (with-temp-file (expand-file-name "killed" (techo-e2e-getenv "DIR"))
      (insert (number-to-string at)))
    (signal-process (emacs-pid) 9)
    (sleep-for 30)))

(defun techo-e2e-kills-advise (at)
  "Count the kill points; with AT, SIGKILL this Emacs after the AT-th.
A point is a commit that writes, or a worker's write, move or create
of a Note file that returned: the next point after it is its
acknowledgement's commit.  A move's new name made, before its old
one's removal, is one too, and so is a create's name made, before its
temporary name's removal.  So is the answer to a PUT, a Note's move
\(`POST .../move', slice M3b4b) or a Task's `POST .../done' (slice
M3c6) the server applied (200 or 201), arrived and not yet taken:
none of it is committed, and the write landed.  A link's `PUT' is a
PUT; a link's `DELETE' answered 204 is one too (slice M3d4); so are a
trash's and an untrash's `POST', and a node's `DELETE' answered 204
\(slice M3e4); an archive's and an unarchive's `POST' (slice M3e7);
and a folder's move-children call answered 200 (slice
M3e5), and a tag's rename (slice M4a8)."
  (advice-add 'techo-store--exec :before
              (lambda (&rest _) (setq techo-e2e-kills-wrote t)))
  (advice-add 'techo-store-call-in-transaction :around
              (lambda (transaction store function)
                (setq techo-e2e-kills-wrote nil)
                (prog1 (funcall transaction store function)
                  (when techo-e2e-kills-wrote
                    (techo-e2e-kills-point at)))))
  (advice-add 'techo-note-write :after (lambda (&rest _) (techo-e2e-kills-point at)))
  ;; A move of a Note file, before its acknowledgement's commit, and
  ;; between its new name and its old one's removal (M2d1).
  (advice-add 'techo-note-move :after (lambda (&rest _) (techo-e2e-kills-point at)))
  ;; A restore's file made, before its acknowledgement's commit (M2d2).
  (advice-add 'techo-note-create :after (lambda (&rest _) (techo-e2e-kills-point at)))
  (advice-add 'add-name-to-file :after (lambda (&rest _) (techo-e2e-kills-point at)))
  ;; A write that landed with its answer lost: before the client takes it.
  (advice-add 'techo-sync--answered :before
              (lambda (token request _label _handler _sent answer)
                (when (and (eql token (plist-get techo-sync--out :token))
                           (or (and (or (equal (plist-get request :method) "PUT")
                                        (and (equal (plist-get request :method) "POST")
                                             (or (string-suffix-p "/move" (plist-get request :url))
                                                 ;; A tag's rename (slice M4a8).
                                                 (string-suffix-p "/v1/tags/rename"
                                                                  (plist-get request :url))
                                                 ;; A Task command (slice M3c6).
                                                 (string-suffix-p "/done"
                                                                  (plist-get request :url))
                                                 ;; A trash or an untrash (slice M3e4).
                                                 (string-suffix-p "/trash" (plist-get request :url))
                                                 (string-suffix-p "/untrash"
                                                                  (plist-get request :url))
                                                 ;; An archive or its undoing (slice M3e7).
                                                 (string-suffix-p "/archive"
                                                                  (plist-get request :url))
                                                 (string-suffix-p "/unarchive"
                                                                  (plist-get request :url))
                                                 ;; A folder's move-children call (slice
                                                 ;; M3e5).
                                                 (string-suffix-p "/move-children"
                                                                  (plist-get request :url)))))
                                    (memql (plist-get answer :status) '(200 201)))
                               ;; A purge of a node (slice M3e4).
                               (and (equal (plist-get request :method) "DELETE")
                                    (not (string-search "/links/" (plist-get request :url)))
                                    (eql (plist-get answer :status) 204))
                               ;; A link removed (slice M3d4).
                               (and (equal (plist-get request :method) "DELETE")
                                    (string-search "/links/" (plist-get request :url))
                                    (eql (plist-get answer :status) 204))))
                  (techo-e2e-kills-point
                   at (cdr (assoc "Techo-Request-Id" (plist-get request :headers))))))))

(defun techo-e2e-kills-wait ()
  "Wait until nothing is out or due, and no Note or sync waits out a backoff.
`techo-sync-busy-p' does not count a resend after a backoff: a Note
whose request was out at the kill waits one.  Nor the client-wide wait
\(`techo-sync-down'), whose probe goes at its end."
  (let ((deadline (+ (float-time) 120)))
    (while (or (techo-sync-busy-p) (techo-sync-down)
               (cl-some (lambda (retry) (and retry (> retry (float-time))))
                        (append
                              (list (plist-get (techo-store-sync techo-sync--store) :retry-at))
                              ;; A tag command's backoff (slice M4a8).
                              (mapcar (lambda (command) (plist-get command :retry-at))
                                      (techo-sync-field :tag-commands))
                              (mapcar (lambda (id)
                                        (let ((record (techo-sync-record id)))
                                          (and (not (plist-get record :stopped))
                                               (plist-get record :retry-at))))
                                      (techo-store-ids techo-sync--store)))))
      (when (> (float-time) deadline)
        (signal 'techo-e2e-failed (list "kills: wait" 'timed-out techo-sync--out)))
      (accept-process-output nil 0.02))))

(defun techo-e2e-kills-visit (function &optional file)
  "Call FUNCTION in a buffer visiting FILE, then save it and kill the buffer.
FILE is kill.org unless given."
  (with-current-buffer (find-file-noselect (or file (techo-e2e-file "kill.org")))
    (funcall function)
    (set-buffer-modified-p t)
    (save-buffer)
    (kill-buffer)))

(defconst techo-e2e-kills-org-id "5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2a03"
  "The Org ID of kill.org, an org-roam file (slice M4b2).")

(defun techo-e2e-kills-value ()
  "Return kill.org's value as its bytes hold it, or nil: its pair is taken."
  (let ((file (techo-e2e-file "kill.org")))
    (and (file-exists-p file)
         (plist-get (techo-note-project (techo-e2e-bytes file) '(:any-pair t)) :value))))

(defun techo-e2e-kills-id ()
  "Return the node ID in kill.org's drawer, or nil."
  (plist-get (techo-e2e-kills-value) :id))

(defun techo-e2e-kills-contacts-file ()
  "Return the path of the 0k trip's Contact file (slice M3d8)."
  (techo-e2e-file "kcontacts.org"))

(defconst techo-e2e-kills-contact-sent
  "{\"kind\":\"individual\",\"emails\":{\"e1\":{\"address\":\"kill@example.com\"}}}"
  "The 0k trip's Contact's block as made, a default this build stores without.")

(defconst techo-e2e-kills-contact-phoned
  '((emails (e1 (address . "kill@example.com"))) (phones (p1 (number . "+1 555 0199"))))
  "The props the other device gives the 0k trip's Contact (slice M3d8).")

(defun techo-e2e-kills-contact-id ()
  "Return the ID of kcontacts.org's one Contact, or nil."
  (let ((file (techo-e2e-kills-contacts-file)))
    (and (file-exists-p file) (car (techo-e2e-task-ids file)))))

(defun techo-e2e-kills-contacts ()
  "The 0k trip's Contact file (slice M3d8), each step done again unless it is done.
kcontacts.org is enrolled as a Contact file; its heading Kill contact
is enrolled at point, its block written with a default this build
stores without, and saved, which creates it; its title changed and
saved, which replaces it, no props sent."
  (let ((file (techo-e2e-kills-contacts-file)))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat "#+title: Kill contacts\n* Kill contact " techo-e2e-scripts
                              "\nMet once.\n")
                      nil file nil 'silent)))
    (unless (techo-sync--contact-file-p file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "contacts")))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       file)
      (techo-e2e-kills-wait))
    (techo-e2e-kills-visit
     (lambda ()
       (unless (techo-note-file-nodes (buffer-string))
         (goto-char (point-min))
         (search-forward "* Kill contact")
         (techo-sync-enrol nil (point))
         (goto-char (point-min))
         (search-forward ":TECHO_CONTACT:\n{}")
         (replace-match (concat ":TECHO_CONTACT:\n" techo-e2e-kills-contact-sent) t t)))
     file)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-visit (lambda ()
                             (goto-char (point-min))
                             (when (re-search-forward "^\\* Kill contact " nil t)
                               (replace-match "* Kill contact, renamed " t t)))
                           file)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-contact-end ()
  "Check the end of the 0k trip's Contact (slice M3d8); return its ID.
One Contact for its heading, made once, renamed once, its phone added
there once: revision 3, three items; its block holds the phone, its
prose kept; its record at rest on that revision, agreed."
  (let* ((file (techo-e2e-kills-contacts-file)) (id (techo-e2e-kills-contact-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id))
         (items (seq-filter (lambda (i) (equal (alist-get 'id i) id))
                            (append (alist-get 'items (techo-http-json
                                                       (techo-e2e-other
                                                        "GET" "/v1/changes?limit=100")))
                                    nil)))
         (subtree (techo-e2e-subtree file id)))
    (techo-e2e-check "kills: one Contact for its heading, made once, renamed once, its phone \
added there once"
      (and (equal (techo-e2e-task-ids file) (list id))
           (equal (list (alist-get 'kind node) (alist-get 'revision node) (length items))
                  '("contact" 3 3))
           (= 1 (seq-count (lambda (i) (equal (alist-get 'op i) "create")) items))
           (string-prefix-p "Kill contact, renamed " (alist-get 'title node))
           (techo-note--json-equal (alist-get 'props node) techo-e2e-kills-contact-phoned))
      node items)
    (techo-e2e-check "kills: the Contact's block holds the phone, its prose kept, at rest, agreed"
      (and (techo-note--json-equal
            (json-parse-string (techo-e2e-contact-block file id) :object-type 'alist)
            techo-e2e-kills-contact-phoned)
           (string-suffix-p ":END:\nMet once.\n" subtree)
           (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) 3)
           (techo-e2e-task-agreed-p file id)
           (not (or (plist-get record :in-flight) (plist-get record :owed)
                    (plist-get record :given-up) (plist-get record :intent)
                    (plist-get record :review) (plist-get record :stopped)
                    (plist-get record :settle) (plist-get record :behind))))
      subtree record)
    id))


(defconst techo-e2e-kills-task-remote "A line.\nAnother line.\nA line of theirs.\n"
  "The body the other device gives the 0k trip's Task (slice M3c5).")

(defun techo-e2e-kills-trip ()
  "The round trip of slice 0k, each step done again unless it is done.
Log in; enrol kill.org, an org-roam file with an Org ID of its own
\(slice M4b2), and save it, which creates it; add a line and
save, which replaces it; a Task file, ktasks.org, enrolled, its one
heading enrolled and saved, which creates its Task, then a line added
and saved, which replaces it (slice M3c4); a Contact file,
kcontacts.org, its Contact made and renamed (slice M3d8,
`techo-e2e-kills-contacts'); plant a slice-8 cursor,
once (M2a2), and poll: the feed starts again, on the 410 this build
gives such a cursor (what this build does, not the guide's promise);
the other device edits kill.org, once; a poll; the other device edits
the Task, once, and adds a phone to the Contact, once, and a poll
writes each into its heading (slices M3c5, M3d8);
the Task marked DONE, which sends its `done', and a poll (slice M3c6).
After the Task file, kill.org relates to its Task, then no longer
\(slice M3d4, `techo-e2e-kills-links').  Then a TODO promoted out of
kpromo.org into kcapture.org (slice M3c8b, `techo-e2e-kills-promotion'),
then a Task the other device makes, appended to karrive.org (slice
M3c8c, `techo-e2e-kills-arrival'), and a Contact, appended to
kcarrive.org (slice M3d8b, `techo-e2e-kills-contact-arrival'); the
other device then links its Task to kill.org (slice M3d5,
`techo-e2e-kills-their-link').  A Task in kshelf.org is archived with
Org, edited in the archive file and moved back (slice M3e7,
`techo-e2e-kills-archive').  The replay after the
start again reads four items a page, so a kill lands between its
pages (slice M3d5)."
  (setq techo-sync-replay-limit 4)
  (let ((file (techo-e2e-file "kill.org")) (id nil)
        (planted (expand-file-name "planted" (techo-e2e-getenv "DIR"))))
    (techo-e2e-check "kills: signed in"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password)) 'signed-in)
      techo-sync-log)
    (techo-e2e-kills-wait)
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,(techo-e2e-password))
                                     (name . "other device")))))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (make-directory (file-name-directory file) t)
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat ":PROPERTIES:\n:ID: " techo-e2e-kills-org-id
                              "\n:ROAM_ALIASES: larder\n:END:\n#+title: Shopping "
                              techo-e2e-scripts "\n* apples\n")
                      nil file nil 'silent)))
    (techo-e2e-kills-visit #'techo-sync-enrol)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-visit (lambda ()
                             (goto-char (point-max))
                             (unless (search-backward "* pears\n" nil t)
                               (insert "* pears\n"))))
    (techo-e2e-kills-wait)
    (techo-e2e-kills-tasks)
    ;; Slice M3d8: a Contact file, its Contact made and renamed.
    (techo-e2e-kills-contacts)
    ;; Slice M3d4: kill.org relates to the Task, then no longer.
    (techo-e2e-kills-links)
    ;; Slice M3c8b: a TODO promoted out of kpromo.org into kcapture.org.
    (techo-e2e-kills-promotion)
    ;; Slice M3c8c: a Task made on the other device, appended to karrive.org.
    (techo-e2e-kills-arrival)
    ;; Slice M3d8b: a Contact made on the other device, appended to kcarrive.org.
    (techo-e2e-kills-contact-arrival)
    ;; Slice M3e7: a Task archived with Org, edited there, and moved back.
    (techo-e2e-kills-archive)
    ;; Slice M3d5: the other device links its Task to kill.org, once: a link
    ;; the feed brings, then the replay after the start again.
    (techo-e2e-kills-their-link)
    ;; Once: a kill right after the plant's commit plants it again.  Its
    ;; 410 is what this build does, not the guide's promise.
    (unless (file-exists-p planted)
      (techo-store-set-field techo-sync--store :cursor techo-e2e-old-cursor)
      (with-temp-file planted (insert "planted\n")))
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    (setq id (techo-e2e-kills-id))
    (unless (equal (alist-get 'title (techo-e2e-node id)) (car techo-e2e-kills-remote))
      (techo-e2e-edit id (car techo-e2e-kills-remote) (cdr techo-e2e-kills-remote)))
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    ;; Slice M3c5: the other device edits the Task, once; a poll writes it
    ;; into its heading.
    (let ((task-id (car (techo-e2e-task-ids (techo-e2e-kills-tasks-file)))))
      (unless (equal (alist-get 'body (techo-e2e-node task-id)) techo-e2e-kills-task-remote)
        (techo-e2e-edit task-id (alist-get 'title (techo-e2e-node task-id))
                        techo-e2e-kills-task-remote)))
    ;; Slice M3d8: the other device adds the Contact's phone, once; the same
    ;; poll writes it into its block.
    (let* ((contact (techo-e2e-kills-contact-id)) (node (techo-e2e-node contact)))
      (unless (alist-get 'phones (alist-get 'props node))
        (techo-e2e-edit-contact contact (alist-get 'title node) techo-e2e-kills-contact-phoned)))
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    ;; Slice M3c6: the Task marked DONE, which sends its command; a
    ;; keyword DONE already is saved again, sending nothing.
    (techo-e2e-kills-visit (lambda ()
                             (goto-char (point-min))
                             (when (re-search-forward "^\\* TODO Errand" nil t)
                               (replace-match "* DONE Errand" t t)))
                           (techo-e2e-kills-tasks-file))
    (techo-e2e-kills-wait)
    ;; The feed then shows the command, which is the base's already.
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-tasks-file ()
  "Return the path of the 0k trip's Task file."
  (techo-e2e-file "ktasks.org"))

(defun techo-e2e-kills-tasks ()
  "The 0k trip's Task file (slice M3c4), each step done again unless it is done.
ktasks.org is enrolled as a Task file, F9's question answered no; its
heading Errand is enrolled at point and saved, which creates it; a
line is added under it and saved, which replaces it."
  (let ((file (techo-e2e-kills-tasks-file)))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat "#+title: Kill tasks\n* TODO Errand " techo-e2e-scripts "\nA line.\n")
                      nil file nil 'silent)))
    (unless (techo-sync--task-file-p file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
                   ((symbol-function 'y-or-n-p) (lambda (_) nil)))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       file)
      (techo-e2e-kills-wait))
    (techo-e2e-kills-visit
     (lambda ()
       (unless (techo-note-file-nodes (buffer-string))
         (goto-char (point-min))
         (search-forward "Errand")
         (techo-sync-enrol nil (point))))
     file)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-visit (lambda ()
                             (goto-char (point-max))
                             (unless (search-backward "Another line.\n" nil t)
                               (insert "Another line.\n")))
                           file)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-shelf-file ()
  "Return the path of the 0k trip's Task file whose Task is archived (M3e7)."
  (techo-e2e-file "kshelf.org"))

(defun techo-e2e-kills-archive ()
  "The 0k trip's archive (slice M3e7), each step done again unless it is done.
kshelf.org, a Task file with one Task, Shelve: made; archived with Org
and the file saved, which archives it; a line added in the archive file,
which replaces it; its heading moved back by hand, which unarchives it.
A kill between the two saves of a move leaves the heading in both files:
then the person takes it out of the one it leaves, as here.  Each file
is saved again in each run, so a save a kill cut is taken."
  (let* ((file (techo-e2e-kills-shelf-file)) (archive (concat file "_archive"))
         (ids (lambda (file) (and (file-exists-p file) (techo-e2e-task-ids file))))
         (revision (lambda (id) (alist-get 'revision (techo-e2e-node id))))
         (id nil))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region "#+title: Kill shelf\n* TODO Shelve\nA line.\n* Notes\n" nil file nil
                      'silent)))
    (unless (techo-sync--task-file-p file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
                   ((symbol-function 'y-or-n-p) (lambda (_) nil)))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       file)
      (techo-e2e-kills-wait))
    (techo-e2e-kills-visit
     (lambda ()
       (unless (or (funcall ids file) (funcall ids archive))
         (goto-char (point-min))
         (search-forward "Shelve")
         (techo-sync-enrol nil (point))))
     file)
    (techo-e2e-kills-wait)
    (setq id (car (or (funcall ids file) (funcall ids archive))))
    ;; Archived once: at revision 1 it never was.
    (when (and (funcall ids file) (eql (funcall revision id) 1))
      (if (funcall ids archive) (techo-e2e-cut-to id file archive)
        (techo-e2e-org-archive file "* TODO Shelve")))
    (techo-e2e-kills-wait)
    (when (and (funcall ids archive) (null (funcall ids file)))
      (techo-e2e-kills-visit (lambda ()
                               (goto-char (point-max))
                               (unless (search-backward "A shelved line.\n" nil t)
                                 (insert "A shelved line.\n")))
                             archive)
      (techo-e2e-kills-wait))
    (when (and (funcall ids archive) (eql (funcall revision id) 3))
      (techo-e2e-cut-to id archive file))
    (dolist (file (list archive file)) (techo-e2e-kills-visit #'ignore file))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-archive-end (items)
  "Check the end of the 0k trip's archive (slice M3e7), ITEMS the feed's.
Return its Task's ID.  Made, archived, replaced and unarchived, once
each and in that order; active, its heading in its own file alone."
  (let* ((file (techo-e2e-kills-shelf-file)) (id (car (techo-e2e-task-ids file)))
         (record (techo-sync-record id))
         (own (seq-filter (lambda (item) (equal (alist-get 'id item) id)) items)))
    (techo-e2e-check "kills: the Task archived and moved back took each step once"
      (and (equal (mapcar (lambda (item) (alist-get 'op item)) own)
                  '("create" "archive" "update" "unarchive"))
           (equal (techo-e2e-state id) "active")
           (equal (alist-get 'body (techo-e2e-node id)) "A line.\nA shelved line.\n"))
      own)
    (techo-e2e-check "kills: its heading is in its own file alone, its record at rest there"
      (and (null (techo-e2e-task-ids (concat file "_archive")))
           (equal (plist-get record :file) (file-truename file))
           (eq (plist-get record :state) 'idle)
           (cl-every (lambda (key) (null (plist-get record key)))
                     '(:source :archiving :life :move :missing :conflict :in-flight :stopped))
           (techo-e2e-task-agreed-p file id))
      record)
    id))

(defun techo-e2e-kills-links ()
  "The 0k trip's link (slice M3d4), each step done again unless it is done.
kill.org lists its Task, ktasks.org's, in TECHO_RELATED and is saved,
which makes the link; then the line is taken out and saved, which
removes it.  A file in TECHO_E2E_DIR marks each step done."
  (let ((task-id (car (techo-e2e-task-ids (techo-e2e-kills-tasks-file))))
        (linked (expand-file-name "linked" (techo-e2e-getenv "DIR")))
        (unlinked (expand-file-name "unlinked" (techo-e2e-getenv "DIR"))))
    (unless (file-exists-p linked)
      (techo-e2e-kills-visit
       (lambda () (techo-e2e-set-property "TECHO_RELATED" (format "[\"%s\"]" task-id))))
      (techo-e2e-kills-wait)
      (with-temp-file linked (insert "linked\n")))
    (unless (file-exists-p unlinked)
      (techo-e2e-kills-visit (lambda () (techo-e2e-set-property "TECHO_RELATED" nil)))
      (techo-e2e-kills-wait)
      (with-temp-file unlinked (insert "unlinked\n")))))

(defun techo-e2e-kills-links-log ()
  "Return the proxy's link log, oldest first: an alist each link PUT or DELETE.
The harness keeps it in TECHO_E2E_DIR's links.jsonl, across a kill
\(`test/check-e2e.py', slice M3d4)."
  (let ((file (expand-file-name "links.jsonl" (techo-e2e-getenv "DIR"))))
    (techo-e2e-check "kills: the proxy kept a link log" (file-exists-p file) file)
    (with-temp-buffer
      (insert-file-contents file)
      (mapcar (lambda (line)
                (json-parse-string line :object-type 'alist :null-object nil :false-object nil))
              (split-string (buffer-string) "\n" t)))))

(defun techo-e2e-kills-links-end (id task-id items)
  "Check kill.org's link to its Task, ID's to TASK-ID: made once, removed once.
ITEMS is the feed whole.  The feed shows one `link' and one `unlink'
of it, in that order, and the server lists no link of ID now; the
proxy's link log shows every PUT of it under one request ID, every
DELETE under another, each with the mark and no `If-Match'."
  (let* ((ops (mapcar (lambda (i) (alist-get 'op i))
                      (seq-filter (lambda (i) (and (equal (alist-get 'id i) id)
                                                   (member (alist-get 'op i) '("link" "unlink"))))
                                  items)))
         (log (seq-filter (lambda (e) (and (equal (alist-get 'source e) id)
                                           (equal (alist-get 'target e) task-id)))
                          (techo-e2e-kills-links-log)))
         (puts (seq-filter (lambda (e) (equal (alist-get 'method e) "PUT")) log))
         (deletes (seq-filter (lambda (e) (equal (alist-get 'method e) "DELETE")) log))
         (rids (lambda (entries) (seq-uniq (mapcar (lambda (e) (alist-get 'rid e)) entries)))))
    (techo-e2e-check "kills: kill.org's link to its Task made once and removed once, none left"
      (and (equal ops '("link" "unlink"))
           (zerop (length (alist-get 'items (techo-http-json
                                             (techo-e2e-other "GET"
                                                              (concat "/v1/nodes/" id "/links")))))))
      ops)
    (techo-e2e-check "kills: every copy of the link's PUT and of its DELETE under one ID each"
      (and puts deletes
           (= 1 (length (funcall rids puts))) (= 1 (length (funcall rids deletes)))
           (car (funcall rids puts)) (car (funcall rids deletes))
           (not (equal (funcall rids puts) (funcall rids deletes)))
           (cl-every (lambda (e) (and (alist-get 'mark e) (not (alist-get 'if_match e)))) log))
      log)))

(defun techo-e2e-kills-promote-file ()
  "Return the path of the 0k trip's Note a TODO is promoted out of (slice M3c8b)."
  (techo-e2e-file "kpromo.org"))

(defun techo-e2e-kills-capture-file ()
  "Return the path of the 0k trip's capture file (slice M3c8b)."
  (techo-e2e-file "kcapture.org"))

(defconst techo-e2e-kills-errand (concat "Kill errand " techo-e2e-scripts)
  "The title of the TODO the 0k trip promotes.")

(defconst techo-e2e-kills-promotion-org-ids '("5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2b01"
                                              "5b7a1c1e-6a4e-4c39-8d6b-6f1f6f0f2b02")
  "The Org IDs of kpromo.org and of the TODO promoted out of it (slice M4b5).")

(defun techo-e2e-kills-promotion ()
  "The 0k trip's promotion (slice M3c8b), each step done again unless it is done.
kpromo.org, with an Org ID and a TODO that has one (slice M4b5), is
enrolled and saved, which creates it; then the TODO is promoted into
kcapture.org, missing, which is enrolled as a Task file first, F9's
question answered no.  A kill after the intent's commit is carried on by
recovery at the store's open; one between the write-start marker and the
capture file's write leaves a review, which the person drops with
`techo-promote-abandon' before promoting again."
  (let ((file (techo-e2e-kills-promote-file))
        (techo-capture-file (techo-e2e-kills-capture-file)))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat ":PROPERTIES:\n:ID: " (nth 0 techo-e2e-kills-promotion-org-ids)
                              "\n:END:\n#+title: Kill promotion\nBefore.\n* TODO "
                              techo-e2e-kills-errand "\n:PROPERTIES:\n:ID: "
                              (nth 1 techo-e2e-kills-promotion-org-ids)
                              "\n:END:\nA line of it.\n* After\n")
                      nil file nil 'silent)))
    (unless (techo-sync--record-of-file file)
      (techo-e2e-kills-visit #'techo-sync-enrol file))
    (techo-e2e-kills-wait)
    (let* ((record (techo-sync--record-of-file file))
           (intent (plist-get record :promotion)))
      (when intent
        ;; Not carried on at the store's open: a review.  With the TODO
        ;; still in the Note and no Task written, the person drops it.
        (if (equal (techo-sync--promotion-state
                    intent (techo-e2e-bytes file)
                    (and (file-exists-p techo-capture-file) (techo-e2e-bytes techo-capture-file)))
                   '(:todo t :link nil :tasks 0))
            (techo-promote-abandon file)
          (techo-sync-resume file))))
    (when (string-search (concat "* TODO " techo-e2e-kills-errand "\n") (techo-e2e-bytes file))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) nil)))
        (with-current-buffer (find-file-noselect file)
          (goto-char (point-min))
          (search-forward techo-e2e-kills-errand)
          (techo-promote (point))
          (kill-buffer))))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-promotion-end (items)
  "Check the end of the 0k trip's promotion (slice M3c8b), ITEMS the feed's.
One Task in kcapture.org, its heading once, its Org ID kept beside its
node's; the link in kpromo.org once, naming the node, its own two IDs
there, and the TODO gone from it (slice M4b5); on the server the Task
made once, and the Note made once and replaced once, after the Task's
create; both at rest, agreed."
  (let* ((file (techo-e2e-kills-promote-file))
         (capture (techo-e2e-kills-capture-file))
         (note-org (nth 0 techo-e2e-kills-promotion-org-ids))
         (task-org (nth 1 techo-e2e-kills-promotion-org-ids))
         (note-id (techo-e2e-pair-id file note-org))
         (task-ids (techo-e2e-task-ids capture))
         (task-id (car task-ids))
         (link (concat "[[id:" task-id "][" techo-e2e-kills-errand "]]\n"))
         (text (techo-e2e-bytes file))
         (ops (lambda (id) (mapcar (lambda (i) (alist-get 'op i))
                                   (seq-filter (lambda (i) (equal (alist-get 'id i) id)) items))))
         (seq-of (lambda (id op) (alist-get 'seq (seq-find (lambda (i) (and (equal (alist-get 'id i) id)
                                                                            (equal (alist-get 'op i) op)))
                                                           items))))
         (note (techo-sync-record note-id)) (task (techo-sync-record task-id)))
    (techo-e2e-check "kills: one Task promoted, one link, the TODO gone from the Note"
      (and (= 1 (length task-ids)) note-id
           (equal (techo-e2e-pair-id capture task-org) task-id)
           (equal (list (plist-get note :org-id) (plist-get task :org-id)) (list note-org task-org))
           (string-suffix-p (concat "\n#+title: Kill promotion\nBefore.\n" link "* After\n") text)
           (not (string-search techo-e2e-kills-errand (string-replace link "" text)))
           (string-prefix-p (concat "* TODO " techo-e2e-kills-errand "\n:PROPERTIES:\n:ID: "
                                    task-org "\n:TECHO_ID: " task-id "\n")
                            (techo-e2e-subtree capture task-id)))
      task-ids text (techo-e2e-bytes capture))
    (techo-e2e-check "kills: the Task made once, the Note made once and replaced once, after it"
      (and (equal (funcall ops task-id) '("create"))
           (equal (funcall ops note-id) '("create" "update"))
           (< (funcall seq-of task-id "create") (funcall seq-of note-id "update"))
           (equal (alist-get 'body (techo-e2e-node note-id)) (concat "Before.\n" link "* After\n")))
      (funcall ops task-id) (funcall ops note-id))
    (techo-e2e-check "kills: the promoted Task and its Note at rest, agreed"
      (and (eq (plist-get note :state) 'idle) (eq (plist-get task :state) 'idle)
           (null (plist-get note :promotion)) (null (plist-get note :dependency))
           (techo-e2e-agreed-p file note-id)
           (techo-e2e-task-agreed-p capture task-id))
      note task)
    (list note-id task-id)))

(defun techo-e2e-kills-arrive-file ()
  "Return the path of the 0k trip's capture file for Tasks made elsewhere (M3c8c)."
  (techo-e2e-file "karrive.org"))

(defun techo-e2e-kills-arrival-id ()
  "Return the ID of the other device's Task in the 0k trip (slice M3c8c).
Made once for the trip, and kept in a file of its directory: the
server is the sweep's, so each kill point's trip makes its own."
  (let ((file (expand-file-name "arrival-id" (techo-e2e-getenv "DIR"))))
    (unless (file-exists-p file)
      (write-region (techo-sync-uuid (truncate (* 1000 (float-time)))) nil file nil 'silent))
    (with-temp-buffer (insert-file-contents file) (buffer-string))))

(defconst techo-e2e-kills-arrival-title (concat "Kill arrival " techo-e2e-scripts)
  "The title of the Task the other device makes in the 0k trip (slice M3c8c).")

(defun techo-e2e-kills-arrival ()
  "The 0k trip's arrival (slice M3c8c), each step done again unless it is done.
karrive.org, `techo-capture-file', is enrolled as a Task file, F9's
question answered no; the other device makes a Task, once; a poll
appends it.  A kill between the write-start marker and the append
leaves it missing, never appended again (C5): the person forgets it,
outside its Tasks, and the other device changes it, whose item then
appends it."
  (let ((techo-capture-file (techo-e2e-kills-arrive-file))
        (id (techo-e2e-kills-arrival-id)))
    (unless (file-exists-p techo-capture-file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region "#+title: Kill arrivals\n" nil techo-capture-file nil 'silent)))
    (unless (techo-sync--task-file-p techo-capture-file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
                   ((symbol-function 'y-or-n-p) (lambda (_) nil)))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       techo-capture-file)
      (techo-e2e-kills-wait))
    (unless (equal (alist-get 'id (techo-e2e-node id)) id)
      (let ((answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                     `((kind . "task") (title . ,techo-e2e-kills-arrival-title)
                                       (body . "A line.\n") (content_type . "text/org")
                                       (props . ((status . "TODO"))))
                                     (list (cons "If-None-Match" "*")))))
        (techo-e2e-check "kills: the other device makes a Task"
          (eql (plist-get answer :status) 201)
          answer)))
    ;; Killed after the marker, before the append: held missing.  The
    ;; person forgets it, and the other device's change of it appends it.
    ;; A file says the forget began, so a kill at its commit still leads
    ;; to the change.
    (let ((record (techo-sync-record id))
          (forgot (expand-file-name "arrival-forgotten" (techo-e2e-getenv "DIR"))))
      (when (and (plist-get record :missing)
                 (not (member id (techo-e2e-task-ids techo-capture-file))))
        (write-region "forgotten\n" nil forgot nil 'silent)
        (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "all of them")))
          (with-current-buffer (find-file-noselect techo-capture-file)
            (goto-char (point-min))
            (techo-sync-forget techo-capture-file nil (point))
            (kill-buffer))))
      (when (and (file-exists-p forgot) (eql (alist-get 'revision (techo-e2e-node id)) 1))
        (techo-e2e-edit-task id techo-e2e-kills-arrival-title "Another line.\n"
                             '((status . "TODO")))))
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-contact-arrive-file ()
  "Return the path of the 0k trip's contacts file (slice M3d8b)."
  (techo-e2e-file "kcarrive.org"))

(defun techo-e2e-kills-contact-arrival-id ()
  "Return the ID of the other device's Contact in the 0k trip (slice M3d8b).
Made once for the trip, and kept in a file of its directory, as the
Task's is (`techo-e2e-kills-arrival-id')."
  (let ((file (expand-file-name "contact-arrival-id" (techo-e2e-getenv "DIR"))))
    (unless (file-exists-p file)
      (write-region (techo-sync-uuid (truncate (* 1000 (float-time)))) nil file nil 'silent))
    (with-temp-buffer (insert-file-contents file) (buffer-string))))

(defconst techo-e2e-kills-contact-arrival-title (concat "Kill contact arrival " techo-e2e-scripts)
  "The title of the Contact the other device makes in the 0k trip (slice M3d8b).")

(defconst techo-e2e-kills-contact-arrival-props
  '((emails (e1 (address . "arrive@example.com")))
    (phones (p1 (number . "+1 555 0197") (features (mobile . t)))))
  "The props of the Contact the other device makes in the 0k trip (slice M3d8b).")

(defun techo-e2e-kills-contact-arrival ()
  "The 0k trip's Contact arrival (slice M3d8b), each step done again unless done.
kcarrive.org, `techo-contacts-file', is enrolled as a Contact file; the
other device makes a Contact, once; a poll appends it.  A kill between
the write-start marker and the append leaves it missing, never
appended again (C5): the person forgets it, outside its Contacts, and
the other device changes it, whose item then appends it."
  (let ((techo-contacts-file (techo-e2e-kills-contact-arrive-file))
        (id (techo-e2e-kills-contact-arrival-id)))
    (unless (file-exists-p techo-contacts-file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region "#+title: Kill contact arrivals\n" nil techo-contacts-file nil 'silent)))
    (unless (techo-sync--contact-file-p techo-contacts-file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "contacts")))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       techo-contacts-file)
      (techo-e2e-kills-wait))
    (unless (equal (alist-get 'id (techo-e2e-node id)) id)
      (let ((answer (techo-e2e-other "PUT" (concat "/v1/nodes/" id)
                                     `((kind . "contact") (title . ,techo-e2e-kills-contact-arrival-title)
                                       (body . "") (content_type . "text/org")
                                       (props . ,techo-e2e-kills-contact-arrival-props))
                                     (list (cons "If-None-Match" "*")))))
        (techo-e2e-check "kills: the other device makes a Contact"
          (eql (plist-get answer :status) 201)
          answer)))
    ;; Killed after the marker, before the append: held missing.  The
    ;; person forgets it, and the other device's change of it appends it.
    (let ((record (techo-sync-record id))
          (forgot (expand-file-name "contact-arrival-forgotten" (techo-e2e-getenv "DIR"))))
      (when (and (plist-get record :missing)
                 (not (member id (techo-e2e-task-ids techo-contacts-file))))
        (write-region "forgotten\n" nil forgot nil 'silent)
        (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "all of them")))
          (with-current-buffer (find-file-noselect techo-contacts-file)
            (goto-char (point-min))
            (techo-sync-forget techo-contacts-file nil (point))
            (kill-buffer))))
      (when (and (file-exists-p forgot) (eql (alist-get 'revision (techo-e2e-node id)) 1))
        (techo-e2e-edit-contact id techo-e2e-kills-contact-arrival-title
                                techo-e2e-kills-contact-arrival-props "A line.\n")))
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-contact-arrival-end ()
  "Check the end of the 0k trip's Contact arrival (slice M3d8b); return its ID.
kcarrive.org holds the Contact the other device made, its heading
once, its block the server's props, at rest on the server's revision,
agreed; every change of it on the server is the other device's."
  (let* ((file (techo-e2e-kills-contact-arrive-file)) (id (techo-e2e-kills-contact-arrival-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id))
         (block (techo-e2e-contact-block file id))
         (items (seq-filter (lambda (i) (equal (alist-get 'id i) id))
                            (append (alist-get 'items (techo-http-json
                                                       (techo-e2e-other
                                                        "GET" "/v1/changes?limit=100")))
                                    nil))))
    (techo-e2e-check "kills: the Contact made on the other device is appended once, its props \
whole, at rest, agreed"
      (and (equal (techo-e2e-task-ids file) (list id))
           (string-prefix-p (concat "* " techo-e2e-kills-contact-arrival-title "\n:PROPERTIES:\n:ID: "
                                    id "\n:TECHO_KIND: contact\n")
                            (techo-e2e-subtree file id))
           block
           (techo-note--json-equal (json-parse-string block :object-type 'alist :null-object :null
                                                      :false-object :false)
                                   (alist-get 'props node))
           (eq (plist-get record :state) 'idle)
           (null (plist-get record :intent)) (null (plist-get record :missing))
           (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-bytes file) record node)
    (techo-e2e-check "kills: no change of the Contact on the server is this device's"
      (and items (cl-every (lambda (i) (eq (alist-get 'request i) :null)) items))
      items)
    id))

(defun techo-e2e-kills-their-link ()
  "As the other device, link karrive.org's Task to kill.org, once (slice M3d5).
Then a poll brings the link item.  The link survives to the trip's end,
so the store's edges have one to agree on (`techo-e2e-kills-edges-end')."
  (let ((task (techo-e2e-kills-arrival-id)) (id (techo-e2e-kills-id)))
    (unless (equal (techo-e2e-links-of task) (list (cons "mentions" id)))
      (techo-e2e-check "kills: the other device links its Task to kill.org"
        (memql (techo-e2e-other-link "PUT" task "mentions" id) '(200 201))))
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-feed-ids ()
  "Return the ID of every node in the feed, as the other device pages it whole."
  (let ((ids nil) (cursor nil) (more t))
    (while more
      (let* ((json (techo-http-json
                    (techo-e2e-other "GET" (concat "/v1/changes?limit=100"
                                                   (if cursor (concat "&after=" cursor) "")))))
             (items (append (alist-get 'items json) nil)))
        (dolist (item items) (push (alist-get 'id item) ids))
        (setq cursor (alist-get 'cursor json)
              more (and items (< (alist-get 'seq (car (last items)))
                                 (alist-get 'seq (alist-get 'latest json)))))))
    (seq-uniq (nreverse ids))))

(defun techo-e2e-kills-edges-end ()
  "Check the store's links are the server's, for every node of the feed.
Slice M3d5.  The feed is paged whole (`techo-e2e-feed-ids'), and each
node's links too.  And no replay is owed: it finished, killed or not.
Return the nodes' IDs."
  (let ((ids (techo-e2e-feed-ids)))
    (techo-e2e-check "kills: the store's links are the server's, for every node, the replay done"
      (and (null (techo-e2e-edges-agree ids)) (null (techo-store-replay techo-sync--store)))
      (techo-e2e-edges-agree ids) (techo-store-replay techo-sync--store))
    ids))

(defun techo-e2e-kills-arrival-end ()
  "Check the end of the 0k trip's arrival (slice M3c8c); return the Task's ID.
karrive.org holds the Task the other device made, its heading once, at
rest on the server's revision, agreed; every change of it on the
server is the other device's: none is this device's."
  (let* ((file (techo-e2e-kills-arrive-file)) (id (techo-e2e-kills-arrival-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id))
         (items (seq-filter (lambda (i) (equal (alist-get 'id i) id))
                            (append (alist-get 'items (techo-http-json
                                                       (techo-e2e-other
                                                        "GET" "/v1/changes?limit=100")))
                                    nil))))
    (techo-e2e-check "kills: the Task made on the other device is appended once, at rest, agreed"
      (and (equal (techo-e2e-task-ids file) (list id))
           (string-prefix-p (concat "* TODO " techo-e2e-kills-arrival-title "\n:PROPERTIES:\n:ID: "
                                    id "\n")
                            (techo-e2e-subtree file id))
           (eq (plist-get record :state) 'idle)
           (null (plist-get record :intent)) (null (plist-get record :missing))
           (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
           (equal (plist-get (plist-get (techo-sync--node-project record (techo-e2e-bytes file))
                                        :value)
                             :body)
                  (alist-get 'body node))
           (techo-e2e-task-agreed-p file id))
      (techo-e2e-bytes file) record node)
    (techo-e2e-check "kills: no change of it on the server is this device's"
      (and items (cl-every (lambda (i) (eq (alist-get 'request i) :null)) items))
      items)
    id))

(defun techo-e2e-kills-end ()
  "Check the end: one node, its final text on the server and in the file.
The remote edit is in the file, the record at rest, nothing stopped,
nothing still to settle since the feed started again, the cursor at
the feed's end; and no write of this session met a 412."
  (let* ((id (techo-e2e-kills-id))
         (node (techo-e2e-node id))
         (task-ids (techo-e2e-task-ids (techo-e2e-kills-tasks-file)))
         (task-id (car task-ids))
         (items (append (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" "/v1/changes?limit=100")))
                        nil))
         (latest (techo-http-json (techo-e2e-other "GET" "/v1/changes/latest")))
         (value (techo-e2e-kills-value))
         (record (techo-sync-record id))
         ;; Slice M3c8b: the promotion's Note and Task.
         (promoted (techo-e2e-kills-promotion-end items))
         ;; Slice M3c8c: the Task the other device made.
         (arrived (techo-e2e-kills-arrival-end))
         ;; Slice M3d8: the Contact.
         (contact (techo-e2e-kills-contact-end))
         ;; Slice M3d8b: the Contact the other device made.
         (contact-arrived (techo-e2e-kills-contact-arrival-end))
         ;; Slice M3e7: the Task archived and moved back.
         (shelved (techo-e2e-kills-archive-end items)))
    ;; Slice M4b2: one node ID put beside its Org ID, whatever was cut.
    (techo-e2e-check "kills: kill.org has its Org ID as it was, and its node's once beside it"
      (and id (equal id (techo-e2e-pair-id (techo-e2e-file "kill.org") techo-e2e-kills-org-id))
           (equal (plist-get record :org-id) techo-e2e-kills-org-id)
           (string-search "\n:ROAM_ALIASES: larder\n" (techo-e2e-bytes (techo-e2e-file "kill.org"))))
      id record (techo-e2e-bytes (techo-e2e-file "kill.org")))
    ;; Slice M3d4: kill.org's link to its Task.
    (techo-e2e-kills-links-end id task-id items)
    (techo-e2e-check "kills: exactly the Note and the Task on the server, each created once"
      (and (equal (sort (seq-uniq (mapcar (lambda (i) (alist-get 'id i)) items)) #'string<)
                  (sort (append (list id task-id arrived contact contact-arrived shelved)
                                promoted)
                        #'string<))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) id)))
                           items))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) task-id)))
                           items)))
      items)
    ;; Slice M3c4: one Task for its one heading, made once and replaced
    ;; once; slice M3c5: the other device's edit written into it, once;
    ;; slice M3c6: marked DONE here, its command applied once.
    (let ((task (techo-e2e-node task-id)) (record (techo-sync-record task-id))
          (value (plist-get (techo-sync--node-project
                             (techo-sync-record task-id)
                             (techo-e2e-bytes (techo-e2e-kills-tasks-file)))
                            :value)))
      (techo-e2e-check "kills: one Task for its heading, made once, replaced once, edited \
there once, done once"
        (and (= 1 (length task-ids))
             (equal (list (alist-get 'kind task) (alist-get 'body task) (alist-get 'revision task)
                          (alist-get 'status (alist-get 'props task)))
                    (list "task" techo-e2e-kills-task-remote 4 "DONE"))
             (= 4 (seq-count (lambda (i) (equal (alist-get 'id i) task-id)) items))
             (= 1 (seq-count (lambda (i) (and (equal (alist-get 'id i) task-id)
                                              (equal (alist-get 'op i) "done")))
                             items)))
        task-ids task items)
      (techo-e2e-check "kills: the Task's heading holds the other device's edit, and DONE"
        (and (equal (plist-get value :body) techo-e2e-kills-task-remote)
             (equal (car (techo-sync--finished value)) "DONE"))
        value)
      (techo-e2e-check "kills: the Task's record is at rest, its heading agreed"
        (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
             (eq (plist-get record :shape) 'heading)
             (eql (plist-get (plist-get record :base) :revision) 4)
             (equal (techo-sync--server-status record) "DONE")
             (null (plist-get record :move))
             (techo-e2e-task-agreed-p (techo-e2e-kills-tasks-file) task-id)
             (not (or (plist-get record :in-flight) (plist-get record :owed)
                      (plist-get record :given-up) (plist-get record :stopped)
                      (plist-get record :settle) (plist-get record :review))))
        record))
    (techo-e2e-check "kills: the server holds the final text"
      (and (equal (alist-get 'title node) (car techo-e2e-kills-remote))
           (equal (alist-get 'body node) (cdr techo-e2e-kills-remote)))
      node)
    (techo-e2e-check "kills: the file holds the server's text, the remote edit in it"
      (and (equal (plist-get value :id) id)
           (equal (plist-get value :title) (alist-get 'title node))
           (equal (plist-get value :body) (alist-get 'body node)))
      value)
    (techo-e2e-check "kills: the record is at rest at the server's revision"
      (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
           (not (techo-sync-pending-p record))
           (not (or (plist-get record :in-flight) (plist-get record :owed)
                    (plist-get record :given-up) (plist-get record :stopped)
                    (plist-get record :settle) (plist-get record :review))))
      record)
    (techo-e2e-check "kills: the feed is not stopped, its cursor at the feed's end"
      (and (null (techo-sync-feed-stop))
           (eql (techo-sync-field :seq) (alist-get 'seq latest)))
      (techo-sync-feed-stop) (techo-sync-field :seq) latest)
    ;; Since M2b3 a write against an old base meets a 412 and is merged,
    ;; so the end alone would not show it: none goes.
    (techo-e2e-check "kills: no write went against an old base: none met a 412"
      (cl-notany (lambda (r) (eql (plist-get r :status) 412)) techo-sync-requests)
      (techo-e2e-since 0))))

(defun techo-e2e-kills-trash-file (&optional trash)
  "Return the path of kt.org, the trash trip's Note; with TRASH, its trash file's."
  (concat (techo-e2e-file "kt.org") (if trash "_trash" "")))

(defconst techo-e2e-kills-trash-plain
  (concat "#+title: Kill trash " techo-e2e-scripts "\n* body\n")
  "The text of kt.org before its enrolment.")

(defconst techo-e2e-kills-trash-line "* held while it was trashed\n"
  "The line the person adds to kt.org while the server has it in its trash (M3a4).")

(defun techo-e2e-kills-trash-text (id)
  "Return kt.org's text at the end, node ID's: enrolment's drawer, no tags line.
And the person's line, held while the Note was trashed, then sent
\(slice M3a4).  A change of state writes nothing, and a merge that
keeps the save neither, so the end holds these bytes."
  (format ":PROPERTIES:\n:ID: %s\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n:END:\n%s%s"
          id techo-e2e-kills-trash-plain techo-e2e-kills-trash-line))

(defun techo-e2e-kills-trash-id ()
  "Return the ID of kt.org, from the file or from its local trash; or nil."
  (let ((file (seq-find #'file-exists-p (list (techo-e2e-kills-trash-file)
                                             (techo-e2e-kills-trash-file t)))))
    (and file (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-step (id state revision route)
  "Put node ID away by ROUTE when the server has it in STATE at REVISION.
As the other device; each step reads the server's state first, so a
run after a kill does again only what is not done yet."
  (let ((node (techo-e2e-node id)))
    (when (and (equal (alist-get 'state node) state)
               (eql (alist-get 'revision node) revision))
      (techo-e2e-check (format "kills: the other device's %s" route)
        (memql (techo-e2e-put-away id route) '(200 204))))))

(defun techo-e2e-kills-trash-trip ()
  "The trash trip (M2d1), each step done again unless it is done.
Log in; make kt.org, its drawer whole, and enrol and save it, which
creates it; the other device trashes it, and a poll moves it to
kt.org_trash; untrashes it, and a poll moves it back.  The other
device trashes it again; the person adds a line, once, before a poll:
its PUT meets a 412, the head is read, trashed, and the edit is held;
untrashed, a poll tells, and a resume sends it, which lands (slice
M3a4).  Then the other device trashes and deletes it, and a poll moves
it to its trash again, gone and purged.  Then rd.org's restore
\(`techo-e2e-kills-restore-trip'), and kp.org re-keyed and kq.org kept
here only (`techo-e2e-kills-rekey-trip', slice M3e2), kh.org put away
from here (`techo-e2e-kills-away-trip', slice M3e4), and kf.org, a
folder, purged from here (`techo-e2e-kills-folder-trip', slice M3e5)."
  (let ((file (techo-e2e-kills-trash-file)) (id nil))
    (techo-e2e-check "kills: signed in"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password)) 'signed-in)
      techo-sync-log)
    (techo-e2e-kills-wait)
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,(techo-e2e-password))
                                     (name . "other device")))))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (make-directory (file-name-directory file) t)
    (unless (techo-e2e-kills-trash-id)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region techo-e2e-kills-trash-plain nil file nil 'silent)))
    ;; Made once: once it has a record, kt.org is the trash trip's, and
    ;; may be in its trash.  Enrolment gives it its drawer.
    (unless (and (techo-e2e-kills-trash-id) (techo-sync-record (techo-e2e-kills-trash-id)))
      (with-current-buffer (find-file-noselect file)
        (techo-sync-enrol)
        (set-buffer-modified-p t)
        (save-buffer)
        (kill-buffer)))
    (techo-e2e-kills-wait)
    (setq id (techo-e2e-kills-trash-id))
    (techo-e2e-kills-step id "active" 1 "trash")
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-step id "trashed" 2 "untrash")
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    ;; An edit held for the server's trash, then sent (slice M3a4).
    (techo-e2e-kills-step id "active" 3 "trash")
    (let ((marker (expand-file-name "held-line" (techo-e2e-getenv "DIR"))))
      (if (file-exists-p marker)
          (techo-e2e-check "kills: the client lost the person's line in kt.org"
            (seq-some (lambda (f) (and (file-exists-p f)
                                       (string-search techo-e2e-kills-trash-line (techo-e2e-bytes f))))
                      (list file (techo-e2e-kills-trash-file t))))
        (techo-e2e-kills-visit (lambda ()
                                 (goto-char (point-max))
                                 (insert techo-e2e-kills-trash-line)
                                 (write-region "saved\n" nil marker nil 'silent))
                               file)))
    (techo-e2e-kills-wait)
    (techo-e2e-kills-step id "trashed" 4 "untrash")
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    (when (file-exists-p file) (techo-sync-resume file))
    (techo-e2e-kills-wait)
    (let ((node (techo-e2e-node id)))
      (when (and (eql (alist-get 'revision node) 6) (equal (alist-get 'state node) "active"))
        (techo-e2e-check "kills: kt.org's held edit landed, once untrashed and resumed"
          (string-suffix-p techo-e2e-kills-trash-line (alist-get 'body node))
          node)))
    (techo-e2e-kills-step id "active" 6 "trash")
    (techo-e2e-kills-step id "trashed" 7 "delete")
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-restore-trip)
    ;; Slice M3e2: kp.org re-keyed, kq.org kept here only.
    (techo-e2e-kills-rekey-trip)
    ;; Slice M3e4: kh.org trashed, untrashed, trashed and purged from here.
    (techo-e2e-kills-away-trip)
    ;; Slice M3e5: kf.org, a folder, purged from here, its node moved out.
    (techo-e2e-kills-folder-trip)))

(defun techo-e2e-kills-restore-file ()
  "Return the path of rd.org, the restore's Note in the trash trip (M2d2)."
  (techo-e2e-file "rd.org"))

(defconst techo-e2e-kills-restore-plain
  (concat "#+title: Kill restore " techo-e2e-scripts "\n* body\n")
  "The text of rd.org before its enrolment.")

(defconst techo-e2e-kills-restore-remote
  (cons (concat "Kill restore, edited " techo-e2e-scripts) "* edited while deleted here\n")
  "The other device's title and body for rd.org, while it is deleted here.")

(defun techo-e2e-kills-restore-mark ()
  "Return the mark of rd.org's deletion here, a file holding its ID."
  (expand-file-name "rd-deleted" (techo-e2e-getenv "DIR")))

(defun techo-e2e-kills-restore-id ()
  "Return rd.org's ID, from the file or, once deleted, from its mark; or nil."
  (let ((file (techo-e2e-kills-restore-file)) (mark (techo-e2e-kills-restore-mark)))
    (cond ((file-exists-p mark) (with-temp-buffer (insert-file-contents mark) (buffer-string)))
          ((file-exists-p file)
           (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id)))))

(defun techo-e2e-kills-restore-trip ()
  "Take rd.org through its restore (M2d2), each step again unless done.
Made by enrolment and saved, which creates it; deleted here, once,
its ID kept in a mark first; the other device edits it, once, by its
revision, so the restore's write is the only way the edit reaches the
file; restored while it is not there; a poll."
  (let ((file (techo-e2e-kills-restore-file)) (mark (techo-e2e-kills-restore-mark)))
    (unless (or (file-exists-p file) (file-exists-p mark))
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region techo-e2e-kills-restore-plain nil file nil 'silent)))
    (unless (and (techo-e2e-kills-restore-id) (techo-sync-record (techo-e2e-kills-restore-id)))
      (with-current-buffer (find-file-noselect file)
        (techo-sync-enrol)
        (set-buffer-modified-p t)
        (save-buffer)
        (kill-buffer)))
    (techo-e2e-kills-wait)
    (unless (file-exists-p mark)
      ;; The mark first: a kill cannot fall between it and the deletion.
      (with-temp-file mark (insert (techo-e2e-kills-restore-id)))
      (delete-file file))
    (let ((id (techo-e2e-kills-restore-id)))
      (when (eql (alist-get 'revision (techo-e2e-node id)) 1)
        (techo-e2e-edit id (car techo-e2e-kills-restore-remote)
                        (cdr techo-e2e-kills-restore-remote))))
    (unless (file-exists-p file)
      (techo-e2e-check "kills: rd.org's restore is asked" (techo-restore-local-copy file)))
    (techo-e2e-kills-wait)
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-restore-end ()
  "Check rd.org's end: restored, enrolment's drawer and the other device's edit.
The server holds that edit at revision 2.  The record rests on it,
nothing undecided, the file enrolled; no temporary file is left beside
it.  A restore dropped at a kill would leave the record on revision 1."
  (let* ((file (techo-e2e-kills-restore-file)) (id (techo-e2e-kills-restore-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id)))
    (techo-e2e-check "kills: rd.org holds the other device's edit, under enrolment's drawer"
      (and id (equal (techo-e2e-bytes file)
                     (format ":PROPERTIES:\n:ID: %s\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: \
text/org\n:END:\n#+title: %s\n%s" id (car techo-e2e-kills-restore-remote)
                             (cdr techo-e2e-kills-restore-remote)))
           (equal (alist-get 'title node) (car techo-e2e-kills-restore-remote))
           (eql (alist-get 'revision node) 2)
           (null (directory-files (file-name-directory file) nil "\\`\\.techo-write-")))
      id node)
    (techo-e2e-check "kills: rd.org's record is at rest at the server's revision, nothing undecided"
      (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
           (not (techo-sync-pending-p record))
           (not (or (plist-get record :intent) (plist-get record :stopped)
                    (plist-get record :in-flight) (plist-get record :settle)
                    (plist-get record :gone) (plist-get record :behind)))
           (member (file-truename file) (techo-sync-field :enrolled)))
      record)))

;; The re-key's part of the trash trip (slice M3e2): kp.org re-keyed and
;; kq.org kept here only, each deleted on the other device while it
;; holds an edit, so the kill sweep falls at the re-key's intent, its
;; write, its acknowledgement and N's create.

(defconst techo-e2e-kills-rekey-line "* written while it was deleted elsewhere\n"
  "The line the person adds to kp.org and kq.org once the other device purged them.")

(defun techo-e2e-kills-rekey-id (file)
  "Return the Org ID in FILE's drawer, O's whether re-keyed or not; or nil."
  (and (file-exists-p file)
       (let ((text (techo-e2e-bytes file)))
         (and (string-match "^:ID: \\([0-9a-f-]+\\)$" text) (match-string 1 text)))))

(defun techo-e2e-kills-rekey-trip ()
  "Take kp.org through a re-key and kq.org a keep-local, each step once.
Each made by enrolment and saved, which creates it; the other device
trashes and deletes it, by its revision; the person adds a line to
each, once, and saves: its PUT meets the 404 of a node gone for good,
Dead, offered the choice; a poll shows the purge.  kp.org is re-keyed
unless it is, and kq.org kept here unless it is; kq.org is saved again,
once, which sends nothing; a poll."
  (let ((files (list (techo-e2e-file "kp.org") (techo-e2e-file "kq.org"))))
    (dolist (file files)
      (unless (file-exists-p file)
        (let ((coding-system-for-write 'utf-8-unix))
          (write-region (format "#+title: Kill %s %s\n* body\n" (file-name-base file)
                                techo-e2e-scripts)
                        nil file nil 'silent)))
      (unless (and (techo-e2e-kills-rekey-id file)
                   (techo-sync-record (techo-e2e-kills-rekey-id file)))
        (with-current-buffer (find-file-noselect file)
          (techo-sync-enrol)
          (set-buffer-modified-p t)
          (save-buffer)
          (kill-buffer))))
    (techo-e2e-kills-wait)
    (dolist (file files)
      (let ((id (techo-e2e-kills-rekey-id file)))
        (techo-e2e-kills-step id "active" 1 "trash")
        (techo-e2e-kills-step id "trashed" 2 "delete")))
    (dolist (file files)
      (let ((marker (expand-file-name (concat (file-name-base file) "-edited")
                                      (techo-e2e-getenv "DIR"))))
        (if (file-exists-p marker)
            (techo-e2e-check (format "kills: the client lost the person's line in %s"
                                     (file-name-nondirectory file))
              (string-search techo-e2e-kills-rekey-line (techo-e2e-bytes file)))
          (techo-e2e-kills-visit (lambda ()
                                   (goto-char (point-max))
                                   (insert techo-e2e-kills-rekey-line)
                                   (write-region "saved\n" nil marker nil 'silent))
                                 file))))
    (techo-e2e-kills-wait)
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    (let ((kp (car files)) (kq (cadr files)))
      (unless (plist-get (techo-sync-record (techo-e2e-kills-rekey-id kp)) :rekeyed)
        (techo-rekey kp))
      (techo-e2e-kills-wait)
      (unless (techo-sync-kept-local-p (techo-sync-record (techo-e2e-kills-rekey-id kq)))
        (techo-keep-local kq))
      (let ((marker (expand-file-name "kq-kept" (techo-e2e-getenv "DIR"))))
        (unless (file-exists-p marker)
          (techo-e2e-kills-visit (lambda ()
                                   (goto-char (point-max))
                                   (insert "* kept\n")
                                   (write-region "saved\n" nil marker nil 'silent))
                                 kq))))
    (techo-e2e-kills-wait)
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-rekey-end ()
  "Check the re-key's end in the trash trip: kp.org's new node, kq.org kept.
kp.org's drawer keeps `ID' O and holds `TECHO_ID' N once, and the
person's line; the server holds N, made once and written no more,
holding that line, and no other node of kp.org's text; O is gone, its
record re-keyed to N, its intent decided; N's record is kp.org's, at
rest on revision 1, agreed.  kq.org is kept here only, its lines in
it, nothing of it out or owed, its node gone on the server."
  (let* ((kp (techo-e2e-file "kp.org")) (kq (techo-e2e-file "kq.org"))
         (o (techo-e2e-kills-rekey-id kp)) (q (techo-e2e-kills-rekey-id kq))
         (old (techo-sync-record o)) (new (plist-get old :rekeyed))
         (record (and new (techo-sync-record new))) (node (and new (techo-e2e-node new)))
         (bytes (techo-e2e-bytes kp))
         (title (concat "Kill kp " techo-e2e-scripts))
         (items (append (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" "/v1/changes?limit=100")))
                        nil)))
    (techo-e2e-check "kills: kp.org keeps ID O, holds TECHO_ID N once, and the person's line"
      (and new (string-search (concat ":ID: " o "\n:TECHO_ID: " new "\n") bytes)
           (= 1 (techo-e2e-count ":TECHO_ID:" bytes))
           (string-suffix-p techo-e2e-kills-rekey-line bytes))
      bytes)
    (techo-e2e-check "kills: one new node holds kp.org's line, made once and written no more"
      (and (eql (alist-get 'revision node) 1)
           (string-suffix-p techo-e2e-kills-rekey-line (alist-get 'body node))
           (equal (mapcar (lambda (i) (alist-get 'op i))
                          (seq-filter (lambda (i) (equal (alist-get 'id i) new)) items))
                  '("create"))
           (= 1 (seq-count (lambda (i) (let ((n (alist-get 'node i)))
                                         (and (consp n) (equal (alist-get 'title n) title))))
                           items)))
      node items)
    (techo-e2e-check "kills: O is gone, its record re-keyed to N, nothing undecided"
      (and (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" o)) :status) 404)
           (null (plist-get old :intent))
           (not (or (plist-get old :in-flight) (plist-get old :owed))))
      old)
    (techo-e2e-check "kills: N's record is kp.org's, at rest on revision 1, agreed"
      (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) 1)
           (equal (plist-get record :rekey-of) o)
           (not (techo-sync-pending-p record))
           (equal (plist-get (techo-sync--record-of-file kp) :id) new)
           (not (or (plist-get record :intent) (plist-get record :stopped)
                    (plist-get record :in-flight) (plist-get record :given-up))))
      record)
    (let ((kept (techo-sync-record q)) (text (techo-e2e-bytes kq)))
      (techo-e2e-check "kills: kq.org is kept here only, its lines in it, nothing out or owed"
        (and (techo-sync-kept-local-p kept)
             (string-search techo-e2e-kills-rekey-line text) (string-suffix-p "* kept\n" text)
             (not (string-search ":TECHO_ID:" text))
             (not (or (plist-get kept :in-flight) (plist-get kept :owed) (plist-get kept :intent)))
             (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" q)) :status) 404))
        kept text))))

;; Trash, untrash and purge from here, in the trash trip (slice M3e4):
;; kh.org, so the kill sweep falls at each wish's commit, its request's
;; applied answer before it is taken, the answer's commit, and the file's
;; moves to and from its local trash.

(defun techo-e2e-kills-away-file (&optional trash)
  "Return the path of kh.org, put away from here; with TRASH, its trash file's."
  (concat (techo-e2e-file "kh.org") (if trash "_trash" "")))

(defconst techo-e2e-kills-away-plain
  (concat "#+title: Kill away " techo-e2e-scripts "\n* body\n")
  "The text of kh.org before its enrolment.")

(defun techo-e2e-kills-away-id ()
  "Return the ID of kh.org, from the file or from its local trash; or nil."
  (let ((file (seq-find #'file-exists-p (list (techo-e2e-kills-away-file)
                                             (techo-e2e-kills-away-file t)))))
    (and file (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-here (id state revision op)
  "Ask for OP on kh.org from here: node ID is in STATE at REVISION on the server.
And no step of OP is out or wished already, as after a kill: a run
after a kill asks only for what is not done yet, and nothing twice.
A purge is answered yes."
  (let ((node (techo-e2e-node id)) (record (techo-sync-record id)))
    (when (and (equal (alist-get 'state node) state)
               (eql (alist-get 'revision node) revision)
               (not (eq (plist-get record :life) op))
               (not (eq (techo-sync--step-op (plist-get record :move)) op)))
      (let ((file (seq-find #'file-exists-p (list (techo-e2e-kills-away-file)
                                                 (techo-e2e-kills-away-file t)))))
        (if (eq op 'purge)
            (ignore (techo-e2e-answering-yes (techo-purge file)))
          (funcall (if (eq op 'trash) #'techo-trash #'techo-untrash) file))))))

(defun techo-e2e-cut-to (id from to)
  "Move the subtree of the node ID from the file FROM to the end of TO, by hand.
Cut in FROM's buffer and pasted in TO's; TO is saved, then FROM."
  (let ((text nil))
    (with-current-buffer (find-file-noselect from)
      (let ((node (seq-find (lambda (node) (equal (plist-get node :id) id))
                            (techo-note-file-nodes (buffer-string)))))
        (when node
          (setq text (substring (buffer-string) (plist-get node :start) (plist-get node :end)))
          (delete-region (1+ (plist-get node :start)) (1+ (plist-get node :end)))))
      (when (and text (not (member id (techo-e2e-task-ids to))))
        (with-current-buffer (find-file-noselect to)
          (goto-char (point-max))
          (insert text)
          (save-buffer)
          (kill-buffer)))
      (set-buffer-modified-p t)
      (save-buffer)
      (kill-buffer))))

(defun techo-e2e-org-archive (file title)
  "Archive the heading TITLE names in FILE with Org, then save FILE."
  (with-current-buffer (find-file-noselect file)
    (goto-char (point-min))
    (search-forward title)
    (org-archive-subtree)
    (save-buffer)
    (kill-buffer))
  (let ((archive (find-buffer-visiting (concat file "_archive"))))
    (when archive (kill-buffer archive))))

(defun techo-e2e-archive-here ()
  "Archive from here (slice M3e7): two Tasks by Org, then a Note by command.
Wax and Dust in ar.org.  `org-archive-subtree' on Wax, ar.org saved: one
`POST .../archive', the server holds it archived.  Then on Dust: one
more, and nothing for Wax, whose subtree Org made a blank line longer.
Wax edited in the archive file: one `PUT', and it stays archived; a
title from the other device lands in its line there.  Its heading moved
back: one `POST .../unarchive', active.  A Note, an.org: `techo-archive'
and `techo-unarchive' send one `POST' each, the file where it was;
archived again, an edit of it is a `PUT', then an `unarchive'."
  (let* ((file (techo-e2e-write "away/ar.org"
                                (concat "#+title: Shelf\n#+TODO: TODO | DONE CANCELLED\n\
* TODO Wax " techo-e2e-scripts "\nThe car.\n* TODO Dust\n* Notes\nplain text\n")))
         (archive (concat file "_archive")) (wax nil) (dust nil) (mark nil) (before nil))
    (techo-e2e-enrol-tasks file)
    (techo-e2e-in-tasks file (lambda ()
                               (techo-e2e-enrol-heading "* TODO Wax")
                               (techo-e2e-enrol-heading "* TODO Dust")))
    (setq wax (car (techo-e2e-task-ids file)) dust (cadr (techo-e2e-task-ids file)))
    (setq mark (techo-e2e-mark))
    (techo-e2e-org-archive file "* TODO Wax")
    (techo-e2e-wait)
    (techo-e2e-check "archive: org-archive-subtree is one POST, the Task archived on the server"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/archive" 200)))
           (equal (techo-e2e-state wax) "archived")
           (equal (list (techo-e2e-task-ids file) (techo-e2e-task-ids archive))
                  (list (list dust) (list wax))))
      (techo-e2e-since mark) techo-sync-log)
    (setq mark (techo-e2e-mark) before (techo-e2e-bytes archive))
    (techo-e2e-org-archive file "* TODO Dust")
    (techo-e2e-wait)
    (techo-e2e-check "archive: a second Task archived sends its own POST, nothing for the first"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/archive" 200)))
           (equal (techo-e2e-state dust) "archived")
           ;; Org did change the first one's subtree.
           (string-prefix-p (concat before "\n") (techo-e2e-bytes archive)))
      (techo-e2e-since mark))
    (setq mark (techo-e2e-mark))
    (techo-e2e-in-tasks archive (lambda ()
                                  (search-forward "The car.")
                                  (replace-match "The van." t t)))
    (techo-e2e-check "archive: an edit in the archive file lands, and the Task stays archived"
      (and (equal (techo-e2e-since mark) '(("PUT" "/v1/nodes/ID" 200)))
           (string-prefix-p "The van." (alist-get 'body (techo-e2e-node wax)))
           (equal (techo-e2e-state wax) "archived"))
      (techo-e2e-since mark) (techo-e2e-node wax))
    (setq mark (techo-e2e-mark) before (techo-e2e-bytes archive))
    (let ((node (techo-e2e-node wax)))
      (techo-e2e-edit-task wax "Polish" (alist-get 'body node) (alist-get 'props node)))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "archive: a title from elsewhere lands in the archived heading alone"
      (and (equal (techo-e2e-bytes archive)
                  (string-replace (concat "* TODO Wax " techo-e2e-scripts) "* TODO Polish" before))
           (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark)))
      (techo-e2e-since mark) (techo-e2e-bytes archive))
    (setq mark (techo-e2e-mark))
    (techo-e2e-cut-to wax archive file)
    (techo-e2e-wait)
    (techo-e2e-check "archive: the heading moved back is one unarchive, the Task active"
      (and (equal (techo-e2e-since mark) '(("POST" "/v1/nodes/ID/unarchive" 200)))
           (equal (techo-e2e-state wax) "active")
           (equal (list (techo-e2e-task-ids file) (techo-e2e-task-ids archive))
                  (list (list wax) (list dust))))
      (techo-e2e-since mark) techo-sync-log)
    (setq mark (techo-e2e-mark))
    (techo-sync-poll)
    (techo-e2e-wait)
    (techo-e2e-check "archive: the feed's items for these steps send nothing"
      (cl-every (lambda (r) (equal (car r) "GET")) (techo-e2e-since mark))
      (techo-e2e-since mark))
    ;; Forgotten, each heading and then its file: the phases after count reads.
    (pcase-dolist (`(,file . ,title) (list (cons file "* TODO Polish") (cons archive "* TODO Dust")))
      (techo-e2e-in-tasks file (lambda ()
                                 (search-forward title)
                                 (techo-sync-forget file nil (point))))
      (techo-e2e-in-tasks file (lambda () (techo-sync-forget file nil (point)))))
    (techo-e2e-check "archive: forgotten, neither file is enrolled, the archive file no more one"
      (and (null (techo-sync-record wax)) (null (techo-sync-record dust))
           (null (techo-sync-field :archive-files))
           (not (member (file-truename archive) (techo-sync-field :enrolled))))
      (techo-sync-field :enrolled)))
  (let* ((id (techo-e2e-new-note "away/an.org" (techo-e2e-plain-text "Shelved")))
         (file (techo-e2e-file "away/an.org")) (text (techo-e2e-bytes file)) (mark nil))
    (dolist (step '((techo-archive "archive" "archived") (techo-unarchive "unarchive" "active")))
      (setq mark (techo-e2e-mark))
      (funcall (car step) file)
      (techo-e2e-wait)
      (techo-e2e-check (format "archive: a Note's %s is one POST, its file where it was"
                               (cadr step))
        (and (equal (techo-e2e-since mark)
                    (list (list "POST" (concat "/v1/nodes/ID/" (cadr step)) 200)))
             (equal (techo-e2e-state id) (nth 2 step)) (equal (techo-e2e-bytes file) text))
        (techo-e2e-since mark)))
    ;; Archived again, then edited: the edit brings it out (D8, slice M3e8a).
    (techo-archive file)
    (techo-e2e-wait)
    (setq mark (techo-e2e-mark))
    (techo-e2e-append "away/an.org" "* off the shelf")
    (techo-e2e-wait)
    (let ((node (techo-e2e-node id)))
      (techo-e2e-check "archive: an archived Note edited is one PUT, then one unarchive"
        (and (equal (techo-e2e-since mark)
                    '(("PUT" "/v1/nodes/ID" 200) ("POST" "/v1/nodes/ID/unarchive" 200)))
             (equal (alist-get 'state node) "active")
             (string-suffix-p "* off the shelf\n" (alist-get 'body node))
             (null (plist-get (techo-sync-record id) :life)))
        (techo-e2e-since mark) node))
    (techo-sync-forget file)))

(defun techo-e2e-kills-away-trip ()
  "Take kh.org through a trash, an untrash, a trash and a purge from here, once.
Made by enrolment and saved, which creates it; then each step asked for
by the server's state, a poll after each, which moves the file."
  (let ((file (techo-e2e-kills-away-file)))
    (unless (techo-e2e-kills-away-id)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region techo-e2e-kills-away-plain nil file nil 'silent)))
    (unless (and (techo-e2e-kills-away-id) (techo-sync-record (techo-e2e-kills-away-id)))
      (with-current-buffer (find-file-noselect file)
        (techo-sync-enrol)
        (set-buffer-modified-p t)
        (save-buffer)
        (kill-buffer)))
    (techo-e2e-kills-wait)
    (let ((id (techo-e2e-kills-away-id)))
      (dolist (step '(("active" 1 trash) ("trashed" 2 untrash) ("active" 3 trash)
                      ("trashed" 4 purge)))
        (apply #'techo-e2e-kills-here id step)
        (techo-e2e-kills-wait)
        (techo-sync-poll)
        (techo-e2e-kills-wait)))))

(defun techo-e2e-kills-away-end ()
  "Check kh.org's end: purged from here, its text kept in its trash file.
The server holds no node; kh.org is absent and kh.org_trash holds its
text; the record is purged from here, offered nothing, nothing of it
out, owed or undecided, its file not enrolled.  The server took one
trash and one untrash of it at each revision, by the feed's items."
  (let* ((id (techo-e2e-kills-away-id))
         (record (techo-sync-record id))
         (items (append (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" "/v1/changes?limit=100")))
                        nil)))
    (techo-e2e-check "kills: kh.org is absent, kh.org_trash holds its text"
      (and id (not (file-exists-p (techo-e2e-kills-away-file)))
           (equal (techo-e2e-bytes (techo-e2e-kills-away-file t))
                  (format ":PROPERTIES:\n:ID: %s\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: \
text/org\n:END:\n%s" id techo-e2e-kills-away-plain)))
      id)
    (techo-e2e-check "kills: kh.org's node is gone on the server, by our purge"
      (and (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" id)) :status) 404)
           (equal (mapcar (lambda (i) (alist-get 'op i))
                          (seq-filter (lambda (i) (equal (alist-get 'id i) id)) items))
                  '("create" "trash" "untrash" "trash" "purge")))
      items)
    (techo-e2e-check "kills: kh.org's record is purged from here, offered nothing, nothing undecided"
      (and (techo-sync--purged-here-p record) (plist-get record :purged)
           (null (techo-sync-rekey-offer record)) (null (plist-get record :life))
           (not (or (plist-get record :intent) (plist-get record :stopped)
                    (plist-get record :in-flight) (plist-get record :owed)))
           (not (member (file-truename (techo-e2e-kills-away-file)) (techo-sync-field :enrolled))))
      record)))

;; A folder's purge from here, in the trash trip (slice M3e5): kf.org, a
;; Project filed in kg.org, holds kc.org, a Note.  The kill sweep falls at
;; the question's commit, each move-children call's commit, its applied
;; answer before it is taken, its answer's commit, the trash's and the
;; DELETE's, the file's move to its local trash, and the re-check's read.

(defun techo-e2e-kills-folder-file (name &optional trash)
  "Return the path of NAME, kg.org, kf.org or kc.org; with TRASH, its trash file's."
  (concat (techo-e2e-file name) (if trash "_trash" "")))

(defun techo-e2e-kills-folder-id (name)
  "Return the ID in NAME's drawer, from the file or from its local trash; or nil."
  (let ((file (seq-find #'file-exists-p (list (techo-e2e-kills-folder-file name)
                                             (techo-e2e-kills-folder-file name t)))))
    (and file (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-folder-made (name text)
  "Make NAME from TEXT, a whole drawer's, and enrol it, unless its record is made."
  (let ((file (techo-e2e-kills-folder-file name)))
    (unless (techo-e2e-kills-folder-id name)
      (let ((coding-system-for-write 'utf-8-unix)) (write-region text nil file nil 'silent)))
    (unless (techo-sync-record (techo-e2e-kills-folder-id name))
      (techo-e2e-enrol file))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-folder-trip ()
  "Purge kf.org, a folder holding kc.org, from here: each step once.
kg.org and kf.org, Projects, kf.org in kg.org, and kc.org, a Note in
kf.org, made by enrolment, their IDs made here.  The purge is asked
once its node is on the server and its record holds no purge yet; a
run after a kill that finds the compound stored asks nothing and goes
on from its phase.  Then a poll, which reads kc.org again."
  (let ((stamp (truncate (* 1000 (float-time)))))
    (techo-e2e-kills-folder-made "kg.org" (techo-e2e-folder-text (techo-sync-uuid stamp) "project"
                                                                 "Spring"))
    (techo-e2e-kills-folder-made "kf.org" (techo-e2e-folder-under (techo-sync-uuid (1+ stamp))
                                                                  "Kill folder"
                                                                  (techo-e2e-kills-folder-id "kg.org")))
    (techo-e2e-kills-folder-made "kc.org" (techo-e2e-child-text (techo-sync-uuid (+ 2 stamp))
                                                                (techo-e2e-kills-folder-id "kf.org")
                                                                "Kill child"))
    (let* ((id (techo-e2e-kills-folder-id "kf.org")) (record (techo-sync-record id)))
      (unless (or (plist-get record :life-folder) (techo-sync--purged-here-p record)
                  (eql (techo-e2e-state id) 404))
        (ignore (techo-e2e-answering-yes (techo-purge (techo-e2e-kills-folder-file "kf.org")))))
      (techo-e2e-kills-wait)
      (techo-sync-poll)
      (techo-e2e-kills-wait))))

(defun techo-e2e-kills-folder-end ()
  "Check kf.org's end: purged from here, its node under kg.org, nothing undecided.
The server holds no kf.org, and kc.org under kg.org, at revision 2:
moved once.  kf.org's text is kept in one file, its record's, not
enrolled: in kf.org_trash, or in kf.org when a kill fell after our
trash's answer and before its file's move, which the purge then never
owes (slice M3e4: in its local trash or held where it was).  Its
record is purged from here, its compound gone, nothing out, owed or
undecided.  kc.org's file names kg.org, agreed, its re-check done."
  (let* ((gid (techo-e2e-kills-folder-id "kg.org")) (fid (techo-e2e-kills-folder-id "kf.org"))
         (cid (techo-e2e-kills-folder-id "kc.org"))
         (folder (techo-sync-record fid)) (child (techo-sync-record cid))
         (node (techo-e2e-node cid)))
    (techo-e2e-check "kills: kf.org's node is gone, kc.org under kg.org, moved once"
      (and (eql (techo-e2e-state fid) 404)
           (equal (alist-get 'parent node) gid) (eql (alist-get 'revision node) 2))
      node)
    (techo-e2e-check "kills: kf.org's text is kept in one file, purged from here, nothing undecided"
      (and (= 1 (seq-count #'file-exists-p (list (techo-e2e-kills-folder-file "kf.org")
                                                 (techo-e2e-kills-folder-file "kf.org" t))))
           (file-exists-p (plist-get folder :file))
           (string-search "#+title: Kill folder" (techo-e2e-bytes (plist-get folder :file)))
           (not (member (plist-get folder :file) (techo-sync-field :enrolled)))
           (techo-sync--purged-here-p folder)
           (null (plist-get folder :life)) (null (plist-get folder :life-folder))
           (not (or (plist-get folder :intent) (plist-get folder :stopped)
                    (plist-get folder :in-flight) (plist-get folder :owed))))
      folder)
    (techo-e2e-check "kills: kc.org names kg.org, agreed, its re-check done, nothing undecided"
      (and (equal (techo-e2e-file-parent (techo-e2e-kills-folder-file "kc.org")) gid)
           (techo-e2e-agreed-p (techo-e2e-kills-folder-file "kc.org") cid)
           (not (or (plist-get child :recheck) (plist-get child :intent)
                    (plist-get child :in-flight) (plist-get child :owed)
                    (plist-get child :behind) (plist-get child :review))))
      child (techo-e2e-bytes (techo-e2e-kills-folder-file "kc.org")))))

(defun techo-e2e-kills-trash-end ()
  "Check the trash trip's end: kt.org's text kept in its trash, the Note purged.
kt.org is absent and kt.org_trash holds its text; the server holds no
node; the record is gone and purged, its text in its trash, nothing
written or moved not acknowledged, nothing stopped; the cursor at the
feed's end."
  (let* ((id (techo-e2e-kills-trash-id))
         (record (techo-sync-record id))
         (latest (techo-http-json (techo-e2e-other "GET" "/v1/changes/latest"))))
    (techo-e2e-check "kills: kt.org is absent, kt.org_trash holds its text"
      (and id (not (file-exists-p (techo-e2e-kills-trash-file)))
           (equal (techo-e2e-bytes (techo-e2e-kills-trash-file t)) (techo-e2e-kills-trash-text id)))
      id)
    (techo-e2e-check "kills: the server holds no node"
      (eql (plist-get (techo-e2e-other "GET" (concat "/v1/nodes/" id)) :status) 404))
    (techo-e2e-check "kills: the record is gone, purged and in its trash, nothing undecided"
      (and (plist-get record :gone) (plist-get record :purged)
           (equal (plist-get record :file) (file-truename (techo-e2e-kills-trash-file t)))
           (equal (plist-get record :trash)
                  (list :from (file-truename (techo-e2e-kills-trash-file))))
           (not (or (plist-get record :intent) (plist-get record :stopped)
                    (plist-get record :in-flight) (plist-get record :settle)))
           (not (member (file-truename (techo-e2e-kills-trash-file))
                        (techo-sync-field :enrolled))))
      record (techo-sync-field :enrolled))
    (techo-e2e-check "kills: the feed is not stopped, its cursor at the feed's end"
      (and (null (techo-sync-feed-stop))
           (eql (techo-sync-field :seq) (alist-get 'seq latest)))
      (techo-sync-feed-stop) (techo-sync-field :seq) latest)))

;;;; The merge trip

;; The kill sweep's third trip (TECHO_E2E_KILL_TRIP=merge): km.org,
;; made by enrolment, meets two merges after a final 412, the second
;; after a request given up, then a settle read after a 410 that writes
;; the other device's edit into the file, then a restore that the next
;; settle read takes.  Each step, the other device's and the person's,
;; is done once: by the server's state, or by a marker in TECHO_E2E_DIR.
;; The harness's proxy logs each request on the Note's node, a write's
;; `If-Match', request ID and body's hash, and the revision the server
;; held just before it, in TECHO_E2E_DIR's nodes.jsonl: the file outlives
;; the kill, so the end checks every write both Emacsen sent.

(defun techo-e2e-kills-merge-file ()
  "Return the path of km.org, the merge trip's Note."
  (techo-e2e-file "km.org"))

(defconst techo-e2e-kills-merge-title (concat "Kill merge " techo-e2e-scripts)
  "The title km.org is made with.")

(defconst techo-e2e-kills-merge-lines
  (list (concat "one " techo-e2e-scripts) "two" "three" "four" "five" "six" "seven" "eight"
        "nine")
  "The text of km.org's nine lines, each an Org heading, as it is made.")

(defun techo-e2e-kills-merge-line (n &optional text)
  "Return km.org's line N, a heading: TEXT, or the line as it is made."
  (concat "* " (or text (nth (1- n) techo-e2e-kills-merge-lines)) "\n"))

(defun techo-e2e-kills-merge-body (&rest pairs)
  "Return km.org's body, line N as TEXT for each (N . TEXT) of PAIRS.
The line merge (`techo-note-merge-body') keeps the base's lines in
their order, each side's change in place of the line it changed, so
two sides' changes of lines with one unchanged between merge to the
base with both."
  (mapconcat (lambda (n) (techo-e2e-kills-merge-line n (alist-get n pairs)))
             (number-sequence 1 (length techo-e2e-kills-merge-lines)) ""))

(defun techo-e2e-kills-merge-id ()
  "Return the ID in km.org's drawer, or nil."
  (let ((file (techo-e2e-kills-merge-file)))
    (and (file-exists-p file)
         (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-merge-marker (name)
  "Return the path of the person's marker NAME in TECHO_E2E_DIR.
Written just before the person's save, with no kill point between it
and the file's write, so a later run knows the file held that edit."
  (expand-file-name name (techo-e2e-getenv "DIR")))

(defun techo-e2e-kills-merge-save (marker function)
  "As the person, call FUNCTION in km.org's buffer, write MARKER, and save.
MARKER is a path (`techo-e2e-kills-merge-marker')."
  (techo-e2e-kills-visit
   (lambda ()
     (let ((case-fold-search nil)) (funcall function))
     (write-region "saved\n" nil marker nil 'silent))
   (techo-e2e-kills-merge-file)))

(defun techo-e2e-kills-merge-mine (n text &optional untag)
  "As the person, make km.org's line N read TEXT, and save it, once.
UNTAG non-nil takes the tags line out in the same edit.  A run
after a kill finds the marker of that save, and the line must still be
in the file: the person typed it, and nothing the client does may take
it out.  It is never typed again, so a client that lost it is seen."
  (let ((marker (techo-e2e-kills-merge-marker (format "mine-%d" n)))
        (line (techo-e2e-kills-merge-line n text)))
    (if (file-exists-p marker)
        (techo-e2e-check (format "kills: the client lost the person's line %d" n)
          (string-search line (techo-e2e-bytes (techo-e2e-kills-merge-file)))
          (techo-e2e-bytes (techo-e2e-kills-merge-file)))
      (techo-e2e-kills-merge-save
       marker
       (lambda ()
         (when untag (techo-e2e-set-property "TECHO_TAGS" nil))
         (goto-char (point-min))
         (techo-e2e-check (format "kills: km.org holds line %d as it was made" n)
           (search-forward (techo-e2e-kills-merge-line n) nil t)
           (buffer-string))
         (replace-match line t t))))))

(defun techo-e2e-kills-merge-theirs (id n text)
  "As the other device, make node ID's line N read TEXT, unless it does.
The node is read first, so a run after a kill does it once; its title
and its other lines stay as the server holds them."
  (let* ((node (techo-e2e-node id)) (body (alist-get 'body node)))
    (unless (string-search (techo-e2e-kills-merge-line n text) body)
      (techo-e2e-check (format "kills: the server's km.org holds line %d as it was made" n)
        (string-search (techo-e2e-kills-merge-line n) body)
        node)
      (techo-e2e-edit id (alist-get 'title node)
                      (string-replace (techo-e2e-kills-merge-line n)
                                      (techo-e2e-kills-merge-line n text) body)))))

(defun techo-e2e-kills-merge-undo (id revision mine merged &optional later)
  "Check node ID's undo record, km.org being the merge of REVISION.
MINE is the body the person saved before that merge, MERGED the
merge's: whichever kill the merge crossed, its undo puts back MINE.
Once the file holds anything else the record may be gone (a save that
is not the merge drops it), and nothing is checked.  LATER names the
markers of the person's later saves (`techo-e2e-kills-merge-marker'):
once one is there the file may hold another Note though its body and
title are the merge's, as the empty tag's save makes it (slice M3a4's
sweep met it, killed right after that save)."
  (let ((value (plist-get (techo-note-project (techo-e2e-bytes (techo-e2e-kills-merge-file)))
                          :value))
        (merge (plist-get (techo-sync-record id) :merge)))
    (when (and (equal (plist-get value :body) merged)
               (equal (plist-get value :title) techo-e2e-kills-merge-title)
               (not (seq-some (lambda (name) (file-exists-p (techo-e2e-kills-merge-marker name)))
                              later)))
      (techo-e2e-check (format "kills: the merge of revision %d undoes to the person's text"
                               revision)
        (and (eql (plist-get merge :revision) revision)
             (equal (plist-get (plist-get merge :local) :body) mine)
             (equal (plist-get (plist-get merge :merged) :body) merged))
        merge))))

(defun techo-e2e-kills-merge-project-file ()
  "Return the path of kmp.org, the merge trip's Project (slice M3b4b)."
  (techo-e2e-file "kmp.org"))

(defun techo-e2e-kills-merge-project-id ()
  "Return the ID in kmp.org's drawer, or nil."
  (let ((file (techo-e2e-kills-merge-project-file)))
    (and (file-exists-p file)
         (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-merge-parent (pid)
  "Return the TECHO_PARENT value the person gives km.org: the Project PID."
  (concat "[[id:" pid "][Kill merge project]]"))

(defun techo-e2e-kills-merge-move (id)
  "A move's 412 in the merge trip, node ID's, each step done once (slice M3b4b).
kmp.org, a Project, made once by enrolment.  The other device changes
line 6; the person files km.org under kmp.org, changing only its
TECHO_PARENT: the move meets a 412, the head is read at once, line 6
is merged into the file, and the move goes again on the head's
revision with a new request ID, no edit sent.  The person's save
leaves a marker first: a run after a kill checks the file still names
the Project, and never files it again."
  (let ((pfile (techo-e2e-kills-merge-project-file))
        (marker (techo-e2e-kills-merge-marker "mine-parent")))
    (unless (file-exists-p pfile)
      (techo-e2e-write "kmp.org" (techo-e2e-folder-text
                                  (techo-sync-uuid (truncate (* 1000 (float-time))))
                                  "project" "Kill merge project")))
    (unless (techo-sync-record (techo-e2e-kills-merge-project-id))
      (techo-e2e-enrol pfile))
    (techo-e2e-kills-wait)
    (techo-e2e-kills-merge-theirs id 6 "SIX, theirs")
    (let ((line (concat ":TECHO_PARENT: "
                        (techo-e2e-kills-merge-parent (techo-e2e-kills-merge-project-id)) "\n")))
      (if (file-exists-p marker)
          (techo-e2e-check "kills: the client lost the person's TECHO_PARENT"
            (string-search line (techo-e2e-bytes (techo-e2e-kills-merge-file)))
            (techo-e2e-bytes (techo-e2e-kills-merge-file)))
        (techo-e2e-kills-merge-save
         marker (lambda ()
                  (techo-e2e-set-property "TECHO_PARENT" (techo-e2e-kills-merge-parent
                                                          (techo-e2e-kills-merge-project-id)))))))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-merge-task-file ()
  "Return the path of kmt.org, the merge trip's Task file (slice M3c5)."
  (techo-e2e-file "kmt.org"))

(defconst techo-e2e-kills-merge-task-title (concat "Kill task " techo-e2e-scripts)
  "The title of kmt.org's one Task.")

(defun techo-e2e-kills-merge-task-id ()
  "Return the ID of kmt.org's one Task, or nil."
  (let ((file (techo-e2e-kills-merge-task-file)))
    (and (file-exists-p file) (car (techo-e2e-task-ids file)))))

(defun techo-e2e-kills-merge-task ()
  "A Task's 412 in the merge trip, each step done once (slice M3c5).
kmt.org, a Task file, its one heading enrolled at point and saved,
which creates the Task.  The other device changes its first line, once;
the person its third, and saves, leaving a marker first: the PUT meets
a 412, the head is read, the merge goes into the Task's heading, then
to the server, `If-Match' the head's revision.  A run after the
person's save checks the file still holds the line, and never types
it again."
  (let ((file (techo-e2e-kills-merge-task-file))
        (marker (techo-e2e-kills-merge-marker "task-mine")))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat "#+title: Kill tasks\n* TODO " techo-e2e-kills-merge-task-title
                              "\nfirst\nsecond\nthird\n")
                      nil file nil 'silent)))
    (unless (techo-sync--task-file-p file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "tasks"))
                   ((symbol-function 'y-or-n-p) (lambda (_) nil)))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       file)
      (techo-e2e-kills-wait))
    (techo-e2e-kills-visit
     (lambda ()
       (unless (techo-note-file-nodes (buffer-string))
         (goto-char (point-min))
         (search-forward "* TODO Kill task")
         (techo-sync-enrol nil (point))))
     file)
    (techo-e2e-kills-wait)
    (let* ((id (techo-e2e-kills-merge-task-id)) (node (techo-e2e-node id)))
      (unless (or (file-exists-p marker)
                  (string-prefix-p "first, theirs\n" (alist-get 'body node)))
        (techo-e2e-edit id (alist-get 'title node)
                        (string-replace "first\n" "first, theirs\n" (alist-get 'body node)))))
    (if (file-exists-p marker)
        (techo-e2e-check "kills: the client lost the person's line in the Task"
          (string-search "third, mine\n" (techo-e2e-bytes file))
          (techo-e2e-bytes file))
      (techo-e2e-kills-visit
       (lambda ()
         (goto-char (point-min))
         (techo-e2e-check "kills: kmt.org's Task holds its third line as it was made"
           (search-forward "third\n" nil t)
           (buffer-string))
         (replace-match "third, mine\n" t t)
         (write-region "saved\n" nil marker nil 'silent))
       file))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-merge-command ()
  "A Task command's 412 in the merge trip, each step done once (slice M3c7).
The other device changes the second line of kmt.org's Task, once; the
person marks it DONE, once, leaving a marker first: `done' meets a
412, the head is read at once and merged into the Task's heading, DONE
kept, and `done' goes again on the head's revision.  A run after the
person's save checks the file still shows DONE, and never marks it
again."
  (let* ((file (techo-e2e-kills-merge-task-file))
         (marker (techo-e2e-kills-merge-marker "task-done"))
         (id (techo-e2e-kills-merge-task-id)) (node (techo-e2e-node id))
         (line (concat "* DONE " techo-e2e-kills-merge-task-title "\n")))
    (unless (or (file-exists-p marker)
                (string-search "second, theirs\n" (alist-get 'body node)))
      (techo-e2e-edit id (alist-get 'title node)
                      (string-replace "second\n" "second, theirs\n" (alist-get 'body node))))
    (if (file-exists-p marker)
        (techo-e2e-check "kills: the client lost the person's DONE in the Task"
          (string-search line (techo-e2e-bytes file))
          (techo-e2e-bytes file))
      (techo-e2e-kills-visit
       (lambda ()
         (goto-char (point-min))
         (techo-e2e-check "kills: kmt.org's Task is TODO as it was made"
           (search-forward (concat "* TODO " techo-e2e-kills-merge-task-title "\n") nil t)
           (buffer-string))
         (replace-match line t t)
         (write-region "saved\n" nil marker nil 'silent))
       file))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-merge-contact-file ()
  "Return the path of kmc.org, the merge trip's Contact file (slice M3d8)."
  (techo-e2e-file "kmc.org"))

(defun techo-e2e-kills-merge-contact-id ()
  "Return the ID of kmc.org's one Contact, or nil."
  (let ((file (techo-e2e-kills-merge-contact-file)))
    (and (file-exists-p file) (car (techo-e2e-task-ids file)))))

(defconst techo-e2e-kills-merge-contact-phoned
  '((emails (e1 (address . "merge@example.com"))) (phones (p1 (number . "+1 555 0198"))))
  "The props the other device gives the merge trip's Contact (slice M3d8).")

(defun techo-e2e-kills-merge-contact ()
  "A Contact's 412 in the merge trip, each step done once (slice M3d8).
kmc.org, a Contact file, its one heading enrolled at point and saved,
which creates the Contact.  The other device adds a phone and changes
its first line, once; the person its third, and saves, leaving a marker
first: the PUT meets a 412, the head is read, the merge writes the
phone into its block and the first line, then goes to the server,
`If-Match' the head's revision, with no props: the server keeps its
own.  A run after the person's save checks the file still holds the
line, and never types it again."
  (let ((file (techo-e2e-kills-merge-contact-file))
        (marker (techo-e2e-kills-merge-marker "contact-mine")))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat "#+title: Kill contacts\n* Kill merge contact " techo-e2e-scripts
                              "\nfirst\nsecond\nthird\n")
                      nil file nil 'silent)))
    (unless (techo-sync--contact-file-p file)
      (techo-e2e-kills-visit
       (lambda ()
         (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "contacts")))
           (let ((current-prefix-arg '(4)))
             (call-interactively #'techo-sync-enrol))))
       file)
      (techo-e2e-kills-wait))
    (techo-e2e-kills-visit
     (lambda ()
       (unless (techo-note-file-nodes (buffer-string))
         (goto-char (point-min))
         (search-forward "* Kill merge contact")
         (techo-sync-enrol nil (point))
         (goto-char (point-min))
         (search-forward ":TECHO_CONTACT:\n{}")
         (replace-match ":TECHO_CONTACT:\n{\"emails\":{\"e1\":{\"address\":\"merge@example.com\"}}}"
                        t t)))
     file)
    (techo-e2e-kills-wait)
    (let* ((id (techo-e2e-kills-merge-contact-id)) (node (techo-e2e-node id)))
      (unless (or (file-exists-p marker) (alist-get 'phones (alist-get 'props node)))
        (techo-e2e-edit-contact id (alist-get 'title node) techo-e2e-kills-merge-contact-phoned
                                (string-replace "first\n" "first, theirs\n"
                                                (alist-get 'body node)))))
    (if (file-exists-p marker)
        (techo-e2e-check "kills: the client lost the person's line in the Contact"
          (string-search "third, mine\n" (techo-e2e-bytes file))
          (techo-e2e-bytes file))
      (techo-e2e-kills-visit
       (lambda ()
         (goto-char (point-min))
         (techo-e2e-check "kills: kmc.org's Contact holds its third line as it was made"
           (search-forward "third\n" nil t)
           (buffer-string))
         (replace-match "third, mine\n" t t)
         (write-region "saved\n" nil marker nil 'silent))
       file))
    (techo-e2e-kills-wait)))

(defun techo-e2e-kills-merge-contact-end (items)
  "Check the merge trip's Contact (slice M3d8), ITEMS the feed's; return its ID.
Made once, the phone and a line changed there once, the merge sent
once: revision 3, three items; on the server both lines and the phone;
in its heading the phone in its block and both lines; at rest, agreed."
  (let* ((file (techo-e2e-kills-merge-contact-file)) (id (techo-e2e-kills-merge-contact-id))
         (node (techo-e2e-node id)) (record (techo-sync-record id))
         (mine (seq-filter (lambda (i) (equal (alist-get 'id i) id)) items)))
    (techo-e2e-check "kills: the Contact's merge, its phone and the person's line, made once, \
on the server at revision 3"
      (and (equal (list (alist-get 'kind node) (alist-get 'body node) (alist-get 'revision node)
                        (length mine))
                  '("contact" "first, theirs\nsecond\nthird, mine\n" 3 3))
           (techo-note--json-equal (alist-get 'props node) techo-e2e-kills-merge-contact-phoned))
      node mine)
    (techo-e2e-check "kills: the Contact's heading holds the merge, agreed, its record at rest"
      (and (techo-note--json-equal
            (json-parse-string (techo-e2e-contact-block file id) :object-type 'alist)
            techo-e2e-kills-merge-contact-phoned)
           (string-suffix-p ":END:\nfirst, theirs\nsecond\nthird, mine\n"
                            (techo-e2e-subtree file id))
           (techo-e2e-task-agreed-p file id)
           (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) 3)
           (not (or (plist-get record :in-flight) (plist-get record :owed)
                    (plist-get record :given-up) (plist-get record :intent)
                    (plist-get record :review) (plist-get record :stopped)
                    (plist-get record :settle) (plist-get record :behind))))
      (techo-e2e-subtree file id) record)
    id))

(defun techo-e2e-kills-merge-trip ()
  "The merge trip, each step done again unless it is done.
Log in; make km.org, enrol and save it, which creates it.  A merge
after a final 412: the other device changes line 5, the person line 2
and saves; the PUT meets a 412, the head is read, the merge goes into
the file, then to the server, `If-Match' the head's revision.  A move's
412 (slice M3b4b, `techo-e2e-kills-merge-move'): the other device
changes line 6; the person files km.org under kmp.org, a Project made
here; the move meets a 412, the head is read, line 6 merged into the
file, and the move goes again on the head's revision.  A merge
after a request given up: the person's refused tag (400),
its request given up; the other device changes line 8; the person
takes the tag out and changes line 3: a 412, the head read, the
given-up request looked up (`unknown_request'), the merge.  A merge
into an archived head (slice M3a4): the other device changes line 7
and archives km.org; the person changes line 1: a 412, the head read,
archived and taken, the merge sent into the archived Note.  A Task's
412 (slice M3c5, `techo-e2e-kills-merge-task'): the other device
changes a line of kmt.org's Task, the person another; the merge goes
into the Task's heading, then to the server.  A Task command's 412
\(slice M3c7, `techo-e2e-kills-merge-command'): the other device
changes another line, the person marks the Task DONE; `done' meets a
412, the head is merged into its heading, and `done' goes again.  A
Contact's 412 (slice M3d8, `techo-e2e-kills-merge-contact'): the other
device adds a phone to kmc.org's Contact, the person a line; the merge
writes the phone into its block and goes, with no props.  A
settle read: a
slice-8 cursor planted once, the other device changes
line 9 before the poll, and the poll's 410 starts the feed again; the
read of km.org it makes writes that change into the file.  After each
merge, while the file holds it, its undo record puts back the
person's text (`techo-e2e-kills-merge-undo').  Each of the person's
saves leaves a marker first, so a later run checks the file still
holds what was typed, and never types it again.  Then a restore
\(`techo-e2e-kills-merge-restore')."
  (let ((file (techo-e2e-kills-merge-file)) (id nil)
        (planted (expand-file-name "planted" (techo-e2e-getenv "DIR"))))
    (techo-e2e-check "kills: signed in"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password)) 'signed-in)
      techo-sync-log)
    (techo-e2e-kills-wait)
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,(techo-e2e-password))
                                     (name . "other device")))))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (make-directory (file-name-directory file) t)
    ;; Made once, by enrolment, as a person makes a Note.
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (concat "#+title: " techo-e2e-kills-merge-title "\n"
                              (techo-e2e-kills-merge-body))
                      nil file nil 'silent)))
    (unless (and (techo-e2e-kills-merge-id) (techo-sync-record (techo-e2e-kills-merge-id)))
      (with-current-buffer (find-file-noselect file)
        (techo-sync-enrol)
        (set-buffer-modified-p t)
        (save-buffer)
        (kill-buffer)))
    (techo-e2e-kills-wait)
    (setq id (techo-e2e-kills-merge-id))
    ;; A merge after a final 412.
    (techo-e2e-kills-merge-theirs id 5 "FIVE, theirs")
    (techo-e2e-kills-merge-mine 2 "TWO, mine")
    (techo-e2e-kills-wait)
    (techo-e2e-kills-merge-undo id 2 (techo-e2e-kills-merge-body '(2 . "TWO, mine"))
                                (techo-e2e-kills-merge-body '(2 . "TWO, mine") '(5 . "FIVE, theirs"))
                                '("mine-parent" "tag-empty"))
    ;; A move's 412 (slice M3b4b): the head's line 6 merged, the move again.
    (techo-e2e-kills-merge-move id)
    (techo-e2e-kills-merge-undo id 4 (techo-e2e-kills-merge-body '(2 . "TWO, mine") '(5 . "FIVE, theirs"))
                                (techo-e2e-kills-merge-body '(2 . "TWO, mine") '(5 . "FIVE, theirs")
                                                            '(6 . "SIX, theirs"))
                                '("tag-empty"))
    ;; A merge after a request given up.  The refused save is made once;
    ;; till the person takes that tag out, the file keeps it.
    (let ((marker (techo-e2e-kills-merge-marker "tag-empty"))
          (line (concat ":TECHO_TAGS: " techo-e2e-refused-tags "\n")))
      (cond ((not (file-exists-p marker))
             (techo-e2e-kills-merge-save
              marker (lambda () (techo-e2e-set-property "TECHO_TAGS" techo-e2e-refused-tags))))
            ((not (file-exists-p (techo-e2e-kills-merge-marker "mine-3")))
             (techo-e2e-check "kills: the client lost the person's refused tag"
               (string-search line (techo-e2e-bytes file))
               (techo-e2e-bytes file)))))
    (techo-e2e-kills-wait)
    (techo-e2e-kills-merge-theirs id 8 "EIGHT, theirs")
    (techo-e2e-kills-merge-mine 3 "THREE, mine" t)
    (techo-e2e-kills-wait)
    (techo-e2e-kills-merge-undo id 6 (techo-e2e-kills-merge-body '(2 . "TWO, mine") '(3 . "THREE, mine")
                                                                '(5 . "FIVE, theirs") '(6 . "SIX, theirs"))
                                (techo-e2e-kills-merge-body '(2 . "TWO, mine") '(3 . "THREE, mine")
                                                            '(5 . "FIVE, theirs") '(6 . "SIX, theirs")
                                                            '(8 . "EIGHT, theirs")))
    ;; A merge into an archived head (slice M3a4): the other device changes
    ;; line 7, then archives km.org, once; the person changes line 1: a
    ;; 412, the head read, archived, taken, and the merge lands in it.
    (techo-e2e-kills-merge-theirs id 7 "SEVEN, theirs")
    (when (and (equal (alist-get 'state (techo-e2e-node id)) "active")
               (not (file-exists-p (techo-e2e-kills-merge-marker "mine-1"))))
      (techo-e2e-check "kills: the other device archives km.org"
        (eql (techo-e2e-put-away id "archive") 200)))
    (techo-e2e-kills-merge-mine 1 "ONE, mine")
    (techo-e2e-kills-wait)
    (techo-e2e-kills-merge-undo id 9 (techo-e2e-kills-merge-body '(1 . "ONE, mine") '(2 . "TWO, mine")
                                                                '(3 . "THREE, mine") '(5 . "FIVE, theirs")
                                                                '(6 . "SIX, theirs") '(8 . "EIGHT, theirs"))
                                (techo-e2e-kills-merge-body '(1 . "ONE, mine") '(2 . "TWO, mine")
                                                            '(3 . "THREE, mine") '(5 . "FIVE, theirs")
                                                            '(6 . "SIX, theirs") '(7 . "SEVEN, theirs")
                                                            '(8 . "EIGHT, theirs")))
    ;; A Task's 412 (slice M3c5): merged into its heading.
    (techo-e2e-kills-merge-task)
    ;; A Task command's 412 (slice M3c7): merged, then sent again.
    (techo-e2e-kills-merge-command)
    ;; A Contact's 412 (slice M3d8): its phone merged into its block.
    (techo-e2e-kills-merge-contact)
    ;; A settle read.  Once: a kill right after the plant's commit plants
    ;; it again.  Its 410 is what this build does, not the guide's promise.
    (unless (file-exists-p planted)
      (techo-store-set-field techo-sync--store :cursor techo-e2e-old-cursor)
      (with-temp-file planted (insert "planted\n")))
    (techo-e2e-kills-merge-theirs id 9 "NINE, theirs")
    (techo-sync-poll)
    (techo-e2e-kills-wait)
    ;; Checked before the restore's poll, whose revision 12 holds line 9 too.
    (unless (file-exists-p (techo-e2e-kills-merge-marker "backed-up"))
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "kills: the settle read wrote the other device's line 9, revision 11"
          (and (string-search (techo-e2e-kills-merge-line 9 "NINE, theirs")
                              (techo-e2e-bytes file))
               (eql (plist-get (plist-get record :base) :revision) 11)
               (null (plist-get record :settle)))
          record (techo-e2e-bytes file))))
    (techo-e2e-kills-merge-restore id)))

(defun techo-e2e-kills-merge-restore (id)
  "Restore the server under node ID's Note, km.org, so a settle read takes.
A backup; the other device changes line 4 and a poll writes it into
the file, revision 10; the server is restored to the backup, a new mark
and no revision 10.  A poll then meets it: the feed starts again, and
the read of km.org shows revision 9 under the new mark while the Note
held 10 and no edit: `taken', revision 9 written into the file, whose
acknowledgement settles the Note.  Each part once, by its marker; the
restore's keeps the mark held before it."
  (let ((backed (techo-e2e-kills-merge-marker "backed-up"))
        (restored (techo-e2e-kills-merge-marker "restored"))
        (name (concat "km-" (file-name-nondirectory
                             (directory-file-name (techo-e2e-getenv "DIR"))))))
    (unless (file-exists-p backed)
      (techo-e2e-control "backup" `((name . ,name)))
      (write-region "backed up\n" nil backed nil 'silent))
    (unless (file-exists-p restored)
      (techo-e2e-kills-merge-theirs id 4 "FOUR, lost to the restore")
      (techo-sync-poll)
      (techo-e2e-kills-wait)
      (let ((record (techo-sync-record id)))
        (techo-e2e-check "kills: before the restore, km.org holds revision 12, line 4 the other \
device's"
          (and (eql (plist-get (plist-get record :base) :revision) 12)
               (string-search (techo-e2e-kills-merge-line 4 "FOUR, lost to the restore")
                              (techo-e2e-bytes (techo-e2e-kills-merge-file))))
          record))
      (write-region (techo-e2e-sync :synced) nil restored nil 'silent)
      (techo-e2e-control "restore" `((name . ,name)))
      ;; A key made after the backup is not in the restored server.
      (let ((answer (techo-e2e-other "POST" "/v1/login"
                                     `((email . ,(techo-e2e-getenv "EMAIL"))
                                       (password . ,(techo-e2e-password))
                                       (name . "other device")))))
        (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer)))))
    (techo-sync-poll)
    (techo-e2e-kills-wait)))

(defconst techo-e2e-kills-merge-final
  (list '(1 . "ONE, mine") '(2 . "TWO, mine") '(3 . "THREE, mine") '(5 . "FIVE, theirs")
        '(6 . "SIX, theirs") '(7 . "SEVEN, theirs") '(8 . "EIGHT, theirs") '(9 . "NINE, theirs"))
  "The lines of km.org changed at the end, each (N . TEXT).
The person's 1, 2 and 3, the other device's 5, 6, 7, 8 and 9.")

(defun techo-e2e-kills-merge-text (id pid)
  "Return the bytes of km.org, node ID's, at the merge trip's end.
Enrolment's drawer, the person's TECHO_PARENT naming kmp.org, node
PID, after it (slice M3b4b), and `:TECHO_TAGS: []' last; the title it
was made with; and the body with `techo-e2e-kills-merge-final''s
lines, each in its place."
  ;; The tags line is the client's behaviour now, pinned here: a write of
  ;; the server's version, whose tags are `[]', into a file that has no
  ;; tags line adds one, last in the drawer (`techo-note--drawer-set').
  ;; Every write keeps the person's TECHO_PARENT line, byte for byte.
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n"
          ":TECHO_PARENT: " (techo-e2e-kills-merge-parent pid) "\n"
          ":TECHO_TAGS: []\n:END:\n#+title: " techo-e2e-kills-merge-title "\n"
          (apply #'techo-e2e-kills-merge-body techo-e2e-kills-merge-final)))

(defun techo-e2e-kills-node-log ()
  "Return the proxy's node log, oldest first: one alist a request.
The harness keeps it in TECHO_E2E_DIR's nodes.jsonl, which a killed
Emacs leaves for the one that finishes the trip (`test/check-e2e.py')."
  (let ((file (expand-file-name "nodes.jsonl" (techo-e2e-getenv "DIR"))))
    (techo-e2e-check "kills: the proxy kept a node log" (file-exists-p file) file)
    (with-temp-buffer
      (insert-file-contents file)
      (mapcar (lambda (line)
                (json-parse-string line :object-type 'alist :null-object nil :false-object nil))
              (split-string (buffer-string) "\n" t)))))

(defun techo-e2e-kills-lost ()
  "Return the request IDs whose applied answer a kill took, oldest first.
`techo-e2e-kills-point' writes each in TECHO_E2E_DIR's file lost."
  (let ((file (expand-file-name "lost" (techo-e2e-getenv "DIR"))))
    (and (file-exists-p file)
         (split-string (with-temp-buffer (insert-file-contents file) (buffer-string)) "\n" t))))

(defun techo-e2e-kills-writes-problem (entries lost)
  "Return what is wrong with the order of the writes in ENTRIES, or nil.
It shows that every write the server applied was conditional on a
revision the client had been shown, in order, and that a refused
write's change went again on the head, changed by a merge.  It cannot
show that nothing was lost: an applied write of the client's own text
on the head passes it.  The end's bytes and revision checks are that
evidence.  ENTRIES is the proxy's node log, oldest first, each line an
alist (`node_entry' in `test/check-e2e.py'); LOST, the request IDs
whose applied answer a kill took before the client committed any of
it (`techo-e2e-kills-lost').  Node by node, SHOWN is the newest
revision of it the client committed: a read's, or a write's answer
but those LOST; a restore (`RESTORE') forgets it, revisions going
back.
- No write named a revision older than SHOWN.
- A write the server applied, not a replay, named the revision the
  server held just before it, as the server ensures; a create named
  none, with `If-None-Match: *' on no node.  No two such writes carried
  the same body.
- A replay (`Techo-Replayed') repeats a write applied before it: its
  request ID, its `If-Match' and its revision.
- A write refused with a 412 named a revision the server no longer
  held.  The node was read after it, and the next write the server
  applied carried another body than the refused one, but after a
  move's (`MOVE', slice M3b4b) or a Task command's (`COMMAND', slice
  M3c7): neither has text to merge, and goes again as it was, on the
  head.  A command has no body, so none is compared.
- The give-up rule: a write refused otherwise (a 4xx but 401 and
  412) is given up.  After a 412, the next applied write goes only
  once each request given up was looked up (`LOOKUP') after the read.
  Not a move's: a move's given-up ID is settled by a base advance,
  never looked up (the owner's decision O5); nor a Task command's,
  which no refusal gives up (slice M3c7).
Pure."
  (let ((shown (make-hash-table :test #'equal)) (open (make-hash-table :test #'equal))
        (given (make-hash-table :test #'equal)) (asked nil)
        (applied nil) (bodies nil) (problem nil))
    (dolist (entry entries)
      (let-alist entry
        (let ((named (format "the %s of node %s, request %s, If-Match %S, answered %s, the \
server at revision %S just before" .method .node .rid .if_match .status .before))
              (newest (gethash .node shown 0)))
          (cond
           (problem)
           ((equal .method "RESTORE") (clrhash shown))
           ((equal .method "LOOKUP")
            ;; Asked after the read of a 412 open on its node, it counts.
            (maphash (lambda (_node at) (when (plist-get at :read) (push .rid asked))) open))
           ((equal .method "GET")
            (when (and (eql .status 200) (integerp .revision))
              (puthash .node (max newest .revision) shown))
            (when (gethash .node open)
              (puthash .node (plist-put (gethash .node open) :read t) open)))
           (.replayed
            (if (member (list .rid .if_match .revision) applied)
                (puthash .node (max newest .revision) shown)
              (setq problem (concat "a replay of no write applied before it: " named))))
           ((and .if_match (not (integerp .if_match)))
            (setq problem (concat "an If-Match that names no revision: " named)))
           ((and .if_match (< .if_match newest))
            (setq problem (format "a write against revision %d, though the client had been \
shown revision %d: %s" .if_match newest named)))
           ((memq .status '(200 201))
            (let ((at-412 (gethash .node open)))
              (cond ((if .if_match (not (eql .if_match .before))
                       (not (and (equal .if_none_match "*") (null .before) (eql .revision 1))))
                     (setq problem (concat "the server applied a write on a revision it did not \
name: " named)))
                    ((and .body (member .body bodies))
                     (setq problem (concat "a second applied write of the same body: " named)))
                    ((and at-412 (not (plist-get at-412 :read)))
                     (setq problem (concat "a write after a 412 with no read of the node \
between: " named)))
                    ((and at-412 (not (member (plist-get at-412 :method) '("MOVE" "COMMAND")))
                          (equal .body (plist-get at-412 :body)))
                     (setq problem (concat "the refused write's body sent again on the head, \
unmerged: " named)))
                    ((and at-412 (cl-set-difference (gethash .node given) asked :test #'equal))
                     (setq problem (format "a write after a 412, %s given up and not looked up \
after the read: %s" (cl-set-difference (gethash .node given) asked :test #'equal) named)))
                    (t (remhash .node open) (remhash .node given) (setq asked nil)
                       (when .body (push .body bodies))
                       (push (list .rid .if_match .revision) applied)
                       (unless (member .rid lost) (puthash .node .revision shown))))))
           ((eql .status 412)
            (if (and .if_match (eql .if_match .before))
                (setq problem (concat "a 412 to a write that named the server's revision: "
                                      named))
              (puthash .node (list :rid .rid :head .before :body .body :read nil :method .method)
                       open)))
           ((and (<= 400 .status 499) (not (eql .status 401))
                 (not (member .method '("MOVE" "COMMAND"))))
            (puthash .node (cons .rid (gethash .node given)) given))))))
    (or problem
        (let ((left nil))
          (maphash (lambda (node at) (push (cons node at) left)) open)
          (and left (format "a write refused with a 412 that no applied write followed: %S"
                            left))))))

(defun techo-e2e-kills-replay-problem (entries lost)
  "Return what is wrong with the writes whose answer a kill took, or nil.
ENTRIES is the proxy's node log, LOST those writes' request IDs
\(`techo-e2e-kills-writes-problem').  Each was applied once, and the
next session sent it again with the same request ID and `If-Match',
which the server replayed at the same revision: never a new request,
which would apply a second copy or meet a 412.  Pure."
  (cl-loop
   for rid in lost
   for first = (cl-find-if (lambda (e) (let-alist e (and (equal .rid rid)
                                                         (memql .status '(200 201))
                                                         (not .replayed))))
                           entries)
   for again = (cdr (memq first entries))
   unless (and first
               (cl-find-if (lambda (e) (let-alist e
                                         (and .replayed (equal .rid rid)
                                              (equal .if_match (alist-get 'if_match first))
                                              (eql .revision (alist-get 'revision first)))))
                           again))
   return (format "request %s, applied with its answer lost to the kill, was not sent again \
with its ID and replayed: %S" rid (seq-filter (lambda (e) (equal (alist-get 'rid e) rid))
                                              entries))))

(defun techo-e2e-kills-merge-end ()
  "Check the merge trip's end, byte for byte and write by write.
Two nodes, each created once: km.org and kmp.org, its Project (slice
M3b4b).  km.org holds the text this file works out
\(`techo-e2e-kills-merge-text'), not one copied from a run; the
server holds the title and the body this file works out, at revision
11, the eleven changes the trip makes before the backup (the archive
and the move among them, slices M3a4 and M3b4b), the twelfth gone with
the restore: with the bytes, the evidence that nothing was lost.  The
node is archived, under kmp.org.
The record is at rest on it, under the restored server's new mark:
nothing given up, no intent, no review, nothing stopped or to settle.
The cursor is at the feed's end.  The writes either Emacs sent pass
`techo-e2e-kills-writes-problem' on the proxy's node log, which
replaces slice 0k's \"none met a 412\": this trip's two merges each
meet one.  A write whose answer a kill took went again with its ID
and was replayed (`techo-e2e-kills-replay-problem').  A run that went
whole, never killed, sent exactly the trip's wire."
  (let* ((id (techo-e2e-kills-merge-id))
         (pid (techo-e2e-kills-merge-project-id))
         (tid (techo-e2e-kills-merge-task-id))
         (cid (techo-e2e-kills-merge-contact-id))
         (file (techo-e2e-kills-merge-file))
         (node (techo-e2e-node id))
         (record (techo-sync-record id))
         (items (append (alist-get 'items (techo-http-json
                                           (techo-e2e-other "GET" "/v1/changes?limit=100")))
                        nil))
         (latest (techo-http-json (techo-e2e-other "GET" "/v1/changes/latest")))
         (text (techo-e2e-kills-merge-text id pid))
         (body (apply #'techo-e2e-kills-merge-body techo-e2e-kills-merge-final))
         (log (techo-e2e-kills-node-log)) (lost (techo-e2e-kills-lost))
         (problem (techo-e2e-kills-writes-problem log lost))
         (replay (techo-e2e-kills-replay-problem log lost)))
    (techo-e2e-check "kills: exactly four nodes on the server, km.org, kmp.org, kmt.org's Task \
and kmc.org's Contact, each created once"
      (and (equal (sort (seq-uniq (mapcar (lambda (i) (alist-get 'id i)) items)) #'string<)
                  (sort (list id pid tid cid) #'string<))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) cid)))
                           items))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) tid)))
                           items))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) id)))
                           items))
           (= 1 (seq-count (lambda (i) (and (equal (alist-get 'op i) "create")
                                            (equal (alist-get 'id i) pid)))
                           items)))
      items)
    (techo-e2e-check "kills: km.org's bytes are the drawer with the person's TECHO_PARENT, the \
title, and lines 1, 2, 3, 5, 6, 7, 8 and 9 changed in place"
      (equal (techo-e2e-bytes file) text)
      (techo-e2e-bytes file) text)
    (techo-e2e-check "kills: the server holds that title and body at revision 11, archived, \
under kmp.org: eleven changes, none twice"
      (and (equal (alist-get 'title node) techo-e2e-kills-merge-title)
           (equal (alist-get 'body node) body) (equal (alist-get 'state node) "archived")
           (equal (alist-get 'parent node) pid)
           (eql (alist-get 'revision node) 11)
           (= (seq-count (lambda (i) (equal (alist-get 'id i) id)) items) 11))
      node items)
    (techo-e2e-check "kills: the record is at rest at the server's revision, nothing undecided"
      (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
           (eql (plist-get (plist-get record :base) :revision) (alist-get 'revision node))
           (equal (plist-get (plist-get record :base) :state) "archived")
           (equal (plist-get (plist-get record :base) :parent) pid)
           (null (plist-get record :move))
           (not (techo-sync-pending-p record))
           (not (or (plist-get record :in-flight) (plist-get record :owed)
                    (plist-get record :given-up) (plist-get record :intent)
                    (plist-get record :review) (plist-get record :stopped)
                    (plist-get record :settle) (plist-get record :behind)
                    (plist-get record :gone) (plist-get record :apply-held))))
      record)
    ;; Slice M3c5: the Task's merge, made once, in its heading; slice M3c7:
    ;; its command's 412, merged, and the command made once.
    (let* ((task (techo-e2e-node tid)) (task-record (techo-sync-record tid))
           (merged "first, theirs\nsecond, theirs\nthird, mine\n")
           (value (plist-get (techo-sync--node-project
                              task-record (techo-e2e-bytes (techo-e2e-kills-merge-task-file)))
                             :value)))
      (techo-e2e-check "kills: the Task's lines merged and DONE, on the server at revision 5, \
five changes, none twice, done once"
        (and (equal (list (alist-get 'title task) (alist-get 'body task) (alist-get 'revision task)
                          (alist-get 'status (alist-get 'props task)))
                    (list techo-e2e-kills-merge-task-title merged 5 "DONE"))
             (= 5 (seq-count (lambda (i) (equal (alist-get 'id i) tid)) items))
             (= 1 (seq-count (lambda (i) (and (equal (alist-get 'id i) tid)
                                              (equal (alist-get 'op i) "done")))
                             items)))
        task items)
      (techo-e2e-check "kills: the Task's heading holds the merge and DONE, agreed, its record at \
rest"
        (and (equal (plist-get value :body) merged)
             (equal (car (techo-sync--finished value)) "DONE")
             (techo-e2e-task-agreed-p (techo-e2e-kills-merge-task-file) tid)
             (eq (plist-get task-record :state) 'idle)
             (null (plist-get task-record :move))
             (eql (plist-get (plist-get task-record :base) :revision) 5)
             (not (or (plist-get task-record :in-flight) (plist-get task-record :owed)
                      (plist-get task-record :given-up) (plist-get task-record :intent)
                      (plist-get task-record :review) (plist-get task-record :stopped)
                      (plist-get task-record :settle) (plist-get task-record :behind)
                      (plist-get task-record :apply-held))))
        value task-record))
    ;; Slice M3d8: the Contact's merge, made once, in its heading.
    (techo-e2e-kills-merge-contact-end items)
    (let ((before (with-temp-buffer
                    (insert-file-contents (techo-e2e-kills-merge-marker "restored"))
                    (buffer-string))))
      (techo-e2e-check "kills: the record rests under the restored server's mark, a new one"
        (and (equal (plist-get record :base-mark) (techo-e2e-sync :synced))
             (stringp before) (not (equal before (techo-e2e-sync :synced))))
        (plist-get record :base-mark) (techo-store-sync techo-sync--store) before))
    ;; The feed started again last, and its page after `latest' was
    ;; empty: the cursor is `latest''s, and no seq is kept
    ;; (`techo-sync--latest-answer').
    (techo-e2e-check "kills: the feed is not stopped, its cursor at the feed's end"
      (and (null (techo-sync-feed-stop))
           (equal (techo-sync-field :cursor) (alist-get 'cursor latest)))
      (techo-sync-feed-stop) (techo-sync-field :cursor) latest)
    (techo-e2e-check "kills: every applied write was conditional on a revision the client had \
been shown, in order"
      (null problem)
      problem)
    (techo-e2e-check "kills: a write whose answer the kill took went again with its ID, replayed"
      (null replay)
      replay)
    (unless (file-exists-p (expand-file-name "killed" (techo-e2e-getenv "DIR")))
      (techo-e2e-check "kills: the trip, run whole, crosses the three merges, the move's 412, \
the Task's merge, the Contact's, the settle read and the restore; the replay's pages, after \
each start again, left out (slice M3d5)"
        (equal (seq-drop-while (lambda (r) (not (equal (car r) "PUT"))) (techo-e2e-live-since 0))
               '(("PUT" "/v1/nodes/ID" 201)
                 ;; A merge after a final 412.
                 ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                 ("PUT" "/v1/nodes/ID" 200)
                 ;; A move's 412 (M3b4b): kmp.org made; the move, the head read,
                 ;; the head's line merged into the file, no edit sent; the move.
                 ("PUT" "/v1/nodes/ID" 201)
                 ("POST" "/v1/nodes/ID/move" 412) ("GET" "/v1/nodes/ID" 200)
                 ("POST" "/v1/nodes/ID/move" 200)
                 ;; A merge after a request given up.
                 ("PUT" "/v1/nodes/ID" 400) ("PUT" "/v1/nodes/ID" 412)
                 ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/requests/ID" 404)
                 ("PUT" "/v1/nodes/ID" 200)
                 ;; A merge into an archived head (M3a4).
                 ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                 ("PUT" "/v1/nodes/ID" 200)
                 ;; A Task's 412 (M3c5): its create, its merge.
                 ("PUT" "/v1/nodes/ID" 201)
                 ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                 ("PUT" "/v1/nodes/ID" 200)
                 ;; A Task command's 412 (M3c7): the head read, merged, the
                 ;; command again.
                 ("POST" "/v1/nodes/ID/done" 412) ("GET" "/v1/nodes/ID" 200)
                 ("POST" "/v1/nodes/ID/done" 200)
                 ;; A Contact's 412 (M3d8): its create, its merge.
                 ("PUT" "/v1/nodes/ID" 201)
                 ("PUT" "/v1/nodes/ID" 412) ("GET" "/v1/nodes/ID" 200)
                 ("PUT" "/v1/nodes/ID" 200)
                 ;; The planted 410: latest, the settle reads of km.org,
                 ;; kmp.org, the Task and the Contact, the page.
                 ("GET" "/v1/changes" 410) ("GET" "/v1/changes/latest" 200)
                 ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/changes" 200)
                 ;; Revision 12 polled in; then, restored, the page's 410, the
                 ;; sync's read, latest, the reads, km.org's taking, the page.
                 ("GET" "/v1/changes" 200) ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/changes" 410) ("GET" "/v1/changes/latest" 200)
                 ("GET" "/v1/changes/latest" 200) ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/nodes/ID" 200) ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/nodes/ID" 200)
                 ("GET" "/v1/changes" 200)))
        (techo-e2e-since 0))
      (techo-e2e-check "kills: the trip, run whole, told the person revision 12 was lost"
        (cl-some (lambda (l) (string-prefix-p "km.org: the server no longer holds revision 12"
                                              (nth 2 l)))
                 techo-sync-log)
        (seq-take techo-sync-log 8))
      (techo-e2e-check "kills: the trip, run whole, told the person why the move went again"
        (cl-some (lambda (l) (string-match-p "\\`km.org's move under Kill merge project .* met \
revision 4 on the server, edited elsewhere" (nth 2 l)))
                 techo-sync-log)
        (seq-take techo-sync-log 8))
      (techo-e2e-check "kills: the trip, run whole, told the person why the done went again"
        (cl-some (lambda (l) (string-match-p "\\`kmt.org: Kill task .*.s done met revision 4 on \
the server, edited elsewhere" (nth 2 l)))
                 techo-sync-log)
        (seq-take techo-sync-log 8)))))

;;;; The tags trip (slice M4a2)

(defconst techo-e2e-kills-tags-body (concat "#+title: Kill tags\n* one " techo-e2e-scripts "\n")
  "What follows the drawer of ktags.org.")

(defun techo-e2e-kills-tags-file ()
  "Return the path of ktags.org, the tags trip's Note."
  (techo-e2e-file "ktags.org"))

(defun techo-e2e-kills-tags-id ()
  "Return the ID in ktags.org's drawer, or nil."
  (let ((file (techo-e2e-kills-tags-file)))
    (and (file-exists-p file)
         (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-tags-settle ()
  "Wait, poll and wait: the metadata write is made by its timer or that poll."
  (techo-e2e-kills-wait)
  (techo-sync-poll)
  (techo-e2e-kills-wait))

(defun techo-e2e-kills-rename-id ()
  "Return the ID in kren.org's drawer, or nil."
  (let ((file (techo-e2e-file "kren.org")))
    (and (file-exists-p file)
         (plist-get (plist-get (techo-note-project (techo-e2e-bytes file)) :value) :id))))

(defun techo-e2e-kills-rename ()
  "Rename a tag, and save kren.org with its old name while the call is out.
Once, slice M4a8: the issue, the call and its answer, the mark that
commits with it, the file's line written, its PUT, and the page that
ends the command.  Killed before the save, it is issued again; killed
between the save and the call's answer, the save goes first, and the
rename finds it on the server."
  (let ((file (techo-e2e-file "kren.org"))
        (marker (expand-file-name "renamed" (techo-e2e-getenv "DIR"))))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region techo-e2e-kills-tags-body nil file nil 'silent)))
    (unless (and (techo-e2e-kills-rename-id) (techo-sync-record (techo-e2e-kills-rename-id)))
      (techo-e2e-kills-visit #'techo-sync-enrol file))
    (techo-e2e-kills-tags-settle)
    (unless (file-exists-p marker)
      (techo-e2e-command "every node" #'techo-tags-rename "killold" "killnew")
      (techo-e2e-kills-visit (lambda ()
                               (techo-e2e-set-property "TECHO_TAGS" "[\"keep\",\"killold\"]")
                               (write-region "saved\n" nil marker nil 'silent))
                             file))
    (techo-e2e-kills-tags-settle)
    (techo-e2e-kills-tags-settle)))

(defun techo-e2e-kills-rename-end ()
  "Check the rename's end: the new name on the server and in kren.org, once.
Its file whole, the command over, no mark and nothing owed."
  (let* ((file (techo-e2e-file "kren.org")) (id (techo-e2e-kills-rename-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id)))
    (techo-e2e-check "kills: kren.org is whole, with the new name"
      (equal (techo-e2e-bytes file)
             (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n"
                     ":TECHO_TAGS: [\"keep\",\"killnew\"]\n:END:\n" techo-e2e-kills-tags-body))
      (techo-e2e-bytes file))
    (techo-e2e-check "kills: its node has the new name, and the command is over"
      (and (equal (alist-get 'tags node) ["keep" "killnew"]) (null (techo-sync-field :tag-commands)))
      node (techo-sync-field :tag-commands))
    (techo-e2e-check "kills: kren.org is at rest and agreed, no mark left"
      (and (eq (plist-get record :state) 'idle)
           (equal (plist-get record :agreed-hash) (plist-get record :hash))
           (not (techo-sync-local-edit-p record))
           (not (seq-some (lambda (key) (plist-get record key))
                          '(:tag-rewrites :intent :behind :review :stopped :settle :owed))))
      record)
    ;; However it was killed: a rename keeps no copy, a second write would.
    (let ((copies (alist-get 'items (techo-http-json
                                     (techo-e2e-other "GET" (format "/v1/nodes/%s/revisions" id))))))
      (techo-e2e-check "kills: the server took kren.org's create and one write, and no more"
        (= (length copies) 2)
        copies node))
    ;; Run whole, the save was marked: it went once, after the call.
    (unless (file-exists-p (expand-file-name "killed" (techo-e2e-getenv "DIR")))
      (techo-e2e-check "kills: the trip, run whole, made the save follow the rename"
        (equal (last (seq-remove (lambda (one) (equal (car one) "GET")) (techo-e2e-since 0)) 3)
               '(("PUT" "/v1/nodes/ID" 201) ("POST" "/v1/tags/rename" 200)
                 ("PUT" "/v1/nodes/ID" 200)))
        (techo-e2e-since 0)))))

(defun techo-e2e-kills-tags-trip ()
  "The tags trip (slice M4a2), each step done again unless it is done.
Log in; ktags.org is enrolled and saved with the tag `Work', which
creates it, and the stored spelling, `work', is written back; its
TECHO_TAGS line is taken out, once, and put back.  Then a tag's rename
\(`techo-e2e-kills-rename')."
  (let ((file (techo-e2e-kills-tags-file))
        (marker (expand-file-name "tags-out" (techo-e2e-getenv "DIR"))))
    (techo-e2e-check "kills: signed in"
      (eq (techo-sync-login (techo-e2e-getenv "EMAIL") (techo-e2e-password)) 'signed-in)
      techo-sync-log)
    (techo-e2e-kills-wait)
    (let ((answer (techo-e2e-other "POST" "/v1/login"
                                   `((email . ,(techo-e2e-getenv "EMAIL"))
                                     (password . ,(techo-e2e-password))
                                     (name . "other device")))))
      (setq techo-e2e-other-key (alist-get 'key (techo-http-json answer))))
    (make-directory (file-name-directory file) t)
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region techo-e2e-kills-tags-body nil file nil 'silent)))
    (unless (and (techo-e2e-kills-tags-id) (techo-sync-record (techo-e2e-kills-tags-id)))
      (techo-e2e-kills-visit (lambda ()
                               (techo-sync-enrol)
                               (techo-e2e-set-property "TECHO_TAGS" "[\"Work\"]"))
                             file))
    (techo-e2e-kills-tags-settle)
    (techo-e2e-check "kills: ktags.org holds its tags as stored, or its line taken out"
      (or (file-exists-p marker) (string-search ":TECHO_TAGS: [\"work\"]\n" (techo-e2e-bytes file)))
      (techo-e2e-bytes file))
    (unless (file-exists-p marker)
      (techo-e2e-kills-visit (lambda ()
                               (techo-e2e-set-property "TECHO_TAGS" nil)
                               (write-region "saved\n" nil marker nil 'silent))
                             file))
    (techo-e2e-kills-tags-settle)
    (techo-e2e-kills-rename)))

(defun techo-e2e-kills-tags-end ()
  "Check the tags trip's end: the file whole, the server unchanged, all at rest.
ktags.org holds its drawer, its tags line last, and its text; the
node is at revision 1, its create its one change, so no PUT followed
either write; nothing of it is owed or undecided."
  (let* ((file (techo-e2e-kills-tags-file)) (id (techo-e2e-kills-tags-id))
         (record (techo-sync-record id)) (node (techo-e2e-node id))
         (items (seq-filter (lambda (item) (equal (alist-get 'id item) id))
                            (alist-get 'items (techo-http-json
                                               (techo-e2e-other "GET" "/v1/changes?limit=100"))))))
    (techo-e2e-check "kills: ktags.org is whole, its tags as stored"
      (equal (techo-e2e-bytes file)
             (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n"
                     ":TECHO_TAGS: [\"work\"]\n:END:\n" techo-e2e-kills-tags-body))
      (techo-e2e-bytes file))
    (techo-e2e-check "kills: the server took its create and nothing more"
      (and (eql (alist-get 'revision node) 1) (equal (alist-get 'tags node) ["work"])
           (= 1 (length items)))
      node items)
    (techo-e2e-check "kills: ktags.org is at rest and agreed, nothing owed"
      (and (eq (plist-get record :state) 'idle)
           (equal (plist-get record :agreed-hash)
                  (secure-hash 'sha256 (encode-coding-string (techo-e2e-bytes file) 'utf-8-unix)))
           (not (techo-sync-local-edit-p record))
           (not (seq-some (lambda (key) (plist-get record key))
                          '(:intent :tag-ack :lines-out :behind :review :stopped :settle :owed))))
      record)))

(defun techo-e2e-kills-batch ()
  "Run the kill sweep's round trip in batch, to be killed at TECHO_E2E_KILL_AT.
TECHO_E2E_KILL_TRIP \"trash\" runs the trash trip
\(`techo-e2e-kills-trash-trip') instead of slice 0k's, \"merge\" the
merge trip (`techo-e2e-kills-merge-trip'), and \"tags\" the tags trip
\(`techo-e2e-kills-tags-trip').  Print TECHO_E2E_KILLS
with the kill points passed and exit 0, or the failure and exit 1."
  (condition-case problem
      (progn
        (techo-e2e-settings)
        (setq techo-sync-backoff 0.2)
        (techo-e2e-kills-advise (and (getenv "TECHO_E2E_KILL_AT")
                                     (string-to-number (getenv "TECHO_E2E_KILL_AT"))))
        (pcase (getenv "TECHO_E2E_KILL_TRIP")
          ("trash" (techo-e2e-kills-trash-trip) (techo-e2e-kills-trash-end)
           (techo-e2e-kills-restore-end) (techo-e2e-kills-rekey-end)
           ;; Slice M3e4.
           (techo-e2e-kills-away-end)
           ;; Slice M3e5.
           (techo-e2e-kills-folder-end))
          ("merge" (techo-e2e-kills-merge-trip) (techo-e2e-kills-merge-end))
          ("tags" (techo-e2e-kills-tags-trip) (techo-e2e-kills-tags-end)
           (techo-e2e-kills-rename-end))
          (_ (techo-e2e-kills-trip) (techo-e2e-kills-end)))
        ;; Slice M3d5: whatever the trip, the store's links are the server's.
        (techo-e2e-kills-edges-end)
        (princ (format "TECHO_E2E_KILLS %s\n"
                       (json-encode `((ok . t) (points . ,techo-e2e-kills-points)
                                      (checks . ,techo-e2e-checks)))))
        (kill-emacs 0))
    (error
     (princ (format "E2E FAILED: %S\n" (cdr problem)))
     (princ (format "last log: %S\n" (seq-take techo-sync-log 8)))
     (kill-emacs 1))))

(provide 'techo-e2e)

;;; techo-e2e.el ends here
