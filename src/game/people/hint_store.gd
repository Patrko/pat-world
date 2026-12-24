class_name HintStore
extends RefCounted
## Which tutorial hints this player has seen, per world, in a small file of its own on this
## computer (a ConfigFile: section = world, key = hint). It is no part of the world: a friend
## in the same world has their own. Static only.

## Dev scenes and tests put another file here.
static var path: String = "user://hints.cfg"


static func load_seen(world: String) -> Dictionary[StringName, bool]:
	var out: Dictionary[StringName, bool] = {}
	var cfg: ConfigFile = ConfigFile.new()
	if world.is_empty() or cfg.load(path) != OK or not cfg.has_section(world):
		return out
	for key: String in cfg.get_section_keys(world):
		if HintRules.TEXTS.has(StringName(key)):
			out[StringName(key)] = true
	return out


## Writes `seen` for `world`; the other worlds in the file stay.
static func save_seen(world: String, seen: Dictionary[StringName, bool]) -> void:
	if world.is_empty():
		return
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	for id: StringName in seen:
		cfg.set_value(world, String(id), true)
	if cfg.save(path) != OK:
		push_warning("HintStore: cannot write %s" % path)


## The name of a world in the file: the save's slug with the world seed, or the seed alone
## for a friend's world; "" for a world that is not saved (dev scenes), which gets no hints.
static func world_key(slug: String, world_seed: int, is_client: bool) -> String:
	if is_client:
		return "friend_%d" % world_seed
	return "" if slug.is_empty() else "%s_%d" % [slug, world_seed]
