class_name TestCase
extends RefCounted
## Base class for headless tests run by tests/run_tests.gd.
##
## A test file is tests/**/test_*.gd, extends TestCase and defines methods named test_*
## that take no arguments. Every test method runs on a fresh instance:
## before_each(), the test method, then after_each().
##
## GDScript has no exceptions, so a failed assert is recorded on the instance and the
## test keeps running. Every assert returns true when it passed, so a test can stop
## early: `if not assert_not_null(thing): return`.
## Tests must be synchronous (no `await`).

var _failures: Array[String] = []


## Called before each test method. Override to set up fixtures.
func before_each() -> void:
	pass


## Called after each test method, even when it failed. Override to clean up.
func after_each() -> void:
	pass


## Failure messages recorded so far, in order.
func get_failures() -> Array[String]:
	return _failures


func has_failed() -> bool:
	return not _failures.is_empty()


## Records a failure unconditionally.
func fail(msg: String) -> void:
	_failures.append(msg)


func assert_true(condition: bool, msg: String = "") -> bool:
	if condition:
		return true
	return _record("assert_true: expected true, got false", msg)


func assert_false(condition: bool, msg: String = "") -> bool:
	if not condition:
		return true
	return _record("assert_false: expected false, got true", msg)


## Passes when the values are equal. Values of different types are never equal,
## except int vs float (compared numerically) and String vs StringName (compared as text).
func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> bool:
	if _values_equal(actual, expected):
		return true
	return _record("assert_eq: expected %s, got %s" % [_repr(expected), _repr(actual)], msg)


func assert_ne(actual: Variant, not_expected: Variant, msg: String = "") -> bool:
	if not _values_equal(actual, not_expected):
		return true
	return _record("assert_ne: expected a value other than %s" % _repr(not_expected), msg)


## Passes when |actual - expected| <= epsilon. Works for int/float, and component-wise
## for Vector2 and Vector3.
func assert_almost_eq(actual: Variant, expected: Variant, epsilon: float = 0.00001, msg: String = "") -> bool:
	var ok: bool = false
	var actual_type: int = typeof(actual)
	var expected_type: int = typeof(expected)
	if _is_number(actual_type) and _is_number(expected_type):
		var a: float = actual
		var b: float = expected
		ok = absf(a - b) <= epsilon
	elif actual_type == TYPE_VECTOR2 and expected_type == TYPE_VECTOR2:
		var a2: Vector2 = actual
		var b2: Vector2 = expected
		ok = absf(a2.x - b2.x) <= epsilon and absf(a2.y - b2.y) <= epsilon
	elif actual_type == TYPE_VECTOR3 and expected_type == TYPE_VECTOR3:
		var a3: Vector3 = actual
		var b3: Vector3 = expected
		ok = absf(a3.x - b3.x) <= epsilon and absf(a3.y - b3.y) <= epsilon and absf(a3.z - b3.z) <= epsilon
	else:
		return _record("assert_almost_eq: unsupported types %s and %s" % [type_string(actual_type), type_string(expected_type)], msg)
	if ok:
		return true
	return _record("assert_almost_eq: expected %s (within %s), got %s" % [_repr(expected), str(epsilon), _repr(actual)], msg)


func assert_null(value: Variant, msg: String = "") -> bool:
	if _is_null(value):
		return true
	return _record("assert_null: expected null, got %s" % _repr(value), msg)


func assert_not_null(value: Variant, msg: String = "") -> bool:
	if not _is_null(value):
		return true
	return _record("assert_not_null: got null", msg)


func _record(detail: String, msg: String) -> bool:
	if msg.is_empty():
		_failures.append(detail)
	else:
		_failures.append("%s: %s" % [msg, detail])
	return false


func _values_equal(a: Variant, b: Variant) -> bool:
	var type_a: int = typeof(a)
	var type_b: int = typeof(b)
	if type_a == type_b:
		return a == b
	if _is_number(type_a) and _is_number(type_b):
		return a == b
	if _is_text(type_a) and _is_text(type_b):
		return str(a) == str(b)
	return false


## A freed object compares as null too.
func _is_null(value: Variant) -> bool:
	if value == null:
		return true
	return typeof(value) == TYPE_OBJECT and not is_instance_valid(value)


func _is_number(type: int) -> bool:
	return type == TYPE_INT or type == TYPE_FLOAT


func _is_text(type: int) -> bool:
	return type == TYPE_STRING or type == TYPE_STRING_NAME


func _repr(value: Variant) -> String:
	var type: int = typeof(value)
	if _is_text(type):
		return "\"%s\"" % str(value)
	if type == TYPE_NIL:
		return "null"
	return "%s (%s)" % [str(value), type_string(type)]
