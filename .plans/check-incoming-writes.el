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
      (cl-letf (((symbol-function 'save-buffer) (lambda (&rest _) (setq writes (1+ writes)))))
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
(techo-in-crash-spec techo-in-crash-after-intent intent-committed
                    (7 1 8 before) review (7 1 8 1) (review review))
(techo-in-crash-spec techo-in-crash-before-save buffer-written
                    (7 1 8 before) review (7 1 8 1) (review review))
(techo-in-crash-spec techo-in-crash-after-save file-saved
                    (7 1 8 target) applied (8 0 none 0) (settled settled))
(techo-in-crash-spec techo-in-crash-during-ack ack-before-commit
                    (7 1 8 target) applied (8 0 none 0) (settled settled))
(techo-in-crash-spec techo-in-crash-after-ack ack-committed
                    (8 0 none target) settled (8 0 none 0) (settled settled))

(ert-deftest techo-in-tag-only-target-must-be-on-disk ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (techo-in-prepare db (techo-in-fixture-target))
    (should (equal (list (techo-in-recover db techo-in-first)
                        (nth 1 (techo-in-base db techo-in-first))
                        (plist-get (techo-in-observe (expand-file-name "tasks.org" dir) techo-in-first) :image))
                   (list 'review 7 techo-in-first-image)))))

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
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (external (concat "#+title: Tasks\n" techo-in-first-image techo-in-second-image)))
      (techo-in-put-file file (concat "#+title: Tasks\n" (techo-in-target-image target) techo-in-second-image))
      (techo-in-put-file file external)
      (should (equal (list (techo-in-ack db techo-in-first (techo-in-plan-token plan))
                          (nth 1 (techo-in-base db techo-in-first))
                          (techo-in-file-text file))
                     (list 'review 7 external))))))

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

(ert-deftest techo-in-review-stays-frozen-until-resolution ()
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir)))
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
  (techo-in-with-fixture
    (techo-in-notify db techo-in-first 8)
    (let* ((target (techo-in-fixture-target)) (plan (techo-in-prepare db target))
           (file (expand-file-name "tasks.org" dir))
           (external (concat "#+title: Tasks\n" (techo-in-target-image target)
                             (string-replace "Sibling prose." "External sibling." techo-in-second-image)))
           (after-save-hook (list (lambda () (techo-in-put-file file external)))))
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
                         (techo-in-review-after #'ignore ack)
                         (techo-in-review-after #'ignore recover))
                   (list (funcall row external "file-changed")
                         (funcall row external "file-changed")
                         (funcall row external "file-changed")
                         (funcall row duplicate "identity")
                         (funcall row local "local-diverged")
                         (funcall row techo-in-first-image "disk-diverged")
                         (funcall row techo-in-first-image "uncertain-write"))))))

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

;;; check-incoming-writes.el ends here
