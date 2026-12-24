class_name UpdateStore
extends RefCounted
## What the updater remembers between starts, in user://updates.json (SPEC 11.2): when it
## last asked for the newest release and the answer (checked again on every use, so the file
## can never bring in an address or a size that ReleaseInfo refuses), and the update that is
## being put in place. Only this one file; worlds and settings are never touched. A missing
## or broken file is the same as an empty one, and a failed write only means asking again.

const DEFAULT_PATH: String = "user://updates.json"
## Ask at most this often.
const CHECK_INTERVAL_SECONDS: int = 30 * 60
const MAX_FILE_LENGTH: int = 4 * 1024 * 1024
const KEY_CHECKED: String = "checked"
const KEY_ANSWER: String = "answer"
const KEY_PENDING: String = "pending"

var path: String = DEFAULT_PATH


## The update that was started: which exe, from and to which version, and its notes.
class Pending extends RefCounted:
	var exe_path: String = ""
	var from_version: String = ""
	var to_version: String = ""
	var notes: String = ""


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


## True when the last answer is CHECK_INTERVAL_SECONDS old (or from the future: the clock
## was changed) at `now` (Unix seconds).
func is_check_due(now: int) -> bool:
	var data: Dictionary = _read()
	if not data.has(KEY_CHECKED):
		return true
	var age: int = now - _int(data[KEY_CHECKED])
	return age < 0 or age >= CHECK_INTERVAL_SECONDS


## The last answer of the API; "" for none.
func last_answer() -> String:
	return _text(_read(), KEY_ANSWER)


## Keeps that the API answered at `now`; an empty `answer` (it refused) keeps the old one.
func remember_check(now: int, answer: String) -> void:
	var data: Dictionary = _read()
	data[KEY_CHECKED] = now
	if not answer.is_empty():
		data[KEY_ANSWER] = answer
	_write(data)


func set_pending(pending: Pending) -> bool:
	var data: Dictionary = _read()
	data[KEY_PENDING] = {
		"exe": pending.exe_path,
		"from": pending.from_version,
		"to": pending.to_version,
		"notes": pending.notes.left(ReleaseNotes.MAX_LENGTH),
	}
	return _write(data)


## The update started for the exe at `exe_path`, or null.
func pending_for(exe_path: String) -> Pending:
	var value: Variant = _read().get(KEY_PENDING)
	if not value is Dictionary:
		return null
	var data: Dictionary = value
	var out: Pending = Pending.new()
	out.exe_path = _text(data, "exe")
	out.from_version = _text(data, "from")
	out.to_version = _text(data, "to")
	out.notes = _text(data, "notes")
	return out if not out.exe_path.is_empty() and out.exe_path.to_lower() == exe_path.to_lower() else null


func clear_pending() -> void:
	var data: Dictionary = _read()
	if data.erase(KEY_PENDING):
		_write(data)


func _read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_LENGTH:
		return {}
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var json: JSON = JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data


func _write(data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	return file.store_string(JSON.stringify(data))


static func _text(data: Dictionary, key: String) -> String:
	var value: Variant = data.get(key)
	return value if value is String else ""


static func _int(value: Variant) -> int:
	return int(value) if (value is float or value is int) and is_finite(float(value)) else 0
