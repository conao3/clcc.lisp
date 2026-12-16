(defpackage :lcc
  (:use :cl)
  (:export #:compile-stream
           #:run-cli
           #:source-error
           #:source-error-source-name
           #:source-error-line
           #:source-error-column
           #:source-error-message))
(in-package :lcc)

(define-condition source-error (error)
  ((source-name :initarg :source-name :reader source-error-source-name)
   (line :initarg :line :reader source-error-line)
   (column :initarg :column :reader source-error-column)
   (message :initarg :message :reader source-error-message))
  (:report (lambda (condition stream)
             (format stream "~A:~D:~D: ~A"
                     (source-error-source-name condition)
                     (source-error-line condition)
                     (source-error-column condition)
                     (source-error-message condition)))))

(defun identifier-character-p (character)
  (and character
       (or (alphanumericp character) (char= character #\_))))

(defun decimal-digit (character)
  (and character (char<= #\0 character #\9) (digit-char-p character)))

(defun parse-main (input source-name)
  (let ((line 1)
        (column 1)
        (previous-return nil))
    (labels ((look ()
               (peek-char nil input nil nil))
             (advance ()
               (let ((character (read-char input nil nil)))
                 (cond ((eql character #\Return)
                        (incf line)
                        (setf column 1 previous-return t))
                       ((eql character #\Newline)
                        (unless previous-return (incf line))
                        (setf column 1 previous-return nil))
                       (character
                        (incf column)
                        (setf previous-return nil)))
                 character))
             (fail-at (row col control &rest arguments)
               (error 'source-error :source-name source-name
                                    :line row :column col
                                    :message (apply #'format nil control arguments)))
             (skip-trivia ()
               (loop for character = (look)
                     do (cond
                          ((or (member character '(#\Space #\Tab #\Newline #\Return #\Page))
                               (and character (= (char-code character) 11))) ; vertical tab
                           (advance))
                          ((eql character #\/)
                           (let ((row line) (col column))
                             (advance)
                             (case (look)
                               (#\/
                                (advance)
                                (loop for next = (look)
                                      while (and next (not (member next '(#\Newline #\Return))))
                                      do (advance)))
                               (#\*
                                (advance)
                                (loop for next = (advance)
                                      do (cond ((null next)
                                                (fail-at row col "Unterminated block comment."))
                                               ((and (eql next #\*) (eql (look) #\/))
                                                (advance)
                                                (return)))))
                               (otherwise
                                (fail-at row col "Unexpected '/' outside a comment.")))))
                          (t (return)))))
             (expect-character (character)
               (skip-trivia)
               (unless (eql (look) character)
                 (fail-at line column "Expected '~C'." character))
               (advance))
             (expect-keyword (keyword)
               (skip-trivia)
               (let ((row line) (col column))
                 (loop for character across keyword
                       unless (eql (look) character)
                         do (fail-at row col "Expected '~A'." keyword)
                       do (advance))
                 (when (identifier-character-p (look))
                   (fail-at row col "Expected '~A'." keyword))))
             (parse-return-value ()
               (skip-trivia)
               (let ((negative nil))
                 (case (look)
                   (#\- (setf negative t) (advance))
                   (#\+ (advance)))
                 (skip-trivia)
                 (let ((row line)
                       (col column)
                       (limit (if negative 2147483648 2147483647))
                       (value 0))
                   (unless (decimal-digit (look))
                     (fail-at row col "Expected a decimal integer literal."))
                   (when (eql (look) #\0)
                     (advance)
                     (when (decimal-digit (look))
                       (fail-at row col "Integer literals with leading zeroes are not supported.")))
                   (loop for digit = (decimal-digit (look))
                         while digit
                         do (advance)
                            (setf value (+ (* value 10) digit))
                            (when (> value limit)
                              (fail-at row col "Return value is outside the signed 32-bit range.")))
                   (if negative (- value) value)))))
      (expect-keyword "int")
      (expect-keyword "main")
      (expect-character #\()
      (skip-trivia)
      (unless (eql (look) #\))
        (expect-keyword "void"))
      (expect-character #\))
      (expect-character #\{)
      (skip-trivia)
      (let ((result (if (eql (look) #\})
                        0
                        (progn
                          (expect-keyword "return")
                          (prog1 (parse-return-value)
                            (expect-character #\;))))))
        (expect-character #\})
        (skip-trivia)
        (when (look)
          (fail-at line column "Unexpected input after the main function."))
        result))))

(defun compile-stream (input output &key (source-name "<input>"))
  "Read a supported C main function from INPUT and write its LLVM IR to OUTPUT.
Signal SOURCE-ERROR on invalid or unsupported input without writing any IR."
  (let ((result (parse-main input source-name)))
    (format output "define i32 @main() {~%entry:~%  ret i32 ~D~%}~%" result))
  (values))

(defun print-usage (output)
  (format output "Usage: lcc [--] FILE~%       lcc -~%       lcc --help~%~%")
  (format output "Use '-' to read C source from standard input.~%"))

(defun run-cli (arguments &key (input *standard-input*)
                               (output *standard-output*)
                               (error-output *error-output*))
  "Run the compiler with a list of CLI ARGUMENTS and return an exit status."
  (cond
    ((equal arguments '("--help"))
     (print-usage output)
     0)
    ((or (and (first arguments) (null (rest arguments))
              (or (string= (first arguments) "-")
                  (and (plusp (length (first arguments)))
                       (char/= (char (first arguments) 0) #\-))))
         (and (equal (first arguments) "--") (second arguments) (null (cddr arguments))))
     (handler-case
         (progn
           (if (equal arguments '("-"))
               (compile-stream input output :source-name "<stdin>")
               (let ((file (car (last arguments))))
                 (with-open-file (stream file)
                   (compile-stream stream output :source-name file))))
           0)
       ((or source-error file-error stream-error) (condition)
         (format error-output "lcc: ~A~%" condition)
         1)))
    (t
     (print-usage error-output)
     2)))
