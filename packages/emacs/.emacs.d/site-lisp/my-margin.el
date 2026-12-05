;;; my-margin.el --- Arbitrate the left margin between packages  -*- lexical-binding: t; -*-
;;; Commentary:

;; Emacs has a single `left-margin-width' per buffer, so packages that
;; draw indicators in the margin (diff-hl, flymake, ...) fight over it
;; if each manages the width itself.  This package appoints a single
;; owner: each "contributor" reports how many columns it currently
;; needs in the current buffer, and the margin width is the sum.  When
;; nobody has anything to show, the margin collapses to zero.
;;
;; Enable `my-margin-mode' and make sure the contributing packages'
;; own width management is disabled (e.g. `flymake-autoresize-margins'
;; nil, and don't set `diff-hl-autohide-margin').  What a package
;; insists on managing from code instead of a setting is disabled in
;; `my/margin-foreign-width-managers'.

;;; Code:

(require 'seq)

(declare-function flymake-diagnostics "flymake")

(defgroup my/margin nil
  "Single owner of the left margin."
  :group 'convenience)

(defcustom my/margin-contributors
  '(my/margin-diff-hl-width my/margin-flymake-width)
  "Functions reporting how many columns of the left margin they need.
Each is called with no arguments in the buffer being updated and
should return an integer (usually 0 or 1)."
  :type '(repeat function))

(defvar my/margin-triggers
  ;; diff-hl updates asynchronously, so its overlays are not in place
  ;; yet when `diff-hl-update' returns; see `diff-hl--update'.
  '(diff-hl--update-overlays diff-hl-remove-overlays flymake--handle-report)
  "Functions after which the margin width is recomputed.")

(defvar my/margin-foreign-width-managers
  '(diff-hl-margin-ensure-visible)
  "Functions with which contributing packages widen the margin themselves.
These are disabled while `my-margin-mode' is on, which owns the
width.")

(defvar my/margin-window-restorers
  '(set-window-configuration window-state-put)
  "Functions that restore windows with the margins they recorded.
The margins are re-synced with their buffers after each of these.")

(defun my/margin-diff-hl-width ()
  "Return 1 if diff-hl currently shows any indicators here, else 0."
  (if (and (bound-and-true-p diff-hl-mode)
           (save-restriction
             (widen)
             (seq-some (lambda (o) (overlay-get o 'diff-hl-hunk))
                       (overlays-in (point-min) (point-max)))))
      1 0))

(defun my/margin-flymake-width ()
  "Return 1 if flymake currently has diagnostics here, else 0."
  (if (and (bound-and-true-p flymake-mode)
           (flymake-diagnostics))
      1 0))

(defun my/margin-apply (win)
  "Give WIN its buffer's `left-margin-width', keeping its right margin."
  (set-window-margins win (buffer-local-value 'left-margin-width (window-buffer win))
                      (cdr (window-margins win))))

(defun my/margin-apply-all (&rest _)
  "Give every window its buffer's `left-margin-width'."
  (walk-windows #'my/margin-apply 'nomini t))

(defun my/margin-update (&rest _)
  "Recompute and apply the left margin width for the current buffer."
  (let ((width (apply #'+ (mapcar #'funcall my/margin-contributors))))
    (unless (eql left-margin-width width)
      (setq left-margin-width width)
      (mapc #'my/margin-apply (get-buffer-window-list nil nil t)))))

;;;###autoload
(define-minor-mode my-margin-mode
  "Toggle centralized management of the left margin.
When enabled, the margin width in each buffer is the sum of what
the `my/margin-contributors' report, recomputed after each of the
`my/margin-triggers'."
  :global t
  :group 'my/margin
  (if my-margin-mode
      (progn
        (dolist (fn my/margin-triggers)
          (advice-add fn :after #'my/margin-update))
        (dolist (fn my/margin-foreign-width-managers)
          (advice-add fn :override #'ignore))
        (dolist (fn my/margin-window-restorers)
          (advice-add fn :after #'my/margin-apply-all))
        ;; Recompute the widths of existing buffers (e.g. restored by
        ;; desktop), then sync every window, stale margins included
        (dolist (buf (buffer-list))
          (with-current-buffer buf
            (my/margin-update)))
        (my/margin-apply-all))
    (dolist (fn my/margin-triggers)
      (advice-remove fn #'my/margin-update))
    (dolist (fn my/margin-foreign-width-managers)
      (advice-remove fn #'ignore))
    (dolist (fn my/margin-window-restorers)
      (advice-remove fn #'my/margin-apply-all))))

(provide 'my-margin)
;;; my-margin.el ends here
