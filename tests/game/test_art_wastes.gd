extends TestCase
## The second half of the art of version 2.0 (docs/SPEC.md 11.6, 11.7): the Ember Wastes,
## their creatures, the dragon, weather and effects. Every picture is there, has the size
## its table says and every frame has something on it. A missing file logs an error, which
## fails the test.

const ART: String = "res://assets/placeholder/"
const WASTES_MATERIALS: Array[String] = ["ash", "basalt", "lava"]
const WASTES_SETS: Array[Array] = [["ash_over_grass", "ash", "grass"], ["basalt_over_ash", "basalt", "ash"], ["lava_over_basalt", "lava", "basalt"]]
## One still picture each (WorldView draws the whole image).
const NODES: Array[String] = ["charred_tree", "obsidian_rock", "obsidian_rock_picked", "sulfur_vent", "sulfur_vent_picked", "fire_flower", "fire_flower_picked",
	"cactus", "cactus_picked", "meteor_rock", "meteor_rock_picked", "stump_oak", "stump_pine", "stump_snowy_pine", "stump_charred"]
## Enemy sheet -> actions it needs.
const CREATURES: Dictionary[StringName, Array] = {
	&"fire_slime": [&"idle", &"move", &"attack", &"hurt"],
	&"fire_slime_small": [&"idle", &"move", &"attack", &"hurt"],
	&"ember_imp": [&"idle", &"walk", &"attack", &"hurt"],
	&"scorpion": [&"idle", &"walk", &"attack", &"hurt"],
	&"ash_wraith": [&"idle", &"walk", &"attack", &"hurt"],
	&"lava_golem": [&"idle", &"walk", &"attack_a", &"attack_b", &"smash", &"quake", &"hurt"],
	&"dragon": [&"idle", &"walk", &"attack_a", &"attack_b", &"claw", &"tail", &"breath", &"shockwave", &"takeoff", &"fly", &"fireball", &"land", &"summon",
		&"roar", &"hurt", &"death"],
}
const BODY_EFFECTS: Array[String] = ["burning", "poisoned", "frozen", "stunned", "wet"]
const ELITES: Array[String] = ["giant", "swift", "burning", "frozen", "vampire", "explosive", "golden"]
## Flying things with one frame per direction, in the layout of fx/arrow.png.
const FLYING: Array[String] = ["imp_fire", "fire_staff", "ice_staff", "star_sword", "crossbow_bolt", "grapple_hook"]
const OTHER_EFFECTS: Array[String] = ["fire_breath", "burning_ground", "fireball", "fireball_hit", "explosion", "meteor", "meteor_trail", "meteor_hit", "crater",
	"quake", "shock_wave", "ember", "warning_fill", "warning_circle_24", "warning_circle_36", "warning_circle_60", "warning_cone", "lightning_bolt",
	"lightning_flash", "lightning_hit", "rain_drop", "rain_splash", "snow_flake", "ash_flake", "fog", "puddle", "chain_link", "chain_arc", "bomb", "boomerang",
	"ice_hit", "hammer_slam", "whirlwind", "shadow_step", "shadow_smoke", "heal_sparkle", "spawn_smoke", "dragon_shadow"]


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ART + path))


func _image(path: String) -> Image:
	return (load(ART + path) as Texture2D).get_image()


func test_wastes_ground_is_in_the_terrain_atlas() -> void:
	var info: Dictionary = _json("terrain/terrain.json")
	var size: Vector2i = _image("terrain/terrain.png").get_size() / 16
	var tiles: Dictionary = info["tiles"]
	for tile: String in tiles:
		var at: Array = tiles[tile]
		assert_true(int(at[0]) < size.x and int(at[1]) < size.y, "%s lies in the atlas" % tile)
	for material: String in WASTES_MATERIALS:
		assert_true((info["patterns"] as Dictionary).has(material) or (info["variants"] as Dictionary).has(material), "%s has base tiles" % material)
	for want: Array in WASTES_SETS:
		var set_info: Dictionary = info["transitions"][want[0]]
		assert_eq(str(set_info["upper"]), str(want[1]))
		assert_eq(str(set_info["lower"]), str(want[2]))
		for mask: int in range(1, 16):
			assert_true(tiles.has("%s_%d" % [want[0], mask]), "%s mask %d" % [want[0], mask])


func test_lava_moves_in_four_steps() -> void:
	var info: Dictionary = _json("terrain/terrain.json")
	var animations: Dictionary = info["animations"]
	for mask: int in range(1, 15):
		assert_eq((animations["lava_over_basalt_%d" % mask] as Array).size(), 4, "edge %d" % mask)
	for variant: String in info["variants"]["lava"]:
		var found: bool = false
		for key: String in animations:
			var steps: Array = animations[key]
			if steps[0] == variant:
				found = steps.size() == 4
		assert_true(found, "%s moves" % variant)


func test_nodes_are_one_still_picture() -> void:
	for id: String in NODES:
		var image: Image = _image("nodes/%s.png" % id)
		assert_true(image.get_width() in [16, 24, 32], "%s width %d" % [id, image.get_width()])
		assert_true(image.get_height() in [16, 20, 24, 32, 44], "%s height %d" % [id, image.get_height()])
		assert_false(image.is_invisible(), id)
	assert_false(_image("structures/dragon_nest.png").is_invisible(), "dragon nest")
	assert_eq(_image("nodes/sulfur_vent_steam.png").get_width(), _image("nodes/sulfur_vent.png").get_width() * 4, "steam")
	assert_eq(_image("nodes/meteor_rock_glow.png").get_width(), _image("nodes/meteor_rock.png").get_width() * 4, "glow")


func test_creatures_have_their_actions() -> void:
	for id: StringName in CREATURES:
		assert_eq(ArtStandIns.sheet(id), id, "%s has its own sheet" % id)
		var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(id)
		if not assert_not_null(sheet, "sheet %s" % id):
			continue
		for action: StringName in CREATURES[id]:
			assert_true(sheet.has_action(action), "%s %s" % [id, action])


func test_every_attack_starts_with_a_wind_up_and_strikes() -> void:
	for id: StringName in CREATURES:
		var info: Dictionary = _json("chars/%s.json" % id)
		for action: String in ["attack", "attack_a", "attack_b", "breath", "fireball", "shockwave"]:
			if (info["actions"] as Dictionary).has(action):
				assert_true(int(info["actions"][action][1]) >= 2, "%s %s" % [id, action])


func test_every_cell_of_a_creature_is_drawn() -> void:
	for id: StringName in CREATURES:
		var info: Dictionary = _json("chars/%s.json" % id)
		var image: Image = _image("chars/%s.png" % id)
		var columns: int = int(info["columns"])
		var rows: int = (info["rows"] as Array).size()
		var cell: Vector2i = Vector2i(image.get_width() / columns, image.get_height() / rows)
		assert_eq(cell * Vector2i(columns, rows), image.get_size(), "%s cells" % id)
		for y: int in rows:
			for x: int in columns:
				assert_false(image.get_region(Rect2i(Vector2i(x, y) * cell, cell)).is_invisible(), "%s cell %d, %d" % [id, x, y])


func test_effect_table_fits_its_pictures() -> void:
	var table: Dictionary = _json("fx/fx.json")["fx"]
	for id: String in FLYING + OTHER_EFFECTS:
		assert_true(table.has(id), "effect %s" % id)
	for id: String in table:
		var e: Dictionary = table[id]
		var image: Image = _image(str(e["image"]))
		var cell: Vector2i = Vector2i(int(e["cell"][0]), int(e["cell"][1]))
		var frames: int = int(e["frames"])
		var columns: int = int(e.get("columns", frames))
		assert_eq(image.get_size(), Vector2i(cell.x * columns, cell.y * int(e.get("rows", 1))), "%s size" % id)
		assert_true(Rect2i(Vector2i.ZERO, cell).has_point(Vector2i(int(e["anchor"][0]), int(e["anchor"][1]))), "%s anchor" % id)
		if e.has("frame_names"):
			assert_eq((e["frame_names"] as Array).size(), frames, "%s names" % id)
		for i: int in frames:
			@warning_ignore("integer_division")
			var at: Vector2i = Vector2i(i % columns, i / columns) * cell
			assert_false(image.get_region(Rect2i(at, cell)).is_invisible(), "%s frame %d" % [id, i])


func test_flying_things_fit_the_projectile_view() -> void:
	for id: String in FLYING:
		assert_eq(_image("fx/%s.png" % id).get_size(), Vector2i(128, 16), id)


func test_effects_on_a_body_come_in_two_sizes() -> void:
	var table: Dictionary = _json("fx/fx.json")["fx"]
	var ids: Array[String] = []
	for id: String in BODY_EFFECTS:
		ids.append("status_" + id)
	for id: String in ELITES:
		ids.append("elite_" + id)
	for id: String in ids:
		if assert_true(table.has(id) and table.has(id + "_big"), id):
			assert_eq(int(table[id]["body"]), 16, id)
			assert_eq(int(table[id + "_big"]["body"]), 32, id)
			assert_true(bool(table[id]["loop"]), "%s loops" % id)


## Danger areas have any radius and angle: the fill has no seam and no outline of its own.
func test_warning_fill_tiles_without_a_seam() -> void:
	var image: Image = _image("fx/warning_fill.png")
	for frame: int in 4:
		for y: int in 16:
			for x: int in 16:
				assert_true(image.get_pixel(frame * 16 + x, y).a > 0.0, "covered")
				var next: Color = image.get_pixel(frame * 16 + (x + 1) % 16, posmod(y - 1, 16))
				assert_eq(image.get_pixel(frame * 16 + x, y), next, "the stripes run on over every edge")


func test_warning_shapes_keep_their_radius() -> void:
	var table: Dictionary = _json("fx/fx.json")["fx"]
	for radius: int in [24, 36, 60]:
		var e: Dictionary = table["warning_circle_%d" % radius]
		assert_eq(int(e["radius"]), radius)
		var middle: Vector2i = Vector2i(int(e["anchor"][0]), int(e["anchor"][1]))
		var used: Rect2i = _image(str(e["image"])).get_region(Rect2i(0, 0, int(e["cell"][0]), int(e["cell"][1]))).get_used_rect()
		for side: int in [middle.x - used.position.x, middle.y - used.position.y, used.end.x - middle.x, used.end.y - middle.y]:
			assert_true(absi(side - radius) <= 1, "radius %d, drawn %d" % [radius, side])


func test_kill_streak_and_blood_moon_name_their_frames() -> void:
	var streak: Image = _image("ui/streak.png")
	assert_eq(streak.get_size(), Vector2i(8 * 40, 28))
	assert_eq(_image("ui/blood_moon.png").get_size(), Vector2i(4 * 24, 24))
	var icons: Dictionary = _json("ui/streak.json")["icons"]
	for key: String in ["x2", "x3", "x4", "x5", "x2_flash", "x3_flash", "x4_flash", "x5_flash"]:
		assert_true(icons.has(key), key)


func test_nothing_of_the_wastes_uses_a_stand_in() -> void:
	assert_true(ArtStandIns.FILES.is_empty() and ArtStandIns.SHEETS.is_empty() and ArtStandIns.TERRAIN.is_empty() and ArtStandIns.ITEM_ICONS.is_empty())
	assert_true(UiAssets.has_item_icon(&"imp_fire"), "icon of the imp's fire")
	assert_true(UiAssets.has_map_marker(ArtStandIns.MARKERS[&"dragon_nest"]), "marker of the nest")
