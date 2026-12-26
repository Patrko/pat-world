class_name WhatsNew
extends RefCounted
## What came with each version of the game, for "What's New" in the main menu (SPEC 11.2):
## data/whats_new.json, newest first, so it is there without internet too. The same words go
## into the notes of the release on GitHub (docs/BUILD.md). Static only.

const PATH: String = "res://data/whats_new.json"
const EARLIER: String = "Version %s"


## [{"version": "2.1.0", "notes": ["...", ...]}, ...], newest first; empty when unreadable.
static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Array:
		for entry: Variant in parsed as Array:
			if entry is Dictionary:
				out.append(entry as Dictionary)
	return out


## The newest version in the list.
static func version() -> String:
	var all: Array[Dictionary] = entries()
	return "" if all.is_empty() else str(all[0].get("version", ""))


## Everything as plain text: the points of the newest version, then the earlier versions,
## each under its number.
static func text() -> String:
	var out: PackedStringArray = PackedStringArray()
	for entry: Dictionary in entries():
		if not out.is_empty():
			out.append("")
			out.append(EARLIER % str(entry.get("version", "")))
		var notes: Variant = entry.get("notes")
		if notes is Array:
			for note: Variant in notes as Array:
				out.append(ReleaseNotes.BULLET + str(note))
	return "\n".join(out)
