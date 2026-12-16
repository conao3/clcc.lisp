;; Standalone entry point: sbcl --script src/lcc-cli.lisp FILE
(require "asdf")
(load (merge-pathnames "lcc.lisp" *load-truename*) :verbose nil :print nil)
(uiop:quit (lcc:run-cli (uiop:command-line-arguments)))
