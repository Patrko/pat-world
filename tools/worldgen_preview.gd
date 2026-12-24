extends SceneTree
## Writes a PNG preview of a generated world and prints generation stats.
##
## Usage (from the project root):
##   tools/godot.sh --headless --path . -s tools/worldgen_preview.gd -- --seed=42 [--version=1] [--out=path.png]
##
## 1 px per tile, coloured by terrain; resource nodes are darker dots, dwellings (hermit
## magenta, smith yellow, farmer cyan, ranger orange, alchemist violet, fisher blue) and the boss lairs (troll
## red, ice cave blue, dragon nest orange) bright squares covering
## footprint + margin, spawn a white cross. Default output:
## user://worldgen_seed<N>.png. A relative --out path is relative to the project folder.
## Exit code 1 on bad arguments, a failed save, or a map that misses a constraint.

const TERRAIN_COLORS: Dictionary = {
	Terrain.WATER_DEEP: Color8(32, 56, 110),
	Terrain.WATER_SHALLOW: Color8(64, 112, 170),
	Terrain.SAND: Color8(222, 204, 140),
	Terrain.GRASS: Color8(106, 168, 72),
	Terrain.FOREST: Color8(52, 110, 56),
	Terrain.DIRT: Color8(150, 118, 78),
	Terrain.ROCKY: Color8(140, 136, 128),
	Terrain.SNOW: Color8(228, 240, 255),
	Terrain.ASH: Color8(119, 112, 124),
	Terrain.BASALT: Color8(74, 70, 82),
	Terrain.LAVA: Color8(240, 80, 30),
}
const NODE_COLORS: Dictionary = {
	NodeTypes.OAK_TREE: Color8(28, 72, 30),
	NodeTypes.PINE_TREE: Color8(18, 52, 32),
	NodeTypes.ROCK: Color8(78, 76, 72),
	NodeTypes.COPPER_ROCK: Color8(150, 82, 40),
	NodeTypes.IRON_ROCK: Color8(70, 60, 90),
	NodeTypes.BERRY_BUSH: Color8(120, 30, 60),
	NodeTypes.FIBER_GRASS: Color8(70, 120, 40),
	NodeTypes.CLAY: Color8(160, 100, 70),
	NodeTypes.SNOWY_PINE: Color8(60, 110, 100),
	NodeTypes.SNOWBERRY_BUSH: Color8(200, 60, 90),
	NodeTypes.FROST_CRYSTAL_ROCK: Color8(60, 140, 230),
	NodeTypes.CHARRED_TREE: Color8(30, 26, 32),
	NodeTypes.OBSIDIAN_ROCK: Color8(70, 30, 110),
	NodeTypes.SULFUR_VENT: Color8(220, 210, 60),
	NodeTypes.FIRE_FLOWER: Color8(255, 140, 90),
	NodeTypes.CACTUS: Color8(40, 130, 60),
}
const DWELLING_COLORS: Dictionary = {
	WorldGen.NPC_HERMIT: Color8(255, 0, 255),
	WorldGen.NPC_SMITH: Color8(255, 220, 0),
	WorldGen.NPC_FARMER: Color8(0, 255, 255),
	WorldGen.NPC_RANGER: Color8(255, 140, 0),
	WorldGen.NPC_ALCHEMIST: Color8(140, 60, 255),
	WorldGen.NPC_FISHER: Color8(0, 120, 255),
}
const LAIR_COLORS: Dictionary = {
	WorldGen.LAIR_TROLL: Color8(255, 30, 30),
	WorldGen.LAIR_ICE_CAVE: Color8(30, 60, 255),
	WorldGen.LAIR_DRAGON_NEST: Color8(255, 80, 0),
}
const SPAWN_COLOR: Color = Color8(255, 255, 255)


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	var world_seed: int = 1
	var version: int = WorldGen.CURRENT_VERSION
	var out_path: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed=") and arg.trim_prefix("--seed=").is_valid_int():
			world_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--version=") and WorldGen.is_known_version(arg.trim_prefix("--version=").to_int()):
			version = arg.trim_prefix("--version=").to_int()
		elif arg.begins_with("--out=") and not arg.trim_prefix("--out=").is_empty():
			out_path = arg.trim_prefix("--out=")
		else:
			printerr("Unknown argument: %s (supported: --seed=<int> --version=<int> --out=<path.png>)" % arg)
			return 1
	if out_path.is_empty():
		out_path = "user://worldgen_seed%d.png" % world_seed
	elif not out_path.is_absolute_path():
		out_path = "res://" + out_path

	var start_usec: int = Time.get_ticks_usec()
	var map: WorldMap = WorldGen.generate(world_seed, WorldState.DEFAULT_WIDTH, WorldState.DEFAULT_HEIGHT, version)
	var elapsed_ms: float = (Time.get_ticks_usec() - start_usec) / 1000.0

	var image: Image = _render(map)
	var err: Error = image.save_png(out_path)
	if err != OK:
		printerr("Could not save %s: %s" % [out_path, error_string(err)])
		return 1

	_print_stats(map, elapsed_ms)
	print("Saved %s" % ProjectSettings.globalize_path(out_path))
	return 0 if map.problems.is_empty() else 1


func _render(map: WorldMap) -> Image:
	var image: Image = Image.create_empty(map.width, map.height, false, Image.FORMAT_RGB8)
	for y: int in map.height:
		for x: int in map.width:
			var terrain: int = map.terrain_at(Vector2i(x, y))
			var color: Color = TERRAIN_COLORS.get(terrain, Color.BLACK)
			image.set_pixel(x, y, color)
	for t: Vector2i in map.nodes:
		var node_color: Color = NODE_COLORS.get(map.nodes[t], Color.BLACK)
		image.set_pixelv(t, node_color)
	for npc: StringName in map.dwellings:
		image.fill_rect(map.dwellings[npc].grow(1), DWELLING_COLORS.get(npc, Color.WHITE))
	for id: StringName in map.lairs:
		image.fill_rect(map.lairs[id].grow(1), LAIR_COLORS.get(id, Color.WHITE))
	for d: int in range(-3, 4):
		for p: Vector2i in [map.spawn_tile + Vector2i(d, 0), map.spawn_tile + Vector2i(0, d)]:
			if map.in_bounds(p):
				image.set_pixelv(p, SPAWN_COLOR)
	return image


func _print_stats(map: WorldMap, elapsed_ms: float) -> void:
	var terrain_counts: Array[int] = []
	terrain_counts.resize(Terrain.ALL_COUNT)
	var land: int = 0
	for i: int in map.terrain.size():
		terrain_counts[map.terrain[i]] += 1
		if Terrain.is_land(map.terrain[i]):
			land += 1
	var total: int = map.width * map.height
	print("World seed %d, version %d, %dx%d" % [map.world_seed, map.gen_version, map.width, map.height])
	print("Generated in %.1f ms, attempts: %d" % [elapsed_ms, map.attempts])
	print("Problems: %s" % ("none" if map.problems.is_empty() else "; ".join(map.problems)))
	print("Land: %.1f%% (%d tiles)" % [100.0 * land / total, land])
	var terrain_parts: PackedStringArray = PackedStringArray()
	for t: int in Terrain.GENERATED:
		terrain_parts.append("%s %.1f%%" % [Terrain.name_of(t), 100.0 * terrain_counts[t] / total])
	print("Terrain: %s" % ", ".join(terrain_parts))

	var node_counts: Dictionary[StringName, int] = {}
	for id: StringName in NodeTypes.ids():
		node_counts[id] = 0
	for t: Vector2i in map.nodes:
		node_counts[map.nodes[t]] = node_counts.get(map.nodes[t], 0) + 1
	var node_parts: PackedStringArray = PackedStringArray()
	for id: StringName in node_counts:
		node_parts.append("%s %d" % [id, node_counts[id]])
	print("Nodes (%d): %s" % [map.nodes.size(), ", ".join(node_parts)])

	print("Spawn tile: %s" % map.spawn_tile)
	for npc: StringName in map.dwellings:
		var rect: Rect2i = map.dwellings[npc]
		var others: PackedStringArray = PackedStringArray()
		for other: StringName in map.dwellings:
			if other != npc:
				others.append("%s %.0f" % [other, WorldGen.rect_center(rect).distance_to(
						WorldGen.rect_center(map.dwellings[other]))])
		print("Dwelling %s at %s (%s), %.0f tiles from spawn; to %s" % [npc, rect.position,
				Terrain.name_of(map.terrain_at(rect.position)), WorldGen.distance_to_tile(rect, map.spawn_tile),
				", ".join(others)])
	for id: StringName in map.lairs:
		var rect: Rect2i = map.lairs[id]
		print("Lair \"%s\" at %s, %.0f tiles from spawn, ring %d" % [id, rect.position,
				WorldGen.distance_to_tile(rect, map.spawn_tile),
				map.ring_at(Vector2i(WorldGen.rect_center(rect).floor()))])
