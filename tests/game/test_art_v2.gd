extends TestCase
## The art of version 2.0 (docs/SPEC.md 11): every id of the spec has its picture, and the
## sheets have the size their lookups and sidecars say. A missing file logs an error, which
## fails the test.

const ART: String = "res://assets/placeholder/"
const ITEMS: Array[StringName] = [
	# 11.3 animals, fishing, food
	&"raw_chicken", &"feather", &"egg", &"raw_pork", &"truffle", &"raw_beef", &"milk", &"bucket", &"bucket_water", &"bucket_milk", &"raw_mutton", &"wool",
	&"raw_venison", &"raw_fish", &"saddle", &"dragon_egg", &"roast_chicken", &"pork_chop", &"steak", &"mutton_chop", &"venison_steak", &"cooked_fish",
	&"fried_egg", &"cake", &"omelette", &"fish_stew", &"honey", &"fishing_rod", &"raw_salmon", &"pufferfish", &"golden_fish", &"treasure_map", &"bait",
	&"old_boot", &"feather_arrow",
	# 11.4, 11.5 materials
	&"sapling", &"brick", &"glass", &"sand", &"nails", &"star_shard", &"star_bar", &"shovel",
	# 11.6 Ember Wastes
	&"obsidian", &"sulfur", &"fire_petal", &"cactus_fruit", &"dragon_scale", &"dragon_heart", &"obsidian_sword", &"obsidian_axe", &"obsidian_pickaxe",
	&"dragon_sword", &"dragon_armor", &"cooling_charm",
	# 11.7 events, weapons, potions
	&"moon_chest", &"star_sword", &"star_pickaxe", &"bomb", &"fire_staff", &"ice_staff", &"lightning_staff", &"boomerang", &"war_hammer", &"crossbow",
	&"grapple_hook", &"mana_crystal", &"speed_potion", &"strength_potion", &"fire_potion", &"invisibility_potion", &"giant_potion",
]
const STRUCTURES: Array[StringName] = [
	&"stone_wall", &"brick_wall", &"iron_wall", &"window_wall", &"brick_window", &"hedge", &"stone_floor", &"brick_floor", &"gravel_path", &"carpet_red",
	&"carpet_blue", &"checker_floor", &"stone_door", &"iron_door", &"fence_gate", &"thatch_roof", &"tile_roof", &"table", &"chair", &"bookshelf",
	&"flower_pot", &"painting", &"banner_red", &"banner_blue", &"big_chest", &"barrel", &"armor_stand", &"trophy_troll", &"trophy_yeti", &"trophy_dragon",
	&"scarecrow", &"sprinkler", &"beehive", &"well", &"feeding_trough", &"spike_trap", &"ballista", &"alarm_bell", &"cannon", &"wall_torch",
	&"street_lamp", &"brazier", &"star_lamp", &"teleporter", &"cauldron", &"moon_chest", &"dragon_egg",
]
const ANIMALS: Array[StringName] = [
	&"chicken", &"chicken_baby", &"pig", &"pig_baby", &"cow", &"cow_baby", &"sheep", &"sheep_shorn", &"sheep_baby", &"rabbit", &"deer", &"penguin",
	&"horse", &"horse_saddled", &"horse_baby",
]
const PEOPLE: Array[StringName] = [&"hermit", &"smith", &"farmer", &"ranger", &"trader", &"alchemist", &"fisher"]
## Interface atlases: file -> [cell, keys that must be there].
const UI_ATLASES: Dictionary = {
	"build_tabs": [Vector2i(12, 12), ["walls", "floors", "doors", "roofs", "furniture", "farm", "defence", "light", "other"]],
	"hearts": [Vector2i(9, 9), ["full", "half", "empty"]],
	"effects": [Vector2i(12, 12), ["speed", "strength", "regen", "luck", "fire_proof", "invisible", "giant", "burning", "poisoned", "frozen", "stunned", "wet"]],
	"weather": [Vector2i(12, 12), ["clear", "rain", "storm", "fog", "snow", "ash", "blood_moon", "meteor"]],
	"emotes": [Vector2i(16, 16), ["wave", "exclaim", "sleep", "happy", "angry", "music", "heart", "question", "food"]],
}


func test_every_new_item_and_structure_has_an_icon() -> void:
	for id: StringName in ITEMS + STRUCTURES:
		assert_true(UiAssets.has_item_icon(id), "icon of %s" % id)


func test_every_new_structure_has_a_look_that_fits_its_sheet() -> void:
	for id: StringName in STRUCTURES:
		if StructureLooks.FLOOR_ART.has(id):
			var floor_art: Texture2D = StructureLooks.texture_at(str(StructureLooks.FLOOR_ART[id]))
			assert_eq(floor_art.get_height(), 16, "%s height" % id)
			assert_true(floor_art.get_width() in [16, 256], "%s: one tile or a connection set" % id)
			continue
		if not assert_true(StructureLooks.has_look(id), "%s look" % id):
			continue
		var look: Dictionary = StructureLooks.LOOKS[id]
		var texture: Texture2D = StructureLooks.texture_at(str(look["path"]))
		var frames: int = look["frames"]
		assert_eq(texture.get_width() % frames, 0, "%s frames" % id)
		assert_true(texture.get_width() / float(frames) in [16.0, 24.0], "%s cell" % id)
		if look["kind"] == StructureLooks.KIND_LOOP:
			assert_true(int(look["loop"]) + int(look["loop_frames"]) <= frames, "%s loop" % id)


func test_damage_overlays_have_a_light_and_a_heavy_set() -> void:
	assert_eq((load(ART + "structures/wall_cracks.png") as Texture2D).get_size(), Vector2(32 * 16, 16))
	assert_eq((load(ART + "structures/door_cracks.png") as Texture2D).get_size(), Vector2(8 * 16, 16))


func test_animals_have_every_action_in_four_directions() -> void:
	for id: StringName in ANIMALS:
		var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(id)
		if not assert_not_null(sheet, "sheet %s" % id):
			continue
		for dir: String in ["down", "left", "right", "up"]:
			for action: Array in [["idle", 2], ["walk", 4], ["hurt", 1], ["eat", 2]]:
				assert_eq(sheet.frames.get_frame_count(StringName("%s_%s" % [action[0], dir])), int(action[1]), "%s %s %s" % [id, action[0], dir])


func test_pets_and_new_people_have_their_sheets() -> void:
	for want: Array in [[&"wolf_tame", "walk_left"], [&"wolf_tame", "sit_down"], [&"wolf_tame", "attack_up"], [&"baby_dragon", "fly_right"],
			[&"baby_dragon", "idle_down"], [&"baby_dragon", "sit_left"], [&"alchemist", "talk_down"], [&"fisher", "walk_up"]]:
		var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(want[0])
		if assert_not_null(sheet, "sheet %s" % want[0]):
			assert_true(sheet.frames.has_animation(StringName(str(want[1]))), "%s has %s" % want)


func test_saddled_horse_tells_where_the_rider_sits() -> void:
	var data: Dictionary = (load(ART + "chars/horse_saddled.json") as JSON).data
	var rider: Dictionary = data["rider"]
	var mount: Texture2D = load(ART + "chars/horse_saddled.png")
	var over: Texture2D = load(ART + str(rider["over"]))
	assert_eq(over.get_size(), mount.get_size(), "the over sheet has the mount's cells")
	for dir: String in ["down", "left", "right", "up"]:
		var offsets: Array = rider["offset"][dir]
		assert_eq(offsets.size(), int(data["columns"]), "one seat per frame, %s" % dir)
	for i: int in int(data["columns"]):
		var left: Array = rider["offset"]["left"][i]
		var right: Array = rider["offset"]["right"][i]
		assert_eq(int(left[0]), -int(right[0]), "mirrored")
		assert_eq(int(left[1]), int(right[1]), "same height")


func test_everybody_has_a_portrait_strip() -> void:
	var data: Dictionary = (load(ART + "portraits/portraits.json") as JSON).data
	var faces: Dictionary = data["frames"]
	for face: String in ["neutral", "blink", "happy", "grumpy", "talk"]:
		assert_true(faces.has(face), face)
	for id: StringName in PEOPLE:
		var strip: Texture2D = load("%sportraits/%s.png" % [ART, id])
		assert_eq(strip.get_size(), Vector2(32 * faces.size(), 32), "%s" % id)


func test_new_people_have_a_home_and_a_marker() -> void:
	for id: StringName in [&"alchemist", &"fisher"]:
		assert_true(WorldView.DWELLING_ART.has(id), "home of %s" % id)
		assert_true(ResourceLoader.exists(str(WorldView.DWELLING_ART[id])), "home of %s" % id)
	for key: StringName in [&"alchemist", &"fisher", &"treasure", &"pet", &"ping", &"horse", &"teleporter", &"dragon_lair"]:
		assert_true(UiAssets.has_map_marker(key), "marker %s" % key)
	for key: StringName in [&"skill_whirlwind", &"skill_meteor_strike", &"skill_shadow_step"]:
		assert_not_null(UiAssets.skill_icon(key), "%s" % key)


func test_interface_atlases_name_their_cells() -> void:
	for id: String in UI_ATLASES:
		var cell: Vector2i = UI_ATLASES[id][0]
		var keys: Array = UI_ATLASES[id][1]
		var data: Dictionary = (load("%sui/%s.json" % [ART, id]) as JSON).data
		var atlas: Texture2D = load("%sui/%s.png" % [ART, id])
		assert_eq(atlas.get_size(), Vector2(cell.x * keys.size(), cell.y), id)
		for i: int in keys.size():
			var at: Array = data["icons"][keys[i]]
			assert_eq(int(at[0]), i, "%s %s" % [id, keys[i]])
