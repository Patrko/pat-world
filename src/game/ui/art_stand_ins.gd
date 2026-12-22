class_name ArtStandIns
extends RefCounted
## Existing art shown for content whose own art is not drawn yet (the Frozen North, SPEC
## 10.2), so it is visible in the game and nothing logs an error. Every lookup prefers the
## real art: once a file (or atlas key) exists it is used without any change here, and its
## entry can be deleted. Static lookups; used by WorldView, StructureLooks, WorldFeedback,
## AnimatedCharacter, FxStrip, TerrainTiles and UiAssets.

const ART: String = "res://assets/placeholder/"
## Art file -> existing file with the same layout.
const FILES: Dictionary[String, String] = {
	ART + "nodes/snowy_pine.png": ART + "nodes/pine_tree.png",
	ART + "nodes/snowberry_bush.png": ART + "nodes/berry_bush.png",
	ART + "nodes/snowberry_bush_picked.png": ART + "nodes/berry_bush_picked.png",
	ART + "nodes/frost_crystal_rock.png": ART + "nodes/ore_iron.png",
	ART + "structures/ranger_cabin.png": ART + "structures/hermit_cabin.png",
	ART + "structures/ice_cave.png": ART + "structures/troll_lair.png",
	ART + "structures/lantern.png": ART + "structures/torch.png",
	ART + "crops/pumpkin.png": ART + "crops/carrot.png",
	ART + "fx/ice_boulder.png": ART + "fx/goblin_spear.png",
}
## Character sheet id -> existing sheet id with the same actions.
const SHEETS: Dictionary[StringName, StringName] = {
	&"frost_wolf": &"wolf",
	&"ice_slime": &"slime",
	&"frost_archer": &"skeleton",
	&"yeti": &"forest_troll",
}
## terrain.json material or transition set -> existing one.
const TERRAIN: Dictionary[String, String] = {
	"snow": "rocky",
	"snow_over_grass": "rocky_over_grass",
}
## Item icon key -> existing key.
const ITEM_ICONS: Dictionary[StringName, StringName] = {
	&"snowberries": &"berries",
	&"ice_gel": &"slime_gel",
	&"frost_pelt": &"wolf_pelt",
	&"frost_crystal": &"iron_ore",
	&"yeti_horn": &"troll_tusk",
	&"frost_bar": &"iron_bar",
	&"frost_sword": &"iron_sword",
	&"frost_axe": &"iron_axe",
	&"frost_pickaxe": &"iron_pickaxe",
	&"frost_shield": &"iron_shield",
	&"fur_armor": &"leather_armor",
	&"lantern": &"torch",
	&"snowberry_jam": &"health_potion",
	&"hot_stew": &"cooked_meat",
	&"pumpkin": &"carrot",
	&"pumpkin_seeds": &"carrot_seeds",
	&"pumpkin_soup": &"bread",
	&"ice_boulder": &"stone",
}
## Map marker key -> existing key.
const MARKERS: Dictionary[StringName, StringName] = {
	&"ice_cave": &"lair",
	&"ranger": &"hermit",
}


## `path`, or its stand-in while no such file exists.
static func file(path: String) -> String:
	return path if ResourceLoader.exists(path) else FILES.get(path, path)


## Character sheet `id`, or its stand-in while its image does not exist.
static func sheet(id: StringName) -> StringName:
	if ResourceLoader.exists("%schars/%s.png" % [ART, id]):
		return id
	return SHEETS.get(id, id)
