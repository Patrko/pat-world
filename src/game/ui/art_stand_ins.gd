class_name ArtStandIns
extends RefCounted
## Existing art shown for content whose own art is not drawn yet, so it is visible in the
## game and nothing logs an error: add an entry with the new content, delete it when its art
## is generated. Every lookup prefers the real art: once a file (or atlas key) exists it is
## used without any change here. Nothing is missing now: the Ember Wastes have their own art
## since task 38; only their lair's marker goes by another name. Static lookups; used by
## WorldView, StructureLooks, WorldFeedback, AnimatedCharacter, FxStrip, TerrainTiles and
## UiAssets.

const ART: String = "res://assets/placeholder/"
## Art file -> existing file with the same layout.
const FILES: Dictionary[String, String] = {}
## Character sheet id -> existing sheet id with the same actions.
const SHEETS: Dictionary[StringName, StringName] = {}
## terrain.json material or transition set -> existing one.
const TERRAIN: Dictionary[String, String] = {}
## Item icon key -> existing key.
const ITEM_ICONS: Dictionary[StringName, StringName] = {}
## Map marker key -> existing key.
const MARKERS: Dictionary[StringName, StringName] = {
	&"dragon_nest": &"dragon_lair",
}


## `path`, or its stand-in while no such file exists.
static func file(path: String) -> String:
	return path if ResourceLoader.exists(path) else FILES.get(path, path)


## Character sheet `id`, or its stand-in while its image does not exist.
static func sheet(id: StringName) -> StringName:
	if ResourceLoader.exists("%schars/%s.png" % [ART, id]):
		return id
	return SHEETS.get(id, id)
