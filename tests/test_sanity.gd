extends TestCase
## Sanity checks for the test runner and the TestCase assert helpers.


func test_passing_asserts() -> void:
	assert_true(1 + 1 == 2)
	assert_false(1 + 1 == 3)
	assert_eq(2 * 3, 6)
	assert_eq(1, 1.0, "int and float compare numerically")
	assert_eq([1, 2, 3], [1, 2, 3], "arrays compare by content")
	assert_eq({"a": 1}, {"a": 1}, "dictionaries compare by content")
	assert_ne("a", "b")
	assert_ne(1, "1", "different types are never equal")
	assert_almost_eq(0.1 + 0.2, 0.3, 0.000001)
	assert_almost_eq(Vector2(1.0, 2.0), Vector2(1.0000001, 2.0), 0.00001)
	assert_null(null)
	assert_not_null(self)


func test_failed_asserts_are_recorded() -> void:
	var other: TestCase = TestCase.new()
	assert_false(other.assert_eq(1, 2), "assert returns false on failure")
	other.assert_true(false)
	other.assert_null(0)
	other.fail("explicit")
	var failures: Array[String] = other.get_failures()
	assert_eq(failures.size(), 4)
	assert_true(other.has_failed())
	assert_eq(failures[0], "assert_eq: expected 2 (int), got 1 (int)")
	assert_eq(failures[3], "explicit")
