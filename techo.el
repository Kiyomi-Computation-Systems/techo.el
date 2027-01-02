;;; techo.el --- Emacs client for Techo -*- lexical-binding: t; -*-

;; Copyright (c) 2027, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Techo is a personal online notebook.  This client syncs Org files
;; with a Techo server and keeps a local database for offline work.
;;
;; Set `techo-sync-server' to your server's URL, then run
;; `M-x techo-sync-login'.  After that, (techo-start) at the end of your
;; init file signs you in each time Emacs starts.  `docs/' says more.

;;; Code:

(require 'techo-sync)

(provide 'techo)

;;; techo.el ends here
