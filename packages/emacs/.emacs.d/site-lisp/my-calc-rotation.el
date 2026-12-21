;;; my-calc-rotation.el --- Calc functions for roll-pitch-yaw and quaternions  -*- lexical-binding: t; -*-

;;; Commentary:

;; Adds two algebraic functions to Calc, using the ZYX (yaw, then pitch,
;; then roll) convention of ROS tf2 and quaternions ordered [w, x, y, z]:
;;
;;   rpy2q(r, p, y)      -> [w, x, y, z]
;;   q2rpy([w, x, y, z]) -> [r, p, y]
;;
;; Angles follow Calc's angular mode (`m d' degrees, `m r' radians).
;; Formulas: https://en.wikipedia.org/wiki/Conversion_between_quaternions_and_Euler_angles

;;; Code:

(require 'calc)
(require 'calc-ext)

(defmath rpy2q (r p y)
  "Quaternion [w, x, y, z] from roll R, pitch P and yaw Y (ZYX)."
  (let ((cos-r (cos (/ r 2))) (sin-r (sin (/ r 2)))
        (cos-p (cos (/ p 2))) (sin-p (sin (/ p 2)))
        (cos-y (cos (/ y 2))) (sin-y (sin (/ y 2))))
    (vec (+ (* cos-r cos-p cos-y) (* sin-r sin-p sin-y))
         (- (* sin-r cos-p cos-y) (* cos-r sin-p sin-y))
         (+ (* cos-r sin-p cos-y) (* sin-r cos-p sin-y))
         (- (* cos-r cos-p sin-y) (* sin-r sin-p cos-y)))))

(defmath q2rpy (q)
  "Roll, pitch and yaw [r, p, y] (ZYX) from quaternion Q = [w, x, y, z]."
  (let ((w (elt q 1)) (x (elt q 2)) (y (elt q 3)) (z (elt q 4)))
    (vec (arctan2 (* 2 (+ (* w x) (* y z))) (- 1 (* 2 (+ (* x x) (* y y)))))
         (arcsin (* 2 (- (* w y) (* z x))))
         (arctan2 (* 2 (+ (* w z) (* x y))) (- 1 (* 2 (+ (* y y) (* z z))))))))

(provide 'my-calc-rotation)
;;; my-calc-rotation.el ends here
