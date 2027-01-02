;;; techo-scan.el --- What a tree of Org files already holds -*- lexical-binding: t; -*-

;; Copyright (c) 2027, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Before a node is downloaded, two questions (slice M5 A2): is it in a
;; file here already, and what name may its new file have?  Functions of
;; names, bytes and values, but for the few under "The file system".
;; No file is written, no store or server asked.
;;
;; - The listing: which files of a tree are read, and why each other one
;;   is not (`techo-scan-listing'); those whose bytes alone are searched
;;   for an ID (`techo-scan-skipped-file').
;; - A file's piece: each node ID it holds and where, or why it cannot
;;   be read and the IDs in its bytes (`techo-scan-file').
;; - The whole: pieces joined in any order (`techo-scan-join'), then
;;   indexed (`techo-scan-result'); `techo-scan-verdict' says of one ID
;;   whether it is here, held, or nowhere.
;; - A new file's name (`techo-scan-name'), never one that is taken
;;   (`techo-scan-name-taken') or unfit (`techo-scan-name-unfit').
;;
;; Nothing calls them yet: slices M5 A4 and A5 do.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'ucs-normalize)
(require 'techo-note)
(require 'techo-outside)

;;;; The listing

(defconst techo-scan-deepest 32
  "How many directories deep a scan goes under the tree.
A bound for a tree that holds itself, as a bind mount can make one.")

(defconst techo-scan-search-most (* 4 1024 1024)
  "The most bytes a skipped file has that is searched for node IDs.
A larger one is named in the result as not searched.  Far more than any
person's notes, and less than most films and disk images.")

;; `techo-tree-marker-name', defined in techo-tree.el, which this file does
;; not load.
(defconst techo-scan--marker-name ".techo-account"
  "The marker in the root of a Techo tree, which names its one account.")

(defun techo-scan-file-name (directory name)
  "Return the file NAME of a listing of DIRECTORY, as an absolute name.
DIRECTORY is absolute.  Every caller joins the two by this: a folder or
a file may be named `~', which `expand-file-name' takes for the person's
home.  Pure."
  (concat (file-name-as-directory directory) name))

(defun techo-scan-trash-source (name)
  "Return the Org file whose local trash NAME is, or nil.
NAME is a name with no directory: NOTE.org_trash is NOTE.org's, as
`techo-sync-trash-names' makes one.  Case counts."
  (let ((case-fold-search nil))
    (and (string-match "\\`\\(.+\\.org\\)_trash\\'" name)
         (match-string 1 name))))

(defun techo-scan-skip-reason (name)
  "Return why the scan does not read the file NAME, or nil when it does.
NAME has no directory.  By `techo-outside-skip-reason', and one file
more is read: a Note's local trash, judged by the name of the Note's own
file.  It holds the node's ID, so without it a trashed Note would be
written a second time."
  (techo-outside-skip-reason (or (techo-scan-trash-source name) name)))

(defun techo-scan-listing (read &optional enrolled)
  "Return the files of a tree to scan, and what is said of the others.
\(:files F :skipped S :unlisted U :search SEARCH :unsearched N
:other-trees O).
READ is a function of a directory, a name relative to the tree that is
\"\" for the tree itself and else ends in a slash.  It returns that
directory's entries, as `techo-scan-read-directory' does, or signals a
`file-error'.  ENROLLED is the files Techo syncs already, by their names
relative to the tree: never skipped by name.

F is ((FILE . IDENTITY) ...), S ((FILE . REASON) ...), U ((NAME . WHY)
...), SEARCH (FILE ...), N ((FILE . WHY) ...), names relative to the
tree, each list sorted by name.

Folders are entered: an adopted tree may have them, and a person may
move a file into one.  So is a link to a folder, in the tree or out of
it, after every folder that is no link: its files are here too.  Not
entered, but listed in S: a dot directory, `dot' (.git, Syncthing's
.stversions); a directory met before under another name, `same-file'.

Nor is a folder under the tree that holds a marker of its own
\(`.techo-account'), linked or not: it is another tree, and its files are
that tree's.  O is their names, sorted; they hold no node back.

What is in U may hold any node, for nobody looked: a folder that cannot
be read, or is more than `techo-scan-deepest' deep (`too-deep'); and a
link whose target cannot be looked at, `not-seen', whatever its name,
for it may be a folder.

A file is skipped for its name (`techo-scan-skip-reason'), or as
`dangling', a link known to name nothing; `special', no regular file, for
reading a pipe would wait for ever; or `same-file', another name of a
file in F, a link or a hard link.  A file's own name is kept before one
through a link, then the first by name.  A link to a file is read, one
out of the tree too: the person put it there, and its node is here.

SEARCH is the files skipped that may be a person's text all the same: of
another extension, a sync tool's conflict copy, a backup.  Their bytes
are searched (`techo-scan-skipped-file'), but for one over
`techo-scan-search-most', `too-large', which is in N.  A lock, a dot file
and an auto-save file are not searched.  Pure, but for READ."
  (let ((directories (list (list "" 0 nil nil))) (linked nil)
        (seen (make-hash-table :test #'equal)) (by-name (lambda (a b) (string< (car a) (car b))))
        (candidates nil) (texts nil) (files nil) (skipped nil) (unlisted nil) (search nil) (unsearched nil)
        (other-trees nil))
    (while (or directories linked)
      ;; A folder's own name comes before a link to it, wherever that is.
      (pcase-let ((`(,directory ,depth ,identity ,through)
                   (if directories (pop directories) (pop linked))))
        (cond
         ((and identity (gethash identity seen)) (push (cons directory 'same-file) skipped))
         ((> depth techo-scan-deepest) (push (cons directory 'too-deep) unlisted))
         (t
          (when identity (puthash identity t seen))
          (pcase-dolist (`(,name ,type ,identity ,link ,size)
                         (let ((entries (condition-case problem (copy-sequence (funcall read directory))
                                          (file-error (push (cons directory (car problem)) unlisted) nil))))
                           (if (and (not (equal directory "")) (assoc techo-scan--marker-name entries))
                               (ignore (push directory other-trees))
                             (sort entries by-name))))
            (let* ((file (concat directory name)) (link (or link through))
                   (reason (and (not (member file enrolled)) (techo-scan-skip-reason name))))
              (cond ((equal name ".") (puthash identity t seen))
                    ((eq type 'directory)
                     (let ((inside (list (concat file "/") (1+ depth) identity link)))
                       (cond ((string-prefix-p "." name) (push (cons (car inside) 'dot) skipped))
                             (link (push inside linked))
                             (t (push inside directories)))))
                    ((memq reason '(lock dot auto-save)) (push (cons file reason) skipped))
                    ((eq type 'unknown) (push (cons file 'not-seen) unlisted))
                    ((null type) (push (cons file 'dangling) skipped))
                    ((not (eq type 'file)) (push (cons file 'special) skipped))
                    (reason (push (cons file reason) skipped)
                            (push (list file identity link size) texts))
                    (t (push (list file identity link size) candidates)))))))))
    (let ((own-first (lambda (a b)
                       (if (eq (null (nth 2 a)) (null (nth 2 b)))
                           (string< (car a) (car b))
                         (null (nth 2 a))))))
      (pcase-dolist (`(,file ,identity . ,_) (sort candidates own-first))
        (if (gethash identity seen)
            (push (cons file 'same-file) skipped)
          (puthash identity t seen)
          (push (cons file identity) files)))
      (pcase-dolist (`(,file ,identity ,_ ,size) (sort texts own-first))
        (unless (gethash identity seen)
          (puthash identity t seen)
          (if (> (or size 0) techo-scan-search-most)
              (push (cons file 'too-large) unsearched)
            (push file search)))))
    (list :files (sort files by-name) :skipped (sort skipped by-name)
          :unlisted (sort unlisted by-name) :search (sort search #'string<)
          :unsearched (sort unsearched by-name) :other-trees (sort other-trees #'string<))))

(defun techo-scan-listing-piece (listing)
  "Return the piece LISTING, `techo-scan-listing''s, gives the scan.
What it skipped, each with its reason; each name not looked behind,
which may hold any node's ID; the files still to search, which hold every
node back till their own pieces are joined; those too large; the folders that
are other trees.  Pure."
  (list :unread (cl-loop for (name . why) in (plist-get listing :unlisted)
                         collect (cons name (cons why 'all)))
        :skipped (plist-get listing :skipped) :search (plist-get listing :search)
        :unsearched (plist-get listing :unsearched) :other-trees (plist-get listing :other-trees)))

;;;; The IDs in a file

(defconst techo-scan--id-line-re
  (rx (or bol "\r") (* (any blank #x200b #xfeff)) ":" (? "TECHO_") "ID" (? "+") ":"
      (group (* (not (any "\r\n")))))
  "A line that begins as a property naming an ID; its group is the rest of it.
Matched in any case, wherever it stands, after a carriage return too.
Wider than `techo-note-id-count', which wants a blank, the ID and no
more: what it does not read would pass for a node that is not here.")

(defun techo-scan--node-id (value)
  "Return VALUE, a property's value or nil, as a node's ID; or nil.
A version 7 UUID in lower case.  One in upper case names the same node
\(the guide, \"Nodes\").  Any other value is an ordinary Org ID."
  (let ((id (and value (downcase value))))
    (and id (techo-note-v7-p id) id)))

(defun techo-scan--line-counts (text)
  "Return how many ID lines of TEXT hold each node ID: a hash table.
An ID line is `techo-scan--id-line-re''s, and an ID counts once in it,
whatever else it says."
  (let ((case-fold-search t) (start 0) (counts (make-hash-table :test #'equal)))
    (while (string-match techo-scan--id-line-re text start)
      (setq start (match-end 0))
      (dolist (id (techo-scan-raw-ids (match-string 1 text)))
        (puthash id (1+ (gethash id counts 0)) counts)))
    counts))

(defun techo-scan-places (file text)
  "Return the places of TEXT, that of FILE, where a node's ID is: a list.
Each is (:id ID :file FILE :where WHERE :at AT :kind KIND :org-id O).
WHERE is `file', the file's own drawer, or `heading', a heading's, as
production reads them (`techo-note-drawer-ids', `techo-note-id-headings');
AT its node's offset in TEXT; KIND its TECHO_KIND, nil for a node not
managed, as one forgotten is; O its `ID' line's value.

WHERE is `line', with no AT, for an ID that more ID lines hold than
those drawers read: a drawer after a blank line or a title, one with a
line twice, a line with a word after the ID or no blank before it, an
example in a block.  Nobody can say what node that text is, so the ID is
not free either.  One drawer whose `ID' and TECHO_ID are the same is one
place.

A drawer with `ID' A and TECHO_ID B is B's place alone, as production
reads a pair: A has none, and is free by the verdict.  A caller who
finds that the server holds A too has that in O.

ID is nil for a managed node whose drawer has an `ID' that is no node's,
its TECHO_ID line lost, and for a managed file with none.  Ordinary Org
IDs, no version 7 UUIDs, are left out.  Pure."
  (let ((counts (techo-scan--line-counts text))
        (own (techo-note-drawer-ids text))
        (places nil))
    (pcase-dolist (`(,where ,at . ,ids)
                   (append (and own (list (cons 'file (cons 0 own))))
                           (mapcar (lambda (heading)
                                     (cons 'heading (cons (plist-get heading :start) heading)))
                                   (techo-note-id-headings text))))
      (let ((id (techo-scan--node-id (plist-get ids :id)))
            (org-id (techo-scan--node-id (plist-get ids :org-id))))
        (when (or id (plist-get ids :kind))
          (push (list :id id :file file :where where :at at
                      :kind (plist-get ids :kind) :org-id (plist-get ids :org-id))
                places)
          ;; The lines this drawer accounts for.
          (dolist (read (seq-uniq (delq nil (list id org-id))))
            (puthash read (1- (gethash read counts 0)) counts))
          (when (and id (equal id org-id) (> (gethash id counts 0) 0)
                     (equal id (techo-scan--node-id
                                (plist-get (if (eq where 'file) ids
                                             (techo-note-drawer-ids
                                              (substring text at (plist-get ids :end)) t))
                                           :techo-id))))
            (puthash id (1- (gethash id counts 0)) counts)))))
    (maphash (lambda (id left)
               (when (> left 0)
                 (push (list :id id :file file :where 'line :at nil :kind nil :org-id nil) places)))
             counts)
    (nreverse places)))

(defun techo-scan--unread (file why ids)
  "Return the piece of FILE, not read as text because of WHY.
IDS is the node IDs its bytes hold, or `all' when that is not known."
  (list :places nil :unread (list (cons file (cons why ids))) :skipped nil))

(defun techo-scan-raw-ids (bytes)
  "Return every node ID in BYTES, a string, sorted, each once.
An ID is ASCII, so it is found in any text that keeps ASCII as it is:
Latin-1, Shift JIS, UTF-8 with a bad byte.  In any case, returned in
lower case, and wherever it stands, in a link's target or glued to other
digits too: a file that only links to a node holds it back as well.
Pure."
  (let ((case-fold-search t) (start 0) (ids nil))
    (while (string-match "[0-9a-f]\\{8\\}-[0-9a-f]\\{4\\}-7[0-9a-f]\\{3\\}-[89ab][0-9a-f]\\{3\\}-[0-9a-f]\\{12\\}"
                         bytes start)
      (push (downcase (match-string 0 bytes)) ids)
      ;; One digit on, not past the ID: the next may begin in its last ones.
      (setq start (1+ (match-beginning 0))))
    (sort (delete-dups ids) #'string<)))

(defun techo-scan-file (file bytes)
  "Return the piece of FILE, whose BYTES are given, for `techo-scan-join'.
BYTES is a unibyte string, or nil when the file could not be read.
Its places (`techo-scan-places'); or, for a file that is no text by the
contract (`techo-note-decode') or holds git's conflict markers, why, and
the IDs its bytes hold (`techo-scan-raw-ids').  A file not read, or with
a NUL byte, as UTF-16 has, hides what it holds: its IDs are `all'.
Pure."
  (if (or (null bytes) (string-search "\0" bytes))
      (techo-scan--unread file (if bytes 'nul 'unreadable) 'all)
    (let* ((decoded (techo-note-decode bytes))
           (text (plist-get decoded :text))
           (why (cond ((null text) (plist-get decoded :detail))
                      ((techo-outside-conflict-markers-p text) 'conflict-markers))))
      (if why
          (techo-scan--unread file why (techo-scan-raw-ids bytes))
        (list :places (techo-scan-places file text) :unread nil :skipped nil)))))

(defun techo-scan-skipped-file (file bytes)
  "Return the piece of FILE, one of a listing's `:search', from its BYTES.
BYTES is a unibyte string, or nil when it could not be read: then it is
named as not searched, `unreadable'.  Its text is not read, so an ID it
only links to is found too, and a NUL byte, as every picture has, holds
nothing.  Pure."
  (if bytes
      (list :searched (list (cons file (techo-scan-raw-ids bytes))))
    (list :unsearched (list (cons file 'unreadable)))))

;;;; The whole scan

(defun techo-scan-join (a b)
  "Return the pieces A and B as one, A's entries first.
A piece is a plist, a member it lacks empty: `:places', as
`techo-scan-places' gives them; `:unread', ((FILE WHY . IDS) ...), IDS a
list or `all'; `:skipped', ((FILE . REASON) ...); `:search', the files
to search; `:searched', ((FILE . IDS) ...); `:unsearched', ((FILE . WHY)
...); `:other-trees', the folders that are other trees.  Nil is the empty piece.
Joining is associative, so a scan may be cut anywhere.  To join a file's
piece to a large whole, give the file's as A: only A is copied.  Pure:
neither is changed."
  (cl-loop for key in '(:places :unread :skipped :search :searched :unsearched :other-trees)
           append (list key (append (plist-get a key) (plist-get b key)))))

(defun techo-scan-result (piece)
  "Return the whole scan PIECE, every file's joined, indexed for its readers.
\(:places PLACES :twice TWICE :nameless NAMELESS :raw RAW :all ALL
:unread UNREAD :skipped SKIPPED :dangling DANGLING :found FOUND
:pending PENDING :unsearched UNSEARCHED :other-trees OTHERS), the same
whatever order the pieces were joined in:

- PLACES is a hash table, node ID to its places, each once, sorted by
  file, then by offset, a `line' place, which has none, last;
- TWICE is ((ID PLACE PLACE ...) ...) for each ID with more than one,
  sorted by ID.  An ID none of whose places has a `:kind' may be
  ordinary Org's: the caller asks the server's heads;
- NAMELESS is the places with no ID, sorted as above;
- RAW is a hash table, node ID to the files, sorted, that are not read
  but whose bytes hold it;
- ALL is the files, sorted, that may hold any ID;
- UNREAD and SKIPPED are PIECE's, sorted by file;
- DANGLING is the links, sorted, that name nothing: a volume not there,
  perhaps.  They hold no node, so the person is told of them, and of
  UNSEARCHED, before the first download;
- FOUND is a hash table, node ID to the skipped files, sorted, whose
  bytes hold it;
- PENDING is the files, sorted, still to search;
- UNSEARCHED is ((FILE . WHY) ...), sorted, the skipped files that were
  not searched: `too-large' or `unreadable';
- OTHERS is the folders, sorted, that are other trees and were not
  entered.  The person is told of them too.

Pure: PIECE is not changed."
  (let ((places (make-hash-table :test #'equal)) (raw (make-hash-table :test #'equal))
        (found (make-hash-table :test #'equal)) (done (make-hash-table :test #'equal))
        (by-name (lambda (a b) (string< (car a) (car b))))
        (twice nil) (nameless nil) (all nil))
    (dolist (place (seq-uniq (sort (copy-sequence (plist-get piece :places))
                                   #'techo-scan--place-before-p)))
      (if (plist-get place :id)
          (push place (gethash (plist-get place :id) places))
        (push place nameless)))
    (maphash (lambda (id found)
               (let ((found (nreverse found)))
                 (puthash id found places)
                 (when (cdr found) (push (cons id found) twice))))
             places)
    (pcase-dolist (`(,file . ,ids)
                   (reverse (seq-uniq (sort (copy-sequence (plist-get piece :searched)) by-name))))
      (puthash file t done)
      (dolist (id ids) (push file (gethash id found))))
    (pcase-dolist (`(,file . ,_) (plist-get piece :unsearched)) (puthash file t done))
    (let ((unread (sort (copy-sequence (plist-get piece :unread)) by-name))
          (skipped (sort (copy-sequence (plist-get piece :skipped)) by-name)))
      (pcase-dolist (`(,file ,_ . ,ids) (reverse unread))
        (if (eq ids 'all)
            (push file all)
          (dolist (id ids) (push file (gethash id raw)))))
      (list :places places :twice (sort twice by-name) :nameless (nreverse nameless)
            :raw raw :all all :unread unread
            :skipped skipped
            :dangling (cl-loop for (file . reason) in skipped when (eq reason 'dangling) collect file)
            :found found
            :pending (sort (seq-remove (lambda (file) (gethash file done)) (plist-get piece :search))
                           #'string<)
            :unsearched (sort (copy-sequence (plist-get piece :unsearched)) by-name)
            :other-trees (sort (copy-sequence (plist-get piece :other-trees)) #'string<)))))

(defun techo-scan--place-before-p (a b)
  "Return non-nil when the place A is before B: by file, then by offset.
A `line' place, which has no offset, is after the others of its file."
  (let ((file-a (plist-get a :file)) (file-b (plist-get b :file))
        (at-a (plist-get a :at)) (at-b (plist-get b :at)))
    (cond ((not (equal file-a file-b)) (string< file-a file-b))
          ((and at-a at-b) (< at-a at-b))
          ((or at-a at-b) (and at-a t))
          (t (string< (or (plist-get a :id) "") (or (plist-get b :id) ""))))))

(defun techo-scan-verdict (result id)
  "Return the verdict of RESULT on the node ID; nil for free.
RESULT is `techo-scan-result''s.
Nil: nowhere here, so it may be downloaded.  (place PLACE): in one place,
and no other file may hold it, so that text is the node's.  Any other
answer holds the node, never sent and never downloaded, and names why:
\(twice PLACE PLACE ...); (unread FILE ...), the files that hold its ID,
or may, and cannot be read; (line PLACE), an ID line no drawer read has;
\(skipped FILE ...), the files skipped by name whose bytes hold it, asked
only of a node with no place, for every saved Note has a backup;
\(pending FILE ...), no place found yet, and these not searched yet.  Pure."
  (let* ((id (downcase id))
         (places (gethash id (plist-get result :places)))
         (files (or (plist-get result :all) (gethash id (plist-get result :raw)))))
    (cond ((cdr places) (cons 'twice places))
          (files (cons 'unread files))
          ((null places)
           (let ((found (gethash id (plist-get result :found))) (pending (plist-get result :pending)))
             (cond (found (cons 'skipped found))
                   (pending (cons 'pending pending)))))
          ((eq (plist-get (car places) :where) 'line) (cons 'line places))
          (t (cons 'place places)))))

;;;; A new file's name

(defconst techo-scan-name-most 200
  "The most bytes of UTF-8 a new file's name has.
File systems allow 255.  What is left is for what is put after it:
_archive, a sync tool's conflict words.")

(defconst techo-scan--name-bad-re
  (rx (or (any "/\\<>:\"|?*" (0 . 31) (127 . 159)
               ;; Line ends, the marks that turn text round, a BOM.
               (#x2028 . #x202e) (#x2066 . #x2069) #xfeff)
          ;; Surrogates, and the bytes of no character.
          (any (#xd800 . #xdfff) (#x110000 . #x3fffff))))
  "A character no name has: `/', a control, or one Windows or UTF-8 refuses.")

(defconst techo-scan--name-reserved-re
  "\\`\\(?:con\\|prn\\|aux\\|nul\\|conin\\$\\|conout\\$\\|\\(?:com\\|lpt\\)[0-9¹²³]\\) *\\(?:\\.\\|\\'\\)"
  "A name that is a device to Windows, whatever its extension, in any case.")

(defun techo-scan-name-unfit (name)
  "Return why no new file is given NAME, which has no directory; or nil.
`character', one a name here or on Windows cannot have; `form', not
Unicode's NFC; `not-org', no .org at its end; `edge', a start that makes
it a hidden file, an auto-save's or a home directory's, a `~', a dot or a
space before the extension, or nothing there; `reserved', a device to
Windows; `long', over `techo-scan-name-most'; `skipped', one the scan
would not read (`techo-outside-skip-p'), so never seen again.  Pure."
  (cond ((string-match-p techo-scan--name-bad-re name) 'character)
        ((not (equal name (ucs-normalize-NFC-string name))) 'form)
        ((not (string-suffix-p ".org" name)) 'not-org)
        ((string-match-p "\\`[.#~ ]\\|[.~ ]\\.org\\'" name) 'edge)
        ((let ((case-fold-search t)) (string-match-p techo-scan--name-reserved-re name)) 'reserved)
        ((> (string-bytes name) techo-scan-name-most) 'long)
        ((techo-outside-skip-p name) 'skipped)))

(defun techo-scan--name-key (name)
  "Return NAME as two names are compared: without regard to case or form.
macOS and Windows take two such names for one file.  Too many are equal
here, never too few, which costs a longer name."
  (ucs-normalize-NFC-string (downcase (upcase (ucs-normalize-NFC-string name)))))

(defun techo-scan-name-facts (directories names visited named)
  "Return the facts `techo-scan-name-taken' judges a new file's name by.
DIRECTORIES is every name of the one directory the file goes in, as the
person gives it and its truename.  NAMES is all that is in it, with no
directory: those the scan skips too, a link that names nothing, and the
backups, by which the name each is a backup of is known.
VISITED is the files live buffers visit, and NAMED those a record or a
write's intent names, absolute names both; one in another directory is
passed over.  Pure."
  (let* ((directories (mapcar (lambda (directory)
                                (techo-scan--name-key (file-name-as-directory directory)))
                              directories))
         (table (lambda (names)
                  (let ((table (make-hash-table :test #'equal)))
                    (dolist (name names table)
                      (puthash (techo-scan--name-key name) t table)))))
         (here (lambda (files)
                 (cl-loop for file in files
                          when (member (techo-scan--name-key (or (file-name-directory file) ""))
                                       directories)
                          collect (file-name-nondirectory file)))))
    (list :names (funcall table names)
          :backups (funcall table
                            (cl-loop for name in names
                                     when (string-match "\\(?:\\.~[0-9]+\\)?~\\'" name)
                                     collect (substring name 0 (match-beginning 0))))
          :visited (funcall table (funcall here visited))
          :named (funcall table (funcall here named)))))

(defun techo-scan-name-claim (facts name)
  "Add NAME, just chosen for a file not written yet, to FACTS' named files.
So the next name chosen by the same FACTS is another.  FACTS is changed."
  (puthash (techo-scan--name-key name) t (plist-get facts :named)))

(defun techo-scan-name-taken (name facts)
  "Return why the name NAME, with no directory, is taken by FACTS; or nil.
FACTS is `techo-scan-name-facts''s.  Without regard to case, the first of:
`there', anything is at it; `trash' or `archive', something is at its
_trash or _archive name, to which Techo or Org would add; `auto-save' or
`lock', an auto-save file or a lock of it is there, and a newer file
would stop Emacs offering the unsaved text; `backup', a backup of it, or
of its _trash or _archive name, is there, plain or numbered: the first
save of a new file would replace it, and it may be the only copy of a
file deleted; `visited', a live buffer
visits it, or its _trash or _archive name, saved or not; `named', a
record or a write's intent names one of them.  Pure, so it knows only
what is in the directory: a caller asks `techo-scan-name-taken-now'."
  (let* ((trash (concat name "_trash")) (archive (concat name "_archive"))
         (in (lambda (field name)
               (gethash (techo-scan--name-key name) (plist-get facts field))))
         (any (lambda (field)
                (seq-some (lambda (name) (funcall in field name)) (list name trash archive)))))
    (cond ((funcall in :names name) 'there)
          ((funcall in :names trash) 'trash)
          ((funcall in :names archive) 'archive)
          ((funcall in :names (concat "#" name "#")) 'auto-save)
          ((funcall in :names (concat ".#" name)) 'lock)
          ((funcall any :backups) 'backup)
          ((funcall any :visited) 'visited)
          ((funcall any :named) 'named))))

(defun techo-scan--title-stem (title most)
  "Return TITLE made safe as a file's name, without its extension; or \"\".
At most MOST bytes of UTF-8, cut between characters.  Case, spaces and
letters of any script stay as the person wrote them.  In this order:

- a run of blanks, line ends and control characters becomes one space;
- an invisible character `techo-scan--name-bad-re' refuses goes, and
  each visible one (/ \\ < > : \" | ? *) becomes a hyphen;
- Unicode's NFC;
- blanks, dots, `#', `~' and hyphens go from the start;
- it is cut to MOST bytes;
- blanks, dots and `~' go from the end.

\"\" when nothing is left.  Whether the name is then fit is not judged
here (`techo-scan-name-unfit').  Pure."
  (let ((stem title) (start 0))
    (setq stem (replace-regexp-in-string (rx (+ (any blank (0 . 31) (127 . 159) #x2028 #x2029))) " " stem)
          stem (replace-regexp-in-string "[/\\\\<>:\"|?*]" "-" stem)
          stem (replace-regexp-in-string techo-scan--name-bad-re "" stem)
          stem (ucs-normalize-NFC-string stem)
          stem (replace-regexp-in-string "\\`[-.#~ ]+" "" stem))
    (setq start (length stem))
    (while (> (string-bytes (substring stem 0 start)) most) (setq start (1- start)))
    (replace-regexp-in-string "[.~ ]+\\'" "" (substring stem 0 start))))

(defun techo-scan--name-from (words suffix)
  "Return the file name made of WORDS, a title, and SUFFIX; nil with no words."
  (let ((stem (techo-scan--title-stem
               words (- techo-scan-name-most (string-bytes suffix) (length ".org")))))
    (and (not (equal stem "")) (concat stem suffix ".org"))))

(defun techo-scan-name (title kind id taken-p)
  "Return the name of the new file of node ID, of KIND, with TITLE; or nil.
A name with no directory, the first of these that is fit
\(`techo-scan-name-unfit') and that TAKEN-P, a function of a name, does
not say is taken (`techo-scan-name-taken-now', which asks all that can
take one):

- TITLE.org, TITLE made safe (`techo-scan--title-stem');
- the same with a hyphen and ID's last 8 characters: its first ones are
  a time, which nodes made together share;
- the same with the whole ID;
- KIND, a hyphen and ID's last 8 characters, then KIND and the whole ID:
  for a title that leaves nothing, or is a device's name with a dot.

Nil when every one is taken: the node waits, and the caller says so.
The same arguments give the same name.  Pure, but for TAKEN-P."
  (let* ((id (downcase id)) (end (concat "-" (substring id -8))) (whole (concat "-" id)))
    (cl-loop for (words . suffix) in (list (cons title "") (cons title end) (cons title whole)
                                           (cons kind end) (cons kind whole))
             for name = (techo-scan--name-from words suffix)
             when (and name
                       (not (techo-scan-name-unfit name))
                       (not (funcall taken-p name)))
             return name)))

;;;; A node that gets no file

(defun techo-scan-no-file-reason (written)
  "Return why a node gets no file, or nil when it gets one.
WRITTEN is what `techo-sync-restore-text' returned for it: that is the
one rule, and this only names its refusal for a row.  `title', a line
break in the title; `nul', a U+0000; `title-line', a title line in the
body; `local-text', a clock, a logbook, a logged note or a clocktable in
the body; `other', anything else an Org file cannot hold.  Pure."
  (pcase (cons (plist-get written :refused) (plist-get written :detail))
    ((guard (plist-get written :text)) nil)
    ('(unrepresentable . :title) 'title)
    ('(unrepresentable . :nul) 'nul)
    (`(body-has-title . ,_) 'title-line)
    (`(body-local-syntax . ,_) 'local-text)
    (_ 'other)))

;;;; The file system

;; All that is not pure, and nothing here writes.

(defun techo-scan-read-directory (directory)
  "Return the entries of DIRECTORY, for `techo-scan-listing'.
Each is (NAME TYPE IDENTITY LINK SIZE), `.' among them, DIRECTORY
itself, and no `..'.  TYPE is `file', a regular file, `directory' or
`other', of what a link names; nil when it is known to name nothing, a
loop of links too; `unknown' when that cannot be told, as in a directory
that may not be searched.  IDENTITY is that file's inode and device, SIZE
its bytes, LINK non-nil for a symbolic link.  A DIRECTORY that cannot be
read signals a `file-error'."
  (let ((non-essential t))
    (cl-loop
     for (name . own) in (directory-files-and-attributes directory nil nil t)
     for link = (stringp (file-attribute-type own))
     for attributes = (if link (techo-scan--target (techo-scan-file-name directory name)) own)
     unless (equal name "..")
     collect (if (memq attributes '(nil unknown))
                 (list name attributes nil link nil)
               (list name
                     (cond ((eq (file-attribute-type attributes) t) 'directory)
                           ((string-prefix-p "-" (file-attribute-modes attributes)) 'file)
                           (t 'other))
                     (file-attribute-file-identifier attributes) link
                     (file-attribute-size attributes))))))

(defun techo-scan--target (link)
  "Return the attributes of the file LINK names, nil when there is none.
`unknown' when that cannot be told: `file-attributes' signals a
`file-error' unless the file is known to be absent.  A loop of links, for
which `file-truename' signals a plain error, names nothing."
  (condition-case nil
      (file-attributes (file-truename link))
    (file-error 'unknown)
    (error nil)))

(defun techo-scan-read-bytes (file)
  "Return the bytes of FILE, a unibyte string, or nil when it cannot be read."
  (let ((non-essential t))
    (condition-case nil
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally file)
          (buffer-string))
      (file-error nil))))

(defun techo-scan--both-names (file)
  "Return the absolute FILE and its true name, a list; FILE alone when unknown.
A loop of links in its path has none, and must stop no download."
  (let ((file (expand-file-name (file-name-unquote file))))
    (cons file (condition-case nil (list (file-truename file)) (error nil)))))

(defun techo-scan-name-facts-now (directory named)
  "Return the facts for a name in DIRECTORY as things stand now.
NAMED is as `techo-scan-name-facts' takes it.  A buffer's file and one of
NAMED are known by the name they have and by their true name; a remote
one is never looked at.  For `techo-scan-name-taken-now' too."
  (let* ((non-essential t) (directory (expand-file-name directory))
         (directories (list directory (file-truename directory)))
         (both (lambda (files)
                 (cl-loop for file in files
                          unless (file-remote-p file) append (techo-scan--both-names file)))))
    (append (list :directories directories)
            (techo-scan-name-facts
             directories
             (directory-files directory nil nil t)
             (funcall both (delq nil (mapcar #'buffer-file-name (buffer-list))))
             (funcall both named)))))

(defun techo-scan-name-taken-now (name facts)
  "Return why the name NAME, with no directory, is taken, or nil.
The one question to ask before a file is made.  FACTS is
`techo-scan-name-facts-now''s.  What `techo-scan-name-taken' says of the
directory; else what Emacs keeps of NAME in another place, under the
directory's name as given or its true name (`techo-scan--kept-elsewhere')."
  (or (techo-scan-name-taken name facts)
      (let ((directories (plist-get facts :directories)))
        (seq-some (lambda (directory)
                    (techo-scan--kept-elsewhere (techo-scan-file-name directory name)
                                                (car (last directories))))
                  directories))))

(defun techo-scan--kept-elsewhere (file true)
  "Return `auto-save', `lock' or `backup' when one of FILE is there, or nil.
Where Emacs puts them for a buffer that visits FILE, by
`auto-save-file-name-transforms', `lock-file-name-transforms' and
`backup-directory-alist': often no place a listing of FILE's directory
shows.  A lock is a link that names nothing.  A backup counts for FILE's
_trash and _archive names too.  TRUE is the true name of FILE's
directory, by which one made under any other name of it is known."
  (let* ((non-essential t)
         (auto-save (with-temp-buffer
                      (let ((buffer-file-name file)) (make-auto-save-file-name))))
         (lock (make-lock-file-name file)))
    (cond ((and auto-save (or (file-attributes auto-save)
                              (techo-scan--kept-by-alias-p auto-save file "#" true)))
           'auto-save)
          ((and lock (or (file-attributes lock) (techo-scan--kept-by-alias-p lock file "" true)))
           'lock)
          ((seq-some (lambda (file) (techo-scan--backup-p file true))
                     (list file (concat file "_trash") (concat file "_archive")))
           'backup))))

(defun techo-scan--backup-p (file true)
  "Return non-nil when Emacs's backup of FILE is there, plain or numbered.
TRUE is as `techo-scan--kept-elsewhere' takes it."
  (let* ((backup (cl-letf (((symbol-function 'make-directory) #'ignore))
                   ;; It makes the directory it names.  Nothing here does.
                   (make-backup-file-name file)))
         (directory (file-name-directory backup))
         (base (string-remove-suffix "~" (file-name-nondirectory backup)))
         (completion-ignore-case t) (completion-regexp-list nil))
    (and (file-directory-p directory)
         (or (seq-some (lambda (name)
                         (string-match-p "\\`\\(?:\\.~[0-9]+\\)?~\\'" (substring name (length base))))
                       (file-name-all-completions base directory))
             (techo-scan--kept-by-alias-p backup file "\\(?:\\.~[0-9]+\\)?~" true)))))

(defun techo-scan--kept-by-alias-p (kept file end true)
  "Return non-nil when one like KEPT was made for FILE by another name.
KEPT is what Emacs keeps for FILE.  In a directory for all files its name
is the whole name of FILE, each `/' a `!' and each `!' two, with
END, a regexp, after it.  One there that ends in FILE's own name counts
when the directory it names has the true name TRUE: the person may have
visited FILE through a link nobody told us of.  One whose name can be
read in two ways, for a `!' in a directory's, counts too."
  (let ((where (file-name-directory kept))
        (tail (concat "!" (regexp-quote (string-replace "!" "!!" (file-name-nondirectory file)))
                      end "\\'")))
    (and (string-search "!" (file-name-nondirectory kept))
         (file-directory-p where)
         (seq-some (lambda (name)
                     (let ((directory (substring name (string-search "!" name)
                                                 (string-match tail name))))
                       (or (string-search "!!" directory)
                           (equal (file-name-as-directory true)
                                  (ignore-errors
                                    (file-name-as-directory
                                     (file-truename (concat (string-replace "!" "/" directory) "/"))))))))
                   (directory-files where nil tail t)))))

(provide 'techo-scan)

;;; techo-scan.el ends here
