;;; digs.el --- Helper macros for retrieving values from structured lists and hash tables  -*- lexical-binding: t; -*-

;; Copyright (C) 2025  USAMI Kenta

;; Author: USAMI Kenta <tadsan@zonu.me>
;; Keywords: lisp

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; This package provides helper macros for retrieving values from
;; association lists (alist), property lists (plist), hash tables, and
;; indexed lists (nth).  It allows convenient and readable deep access
;; to nested data structures.

;;; Code:
(require 'cl-lib)
(eval-when-compile
  (require 'gv))

;; Internal functions
(defun digs--expand-alist (subject key)
  "Expand an alist lookup expression.

KEY is the key to look up.
SUBJECT is the alist."
  (let ((test (if (symbolp key) #'eq #'equal)))
    `(alist-get ,key ,subject nil nil (function ,test))))

(defun digs--expand-plist (subject key)
  "Expand a plist lookup expression.

KEY is the key to look up.
SUBJECT is the plist."
  (let* ((test (if (symbolp key) #'eq #'equal)))
    `(plist-get ,subject ,key (function ,test))))

(defun digs--expand-hash (subject key)
  "Expand a hash table lookup expression.

KEY is the key to look up.
SUBJECT is the hash table."
  `(when ,subject (gethash ,key ,subject)))

(defun digs--expand-elt (subject key)
  "Expand an indexed list lookup expression.

KEY is the index to retrieve.
SUBJECT is the sequence (list or array)."
  `(elt ,subject ,key))

(defun digs--expand-nth (subject key)
  "Expand an indexed list lookup expression.

KEY is the index to retrieve.
SUBJECT is the list."
  `(nth ,key ,subject))

(defun digs--expand-aref (subject key)
  "Expand an indexed list lookup expression.

KEY is the index to retrieve.
SUBJECT is the array."
  `(aref ,subject ,key))

(defun digs--lookup-by-key-type (subject key)
  "Expand a lookup expression based on the type of KEY.

KEY is the key to look up.
SUBJECT is the data structure.
Expands to the appropriate lookup form based on the type of KEY."
  (cond
   ((stringp key) (digs--expand-hash subject key))
   ((integerp key) (digs--expand-elt subject key))
   ((keywordp key) (digs--expand-plist subject key))
   ((digs--expand-alist subject key))))

(defun digs--lookup-value-by-key-type (subject key)
  "Return lookup result from SUBJECT by dispatching on KEY type."
  (cond
   ((stringp key) (and (hash-table-p subject) (gethash key subject)))
   ((integerp key)
    (cond
     ((and (listp subject) (<= 0 key) (< key (length subject))) (nth key subject))
     ((and (vectorp subject) (<= 0 key) (< key (length subject))) (aref subject key))
     (t nil)))
   ((keywordp key) (plist-get subject key (if (symbolp key) #'eq #'equal)))
   ((alist-get key subject nil nil (if (symbolp key) #'eq #'equal)))))

(defun digs--has-p (subject key)
  "Return non-nil if SUBJECT has an entry addressed by KEY.

KEY type determines lookup semantics:
- string: hash table key
- integer: sequence index
- keyword: plist key
- otherwise: alist key (using `assq' for symbols, `assoc' otherwise)."
  (cond
   ((stringp key)
    (and (hash-table-p subject)
         (let ((default (make-symbol "digs-default")))
           (not (eq default (gethash key subject default))))))
   ((integerp key)
    (and (or (listp subject) (vectorp subject) (stringp subject))
         (<= 0 key)
         (< key (length subject))))
   ((keywordp key)
    (and (listp subject)
         (plist-member subject key #'eq)))
   (t
    (and (listp subject)
         (not (null (if (symbolp key) (assq key subject) (assoc key subject))))))))

;; Macros
(defmacro digs-alist (subject first-key &rest keys)
  "Retrieve a nested value from an alist (association list).

SUBJECT is the initial alist.
FIRST-KEY is the first key to retrieve.
KEYS is an optional sequence of additional keys to traverse the alist.
Returns the value associated with the final key."
  (cl-reduce #'digs--expand-alist (cons first-key keys) :initial-value subject))

(defmacro digs-plist (subject first-key &rest keys)
  "Retrieve a nested value from a plist (property list).

SUBJECT is the initial plist.
FIRST-KEY is the first key to retrieve.
KEYS is an optional sequence of additional keys to traverse the plist.
Returns the value associated with the final key."
  (cl-reduce #'digs--expand-plist (cons first-key keys) :initial-value subject))

(defmacro digs-hash (subject first-key &rest keys)
  "Retrieve a nested value from a hash table.

SUBJECT is the initial hash table.
FIRST-KEY is the first key to retrieve.
KEYS is an optional sequence of additional keys to traverse the hash table.
Returns the value associated with the final key."
  (cl-reduce #'digs--expand-hash (cons first-key keys) :initial-value subject))

(defmacro digs-elt (subject first-key &rest keys)
  "Retrieve a nested value from a list using indexed access.

SUBJECT is the initial list.
FIRST-KEY is the first index to retrieve.
KEYS is an optional sequence of additional indices to traverse the sequence.
Returns the value at the final index."
  (cl-reduce #'digs--expand-elt (cons first-key keys) :initial-value subject))

(defmacro digs-nth (subject first-key &rest keys)
  "Retrieve a nested value from a list using indexed access.

SUBJECT is the initial list.
FIRST-KEY is the first index to retrieve.
KEYS is an optional sequence of additional indices to traverse the list.
Returns the value at the final index."
  (cl-reduce #'digs--expand-nth (cons first-key keys) :initial-value subject))

(defmacro digs-aref (subject first-key &rest keys)
  "Retrieve a nested value from a list using indexed access.

SUBJECT is the initial array.
FIRST-KEY is the first index to retrieve.
KEYS is an optional sequence of additional indices to traverse the list.
Returns the value at the final index."
  (cl-reduce #'digs--expand-aref (cons first-key keys) :initial-value subject))

(defsubst digs--lookup-path (subject keys)
  "Retrieve nested value from SUBJECT by sequentially applying KEYS."
  (cl-reduce #'digs--lookup-value-by-key-type keys :initial-value subject))

(defun digs? (subject first-key &rest keys)
  "Return non-nil when the full path FIRST-KEY and KEYS exists in SUBJECT."
  (let ((keys (cons first-key keys)) key)
    (cl-loop for i from 0 upto (1- (length keys))
             do (progn
                  (setq key (nth i keys)))
             always (digs--has-p subject key)
             do (setq subject (digs--lookup-path subject (list key))))))

(defun digs-get-in (subject keys &optional default)
  "Return value at KEYS path in SUBJECT, or DEFAULT if path is missing."
  (cl-assert (> (length keys) 0))
  (setq keys (append keys nil))
  (if (apply #'digs? subject (car keys) (cdr keys))
      (digs--lookup-path subject keys)
    default))

(defun digs--quoted-list (form)
  "Return quoted list from FORM, or nil when FORM is not a quoted list."
  (when (and (consp form)
             (eq (car form) 'quote)
             (listp (cadr form)))
    (cadr form)))

(defmacro digs (subject first-key &rest keys)
  "Expand a nested lookup expression based on the type of each key.

SUBJECT is the initial data structure (alist, plist, hash table, or list).
FIRST-KEY is the first key to retrieve.
KEYS is an optional sequence of additional keys or indices, each of which
determines how to expand its lookup expression at macro expansion time.
Returns the value associated with the final key or index."
  (cl-reduce #'digs--lookup-by-key-type (cons first-key keys) :initial-value subject))

;; Setter for generalized variables
(gv-define-setter digs-alist (store seq &rest keys)
  (let ((getter (cl-reduce #'digs--expand-alist keys :initial-value seq)))
    (macroexpand-all `(setf ,getter ,store))))

(gv-define-setter digs-plist (store seq &rest keys)
  (let ((getter (cl-reduce #'digs--expand-plist keys :initial-value seq)))
    (macroexpand-all `(setf ,getter ,store))))

(gv-define-setter digs-hash (store seq &rest keys)
  (let ((getter (cl-reduce #'digs--expand-hash keys :initial-value seq)))
    (macroexpand-all `(setf ,getter ,store))))

(gv-define-setter digs-nth (store seq &rest keys)
  (let* ((getter (cl-reduce #'digs--expand-nth keys :initial-value seq)))
    (macroexpand-all `(setf ,getter ,store))))

(gv-define-setter digs (store seq &rest keys)
  (let* ((getter (cl-reduce #'digs--lookup-by-key-type keys :initial-value seq)))
    (macroexpand-all `(setf ,getter ,store))))

(gv-define-setter digs-get-in (store seq keys &optional _default)
  (let ((path (digs--quoted-list keys)))
    (unless path
      (error "setf digs-get-in requires quoted list literal KEYS"))
    (let ((getter (cl-reduce #'digs--lookup-by-key-type path :initial-value seq)))
      (macroexpand-all `(setf ,getter ,store)))))

(provide 'digs)
;;; digs.el ends here
