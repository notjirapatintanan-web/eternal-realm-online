class_name TestCase
extends RefCounted
## Minimal assertion base for the headless test runner (no external addons).

var failures: Array[String] = []
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func eq(a, b, msg: String = "") -> void:
	checks += 1
	if not (typeof(a) == typeof(b) and a == b) and not (a is float or b is float) :
		failures.append("%s expected %s got %s" % [msg, str(b), str(a)])
	elif (a is float or b is float) and absf(float(a) - float(b)) > 1e-4:
		failures.append("%s expected %s got %s" % [msg, str(b), str(a)])


func near(a: float, b: float, tol: float, msg: String = "") -> void:
	checks += 1
	if absf(a - b) > tol:
		failures.append("%s expected %.4f±%.4f got %.4f" % [msg, b, tol, a])
