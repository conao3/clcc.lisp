#|
  This file is a part of lcc project.
  Copyright (c) 2018 Naoya Yamashita
|#

(defsystem "lcc"
  :version "0.1.0"
  :author "Naoya Yamashita"
  :license "GNU Affero General Public License v3"
  :description "A small C-to-LLVM IR compiler in Common Lisp"
  :components ((:module "src"
                :components ((:file "lcc"))))
  :in-order-to ((test-op (test-op "lcc-test"))))
