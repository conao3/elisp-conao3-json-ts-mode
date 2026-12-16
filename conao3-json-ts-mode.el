;;; conao3-json-ts-mode.el --- Conao3 json tree-sitter major-mode  -*- lexical-binding: t; -*-

;; Copyright (C) 2024  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.0.1
;; Keywords: convenience
;; Package-Requires: ((emacs "29.1"))
;; URL: https://github.com/conao3/elisp-conao3-json-ts-mode

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Conao3 json tree-sitter major-mode

;;; Code:

(require 'seq)
(require 'treesit)

(defgroup conao3-json-ts-mode-editing nil
  "Editing JSON with tree-sitter."
  :group 'languages)

(defcustom conao3-json-ts-mode-indent-offset 2
  "Number of columns used to indent each JSON nesting level."
  :type 'natnum
  :safe #'natnump
  :group 'conao3-json-ts-mode-editing)

(defvar conao3-json-ts-mode-language-source
  '(conao3-json . ("https://github.com/conao3/tree-sitter-conao3-json"))
  "`treesit-language-source-alist' value.")

(defvar conao3-json-ts-mode-grammar-revision
  "c3160da5d4a3b772eb8753ecb6beb730556b5b96"
  "Commit of the grammar to install.")

(defvar conao3-json-ts-mode--array-indexes nil
  "Hash table from the start of an array element to its index.
It is bound while an imenu index is created.")

(defun conao3-json-ts-mode--array-index (node)
  "Return the index of NODE in its parent array."
  (let ((start (treesit-node-start node)))
    (unless (gethash start conao3-json-ts-mode--array-indexes)
      (seq-do-indexed
       (lambda (child index)
         (puthash (treesit-node-start child) index conao3-json-ts-mode--array-indexes))
       (treesit-node-children (treesit-node-parent node) t)))
    (gethash start conao3-json-ts-mode--array-indexes)))

(defun conao3-json-ts-mode--imenu-name (node)
  "Return the imenu name of NODE, or nil if NODE has no name."
  (let ((parent (treesit-node-parent node)))
    (pcase (treesit-node-type parent)
      ("source_file" "$")
      ("array" (format "%s[%d]"
                       (or (conao3-json-ts-mode--imenu-name parent) "")
                       (conao3-json-ts-mode--array-index node)))
      ("object"
       (let* ((colon (treesit-node-prev-sibling node))
              (key (and (equal (treesit-node-type colon) ":")
                        (treesit-node-prev-sibling colon))))
         (when (equal (treesit-node-type key) "string")
           (let ((text (treesit-node-text key t)))
             (if (equal text "\"\"") text (substring text 1 -1)))))))))

(defun conao3-json-ts-mode--imenu-create-index ()
  "Return the imenu index of the current buffer."
  (let ((conao3-json-ts-mode--array-indexes (make-hash-table)))
    (treesit-simple-imenu)))

(defun conao3-json-ts-mode--replace-library (library target)
  "Replace TARGET with a new copy of LIBRARY.
Stage the copy in the destination directory so that a failed copy does
not affect the installed file and the rename stays on one filesystem."
  (let ((staged (make-temp-file
                 (expand-file-name ".conao3-json-"
                                   (file-name-directory target)))))
    (unwind-protect
        (progn
          (copy-file library staged t)
          (rename-file staged target t))
      (when (file-exists-p staged)
        (delete-file staged)))))

(defun conao3-json-ts-mode--fontify-key (node override start end &rest _)
  "Fontify NODE as an object key if its next sibling is a colon.
OVERRIDE, START and END are supplied by tree-sitter font lock."
  (let ((colon (treesit-node-next-sibling node)))
    (when (and (equal (treesit-node-type colon) ":")
               (not (treesit-node-check colon 'missing)))
      (treesit-fontify-with-override
       (treesit-node-start node) (treesit-node-end node)
       'font-lock-property-name-face override start end))))

;;;###autoload
(defun conao3-json-ts-mode-install-grammar ()
  "Install the pinned tree-sitter grammar.
The library is put in the tree-sitter directory under `user-emacs-directory'.
Git and a C compiler must be available on the variable `exec-path'.
Restart Emacs to use the new library if the grammar was already loaded."
  (interactive)
  (unless (treesit-available-p)
    (user-error "This Emacs was built without tree-sitter support"))
  (let* ((work (file-name-as-directory (make-temp-file "conao3-json-ts-mode-" t)))
         (repo (expand-file-name "repo" work))
         (output (expand-file-name "output/" work))
         (destination (locate-user-emacs-file "tree-sitter"))
         (url (cadr conao3-json-ts-mode-language-source)))
    (unwind-protect
        (with-temp-buffer
          (dolist (args `(("init" "--quiet" ,repo)
                          ("-C" ,repo "fetch" "--quiet" "--depth" "1"
                           ,url ,conao3-json-ts-mode-grammar-revision)
                          ("-C" ,repo "checkout" "--quiet" "--detach" "FETCH_HEAD")))
            (unless (eq 0 (apply #'process-file "git" nil t nil args))
              (error "Could not fetch the grammar: %s" (buffer-string))))
          (make-directory output)
          (let ((treesit-language-source-alist `((conao3-json ,repo)))
                (user-emacs-directory output))
            (treesit-install-language-grammar 'conao3-json))
          (let ((libraries (and (file-directory-p (expand-file-name "tree-sitter" output))
                                (directory-files (expand-file-name "tree-sitter" output) t
                                                 "\\`libtree-sitter-conao3-json\\."))))
            (unless libraries
              (error "Could not compile the grammar; check *Warnings*"))
            (make-directory destination t)
            (dolist (library libraries)
              (conao3-json-ts-mode--replace-library
               library
               (expand-file-name (file-name-nondirectory library) destination)))))
      (delete-directory work t))))

;;;###autoload
(define-derived-mode conao3-json-ts-mode prog-mode "[Conao3]JSON"
  :group 'conao3-json-ts-mode-editing
  (unless (treesit-available-p)
    (user-error "This Emacs was built without tree-sitter support"))
  (unless (treesit-language-available-p 'conao3-json)
    (conao3-json-ts-mode-install-grammar)
    (unless (treesit-language-available-p 'conao3-json)
      (user-error "The conao3-json grammar is not loadable; see *Warnings*")))

  (setq-local treesit-primary-parser (treesit-parser-create 'conao3-json))

  (setq-local treesit-font-lock-settings
              (treesit-font-lock-rules
               :language 'conao3-json
               :feature 'all
               '(((string) @font-lock-string-face)
                 ((number) @font-lock-constant-face)
                 ((boolean) @font-lock-constant-face)
                 ((null) @font-lock-constant-face))
               :language 'conao3-json
               :feature 'key
               :override t
               '((object (string) @conao3-json-ts-mode--fontify-key))))
  (setq-local treesit-font-lock-feature-list '((all) nil nil (key)))

  (setq-local treesit-simple-indent-rules
              '((conao3-json
                 ((node-is "]") parent-bol 0)
                 ((node-is "}") parent-bol 0)
                 ((parent-is "object") parent-bol conao3-json-ts-mode-indent-offset)
                 ((parent-is "array") parent-bol conao3-json-ts-mode-indent-offset))))

  (setq-local treesit-simple-imenu-settings
              '(("Object" "\\`object\\'" nil conao3-json-ts-mode--imenu-name)
                ("Array" "\\`array\\'" nil conao3-json-ts-mode--imenu-name)))

  (treesit-major-mode-setup)

  (setq-local imenu-create-index-function #'conao3-json-ts-mode--imenu-create-index))

;;;###autoload
(define-minor-mode conao3-json-ts-mode-mode
  "Toggle `conao3-json-ts-mode' enabled."
  :group 'conao3-json-ts-mode-editing
  :global t
  (if conao3-json-ts-mode-mode
      (progn
        (add-to-list 'auto-mode-alist '("\\.json\\'" . conao3-json-ts-mode))
        (add-to-list 'major-mode-remap-alist '(json-mode . conao3-json-ts-mode)))
    (setq auto-mode-alist (delete '("\\.json\\'" . conao3-json-ts-mode) auto-mode-alist))
    (setq major-mode-remap-alist (delete '(json-mode . conao3-json-ts-mode) major-mode-remap-alist))))

(provide 'conao3-json-ts-mode)

;;; conao3-json-ts-mode.el ends here
