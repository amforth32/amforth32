;;; blk.el --- edit a Forth block file (blocks.fb) -*- lexical-binding: t -*-

;; SPDX-License-Identifier: GPL-3.0-only

;;; Commentary:

;; A Forth block file is raw 1024-byte blocks, no newlines, no header
;; (Gforth's blocks.fb; the Pico 2 W keeps one first in its file system,
;; lib/pico2/pico2-blocks.frt). M-x blk-open shows it as blocks of 16 lines of
;; 64 characters, each under a line
;;
;;   ==== block 12 ====
;;
;; Edit the text as usual (overwrite-mode is on); C-x C-s writes the raw
;; file back: every line padded with spaces to 64, missing lines blank. A
;; line over 64 characters, or more than 16 lines in a block, stops the
;; save with the block and line. The header lines must stay as they are.
;;
;; Line 0 of a block is its title; the last 10 columns hold its date stamp
;; (yyyy-mm-dd), as on the board: `blk-time' gives the time to stamp,
;; 0 (1970-01-01) for now, like blk.time on the board.
;;
;; Commands (C-c prefix in the blocks buffer):
;;   C-c g  blk-goto           go to block n
;;   C-c d  blk-dir            titles of the blocks that are not blank
;;   C-c s  blk-stamp          stamp the block at point
;;   C-c c  blk-copy-block     copy block from to block to
;;   C-c w  blk-wipe-block     blank the block at point
;;   C-c <  blk-get            make blk-get: the board's blocks into the file
;;   C-c >  blk-flash          save, then make blk-flash: the file to the board
;;
;; blk-get and blk-flash run make in `blk-make-directory' (the MCU directory,
;; e.g. rv/mcu/pico2, with make ocd running); its BLK_FB must be the file
;; being edited (build/blocks.fb by default).

;;; Code:

(defgroup blk nil "Forth block files." :group 'languages)

(defcustom blk-make-directory nil
  "MCU directory for make blk-get / blk-flash (e.g. .../rv/mcu/pico2)."
  :type '(choice (const nil) directory))

(defcustom blk-time-function (lambda () 0)
  "Function giving the time to stamp, seconds since 1970-01-01 UTC."
  :type 'function)

(defconst blk-size 1024 "Bytes a block.")
(defconst blk-cols 64 "Characters a line.")
(defconst blk-lines 16 "Lines a block.")
(defconst blk-header-re "^==== block \\([0-9]+\\) ====$")

(defvar-local blk-file nil "The raw block file this buffer edits.")

(defun blk-time () "Seconds to stamp." (funcall blk-time-function))

(defun blk--date (time)
  "TIME (seconds since 1970) as yyyy-mm-dd, UTC."
  (format-time-string "%Y-%m-%d" (seconds-to-time time) t))

(defun blk--decode (bytes)
  "Insert BYTES (a unibyte string, raw blocks) as text."
  (let ((n (/ (length bytes) blk-size)))
    (dotimes (b n)
      (insert (format "==== block %d ====\n" b))
      (dotimes (l blk-lines)
        (let* ((s (+ (* b blk-size) (* l blk-cols)))
               (line (substring bytes s (+ s blk-cols))))
          (insert (string-trim-right (decode-coding-string line 'latin-1) " +") "\n"))))))

(defun blk--encode ()
  "The buffer as raw blocks (a unibyte string); error on a bad layout."
  (save-excursion
    (goto-char (point-min))
    (let ((out nil) (expect 0))
      (while (not (eobp))
        (unless (looking-at blk-header-re)
          (error "Line %d: expected \"==== block %d ====\""
                 (line-number-at-pos) expect))
        (unless (= (string-to-number (match-string 1)) expect)
          (error "Line %d: block %d out of order (expected %d)"
                 (line-number-at-pos) (string-to-number (match-string 1)) expect))
        (forward-line 1)
        (let ((lines nil))
          (while (and (not (eobp)) (not (looking-at blk-header-re)))
            (let ((line (buffer-substring-no-properties
                         (line-beginning-position) (line-end-position))))
              (when (> (length line) blk-cols)
                (error "Block %d line %d: %d characters, more than %d"
                       expect (length lines) (length line) blk-cols))
              (push line lines))
            (forward-line 1))
          (when (> (length lines) blk-lines)
            (error "Block %d: %d lines, more than %d" expect (length lines) blk-lines))
          (setq lines (nreverse lines))
          (dotimes (l blk-lines)
            (let ((line (or (nth l lines) "")))
              (push (encode-coding-string
                     (concat line (make-string (- blk-cols (length line)) ?\s))
                     'latin-1)
                    out))))
        (setq expect (1+ expect)))
      (apply #'concat (nreverse out)))))

(defun blk--write ()
  "Write the buffer to `blk-file' as raw blocks (a `write-contents-functions' hook)."
  (let ((bytes (blk--encode)))
    (let ((coding-system-for-write 'no-conversion))
      (write-region bytes nil blk-file nil 'silent))
    (set-buffer-modified-p nil)
    (message "Wrote %s: %d blocks" blk-file (/ (length bytes) blk-size))
    t))

(defvar blk-mode-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "C-c g") #'blk-goto)
    (define-key m (kbd "C-c d") #'blk-dir)
    (define-key m (kbd "C-c s") #'blk-stamp)
    (define-key m (kbd "C-c c") #'blk-copy-block)
    (define-key m (kbd "C-c w") #'blk-wipe-block)
    (define-key m (kbd "C-c <") #'blk-get)
    (define-key m (kbd "C-c >") #'blk-flash)
    m))

(define-derived-mode blk-mode text-mode "Blocks"
  "Edit a Forth block file as blocks of 16 lines of 64 characters."
  (setq-local fill-column blk-cols)
  (setq-local require-final-newline nil)
  (when (fboundp 'display-fill-column-indicator-mode)
    (display-fill-column-indicator-mode 1))
  (overwrite-mode 1)
  (add-hook 'write-contents-functions #'blk--write nil t))

;;;###autoload
(defun blk-open (file)
  "Edit the Forth block file FILE."
  (interactive "fBlock file: ")
  (setq file (expand-file-name file))
  (let ((buf (get-buffer-create (concat "*blk " (file-name-nondirectory file) "*"))))
    (with-current-buffer buf
      (let ((inhibit-read-only t)
            (bytes (with-temp-buffer
                     (set-buffer-multibyte nil)
                     (insert-file-contents-literally file)
                     (buffer-string))))
        (unless (zerop (% (length bytes) blk-size))
          (error "%s: %d bytes, not a whole number of blocks" file (length bytes)))
        (erase-buffer)
        (blk-mode)
        (setq blk-file file)
        (setq buffer-file-name nil)
        (blk--decode bytes)
        (goto-char (point-min))
        (set-buffer-modified-p nil)
        (setq default-directory (file-name-directory file))))
    (switch-to-buffer buf)))

(defun blk-save ()
  "Write the block file."
  (interactive)
  (blk--write))

(defun blk--block-at-point ()
  "The number of the block point is in."
  (save-excursion
    (end-of-line)
    (unless (re-search-backward blk-header-re nil t)
      (error "Not in a block"))
    (string-to-number (match-string 1))))

(defun blk-goto (n)
  "Go to line 0 of block N."
  (interactive "nBlock: ")
  (goto-char (point-min))
  (unless (re-search-forward (format "^==== block %d ====$" n) nil t)
    (error "No block %d" n))
  (forward-line 1))

(defun blk--line0 (n)
  "Position of line 0 of block N."
  (save-excursion (blk-goto n) (point)))

(defun blk--block-lines (n)
  "Start and end of the text of block N."
  (save-excursion
    (blk-goto n)
    (let ((start (point)))
      (if (re-search-forward blk-header-re nil t)
          (list start (line-beginning-position))
        (list start (point-max))))))

(defun blk-stamp (&optional n)
  "Put the date of `blk-time' in the last 10 columns of line 0 of block N.
Only if line 0 is a title (a \\ comment): on a line of code the date
would be read as a word."
  (interactive)
  (setq n (or n (blk--block-at-point)))
  (save-excursion
    (goto-char (blk--line0 n))
    (when (looking-at "[ ]*\\\\")
     (let* ((line (buffer-substring (line-beginning-position) (line-end-position)))
           (pad (concat line (make-string (max 0 (- blk-cols (length line))) ?\s)))
           (new (concat (substring pad 0 (- blk-cols 10)) (blk--date (blk-time)))))
      (delete-region (line-beginning-position) (line-end-position))
      (insert new)))))

(defun blk-wipe-block (n)
  "Blank block N (the block at point)."
  (interactive (list (blk--block-at-point)))
  (when (yes-or-no-p (format "Blank block %d? " n))
    (pcase-let ((`(,s ,e) (blk--block-lines n)))
      (delete-region s e)
      (save-excursion (goto-char s) (insert (make-string blk-lines ?\n))))))

(defun blk-copy-block (from to)
  "Copy block FROM into block TO, and stamp TO."
  (interactive "nCopy block: \nnTo block: ")
  (let ((text (pcase-let ((`(,s ,e) (blk--block-lines from)))
                (buffer-substring-no-properties s e))))
    (pcase-let ((`(,s ,e) (blk--block-lines to)))
      (delete-region s e)
      (save-excursion (goto-char s) (insert text))))
  (blk-stamp to))

(defun blk-dir ()
  "List the titles (line 0) of the blocks that are not blank."
  (interactive)
  (let ((rows nil) (blank 0))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward blk-header-re nil t)
        (let ((n (string-to-number (match-string 1))))
          (pcase-let ((`(,s ,e) (blk--block-lines n)))
            (if (string-match-p "\\`[ \n]*\\'" (buffer-substring-no-properties s e))
                (setq blank (1+ blank))
              (push (format "%3d %s" n
                            (save-excursion
                              (goto-char s)
                              (buffer-substring-no-properties
                               (point) (line-end-position))))
                    rows))))))
    (with-help-window "*blk dir*"
      (dolist (r (nreverse rows)) (princ r) (princ "\n"))
      (princ (format "%d blank blocks\n" blank)))))

(defun blk--make (target)
  "Run make TARGET in `blk-make-directory'."
  (unless blk-make-directory
    (setq blk-make-directory
          (read-directory-name "MCU directory (make blk-get / blk-flash): ")))
  (let ((default-directory (file-name-as-directory blk-make-directory)))
    (compile (format "make %s BLK_FB=%s" target (shell-quote-argument blk-file)))))

(defun blk-get ()
  "Replace the file with the board's blocks (make blk-get), then reopen it."
  (interactive)
  (when (and (or (not (buffer-modified-p))
                 (yes-or-no-p "Unsaved changes are lost. Go on? "))
             (yes-or-no-p "Read the board's blocks over the file (resets the board)? "))
    (let ((file blk-file))
      (blk--make "blk-get")
      (message "When make has finished: M-x blk-open %s" file))))

(defun blk-flash ()
  "Save, then write the file over the board's blocks (make blk-flash)."
  (interactive)
  (when (yes-or-no-p
         "Has the board run blk.flush? Write these blocks to it (resets the board)? ")
    (blk--write)
    (blk--make "blk-flash")))

(provide 'blk)

;;; blk.el ends here
