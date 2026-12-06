;;; techo-store.el --- Techo.el's sync records, held in memory -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Where the sync shell keeps what it must remember: each Note's sync
;; record, keyed by node ID, the server's few fields (the rule-7 flag,
;; the feed's cursor and seq, the account), and the client's one sync
;; record of the restore mark (`.plans/restore-mark.md'): the mark
;; synced to, the marks left behind, whether a sync is due and with
;; which mark, its round, its read count and why it stalled.  Slice 0k
;; keeps them in memory only, behind these few functions, so that
;; milestone M1 can put its SQLite store behind the same ones.  A crash
;; or a restart of Emacs loses all of it; `.plans/one-note.md' says
;; what that costs.
;;
;; A record is a plist.  The store hands out copies and keeps copies, so
;; no caller can change a record behind its back.

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defconst techo-store-fresh-sync
  '(:synced nil :left nil :suspect nil :sends 0 :round 0 :stalled nil)
  "The sync record of a client that has met no mark: synced to none.")

(cl-defstruct (techo-store (:constructor techo-store-create) (:copier nil))
  "Everything the sync shell remembers, in memory."
  (fields nil :documentation "The server's fields, a plist.")
  (records (make-hash-table :test #'equal) :documentation
           "Each Note's record, by node ID.")
  (mark-sync (copy-sequence techo-store-fresh-sync) :documentation
             "The client's one sync record of the restore mark, a plist."))

(defun techo-store-sync (store)
  "Return a copy of STORE's sync record of the restore mark."
  (copy-sequence (techo-store-mark-sync store)))

(defun techo-store-put-sync (store sync)
  "Keep a copy of SYNC as STORE's sync record of the restore mark."
  (setf (techo-store-mark-sync store) (copy-sequence sync)))

(defun techo-store-field (store name)
  "Return the server field NAME of STORE, or nil."
  (plist-get (techo-store-fields store) name))

(defun techo-store-set-field (store name value)
  "Set the server field NAME of STORE to VALUE."
  (setf (techo-store-fields store)
        (plist-put (copy-sequence (techo-store-fields store)) name value)))

(defun techo-store-record (store id)
  "Return a copy of the record of node ID in STORE, or nil."
  (copy-sequence (gethash id (techo-store-records store))))

(defun techo-store-put-record (store id record)
  "Keep a copy of RECORD as node ID's in STORE."
  (puthash id (copy-sequence record) (techo-store-records store)))

(defun techo-store-drop-record (store id)
  "Forget node ID's record in STORE."
  (remhash id (techo-store-records store)))

(defun techo-store-ids (store)
  "Return the node IDs of every record in STORE, sorted."
  (sort (hash-table-keys (techo-store-records store)) #'string<))

(provide 'techo-store)

;;; techo-store.el ends here
