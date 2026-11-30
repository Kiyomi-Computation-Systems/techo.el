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

;;; check-incoming-writes.el ends here
