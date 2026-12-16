#|
  This file is a part of lcc project.
  Copyright (c) 2018 Naoya Yamashita
|#

(defsystem "lcc-test"
  :author "Naoya Yamashita"
  :license "GNU Affero General Public License v3"
  :description "Test system for lcc"
  :depends-on ("lcc")
  :components ((:module "tests"
                :components ((:file "lcc"))))
  :perform (test-op (op component)
             (declare (ignore op component))
             (uiop:symbol-call :lcc-test :run-tests)))
