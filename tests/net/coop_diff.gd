class_name CoopDiff
extends RefCounted
## Where two dictionaries of a state differ, for the co-op tests. Static.


## Appends the paths at which `a` and `b` differ (values, their types and the order of keys) to
## `out`, at most 40: "entities/12/ai/state: 1 / 2".
static func find(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if out.size() >= 40:
		return
	if typeof(a) != typeof(b):
		out.append("%s: %s (%s) / %s (%s)" % [path, _short(a), type_string(typeof(a)), _short(b), type_string(typeof(b))])
	elif a is Dictionary:
		var one: Dictionary = a
		var two: Dictionary = b
		for key: Variant in one:
			if not two.has(key):
				out.append("%s/%s: %s / missing" % [path, key, _short(one[key])])
			else:
				find(one[key], two[key], "%s/%s" % [path, key], out)
		for key: Variant in two:
			if not one.has(key):
				out.append("%s/%s: missing / %s" % [path, key, _short(two[key])])
		if one.size() == two.size() and one.keys() != two.keys() and out.is_empty():
			out.append("%s: other order of keys: %s / %s" % [path, _short(one.keys()), _short(two.keys())])
	elif a is Array:
		var first: Array = a
		var second: Array = b
		if first.size() != second.size():
			out.append("%s: %d / %d entries: %s / %s" % [path, first.size(), second.size(), _short(first), _short(second)])
			return
		for i: int in first.size():
			find(first[i], second[i], "%s/%d" % [path, i], out)
	elif not is_same(a, b) and var_to_bytes(a) != var_to_bytes(b):
		out.append("%s: %s / %s" % [path, _short(a), _short(b)])


static func _short(value: Variant) -> String:
	return var_to_str(value).replace("\n", " ").left(160)
