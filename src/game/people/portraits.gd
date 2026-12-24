class_name Portraits
extends RefCounted
## The faces of the people for the talk and trade windows (SPEC 11.11): 32x32 pictures
## assets/placeholder/portraits/<npc id>.png, one row of FRAMES. Cached. Static only.

const PATH: String = "res://assets/placeholder/portraits/%s.png"
const CELL: int = 32
const NEUTRAL: StringName = &"neutral"
const BLINK: StringName = &"blink"
const HAPPY: StringName = &"happy"
const GRUMPY: StringName = &"grumpy"
const TALK: StringName = &"talk"
const FRAMES: Array[StringName] = [NEUTRAL, BLINK, HAPPY, GRUMPY, TALK]

static var _cache: Dictionary[String, AtlasTexture] = {}


static func has(npc_id: StringName) -> bool:
	return not npc_id.is_empty() and ResourceLoader.exists(PATH % npc_id)


## Picture `frame` (one of FRAMES) of NPC `npc_id`, or null when it has none.
static func texture(npc_id: StringName, frame: StringName) -> AtlasTexture:
	var key: String = "%s/%s" % [npc_id, frame]
	if _cache.has(key):
		return _cache[key]
	if not has(npc_id):
		return null
	var out: AtlasTexture = AtlasTexture.new()
	out.atlas = load(PATH % npc_id) as Texture2D
	out.region = Rect2(maxi(FRAMES.find(frame), 0) * CELL, 0, CELL, CELL)
	_cache[key] = out
	return out
