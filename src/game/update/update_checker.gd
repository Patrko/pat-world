class_name UpdateChecker
extends Node
## Asks the GitHub API for the newest release (SPEC 11.2), without ever making the menu wait
## (HTTPRequest without a thread: its thread would make leaving the menu wait for a silent
## server) and without a word when it fails. One request at a time;
## how often is UpdateStore's business. No redirects: only the configured repository answers.

## The request ended. `reached`: a server answered (so it counts for the time limit);
## `answer`: the body of a good answer, else "".
signal finished(reached: bool, answer: String)

const HEADERS: PackedStringArray = [
	"User-Agent: PatWorld",
	"Accept: application/vnd.github+json",
]
const TIMEOUT_SECONDS: float = 15.0
const HTTP_OK: int = 200

var _http: HTTPRequest = null
var _checking: bool = false


func _init() -> void:
	name = "UpdateChecker"
	_http = HTTPRequest.new()
	_http.max_redirects = 0
	_http.timeout = TIMEOUT_SECONDS
	_http.body_size_limit = ReleaseInfo.MAX_JSON_LENGTH
	_http.request_completed.connect(_on_completed)
	add_child(_http)


func is_checking() -> bool:
	return _checking


## Asks `source`. False when it could not start or is asking already.
func start(source: UpdateSource) -> bool:
	if _checking or not is_inside_tree():
		return false
	_checking = _http.request(source.latest_release_url(), HEADERS) == OK
	return _checking


func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _checking:
		return
	_checking = false
	var good: bool = result == HTTPRequest.RESULT_SUCCESS and code == HTTP_OK
	finished.emit(code > 0, body.get_string_from_utf8() if good else "")
