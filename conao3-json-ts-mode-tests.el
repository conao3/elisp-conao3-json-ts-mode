;;; conao3-json-ts-mode-tests.el --- Conao3 json tree-sitter major-mode  -*- lexical-binding: t; -*-

;; Copyright (C) 2024  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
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

;; Test definitions for `conao3-json-ts-mode'.


;;; Code:

(require 'cl-lib)
(require 'cort)
(require 'warnings)
(require 'conao3-json-ts-mode)

(setq user-emacs-directory
      (expand-file-name (format ".keg/grammar/%s/" conao3-json-ts-mode-grammar-revision)
                        (file-name-directory (or load-file-name buffer-file-name))))

(defun conao3-json-ts-mode-tests--git (dir &rest args)
  "Run git with ARGS in DIR and return its trimmed output."
  (with-temp-buffer
    (unless (eq 0 (apply #'process-file "git" nil t nil "-C" dir
                         "-c" "user.name=test" "-c" "user.email=test@example.com"
                         "-c" "commit.gpgsign=false" args))
      (error "Command git %s failed: %s" args (buffer-string)))
    (string-trim (buffer-string))))

(defun conao3-json-ts-mode-tests--commit-grammar (dir text)
  "Commit a grammar which contains TEXT to the repository DIR.
Return the commit."
  (make-directory (expand-file-name "src" dir) t)
  (with-temp-file (expand-file-name "src/parser.c" dir)
    (insert (format "const char *grammar_text(void) { return \"%s\"; }\n" text)))
  (conao3-json-ts-mode-tests--git dir "add" "src/parser.c")
  (conao3-json-ts-mode-tests--git dir "commit" "--quiet" "-m" text)
  (conao3-json-ts-mode-tests--git dir "rev-parse" "HEAD"))

(defun conao3-json-ts-mode-tests--install-old-revision ()
  "Install the older of two grammar commits.
Return a list which tells if the library has the text of each commit."
  (let* ((root (file-name-as-directory (make-temp-file "conao3-json-ts-mode-tests-" t)))
         (repo (expand-file-name "repo" root))
         (user-emacs-directory (expand-file-name "emacs/" root))
         (warning-suppress-log-types '((treesit))))
    (unwind-protect
        (progn
          (make-directory repo)
          (make-directory user-emacs-directory)
          (conao3-json-ts-mode-tests--git repo "init" "--quiet")
          (let* ((conao3-json-ts-mode-grammar-revision
                  (conao3-json-ts-mode-tests--commit-grammar repo "older-grammar"))
                 (conao3-json-ts-mode-language-source
                  (list 'conao3-json (concat "file://" repo))))
            (conao3-json-ts-mode-tests--commit-grammar repo "newer-grammar")
            (conao3-json-ts-mode-install-grammar)
            (with-temp-buffer
              (insert-file-contents-literally
               (car (directory-files (expand-file-name "tree-sitter" user-emacs-directory)
                                     t "\\`libtree-sitter-conao3-json\\.")))
              (mapcar (lambda (text)
                        (goto-char (point-min))
                        (and (search-forward text nil t) t))
                      '("older-grammar" "newer-grammar")))))
      (delete-directory root t))))

(cort-deftest conao3-json-ts-mode/install-grammar-revision
  '((:equal (conao3-json-ts-mode-tests--install-old-revision)
            '(t nil))))

(defun conao3-json-ts-mode-tests--reinstall-inodes-differ-p ()
  "Return non-nil if installing the grammar again makes a new library file."
  (let* ((root (file-name-as-directory (make-temp-file "conao3-json-ts-mode-tests-" t)))
         (library (expand-file-name
                   (concat "tree-sitter/libtree-sitter-conao3-json"
                           (car dynamic-library-suffixes))
                   root))
         (inode (lambda () (file-attribute-inode-number (file-attributes library)))))
    (unwind-protect
        (let ((user-emacs-directory root)
              (repo (expand-file-name "repo" root))
              (warning-suppress-log-types '((treesit))))
          (make-directory repo)
          (conao3-json-ts-mode-tests--git repo "init" "--quiet")
          (let* ((conao3-json-ts-mode-grammar-revision
                  (conao3-json-ts-mode-tests--commit-grammar repo "grammar"))
                 (conao3-json-ts-mode-language-source
                  (list 'conao3-json (concat "file://" repo))))
            (conao3-json-ts-mode-install-grammar)
            (let ((before (funcall inode)))
              (conao3-json-ts-mode-install-grammar)
              (and before (not (equal before (funcall inode)))))))
      (delete-directory root t))))

(cort-deftest conao3-json-ts-mode/install-grammar-again
  '((:equal (conao3-json-ts-mode-tests--reinstall-inodes-differ-p)
            t)))

(defun conao3-json-ts-mode-tests--install-error (url)
  "Return the error message of installing the grammar from URL."
  (let ((conao3-json-ts-mode-language-source (list 'conao3-json url)))
    (condition-case err
        (progn (conao3-json-ts-mode-install-grammar) nil)
      (error (and (string-prefix-p "Could not fetch the grammar" (cadr err)) t)))))

(cort-deftest conao3-json-ts-mode/install-grammar-failure
  '((:equal (conao3-json-ts-mode-tests--install-error "file:///nonexistent")
            t)))

(defun conao3-json-ts-mode-tests--positions (index)
  "Return imenu INDEX with its markers replaced by buffer positions."
  (mapcar (lambda (item)
            (cons (car item)
                  (if (markerp (cdr item))
                      (marker-position (cdr item))
                    (conao3-json-ts-mode-tests--positions (cdr item)))))
          index))

(defun conao3-json-ts-mode-tests--imenu (str)
  "Return the imenu index of a JSON buffer which contains STR."
  (with-temp-buffer
    (insert str)
    (conao3-json-ts-mode)
    (conao3-json-ts-mode-tests--positions
     (funcall imenu-create-index-function))))

(cort-deftest conao3-json-ts-mode/imenu-object-member
  '((:equal (conao3-json-ts-mode-tests--imenu
             "{\"a\": {\"b\": [1,2]}, \"c\": [true, null, \"x\"]}")
            '(("Object" ("$" (" " . 1) ("a" . 7)))
              ("Array" ("b" . 13) ("c" . 26))))
    (:equal (conao3-json-ts-mode-tests--imenu "{\"\": {}}")
            '(("Object" ("$" (" " . 1) ("\"\"" . 6)))))))

(cort-deftest conao3-json-ts-mode/imenu-array-element
  '((:equal (conao3-json-ts-mode-tests--imenu "{\"items\": [0, {}, {\"k\": {}}]}")
            '(("Object" ("$" (" " . 1)
                         ("items[1]" . 15)
                         ("items[2]" (" " . 19) ("k" . 25))))
              ("Array" ("items" . 11))))
    (:equal (conao3-json-ts-mode-tests--imenu "{\"m\": [[1], [[2], [3]]]}")
            '(("Object" ("$" . 1))
              ("Array" ("m" (" " . 7)
                        ("m[0]" . 8)
                        ("m[1]" (" " . 13)
                         ("m[1][0]" . 14)
                         ("m[1][1]" . 19))))))))

(cort-deftest conao3-json-ts-mode/imenu-root
  '((:equal (conao3-json-ts-mode-tests--imenu "{}")
            '(("Object" ("$" . 1))))
    (:equal (conao3-json-ts-mode-tests--imenu "[{}, []]")
            '(("Object" ("$[0]" . 2))
              ("Array" ("$" (" " . 1) ("$[1]" . 6)))))
    (:equal (conao3-json-ts-mode-tests--imenu "1")
            nil)))

(cort-deftest conao3-json-ts-mode/imenu-edit
  '((:equal (with-temp-buffer
              (insert "[{}]")
              (conao3-json-ts-mode)
              (funcall imenu-create-index-function)
              (goto-char 2)
              (insert "0, ")
              (conao3-json-ts-mode-tests--positions
               (funcall imenu-create-index-function)))
            '(("Object" ("$[1]" . 5))
              ("Array" ("$" . 1))))))

(cort-deftest conao3-json-ts-mode/imenu-incomplete
  (mapcar (lambda (str)
            `(:eq (progn (conao3-json-ts-mode-tests--imenu ,str) t) t))
          '("" "{" "[" "{\"a\"" "{\"a\":" "{\"a\": {" "{\"a\": [1, {}" "[[" "{{}}"
            "{: {}}" "{\"a\" {}}" "{\"a\": 1 {}}" "[{}, , []")))

(defun conao3-json-ts-mode-tests--replace-failure ()
  "Return the existing library content and staging files after a failed copy."
  (let* ((dir (make-temp-file "conao3-json-ts-mode-tests-" t))
         (target (expand-file-name "library.so" dir)))
    (unwind-protect
        (progn
          (with-temp-file target (insert "installed library"))
          (condition-case nil
              (conao3-json-ts-mode--replace-library
               (expand-file-name "missing-library.so" dir)
               target)
            (file-missing
             (list (with-temp-buffer
                     (insert-file-contents target)
                     (buffer-string))
                   (directory-files dir nil directory-files-no-dot-files-regexp)))))
      (delete-directory dir t))))

(cort-deftest conao3-json-ts-mode/install-preserves-library
  '((:equal (conao3-json-ts-mode-tests--replace-failure)
            '("installed library" ("library.so")))))

(defun conao3-json-ts-mode-tests--error-from (command)
  "Return the user error from COMMAND, if any."
  (condition-case err
      (progn (funcall command) nil)
    (user-error (error-message-string err))))

(cort-deftest conao3-json-ts-mode/unsupported-emacs
  '((:equal (with-temp-buffer
              (cl-letf (((symbol-function 'treesit-available-p) #'ignore))
                (mapcar #'conao3-json-ts-mode-tests--error-from
                        '(conao3-json-ts-mode conao3-json-ts-mode-install-grammar))))
            '("This Emacs was built without tree-sitter support"
              "This Emacs was built without tree-sitter support"))))

(cort-deftest conao3-json-ts-mode/unloadable-grammar
  '((:equal (with-temp-buffer
              (cl-letf (((symbol-function 'treesit-language-available-p) #'ignore)
                        ((symbol-function 'conao3-json-ts-mode-install-grammar) #'ignore))
                (conao3-json-ts-mode-tests--error-from #'conao3-json-ts-mode)))
            "The conao3-json grammar is not loadable; see *Warnings*")))

(defun conao3-json-ts-mode-tests--indent-levels (offset)
  "Return the line indentation with an optional buffer-local OFFSET."
  (with-temp-buffer
    (insert "{\n\"items\": [\n1,\n{\n\"nested\": null\n}\n]\n}\n")
    (conao3-json-ts-mode)
    ;; A setting from .dir-locals.el is applied after mode activation.
    (when offset
      (setq-local conao3-json-ts-mode-indent-offset offset))
    (indent-region (point-min) (point-max))
    (goto-char (point-min))
    (let (columns)
      (while (not (eobp))
        (push (current-indentation) columns)
        (forward-line 1))
      (nreverse columns))))

(cort-deftest conao3-json-ts-mode/indent-offset
  '((:equal (conao3-json-ts-mode-tests--indent-levels nil)
            '(0 2 4 4 6 4 2 0))
    (:equal (conao3-json-ts-mode-tests--indent-levels 4)
            '(0 4 8 8 12 8 4 0))
    (:equal (conao3-json-ts-mode-tests--indent-levels 0)
            '(0 0 0 0 0 0 0 0))))

(defun conao3-json-ts-mode-tests--font-lock-faces (level)
  "Return the faces of keys and values with font-lock LEVEL."
  (with-temp-buffer
    (insert "{\"key\": \"value\", \"\": [\"element\", true]}")
    (let ((treesit-font-lock-level level))
      (conao3-json-ts-mode)
      (font-lock-ensure))
    (goto-char (point-min))
    (mapcar (lambda (text)
              (search-forward text)
              (get-text-property (match-beginning 0) 'face))
            '("\"key\"" "\"value\"" "\"\"" "\"element\"" "true"))))

(cort-deftest conao3-json-ts-mode/property-highlighting
  '((:equal (conao3-json-ts-mode-tests--font-lock-faces 3)
            '(font-lock-string-face font-lock-string-face font-lock-string-face
              font-lock-string-face font-lock-constant-face))
    (:equal (conao3-json-ts-mode-tests--font-lock-faces 4)
            '(font-lock-property-name-face font-lock-string-face
              font-lock-property-name-face font-lock-string-face
              font-lock-constant-face))))

;;; conao3-json-ts-mode-tests.el ends here
