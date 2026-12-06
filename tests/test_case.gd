extends RefCounted
## Base for test suites. Methods named test_* are run by tests/run.gd.

var errors: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		errors.append(msg)
