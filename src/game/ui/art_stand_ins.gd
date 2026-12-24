class_name ArtStandIns
extends RefCounted
## Existing art shown for content whose own art is not drawn yet, so it is visible in the
## game and nothing logs an error: add an entry with the new content, delete it when its art
## is generated. Every lookup prefers the real art: once a file (or atlas key) exists it is
## used without any change here. Now: the Ember Wastes (SPEC 11.6). Static lookups; used by WorldView, StructureLooks, WorldFeedback,
## AnimatedCharacter, FxStrip, TerrainTiles and UiAssets.

const ART: String = "res://assets/placeholder/"
## Art file -> existing file with the same layout.
const FILES: Dictionary[String, String] = {
	ART + "nodes/charred_tree.png": ART + "nodes/pine_tree.png",
	ART + "nodes/obsidian_rock.png": ART + "nodes/ore_iron.png",
	ART + "nodes/sulfur_vent.png": ART + "nodes/ore_copper.png",
	ART + "nodes/fire_flower.png": ART + "nodes/berry_bush.png",
	ART + "nodes/fire_flower_picked.png": ART + "nodes/berry_bush_picked.png",
	ART + "nodes/cactus.png": ART + "nodes/fiber_grass.png",
	ART + "nodes/meteor_rock.png": ART + "nodes/ore_iron.png",
	ART + "structures/alchemist_tower.png": ART + "structures/hermit_cabin.png",
	ART + "structures/fisher_hut.png": ART + "structures/ranger_cabin.png",
	ART + "structures/dragon_nest.png": ART + "structures/troll_lair.png",
}
## Character sheet id -> existing sheet id with the same actions.
const SHEETS: Dictionary[StringName, StringName] = {
	&"fire_slime": &"slime",
	&"ember_imp": &"goblin",
	&"scorpion": &"wolf",
	&"lava_golem": &"forest_troll",
	&"ash_wraith": &"skeleton",
	&"dragon": &"yeti",
}
## terrain.json material or transition set -> existing one.
const TERRAIN: Dictionary[String, String] = {}
## Item icon key -> existing key.
const ITEM_ICONS: Dictionary[StringName, StringName] = {
	&"obsidian": &"coal",
	&"sulfur": &"copper_ore",
	&"fire_petal": &"berries",
	&"cactus_fruit": &"berries",
	&"obsidian_sword": &"iron_sword",
	&"obsidian_axe": &"iron_axe",
	&"obsidian_pickaxe": &"iron_pickaxe",
	&"dragon_scale": &"frost_crystal",
	&"dragon_heart": &"troll_tusk",
	&"dragon_egg": &"pumpkin",
	&"dragon_sword": &"copper_sword",
	&"dragon_armor": &"iron_armor",
	&"cooling_charm": &"ice_gel",
	&"imp_fire": &"ice_boulder",
}
## Map marker key -> existing key.
const MARKERS: Dictionary[StringName, StringName] = {
	&"alchemist": &"hermit",
	&"fisher": &"ranger",
	&"dragon_nest": &"lair",
}


## `path`, or its stand-in while no such file exists.
static func file(path: String) -> String:
	return path if ResourceLoader.exists(path) else FILES.get(path, path)


## Character sheet `id`, or its stand-in while its image does not exist.
static func sheet(id: StringName) -> StringName:
	if ResourceLoader.exists("%schars/%s.png" % [ART, id]):
		return id
	return SHEETS.get(id, id)
