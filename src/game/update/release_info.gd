class_name ReleaseInfo
extends RefCounted
## One release of the game, read from the answer of GitHub's "latest release" API and
## checked completely (SPEC 11.2). Pure. parse() always gives an object; use it only when
## is_valid(), otherwise `problem` says what was wrong.
##
## Asked for: a release that is out (no draft or pre-release), a tag "v<n>.<n>.<n>", exactly
## one uploaded file with the exact name, a whole size between the limits of the source, a
## SHA-256 digest "sha256:<64 hex digits>", and exactly the address the file of that tag has
## in the configured repository.

const NOT_JSON: StringName = &"not_json"
const NOT_OUT: StringName = &"not_out"
const BAD_TAG: StringName = &"bad_tag"
const NO_FILE: StringName = &"no_file"
const BAD_SIZE: StringName = &"bad_size"
const BAD_DIGEST: StringName = &"bad_digest"
const BAD_URL: StringName = &"bad_url"
const TAG_PREFIX: String = "v"
const DIGEST_PREFIX: String = "sha256:"
const DIGEST_LENGTH: int = 64
const HEX: String = "0123456789abcdef"
## The most characters of an answer that are looked at.
const MAX_JSON_LENGTH: int = 1024 * 1024

## What was wrong (the constants above); &"" when everything is right.
var problem: StringName = &""
var version: String = ""
var tag: String = ""
## Size of the file in bytes.
var size: int = 0
## SHA-256 of the file: 64 lower-case hex digits.
var digest: String = ""
var url: String = ""
## What is new, as plain text (ReleaseNotes).
var notes: String = ""


func is_valid() -> bool:
	return problem.is_empty()


## Reads the answer `text` of `source` (class comment).
static func parse(text: String, source: UpdateSource) -> ReleaseInfo:
	var out: ReleaseInfo = ReleaseInfo.new()
	out.problem = out._read(text, source)
	return out


func _read(text: String, source: UpdateSource) -> StringName:
	var json: JSON = JSON.new()
	if text.length() > MAX_JSON_LENGTH or json.parse(text) != OK or not json.data is Dictionary:
		return NOT_JSON
	var data: Dictionary = json.data
	if data.get("draft", false) != false or data.get("prerelease", false) != false:
		return NOT_OUT
	var tag_value: Variant = data.get("tag_name")
	if not tag_value is String or not is_tag(tag_value as String):
		return BAD_TAG
	tag = tag_value
	version = tag.trim_prefix(TAG_PREFIX)
	var file: Dictionary = _find_file(data.get("assets"))
	if file.is_empty():
		return NO_FILE
	size = _whole(file.get("size"))
	if size < source.min_size() or size > source.max_size():
		return BAD_SIZE
	var digest_value: Variant = file.get("digest")
	if not digest_value is String or not is_digest(digest_value as String):
		return BAD_DIGEST
	digest = (digest_value as String).trim_prefix(DIGEST_PREFIX).to_lower()
	var url_value: Variant = file.get("browser_download_url")
	if not url_value is String or url_value != source.asset_url(tag):
		return BAD_URL
	url = url_value
	var body: Variant = data.get("body")
	notes = ReleaseNotes.plain(body as String) if body is String else ""
	return &""


## True for "v2.1.0" (VersionCompare: three plain numbers).
static func is_tag(text: String) -> bool:
	return text.begins_with(TAG_PREFIX) and VersionCompare.is_release_version(text.substr(TAG_PREFIX.length()))


## True for "sha256:" and 64 hex digits.
static func is_digest(text: String) -> bool:
	if not text.begins_with(DIGEST_PREFIX):
		return false
	var hex: String = text.substr(DIGEST_PREFIX.length()).to_lower()
	if hex.length() != DIGEST_LENGTH:
		return false
	for i: int in hex.length():
		if not HEX.contains(hex[i]):
			return false
	return true


## The one uploaded file with the exact name; empty with none or more than one.
static func _find_file(assets: Variant) -> Dictionary:
	var found: Dictionary = {}
	if not assets is Array:
		return found
	for asset: Variant in assets as Array:
		if not asset is Dictionary:
			continue
		var file: Dictionary = asset
		var name_value: Variant = file.get("name")
		if not name_value is String or name_value != UpdateSource.ASSET_NAME:
			continue
		var upload_state: Variant = file.get("state", "uploaded")
		if not found.is_empty() or not upload_state is String or upload_state != "uploaded":
			return {}
		found = file
	return found


## A JSON number as a whole number; -1 for anything else.
static func _whole(value: Variant) -> int:
	if not (value is float or value is int):
		return -1
	var number: float = float(value)
	if not is_finite(number) or number < 0.0 or number > 1e15 or number != floorf(number):
		return -1
	return int(number)
