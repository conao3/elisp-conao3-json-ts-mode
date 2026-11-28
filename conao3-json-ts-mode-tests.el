;;; conao3-json-ts-mode-tests.el --- Conao3 json tree-sitter major-mode  -*- lexical-binding: t; -*-

;; Copyright (C) 2024  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/eglot-lsp-settings.el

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

(require 'cort)
(require 'conao3-json-ts-mode)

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

;; (provide 'conao3-json-ts-mode)

;;; conao3-json-ts-mode.el ends here
