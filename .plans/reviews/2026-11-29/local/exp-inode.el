;;; -*- lexical-binding: t; -*-
(let* ((dir (make-temp-file "inode-" t)) (f (expand-file-name "tasks.org" dir)) (link (expand-file-name "hard.org" dir)))
  (with-temp-file f (insert "* TODO a\n"))
  (add-name-to-file f link)
  (let ((ino0 (file-attribute-inode-number (file-attributes f))))
    (with-current-buffer (find-file-noselect f)
      (goto-char (point-max)) (insert "x\n") (save-buffer)          ; first save: backup by rename
      (let ((ino1 (file-attribute-inode-number (file-attributes f))))
        (goto-char (point-max)) (insert "y\n") (save-buffer)        ; second save: in place
        (princ (format "I1 inode-before=%S after-1st-save=%S after-2nd=%S backup=%S hardlink-sees-edit=%S\n"
                       ino0 ino1 (file-attribute-inode-number (file-attributes f))
                       (file-exists-p (concat f "~"))
                       (with-temp-buffer (insert-file-contents link) (and (string-search "x" (buffer-string)) t))))))))
