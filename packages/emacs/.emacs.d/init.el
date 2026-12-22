;;; package --- init -*- lexical-binding: t -*-
;;; Commentary:
;;; Code:

(use-package my-theme-color
  :ensure nil
  :load-path "site-lisp/"
  :demand t)

(use-package emacs
  :ensure nil
  :preface
  (defconst fixed-pitch-line-spacing 4)
  (defconst variable-pitch-line-spacing 4)
  (defconst dotfiles-dir (or (getenv "MACOS_DOTFILES") "~/.dotfiles"))
  (defconst math-commands-file (expand-file-name "etc/math_commands.tex" dotfiles-dir))
  (defconst site-lisp-dir
    (abbreviate-file-name (expand-file-name "packages/emacs/.emacs.d/site-lisp/" dotfiles-dir)))

  (defun my/prevent-in-home-dir-advice (fn &rest args)
    "Prevent running the advised function in the home directory."
    (if (file-equal-p default-directory "~/")
        (message "%s was prevented from running in the home directory." fn)
      (apply fn args)))

  (defun my/silence-advice (fn &rest args)
    "Silence the advised function's execution."
    (let (  ; (message-log-max nil)  ; don't log message
          (inhibit-message t))  ; don't echo message
      (apply fn args)))

  (defun my/read-envvar-from-file (envvar file)
    "Read the value of ENVVAR from FILE. Assumes the format: export ENVVAR=\"value\""
    (with-temp-buffer
      (insert-file-contents (expand-file-name file))
      (goto-char (point-min))
      (if (re-search-forward (format "^export %s=\"\\([^\"]+\\)\"" envvar) nil t)
          (match-string 1)
        (user-error "Variable %s not found in %s" envvar file))))

  (defvar my/1password-secret-cache (make-hash-table :test 'equal)
    "Cache for 1Password secrets to avoid multiple prompts.")

  (defun my/read-1password-secret (path)
    "Read the value of a secret from 1Password using PATH.
PATH should be in the format `op://Vault/Item/Field'."
    (with-memoization (gethash path my/1password-secret-cache)
      (let ((secret (string-trim (shell-command-to-string (format "op read --account my.1password.eu \"op://Private/%s/credential\" --no-newline" path)))))
        (if (string-match-p "^\\[ERROR\\]" secret)
            (user-error "1Password error: %s" secret)
          secret))))

  ;; Reindent by default instead of collapsing into one-line
  (defun my/reindent-or-fill-paragraph (&optional justify)
    "Fill the comment at point, otherwise reindent the enclosing defun.
Return t so `fill-paragraph' treats the paragraph as handled."
    (if (nth 4 (syntax-ppss))
        (fill-paragraph justify)
      (save-excursion
        (let* ((orig (point))
               (end (progn (goto-char orig) (end-of-defun) (point)))
               (start (progn (goto-char orig) (beginning-of-defun) (point))))
          (indent-region start end))))
    t)
  (setq-default fill-paragraph-function #'my/reindent-or-fill-paragraph)

  ;; Indentation utilities
  (defun my/set-local-indent-width (width)
    "Set the buffer-local indentation step to WIDTH."
    (setq-local standard-indent width
                tab-width width
                evil-shift-width width
                visual-wrap-extra-indent width))

  ;; Hook management utilities
  (defun my/run-other-buffers-local-hooks (hook)
    "Run local HOOK in all buffers except the current one."
    (interactive "aHook: ")
    (dolist (buffer (buffer-list))
      (unless (eq buffer (current-buffer))
        (with-current-buffer buffer
          (my/run-local-hooks hook)))))

  (defun my/run-local-hooks (hook)
    "Run only the buffer-local functions of HOOK."
    (interactive "aHook: ")
    (when (local-variable-p hook)
      (dolist (func (symbol-value hook))
        (when (functionp func)
          (funcall func)))))

  ;; Carrier for the per-buffer face customizations; `enable-theme-functions'
  ;; is global, so buffer-local entries are dispatched from the one hook below.
  (defvar after-load-theme-hook nil
    "Hook that runs after a color theme is enabled.")

  (defun my/run-after-load-theme-hook (theme &rest _)
    "Run `after-load-theme-hook' once THEME is enabled.
Skips the `user' pseudo-theme, which `load-theme' enables alongside the
real one and which would otherwise run every hook twice."
    (unless (eq theme 'user)
      (run-hooks 'after-load-theme-hook)))

  (add-hook 'after-load-theme-hook
            (lambda () (my/run-other-buffers-local-hooks 'after-load-theme-hook)))

  (add-hook 'enable-theme-functions #'my/run-after-load-theme-hook)

  ;; Variable pitch
  (defun my/variable-pitch-p ()
    "Return non-nil if the current buffer is shown in a proportional font."
    (and (bound-and-true-p buffer-face-mode)
         (equal buffer-face-mode-face 'variable-pitch)))

  (defun my/set-line-spacing ()
    "Set `line-spacing' to suit the buffer's fixed or proportional font."
    (setq-local line-spacing (if (my/variable-pitch-p)
                                 variable-pitch-line-spacing
                               fixed-pitch-line-spacing)))

  (add-hook 'buffer-face-mode-hook #'my/set-line-spacing)

  (defun my/fixed-pitch-mode ()
    (variable-pitch-mode -1))

  (dolist (hook '(Custom-mode-hook Info-mode-hook))
    (add-hook hook #'variable-pitch-mode))
  ;; (add-hook 'text-mode-hook #'variable-pitch-mode)
  ;; (add-hook 'LaTeX-mode-hook #'my/fixed-pitch-mode)

  ;; Pad the echo area and command entry minibuffer to avoid rounded corner obstruction
  (defface my/echo-area-default-face nil
    "Remapped default face for echo area text."
    :group 'faces)
  (dolist (buf '(" *Echo Area 0*" " *Echo Area 1*"))
    (with-current-buffer (get-buffer-create buf)
      (when (eq system-type 'darwin)
        (setq-local line-prefix " "))
      (face-remap-add-relative 'default 'my/echo-area-default-face)))

  (defun my/customize-echo-area-face ()
    "Color echo area text with the theme's dimmed foreground."
    (when-let* ((fg (my/theme-color 'fg-dim)))
      (set-face-attribute 'my/echo-area-default-face nil :foreground fg)))
  (add-hook 'after-load-theme-hook #'my/customize-echo-area-face)

  (defun my/customize-special-glyphs ()
    "Dim the truncation and continuation glyphs so they read as marks, not text."
    (when-let* ((fg (my/theme-color 'fg-dim)))
      (set-face-attribute 'special-glyphs nil :foreground fg)))
  (add-hook 'after-load-theme-hook #'my/customize-special-glyphs)

  (defun my/customize-margin-face ()
    "Extend the line numbers' background over the margin while they are shown."
    (when (facep 'margin)  ; new in Emacs 31
      (set-face-attribute 'margin nil :background
                          (if (bound-and-true-p global-display-line-numbers-mode)
                              (face-background 'line-number nil t)
                            'unspecified))))
  (add-hook 'after-load-theme-hook #'my/customize-margin-face)
  (add-hook 'global-display-line-numbers-mode-hook #'my/customize-margin-face)

  (when (eq system-type 'darwin)
    (defun my/pad-minibuffer-prompt ()
      "Add a prefix to the minibuffer prompt to prevent rounded corner obstruction."
      (with-silent-modifications
        (put-text-property (point-min) (minibuffer-prompt-end) 'line-prefix " ")
        (put-text-property (point-min) (minibuffer-prompt-end) 'wrap-prefix " ")))
    (add-hook 'minibuffer-setup-hook #'my/pad-minibuffer-prompt))

  (defun my/buffer-display-table ()
    "Return the buffer's display table, copying the standard one if it has none.
Callers edit their own entries of it in place, so modes sharing it compose."
    (or buffer-display-table
        (setq buffer-display-table (copy-sequence standard-display-table))))

  ;; Startup time
  (defun my/display-startup-stats ()
    "Display startup stats."
    (message "%d packages loaded in %.2fs (init time: %.2fs) with %d garbage collections."
             (length package-activated-list)
             (float-time (time-since before-init-time))
             (float-time (time-subtract after-init-time before-init-time))
             gcs-done))

  ;; https://www.gnu.org/software/emacs/manual/html_node/elisp/Startup-Summary.html
  (add-hook 'window-setup-hook #'my/display-startup-stats 99)

  :custom
  (initial-scratch-message nil)
  (initial-major-mode 'fundamental-mode)
  (fill-column most-positive-fixnum)
  (column-number-mode t)
  (use-dialog-box nil)
  (frame-title-format
   '(:eval (if-let* ((non-essential t)
                     (project (project-current)))
               (concat (project-name project) "/")
             "%b")))
  ;; t: iconified frames use `frame-title-format' too.
  (icon-title-format t)
  (auto-save-default nil)
  (auto-save-visited-interval 1)
  ;; Apheleia skips saves in Insert state (`apheleia-skip-functions').
  (auto-save-visited-predicate (lambda () (not (evil-insert-state-p))))
  (auto-save-visited-mode t)
  (make-backup-files nil)
  (set-mark-command-repeat-pop t)
  (large-file-warning-threshold nil)
  (custom-safe-themes t)
  (enable-local-variables :safe)
  ;; (enable-local-eval nil)
  (ffap-machine-p-known 'reject)
  ;; (package-check-signature t)
  ;; (package-review-policy '(not (archive . "elpa")))
  (auth-sources '("~/.authinfo.gpg"))
  ;; The Homebrew pinentry is a terminal one; ask in the minibuffer instead.
  (epg-pinentry-mode 'loopback)
  (user-mail-address "gsotirch@gmail.com")
  (vc-follow-symlinks t)
  (browse-url-mailto-function 'browse-url-default-browser)
  (ad-redefinition-action 'accept)
  (use-short-answers t)
  (confirm-kill-emacs #'yes-or-no-p)
  (save-silently t)
  (completion-ignore-case t)
  (global-completion-preview-mode t)
  (sentence-end-double-space nil)
  (hscroll-margin 0)
  (scroll-conservatively 101)
  (hscroll-step 1)
  (underline-minimum-offset 3)
  (text-scale-mode-step 1.1)
  (global-text-scale-adjust-resizes-frames t)
  (line-spacing fixed-pitch-line-spacing)
  (wrap-prefix nil)
  (left-margin-width 0)
  (right-margin-width 0)
  (indent-tabs-mode nil)
  (tab-always-indent 'complete)
  (delete-by-moving-to-trash t)

  :init
  (context-menu-mode 1)
  (pixel-scroll-precision-mode 1)
  ;; Fringes are off, so an empty slot would draw `\' in the text area; wrap
  ;; marks are opted into per buffer by `my-wrap-marks'.
  (set-display-table-slot standard-display-table 'wrap (make-glyph-code ?\s))
  (set-display-table-slot standard-display-table 'truncation
                          (make-glyph-code ?… 'special-glyphs)))


;; Basic packages

(use-package no-littering
  :demand t
  :config
  (setq custom-file (no-littering-expand-var-file-name "custom.el"))
  (let ((dir (no-littering-expand-var-file-name "lock-files/")))
    (make-directory dir t)
    (setq lock-file-name-transforms `((".*" ,dir t))))
  (when (file-exists-p custom-file)
    (load custom-file t)))

(use-package package-vc
  :ensure nil
  :demand t
  :custom
  (package-vc-selected-packages
   ;; TODO: Return to the released Org once Org 10.0, which carries the
   ;; asynchronous LaTeX preview system, is on GNU ELPA, following
   ;; docs/ORG-LATEX-PREVIEW-MERGE.md.
   `((org :url "https://git.savannah.gnu.org/git/emacs/org-mode.git" :branch "main"
          :lisp-dir "lisp" :make "autoloads")
     ,@(when (eq system-type 'gnu/linux)
         ;; Not named sysml-mode: MELPA has an unrelated package of that name.
         '((opensysml :url "https://github.com/Open-MBEE/OpenSysML" :branch "v0.14.0"
                      :lisp-dir "editors/emacs"
                      :main-file "sysml-mode.el" :ignored-files ("sysml-lsp.el"))))))
  (package-vc-allow-build-commands '(org))
  :config
  (unless (seq-every-p (lambda (spec) (assq (car spec) package-alist))
                       package-vc-selected-packages)
    (package-vc-install-selected-packages)))

(use-package autorevert
  :after no-littering
  :ensure nil
  :no-require t
  :defer 1
  :custom
  (global-auto-revert-non-file-buffers t)
  ;; (auto-revert-verbose nil)
  :config (global-auto-revert-mode 1))

(use-package saveplace
  :after no-littering
  :ensure nil
  :no-require t
  :defer 1
  :init (advice-add 'find-file-noselect :before (lambda (&rest _) (save-place-mode 1)))
  :config (save-place-mode 1))

(use-package savehist
  :after no-littering
  :ensure nil
  :no-require t
  :defer 1
  :custom
  (savehist-autosave-interval 30)
  (history-delete-duplicates t)
  (savehist-additional-variables
   '(kill-ring
     search-ring
     regexp-search-ring))
  :preface
  (defun my/savehist-enable (&rest _)
    (unless savehist-mode (savehist-mode 1)))
  :init
  (advice-add 'completing-read :before #'my/savehist-enable)
  (advice-add 'previous-history-element :before #'my/savehist-enable)
  :config (savehist-mode 1))

(use-package recentf
  :after no-littering
  :ensure nil
  :no-require t
  :defines recentf-exclude
  :defer 1
  :custom
  (recentf-auto-cleanup 'never)
  (recentf-max-saved-items 100)
  :preface
  (defun my/recentf-track-dired ()
    (recentf-add-file default-directory))
  :config
  (advice-add 'recentf-load-list :around #'my/silence-advice)
  (recentf-mode 1)
  (add-hook 'dired-mode-hook #'my/recentf-track-dired)
  (add-to-list 'recentf-exclude (recentf-expand-file-name no-littering-var-directory))
  (add-to-list 'recentf-exclude (recentf-expand-file-name no-littering-etc-directory)))

(use-package comint
  :ensure nil
  :no-require t
  :config
  ;; (add-to-list 'completion-at-point-functions #'comint-dynamic-complete-filename)
  (add-to-list 'comint-output-filter-functions #'comint-truncate-buffer))

(use-package server
  :ensure nil
  :no-require t
  ;; Named daemons are excluded: `lint-elisp' and `emacs-query' need theirs to
  ;; keep running without frames.
  :if (not (stringp (daemonp)))
  :defines (server-name server-buffer-clients cape-file-prefix)
  :preface
  (defun my/claude-prompt-setup ()
    "Complete file names in a Claude Code prompt as Claude Code does.
Claude Code writes the prompt it opens with \\`C-g' to a temporary
file, so `cape-file' would otherwise complete the temporary directory
instead of the client's cwd, and only without the `@' that marks a path."
    (when-let* (((string-prefix-p "claude-prompt-" (buffer-name)))
                (client (car server-buffer-clients))
                (dir (process-get client 'server-client-directory)))
      (setq default-directory dir)
      (setq-local cape-file-prefix (cons "@" (ensure-list cape-file-prefix)))))
  :hook (server-switch . my/claude-prompt-setup)
  ;; A GUI Emacs, e.g. one opened from the Dock, serves `emacsclient' too:
  ;; under the default name when started in ~, otherwise under its directory's.
  :init (when initial-window-system
          (unless (file-equal-p default-directory "~")
            (setq server-name (file-name-nondirectory (directory-file-name default-directory))))
          (server-start))
  ;; When to stop the daemon.  `empty' exits within seconds of the last frame
  ;; closing, unless unsaved files or processes needing confirmation remain;
  ;; nil keeps it running until killed.
  ;; :custom (server-stop-automatically 'empty)
  )

(use-package desktop
  :ensure nil
  :commands (desktop-save desktop-revert)
  :init
  ;; Frame parameters to ignore when saving/loading desktop sessions
  (dolist (filter
           '(foreground-color
             background-color
             font
             cursor-color
             background-mode
             ns-appearance))
    (add-to-list 'frameset-filter-alist (cons filter :never)))
  :config (desktop-save-mode 1))

(use-package project
  :ensure nil
  :no-require t
  :defines (project-vc-ignores tramp-verbose)
  :preface
  (defun my/project-query-replace-ignore-binaries (orig-fun &rest args)
    "Temporarily ignore binary files during project-wide query-replace."
    (let ((project-vc-ignores
           (append '("*.png" "*.pdf" "*.jpg" "*.jpeg" "*.gif" "*.zip" "*.gz" "*.tar" "*.mp4")
                   project-vc-ignores)))
      (apply orig-fun args)))
  (defun patch/project-silence-missing-gitmodules (orig-fun &rest args)
    "Call ORIG-FUN with ARGS, muting Tramp's echo of a missing `.gitmodules'."
    (let ((tramp-verbose 0))
      (apply orig-fun args)))
  :config
  ;; Prevent file-loop and query-replace crashes by filtering out directories
  (advice-add 'project-files :filter-return
              (lambda (files) (seq-remove #'file-directory-p files)))
  (advice-add 'project-query-replace-regexp :around #'my/project-query-replace-ignore-binaries)
  (advice-add 'project--git-submodules :around #'patch/project-silence-missing-gitmodules))

(use-package xref
  :ensure nil
  :no-require t
  :custom (xref-search-program 'ripgrep))

(use-package uniquify
  :ensure nil
  :no-require t
  :custom
  (uniquify-buffer-name-style 'forward)
  (uniquify-ignore-buffers-re "^\\*"))

(use-package repeat
  :ensure nil
  :hook (after-init . repeat-mode)
  :custom (repeat-exit-timeout 5))

(use-package two-column
  :ensure nil
  :no-require t
  :custom (2C-mode-line-format '(:eval (default-value 'mode-line-format))))

(use-package scroll-bar
  :ensure nil
  :no-require t
  :preface
  (defconst patch/gtk-scroll-bar-range 9999999
    "XG_SB_RANGE from src/gtkutil.h: the fixed value range of a GTK scroll bar.")
  (defun patch/scroll-bar-drag-against-range (args)
    "Scale the thumb position in the drag event of ARGS against the full range.
With `scroll-bar-adjust-thumb-portion' nil the thumb is placed at
window-start / buffer-size of the bar's range, but a drag reports
its position against the range minus the thumb size (see
`xg_scroll_callback' in src/pgtkterm.c), which `scroll-bar-drag-1'
then scales by the buffer size again.  The thumb so runs ahead of
the mouse by 1 / (1 - thumb size), and at the bottom of the bar
the reported position maps to the end of the buffer at the top of
the window."
    (let ((portion-whole (nth 2 (event-start (car args)))))
      (when (numberp (cdr portion-whole))
        (setcdr portion-whole patch/gtk-scroll-bar-range)))
    args)
  :custom
  (scroll-bar-mode (if (eq system-type 'darwin) nil 'right))
  (scroll-bar-adjust-thumb-portion nil)
  :init
  (when (featurep 'gtk)
    (advice-add 'scroll-bar-drag-1 :filter-args #'patch/scroll-bar-drag-against-range)))

(use-package window-divider
  :ensure nil
  :no-require t
  :custom
  (window-divider-mode (and scroll-bar-mode t))
  (window-divider-default-places 'right-only)
  (window-divider-default-right-width 1))

(use-package my-mode-line
  :ensure nil
  :load-path "site-lisp/"
  :hook (after-init . my/mode-line-setup)
  :custom
  (mode-line-modes-delimiters nil)
  (mode-line-collapse-minor-modes '(not flymake-mode view-mode)))

(use-package time
  :ensure nil
  :hook (after-init . display-time-mode)
  :custom
  (display-time-24hr-format t)
  (display-time-default-load-average nil)
  :preface
  ;; Shown only in fullscreen frames, by `my/mode-line-fullscreen-time'
  (defun my/display-time-mode-hook ()
    (setq global-mode-string (delq 'display-time-string global-mode-string)))
  (add-hook 'display-time-mode-hook #'my/display-time-mode-hook))

(use-package my-theme-switcher
  :ensure nil
  :load-path "site-lisp/"
  :hook after-init)

(use-package my-margin
  :ensure nil
  :load-path "site-lisp/"
  :hook after-init)

(unless (eq system-type 'darwin)
  (use-package my-auto-scroll-bar
    :ensure nil
    :load-path "site-lisp/"
    :hook after-init))

(use-package my-modifier-remap
  :ensure nil
  :load-path "site-lisp/"
  :when (eq system-type 'gnu/linux)
  :demand t
  :custom (my/modifier-remap-alist '((super . meta) (meta . alt)))
  :config (my-modifier-remap-mode 1))

(use-package my-keybindings
  :ensure nil
  :load-path "site-lisp/"
  :demand t
  :config (my-keybindings-mode 1))

(use-package modus-themes
  :demand t
  :after my-keybindings
  :bind
  (nil
   :map my/toggles-map
   ("t" . modus-themes-toggle)
   ("c" . my/modus-themes/cycle-ui-style))
  :custom
  (modus-themes-mixed-fonts t)
  (modus-themes-bold-constructs t)
  (modus-themes-italic-constructs t)
  (modus-themes-variable-pitch-ui t)
  (modus-themes-common-palette-overrides
   '((fringe unspecified)
     (bg-tab-bar bg-main)
     (bg-tab-current bg-mode-line-active)
     (bg-tab-other bg-mode-line-inactive)
     (fg-vertical-border bg-mode-line-inactive)
     (fg-heading-1 fg-main)
     (fg-heading-2 fg-main)
     (fg-heading-3 fg-main)
     (fg-heading-4 fg-main)
     (fg-heading-5 fg-main)
     (fg-heading-6 fg-main)
     (fg-heading-7 fg-main)
     (fg-heading-8 fg-main)
     (prose-done fg-dim)
     (prose-todo yellow-warmer)
     (comment green)
     (docstring green-faint)
     (string red-faint)
     (constant yellow)
     (keyword magenta-warmer)
     (builtin magenta-faint)
     (type magenta-cooler)
     (fnname blue-faint)
     (variable cyan)
     (bg-popup bg-main)
     (rainbow-0 fg-dim)
     (rainbow-1 magenta-faint)
     (rainbow-2 cyan-faint)
     (rainbow-3 red-faint)
     (rainbow-4 yellow-faint)
     (rainbow-5 indigo)
     (rainbow-6 green-faint)
     (rainbow-7 blue-faint)
     (rainbow-8 rust)))
  (modus-vivendi-palette-overrides
   '((bg-main "#1e1e1e")
     (bg-dim "#292929")
     (bg-inactive "#424242")))
  (modus-themes-headings
   '((1 . (1.0))  ; 1.06666
     (2 . (1.0))  ; 1.06666
     (3 . (1.0))  ; 1.06666
     (4 . (1.0))
     (5 . (1.0))
     (6 . (1.0))
     (7 . (1.0))
     (8 . (1.0))))
  :preface (setq modus-themes-to-toggle '(modus-operandi modus-vivendi)))

(use-package my-modus-ui-styles
  :ensure nil
  :load-path "site-lisp/"
  :after modus-themes
  :demand t)

(use-package frame
  :ensure nil
  :no-require t
  :preface
  (defun patch/make-surviving-frame-key (frame)
    "Make the frame that outlives FRAME the macOS key window."
    (when (and (eq system-type 'darwin) (eq frame (selected-frame)))
      (when-let* ((survivor (get-mru-frame 'visible nil frame)))
        (x-focus-frame survivor))))
  (defun patch/make-ns-frame ()
    "Make and focus a macOS frame, even if a daemon has none left."
    (interactive)
    (select-frame-set-input-focus (make-frame '((window-system . ns)))))
  (defun patch/clear-images-on-scale-change (window)
    "Clear the image cache once WINDOW's frame changes scale factor.
WINDOW t stands for the selected frame's windows.  The image cache
matches images by spec, not by the `frame-scale-factor' they were
rasterized at (`search_image_cache' in src/image.c), and pgtk does
not clear it on a scale change (`update_watched_scale_factor' in
src/pgtkfns.c).  A frame moved from a 1x to a 2x monitor so keeps
drawing its cached images at 1x, upscaled and blurry."
    (let* ((frame (if (windowp window) (window-frame window) (selected-frame)))
           (scale (frame-scale-factor frame))
           (last-scale (frame-parameter frame 'patch/scale-factor)))
      (unless (eql scale last-scale)
        (set-frame-parameter frame 'patch/scale-factor scale)
        (when last-scale
          (clear-image-cache frame)))))
  :bind ("<ns-new-frame>" . patch/make-ns-frame)
  :init
  (add-hook 'delete-frame-functions #'patch/make-surviving-frame-key)
  (when (featurep 'pgtk)
    (add-hook 'pre-redisplay-functions #'patch/clear-images-on-scale-change))
  (when (featurep 'ns)
    (ns-setup-special-keys)
    (add-hook 'tty-setup-hook #'ns-setup-special-keys)))

(use-package tab-bar
  :ensure nil
  :no-require t
  :bind (:map tab-bar-map ("M-<mouse-1>" . ignore))
  :custom
  (tab-bar-show (if (eq system-type 'darwin) t 1))
  (tab-bar-new-button-show nil)
  (tab-bar-close-button-show nil)
  (tab-bar-separator "")
  (tab-bar-truncate t)
  (tab-bar-format
   '(tab-bar-format-tabs
     tab-bar-separator
     tab-bar-format-align-right
     tab-bar-format-global))
  :config
  (tab-bar-mode 1)
  (add-hook 'desktop-after-read-hook #'tab-bar-mode))

(use-package patch-tab-bar-fill
  :ensure nil
  :load-path "site-lisp/"
  :hook after-init)

(use-package stripes
  :after (my-keybindings modus-themes)
  :demand t ; load at startup so the face is themed and my/stripes can build on it
  :hook (dired-mode tabulated-list-mode elfeed-search-mode)
  :bind (:map my/toggles-map ("s" . stripes-mode))
  :custom
  (stripes-unit 1)
  (stripes-overlay-priority -100)
  :preface
  (defun my/customize-stripes ()
    (when-let* ((bg (my/theme-color 'bg-dim)))
      (set-face-attribute 'stripes nil
                          :extend t ; fill candidate lines to the full width
                          :background bg)))
  :config
  (my/customize-stripes)  ; set the face now, not only on theme reload
  (add-hook 'after-load-theme-hook #'my/customize-stripes))

(use-package my-stripes
  :ensure nil
  :load-path "site-lisp/"
  :after (stripes corfu vertico)
  :demand t)

(use-package files
  :ensure nil
  :no-require t
  :preface
  (defun my/revert-buffer-quick-preserve (&optional auto-save)
    "Like `revert-buffer-quick', but preserves modes (accepts AUTO-SAVE)."
    (interactive "P")
    (revert-buffer auto-save (not (buffer-modified-p)) t))
  :bind (([remap revert-buffer-quick] . #'my/revert-buffer-quick-preserve))
  :custom
  (enable-remote-dir-locals t)
  (trusted-content (list (abbreviate-file-name (file-name-parent-directory site-lisp-dir))))
  :init (advice-add 'save-buffer :around #'my/silence-advice))

(use-package tramp
  :ensure nil
  :no-require t
  :defines tramp-remote-path
  :custom
  (tramp-verbose 2)
  (tramp-use-connection-share nil)  ; Control* options live in ~/.ssh/config
  (vc-handled-backends '(Git))
  :config
  (add-to-list 'tramp-remote-path 'tramp-own-remote-path)
  (add-to-list 'tramp-remote-path "/snap/bin")
  (add-to-list 'tramp-remote-path "~/.local/bin"))

(use-package ls-lisp
  :ensure nil
  :demand t
  :custom
  (ls-lisp-use-insert-directory-program nil)
  (ls-lisp-ignore-case t)
  (ls-lisp-dirs-first t)
  (ls-lisp-use-string-collate nil))

(use-package dired
  :ensure nil
  :no-require t
  :defines dired-mode-map
  :bind
  (nil
   :map dired-mode-map
   ("SPC" . dired-view-file)
   ("M-<up>" . dired-up-directory)
   ("M-<down>" . dired-find-file)
   ("M-<return>" . my/dired-find-file-other-frame))
  :custom
  (dired-listing-switches "-alF")
  (dired-omit-files "^\\.[^.].*")
  (dired-omit-verbose nil)
  (dired-free-space nil)
  (dired-mouse-drag-files t)
  (dired-movement-style 'bounded-files)
  (dired-dwim-target 'dired-dwim-target-next)
  (dired-hide-details-hide-symlink-targets nil)
  (dired-kill-when-opening-new-dired-buffer t)
  (dired-clean-confirm-killing-deleted-buffers nil)
  (dired-create-destination-dirs 'ask)
  (dired-create-destination-dirs-on-trailing-dirsep t)
  (dired-vc-rename-file t)
  (dired-auto-revert-buffer 'dired-directory-changed-p)
  (dired-do-revert-buffer (lambda (dir) (not (file-remote-p dir))))
  :preface
  (defun my/dired-find-file-other-frame ()
    "Open the file under point in a new frame."
    (interactive)
    (find-file-other-frame (dired-get-file-for-visit)))
  (defun my/dired-mode-hook ()
    (dired-omit-mode 1)
    (dired-hide-details-mode 1)
    (hl-line-mode 1))
  (add-hook 'dired-mode-hook #'my/dired-mode-hook))

(use-package my-dired-finder-tags
  :ensure nil
  :load-path "site-lisp/"
  :if (eq system-type 'darwin)
  :commands my/dired-finder-tags-show
  ;; Depth 90 runs it after `dired-omit-expunge' has removed omitted lines.
  :init (add-hook 'dired-after-readin-hook #'my/dired-finder-tags-show 90))

(use-package speedbar
  :ensure nil
  :no-require t
  :commands (speedbar)
  :custom
  (speedbar-prefer-window t)
  (speedbar-use-images nil)
  (speedbar-show-unknown-files t)
  (speedbar-directory-unshown-regexp "^\\'"))

(use-package treesit
  :ensure nil
  :no-require t
  :custom
  (treesit-enabled-modes t)
  (treesit-auto-install-grammar 'always)
  (treesit-font-lock-level 4))

(use-package eshell
  :ensure nil
  :no-require t
  :defines (eshell-prompt-function eshell-highlight-prompt eshell-prompt-regexp)
  :preface
  (defun my/eshell-mode-hook ()
    (setq-local pcomplete-termination-string ""))
  (add-hook 'eshell-mode-hook #'my/eshell-mode-hook)
  :config
  (cond
   ((executable-find "prmt")
    (defun my/eshell-custom-prompt ()
      (let* ((prmt-cmd "env TERM=xterm-256color prmt --code $? \"{path:cyan.bold} {git:magenta.bold}\n{ok:bold:>}{fail:red.bold:>} \"")
             (raw-string (shell-command-to-string prmt-cmd))
             (stripped-string (replace-regexp-in-string "[\x01\x02]" "" raw-string)))
        (ansi-color-apply stripped-string))))
   ((executable-find "starship")
    (defun my/eshell-custom-prompt ()
      (let* ((status (or (bound-and-true-p eshell-last-command-status) 0))
             (starship-cmd (format "env TERM=xterm-256color starship prompt --status %d" status)))
        (ansi-color-apply (shell-command-to-string starship-cmd))))))
  (when (fboundp 'my/eshell-custom-prompt)
    (setq eshell-prompt-function #'my/eshell-custom-prompt
          eshell-highlight-prompt nil
          eshell-prompt-regexp "^[^#$\n]* [#>❯(?:graph)] ")))

(use-package evil
  :demand t
  :preface
  (defun patch/evil-ex-setup-completion ()
    "Complete Ex syntax only, and only on demand.
`evil-ex-setup' adds its own Capf buffer-locally, which leaves the `t'
standing for the global ones behind it: `cape-file' then reads a
substitution like %s/ /b as the file name /b and offers the directories
under /.  Corfu must not pop up unasked either, or RET would insert its
candidate instead of running the command."
    (setq-local completion-at-point-functions
                (remq t completion-at-point-functions)
                corfu-auto nil))
  (defun patch/evil-select-quote-on-line (orig-fun &rest args)
    "Call ORIG-FUN with ARGS, pairing quotes on the current line as Vim does."
    (let ((select-on-line
           (lambda ()
             (save-restriction
               (narrow-to-region (line-beginning-position) (line-end-position))
               (apply orig-fun args)))))
      (if (derived-mode-p 'text-mode)
          (funcall select-on-line)
        (condition-case nil
            (apply orig-fun args)
          (error (funcall select-on-line))))))
  (defun patch/evil-line-expand-keep-vscroll (orig-fun &rest args)
    "Call ORIG-FUN with ARGS, keeping the window's vscroll.
It finds the line end with `line-move', which clears the vscroll, and
Visual Line state expands its selection after every command: each pixel
scroll was undone, so the window only moved when it crossed a line."
    (let ((vscroll (window-vscroll nil t)))
      (prog1 (apply orig-fun args)
        (set-window-vscroll nil vscroll t t))))
  :init
  (setq evil-want-keybinding nil
        evil-disable-insert-state-bindings t
        ;; evil-want-empty-ex-last-command nil
        evil-want-C-u-scroll t
        evil-toggle-key "C-<escape>"
        evil-cross-lines t
        evil-symbol-word-search t
        evil-undo-system 'undo-redo
        evil-mode-line-format nil)
  :config
  (advice-add 'evil-select-quote :around #'patch/evil-select-quote-on-line)
  (advice-add 'evil-ex-setup :after #'patch/evil-ex-setup-completion)
  (advice-add 'evil-line-expand :around #'patch/evil-line-expand-keep-vscroll)
  ;; Visual Line state otherwise restores point after each wheel scroll,
  ;; which pins the window to it.
  (dolist (command '(pixel-scroll-precision mwheel-scroll))
    (evil-set-command-property command :keep-visual t))
  (evil-mode 1)
  (global-set-key [remap kill-ring-save] #'evil-yank)
  (global-set-key [remap my/quit-dwim] #'evil-quit)
  (global-set-key [remap backward-kill-word] #'evil-delete-backward-word)
  (global-set-key (kbd "M-v") #'yank)
  (evil-define-key* 'insert 'global (kbd "C-v") #'ignore)
  ;; In prog-mode only: elsewhere gi stays `evil-insert-resume'.
  (evil-define-key* 'normal prog-mode-map
    "gD" #'xref-find-definitions
    "gi" #'xref-find-references)
  (dolist (command '(xref-find-definitions xref-find-references))
    (evil-set-command-property command :jump t))
  (evil-define-key* 'motion 'global
    "j" #'evil-next-visual-line
    "k" #'evil-previous-visual-line
    (kbd "<down>") #'evil-next-visual-line
    (kbd "<up>") #'evil-previous-visual-line)
  (evil-define-key* 'normal 'global
    (kbd "C-i") #'evil-jump-forward
    (kbd "<tab>") #'kirigami-toggle-fold
    "zo" #'kirigami-open-fold
    "zO" #'kirigami-open-fold-rec
    "zc" #'kirigami-close-fold
    "zC" #'my/fold-level-close-recursive
    "za" #'kirigami-toggle-fold
    "zA" #'my/fold-level-toggle-recursive
    "zr" #'my/fold-level-increase
    "zR" #'my/fold-level-open-all
    "zm" #'my/fold-level-decrease
    "zM" #'my/fold-level-close-all
    "zv" #'my/fold-level-reveal-line)
  (evil-define-key* 'visual 'global
    "p" #'evil-paste-before
    "P" #'evil-visual-paste)
  (dolist (key '("C-a" "C-b" "C-d" "C-f" "C-l"))
    (keymap-unset evil-command-line-map key)))

(use-package evil-collection
  :after evil
  :demand t
  :custom (evil-collection-markdown-ts-appear-states (mapcar #'car evil-state-properties))
  :preface
  (defvar my/evil-collection-passthrough-keys
    '((dired-mode-map "SPC")
      (dired-mode-map "M-<return>")
      (magit-section-mode-map "C-<tab>"))
    "(MAP KEY [STATE]) keys Evil Collection defers to MAP's own binding.
STATE defaults to `normal'.")
  (defun my/evil-collection-pass-through (_mode keymaps &rest _rest)
    "Make `my/evil-collection-passthrough-keys' in KEYMAPS use their map."
    (pcase-dolist (`(,map ,key ,state) my/evil-collection-passthrough-keys)
      (when (memq map keymaps)
        (evil-collection-define-key
          (or state 'normal) map (key-parse key)
          `(menu-item "" nil :filter
                      ,(lambda (_) (keymap-lookup (symbol-value map) key)))))))
  :config
  (add-hook 'evil-collection-setup-hook #'my/evil-collection-pass-through)
  (evil-collection-init))

(use-package evil-surround
  :demand t
  :preface
  (defun my/evil-surround-add-math-pairs ()
    "Let `m' and `M' surround text with inline and display math."
    (setq-local evil-surround-pairs-alist
                (append (if (derived-mode-p 'markdown-ts-mode)
                            '((?m "$" . "$") (?M "$$" . "$$"))
                          '((?m "\\(" . "\\)") (?M "\\[" . "\\]")))
                        evil-surround-pairs-alist)))
  :hook ((org-mode markdown-ts-mode LaTeX-mode) . my/evil-surround-add-math-pairs)
  :config (global-evil-surround-mode 1))

(use-package corfu
  :demand t
  :bind
  (nil
   :map corfu-map
   ;; ("RET" . nil)
   ("<return>" . corfu-complete)
   ("<tab>" . corfu-next)
   ("S-<tab>" . corfu-previous)
   ("<escape>" . corfu-reset)
   ("C-d" . corfu-scroll-up)
   ("C-u" . corfu-scroll-down)
   ("<next>" . corfu-scroll-up)
   ("<prior>" . corfu-scroll-down)
   ("S-SPC" . corfu-insert-separator))
  :preface
  (defun my/corfu-minibuffer-filter ()
    "Do not show Corfu in minibuffer for MCT, Vertico, or password prompts."
    (interactive)
    (not (or (bound-and-true-p mct--active)
             (bound-and-true-p vertico--input)
             (eq (current-local-map) (bound-and-true-p read-passwd-map)))))
  (defun my/customize-corfu-annotations ()
    (set-face-attribute 'corfu-annotations nil :slant 'normal))
  (defun patch/corfu-widen-popup (formatted)
    (pcase-let ((`(,prefix-width ,width ,lines) formatted))
      (list prefix-width (+ width 1) lines)))
  :custom
  (corfu-auto t)
  (corfu-quit-no-match t)
  (corfu-auto-prefix 2)
  (corfu-popupinfo-delay '(0.5 . 0.2))
  (corfu-on-exact-match nil)  ; Don't auto expand tempel snippets
  (corfu-cycle t)
  (global-corfu-minibuffer 'my/corfu-minibuffer-filter)
  :config
  (my/customize-corfu-annotations)  ; set the face now, not only on theme reload
  (add-hook 'after-load-theme-hook #'my/customize-corfu-annotations)
  (advice-add 'corfu--format-candidates :filter-return #'patch/corfu-widen-popup)
  (global-corfu-mode)
  (corfu-popupinfo-mode)
  (corfu-history-mode))

(use-package cape
  :demand t
  :preface (add-hook 'completion-at-point-functions #'cape-file))

(use-package math-symbol-lists)

(use-package my-latex-capf
  :ensure nil
  :load-path "site-lisp/"
  :after cape
  :hook (org-mode markdown-ts-mode LaTeX-mode))

(use-package tempel
  :after my-keybindings
  :bind
  (nil
   :map my/personal-map
   ("i" . tempel-insert)
   :map tempel-map
   ("<tab>" . tempel-next)
   ("S-<tab>" . tempel-previous))
  :custom (tempel-path (expand-file-name "templates/*.eld" user-emacs-directory))
  :preface
  (defun my/tempel-other-capfs ()
    "Return the buffer's completion sources, without the Tempel ones."
    (seq-difference completion-at-point-functions
                    (list #'my/tempel-capf #'tempel-complete)))
  (defun my/tempel-default-sort (capf)
    "Call CAPF, sorting with `corfu-sort-function' if it sets no order.
`cape-wrap-super' reads each source's order from its table metadata and keeps
them unsorted otherwise, bypassing Corfu's length and history sorting."
    (pcase (funcall capf)
      (`(,beg ,end ,table . ,plist)
       `( ,beg ,end
          ,(lambda (str pred action)
             (if (eq action 'metadata)
                 (let ((metadata (cdr (completion-metadata str table pred))))
                   `(metadata
                     ,@(unless (alist-get 'display-sort-function metadata)
                         `((display-sort-function . ,corfu-sort-function)))
                     ,@metadata))
               (complete-with-action action table str pred)))
          ,@plist))))
  (defun my/tempel-capf ()
    "Complete template names alongside the buffer's other sources.
Corfu only displays the candidates of the first Capf that matches, so
`tempel-complete' has to be merged into the remaining sources instead of
merely preceding them, which would hide them behind the templates."
    (let* ((capfs (my/tempel-other-capfs))
           ;; Unlike `completion-at-point', `cape-wrap-super' calls the sources
           ;; directly and cannot resolve the `t' standing for the global ones.
           (capfs (if (memq t capfs)
                      (append (remq t capfs)
                              (default-value 'completion-at-point-functions))
                    capfs)))
      (apply #'cape-wrap-super
             (append (mapcar (lambda (capf) (lambda () (my/tempel-default-sort capf)))
                             capfs)
                     '(:with tempel-complete)))))
  (defun my/tempel-setup-capf ()
    "Surround the buffer's completion sources with the Tempel ones.
`my/tempel-capf' merges the templates into the sources that match, while
the trailing `tempel-complete' still offers them where none does.
Idempotent, since the hooks below can fire repeatedly in one buffer."
    (setq-local completion-at-point-functions
                `(my/tempel-capf ,@(my/tempel-other-capfs) tempel-complete)))
  ;; `eglot--managed-mode' prepends its own exclusive Capf after `prog-mode-hook'
  ;; has run, so the setup is repeated on its hook to stay ahead of it.
  :hook ((prog-mode text-mode conf-mode eglot-managed-mode) . my/tempel-setup-capf))

(use-package tempel-collection
  :after tempel)

(use-package eglot-tempel
  :after eglot
  :init (eglot-tempel-mode 1))

(use-package dabbrev
  :ensure nil
  :no-require t
  :custom
  (dabbrev-check-all-buffers nil))

(use-package vertico
  :demand t
  :bind (:map vertico-map ("TAB" . minibuffer-complete))
  :custom
  (vertico-scroll-margin 1)
  (vertico-cycle t)
  (vertico-resize 'grow-only)
  :config
  (vertico-mode)
  (vertico-mouse-mode 1))

(use-package vertico-mouse
  :after vertico
  :ensure nil  ;; comes with vertico
  :bind
  (nil
   :map vertico-mouse-map
   ("<wheel-up>" . patch/vertico-mouse-wheel)
   ("<wheel-down>" . patch/vertico-mouse-wheel))
  :preface
  (defvar patch/vertico-wheel-pixels 0
    "Wheel travel in pixels not yet turned into a candidate step.")
  (defun patch/vertico-mouse-wheel (event)
    "Step the Vertico selection one candidate per line of EVENT's travel.
Replaces the buffer-local `mwheel-coalesce-scroll-events' that
`vertico-mouse-mode' sets for the same purpose: the NS port reads it
from the current buffer, i.e. the minibuffer, so it also coalesces
the pixel scrolling of any other window under the mouse."
    (interactive "e")
    (let* ((line-height (default-line-height))
           (pixels (abs (or (cdr (nth 4 event)) line-height)))
           (travel (if (eq (event-basic-type event) 'wheel-up) (- pixels) pixels)))
      (when (< (* travel patch/vertico-wheel-pixels) 0)
        (setq patch/vertico-wheel-pixels 0))
      (cl-incf patch/vertico-wheel-pixels travel)
      (let ((candidates (truncate patch/vertico-wheel-pixels line-height)))
        (cl-decf patch/vertico-wheel-pixels (* candidates line-height))
        (unless (zerop candidates)
          (vertico-next candidates)))))
  (defun patch/vertico-mouse-uncoalesce (&rest _)
    "Undo the coalescing that `vertico-mouse-mode' sets in the minibuffer."
    (kill-local-variable 'mwheel-coalesce-scroll-events))
  :config (advice-add 'vertico--setup :after #'patch/vertico-mouse-uncoalesce))

(use-package vertico-directory
  :after vertico
  :ensure nil  ;; comes with vertico
  :bind
  (nil
   :map
   vertico-map
   ("RET" . vertico-directory-enter)
   ("DEL" . vertico-directory-delete-char)))

(use-package marginalia
  :defer nil
  :bind (:map minibuffer-local-map ("M-a" . marginalia-cycle))
  :custom (marginalia-field-width 180)
  :preface
  (defun my/marginalia-mode-hook ()
    (when (facep 'marginalia-documentation)
      (set-face-attribute 'marginalia-documentation nil
                          :italic t :family nil :inherit 'variable-pitch)))
  (add-hook 'after-load-theme-hook #'my/marginalia-mode-hook)
  (defun my/marginalia-no-truncate (orig-fun string width)
    "Return STRING whole when WIDTH is relative, else defer to ORIG-FUN."
    (if (floatp width)
        (substring string 0 (string-search "\n" string))
      (funcall orig-fun string width)))
  :config
  (advice-add 'marginalia--truncate :around #'my/marginalia-no-truncate)
  (marginalia-mode)
  (my/marginalia-mode-hook))

(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides
   '((file (styles (partial-completion ((completion-pcm-leading-wildcard t)))))))
  (completion-category-defaults nil)
  (read-file-name-completion-ignore-case t))

(use-package consult
  :after (evil vertico)
  :bind
  (([remap Info-search] . consult-info)
   ([remap switch-to-buffer] . consult-buffer)
   ([remap project-switch-to-buffer] . consult-project-buffer)
   ([remap bookmark-jump] . consult-bookmark)
   ([remap recentf] . consult-recent-file)
   ([remap yank-pop] . consult-yank-pop)
   ([remap evil-paste-pop] . consult-yank-pop)
   ([remap goto-line] . consult-goto-line)
   ([remap imenu] . consult-imenu)
   ("C-x M-b" . consult-buffer-other-frame)
   ("M-g I" . consult-imenu-multi)
   ("M-g o" . consult-outline)
   ("M-g e" . consult-compile-error)
   ("M-s f" . consult-flymake)
   ("M-s l" . consult-line)
   ("M-s L" . consult-line-multi)
   ("M-s g" . consult-ripgrep)
   ("M-s M-g" . consult-git-grep)
   ("M-s e" . consult-isearch-history)
   ("M-y" . consult-yank-pop)
   :map isearch-mode-map
   ([remap isearch-edit-string] . consult-isearch-history)
   ("M-s l" . consult-line)
   ("M-s L" . consult-line-multi)
   :map minibuffer-local-map
   ([remap isearch-forward] . consult-history)
   ([remap next-matching-history-element] . consult-history)
   ([remap previous-matching-history-element] . consult-history))
  :custom
  (consult-async-input-debounce 0.05)
  (consult-async-input-throttle 0.1)
  (consult-async-refresh-delay 0.05)
  (consult-ripgrep-args
   "rg --null --line-buffered --color=never --max-columns=1000 --path-separator /\
   --smart-case --no-heading --with-filename --line-number --search-zip --hidden\
   --glob=!.git --glob=!.venv --glob=!.conda --glob=!.pixi --glob=!pack")
  :init
  (advice-add 'consult-recent-file :before (lambda (&rest _) (recentf-mode 1)))
  ;; Tweak the register preview for `consult-register-load',
  ;; `consult-register-store' and the built-in commands.  This improves the
  ;; register formatting, adds thin separator lines, register sorting and hides
  ;; the window mode line.
  (advice-add 'register-preview :override #'consult-register-window)
  (setq register-preview-delay 0.5)
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)
  :config
  ;; The configuration values are evaluated at runtime, just before the
  ;; completion session is started. Therefore you can use for example
  ;; `thing-at-point' to adjust the initial input or the future history.
  (consult-customize consult-line
                     :add-history (seq-some 'thing-at-point '(region symbol)))
  (defalias 'consult-line-thing-at-point 'consult-line)
  (consult-customize consult-line-thing-at-point
                     :initial (thing-at-point 'symbol))
  (add-to-list 'consult-preview-allowed-hooks #'visual-wrap-prefix-mode)
  (add-to-list 'consult-preview-allowed-hooks #'visual-line-mode)
  (add-to-list 'consult-preview-allowed-hooks #'variable-pitch-mode)
  (add-to-list 'consult-preview-allowed-hooks #'my/fixed-pitch-mode)
  (add-to-list 'consult-preview-allowed-hooks #'my/csv-mode-hook)
  (add-to-list 'consult-preview-allowed-hooks #'my/pdf-view-mode-hook)
  (add-to-list 'consult-preview-allowed-hooks #'my/org-mode-hook))

(use-package consult-dir
  :bind (:map vertico-map ("C-x C-j" . consult-dir-jump-file))
  :custom
  (consult-dir-default-command #'consult-dir-dired)
  (consult-dir-project-list-function nil)
  (consult-dir-sources '(my/consult-dir-source-project-root consult-dir--source-recentf))
  :config
  (defvar my/consult-dir-source-project-root
    `( :name "This project"
       :narrow ?p
       :category file
       :face consult-file
       :history file-name-history
       :items ,(lambda ()
                 (when-let* ((root (consult--project-root)))
                   (list (abbreviate-file-name root)))))
    "Current project root source for `consult-dir'."))

(use-package embark
  :bind
  (("C-." . embark-act)
   ("C-<return>" . embark-dwim)
   :map evil-normal-state-map
   ("C-." . embark-act)
   :map help-map
   ("B" . embark-bindings)  ; alternative for `describe-bindings'
   :map embark-file-map
   ("P" . project-forget-project))
  :custom (embark-quit-after-action nil)
  :config (add-to-list 'embark-post-action-hooks '(project-forget-project embark--restart)))

(use-package embark-consult
  :after (embark consult))

(use-package helpful
  :bind
  (([remap describe-function] . helpful-callable)
   ([remap describe-command] . helpful-command)
   ([remap describe-variable] . helpful-variable)
   ([remap describe-key] . helpful-key)
   ([remap describe-symbol] . helpful-symbol)
   ([remap help-follow-symbol] . helpful-at-point))
  :custom (warning-minimum-level :error))

(use-package which-key
  ;; :ensure nil
  :defer 1
  :config (which-key-mode))

(use-package eldoc-box
  :hook (prog-mode . eldoc-box-hover-at-point-mode)
  :defines pgtk-wait-for-event-timeout
  :preface
  (defun patch/eldoc-box-recreate-hidden-frame (get-frame &rest args)
    (when (and (frame-live-p eldoc-box--frame)
               (not (frame-visible-p eldoc-box--frame)))
      (let ((delete-frame-functions nil))
        (delete-frame eldoc-box--frame)))
    (let ((pgtk-wait-for-event-timeout nil))
      (apply get-frame args)))
  :config (advice-add 'eldoc-box--get-frame :around #'patch/eldoc-box-recreate-hidden-frame))

(use-package diff-hl
  ;; TODO: Drop once https://github.com/dgutov/diff-hl/issues/274 is fixed.
  :defines vc-git-diff-switches vc-hg-diff-switches
  :custom
  (diff-hl-draw-borders nil)
  (diff-hl-margin-symbols-alist
   '((insert . "+") (delete . "-") (change . "~")
     (unknown . "?") (ignored . "i")))
  :hook
  (find-file . my/diff-hl-enable)
  (magit-post-refresh . my/diff-hl-enable-in-repo)
  :preface
  (defun my/diff-hl-enable ()
    "Enable diff-hl (margin display, live updates) in vc-tracked buffers.
Remote files are skipped (`diff-hl-flydiff-update' already ignores them)."
    (when (and buffer-file-name
               (not (file-remote-p buffer-file-name))
               (vc-registered buffer-file-name))
      (diff-hl-margin-mode 1)
      (diff-hl-flydiff-mode 1)
      (diff-hl-mode 1)))
  (defun my/diff-hl-enable-in-repo ()
    "Run `my/diff-hl-enable' in the current repository's untracked buffers.
VC caches a file visited while untracked as having no backend until
`vc-refresh-state', so committing it later leaves it without diff-hl."
    (when-let* ((topdir (magit-toplevel)))
      (dolist (buffer (buffer-list))
        (with-current-buffer buffer
          (when (and buffer-file-name
                     (not vc-mode)
                     (file-in-directory-p buffer-file-name topdir))
            (vc-refresh-state)
            (my/diff-hl-enable))))))
  (defun my/diff-hl-faces (&rest _)
    "Make diff-hl faces follow the theme's diff faces."
    (pcase-dolist (`(,hl-face . ,diff-face)
                   '((diff-hl-change . diff-changed)
                     (diff-hl-insert . diff-added)
                     (diff-hl-delete . diff-removed)))
      (set-face-attribute hl-face nil
                          :inherit diff-face
                          :foreground 'unspecified
                          :background 'unspecified
                          :slant 'normal
                          :weight 'normal
                          :height 0.92)))
  ;; TODO: Drop once https://github.com/dgutov/diff-hl/issues/274 is fixed.
  (defun patch/diff-hl-flydiff-diff-switches (changes-buffer &rest args)
    (diff-hl-with-diff-switches (apply changes-buffer args)))
  ;; TODO: Drop once Emacs's `vertical-motion' finds the screen lines of a
  ;; line that starts with a display string (bug report pending).
  (defun patch/diff-hl-add-highlighting-after-bol
      (add-highlighting type shape &optional ovl)
    "Call ADD-HIGHLIGHTING with an overlay one character into the line.
At the start of a wrapped line, the overlay's `before-string' makes
`vertical-motion' miss the line's continuation rows.  The overlay stays
at the line start when a `display' property there, such as rendered
math, would hide a string one character in.  TYPE, SHAPE and OVL are as
for `diff-hl-add-highlighting'."
    (if (or ovl (eolp) (get-char-property (point) 'display))
        (funcall add-highlighting type shape ovl)
      (let ((pos (1+ (point))))
        (funcall add-highlighting type shape
                 (or (seq-find (lambda (o)
                                 (and (overlay-get o 'diff-hl)
                                      (= (overlay-start o) pos)))
                               (overlays-in pos pos))
                     (make-overlay pos pos))))))
  (defun my/diff-hl-highlight-wrapped-rows (ovl)
    "Extend the margin highlight of OVL to its line's continuation rows.
An overlay over the line prepends the highlight, with its symbol
blanked, to the line's own `wrap-prefix'.  Return OVL."
    (pcase (get-text-property 0 'display (or (overlay-get ovl 'before-string) ""))
      (`((margin ,side) ,sign)
       (save-excursion
         (goto-char (overlay-start ovl))
         (let* ((bol (line-beginning-position))
                (eol (line-end-position))
                (wrap (or (overlay-get ovl 'my/diff-hl-wrap) (make-overlay bol eol)))
                (blank (copy-sequence sign))
                (prefix (progn (jit-lock-fontify-now bol eol)
                               (get-text-property bol 'wrap-prefix))))
           (dotimes (i (length blank))
             (aset blank i ?\s))
           (overlay-put wrap 'diff-hl t)
           (overlay-put wrap 'wrap-prefix
                        (concat (propertize " " 'display `((margin ,side) ,blank))
                                (if (or (null prefix) (stringp prefix))
                                    prefix
                                  (propertize " " 'display prefix))))
           (overlay-put ovl 'my/diff-hl-wrap wrap)))))
    ovl)
  :config
  (advice-add 'diff-hl-add-highlighting :filter-return
              #'my/diff-hl-highlight-wrapped-rows)
  (advice-add 'diff-hl-add-highlighting :around
              #'patch/diff-hl-add-highlighting-after-bol)
  (advice-add 'diff-hl-flydiff-changes-buffer :around
              #'patch/diff-hl-flydiff-diff-switches)
  (my/diff-hl-faces)
  (add-hook 'after-load-theme-hook #'my/diff-hl-faces)
  (add-hook 'magit-post-refresh-hook 'diff-hl-magit-post-refresh))

(use-package ediff
  :ensure nil
  :no-require t
  :custom (ediff-window-setup-function 'ediff-setup-windows-plain))

(use-package magit
  :bind
  (nil
   :map magit-mode-map
   ("M-n" . nil)
   ("M-w" . nil)
   :map magit-section-mode-map
   ("<tab>" . magit-section-toggle)
   ("C-<tab>" . nil))
  :custom
  (magit-display-buffer-function #'magit-display-buffer-same-window-except-diff-v1)
  (magit-diff-refine-hunk 'all)
  :preface
  (defun my/magit-mode-hook ()
    ;; (setq-local truncate-lines nil)
    ;; Let `visual-wrap-prefix-mode' see the diff marker in the first column.
    (setq-local adaptive-fill-regexp "[-+ ]?[ \t]*"))
  (add-hook 'magit-mode-hook #'my/magit-mode-hook)
  (defface my/magit-branch-upstream-remote '((t nil))
    "Face for branches of the `upstream' remote."
    :group 'magit-faces)
  (defun my/magit-match-git-log-colors ()
    "Color refs the way `git log' decorates them.
The `upstream' color mirrors the `pager.log' filter in ~/.gitconfig."
    (pcase-dolist (`(,face ,color ,weight)
                   '((magit-hash                      yellow         normal)
                     (magit-tag                       yellow-warmer  normal)
                     (magit-head                      cyan           normal)
                     (magit-branch-local              green-faint    normal)
                     (magit-branch-remote             red-faint      normal)
                     (magit-refname-stash             magenta-warmer normal)
                     (magit-refname                   slate          normal)
                     (my/magit-branch-upstream-remote blue           normal)))
      (when-let* ((fg (my/theme-color color)))
        (set-face-attribute face nil :foreground fg :weight weight))))
  :config
  (my/magit-match-git-log-colors)
  (add-hook 'after-load-theme-hook #'my/magit-match-git-log-colors)
  (push '("\\`refs/remotes/\\(upstream/.+\\)" . my/magit-branch-upstream-remote)
        magit-ref-namespaces)
  (put 'magit-status-mode 'magit-diff-default-arguments
       '("--no-ext-diff" "--ignore-submodules=dirty"))
  (put 'magit-log-mode 'magit-log-default-arguments
       '("--graph" "--color" "--decorate" "-n256"))
  (oset (get 'magit-rebase 'transient--prefix) default-value
        '("--autostash" "--update-refs"))
  (with-eval-after-load 'git-commit
    (remove-hook 'git-commit-setup-hook #'git-commit-setup-capf)))

(use-package transient
  :ensure nil
  :no-require t
  :custom (transient-mode-line-format nil))

(use-package git-commit
  :ensure nil
  :custom (git-commit-summary-max-length 50)
  :preface
  (defconst my/git-commit-filename-regexp "\\(MSG\\|_DESCRIPTION\\)\\'"
    "Cheap superset of `git-commit-filename-regexp'.
Matching it only decides whether pulling in `git-commit' is worthwhile;
that library's own regexp still decides whether the buffer really is a
commit message.")
  (defun my/git-commit-load-on-demand ()
    "Load `git-commit' when a commit message file is visited."
    (when (and buffer-file-name
               (string-match-p my/git-commit-filename-regexp buffer-file-name))
      (require 'git-commit)
      (unless (bound-and-true-p git-commit-mode)
        (git-commit-setup-check-buffer))))
  (add-hook 'find-file-hook #'my/git-commit-load-on-demand)
  :config (remove-hook 'find-file-hook #'my/git-commit-load-on-demand))

(use-package my-git-commit
  :ensure nil
  :load-path "site-lisp/"
  :after git-commit
  :demand t)

(use-package smtpmail
  :ensure nil
  :custom
  (send-mail-function #'smtpmail-send-it)
  (smtpmail-smtp-server "smtp.gmail.com")
  (smtpmail-smtp-service 587)
  (smtpmail-stream-type 'starttls)
  (smtpmail-smtp-user "gsotirch@gmail.com"))

(use-package auth-source-1password
  :demand t
  :custom
  (auth-source-1password-construct-secret-reference
   (lambda (_backend _type host _user _port)
     (when (equal host "smtp.gmail.com")
       "Private/Google Emacs app password/token")))
  :config (auth-source-1password-enable))

(use-package debbugs
  :preface
  (defun patch/debbugs-newest-bug-known-p (&rest _)
    "Return non-nil if the newest bug number is known.
An interrupted request leaves it nil in the cache for a second."
    (car (debbugs-newest-bugs 1)))
  :custom (debbugs-gnu-mail-backend 'rmail)
  :config
  (advice-add 'debbugs-gnu-proper-bug-number :before-while #'patch/debbugs-newest-bug-known-p))

(use-package ghostel
  :bind
  (("C-x m" . ghostel)
   :map ghostel-semi-char-mode-map
   ("C-s"  . consult-line)
   ("C-k"  . my/ghostel-send-C-k-and-kill)
   ("M-v"  . ghostel-yank)
   ;; I'm used to go up/down the shell history with M-n/p from eshell
   ;; Simulate this behavior in ghostel by sending C-p and C-n
   ("M-p" . (lambda () (interactive) (ghostel-send-key "p" "ctrl")))
   ("M-n" . (lambda () (interactive) (ghostel-send-key "n" "ctrl")))
   :map project-prefix-map
   ("m" . ghostel-project)
   ("M" . ghostel-project-list-buffers))
  :hook (ghostel-mode . mode-line-invisible-mode)
  :custom
  (ghostel-line-spacing fixed-pitch-line-spacing)
  :config
  (defun my/ghostel-send-C-k-and-kill ()
    "Send `C-k' to ghostel.
Like normal Emacs `C-k'.  Kill to end of line and put content in kill-ring."
    (interactive)
    (kill-ring-save (point) (line-end-position))
    (ghostel-send-key "k" "ctrl"))

  (add-to-list 'project-switch-commands '(ghostel-project "Ghostel") t)
  (add-to-list 'project-switch-commands '(ghostel-project-list-buffers "Ghostel buffers") t)
  (add-to-list 'ghostel-eval-cmds '("magit-status-setup-buffer" magit-status-setup-buffer)))

;; Not the README's `:after (ghostel consult)': that also defers `:bind', so
;; the first `ghostel' call would bypass the remap below.
(use-package consult-ghostel
  :hook (ghostel-mode . consult-ghostel-mode)
  :bind
  (([remap ghostel] . consult-ghostel)
   :map project-prefix-map
   ([remap ghostel-project] . consult-ghostel-project)
   :map ghostel-semi-char-mode-map
   ("C-c h" . consult-ghostel-history)))

(use-package evil-ghostel
  :after (ghostel evil)
  :hook (ghostel-mode . evil-ghostel-mode)
  :config
  ;; Send the readline equivalents of my line-editing keys, and paste the
  ;; Emacs kill ring instead of readline's
  (let ((send-kill-word (lambda () (interactive) (ghostel-send-key "d" "alt"))))
    (evil-define-key 'insert evil-ghostel-mode-map
      (kbd "C-y") #'ghostel-yank
      (kbd "M-<backspace>") (lambda () (interactive) (ghostel-send-key "u" "ctrl"))
      (kbd "M-<delete>") #'my/ghostel-send-C-k-and-kill
      (kbd "A-<backspace>") (lambda () (interactive) (ghostel-send-key "backspace" "alt"))
      (kbd "A-<delete>") send-kill-word
      (kbd "A-<kp-delete>") send-kill-word)))

(use-package buffer-terminator
  :custom
  (buffer-terminator-inactivity-timeout (* 30 60))
  (buffer-terminator-interval (* 10 60))
  :init (buffer-terminator-mode 1)
  :config (push '(keep-buffer-major-modes . dired-mode) buffer-terminator-rules-alist))

(use-package pdf-tools
  :commands (pdf-loader-install)
  :mode ("\\.pdf\\'" . pdf-view-mode)
  :bind (:map special-mode-map ([remap quit-window] . nil))
  :custom
  (pdf-view-use-scaling t)
  (pdf-view-use-imagemagick t)
  :preface
  (defun my/maybe-toggle-pdf-midnight-view ()
    (setq pdf-view-midnight-colors `(,(face-foreground 'default) . ,(face-background 'default)))
    (if (< (string-to-number (substring (face-background 'default) 1) 16) #x333333)
        (pdf-view-midnight-minor-mode 1)
      (pdf-view-midnight-minor-mode -1)))
  (defun my/pdf-view-mode-hook ()
    (mode-line-invisible-mode 1)
    (pdf-view-fit-width-to-window)
    (tooltip-mode -1)
    (my/maybe-toggle-pdf-midnight-view)
    (add-hook 'after-load-theme-hook #'my/maybe-toggle-pdf-midnight-view nil t))
  (add-hook 'pdf-view-mode-hook #'my/pdf-view-mode-hook)
  ;; TODO: Drop once https://github.com/vedang/pdf-tools/pull/338 (fixing
  ;; https://github.com/vedang/pdf-tools/issues/340) is released.
  (defun patch/pdf-view-new-window-in-its-window (new-window-function winprops)
    "Call NEW-WINDOW-FUNCTION on WINPROPS with their window selected.
It stores the overlay it makes for that window into the selected
window's WINPROPS instead, so after `split-window-right' each of the
two windows draws the pages the other one scrolls to."
    (if (window-live-p (car winprops))
        (with-selected-window (car winprops)
          (funcall new-window-function winprops))
      (funcall new-window-function winprops)))
  :config
  (advice-add 'pdf-view-new-window-function :around
              #'patch/pdf-view-new-window-in-its-window)
  (pdf-loader-install)
  (add-to-list 'revert-without-query ".pdf"))

(use-package saveplace-pdf-view
  :after (:any doc-view pdf-tools)
  :demand t)

(use-package csv-mode
  :custom (csv-comment-start "##")
  :preface
  (defun my/csv-mode-hook ()
    (csv-header-line)
    (csv-align-mode 1)
    (hl-line-mode 1)
    (visual-line-mode -1))
  (add-hook 'csv-mode-hook #'my/csv-mode-hook))

(use-package markdown-ts-mode
  :ensure nil
  :no-require t
  :mode ("\\.md\\'" "\\.markdown\\'")
  :init (add-to-list 'major-mode-remap-alist '(markdown-mode . markdown-ts-mode))
  :custom
  (markdown-ts-inline-images t)
  (markdown-ts-image-max-width 450)
  (markdown-ts-unordered-list-marker '(("• " . "- ") ("⚬ " . "- ") ("∙ " . "- ")))
  :preface
  (defvar my/markdown-list-indent-width 2)
  (defun my/markdown-ts-mode-hook ()
    (my/set-local-indent-width my/markdown-list-indent-width)
    (setq-local fill-column 72)
    ;; Drop `#' and `*': `visual-wrap-prefix-mode' reserves a `min-width' for
    ;; whatever matches here, padding markup `markdown-ts-hide-markup' hid.
    (setq-local adaptive-fill-regexp "[-–!|%;>·•‣⁃◦ \t]*")
    ;; `markdown-ts-mode' leaves these at their `text-mode' values, so filling
    ;; glues an ATX heading onto the paragraph that follows it.
    (setq-local paragraph-start (concat paragraph-start "\\|[ \t]*#+ ")
                paragraph-separate (concat paragraph-separate "\\|[ \t]*#+ ")))
  (defun my/markdown-ts-view-mode-hook ()
    (my/markdown-ts-mode-hook)
    (variable-pitch-mode 1)
    (add-hook
     'change-major-mode-hook
     (lambda () (setq buffer-read-only (and buffer-file-name
                                            (not (file-writable-p buffer-file-name))))) nil t))
  (add-hook 'markdown-ts-mode-hook #'my/markdown-ts-mode-hook)
  (add-hook 'markdown-ts-view-mode-hook #'my/markdown-ts-view-mode-hook)
  (defun my/markdown-ts-flyspell-verify ()
    "Return nil for words inside `$...$' or `$$...$$' math."
    (not (memq 'markdown-ts-latex
               (ensure-list (get-text-property (1- (point)) 'face)))))
  (dolist (mode '(markdown-ts-mode markdown-ts-view-mode))
    (put mode 'flyspell-mode-predicate #'my/markdown-ts-flyspell-verify))
  (defun patch/markdown-ts--list-item-paragraph (pos)
    "Return the paragraph node of a list item containing POS, or nil.
Items inside block quotes are left to `markdown-ts-mode'."
    (and-let* ((item (treesit-parent-until (treesit-node-at pos 'markdown)
                                           "\\`list_item\\'"))
               ;; `treesit-node-at' may return a node merely ending at POS.
               ((< pos (treesit-node-end item)))
               ;; Filling there needs the `> ' prefixes of the quote.
               ((not (treesit-parent-until item "\\`block_quote\\'")))
               (block (seq-find
                       (lambda (child)
                         (and (> (treesit-node-end child) pos)
                              (not (string-match-p
                                    "marker\\|block_continuation"
                                    (treesit-node-type child)))))
                       (treesit-node-children item t)))
               ((equal (treesit-node-type block) "paragraph")))
      block))
  (defun patch/markdown-ts--list-item-paragraph-boundary (direction)
    "Return the list item paragraph boundary in DIRECTION from point, or nil.
That is the line after the paragraph if DIRECTION is positive, else the
paragraph's first line.  Blank space in DIRECTION is skipped to reach the
paragraph, whose node also spans the indentation or blank lines before
whatever follows it."
    (let ((forward (> direction 0)))
      (and-let* ((origin (point))
                 (pos (save-excursion
                        (if forward
                            (progn (skip-chars-forward " \t\n") (point))
                          (skip-chars-backward " \t\n")
                          (max (point-min) (1- (point))))))
                 (paragraph (patch/markdown-ts--list-item-paragraph pos))
                 (boundary (save-excursion
                             (if forward
                                 (progn (goto-char (treesit-node-end paragraph))
                                        (skip-chars-backward " \t\n" origin)
                                        (line-beginning-position 2))
                               (goto-char (treesit-node-start paragraph))
                               (line-beginning-position))))
                 ((if forward (> boundary origin) (< boundary origin))))
        boundary)))
  (defun patch/markdown-ts-fill-forward-by-item-paragraph (forward-paragraph arg)
    "Call FORWARD-PARAGRAPH with ARG, moving by paragraph within list items.
Moving over whole list item nodes skipped nested items and paragraphs
after an item's first, so `fill-region' left those unfilled, and joined
the line following an item onto it."
    (let ((direction (if (< arg 0) -1 1)))
      (cl-loop repeat (abs arg)
               for origin = (point)
               for boundary = (patch/markdown-ts--list-item-paragraph-boundary
                               direction)
               sum (if boundary
                       (progn (goto-char boundary) 0)
                     (let ((remaining (funcall forward-paragraph direction)))
                       ;; It may claim a move it did not make (bug#81712).
                       (if (or (< direction 0) (> (point) origin))
                           remaining
                         (forward-paragraph direction)))))))
  :config
  (face-spec-set 'markdown-ts-latex '((t (:foreground unspecified))) 'face-override-spec)
  (face-spec-set 'markdown-ts-html-block '((t (:background unspecified))) 'face-override-spec)
  ;; TODO: Report upstream; `markdown-ts--fill-forward-paragraph' is private.
  (advice-add 'markdown-ts--fill-forward-paragraph :around
              #'patch/markdown-ts-fill-forward-by-item-paragraph))

(use-package markdown-ts-appear
  :hook (markdown-ts-mode markdown-ts-view-mode)
  :defines markdown-ts-hide-markup
  :custom
  (markdown-ts-appear-enable-math-preview (and (executable-find "node") t))
  (markdown-ts-appear-image-icon "▧")
  (markdown-ts-appear-link-icon "↗")
  (markdown-ts-appear-code-fence-style 'raw)
  (markdown-ts-appear-mathjax-macros my/mathjax-preamble)
  :custom-face
  (markdown-ts-appear-block-quote-marker ((t :inherit (fixed-pitch font-lock-comment-face))))
  :preface
  (defun my/tex-definitions (file)
    "Return the top-level macro definitions in TeX FILE."
    (let ((case-fold-search nil)
          (depth 0)
          definition-lines
          definitions)
      (dolist (line (with-temp-buffer
                      (insert-file-contents file)
                      (split-string (buffer-string) "\n")))
        (when (or definition-lines
                  (and (zerop depth)
                       (string-match-p
                        "\\`\\\\\\(?:def\\|let\\|\\(?:re\\)?newcommand\\|providecommand\\|DeclareMathOperator\\)\\b"
                        line)))
          (push line definition-lines))
        (let ((braces (replace-regexp-in-string "\\\\[{}%]\\|%.*\\|[^{}]" "" line)))
          (cl-incf depth (- (cl-count ?{ braces) (cl-count ?} braces))))
        (when (and definition-lines (zerop depth))
          (push (string-join (nreverse definition-lines) "\n") definitions)
          (setq definition-lines nil)))
      (string-join (nreverse definitions) "\n")))
  (defconst my/mathjax-preamble
    (concat
     ;; Of the \usepackage line, MathJax autoloads all but mathtools and lacks
     ;; bm, bbm and mleftright.  Its \newcommand redefines silently, so it
     ;; differs from \providecommand only for macros MathJax already has.
     "\\require{mathtools}\\let\\providecommand\\newcommand\n"
     (my/tex-definitions math-commands-file))
    "The macro definitions of `math-commands-file', for MathJax.")
  (defun patch/markdown-ts-appear-mathjax-keep-delimiters (function &rest arguments)
    "Call FUNCTION with ARGUMENTS, leaving math delimiters to the preview."
    (let ((markdown-ts-hide-markup
           (and markdown-ts-hide-markup
                (not (bound-and-true-p markdown-ts-appear-mathjax-mode)))))
      (apply function arguments)))
  :config
  ;; TODO: Report upstream; `markdown-ts--fontify-latex-block' is private.
  (advice-add 'markdown-ts--fontify-latex-block :around
              #'patch/markdown-ts-appear-mathjax-keep-delimiters)
  ;; Measuring windows on other frames selects them, which makes the minibuffer jump.
  ;; TODO: Report upstream; tables do not rewrap while a prompt is open.
  (advice-add 'markdown-ts-appear-table--refresh-windows :before-until
              #'active-minibuffer-window))

(use-package mathjax :defer t)

;; Programming

(use-package my-devcontainer
  :after my-keybindings
  :ensure nil
  :load-path "site-lisp/"
  :demand t  ;; `eglot-server-programs' and the mypy hook call into it
  :hook (compilation-mode . my-devcontainer-setup-compilation-buffer)
  :bind
  (nil
   :map my/personal-map
   ("cr" . my-devcontainer-refresh)
   ("ct" . my-devcontainer-terminal)))

(use-package visual-wrap
  :ensure nil
  :no-require t
  :functions (visual-wrap--remove-properties
              visual-wrap--display-property-safe-p
              visual-wrap--apply-to-line)
  :preface
  ;; TODO: Remove once bug#82120 is fixed in a release.
  ;; https://debbugs.gnu.org/82120
  (defun patch/visual-wrap-prefix-function (beg end)
    "Indent the region between BEG and END with visual filling.
Same as `visual-wrap-prefix-function', but the loop skipping unsafe
`display' properties stops at `point-max'.  Without that, a `display'
property running past the end of a narrowed buffer (a fold ellipsis
under `count-screen-lines', for one) loops forever (bug#82120)."
    (goto-char end)
    (unless (bolp) (forward-line 1))
    (setq end (point))
    (goto-char beg)
    (forward-line 0)
    (setq beg (point))
    (visual-wrap--remove-properties beg end)
    (while (< (point) end)
      (if (visual-wrap--display-property-safe-p
           (get-char-property (pos-eol) 'display))
          (progn
            (visual-wrap--apply-to-line)
            (forward-line))
        (goto-char (next-single-char-property-change (pos-eol) 'display))
        (while (and (< (point) (point-max))
                    (not (visual-wrap--display-property-safe-p
                          (get-char-property (point) 'display))))
          (goto-char (next-single-char-property-change (point) 'display)))
        (unless (bolp) (forward-line 1))))
    `(jit-lock-bounds ,beg . ,end))
  :custom
  (global-visual-wrap-prefix-mode t)
  (visual-wrap-extra-indent standard-indent)
  :config
  (advice-add 'visual-wrap-prefix-function :override
              #'patch/visual-wrap-prefix-function))

(use-package hideshow
  :ensure nil
  :no-require t
  :defines hs-allow-nesting
  :hook ((prog-mode toml-ts-mode) . hs-minor-mode)
  :init (setq hs-allow-nesting t))

(use-package outline
  :ensure nil
  :no-require t
  :custom (outline-blank-line t)
  :preface
  (defun patch/outline-toggle-children-advice (_orig-fun &rest _args)
    "Fix `outline-toggle-children` for multi-line headings."
    (save-excursion
      (outline-back-to-heading)
      (let ((end (save-excursion (outline-end-of-heading) (point))))
        (if (not (outline-invisible-p end))
            (outline-hide-subtree)
          (outline-show-children)
          (outline-show-entry)))))
  :config
  (advice-add 'outline-toggle-children :around #'patch/outline-toggle-children-advice))

(use-package outline-indent)

(use-package treesit-fold
  :custom-face (treesit-fold-replacement-face ((t :inherit my/fold-ellipsis-face)))
  :hook (after-init . global-treesit-fold-mode)
  :config
  (setq treesit-fold-range-alist
        (assq-delete-all 'markdown-ts-mode treesit-fold-range-alist)))

(use-package kirigami
  :custom (kirigami-preserve-visual-position t)
  :commands (kirigami-open-fold
             kirigami-open-fold-rec
             kirigami-close-fold
             kirigami-toggle-fold
             kirigami-open-folds
             kirigami-close-folds)
  :defines hs-allow-nesting
  :preface
  (defun patch/kirigami-hs-open-rec ()
    "Open the hideshow block at point and every block nested inside it.
`kirigami' leaves `:open-rec' unimplemented for hideshow.  With
`hs-allow-nesting' on, `hs-show-block' keeps the nested blocks hidden."
    (let ((hs-allow-nesting nil))
      (kirigami--call-preserve-column 'hs-show-block)))
  :config
  (plist-put (cdr (assoc '(hs-minor-mode) kirigami-fold-list))
             :open-rec #'patch/kirigami-hs-open-rec))

(use-package my-fold-level
  :ensure nil
  :load-path "site-lisp/"
  :commands (my/fold-level-decrease
             my/fold-level-increase
             my/fold-level-close-all
             my/fold-level-open-all
             my/fold-level-toggle-recursive
             my/fold-level-close-recursive
             my/fold-level-reveal-line))

(use-package my-fold-ellipsis
  :ensure nil
  :load-path "site-lisp/"
  :hook after-init)

(use-package my-wrap-marks
  :ensure nil
  :load-path "site-lisp/"
  :commands my-pilcrow-mode
  :hook (;; TODO: List the prose modes to opt into pilcrows.
         ;; (() . my-pilcrow-mode)
         ((prog-mode yaml-ts-mode toml-ts-mode nxml-mode sgml-mode)
          . my-wrap-ellipsis-mode)))

(use-package electric-pair
  :ensure nil
  :no-require t
  :hook (prog-mode text-mode)
  :preface
  (defun my/electric-pair-inhibit (char)
    "Inhibit pairing CHAR directly before a word; else use the default."
    (or (eq (char-syntax (following-char)) ?w)
        (electric-pair-default-inhibit char)))
  (defun my/electric-pair-skip-math-closer ()
    "Turn \\(...\\)|\\) and \\[...\\]|\\] into \\(...\\)| and \\[...\\]|."
    (when (and (memq last-command-event '(?\) ?\]))
               (eq (char-before (1- (point))) ?\\)
               (looking-at-p (regexp-quote (string ?\\ last-command-event))))
      (delete-char 2)))
  :custom
  (electric-pair-skip-whitespace nil)
  (electric-pair-inhibit-predicate #'my/electric-pair-inhibit))

(use-package rainbow-mode)

(use-package rainbow-delimiters
  :hook (prog-mode minibuffer-setup))

(use-package indent-bars
  :preface
  (defun my/indent-bars-maybe-enable ()
    (unless (string-prefix-p " " (buffer-name))
      (indent-bars-mode 1)))
  (defun patch/indent-bars-fill-whitespace-prefix ()
    "Let `adaptive-fill-first-line-regexp' also accept whitespace-only prefixes.
Modes that replace it, such as those of cc-mode and c-ts-common, make
`visual-wrap-prefix-mode' merge a `min-width' spec into the bars'
display property, which `add-display-text-property' corrupts on
refontification (see visual-wrap-display-spec in docs/CONTRIBUTIONS.org)."
    (let ((regexp adaptive-fill-first-line-regexp))
      (unless (and regexp (string-match-p regexp " "))
        (setq-local adaptive-fill-first-line-regexp
                    (concat "\\`[ \t]*\\'" (and regexp (concat "\\|" regexp)))))))
  :hook (((prog-mode yaml-ts-mode) . my/indent-bars-maybe-enable)
         (indent-bars-mode . patch/indent-bars-fill-whitespace-prefix))
  :custom
  (indent-bars-pattern ".")
  (indent-bars-width-frac 0.1)
  (indent-bars-display-on-blank-lines 'least)
  (indent-bars-no-descend-lists t)  ; no extra bars in contd. func. args
  (indent-bars-treesit-support t)
  ;; Node types around point whose bars keep the in-scope style; all other bars
  ;; use the dimmer `indent-bars-ts-color'.
  (indent-bars-treesit-scope
   '((bash function_definition)
     (c function_definition struct_specifier enum_specifier)
     (cmake function_def macro_def)
     (cpp function_definition class_specifier struct_specifier enum_specifier)
     (json pair)
     (python function_definition class_definition)
     (yaml block_mapping_pair)))
  ;; Node types inside which bars go at most one level deeper than the line
  ;; opening the node.
  (indent-bars-treesit-wrap
   '((c argument_list parameter_list initializer_list)
     (cmake argument_list)
     (cpp argument_list parameter_list initializer_list
          template_argument_list template_parameter_list)
     (python argument_list parameters list tuple set dictionary subscript
             list_comprehension set_comprehension dictionary_comprehension
             generator_expression parenthesized_expression)))
  ;; Root node types whose blank lines get no bars, separating top-level forms.
  (indent-bars-treesit-ignore-blank-lines-types
   '("document" "module" "program" "source_file" "stream" "translation_unit"))
  (indent-bars-no-stipple-char ?·)
  (indent-bars-color '(highlight :face default :blend 0.2))
  (indent-bars-zigzag nil)
  (indent-bars-color-by-depth nil)
  (indent-bars-highlight-current-depth nil))

(use-package simple
  :ensure nil
  :no-require t
  :hook ((text-mode compilation-mode) . visual-line-mode))

(use-package flymake
  :ensure nil
  :no-require t
  :after (my-keybindings modus-themes)
  :hook (prog-mode nxml-mode)
  :bind (:map my/personal-map ("M-f" . flymake-show-buffer-diagnostics))
  :custom
  (flymake-no-changes-timeout 1)
  (flymake-mode-line-format '(" " flymake-mode-line-counters))
  (flymake-show-diagnostics-at-end-of-line 'short)
  (flymake-indicator-type 'margins)
  (flymake-autoresize-margins nil)  ; width is my/margin's job
  (flymake-margin-indicators-string
   '((note "•" flymake-note-echo)  ; ●
     (warning "▲" flymake-warning-echo)
     (error "◼" flymake-error-echo)))
  :preface
  (defun my/customize-flymake ()
    (when-let* (((facep 'flymake-end-of-line-diagnostics-face))
                (fg-dim (my/theme-color 'fg-dim)))
      ;; Anything altering the line height (a box, a smaller or
      ;; proportional font) makes every redisplay measure lines
      ;; instead of counting them, which lags scrolling badly.
      (set-face-attribute 'flymake-end-of-line-diagnostics-face nil
                          :foreground fg-dim
                          :box '(:line-width (4 . -1) :style flat-button)
                          :height 'unspecified
                          :italic t
                          :inherit 'unspecified)
      (pcase-dolist (`(,face ,fg-color ,bg-color)
                     '((flymake-eol-information-face blue-faint   bg-blue-nuanced)
                       (flymake-note-echo-at-eol     cyan-faint   bg-cyan-nuanced)
                       (flymake-warning-echo-at-eol  yellow-faint bg-yellow-nuanced)
                       (flymake-error-echo-at-eol    red-faint    bg-red-nuanced)))
        (when-let* (((facep face))
                    (fg (my/theme-color fg-color))
                    (bg (my/theme-color bg-color)))
          (set-face-attribute face nil
                              :extend t
                              :underline nil
                              :inherit 'flymake-end-of-line-diagnostics-face
                              :foreground fg
                              :background bg)))))
  :config
  (my/customize-flymake)  ; set the faces now, not only on theme reload
  (add-hook 'after-load-theme-hook #'my/customize-flymake))

(use-package flyspell
  :ensure nil
  :no-require t
  :defines (ispell-current-personal-dictionary flyspell-mode-map)
  :bind
  (([remap ispell-word] . flyspell-correct-word-before-point)
   :map evil-normal-state-map
   ("zg" . my/flyspell-learn-word)
   ("zw" . my/flyspell-unlearn-word)
   ("zug" . my/flyspell-unlearn-word)
   :map flyspell-mode-map
   :filter prefix-arg
   ([remap ispell-word] . flyspell-auto-correct-word))
  :custom (flyspell-delay-use-timer t)
  :preface
  (defun my/flyspell-learn-word ()
    "Add the word at point to the personal dictionary, as Vim's zg does."
    (interactive)
    (ispell-accept-buffer-local-defs)
    (pcase-let ((`(,word ,start ,_) (save-excursion (ispell-get-word nil))))
      (ispell-send-string (concat "*" word "\n#\n"))
      (flyspell-unhighlight-at start)))
  (defun my/flyspell-unlearn-word ()
    "Remove the word at point from the personal dictionary, as Vim's zug does.
Aspell has no command to drop a saved word, so edit its file instead;
kill Aspell first so that it cannot save the word back."
    (interactive)
    (ispell-kill-ispell t)
    (let ((word (car (save-excursion (ispell-get-word nil))))
          (case-fold-search nil))
      (with-temp-file ispell-current-personal-dictionary
        (insert-file-contents ispell-current-personal-dictionary)
        (flush-lines (concat "^" (regexp-quote word) "$"))))
    (flyspell-word))
  :init
  (add-hook 'text-mode-hook #'flyspell-mode)
  (add-hook 'prog-mode-hook #'flyspell-prog-mode)
  :config
  (require 'ispell)
  (keymap-unset flyspell-mode-map "C-." t))

(use-package ispell
  :ensure nil
  :no-require t
  :custom
  (ispell-silently-savep t)
  (ispell-program-name "aspell")
  (ispell-extra-args '("--ignore-case"))
  (ispell-local-dictionary-alist
   '(("en_US" "[[:alpha:]]" "[^[:alpha:]]" "[']" nil ("-d" "en_US") nil utf-8)))
  (ispell-personal-dictionary "~/.aspell.en.pws")
  (ispell-dictionary "en_US")
  (ispell-local-dictionary "en_US"))


;; Programming

(use-package compile
  :ensure nil
  :no-require
  :custom (compilation-scroll-output 'first-error))

(use-package eglot
  :after my-keybindings
  :ensure nil
  :no-require t
  :hook ((python-base-mode sh-base-mode c-ts-base-mode LaTeX-mode nxml-mode sysml-base-mode
                           yaml-ts-mode)
         . my/eglot-ensure-file-buffer)
  :bind (:map my/personal-map ("er" . eglot-rename))
  :custom
  (eglot-autoshutdown t)
  (eglot-sync-connect nil)
  (eglot-max-file-watches 5000)
  ;; A header reached by `M-.' from a TU stays with that TU's server, rather
  ;; than getting a server of its own per directory it happens to live in.
  (eglot-extend-to-xref t)
  (eglot-prefer-plaintext t)
  (eglot-send-changes-idle-time 1)
  (eglot-events-buffer-config '(:size 0 :format full))
  (eglot-ignored-server-capabilities
   '(:codeLensProvider
     ;; :codeActionProvider
     ;; :colorProvider
     :foldingRangeProvider
     :executeCommandProvider
     :documentOnTypeFormattingProvider))
  :preface
  (defun my/eglot-ensure-file-buffer ()
    "Only run `eglot-ensure' in a buffer visiting a file."
    (when buffer-file-name
      (eglot-ensure)))
  (defun my/eglot-lemminx-contact (_interactive)
    "Return the LemMinX of the buffer's host, else start the local one.
The local LemMinX gets a Tramp buffer's text over LSP, but looks up the
files it reads itself, such as relative schemas, on the local disk."
    (if (executable-find "lemminx" t)
        '("lemminx")
      `(eglot-lsp-server
        :process
        ,(lambda ()
           (let ((default-directory temporary-file-directory))
             (make-process
              :name "lemminx"
              :command '("lemminx")
              :connection-type 'pipe
              :coding 'utf-8-emacs-unix
              :noquery t
              :stderr (get-buffer-create "*lemminx stderr*")))))))
  (defun my/eglot-mode-hook ()
    (add-hook 'flymake-diagnostic-functions #'eglot-flymake-backend nil t)
    (when flymake-mode (flymake-start)))
  (add-hook 'eglot-managed-mode-hook #'my/eglot-mode-hook)
  (defun my/eglot-keep-c-library-fontification ()
    "Stop clangd's semantic tokens recolouring namespaces and/or library symbols."
    (when (derived-mode-p 'c-ts-base-mode)
      (setq-local
       ;; eglot-semantic-token-types (remove "namespace" eglot-semantic-token-types)
       eglot-semantic-token-modifiers (remove "defaultLibrary" eglot-semantic-token-modifiers))))
  (add-hook 'eglot-managed-mode-hook #'my/eglot-keep-c-library-fontification)
  (defun my/eglot-require-completion-prefix (fn &rest args)
    "Suppress the advised Capf's result when nothing precedes point."
    (let ((res (apply fn args)))
      (unless (and (consp res)
                   (integer-or-marker-p (car res))
                   (<= (point) (car res)))
        res)))
  (defun patch/eglot-tolerate-watch-limit (fn &rest args)
    "Degrade to fewer file watches instead of failing the server's request."
    (condition-case err (apply fn args)
      (jsonrpc-error (eglot--warn "Capability registration degraded: %S" err))))
  (defun my/eglot-workspace-configuration (_server)
    "Return the settings of the servers of `default-directory'."
    `(;; LemMinX reads its settings from the `xml' section, both from
      ;; `initializationOptions' and from `workspace/didChangeConfiguration';
      ;; Eglot sends the latter on connect with exactly this shape.
      :xml (:useCache t
                      :downloadExternalResources (:enabled t)
                      :validation (:noGrammar "ignore")
                      :format (:enabled t
                                        :maxLineWidth 100
                                        :splitAttributes "preserve"
                                        :preserveAttributeLineBreaks t))
      ,@(when-let* ((paths (my-devcontainer-python-extra-paths)))
          `(:python (:analysis (:extraPaths ,(vconcat paths)))))))
  :init
  (setq eglot-stay-out-of '(flymake))
  ;; pyright asks to watch every directory on its search path (venv, system
  ;; dist-packages, colcon overlay), ~6000 watches per server against the
  ;; `eglot-max-file-watches' shared by all of them.
  (setq eglot-watch-files-outside-project-root nil)
  (setq-default eglot-workspace-configuration #'my/eglot-workspace-configuration)
  :config
  (advice-add 'eglot--connect :around #'my/prevent-in-home-dir-advice)
  (advice-add 'eglot-completion-at-point :around #'my/eglot-require-completion-prefix)
  (advice-add 'eglot-register-capability :around #'patch/eglot-tolerate-watch-limit)
  (defun my/eglot-if-capable (capability command &optional fallback)
    "Return a key binding to COMMAND while the server has CAPABILITY.
Otherwise the key runs FALLBACK, or with no FALLBACK the binding of the
keymaps below."
    `(menu-item "" ,command
                :filter ,(lambda (command)
                           (if (eglot-server-capable capability) command fallback))))
  (evil-define-key 'normal eglot-mode-map
    ;; Not the default `evil-goto-definition': its imenu step matches by
    ;; name alone, so it can jump to a same-named element of the buffer.
    "gd" (my/eglot-if-capable :declarationProvider #'eglot-find-declaration
                              #'xref-find-definitions)
    "gD" (my/eglot-if-capable :typeDefinitionProvider #'eglot-find-typeDefinition)
    "gi" (my/eglot-if-capable :implementationProvider #'eglot-find-implementation))
  (with-eval-after-load 'evil
    (dolist (command '(eglot-find-declaration
                       eglot-find-typeDefinition
                       eglot-find-implementation))
      (evil-set-command-property command :jump t)))
  (add-to-list 'eglot-server-programs
               `(python-base-mode
                 . ,(my-devcontainer-eglot-server "pyright-langserver" "--stdio")))
  (add-to-list 'eglot-server-programs
               `((c++-ts-mode c-ts-mode c++-mode c-mode)
                 . ,(my-devcontainer-clangd-server
                     "--clang-tidy"
                     "--header-insertion=never"
                     "--background-index"
                     "--completion-style=detailed"
                     "--query-driver=/usr/bin/*,**/.pixi/envs/**/bin/*")))
  (add-to-list 'eglot-server-programs
               '((nxml-mode :language-id "xml") . my/eglot-lemminx-contact)))

(use-package apheleia
  :defer 1
  :preface
  (defun my/apheleia-format-after-save (&rest _)
    (apheleia-format-after-save))
  (defun my/apheleia-busy-p ()
    "Return non-nil while an Apheleia formatter runs in this buffer.
Pending sentinels run first: between one formatter of a chain exiting
and its sentinel starting the next, no process is live, yet a new run
would be interrupted by that next formatter."
    (accept-process-output nil 0)
    (process-live-p apheleia--current-process))
  (defun my/apheleia-format-or (fallback &rest args)
    "Format the buffer with Apheleia if a formatter is configured for it.
Otherwise call FALLBACK (the command normally on \\[fill-paragraph])
interactively with ARGS.  Used to overload \\[fill-paragraph]."
    (if-let* ((formatters (and (fboundp 'apheleia--get-formatters)
                               (apheleia--get-formatters))))
        (apheleia-format-buffer formatters)
      (apply #'funcall-interactively fallback args)))
  (defun my/apheleia-format-or-fill-paragraph (&optional justify region)
    "Apheleia-format the buffer, else fall back to `fill-paragraph'.
In code buffers an active region is re-indented instead, unless it lies
inside a comment."
    (interactive (progn (barf-if-buffer-read-only)
                        (list (if current-prefix-arg 'full) t)))
    (if (and region (use-region-p)
             (not (derived-mode-p 'text-mode))
             (not (nth 4 (syntax-ppss))))
        (indent-region (region-beginning) (region-end))
      (my/apheleia-format-or #'fill-paragraph justify region)))
  (defun my/apheleia-format-or-prog-fill (&optional arg)
    "Apheleia-format the buffer, else fall back to `prog-fill-reindent-defun'."
    (interactive "P")
    (my/apheleia-format-or #'prog-fill-reindent-defun arg))
  (defun patch/apheleia-apply-rcs-patch (apply content-buffer patch-buffer)
    "APPLY PATCH-BUFFER to a copy of CONTENT-BUFFER, then copy back the changes.
APPLY replaces each changed line whole, collapsing onto its start the
folds, markers and overlays that end inside it; `replace-region-contents'
changes only the characters that differ."
    (with-temp-buffer
      (insert-buffer-substring content-buffer)
      (funcall apply (current-buffer) patch-buffer)
      (let ((patched (current-buffer)))
        (with-current-buffer content-buffer
          (replace-region-contents (point-min) (point-max) patched)))))
  :bind (([remap fill-paragraph] . my/apheleia-format-or-fill-paragraph)
         ([remap prog-fill-reindent-defun] . my/apheleia-format-or-prog-fill))
  :custom (apheleia-skip-functions '(evil-insert-state-p my/apheleia-busy-p))
  :init (advice-add 'save-buffer :after #'my/apheleia-format-after-save)
  :config
  (apheleia-global-mode 1)
  (advice-add 'apheleia--apply-rcs-patch :around #'patch/apheleia-apply-rcs-patch)
  (setf (alist-get 'ruff apheleia-formatters)
        '("ruff" "format" "--stdin-filename" filepath "-"))
  ;; Also sorts imports where the ruff config sets `extend-select = ["I"]'.
  (setf (alist-get 'ruff-check apheleia-formatters)
        '("ruff" "check" "-n" "--fix" "--fix-only" "--stdin-filename" filepath "-"))
  (setf (alist-get 'shfmt apheleia-formatters)
        '("shfmt" "-ln" "bash"
          (apheleia-formatters-indent '("-i" "0") "-i" 'standard-indent)
          "-ci" "-bn" "-sr"))
  (setf (alist-get 'cmake-fmt apheleia-formatters)
        '("format-cmake"))
  (setf (alist-get 'json-fmt apheleia-formatters)
        '("format-json" (apheleia-formatters-indent '("--indent" "0") "--indent")))
  (setf (alist-get 'latexindent apheleia-formatters)
        '("latexindent" "--logfile=/dev/null" "-m" "-rv"))
  (setf (alist-get 'sysml-fmt apheleia-formatters)
        '("sysml" "-" "-convert" "sysml" "-from" "sysml"))
  (setf (alist-get 'kerml-fmt apheleia-formatters)
        '("sysml" "-" "-convert" "kerml" "-from" "kerml"))
  (setf (alist-get 'org-format apheleia-formatters) #'patch/org-format-apheleia)
  ;; Concrete modes, since apheleia prefers its more specific defaults, e.g.
  ;; `python-ts-mode' to black, over an entry for a parent mode.
  (pcase-dolist (`(,mode . ,formatter)
                 '((python-mode . (ruff-check ruff))
                   (python-ts-mode . (ruff-check ruff))
                   (sh-mode . shfmt)
                   (bash-ts-mode . shfmt)
                   (cmake-ts-mode . cmake-fmt)
                   (json-ts-mode . json-fmt)
                   (sysml-mode . sysml-fmt)
                   (kerml-mode . kerml-fmt)
                   (org-mode . org-format)))
    (setf (alist-get mode apheleia-mode-alist) formatter)))

(use-package prog-mode
  :ensure nil
  :no-require t
  :hook (after-init . which-function-mode)
  :preface
  (defun my/prog-mode-hook ()
    (setq show-trailing-whitespace t)
    ;; (modify-syntax-entry ?- "w")
    (modify-syntax-entry ?_ "w"))
  (add-hook 'prog-mode-hook #'my/prog-mode-hook))


;; Lisp

(use-package emacs-lisp-mode
  :after my-keybindings
  :ensure nil
  :no-require t
  :bind (:map my/personal-map ("(" . check-parens))
  :preface
  (defun my/flymake-compile-with-packages ()
    "Let Flymake compile against installed packages.
Flymake's subprocess gets only the file's own directory on `load-path'
\(`elisp-flymake-byte-compile-load-path'), which stops compilation at the
first `require' of a package."
    (setq-local elisp-flymake-byte-compile-load-path (cons "./" load-path)))
  (add-hook 'emacs-lisp-mode-hook #'my/flymake-compile-with-packages)
  (add-hook 'emacs-lisp-mode-hook (lambda () (my/set-local-indent-width lisp-body-indent))))


;; Vimscript

(use-package vimscript-ts-mode
  :mode ("\\.vim\\'" "/\\.?vimrc\\'")
  :init
  (with-eval-after-load 'treesit
    (add-to-list 'treesit-language-source-alist '(vim "https://github.com/neovim/tree-sitter-vim")))
  :config (treesit-ensure-installed 'vim))


;; Python

(use-package python
  :ensure nil
  :no-require t
  :after treesit
  :custom (python-check-command "ruff check --output-format=concise"))

(use-package flymake-ruff
  :preface
  (defun my/flymake-ruff-load ()
    "Lint with ruff in place of `python-flymake', which would duplicate its reports."
    (remove-hook 'flymake-diagnostic-functions #'python-flymake t)
    (flymake-ruff-load))
  :hook (python-base-mode . my/flymake-ruff-load))

;; Vendored from https://github.com/com4/flymake-mypy 0.3.3 (BSD-2-Clause)
(use-package flymake-mypy
  :ensure nil
  :load-path "site-lisp/"
  :commands (flymake-mypy-enable)
  :preface
  (defun my/flymake-mypy-enable ()
    "Enable the mypy Flymake backend when mypy is available.
In a devcontainer project the container's mypy is run from the top of
the workspace, where no source folder shadows an installed package."
    (when-let* ((mypy (if-let* ((tmp (my-devcontainer-temporary-directory)))
                          (progn
                            (setq-local flymake-mypy-temporary-directory tmp)
                            (setq-local flymake-mypy-directory
                                        (my-devcontainer-workspace))
                            (string-join (my-devcontainer-command
                                          "mypy" "--ignore-missing-imports")
                                         " "))
                        (executable-find "mypy"))))
      (setq-local flymake-mypy-executable mypy)
      (flymake-mypy-enable)))
  :hook (python-base-mode . my/flymake-mypy-enable))

(use-package my-pixi
  :ensure nil
  :load-path "site-lisp/"
  :commands (my-pixi-mode my/pixi-python-setup my/pixi-refresh)
  ;; Depth -90 so the environment is in place before `eglot-ensure' connects.
  :preface (add-hook 'python-base-mode-hook #'my/pixi-python-setup -90))

(use-package conda
  :preface
  (defun my/conda-env-activate-for-buffer ()
    "Activate the env of the current buffer unless it is already active."
    (when (and (derived-mode-p 'python-base-mode)
               (bound-and-true-p conda-project-env-path)
               (not (equal conda-project-env-path
                           (bound-and-true-p conda-env-current-path))))
      (conda-env-activate-for-buffer)))
  (defun my/conda-reconnect-eglot ()
    "Restart the language server so that it sees the new environment."
    (when-let* ((server (and (featurep 'eglot) (eglot-current-server))))
      (eglot-reconnect server)))
  :init
  (add-hook 'find-file-hook #'my/conda-env-activate-for-buffer)
  (add-hook 'conda-postactivate-hook #'my/conda-reconnect-eglot)
  (add-hook 'conda-postdeactivate-hook #'my/conda-reconnect-eglot))


;; C/C++

(use-package c-ts-mode
  :ensure nil
  :no-require t
  :mode (("\\.\\(c\\|h\\)\\'" . c-ts-mode)
         ("\\.\\(cc\\|cpp\\|cxx\\|hh\\|hpp\\|hxx\\|ipp\\|tpp\\)\\'" . c++-ts-mode)))


;; Bash

(use-package sh-script
  :ensure nil
  :no-require t
  ;; :init (add-hook 'sh-base-mode-hook #'flymake-mode-off)
  :mode ("/\\.?\\(bashrc\\|bash_[^.]*\\)\\'" . sh-mode)
  :hook (sh-mode . outline-indent-minor-mode))

(use-package flymake-bashate
  :commands flymake-bashate-setup
  :hook (sh-base-mode . flymake-bashate-setup))

(use-package flymake-shfmt
  :ensure nil
  :load-path "site-lisp/"
  :commands (flymake-shfmt-setup)
  :hook (sh-base-mode . flymake-shfmt-setup))

;; YAML

(use-package yaml-ts-mode
  :ensure nil
  :no-require t
  :mode ("\\.yaml\\'" "\\.yml\\'" "\\.repos\\'")
  :preface
  (defun my/yaml-mode-hook ()
    (setq-local yaml-indent-offset 2)
    (flyspell-mode -1)
    (my/set-local-indent-width yaml-indent-offset))
  (add-hook 'yaml-ts-mode-hook #'my/yaml-mode-hook))


;; JSON

(use-package json-ts-mode
  :ensure nil
  :no-require t
  :defines json-ts-mode-indent-offset
  :mode ("\\.json\\'" "\\.jsonc\\'")
  :init (add-to-list 'major-mode-remap-alist '(json-mode . json-ts-mode))
  :custom (json-ts-mode-indent-offset 2)
  :preface
  (defun my/json-mode-hook ()
    (flyspell-mode -1)
    (my/set-local-indent-width json-ts-mode-indent-offset))
  (add-hook 'json-ts-mode-hook #'my/json-mode-hook))


;; JavaScript

(use-package js
  :ensure nil
  :no-require t
  :init (add-to-list 'major-mode-remap-alist '(js-mode . js-ts-mode)))


;; HTML

(use-package mhtml-ts-mode
  :ensure nil
  :no-require t
  :init (add-to-list 'major-mode-remap-alist '(html-mode . mhtml-ts-mode)))


;; CMake

(use-package cmake-ts-mode
  :ensure nil
  :no-require t
  :mode ("\\(?:CMakeLists\\.txt\\|\\.cmake\\)\\'")
  :init (add-hook 'cmake-ts-mode-hook #'flymake-cmake-lint-setup))

;; `flymake-quickdef' (used by the backend below) is already pulled in as a
;; dependency of `flymake-bashate'.
(use-package flymake-cmake-lint
  :ensure nil
  :load-path "site-lisp/"
  :commands (flymake-cmake-lint-setup))


;; Docker

(use-package dockerfile-ts-mode
  :ensure nil
  :no-require t
  ;; The built-in mode registers its auto-mode-alist entry and font-lock only
  ;; when the grammar is already installed, so declare the mapping ourselves.
  :mode ("\\(?:Dockerfile\\(?:\\..*\\)?\\|\\.[Dd]ockerfile\\)\\'"))


;; Git

(use-package conf-mode
  :ensure nil
  :no-require t
  :mode (("/\\.gitignore\\'" . conf-unix-mode)
         ("/\\.git/info/exclude\\'" . conf-unix-mode))
  :hook (conf-mode . outline-indent-minor-mode))


;; XML

(use-package nxml-mode
  :ensure nil
  :no-require t
  :defines (nxml-child-indent xmltok-start)
  :mode ("\\.xml\\'" "\\.urdf\\'" "\\.xacro\\'" "\\.launch\\'")
  :hook (nxml-mode . outline-indent-minor-mode)
  :custom
  (nxml-child-indent 2)
  ;; Let LemMinX resolve and validate <?xml-model?> schema naming.
  (rng-nxml-auto-validate-flag nil)
  :preface
  (defun my/nxml-mode-hook ()
    (flyspell-mode -1)
    (visual-line-mode -1)
    (setq-local eglot-code-action-indications nil)
    (setq-local nxml-attribute-indent nxml-child-indent)
    (my/set-local-indent-width nxml-child-indent))
  (defun patch/nxml-close-tag-indent (orig pos)
    "Indent a lone tag-closer (`>' or `/>') to the start-tag's column.
ORIG and POS are as for `nxml-compute-indent-in-start-tag'."
    (if (save-excursion (goto-char pos) (looking-at-p "/?>[ \t]*$"))
        (save-excursion (goto-char xmltok-start) (current-indentation))
      (funcall orig pos)))
  :config
  (add-hook 'nxml-mode-hook #'my/nxml-mode-hook)
  (advice-add 'nxml-compute-indent-in-start-tag :around #'patch/nxml-close-tag-indent))


;; SysML

(use-package sysml-mode
  :ensure nil
  :if (package-installed-p 'opensysml)
  :defines sysml-indent-offset
  :preface
  (defun my/sysml-base-mode-hook ()
    (setq-local fill-column 97)
    (my/set-local-indent-width sysml-indent-offset))
  (add-hook 'sysml-base-mode-hook #'my/sysml-base-mode-hook))

(use-package sysml-eglot
  :ensure nil
  :if (package-installed-p 'opensysml)
  :after eglot
  :demand t)

(use-package sysml-diagram
  :ensure nil
  :if (package-installed-p 'opensysml)
  :after sysml-mode
  :bind (:map sysml-base-mode-map ("C-c C-v" . sysml-diagram-show))
  :defines (sysml-base-mode-map visual-wrap-extra-indent)
  :preface
  (defun my/sysml-diagram-mode-hook ()
    (setq-local outline-indent-default-offset 2)
    (my/set-local-indent-width outline-indent-default-offset)
    (setq-local wrap-prefix (make-string visual-wrap-extra-indent ?\s))
    (outline-indent-minor-mode 1))
  (add-hook 'sysml-diagram-mode-hook #'my/sysml-diagram-mode-hook))


;; ROS

(use-package ros-face)

(use-package my-calc-rotation
  :ensure nil
  :load-path "site-lisp/"
  :after calc
  :demand t)


;; LaTeX

(use-package my-latex-preview
  :ensure nil
  :load-path "site-lisp/"
  :demand t)

(use-package auctex
  :ensure nil
  :custom
  (TeX-auto-save t)
  (TeX-parse-self t)
  (TeX-master nil)
  (TeX-command-extra-options "-shell-escape")
  (TeX-view-program-selection '((output-pdf "PDF Tools")))
  (TeX-view-program-list '(("PDF Tools" TeX-pdf-tools-sync-view)))
  (TeX-source-correlate-start-server t)
  (TeX-electric-math '("\\(" . "\\)"))
  (LaTeX-electric-left-right-brace t)  ; also pairs \( \[ \{ and \left( \right)
  (preview-auto-cache-preamble t)
  (preview-image-type 'dvi*)
  (preview-dvi*-command #'preview-dvisvgm-command)
  (preview-dvi*-image-type 'svg)
  (preview-LaTeX-command-replacements '(preview-LaTeX-disable-pdfoutput))
  (preview-default-option-list '("displaymath" "floats" "graphics" "textmath" "footnotes"))
  (preview-preserve-counters t)
  :preface
  (defun my/LaTeX-mode-hook ()
    (outline-minor-mode 1)
    (LaTeX-math-mode 1)
    (turn-on-reftex)
    (add-hook 'text-scale-mode-hook #'my/text-scale-adjust-latex-previews nil t)
    (add-hook 'after-load-theme-hook #'my/delete-latex-preview-overlays nil t)
    (add-hook 'post-self-insert-hook #'my/electric-pair-skip-math-closer nil t)
    (when buffer-file-name (save-current-buffer (preview-buffer))))
  (add-hook 'LaTeX-mode-hook #'my/LaTeX-mode-hook)
  :init
  (add-hook 'TeX-after-compilation-finished-functions-hook #'TeX-revert-document-buffer)
  (advice-add 'preview-create-icon :filter-return #'my/latex-preview-foreground-advice))

(use-package cdlatex
  :defines texmathp-why
  :hook
  ((org-mode . org-cdlatex-mode)
   (markdown-ts-mode . cdlatex-mode))
  :bind
  (nil
   :map cdlatex-mode-map
   ("`" . nil)
   ("C-`" . cdlatex-math-symbol))
  :preface
  (defun my/cdlatex-dollar-skip-closer (cdlatex-dollar &optional arg)
    "Move over the closing dollars that `cdlatex-dollar' would duplicate."
    (let ((closer (and (not (region-active-p)) (cdlatex--texmathp)
                       (car texmathp-why))))
      (if (and (stringp closer) (looking-at-p (regexp-quote closer)))
          (forward-char (length closer))
        (funcall cdlatex-dollar arg))))
  (defun patch/cdlatex-fit-help-window (&rest _)
    "Fit the help window by pixels, as its line count ignores a tall mode line."
    (let ((window-resize-pixelwise t))
      (fit-window-to-buffer)))
  :custom
  (cdlatex-takeover-parenthesis nil)  ; leave ( [ { to electric-pair
  (cdlatex-sub-super-scripts-outside-math-mode nil)  ; keep _ for Markdown emphasis
  (cdlatex-math-modify-prefix (kbd "C-'"))
  :config
  (advice-add 'cdlatex-dollar :around #'my/cdlatex-dollar-skip-closer)
  (advice-add 'cdlatex-turn-on-help :after #'patch/cdlatex-fit-help-window))


;; Org

(use-package org
  :ensure nil
  :no-require t
  :defines (org-mode-map org-cdlatex-mode-map org-src-content-indentation)
  :bind
  (nil
   :map org-mode-map
   ("M-<return>" . org-meta-return)
   :map org-cdlatex-mode-map
   ("`" . nil)
   ("C-`" . cdlatex-math-symbol)
   ("'" . nil)
   ("C-'" . org-cdlatex-math-modify))
  :hook ((org-mode . org-latex-preview-mode)
         (org-babel-after-execute . org-link-preview-refresh))
  :custom
  (org-startup-with-latex-preview t)
  (org-startup-with-inline-images t)
  (org-startup-truncated nil)
  (org-startup-folded 'fold)
  (org-startup-indented t)
  (org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))
  (org-cycle-separator-lines 1)
  (org-image-max-width (/ 2 (+ 1 (sqrt 5))))
  (org-archive-location "org_archive/%s_archive::")
  (org-directory "~/Documents/org")
  (org-agenda-files (list org-directory (expand-file-name "journal" org-directory) "~/Desktop"))
  (org-todo-keywords '((sequence "TODO" "NEXT" "WIP" "WAIT" "|" "DONE" "SKIP" "FAIL")))
  (org-enforce-todo-dependencies t)
  (org-agenda-dim-blocked-tasks t)
  (org-log-done 'time)
  (org-log-into-drawer t)
  (org-tags-column 0)
  (org-catch-invisible-edits 'error)
  (org-hide-emphasis-markers t)
  (org-highlight-latex-and-related '(native script entities))
  (org-use-sub-superscripts '{})
  (org-src-block-faces '(("latex" (:inherit (fixed-pitch default) :extend t))))
  (org-fontify-todo-headline nil)
  (org-fontify-done-headline t)
  (org-export-with-toc nil)
  (org-src-preserve-indentation t)
  (org-confirm-babel-evaluate nil)
  (org-babel-load-languages '((emacs-lisp . t) (shell . t)))
  (org-latex-packages-alist
   (list (with-temp-buffer
           (insert-file-contents math-commands-file)
           (buffer-string))
         '("" "tikz" t)  ; The trailing t also loads TikZ for fragment previews, not just export.
         "\\usetikzlibrary{calc}"))
  (org-special-ctrl-a/e t)
  (org-special-ctrl-k t)
  (org-special-ctrl-o t)
  ;; Load only a few link modules and skip the slow ones (Gnus, EWW, DocView, ...).
  (org-modules '(ol-doi ol-info))  ; ol-bibtex
  :preface
  (defun my/org-close-math-delimiter ()
    "Turn electric-pair's \\(|) and \\[|] into \\(|\\) and \\[|\\]."
    (when (and (memq last-command-event '(?\( ?\[))
               (eq (char-before (1- (point))) ?\\)
               (eq (following-char) (matching-paren last-command-event)))
      (save-excursion (insert ?\\))))
  (defun my/org-mode-hook ()
    (variable-pitch-mode 1)
    (my/set-local-indent-width org-src-content-indentation)
    (setq-local tab-width 8)
    ;; Run after `electric-pair-post-self-insert-function', at depth 50.
    (add-hook 'post-self-insert-hook #'my/org-close-math-delimiter 60 t)
    (add-hook 'post-self-insert-hook #'my/electric-pair-skip-math-closer nil t))
  (add-hook 'org-mode-hook #'my/org-mode-hook)
  (defun patch/org-fold-show-context-empty-lines (&rest _)
    "Show separator lines above headings revealed by `org-fold-show-context'."
    (org-cycle-show-empty-lines t))
  :init
  (when (eq system-type 'darwin)
    (setenv "LIBGS" "/opt/homebrew/lib/libgs.dylib"))
  :config
  ;; Also fontify emphasis inside link descriptions, e.g. [[url][~code~]],
  (org-set-emph-re 'org-emphasis-regexp-components
                   '("-[:space:]('\"{[" "][:space:].,:!?;'\")}\\[-" "[:space:]" "." 1))
  (face-spec-set 'org-latex-and-related '((t (:foreground unspecified)))
                 'face-override-spec)
  (advice-add 'org-fold-show-context :after #'patch/org-fold-show-context-empty-lines))

(use-package org-src
  :ensure nil
  :defer t
  :config
  (dolist (lang-mode '(("md" . markdown) ("vim" . vimscript-ts) ("vimscript" . vimscript-ts)))
    (add-to-list 'org-src-lang-modes lang-mode)))

(use-package my-org-latex-preview
  :ensure nil
  :load-path "site-lisp/"
  :after org
  :demand t
  :custom
  ;;Setting this in the `org' `use-package' form is too early. Previews are
  ;; sized so a TeX em is a buffer em, but Computer Modern's x-height (0.442em)
  ;; is far below a screen font's, so fragments read small next to the text.
  ;; The zoom restores parity.  Leave :scale alone: it only feeds the %D dpi
  ;; placeholder, which the dvisvgm converter does not use.
  (org-latex-preview-appearance-options
   '(:foreground auto :background "Transparent" :scale 1.0 :zoom 1.20 :page-width 0.6))
  :config (my/org-latex-preview-setup))

(use-package my-org
  :after my-keybindings
  :ensure nil
  :load-path "site-lisp/"
  :hook (org-mode . my-org-mode)
  :bind
  (nil
   :map my/personal-map
   ("l" . org-store-link)
   ("a" . org-agenda)
   ("j" . my/org-open-journal)
   :map my/toggles-map
   ("m" . my/org-toggle-emphasis-marker-display)
   ("l" . org-toggle-link-display)))

(use-package org-format
  :vc (:url "https://codeberg.org/schrenker/org-format" :branch "master")
  :after org
  :demand t
  :custom (org-format-blank-lines-before-content 1)
  :preface
  (cl-defun patch/org-format-apheleia (&key scratch callback &allow-other-keys)
    "Format SCRATCH with `org-format-all-headings', then call CALLBACK.
Upstream formats only a buffer visiting a file, found by its name, so
the mapper gets scope nil, the current buffer, instead of `file'."
    (with-current-buffer scratch
      (delay-mode-hooks (org-mode))
      (cl-letf* ((map-entries (symbol-function 'org-format-map-entries))
                 ((symbol-function 'org-format-map-entries)
                  (lambda (func match _scope &rest skip)
                    (apply map-entries func match nil skip))))
        (org-format-all-headings)))
    (funcall callback))
  (defun patch/org-format-ensure-empty-lines (fn n)
    "Call FN with N, unless only blank lines precede the current line.
Upstream's backward search for content then signals `search-failed';
delete those blank lines, as nothing precedes a heading at `bobp' either."
    (if (save-excursion (beginning-of-line) (skip-chars-backward " \t\n") (bobp))
        (delete-region (point-min) (line-beginning-position))
      (funcall fn n)))
  :config
  (advice-add 'org-format--ensure-empty-lines :around
              #'patch/org-format-ensure-empty-lines))

(use-package org-appear
  :hook org-mode
  ;; :custom (org-appear-autolinks t)
  )

(use-package ob-shell
  :ensure nil
  :after org
  :defines org-babel-default-header-args:bash
  :config
  ;; Blocks run in a non-interactive Bash, which reads no startup files and expands no aliases.
  ;; The aliases depend on variables set by ~/.bash_profile, e.g. OS.
  (setf (alist-get :prologue org-babel-default-header-args:bash)
        "shopt -s expand_aliases\nsource ~/.bash_profile\nsource ~/.bash_aliases"))

(use-package ob-mermaid
  :after org
  :demand t
  :preface
  (defun my/ob-mermaid-install-browser ()
    "Install the chrome-headless-shell build pinned by mmdc's own Puppeteer.
Rerun after upgrading mermaid-cli, whose Puppeteer pins a new build."
    (interactive)
    (let* ((puppeteer-bin "node_modules/.bin/puppeteer")
           (mmdc (file-truename (or ob-mermaid-cli-path
                                    (executable-find "mmdc")
                                    (user-error "Mmdc not found"))))
           (modules-root (or (locate-dominating-file mmdc puppeteer-bin)
                             (user-error "No %s above %s" puppeteer-bin mmdc))))
      (compile (concat (shell-quote-argument (expand-file-name puppeteer-bin modules-root))
                       " browsers install chrome-headless-shell"))))
  :config (setf (alist-get :output-dir org-babel-default-header-args:mermaid) "mermaid"))

(use-package elfeed
  :after my-keybindings
  :bind (:map my/personal-map ("f" . elfeed))
  :hook (elfeed-search-mode . elfeed-update)
  :custom
  ;; (elfeed-search-trailing-width 40)
  (elfeed-feeds
   '(("https://elpa.gnu.org/packages/org.xml" emacs org))))

(provide 'init)

;;; init.el ends here

;; Local Variables:
;; byte-compile-warnings: (not unresolved)
;; End:
