;;; techo-tree.el --- The Techo directory: its account, its lock, its disk -*- lexical-binding: t; -*-

;; Copyright (c) 2027, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; The Techo directory, the tree, and what must hold before anything in
;; it is read or written (slice M5 A1, `.plans/identity.md'):
;;
;; - `techo-directory', and where it may stand beside the data directory
;;   (`techo-tree-pair-refusal').
;; - The marker `.techo-account' names the one account the tree belongs
;;   to.  It is made once and never written again
;;   (`techo-tree-bind-marker').  It must agree with the file `account'
;;   in the data directory (`techo-tree-judge-accounts').
;; - The lock `.techo-lock': one Emacs on this machine syncs a tree
;;   (`techo-tree-lock-take').  It is an empty file, never written, so a
;;   sync tool has nothing to copy.
;; - The file system under a directory: a network one
;;   (`techo-tree-network-verdict'), or one with no hard links
;;   (`techo-tree-hard-link-refusal').
;;
;; Each answer is data, never a message, and no question is asked here:
;; both are the shell's, which calls this file at each login and open
;; (slice M5 A3, `techo-sync--tree-ready', `techo-sync--take-scope').

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'techo-store)

(defvar org-directory)

(defcustom techo-directory nil
  "The directory of this machine's Techo files, one tree for one account.
Nil means the directory `techo' in `org-directory'.  Keep it apart from
`techo-data-directory': neither may be inside the other."
  :type '(choice (const :tag "techo, in the Org directory" nil) directory)
  :group 'techo)

(defun techo-tree-directory ()
  "Return the name of the Techo directory, which need not exist.
Nothing is made.  Org is loaded when its directory is needed."
  (file-name-as-directory
   ;; A relative name is the home directory's, whatever buffer asks.
   (expand-file-name (or techo-directory
                         (progn (require 'org)
                                (expand-file-name "techo" org-directory)))
                     "~")))

;;;; Where the two directories may be

(defun techo-tree-inside-p (file directory)
  "Return non-nil when FILE is DIRECTORY or is inside it.
Both are true names, absolute and local; neither need exist, and a slash
at the end changes nothing.  Case counts unless DIRECTORY's file system
ignores it (`file-name-case-insensitive-p')."
  (string-prefix-p (file-name-as-directory directory)
                   (file-name-as-directory file)
                   (file-name-case-insensitive-p directory)))

(defun techo-tree-pair-refusal (data tree)
  "Return why the data directory DATA may not go with the tree TREE, or nil.
One of (remote data), (remote tree), (in-tree) for DATA that is TREE or
is inside it, and (holds-tree) for DATA with TREE inside it.  Judged by
true names, and a remote name is never looked at, so no connection
opens.  From `techo-shell-data-dir-refusal'; a synced folder is the
shell's own ground."
  (cond
   ((file-remote-p data) '(remote data))
   ((file-remote-p tree) '(remote tree))
   (t (let ((data (file-truename data))
            (tree (file-truename tree)))
        (cond ((techo-tree-inside-p data tree) '(in-tree))
              ((techo-tree-inside-p tree data) '(holds-tree)))))))

;;;; The marker: the tree's one account

(defconst techo-tree-marker-name ".techo-account"
  "The marker's name in the Techo directory.")

(defun techo-tree-account-id-p (string)
  "Return non-nil when STRING has an account ID's form, a UUID, and no more.
The rule of `techo-sync-account-id-p'."
  (and (stringp string)
       (let ((case-fold-search nil))
         (string-match-p
          (concat "\\`[0-9a-fA-F]\\{8\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{4\\}"
                  "-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{12\\}\\'")
          string))
       t))

(defun techo-tree-marker-text (account)
  "Return the marker's text for ACCOUNT: the ID and one newline.
The same bytes as the file `account' in the data directory."
  (concat account "\n"))

(defun techo-tree-marker-file (tree)
  "Return the name of TREE's marker."
  (expand-file-name techo-tree-marker-name tree))

(defun techo-tree-read-marker (tree)
  "Read TREE's marker, and return what it is.
\(account ID); `no-marker' when TREE is there and nothing at all is at
the marker's name; or `no-tree' when no directory is at TREE's name, or
a link to nothing: its volume may be away.  A volume's own mount point,
left empty while it is away, cannot be told from a new tree.  Else
\(marker-invalid WHY), which is never taken as no marker: WHY is `text'
for a file that holds anything but an account ID and a newline,
`not-a-file' for a directory, a device or a link to nothing, and
\(unreadable PROBLEM) for one that cannot be read or looked for.  At
most 64 bytes are read: a marker is 37."
  (let ((file (techo-tree-marker-file tree)))
    (condition-case problem
        (cond
         ;; `file-attributes' sees a link to nothing, and signals in a
         ;; directory that may not be searched; `file-exists-p' answers
         ;; nil to both (traps.md).
         ((null (file-attributes file))
          (if (file-directory-p tree) 'no-marker 'no-tree))
         ((not (file-regular-p file)) '(marker-invalid not-a-file))
         (t
          (let* ((text (with-temp-buffer
                         (insert-file-contents-literally file nil 0 64)
                         (buffer-string)))
                 (id (string-remove-suffix "\n" text)))
            (if (and (techo-tree-account-id-p id)
                     (equal text (techo-tree-marker-text id)))
                (list 'account id)
              '(marker-invalid text)))))
      (error (list 'marker-invalid (list 'unreadable problem))))))

(defun techo-tree-bind-marker (tree account)
  "Make TREE's marker name ACCOUNT, unless a marker is there.
Hold the tree's lock first (`techo-tree-lock-take').  Return (bound),
also when the marker names ACCOUNT already; (other-account ID) when it
names another; or (bind-failed WHY), WHY being `account-invalid' for an
ACCOUNT that is no ID, what `techo-tree-read-marker' says of a marker
that names none, or the error.

A marker that is there is never written, whatever it holds.  The text
goes to a temporary file in TREE, synced, which then gets the marker's
name as a second one; that fails if the name is taken.  So no reader
sees half a marker, and of two binders one wins.  A kill can leave the
temporary file, `.techo-write-' and more, as a worker's write does.  No
Emacs file lock is taken: a stale one cannot stop it."
  (if (not (techo-tree-account-id-p account))
      '(bind-failed account-invalid)
    (let ((create-lockfiles nil) (write-region-inhibit-fsync nil)
          (write-region-annotate-functions nil)
          (write-region-post-annotation-function nil)
          (coding-system-for-write 'no-conversion)
          (temp nil))
      (condition-case problem
          (unwind-protect
              (progn
                (setq temp (make-temp-file (expand-file-name ".techo-write-" tree)))
                (write-region (techo-tree-marker-text account) nil temp nil 'silent)
                (condition-case nil
                    (progn (add-name-to-file temp (techo-tree-marker-file tree) nil)
                           '(bound))
                  (file-already-exists
                   (pcase (techo-tree-read-marker tree)
                     (`(account ,named)
                      (if (equal named account) '(bound) (list 'other-account named)))
                     (why (list 'bind-failed why))))))
            (when temp (ignore-errors (delete-file temp))))
        (error (list 'bind-failed problem))))))

(defun techo-tree-judge-accounts (data marker)
  "Return what the shell may do, by the accounts DATA and MARKER name.
DATA is what the data directory's file says: (account ID), `no-scope'
when there is none, or `account-invalid'.  MARKER is what
`techo-tree-read-marker' returns.  One account to a data directory and
to a tree, and the two agree (decision P14):

\(first-login)     neither names one: a login may bind both.  The tree
                  may not be there yet.
\(login-as ID)     the tree alone does: a login may bind the data
                  directory, if it answers for ID and no other.
\(bind-tree ID)    the data directory alone does: its scope may open, and
                  the tree may be bound to ID.
\(no-tree ID)      the data directory does, and the tree is not there:
                  ask before making one, for its volume may be away.
\(open ID)         they agree: the scope may open.
\(refuse other-account TREE-ID DATA-ID)  they differ.
\(refuse account-invalid)  the data directory's file names none.
\(refuse marker-invalid WHY)  the marker names none.

A refusal means: open nothing, send nothing, write neither file.  What is
of no known form is refused, never taken as absent."
  (let ((ours (and (eq (car-safe data) 'account) (cadr data)))
        (trees (and (eq (car-safe marker) 'account) (cadr marker))))
    (cond
     ((not (or ours (eq data 'no-scope))) '(refuse account-invalid))
     ((not (or trees (memq marker '(no-marker no-tree))))
      (list 'refuse 'marker-invalid (car (cdr-safe marker))))
     ((and ours trees)
      (if (equal ours trees)
          (list 'open ours)
        (list 'refuse 'other-account trees ours)))
     (ours (list (if (eq marker 'no-tree) 'no-tree 'bind-tree) ours))
     (trees (list 'login-as trees))
     (t '(first-login)))))

;;;; The lock: one Emacs to a tree

;; SQLite's lock on an empty file, as the scope's lock is, but with
;; nothing written.  The system frees it when its Emacs ends, however it
;; ends: what a kill leaves is the empty file, which locks nothing, and
;; the next take is an ordinary one.  So nothing is ever taken over, and
;; nothing deletes the file: a deleted one lets two Emacs in (traps.md).
;; It is this machine's: another on the same folder is not seen.

(defconst techo-tree-lock-name ".techo-lock"
  "The lock file's name in the Techo directory.")

(defun techo-tree-lock-take (tree)
  "Take the lock of TREE, a directory that is there.
Take the scope's lock first, and let it go if this is refused.  Return
\(lock LOCK), to keep in a variable until `techo-tree-lock-release': a
LOCK that is garbage is let go.  Return (held-elsewhere FILE) when
another Emacs holds it, or this one already; FILE is the lock file.
Return (lock-failed PROBLEM) for any other error.  Both come at once
and hold nothing.

Two Emacs that take it at one moment can both be told `held-elsewhere',
though neither has it.  So the caller tries again after a short random
wait before it believes the answer.

While LOCK is held this Emacs refuses to open the lock file, by TREE's
name as given and by its true name (`techo-store-guarded'), since
closing it would free the lock.  Not caught, and not noticed by
`techo-tree-lock-held-p': an open by another name, a hard link's say,
and the lock file as the input of `call-process'."
  (condition-case problem
      ;; Not the true name: the guard takes that one too, from this.
      (let* ((file (expand-file-name techo-tree-lock-name tree))
             (lock (techo-store-lock-acquire-unwritten file)))
        (if lock (list 'lock lock) (list 'held-elsewhere file)))
    (error (list 'lock-failed problem))))

(defun techo-tree-lock-held-p (lock)
  "Return non-nil while LOCK is open and its file the one this Emacs locked.
Nil once it is released or its connection closed, and once the file was
deleted or replaced: another Emacs may hold the new one.
A lock freed by a stray close, past the guard, is not noticed here; the
scope's lock notices it on its own file."
  (and (ignore-errors (techo-store-lock-in-place-p lock)) t))

(defun techo-tree-lock-release (lock)
  "Give up LOCK.  Its file stays, empty."
  (techo-store-lock-release lock))

;;;; The file system under a directory

(defconst techo-tree-network-types
  '(;; Linux.
    "nfs" "nfs4" "cifs" "smb3" "9p" "afs" "ceph" "lustre"
    "fuse.sshfs" "fuse.rclone" "fuse.glusterfs" "fuse.s3fs" "fuse.davfs"
    ;; GNOME's mounts, and a virtual machine's folders on its host.
    "fuse.gvfsd-fuse" "vboxsf"
    ;; macOS, where nfs is one too.
    "smbfs" "afpfs" "webdav")
  "File system types that are a network's (decision P12).
From memory; the FUSE ones and macOS's are not checked against a mount.")

(defconst techo-tree-local-types
  '("ext2" "ext3" "ext4" "xfs" "btrfs" "zfs" "f2fs" "bcachefs" "jfs" "reiserfs"
    "tmpfs" "overlay" "ecryptfs" "vfat" "exfat" "ntfs" "ntfs3" "fuseblk"
    "apfs" "hfs" "msdos")
  "File system types that are this machine's own.
From memory.  One in neither list is allowed, and told (P12).")

(defun techo-tree-network-verdict (place type)
  "Return whether PLACE may be on a file system of TYPE (decision P12).
PLACE is `data' for the data directory or `tree' for the Techo
directory.  TYPE is what `techo-tree-file-system-type' returns, nil when
it is not known.  Return (allow); (allow unknown TYPE), which the shell
tells; (refuse network TYPE) for the data directory, whose store can be
damaged there; or (ask network TYPE) for the tree."
  (cond
   ((member type techo-tree-network-types)
    (if (eq place 'tree) (list 'ask 'network type) (list 'refuse 'network type)))
   ((member type techo-tree-local-types) '(allow))
   (t (list 'allow 'unknown type))))

(defun techo-tree-mounts (format text)
  "Return the mounts TEXT lists, in its order, as ((POINT . TYPE) ...).
POINT is the mount point, TYPE the file system's type, a string.  FORMAT
says what TEXT is: `mountinfo', Linux's /proc/self/mountinfo, or
`mount', what macOS's `mount' prints.

In `mountinfo' a line is fields between single spaces: the fifth is the
point; then come options, as many as there are, and a lone hyphen, and
the type is the field after it.  A space, a tab, a newline and a
backslash in the point are written as a backslash and three octal
digits.  In `mount' a line is SOURCE on POINT (TYPE, OPTIONS), and POINT
may hold spaces and parentheses.  A line of another form is passed
over.

In `mountinfo' a mount that a later one covers is left out
\(`techo-tree--reachable'): NFS on /mnt hides a disk on /mnt/x.  What
macOS's `mount' prints does not show that, so there the hidden one
counts."
  (let (mounts)
    (dolist (line (split-string text "\n" t))
      (pcase format
        ('mountinfo
         (let* ((fields (split-string line " "))
                (point (nth 4 fields))
                ;; The separator, never the point or the root.
                (type (cadr (member "-" (nthcdr 6 fields)))))
           (when type
             (push (list (car fields) (cadr fields)
                         (cons (replace-regexp-in-string
                                "\\\\\\(?:040\\|011\\|012\\|134\\)"
                                (lambda (code)
                                  (string (string-to-number (substring code 1) 8)))
                                point t t)
                               type))
                   mounts))))
        ('mount
         (when (string-match "\\`.*? on \\(/.*\\) (\\([^,)]+\\)[,)]" line)
           (push (cons (match-string 1 line) (match-string 2 line)) mounts)))))
    (setq mounts (nreverse mounts))
    (if (eq format 'mountinfo) (techo-tree--reachable mounts) mounts)))

(defun techo-tree--reachable (rows)
  "Return the mounts of ROWS that no other covers, in their order.
Each row is (ID PARENT (POINT . TYPE)), as `mountinfo' has them: PARENT
is the ID of the mount that POINT is a directory of.  Of two mounts on
one PARENT, one whose point is inside the other's cannot be reached: the
way to it goes into the other.  Nor can what is mounted on it."
  (let ((hidden (make-hash-table :test #'equal)) (more t)
        (rows (mapcar (pcase-lambda (`(,id ,parent ,mount))
                        (list id parent (file-name-as-directory (car mount)) mount))
                      rows)))
    (while more
      (setq more nil)
      (pcase-dolist (`(,id ,parent ,point ,_) rows)
        (when (and (not (gethash id hidden))
                   (or (gethash parent hidden)
                       (seq-some (pcase-lambda (`(,other ,its-parent ,its-point ,_))
                                   (and (equal its-parent parent)
                                        ;; The first root is its own parent.
                                        (not (equal other parent))
                                        (not (equal its-point point))
                                        (string-prefix-p its-point point)))
                                 rows)))
          (puthash id t hidden)
          (setq more t))))
    (cl-loop for (id _ _ mount) in rows
             unless (gethash id hidden) collect mount)))

(defun techo-tree-mount-of (file mounts &optional ignore-case)
  "Return the mount FILE is on, one of MOUNTS, as (POINT . TYPE), or nil.
FILE is a true name, absolute; it need not exist.  MOUNTS is what
`techo-tree-mounts' returns.  The longest POINT that is FILE or a
directory above it; of two mounts on one POINT the later, which hides
the other.  Case counts unless IGNORE-CASE, for macOS, whose disks
mostly ignore it."
  (let ((name (file-name-as-directory file))
        (best nil)
        (longest 0))
    (dolist (mount mounts best)
      (let ((point (file-name-as-directory (car mount))))
        (when (and (>= (length point) longest)
                   (string-prefix-p point name ignore-case))
          (setq best mount
                longest (length point)))))))

(defun techo-tree--read-whole (file)
  "Return the bytes of FILE, one of /proc's, to its end.
Read a part at a time: asked for all of such a file, Emacs 30.2 stops
at 16,384 bytes and says nothing."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (let ((at 0) (got 1))
      (while (> got 0)
        (goto-char (point-max))
        (setq got (cadr (insert-file-contents-literally file nil at (+ at 65536)))
              at (+ at got))))
    (buffer-string)))

(defun techo-tree--mount-table ()
  "Return (FORMAT TEXT), this machine's mounts as `techo-tree-mounts' takes them.
Nil when they cannot be read, or on a system that is not known."
  (let ((coding (coding-system-change-eol-conversion
                 (or file-name-coding-system default-file-name-coding-system 'utf-8)
                 'unix))
        (default-directory "/"))
    (ignore-errors
      (pcase system-type
        ('gnu/linux
         (list 'mountinfo
               (decode-coding-string (techo-tree--read-whole "/proc/self/mountinfo") coding)))
        ('darwin
         (with-temp-buffer
           (let ((coding-system-for-read coding))
             (and (eql 0 (call-process "/sbin/mount" nil '(t nil) nil))
                  (list 'mount (buffer-string))))))))))

(defun techo-tree-file-system-type (file)
  "Return the type of the file system FILE is on, a string, or nil.
FILE need not exist: the directory above it that does is judged.  Nil
when the type cannot be told, and for a remote FILE, which is not looked
at."
  (unless (file-remote-p file)
    ;; The true name first: looking is what mounts an automounted home.
    (let* ((file (file-truename file))
           (table (techo-tree--mount-table)))
      (and table
           (cdr (techo-tree-mount-of file (apply #'techo-tree-mounts table)
                                     (eq (car table) 'mount)))))))

(defun techo-tree-hard-link-refusal (directory)
  "Return why files in DIRECTORY cannot be given a second name, or nil.
Techo makes each new file by one, so that it never replaces a file that
is there.  Tried with two temporary files, both gone again on every way
out; what a kill leaves is named as a worker's write's is.  Return
\(no-hard-links PROBLEM), on exFAT say, or (not-writable PROBLEM) when
not even a first file can be made."
  (let ((inhibit-quit t) (create-lockfiles nil)
        (prefix (expand-file-name ".techo-write-" directory))
        (first nil) (second nil) (linked nil))
    (unwind-protect
        (condition-case problem
            (progn
              (setq first (make-temp-file prefix)
                    second (make-temp-name prefix))
              (condition-case problem
                  (progn (add-name-to-file first second nil)
                         (setq linked t)
                         nil)
                (file-error (list 'no-hard-links problem))))
          (file-error (list 'not-writable problem)))
      ;; An error can come after the link is made.  A file of another
      ;; program's at the second name is not ours to delete.
      (when (and second (or linked (ignore-errors (techo-tree--one-file-p first second))))
        (ignore-errors (delete-file second)))
      (when first (ignore-errors (delete-file first))))))

(defun techo-tree--one-file-p (one other)
  "Return non-nil when the names ONE and OTHER are one file's."
  (let ((mine (file-attributes one)) (its (file-attributes other)))
    (and mine its
         (equal (file-attribute-file-identifier mine)
                (file-attribute-file-identifier its)))))

(provide 'techo-tree)

;;; techo-tree.el ends here
