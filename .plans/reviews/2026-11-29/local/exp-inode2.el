;;; -*- lexical-binding: t; -*-
(let* ((dir (make-temp-file "inode-" t)) (f (expand-file-name "tasks.org" dir)) (link (expand-file-name "hard.org" dir))
       (backup-enable-predicate (lambda (_) t)))
  (with-temp-file f (insert "* TODO a\n"))
  (add-name-to-file f link)
  (let ((ino0 (file-attribute-inode-number (file-attributes f))))
    (with-current-buffer (find-file-noselect f)
      (goto-char (point-max)) (insert "x\n") (save-buffer)
      (let ((ino1 (file-attribute-inode-number (file-attributes f))))
        (goto-char (point-max)) (insert "y\n") (save-buffer)
        (princ (format "I2 backup-enabled=%S inode-before=%S after-1st-save=%S after-2nd=%S backup=%S hardlink-sees-edit=%S\n"
                       (funcall backup-enable-predicate f) ino0 ino1 (file-attribute-inode-number (file-attributes f))
                       (file-exists-p (concat f "~"))
                       (with-temp-buffer (insert-file-contents link) (and (string-search "x" (buffer-string)) t))))))))
