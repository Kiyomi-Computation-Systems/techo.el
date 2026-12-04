;;; check-incoming-writes.el --- Incoming persistence specifications -*- lexical-binding: t; -*-

(require 'ert)
(load (expand-file-name "incoming-write.el" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(ert-deftest techo-in-live-apply-persists-target ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (result (techo-in-apply db plan)) (base (techo-in-base db techo-in-first))
           (observed (techo-in-observe (car base) techo-in-first)))
      (should (equal (list result (nth 1 base) (nth 2 base) (plist-get observed :image))
                     (list 'applied 8 (techo-in-target-image target) (techo-in-target-image target)))))))

(ert-deftest techo-in-recovery-acknowledges-confirmed-target ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((target (techo-in-fixture-target)))
      (techo-in-prepare db target)
      (let ((file (car (techo-in-base db techo-in-first))))
        (techo-in-put-file file (string-replace techo-in-first-image (techo-in-target-image target)
                                               (techo-in-file-text file))))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first)))
                     '(applied 8))))))

(ert-deftest techo-in-dirty-shared-file-defers ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (file (car (techo-in-base db techo-in-first))))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-max)) (insert "Unsaved sibling edit.\n"))
      (should (equal (list (techo-in-apply db plan) (nth 1 (techo-in-base db techo-in-first)))
                     '(deferred 7))))))

(defun techo-in-replace-externally (file text)
  "Replace FILE with TEXT as a sync tool does: a new file renamed over it.
A `write-region' to a file a buffer visits would ask Emacs's supersession
question, which batch Emacs turns into an error (traps.md)."
  (let ((temp (make-temp-file (expand-file-name ".sync-tmp-" (file-name-directory file)))))
    (techo-in-put-file temp text)
    (rename-file temp file t)))

(defun techo-in-count (db table id)
  (caar (sqlite-select db (format "SELECT count(*) FROM %s WHERE id=?" table) (list id))))

(defun techo-in-required (db id)
  (or (caar (sqlite-select db "SELECT required FROM inbox WHERE id=?" (list id))) 'none))

(defun techo-in-crash-observation (cut)
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (sqlite-close db) (setq db nil)
    (techo-probe-run-to-cut techo-in-source (list 'techo-in-child dir (list 'quote cut)) dir cut)
    (setq db (techo-probe-open dir))
    (let* ((target (techo-in-fixture-target)) (base (techo-in-base db techo-in-first))
           (image (plist-get (techo-in-observe (car base) techo-in-first) :image))
           (pre (list (nth 1 base) (techo-in-count db "intent" techo-in-first)
                      (techo-in-required db techo-in-first)
                      (cond ((equal image (techo-in-target-image target)) 'target)
                            ((equal image techo-in-first-image) 'before) (t 'unexpected))))
           (writes 0) result repeats)
      (cl-letf (((symbol-function 'save-buffer) (lambda (&rest _) (setq writes (1+ writes))))
                ((symbol-function 'techo-lb-write-file) (lambda (&rest _) (setq writes (1+ writes)))))
        (setq result (techo-in-recover db techo-in-first))
        (setq repeats (list (techo-in-recover db techo-in-first) (techo-in-recover db techo-in-first))))
      (setq base (techo-in-base db techo-in-first))
      (list pre result
            (list (nth 1 base) (techo-in-count db "intent" techo-in-first)
                  (techo-in-required db techo-in-first) (techo-in-count db "review" techo-in-first))
            (nth 2 base) (nth 3 base) (nth 4 base) repeats writes
            (caar (sqlite-select db "SELECT cursor FROM meta"))))))

(defmacro techo-in-crash-spec (name cut pre result post repeats)
  `(ert-deftest ,name ()
     (message "crash checkpoint: %s" ',cut)
     (let* ((revision (car ',post)) (target (techo-in-fixture-target))
            (image (if (= revision 8) (techo-in-target-image target) techo-in-first-image))
            (tags (if (= revision 8) techo-in-tags "[\"work\"]"))
            (payload (if (= revision 8) (techo-in-target-payload target)
                       (format "{\"id\":\"%s\",\"revision\":7,\"tags\":[\"work\"]}" techo-in-first))))
       (should (equal (techo-in-crash-observation ',cut)
                      (list ',pre ',result ',post image tags payload ',repeats 0 41))))))

(techo-in-crash-spec techo-in-crash-before-intent before-intent-commit
                    (7 0 8 before) queued (7 0 8 0) (queued queued))
;; L4: an intent whose node is still its before-image was never
;; written; recovery retires it, and the incoming work waits queued.
(techo-in-crash-spec techo-in-crash-after-intent intent-committed
                    (7 1 8 before) retired (7 0 8 0) (queued queued))
(techo-in-crash-spec techo-in-crash-before-save buffer-written
                    (7 1 8 before) retired (7 0 8 0) (queued queued))
(techo-in-crash-spec techo-in-crash-after-save file-saved
                    (7 1 8 target) applied (8 0 none 0) (settled settled))
(techo-in-crash-spec techo-in-crash-during-ack ack-before-commit
                    (7 1 8 target) applied (8 0 none 0) (settled settled))
(techo-in-crash-spec techo-in-crash-after-ack ack-committed
                    (8 0 none target) settled (8 0 none 0) (settled settled))

(ert-deftest techo-in-tag-only-target-must-be-on-disk ()
  ;; The prose on disk is the target's; only the tags differ.  Recovery
  ;; does not take that for the target: the node is its before-image,
  ;; so the intent is retired (L4) and the base stays.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (techo-in-prepare db (techo-in-fixture-target))
    (should (equal (list (techo-in-recover db techo-in-first)
                        (nth 1 (techo-in-base db techo-in-first))
                        (plist-get (techo-in-observe (expand-file-name "tasks.org" dir) techo-in-first) :image))
                   (list 'retired 7 techo-in-first-image)))))

(ert-deftest techo-in-newer-notification-survives-old-ack ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (sqlite-close db) (setq db nil)
    (techo-probe-run-to-cut techo-in-source (list 'techo-in-child dir ''file-saved) dir 'file-saved)
    (setq db (techo-probe-open dir))
    (techo-in-notify db techo-in-first 9)
    (should (equal (list (techo-in-recover db techo-in-first) (techo-in-required db techo-in-first)
                        (nth 1 (techo-in-base db techo-in-first)) (techo-in-recover db techo-in-first)
                        (caar (sqlite-select db "SELECT cursor FROM meta")))
                   '(applied 9 8 queued 41)))))

(ert-deftest techo-in-other-file-continues-while-shared-file-dirty ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8) (techo-in-notify db techo-in-note 8)
    (let ((first (techo-in-prepare db (techo-in-fixture-target)))
          (note (techo-in-prepare db (techo-in-fixture-target techo-in-note))))
      (with-current-buffer (find-file-noselect (expand-file-name "tasks.org" dir))
        (goto-char (point-max)) (insert "Unsaved sibling.\n"))
      (should (equal (list (techo-in-apply db first) (techo-in-apply db note)
                          (nth 1 (techo-in-base db techo-in-first)) (nth 1 (techo-in-base db techo-in-note))
                          (techo-in-file-text (expand-file-name "tasks.org" dir)))
                     (list 'deferred 'applied 7 8
                           (concat "#+title: Tasks\n" techo-in-first-image techo-in-second-image)))))))

(ert-deftest techo-in-prepare-defers-modified-file ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (with-current-buffer (find-file-noselect (expand-file-name "tasks.org" dir))
      (goto-char (point-max)) (insert "Unsaved sibling.\n"))
    (should (equal (list (techo-in-prepare db (techo-in-fixture-target))
                        (techo-in-count db "intent" techo-in-first) (techo-in-required db techo-in-first))
                   '(deferred 0 8)))))

(ert-deftest techo-in-saved-sibling-preserved ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (sibling (string-replace "Sibling prose." "Saved sibling edit." techo-in-second-image)))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min)) (search-forward "Sibling prose.")
        (replace-match "Saved sibling edit." t t) (let ((make-backup-files nil)) (save-buffer)))
      (should (equal (list (techo-in-apply db plan) (techo-in-file-text file)
                          (nth 1 (techo-in-base db techo-in-second)))
                     (list 'applied (concat "#+title: Tasks\n" (techo-in-target-image target) sibling) 7))))))

(ert-deftest techo-in-saved-local-edit-retains-review-inputs ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (local (string-replace "Prose." "User edit." techo-in-first-image)))
      (techo-in-put-file file (concat "#+title: Tasks\n" local techo-in-second-image))
      (let ((result (techo-in-apply db plan)))
        (should (equal (list result (nth 1 (techo-in-base db techo-in-first))
                            (car (sqlite-select db "SELECT base_image,target_image,payload,local_image FROM review WHERE id=?"
                                                (list techo-in-first)))
                            (techo-in-file-text file))
                       (list 'review 7 (list techo-in-first-image (techo-in-target-image target)
                                            (techo-in-target-payload target) local)
                             (concat "#+title: Tasks\n" local techo-in-second-image))))))))

(defun techo-in-identity-refusal (mode)
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (file (expand-file-name "tasks.org" dir))
           (text (if (eq mode 'missing)
                     (string-replace techo-in-first "different-id" (techo-in-file-text file))
                   (concat (techo-in-file-text file) techo-in-first-image))))
      (techo-in-put-file file text)
      (list (techo-in-apply db plan) (equal text (techo-in-file-text file))
            (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "review" techo-in-first)))))

(ert-deftest techo-in-missing-id-preserves-file ()
  (should (equal (techo-in-identity-refusal 'missing) '(review t 7 1))))

(ert-deftest techo-in-duplicate-id-preserves-file ()
  (should (equal (techo-in-identity-refusal 'duplicate) '(review t 7 1))))

(ert-deftest techo-in-external-file-change-not-overwritten ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target))) (file (expand-file-name "tasks.org" dir))
           (external (concat (techo-in-file-text file) "External writer.\n")))
      (find-file-noselect file)
      (techo-in-put-file file external)
      (should (equal (list (techo-in-apply db plan) (techo-in-file-text file)
                          (caar (sqlite-select db "SELECT reason FROM review")))
                     (list 'review external "file-changed"))))))

(ert-deftest techo-in-late-permission-cannot-retire-new-intent ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (old (techo-in-prepare db target)))
      (techo-in-apply db old)
      (techo-in-notify db techo-in-first 9)
      (let* ((next (copy-techo-in-target target))
             (_ (setf (techo-in-target-revision next) 9
                      (techo-in-target-payload next)
                      (string-replace "\"revision\":8" "\"revision\":9" (techo-in-target-payload next))))
             (current (techo-in-prepare db next)))
        (should (equal (list (techo-in-apply db old) (car (techo-in-intent db techo-in-first))
                            (techo-in-plan-token current) (nth 1 (techo-in-base db techo-in-first))
                            (techo-in-required db techo-in-first))
                       '(stale 2 2 8 9)))))))

(ert-deftest techo-in-invalid-target-does-not-create-intent ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((target (techo-in-fixture-target)))
      (setf (techo-in-target-image target) techo-in-first-image)
      (should (equal (list (techo-in-prepare db target) (techo-in-count db "intent" techo-in-first)
                          (caar (sqlite-select db "SELECT serial FROM meta")))
                     '(invalid 0 0))))))

(ert-deftest techo-in-old-target-cannot-cover-newer-notification ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 9)
    (should (equal (list (techo-in-prepare db (techo-in-fixture-target))
                        (techo-in-count db "intent" techo-in-first) (techo-in-required db techo-in-first))
                   '(stale 0 9)))))

(ert-deftest techo-in-recovery-defers-unsaved-edits ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (techo-in-prepare db (techo-in-fixture-target))
    (with-current-buffer (find-file-noselect (expand-file-name "tasks.org" dir))
      (goto-char (point-max)) (insert "Unsaved review input.\n"))
    (should (equal (list (techo-in-recover db techo-in-first)
                        (techo-in-count db "review" techo-in-first) (nth 1 (techo-in-base db techo-in-first)))
                   '(deferred 0 7)))))

(ert-deftest techo-in-ack-rechecks-actual-disk ()
  ;; The target was written, then the file changed again before the
  ;; acknowledgment.  Back to the before-image, the intent is retired
  ;; (L4); to a third text, it goes to review.  Neither is acknowledged.
  (let ((ack (lambda (first)
               (techo-in-with-fixture
                 (techo-in-notify db techo-in-first 8)
                 (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
                        (file (expand-file-name "tasks.org" dir))
                        (external (concat "#+title: Tasks\n" first techo-in-second-image)))
                   (techo-in-put-file file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
                   (techo-in-put-file file external)
                   (list (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                         (nth 1 (techo-in-base db techo-in-first))
                         (equal external (techo-in-file-text file))))))))
    (should (equal (list (funcall ack techo-in-first-image)
                         (funcall ack (string-replace "Prose." "Third text." techo-in-first-image)))
                   '((retired 7 t) (review 7 t))))))

(ert-deftest techo-in-base-cas-prevents-revision-regression ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 9)
    (let* ((target (techo-in-fixture-target nil 9)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)))
      (techo-in-put-file file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (sqlite-execute db "UPDATE base SET revision=10,payload=? WHERE id=?"
                      (list (string-replace "\"revision\":7" "\"revision\":10"
                                            (nth 4 (techo-in-base db techo-in-first))) techo-in-first))
      (should (equal (list (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                          (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "intent" techo-in-first)
                          (techo-in-required db techo-in-first))
                     '(stale 10 1 9))))))

(defun techo-in-diverge (file)
  "Write a third image of First into FILE: neither its base nor the target."
  (techo-in-put-file file (string-replace "Prose." "Third text." (techo-in-file-text file))))

(ert-deftest techo-in-review-stays-frozen-until-resolution ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)))
      (techo-in-diverge file)
      (techo-in-recover db techo-in-first)
      (techo-in-put-file file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (should (equal (list (techo-in-recover db techo-in-first) (techo-in-apply db plan)
                          (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "review" techo-in-first))
                     '(review review 7 1))))))

(ert-deftest techo-in-recovery-refuses-stale-cached-buffer ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (_ (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)) (old (techo-in-file-text file)))
      (find-file-noselect file)
      (techo-in-put-file file (string-replace techo-in-first-image (techo-in-target-image target) old))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                          (with-current-buffer (get-file-buffer file) (buffer-string)))
                     (list 'review 7 old))))))

(ert-deftest techo-in-ack-refuses-stale-cached-sibling ()
  ;; Another writer changes the sibling between the worker's write and
  ;; its acknowledgment: here, as the write's directory is synced.  The
  ;; buffer no longer equals the disk, so the acknowledgment reviews.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (external (concat "#+title: Tasks\n" (techo-in-target-image target)
                             (string-replace "Sibling prose." "External sibling." techo-in-second-image)))
           (techo-lb-sync-function (lambda (paths)
                                     (techo-lb--sync paths)
                                     (unless (equal external (techo-in-file-text file))
                                       (techo-in-replace-externally file external)))))
      (find-file-noselect file)
      (should (equal (list (techo-in-apply db plan) (nth 1 (techo-in-base db techo-in-first))
                          (techo-in-file-text file))
                     (list 'review 7 external))))))

(ert-deftest techo-in-older-or-equal-target-cannot-prepare ()
  (techo-in-with-fixture
    (let ((results (mapcar (lambda (revision)
                             (techo-in-notify db techo-in-first revision)
                             (techo-in-prepare db (techo-in-fixture-target nil revision)))
                           '(6 7))))
      (should (equal (list results (techo-in-count db "intent" techo-in-first)
                           (caar (sqlite-select db "SELECT serial FROM meta"))
                           (nth 1 (techo-in-base db techo-in-first)))
                     '((stale stale) 0 0 7))))))

(ert-deftest techo-in-pending-intent-blocks-second-prepare ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (first (techo-in-prepare db target)))
      (techo-in-notify db techo-in-first 9)
      (should (equal (list (condition-case err (techo-in-prepare db (techo-in-fixture-target nil 9))
                             (error (car err)))
                           (techo-in-intent db techo-in-first) (techo-in-required db techo-in-first))
                     (list 'stale (list (techo-in-plan-token first) 7 8 techo-in-first-image
                                        (techo-in-target-image target) techo-in-tags
                                        (techo-in-target-payload target))
                           9))))))

(ert-deftest techo-in-payload-revision-must-match-target ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((target (techo-in-fixture-target)))
      (setf (techo-in-target-payload target)
            (string-replace "\"revision\":8" "\"revision\":9" (techo-in-target-payload target)))
      (should (equal (list (techo-in-prepare db target) (techo-in-count db "intent" techo-in-first)
                           (caar (sqlite-select db "SELECT serial FROM meta")))
                     '(invalid 0 0))))))

(ert-deftest techo-in-payload-tags-must-match-target ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((target (techo-in-fixture-target)))
      (setf (techo-in-target-payload target)
            (string-replace (concat "\"tags\":" techo-in-tags) "\"tags\":[\"work\"]"
                            (techo-in-target-payload target)))
      (should (equal (list (techo-in-prepare db target) (techo-in-count db "intent" techo-in-first)
                           (caar (sqlite-select db "SELECT serial FROM meta")))
                     '(invalid 0 0))))))

(ert-deftest techo-in-apply-defers-buffer-modified-under-another-name ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir))
           (text (techo-in-file-text file)))
      (make-symbolic-link file alias)
      (with-current-buffer (find-file-noselect alias)
        (goto-char (point-max)) (insert "Unsaved edit through a link.\n"))
      (should (equal (list (techo-in-apply db plan) (nth 1 (techo-in-base db techo-in-first))
                           (techo-in-count db "review" techo-in-first) (techo-in-file-text file))
                     (list 'deferred 7 0 text))))))

(ert-deftest techo-in-narrowed-buffer-applies-whole-file ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min)) (search-forward "* TODO Second") (org-narrow-to-subtree))
      (should (equal (list (techo-in-apply db plan) (nth 1 (techo-in-base db techo-in-first))
                           (techo-in-file-text file))
                     (list 'applied 8 (concat "#+title: Tasks\n" (techo-in-target-image target)
                                              techo-in-second-image)))))))

(ert-deftest techo-in-interrupted-replacement-leaves-buffer-intact ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (file (expand-file-name "tasks.org" dir)) (text (techo-in-file-text file))
           (buffer (find-file-noselect file)) (changes 0))
      (with-current-buffer buffer
        (add-hook 'after-change-functions
                  (lambda (&rest _) (when (= 1 (cl-incf changes)) (error "Interrupted")))
                  nil t))
      (should (equal (list (condition-case err (techo-in-apply db plan) (error (cadr err)))
                           (with-current-buffer buffer (buffer-string))
                           (techo-in-file-text file) (nth 1 (techo-in-base db techo-in-first)))
                     (list "Interrupted" text text 7))))))

(ert-deftest techo-in-ack-refuses-reviewed-intent ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)))
      (techo-in-diverge file)
      (techo-in-recover db techo-in-first)
      (techo-in-put-file file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (should (equal (list (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                           (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "intent" techo-in-first)
                           (techo-in-count db "review" techo-in-first) (techo-in-required db techo-in-first))
                     '(review 7 1 1 8))))))

(ert-deftest techo-in-recovery-names-stale-cache-as-file-change ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((file (expand-file-name "tasks.org" dir)))
      (techo-in-prepare db (techo-in-fixture-target))
      (find-file-noselect file)
      (techo-in-put-file file (concat (techo-in-file-text file) "External writer.\n"))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                           (caar (sqlite-select db "SELECT reason FROM review WHERE id=?"
                                                (list techo-in-first))))
                     '(review 7 "file-changed"))))))

(ert-deftest techo-in-recovery-refuses-duplicated-target ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (file (expand-file-name "tasks.org" dir))
           (text (concat "#+title: Tasks\n"
                         (string-replace "Prose." "Edited copy." (techo-in-target-image target))
                         (techo-in-target-image target) techo-in-second-image)))
      (techo-in-prepare db target)
      (techo-in-put-file file text)
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                           (techo-in-count db "intent" techo-in-first)
                           (car (sqlite-select db "SELECT reason,local_image FROM review WHERE id=?"
                                               (list techo-in-first)))
                           (techo-in-file-text file))
                     (list 'review 7 1 (list "uncertain-write" text) text))))))

(ert-deftest techo-in-recovery-reads-narrowed-buffer-whole ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((target (techo-in-fixture-target)) (file (expand-file-name "tasks.org" dir)))
      (techo-in-prepare db target)
      (techo-in-put-file file (string-replace techo-in-first-image (techo-in-target-image target)
                                             (techo-in-file-text file)))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min)) (search-forward "* TODO Second") (org-narrow-to-subtree))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                           (techo-in-count db "review" techo-in-first))
                     '(applied 8 0))))))

(defun techo-in-attempt (db target)
  "Prepare TARGET in DB, apply any permission granted, and return what moved.
The list is prepare's result (`plan' for a permission), apply's result, the
node's intent count, base revision and payload, and its file's text.  A signal
comes back as data, so a wrong path fails the assertion instead of erroring."
  (let* ((id (techo-in-target-id target))
         (plan (condition-case err (techo-in-prepare db target) (error err)))
         (result (and (techo-in-plan-p plan)
                      (condition-case err (techo-in-apply db plan) (error err))))
         (base (techo-in-base db id)))
    (list (if (techo-in-plan-p plan) 'plan plan) result (techo-in-count db "intent" id)
          (nth 1 base) (nth 4 base) (techo-in-file-text (car base)))))

(defun techo-in-refused (status)
  "Return what `techo-in-attempt' gives for First when prepare answers STATUS."
  (list status nil 0 7 (format "{\"id\":\"%s\",\"revision\":7,\"tags\":[\"work\"]}" techo-in-first)
        (concat "#+title: Tasks\n" techo-in-first-image techo-in-second-image)))

(defun techo-in-applied (target)
  "Return what `techo-in-attempt' gives when TARGET for First is applied."
  (list 'plan 'applied 0 (techo-in-target-revision target) (techo-in-target-payload target)
        (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image)))

(ert-deftest techo-in-payload-id-must-name-target ()
  "The payload must carry the target's own id, exactly.
That applies; the sibling's id, a truncated id, null or no id is refused before
any intent, base or file changes."
  (let* ((own (concat "\"id\":\"" techo-in-first "\","))
         (fields (list own (concat "\"id\":\"" techo-in-second "\",")
                       (concat "\"id\":\"" (substring techo-in-first 0 -1) "\",")
                       "\"id\":null," ""))
         (targets (mapcar (lambda (field)
                            (let ((target (techo-in-fixture-target)))
                              (setf (techo-in-target-payload target)
                                    (string-replace own field (techo-in-target-payload target)))
                              target))
                          fields)))
    (should (equal (mapcar (lambda (target)
                             (techo-in-with-fixture
                               (techo-in-notify db techo-in-first 8)
                               (techo-in-attempt db target)))
                           targets)
                   (cons (techo-in-applied (car targets))
                         (make-list 4 (techo-in-refused 'invalid)))))))

(ert-deftest techo-in-target-image-is-one-whole-node ()
  "A target image is the node's whole subtree and nothing beside it.
The fixture's image, child heading included, is written, as is a Note's whole
file with its headings; with a sibling heading after it, or a heading or text
before it, the Task is refused before anything changes."
  (let* ((image (techo-in-target-image (techo-in-fixture-target)))
         (targets (mapcar (lambda (text)
                            (let ((target (techo-in-fixture-target)))
                              (setf (techo-in-target-image target) text)
                              target))
                          (list image (concat image "* Extra sibling\n") (concat "* Before\n" image)
                                (concat "Preamble.\n" image)))))
    (should (equal (mapcar (lambda (target)
                             (techo-in-with-fixture
                               (techo-in-notify db techo-in-first 8)
                               (techo-in-attempt db target)))
                           targets)
                   (cons (techo-in-applied (car targets)) (make-list 3 (techo-in-refused 'invalid)))))
    (let ((note (techo-in-fixture-target techo-in-note)))
      (should (equal (techo-in-with-fixture
                       (techo-in-notify db techo-in-note 8)
                       (techo-in-attempt db note))
                     (list 'plan 'applied 0 8 (techo-in-target-payload note) (techo-in-target-image note)))))))

(defun techo-in-ack-with-buffer (edit)
  "Save First's target to disk, visit it, run EDIT there, then acknowledge.
Return the acknowledgment with the rows it left and whether the file still
holds the saved target; then a second acknowledgment, after reverting the
buffer to disk."
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (saved (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
           (ack (lambda ()
                  (list (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                        (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "intent" techo-in-first)
                        (techo-in-count db "review" techo-in-first) (techo-in-required db techo-in-first)
                        (equal saved (techo-in-file-text file))))))
      (techo-in-put-file file saved)
      (with-current-buffer (find-file-noselect file) (funcall edit))
      (let ((first (funcall ack)))
        (with-current-buffer (get-file-buffer file) (revert-buffer t t t))
        (list first (funcall ack))))))

(ert-deftest techo-in-ack-defers-while-buffer-modified ()
  "Acknowledgment waits while the file's own buffer is marked modified.
The modified flag decides, with or without a text change, and the same token
acknowledges once the buffer is reverted.  Another file's unsaved edit does not
hold it; an unmarked buffer that disagrees with disk goes to review instead."
  (let ((deferred '((deferred 7 1 0 8 t) (applied 8 0 0 none t))))
    (should (equal (mapcar #'techo-in-ack-with-buffer
                           (list (lambda () (goto-char (point-max)) (insert "Unsaved edit.\n"))
                                 (lambda () (set-buffer-modified-p t))
                                 (lambda ()
                                   (with-current-buffer (find-file-noselect (expand-file-name "note.org"))
                                     (goto-char (point-max)) (insert "Unsaved note.\n")))
                                 (lambda ()
                                   (goto-char (point-max)) (insert "Unmarked edit.\n")
                                   (set-buffer-modified-p nil))))
                   (list deferred deferred '((applied 8 0 0 none t) (stale 8 0 0 none t))
                         '((review 7 1 1 8 t) (review 7 1 1 8 t)))))))

(ert-deftest techo-in-prepare-needs-covering-notification ()
  "Prepare needs this node's own notification at or below the target revision.
With none, only the sibling's, or one above the target, nothing moves; at or
below it the target applies and retires it, after which a newer target needs
a newer notification."
  (cl-flet ((attempt (notices revisions)
              (techo-in-with-fixture
                (dolist (notice notices) (techo-in-notify db (car notice) (cdr notice)))
                (append (car (last (mapcar (lambda (revision)
                                             (techo-in-attempt db (techo-in-fixture-target nil revision)))
                                           revisions)))
                        (list (techo-in-required db techo-in-first))))))
    (let ((eight (techo-in-fixture-target)) (nine (techo-in-fixture-target nil 9)))
      (should (equal (list (attempt nil '(8))
                           (attempt `((,techo-in-second . 8)) '(8))
                           (attempt `((,techo-in-first . 9)) '(8))
                           (attempt `((,techo-in-first . 8)) '(8))
                           (attempt `((,techo-in-first . 8)) '(9))
                           (attempt `((,techo-in-first . 8)) '(8 9)))
                     (list (append (techo-in-refused 'stale) '(none))
                           (append (techo-in-refused 'stale) '(none))
                           (append (techo-in-refused 'stale) '(9))
                           (append (techo-in-applied eight) '(none))
                           (append (techo-in-applied nine) '(none))
                           (append (cons 'stale (cons nil (cddr (techo-in-applied eight)))) '(none))))))))

(defun techo-in-write-unseen (file text)
  "Write TEXT to FILE behind its buffer, restoring the modtime it recorded.
TEXT must be the file's size: Emacs's modtime check then cannot see the write,
only a comparison of contents can."
  (let* ((buffer (get-file-buffer file)) (seen (with-current-buffer buffer (visited-file-modtime))))
    (techo-in-put-file file text)
    (set-file-times file seen)
    (unless (verify-visited-file-modtime buffer)
      (error "The write to %s is visible to the modtime check" file))))

(defun techo-in-review-after (setup act)
  "Prepare First's target, call SETUP with tasks.org, then ACT with db and plan.
Return ACT's result, the whole review row, the base revision, the intent count,
and whether the file was left as SETUP made it."
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((plan (techo-in-prepare db (techo-in-fixture-target)))
          (file (expand-file-name "tasks.org" dir)))
      (funcall setup file)
      (let ((text (techo-in-file-text file)))
        (list (funcall act db plan)
              (car (sqlite-select db "SELECT id,base_revision,base_image,target_revision,target_image,
                                             payload,local_image,reason FROM review WHERE id=?"
                                  (list techo-in-first)))
              (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "intent" techo-in-first)
              (equal text (techo-in-file-text file)))))))

(ert-deftest techo-in-review-row-keeps-every-input ()
  "Each of the seven routes into review keeps every input under its own reason.
The row holds the frozen base revision and image, the target revision, image
and payload, and the local image observed on disk, each in its own column;
the base, the intent and the file are left alone.  The file change is one
only a comparison of contents can see."
  (let* ((target (techo-in-fixture-target))
         (tasks (lambda (first) (concat "#+title: Tasks\n" first techo-in-second-image)))
         (local (string-replace "Prose." "User edit." techo-in-first-image))
         (external (string-replace "Prose." "PROSE." techo-in-first-image))
         (third (string-replace "Prose." "Third text." techo-in-first-image))
         (duplicate (concat (funcall tasks techo-in-first-image) techo-in-first-image))
         (changed (lambda (file) (find-file-noselect file) (techo-in-write-unseen file (funcall tasks external))))
         (apply-plan (lambda (db plan) (techo-in-apply db plan)))
         (ack (lambda (db plan) (techo-in-ack db techo-in-first (techo-in-plan-token plan))))
         (recover (lambda (db _) (techo-in-recover db techo-in-first)))
         (row (lambda (seen reason)
                (list 'review (list techo-in-first 7 techo-in-first-image 8 (techo-in-target-image target)
                                    (techo-in-target-payload target) seen reason)
                      7 1 t))))
    (should (equal (list (techo-in-review-after changed apply-plan)
                         (techo-in-review-after changed ack)
                         (techo-in-review-after changed recover)
                         (techo-in-review-after (lambda (file) (techo-in-put-file file duplicate)) apply-plan)
                         (techo-in-review-after
                          (lambda (file) (techo-in-put-file file (funcall tasks local))) apply-plan)
                         (techo-in-review-after #'techo-in-diverge ack)
                         (techo-in-review-after #'techo-in-diverge recover))
                   (list (funcall row external "file-changed")
                         (funcall row external "file-changed")
                         (funcall row external "file-changed")
                         (funcall row duplicate "identity")
                         (funcall row local "local-diverged")
                         (funcall row third "disk-diverged")
                         (funcall row third "uncertain-write"))))))

(defun techo-in-apply-over-buffer (setup)
  "Prepare First's target, visit tasks.org, call SETUP there with the file, apply.
Return whether the buffer's recorded modtime still matches the file, apply's
result, the review reason, the base revision and the file's text."
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((plan (techo-in-prepare db (techo-in-fixture-target)))
          (file (expand-file-name "tasks.org" dir)))
      (with-current-buffer (find-file-noselect file) (funcall setup file))
      (list (verify-visited-file-modtime (get-file-buffer file)) (techo-in-apply db plan)
            (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
            (nth 1 (techo-in-base db techo-in-first)) (techo-in-file-text file)))))

(ert-deftest techo-in-apply-compares-buffer-text-with-disk ()
  "Apply writes only when the whole buffer text equals the file on disk.
Neither the modified flag nor the modtime is trusted: an unmarked edit to the
sibling in the buffer, or a same-size external write whose modtime was put
back, goes to review with the file untouched.  A buffer reverted to an external
write agrees with disk, and the target is applied around that write."
  (let* ((tasks (lambda (second first)
                  (concat "#+title: Tasks\n" first (string-replace "Sibling prose." second techo-in-second-image))))
         (external (funcall tasks "Sibling PROSE." techo-in-first-image)))
    (should (equal (list (techo-in-apply-over-buffer
                          (lambda (_)
                            (goto-char (point-min)) (search-forward "Sibling prose.")
                            (replace-match "Sibling draft." t t) (set-buffer-modified-p nil)))
                         (techo-in-apply-over-buffer
                          (lambda (file) (techo-in-write-unseen file external)))
                         (techo-in-apply-over-buffer
                          (lambda (file) (techo-in-put-file file external) (revert-buffer t t t))))
                   (list (list t 'review "file-changed" 7 (funcall tasks "Sibling prose." techo-in-first-image))
                         (list t 'review "file-changed" 7 external)
                         (list t 'applied nil 8 (funcall tasks "Sibling PROSE."
                                                         (techo-in-target-image (techo-in-fixture-target)))))))))

;;; Slice 0i: the local boundary (.plans/local-boundary.md).

(defun techo-in-bytes (file)
  "FILE's bytes."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(ert-deftest techo-in-symlinked-buffer-defers-every-step ()
  ;; L11 and L14, the review's exp-scan.el K3: an unsaved edit in a buffer
  ;; visiting tasks.org through a link was invisible to the guards, which
  ;; matched the file name: prepare made an intent, and recovery and
  ;; acknowledgment went on.  Each finds the buffer by truename and waits.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir))
           (text (techo-in-file-text file)) plan)
      (make-symbolic-link file alias)
      (techo-in-notify db techo-in-first 8)
      (let ((buffer (find-file-noselect alias)))
        (with-current-buffer buffer (goto-char (point-max)) (insert "Unsaved edit via alias.\n"))
        (let ((first (techo-in-prepare db (techo-in-fixture-target))))
          (with-current-buffer buffer (set-buffer-modified-p nil) (revert-buffer t t t))
          (setq plan (techo-in-prepare db (techo-in-fixture-target)))
          (with-current-buffer buffer (goto-char (point-max)) (insert "Unsaved again.\n"))
          (should (equal (list first (techo-in-plan-p plan) (techo-in-recover db techo-in-first)
                               (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                               (techo-in-apply db plan) (techo-in-count db "review" techo-in-first)
                               (nth 1 (techo-in-base db techo-in-first)) (techo-in-file-text file))
                         (list 'deferred t 'deferred 'deferred 'deferred 0 7 text))))))))

(ert-deftest techo-in-apply-through-a-link-updates-the-linked-buffer ()
  ;; L14: an unmodified buffer visiting the file through a link is the
  ;; file's buffer: the apply changes it in place, and the acknowledgment
  ;; finds it equal to the disk.
  (techo-in-with-fixture
    (let ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir)))
      (make-symbolic-link file alias)
      (let ((buffer (find-file-noselect alias)) (target (techo-in-fixture-target)))
        (techo-in-notify db techo-in-first 8)
        (should (equal (list (techo-in-apply db (techo-in-prepare db target))
                             (with-current-buffer buffer (list (buffer-modified-p) (equal (buffer-string) (techo-in-file-text file))))
                             (file-symlink-p alias) (nth 1 (techo-in-base db techo-in-first)))
                       (list 'applied '(nil t) file 8)))))))

(ert-deftest techo-in-recovery-sees-a-stale-buffer-through-a-link ()
  ;; L14: the target reached the disk by another way, while an unmodified
  ;; buffer visiting the file through a link still holds the old text; it
  ;; would write that back on its next save.  Recovery finds it by
  ;; truename and reviews, instead of acknowledging.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir))
           (target (techo-in-fixture-target)))
      (make-symbolic-link file alias)
      (find-file-noselect alias)
      (techo-in-notify db techo-in-first 8)
      (techo-in-prepare db target)
      (techo-in-replace-externally file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                           (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first))))
                     '(review 7 "file-changed"))))))

(ert-deftest techo-in-hard-linked-buffer-defers ()
  ;; L14: a buffer visiting the file through a hard link has another name
  ;; and another truename; its file number, the inode and device, is the
  ;; file's.  Its unsaved edit defers prepare too.
  (techo-in-with-fixture
    (let ((file (expand-file-name "tasks.org" dir)) (other (expand-file-name "hard.org" dir)))
      (add-name-to-file file other)
      (techo-in-notify db techo-in-first 8)
      (with-current-buffer (find-file-noselect other) (goto-char (point-max)) (insert "Unsaved.\n"))
      (should (equal (list (techo-in-prepare db (techo-in-fixture-target)) (techo-in-count db "intent" techo-in-first))
                     '(deferred 0))))))

(ert-deftest techo-in-untouched-intent-is-retired ()
  ;; L4, the review's exp-scan.el K4: an apply deferred by a dirty buffer,
  ;; the edits discarded, Emacs restarted.  Recovery found the file as it
  ;; was and sent a never-written file to review, and the next target
  ;; could not prepare.  An intent whose node is still its before-image
  ;; is retired: the incoming work stays, and the next target prepares.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((file (expand-file-name "tasks.org" dir)) (plan (techo-in-prepare db (techo-in-fixture-target))))
      (with-current-buffer (find-file-noselect file) (goto-char (point-max)) (insert "typing\n"))
      (let ((applied (techo-in-apply db plan)))
        (with-current-buffer (get-file-buffer file) (set-buffer-modified-p nil) (kill-buffer))
        (should (equal (list applied (techo-in-recover db techo-in-first)
                             (techo-in-count db "review" techo-in-first) (techo-in-count db "intent" techo-in-first)
                             (techo-in-required db techo-in-first)
                             (progn (techo-in-notify db techo-in-first 9)
                                    (techo-in-plan-p (techo-in-prepare db (techo-in-fixture-target nil 9)))))
                       '(deferred retired 0 0 8 t)))))))

(ert-deftest techo-in-write-is-durable-before-the-ack ()
  ;; L2: Org's save ran with fsync off (batch Emacs's default), while the
  ;; store synced fully, so after a power loss the acknowledgment could
  ;; be durable and the file not.  The worker writes with fsync on and
  ;; syncs the directory after its rename; the acknowledgment syncs the
  ;; file and its directory again before its transaction commits.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((file (expand-file-name "tasks.org" dir)) (flags nil) (synced nil)
           (record (lambda (_start _end name &rest _)
                     (when (and (stringp name) (file-in-directory-p name dir))
                       (push write-region-inhibit-fsync flags))))
           (techo-lb-sync-function
            (lambda (paths)
              (push (list (mapcar (lambda (p) (if (file-directory-p p) 'dir (file-name-nondirectory p))) paths)
                          (nth 1 (techo-in-base db techo-in-first)))
                    synced)
              (techo-lb--sync paths))))
      (advice-add 'write-region :before record)
      (unwind-protect
          (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                               flags (reverse synced) (nth 1 (techo-in-base db techo-in-first)))
                         '(applied (nil) (((dir) 7) (("tasks.org" dir) 7)) 8)))
        (advice-remove 'write-region record)))))

(ert-deftest techo-in-worker-write-runs-no-hook-and-no-timer ()
  ;; L3, the review's exp-save.el E4 and exp-save2.el E4b: a
  ;; `before-save-hook' that yielded let a timer change the file inside
  ;; the "non-yielding" write; the save failed and left remote text in a
  ;; modified buffer.  The worker's write is no `save-buffer' and visits
  ;; nothing: no save, write, find-file or mode hook runs, so none can
  ;; prompt or yield, and no timer runs inside it.  Both paths: a closed
  ;; file and a live buffer.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (techo-in-notify db techo-in-note 8)
    (let* ((ran nil) (applying nil) (timer-inside nil)
           (hook (lambda (name) (lambda (&rest _) (push name ran) (accept-process-output nil 0.02) nil)))
           (before-save-hook (list (funcall hook 'before-save)))
           (after-save-hook (list (funcall hook 'after-save)))
           (write-file-functions (list (funcall hook 'write-file)))
           (write-contents-functions (list (funcall hook 'write-contents)))
           (find-file-hook (list (funcall hook 'find-file)))
           (org-mode-hook (list (funcall hook 'org-mode)))
           (timer nil) results)
      (find-file-noselect (expand-file-name "note.org" dir))
      (setq ran nil)
      (setq timer (run-at-time 0 nil (lambda () (setq timer-inside applying))))
      (unwind-protect
          (progn
            (setq applying t)
            (setq results (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                                (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target techo-in-note)))))
            (setq applying nil))
        (cancel-timer timer))
      (should (equal (list results ran timer-inside) '((applied applied) nil nil))))))

(ert-deftest techo-in-unwritable-file-goes-to-review ()
  ;; The review's exp-save.el E3: a read-only file made the save signal
  ;; and left a read-only buffer holding remote text, its intent for
  ;; review.  A file the person cannot write is not written: the intent
  ;; goes to review, with the file, its modes and the buffers untouched.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((file (expand-file-name "tasks.org" dir)) (bytes (techo-in-bytes file)))
      (set-file-modes file #o444)
      (unwind-protect
          (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                               (techo-in-required db techo-in-first)
                               (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
                               (equal bytes (techo-in-bytes file)) (file-modes file) (get-file-buffer file))
                         '(review 8 "file-unwritable" t #o444 nil)))
        (set-file-modes file #o644)))))

(ert-deftest techo-in-target-without-final-newline-is-written-exactly ()
  ;; L10, exp-save.el E1: `require-final-newline' added a newline the
  ;; target did not have, so the disk never equalled the target: review,
  ;; and every later target stale.  The write is the target's text exactly.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-note 8)
    (let ((target (techo-in-fixture-target techo-in-note)) (require-final-newline t))
      (setf (techo-in-target-image target) (string-trim-right (techo-in-target-image target) "\n"))
      (should (equal (list (techo-in-apply db (techo-in-prepare db target)) (nth 1 (techo-in-base db techo-in-note))
                           (techo-in-file-text (expand-file-name "note.org" dir)))
                     (list 'applied 8 (techo-in-target-image target)))))))

(ert-deftest techo-in-file-not-in-utf-8-is-not-rewritten ()
  ;; L10, exp-save.el E2 and exp-save2.el E2b: a Latin-1 file was read as
  ;; Latin-1 and the apply saved it back as UTF-8, re-encoding the
  ;; person's other text unasked.  The Org contract refuses such a file
  ;; (`file-encoding'): the intent goes to review and the bytes stay.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let ((file (expand-file-name "tasks.org" dir)))
      (let ((coding-system-for-write 'iso-latin-1-unix))
        (with-temp-file file
          (insert "#+title: T" (string #xe2) "ches\n" techo-in-first-image techo-in-second-image)))
      (let ((bytes (techo-in-bytes file)))
        (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                             (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
                             (equal bytes (techo-in-bytes file)) (nth 1 (techo-in-base db techo-in-first)))
                       '(review "file-encoding" t 7)))))))

(defun techo-in-view (buffer)
  "What the person sees of BUFFER: the text after point and after the mark,
whether the narrowing holds, and whether the Note's Details body is folded."
  (with-current-buffer buffer
    (list (buffer-substring-no-properties (point) (+ (point) 8))
          (save-excursion (goto-char (mark t)) (buffer-substring-no-properties (point) (+ (point) 9)))
          (buffer-narrowed-p)
          (save-restriction (widen) (save-excursion (goto-char (point-min)) (search-forward "Note pro")
                                                    (and (org-invisible-p) t))))))

(ert-deftest techo-in-live-apply-keeps-the-view ()
  ;; L9, the review's exp-live.el L2 and L3: a live-buffer apply put
  ;; point at the start and dropped the folding.  Point, the mark,
  ;; narrowing and folding outside the changed lines stay.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-note 8)
    (let ((buffer (find-file-noselect (expand-file-name "note.org" dir))) before)
      (with-current-buffer buffer
        (org-overview)
        (goto-char (point-min)) (search-forward "* Det") (push-mark (line-beginning-position) t)
        (org-narrow-to-subtree)
        (setq before (techo-in-view buffer)))
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target techo-in-note)))
                           (techo-in-view buffer)
                           (with-current-buffer buffer (save-restriction (widen) (buffer-string))))
                     (list 'applied before (techo-in-target-image (techo-in-fixture-target techo-in-note))))))))

(ert-deftest techo-in-live-apply-is-no-undo-step ()
  ;; L9, exp-live.el L2: `undo' after an apply put the old tags back and
  ;; marked the buffer modified, so the next save would send the remote
  ;; change back as a local edit.  The apply is no undo step: the undo
  ;; list is empty after it and `undo' finds nothing to undo.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-note 8)
    (let ((buffer (find-file-noselect (expand-file-name "note.org" dir))))
      (with-current-buffer buffer
        (buffer-enable-undo)
        (goto-char (point-max)) (insert "x") (delete-char -1) (set-buffer-modified-p nil)
        (should buffer-undo-list))
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target techo-in-note)))
                           (with-current-buffer buffer
                             (list buffer-undo-list
                                   (condition-case nil (progn (undo) 'undone) (user-error 'nothing-to-undo))
                                   (buffer-modified-p) (and (string-search techo-in-tags (buffer-string)) t)
                                   ;; Marked saved: its modification time and file number are the new file's.
                                   (verify-visited-file-modtime)
                                   (equal buffer-file-number (techo-lb-identity buffer-file-name)))))
                     '(applied (nil nothing-to-undo nil t t t)))))))

(ert-deftest techo-in-live-apply-takes-no-lock-file ()
  ;; The review's exp-save.el E5: a live-buffer apply made Emacs's lock
  ;; link .#tasks.org in the tree, where a sync tool carries it and a
  ;; killed Emacs leaves it.  The apply takes no lock.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((lock (expand-file-name ".#tasks.org" dir)) (locked nil)
           (record (lambda (&rest _) (push (and (file-symlink-p lock) t) locked))))
      (find-file-noselect (expand-file-name "tasks.org" dir))
      (advice-add 'write-region :before record)
      (unwind-protect
          (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                               (delete-dups locked) (file-symlink-p lock))
                         '(applied (nil) nil)))
        (advice-remove 'write-region record)))))

(ert-deftest techo-in-failed-write-restores-the-buffer ()
  ;; L3: a write that failed (here every write-region signals) left the
  ;; remote text in a modified buffer.  The buffer is put back as it was;
  ;; the file, the base and the intent stay, for a later turn.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((file (expand-file-name "tasks.org" dir)) (text (techo-in-file-text file))
           (buffer (find-file-noselect file)) (plan (techo-in-prepare db (techo-in-fixture-target))))
      (should (equal (list (condition-case err
                               (cl-letf (((symbol-function 'write-region)
                                          (lambda (&rest _) (signal 'file-error '("No space left on device")))))
                                 (techo-in-apply db plan))
                             (error (car err)))
                           (with-current-buffer buffer (list (buffer-string) (buffer-modified-p)))
                           (techo-in-file-text file) (nth 1 (techo-in-base db techo-in-first))
                           (techo-in-count db "intent" techo-in-first))
                     (list 'file-error (list text nil) text 7 1))))))

(ert-deftest techo-in-closed-file-is-written-without-visiting-it ()
  ;; A file no buffer visits is written by temporary file and rename: a
  ;; new inode holds the target, and no buffer is left behind.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((file (expand-file-name "tasks.org" dir))
           (inode (file-attribute-inode-number (file-attributes file))))
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (get-file-buffer file)
                           (equal inode (file-attribute-inode-number (file-attributes file))))
                     '(applied nil nil))))))

(ert-deftest techo-in-own-write-is-not-an-external-change ()
  ;; L8: the acknowledgment records the file it wrote, so the next
  ;; detection pass does not take the worker's own write for an edit made
  ;; outside Emacs.  The record is the worker's own file before its
  ;; rename, which moves the status-change time: the pass finds the file
  ;; `touched' at most, its bytes the worker's, never `changed'.
  (techo-in-with-fixture
    (let ((account "0193e000-0000-7000-8000-00000000000a"))
      (techo-in-put-file (expand-file-name ".techo-account" dir) (concat account "\n"))
      (dolist (name '("tasks.org" "note.org")) (techo-lb-record db (expand-file-name name dir)))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (cl-remove-if (lambda (change) (eq (cdr change) 'touched))
                                         (techo-lb-detect db dir account)))
                     '(applied nil))))))

;;; The slice 0i fix round: the review of 0i (work/0i-review/).

(ert-deftest techo-in-coding-cookie-file-is-not-rewritten ()
  ;; S1, the review's exp1-coding-cookie.el: a UTF-8 file whose coding
  ;; cookie says Latin-1, on its first line or in a Local Variables list,
  ;; was read by Emacs as Latin-1 and written back as UTF-8: the person's
  ;; other text double-encoded.  A live buffer visiting it read it the same
  ;; way.  Such a file is not written: review `file-encoding', bytes kept.
  (dolist (variant '(head tail live))
    (techo-in-with-fixture
      (let* ((file (expand-file-name "tasks.org" dir))
             (bytes (encode-coding-string
                     (concat (if (eq variant 'tail) "" "# -*- coding: latin-1 -*-\n")
                             "#+title: Caf" (string #xe9) "\n" techo-in-first-image techo-in-second-image
                             (if (eq variant 'tail) "* Settings\n# Local Variables:\n# coding: latin-1\n# End:\n" ""))
                     'utf-8)))
        (let ((coding-system-for-write 'no-conversion)) (write-region bytes nil file nil 'silent))
        (when (eq variant 'live) (find-file-noselect file))
        (techo-in-notify db techo-in-first 8)
        (should (equal (list variant (condition-case err (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                                       (error (list 'signal (car err))))
                             (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
                             (equal bytes (techo-in-bytes file)))
                       (list variant 'review "file-encoding" t)))))))

(ert-deftest techo-in-buffer-not-in-utf-8-is-not-written ()
  ;; S1: a buffer the person visited as Latin-1 (here by binding the
  ;; coding to read with; no cookie in the file) would save the remote
  ;; tags' Japanese in a coding that cannot hold them.  A live buffer whose
  ;; coding is not UTF-8 is not written: review `file-encoding'.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (bytes (techo-in-bytes file)))
      (let ((coding-system-for-read 'iso-latin-1-unix)) (find-file-noselect file))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
                           (equal bytes (techo-in-bytes file)))
                     '(review "file-encoding" t))))))

(ert-deftest techo-in-written-text-comes-from-the-contract-decoder ()
  ;; S1, the review's blind mutant B15: the text written back is the
  ;; contract's reading of the bytes, strict UTF-8, never Emacs's.  Here
  ;; the person's configuration reads .org files as Latin-1
  ;; (`file-coding-system-alist'), with no cookie in the file: the other
  ;; text's bytes stay exactly as they were.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir))
           (title (encode-coding-string (concat "#+title: Caf" (string #xe9 ?\s #x65e5 #x672c) "\n") 'utf-8))
           (file-coding-system-alist (cons '("\\.org\\'" . iso-latin-1-unix) file-coding-system-alist)))
      (let ((coding-system-for-write 'no-conversion))
        (write-region (concat title (encode-coding-string (concat techo-in-first-image techo-in-second-image) 'utf-8))
                      nil file nil 'silent))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (and (string-prefix-p title (techo-in-bytes file)) t)
                           (nth 1 (techo-in-base db techo-in-first)))
                     '(applied t 8))))))

(ert-deftest techo-in-persons-save-after-a-racing-sync-is-questioned ()
  ;; S1, the review's exp12-mark-saved-race.el: a sync tool replaced the
  ;; file between the worker's rename and its marking the buffer saved.
  ;; The buffer took the sync tool's modification time, so the person's
  ;; next edit and save went over the sync tool's text with no question.
  ;; The buffer is marked with the worker's own file's time and number,
  ;; taken before the rename, so Emacs asks.
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (external (concat "#+title: Tasks\n" (techo-in-target-image target)
                             (string-replace "Sibling prose." "External sibling." techo-in-second-image)))
           (techo-lb-sync-function (lambda (paths)
                                     (techo-lb--sync paths)
                                     (unless (equal external (techo-in-file-text file))
                                       (techo-in-replace-externally file external))))
           (buffer (find-file-noselect file)) (asked nil)
           (make-backup-files nil) (vc-handled-backends nil))
      (techo-in-apply db plan)
      ;; Loaded first: its autoload would replace the stub below (it provides no feature).
      (load "userlock" nil t)
      (with-current-buffer buffer
        (cl-letf (((symbol-function 'ask-user-about-supersession-threat)
                   (lambda (name) (setq asked t) (signal 'file-supersession (list "File changed on disk" name)))))
          (condition-case nil
              (progn (goto-char (point-min)) (end-of-line) (insert " (edited)") (save-buffer))
            (file-supersession nil))))
      (should (equal (list asked (and (string-search "External sibling." (techo-in-file-text file)) t))
                     '(t t))))))

(defun techo-in-race-the-rename (live times)
  "Apply First's target while a sync tool edits the sibling after the temporary file is written.
LIVE visits the file first; the edit lands after each of the first TIMES
temporary writes.  Return apply's answer (a signal as data), whether the
disk holds the phone's edit and the target's tags, the base revision,
the intent count and any temporary file left."
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (fired 0)
           (inject (lambda (&rest args)
                     (when (and (< fired times) (stringp (nth 2 args))
                                (string-match-p "\\.techo-write-" (nth 2 args)))
                       (setq fired (1+ fired))
                       (techo-in-replace-externally
                        file (concat "#+title: Tasks\n" techo-in-first-image
                                     (string-replace "Sibling prose." (format "Phone edit %d." fired)
                                                     techo-in-second-image)))))))
      (when live (find-file-noselect file))
      (techo-in-notify db techo-in-first 8)
      (let ((plan (techo-in-prepare db (techo-in-fixture-target))))
        (advice-add 'write-region :after inject)
        (unwind-protect
            (list (condition-case err (techo-in-apply db plan) (error (list 'signal (car err))))
                  (let ((text (techo-in-file-text file)))
                    (list (and (string-search "Phone edit" text) t) (and (string-search techo-in-tags text) t)))
                  (nth 1 (techo-in-base db techo-in-first)) (techo-in-count db "intent" techo-in-first)
                  (directory-files dir nil "\\`\\.techo-write"))
          (advice-remove 'write-region inject))))))

(ert-deftest techo-in-outside-write-before-the-rename-is-kept ()
  ;; S2, the review's exp2-check-to-rename.el: a sync tool's edit of the
  ;; sibling, landing between the worker's comparison and its rename, was
  ;; overwritten and apply said `applied'.  The write stats the file again
  ;; just before its rename and gives up on any change, its temporary file
  ;; removed; apply starts again once, then defers.  A closed file then
  ;; takes the target over the phone's edit; a live buffer no longer
  ;; equals the disk and goes to review.
  (should (equal (list (techo-in-race-the-rename nil 1) (techo-in-race-the-rename t 1) (techo-in-race-the-rename nil 2))
                 '((applied (t t) 8 0 nil)
                   (review (t nil) 7 1 nil)
                   ((deferred changed-underneath) (t nil) 7 1 nil)))))

(ert-deftest techo-in-own-write-record-is-what-the-worker-wrote ()
  ;; S2, the review's exp3-own-write-absorbs.el: a sync tool's edit landed
  ;; between the worker's rename and its acknowledgment, which recorded
  ;; the disk as it then was: the edit was taken for the worker's own.
  ;; The record is the hash of the bytes the worker wrote and its own
  ;; file's status, so the later file is a change made outside.
  (techo-in-with-fixture
    (let* ((account "0193e000-0000-7000-8000-00000000000a") (file (expand-file-name "tasks.org" dir))
           (fired nil) (target (techo-in-fixture-target))
           (techo-lb-sync-function
            (lambda (paths)
              (techo-lb--sync paths)
              (unless fired
                (setq fired t)
                (techo-in-replace-externally
                 file (concat "#+title: Tasks\n" (techo-in-target-image target)
                              (string-replace "Sibling prose." "Phone edit." techo-in-second-image)))))))
      (techo-in-put-file (expand-file-name ".techo-account" dir) (concat account "\n"))
      (dolist (name '("tasks.org" "note.org")) (techo-lb-record db (expand-file-name name dir)))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-apply db (techo-in-prepare db target))
                           (mapcar (lambda (c) (cons (file-name-nondirectory (car c)) (cdr c)))
                                   (techo-lb-detect db dir account)))
                     '(applied (("tasks.org" . changed))))))))

(defun techo-in-blocked-case (cause cure)
  "Apply First's target after CAUSE, called with the file; then CURE it.
Return apply's answer, the review reason, whether the bytes stayed,
recovery's answer twice before the cure, then recovery's answer and a
fresh prepare and apply's after it."
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (bytes (techo-in-bytes file)) answers)
      (techo-in-notify db techo-in-first 8)
      (unwind-protect
          (progn
            (funcall cause file)
            (push (condition-case err (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                    (error (list 'signal (car err))))
                  answers)
            (push (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first))) answers)
            (push (equal bytes (techo-in-bytes file)) answers)
            (push (list (techo-in-recover db techo-in-first) (techo-in-recover db techo-in-first)) answers))
        (funcall cure file))
      (push (techo-in-recover db techo-in-first) answers)
      (push (condition-case err (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
              (error (list 'signal (car err))))
            answers)
      (nreverse answers))))

(ert-deftest techo-in-blocked-writes-are-reviewed-until-their-cause-changes ()
  ;; S2, the review's exp4-file-attrs.el and exp14-hardlink-apply.el: a
  ;; write the worker refuses escaped apply as a raw signal; nothing was
  ;; reviewed, recovery retired the untouched intent, and the next fetch
  ;; met the same refusal for ever.  Each goes to review under its own
  ;; reason, recovery leaves it there while its cause stands, and once the
  ;; cause changes the intent is retired and the next target applies.
  (should (equal
           (list
            (techo-in-blocked-case (lambda (file) (add-name-to-file file (concat file "-elsewhere")))
                              (lambda (file) (delete-file (concat file "-elsewhere"))))
            (techo-in-blocked-case (lambda (file) (set-file-modes (file-name-directory file) #o555))
                              (lambda (file) (set-file-modes (file-name-directory file) #o755)))
            (techo-in-blocked-case (lambda (file) (with-current-buffer (find-file-noselect file) (read-only-mode 1)))
                              (lambda (file) (with-current-buffer (get-file-buffer file) (read-only-mode -1))))
            (techo-in-blocked-case (lambda (file)
                                (with-current-buffer (find-file-noselect file)
                                  (goto-char (point-min)) (search-forward "Prose.")
                                  (with-silent-modifications
                                    (put-text-property (match-beginning 0) (match-end 0) 'read-only t))))
                              (lambda (file)
                                (with-current-buffer (get-file-buffer file)
                                  (let ((inhibit-read-only t))
                                    (with-silent-modifications
                                      (remove-text-properties (point-min) (point-max) '(read-only nil))))))))
           (mapcar (lambda (reason) (list 'review reason t '(review review) 'retired 'applied))
                   '("file-hard-linked" "directory-unwritable" "buffer-read-only" "text-read-only")))))

(ert-deftest techo-in-file-owned-by-another-user-is-not-written ()
  ;; S3: a rename would give the file to the worker's user.  A file the
  ;; person does not own is not written: review `file-owner'.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (bytes (techo-in-bytes file)))
      (techo-in-notify db techo-in-first 8)
      (cl-letf (((symbol-function 'user-uid) (lambda () 4242)))
        (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                             (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first)))
                             (equal bytes (techo-in-bytes file)))
                       '(review "file-owner" t)))))))

(ert-deftest techo-in-remote-buffer-is-not-looked-at ()
  ;; S2, the review's exp17-tramp.el: a buffer that once visited a remote
  ;; file made every guard signal, TRAMP trying to connect (or to prompt).
  ;; Remote buffers are not looked at, and no file operation of the
  ;; worker's may open a connection.
  (techo-in-with-fixture
    (require 'tramp)
    (let ((remote (generate-new-buffer "remote.org")) (tramp-verbose 0))
      (unwind-protect
          (progn
            (with-current-buffer remote (setq buffer-file-name "/ssh:nohost.invalid:/home/me/notes.org"))
            (techo-in-notify db techo-in-first 8)
            (should (equal (condition-case err (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                             (error (list 'signal (car err))))
                           'applied)))
        (with-current-buffer remote (setq buffer-file-name nil))
        (kill-buffer remote)))))

(ert-deftest techo-in-buffer-of-a-moved-file-is-not-edited ()
  ;; S2, the review's exp13-renamed-visited.el: a file renamed outside
  ;; Emacs while an unmodified buffer still visits its old name.  Found by
  ;; its file number, the buffer was edited, left modified (its name is no
  ;; longer the file's), and the person's save brought the old name back.
  ;; Such a buffer is stale: apply defers, the buffer untouched.
  (techo-in-with-fixture
    (let* ((old (expand-file-name "tasks.org" dir)) (new (expand-file-name "moved.org" dir))
           (buffer (find-file-noselect old)))
      (rename-file old new)
      (sqlite-execute db "UPDATE base SET file=? WHERE file=?" (list new old))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (nth 1 (techo-in-base db techo-in-first))
                           (with-current-buffer buffer
                             (list (buffer-modified-p) (and (string-search techo-in-tags (buffer-string)) t))))
                     '((deferred buffer-file-moved) 7 (nil nil)))))))

(ert-deftest techo-in-buffer-under-a-quoted-name-is-found ()
  ;; S3, the review's exp5-aliases.el (a): a buffer visiting the file as
  ;; `/:NAME', with an unsaved edit, was missed once a rename had changed
  ;; the file's inode: its truename keeps the `/:'.  The name is unquoted
  ;; before its truename is taken, and the edit defers the apply.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (buffer (find-file-noselect (concat "/:" file))))
      (techo-in-replace-externally file (techo-in-file-text file))
      ;; Loaded first: its autoload would replace the stub below (it provides no feature).
      (load "userlock" nil t)
      (with-current-buffer buffer
        (cl-letf (((symbol-function 'ask-user-about-supersession-threat) #'ignore))
          (goto-char (point-max)) (insert "Unsaved edit via the quoted name.\n")))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (techo-in-prepare db (techo-in-fixture-target))
                           (with-current-buffer buffer (buffer-modified-p))
                           (techo-in-count db "intent" techo-in-first))
                     '(deferred t 0))))))

(ert-deftest techo-in-two-buffers-on-one-file-defer ()
  ;; S3, the review's exp5-aliases.el (b): two buffers visiting one file
  ;; (`find-file-existing-other-name' nil); the apply wrote one and left
  ;; the other stale.  It defers instead, both buffers untouched.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir))
           (text (techo-in-file-text file)) a b)
      (make-symbolic-link file alias)
      (setq a (find-file-noselect file))
      (let ((find-file-existing-other-name nil)) (setq b (find-file-noselect alias t)))
      (techo-in-notify db techo-in-first 8)
      (should (equal (list (not (eq a b)) (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
                           (nth 1 (techo-in-base db techo-in-first))
                           (mapcar (lambda (buffer) (with-current-buffer buffer (equal (buffer-string) text))) (list a b)))
                     '(t (deferred two-buffers) 7 (t t)))))))

(ert-deftest techo-in-recovery-checks-every-buffer-on-the-file ()
  ;; The review's blind mutant B14: the stale check looked at the first
  ;; buffer only.  Of two buffers on the file, the first equal to the
  ;; disk and the second stale, the second sends recovery to review.
  (techo-in-with-fixture
    (let* ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir))
           (target (techo-in-fixture-target)) a b)
      (make-symbolic-link file alias)
      (setq a (find-file-noselect file))
      (let ((find-file-existing-other-name nil)) (setq b (find-file-noselect alias t)))
      (bury-buffer b)
      (techo-in-notify db techo-in-first 8)
      (techo-in-prepare db target)
      (techo-in-replace-externally file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (with-current-buffer a (revert-buffer t t t))
      (should (equal (list (techo-in-recover db techo-in-first) (nth 1 (techo-in-base db techo-in-first))
                           (caar (sqlite-select db "SELECT reason FROM review WHERE id=?" (list techo-in-first))))
                     '(review 7 "file-changed"))))))

;;; check-incoming-writes.el ends here
