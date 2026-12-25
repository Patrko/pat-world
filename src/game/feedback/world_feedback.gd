class_name WorldFeedback
extends Node
## Task 14: world feedback animation, built by main.gd (setup()). Listens to GameServer
## events and animates what WorldView, GroundItemsView and the player view already
## draw; never changes state or rule timing.
##
## - Gathering: node_hit wobbles the node 2 px (FeedbackRules.wobble_px, 0.2 s; 1 px on
##   gather_failed) and throws chips away from the player (FeedbackRules.hit_chips: wood +
##   leaf for axe nodes, stone (+ ore) for pickaxe nodes, leaf + berry / grass / clay
##   by drops). node_depleted: a felled tree's ghost squashes down, leans away and fades
##   over the stump, shedding leaves; a mined rock's ghost crumbles flat into stone
##   chips; a picked bush shakes out leaves and berries; anything else poofs into chips
##   (all with a dust puff). node_regrown: grow pop (0.6 -> 1.1 -> 1.0) and a few
##   rising sparkles. Gathered items only show as text (their icons flying from a rock
##   read as the rock sliding away).
## - Items: GroundItemsView hops new items and pulls pickable ones toward the player;
##   its picked_up icons fly into the player and sparkle. Items gained from harvesting
##   fly from the crop. "+N <item>" lines (FeedbackRules.gain_lines)
##   float above the player in the muted "+N XP" style (DamageNumbers stacking).
## - Structures: structure_placed: dust puff + squash-stretch; structure_removed: puff +
##   the old look shrinking out (ghost); door_toggled: 1 px squash (the door art has
##   only closed/open frames); chest_opened (local player): the chest's "open" frame
##   with a 1 px lid pop, held while the chest panel is open, closed again (1 px squash)
##   when PanelManager.panel_changed leaves it.
## - Farming: tile_tilled: dirt puff + clods; crop_planted: a seed drops, then the crop
##   pops; crop_watered: 4 droplets; can_refilled: splash; crop_grew: grow pop, delayed
##   by FeedbackRules.stagger_delay() rings from the player (a day start ripples),
##   holding the old frame until it pops; off-screen crops skip it; crop_harvested: the
##   ripe crop's ghost pops up and fades (a reharvestable crop also pops).
## - Campfires at night (LightLayer.darkness_at >= EMBER_MIN_DARKNESS): 1 px embers
##   rising from on-screen campfires, at most EMBER_CAP alive.
## - Co-op (task 27b): chips fly away from the player who acts, as drawn (feet_of()); texts,
##   flying items and the open chest are only for the local player.
## Everything is pooled (ChipParticles, FxSprites, SpriteEffects): nothing allocates per
## frame in steady state. `process_usec` / `ember_usec` hold the last frame's cost
## (the particle pools are advanced from here, so it includes them).

const MAX_CHIPS: int = 256
const EMBER_CAP: int = 40
const GHOSTS: int = 8
const FX_SPRITES: int = 24
const EMBER_MIN_DARKNESS: float = 0.35
## Open fires that throw embers.
const EMBER_FIRES: Array[StringName] = [&"campfire", &"brazier"]
const EMBER_INTERVAL: Vector2 = Vector2(0.22, 0.5)
const CHIP_GRAVITY: float = 320.0
const HIT_CHIPS: int = 5
const DUST_FX: StringName = &"dust_puff"
const SPLASH_FX: StringName = &"water_splash"
const FLY_STAGGER_SECONDS: float = 0.06
const MAX_FLYERS_PER_GAIN: int = 3
const TEXT_LIFE_SECONDS: float = 1.0
const TEXT_RISE_PX: float = 10.0
const TILE: int = WorldMap.TILE_SIZE

## Palette (tools/gen_placeholder_art.gd) per chip kind.
const CHIP_COLORS: Dictionary = {
	# Pat World palette (SPEC 9.1), names in the comments.
	FeedbackRules.CHIP_WOOD: [Color("b8703a"), Color("e0954a"), Color("8a4a26")], # WOOD, WOOD_HI, WOOD_LO
	FeedbackRules.CHIP_LEAF: [Color("4cc04a"), Color("96e650"), Color("24883e")], # LEAF, LEAF_HI, LEAF_LO
	FeedbackRules.CHIP_STONE: [Color("8c9cc8"), Color("cdd8f5"), Color("7d88a0")], # STONE, STONE_HI, ROCK
	FeedbackRules.CHIP_BRICK: [Color("c4543c"), Color("ec8a60"), Color("8e3230")], # BRICK, BRICK_HI, BRICK_LO
	FeedbackRules.CHIP_BERRY: [Color("ff3d5a"), Color("c02a3a")], # BERRY, RED_LO
	FeedbackRules.CHIP_GRASS: [Color("b8c84a"), Color("58b848"), Color("46a040")], # OLIVE, GRASS, GRASS_LO
	FeedbackRules.CHIP_CLAY: [Color("e8a078"), Color("d08848")], # SKIN_LO (clay), DIRT
	FeedbackRules.CHIP_COPPER: [Color("e0703a"), Color("8c9cc8")], # COPPER, STONE
	FeedbackRules.CHIP_IRON: [Color("b8c8e0"), Color("8c9cc8")], # STEEL, STONE
	FeedbackRules.CHIP_DIRT: [Color("d08848"), Color("9a5a30"), Color("5a2e1a")], # DIRT, DIRT_LO, UMBER
	FeedbackRules.CHIP_SEED: [Color("e0b058"), Color("d9b98a")], # SAND_LO, TAN
	FeedbackRules.CHIP_WATER: [Color("5cc4f5"), Color("2a82e0")], # WATER_HI, WATER
	FeedbackRules.CHIP_EMBER: [Color("ffd23f"), Color("ff8a1f"), Color("ffa62b")], # GOLD, ORANGE, AMBER
	FeedbackRules.CHIP_SPARK: [Color("fff6e0"), Color("ffd23f")], # CREAM, GOLD
}
## 2x2 chip art (assets/placeholder/fx/chip_<kind>.png) used for some chips.
const CHIP_ART: Dictionary = {
	FeedbackRules.CHIP_WOOD: "res://assets/placeholder/fx/chip_wood.png",
	FeedbackRules.CHIP_LEAF: "res://assets/placeholder/fx/chip_leaf.png",
	FeedbackRules.CHIP_STONE: "res://assets/placeholder/fx/chip_stone.png",
}

var world_view: WorldView = null
var player_view: PlayerView = null
var ground_items: GroundItemsView = null
var numbers: DamageNumbers = null
## The PanelManager. Only a Node here: with its class the main menu, whose backdrop uses this
## script, would have to load every panel of the game before it shows.
var panels: Node = null
var camera: Camera2D = null
var player_id: int = GameServer.local_player_id
## The other players' views (co-op); null = none.
var others: RemotePlayersView = null

var chips: ChipParticles = null
var embers: ChipParticles = null
var ghosts: FxSprites = null
var fx: FxSprites = null
var effects: SpriteEffects = null
var fx_layer: Node2D = null
## Tiles whose piece was destroyed: its old look crumbles instead of shrinking
## (StructureFeedback sets it before structure_removed comes).
var collapsing: Dictionary[Vector2i, bool] = {}
## Last frame's cost in microseconds (whole _process / embers part).
var process_usec: int = 0
var ember_usec: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _chip_tex: Dictionary[StringName, int] = {}
var _node_textures: Dictionary[StringName, Texture2D] = {}
var _campfires: Array[Vector2i] = []
var _ember_timers: PackedFloat32Array = PackedFloat32Array()
var _chest_open: bool = false
var _chest_tile: Vector2i = Vector2i.ZERO
## Where items gained this tick come from (node / crop tile centre), per source.
var _gain_origin: Vector2 = Vector2.ZERO
var _gain_origin_tick: int = -1
## The tick whose gathered items are told by another view (quiet_gather()).
var _quiet_tick: int = -1
## Who hit a node last, and where: a depleted node falls away from that player.
var _hit_tile: Vector2i = Vector2i(-1, -1)
var _hit_by: int = 0
var _connected: bool = false


func _init() -> void:
	name = "WorldFeedback"
	_rng.seed = 14


## Builds the pools under `p_world_view` and wires the views. Call once, before or
## after adding this node to the tree.
func setup(p_world_view: WorldView, p_player_view: PlayerView, p_ground_items: GroundItemsView,
		p_numbers: DamageNumbers, p_panels: Node, p_camera: Camera2D) -> void:
	world_view = p_world_view
	player_view = p_player_view
	ground_items = p_ground_items
	numbers = p_numbers
	panels = p_panels
	camera = p_camera
	if player_view != null and player_view.controller != null:
		player_id = player_view.controller.player_id
	fx_layer = Node2D.new()
	fx_layer.name = "FeedbackFx"
	fx_layer.z_index = 1
	world_view.add_child(fx_layer)
	chips = ChipParticles.new(MAX_CHIPS, false)
	chips.set_process(false)
	fx_layer.add_child(chips)
	for kind: StringName in CHIP_ART:
		var tex: Texture2D = load(str(CHIP_ART[kind])) as Texture2D
		if tex != null:
			_chip_tex[kind] = chips.add_texture(tex)
	embers = ChipParticles.new(EMBER_CAP, true)
	embers.name = "Embers"
	embers.set_process(false)
	fx_layer.add_child(embers)
	ghosts = FxSprites.new(world_view.entities_root, GHOSTS)
	fx = FxSprites.new(fx_layer, FX_SPRITES)
	fx.target_point = _player_chest
	effects = SpriteEffects.new(_lookup)
	if ground_items != null:
		ground_items.player_id = player_id
		ground_items.picked_up.connect(_on_picked_up)
	if panels != null:
		panels.connect(&"panel_changed", _on_panel_changed)
	rebuild_campfires()
	if is_inside_tree():
		_connect()


func _ready() -> void:
	_connect()


func _exit_tree() -> void:
	if not _connected:
		return
	_connected = false
	GameServer.node_hit.disconnect(_on_node_hit)
	GameServer.node_depleted.disconnect(_on_node_depleted)
	GameServer.node_regrown.disconnect(_on_node_regrown)
	GameServer.gather_failed.disconnect(_on_gather_failed)
	GameServer.event.disconnect(_on_event)
	GameServer.structure_placed.disconnect(_on_structure_placed)
	GameServer.structure_removed.disconnect(_on_structure_removed)
	GameServer.door_toggled.disconnect(_on_door_toggled)
	GameServer.chest_opened.disconnect(_on_chest_opened)
	GameServer.tile_tilled.disconnect(_on_tile_tilled)
	GameServer.crop_planted.disconnect(_on_crop_planted)
	GameServer.crop_watered.disconnect(_on_crop_watered)
	GameServer.crop_grew.disconnect(_on_crop_grew)
	GameServer.crop_harvested.disconnect(_on_crop_harvested)
	GameServer.can_refilled.disconnect(_on_can_refilled)


func _connect() -> void:
	if _connected or world_view == null:
		return
	_connected = true
	GameServer.node_hit.connect(_on_node_hit)
	GameServer.node_depleted.connect(_on_node_depleted)
	GameServer.node_regrown.connect(_on_node_regrown)
	GameServer.gather_failed.connect(_on_gather_failed)
	GameServer.event.connect(_on_event)
	GameServer.structure_placed.connect(_on_structure_placed)
	GameServer.structure_removed.connect(_on_structure_removed)
	GameServer.door_toggled.connect(_on_door_toggled)
	GameServer.chest_opened.connect(_on_chest_opened)
	GameServer.tile_tilled.connect(_on_tile_tilled)
	GameServer.crop_planted.connect(_on_crop_planted)
	GameServer.crop_watered.connect(_on_crop_watered)
	GameServer.crop_grew.connect(_on_crop_grew)
	GameServer.crop_harvested.connect(_on_crop_harvested)
	GameServer.can_refilled.connect(_on_can_refilled)


func _process(delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	effects.advance(delta)
	chips.advance(delta)
	ghosts.advance(delta)
	fx.advance(delta)
	if _chest_open:
		var chest: Sprite2D = world_view.structure_sprite(_chest_tile)
		var lid: int = _lid_frame(_chest_tile)
		if chest != null and lid >= 0 and chest.frame != lid:
			chest.frame = lid
	var ember_start: int = Time.get_ticks_usec()
	embers.advance(delta)
	_update_embers(delta)
	ember_usec = Time.get_ticks_usec() - ember_start
	process_usec = Time.get_ticks_usec() - start


## Campfire tiles from the world's structures (call after loading; events keep it).
func rebuild_campfires() -> void:
	_campfires.clear()
	if world_view == null or world_view.world == null:
		_ember_timers.resize(0)
		return
	for tile: Vector2i in world_view.world.structures:
		if world_view.world.structure_id_at(tile) in EMBER_FIRES and not Campfires.is_out(world_view.world, tile):
			_campfires.append(tile)
	_ember_timers.resize(_campfires.size())
	for i: int in _campfires.size():
		_ember_timers[i] = _rng.randf_range(0.0, EMBER_INTERVAL.y)


func campfire_count() -> int:
	return _campfires.size()


## World rect the camera shows.
func view_rect() -> Rect2:
	var size: Vector2 = world_view.get_viewport_rect().size if world_view.is_inside_tree() else Vector2(480, 270)
	var center: Vector2 = camera.get_screen_center_position() if camera != null and camera.is_inside_tree() \
			else _player_feet()
	if camera != null:
		size /= camera.zoom
	return Rect2(center - size * 0.5, size)


# --- Particles ---

## Throws `count` chips of `kinds` (first = 3 of 4) from `at`, mostly toward `dir`,
## landing around `floor_y`.
func burst(kinds: Array[StringName], at: Vector2, dir: int, count: int, floor_y: float,
		speed: float = 1.0, both_sides: bool = false, gravity: float = CHIP_GRAVITY) -> void:
	if kinds.is_empty():
		return
	for i: int in count:
		var kind: StringName = kinds[0] if kinds.size() == 1 or i % 4 != 3 else kinds[1 + i % (kinds.size() - 1)]
		var side: int = dir
		if both_sides:
			side = 1 if i % 2 == 0 else -1
		elif _rng.randf() < 0.2:
			side = -dir
		var vx: float = side * _rng.randf_range(20.0, 60.0) * speed
		if side != dir and not both_sides:
			vx *= 0.35
		var vel: Vector2 = Vector2(vx, -_rng.randf_range(40.0, 78.0) * speed)
		var start: Vector2 = at + Vector2(_rng.randf_range(-2.0, 2.0), _rng.randf_range(-2.0, 2.0))
		var landing: float = floor_y - _rng.randf_range(0.0, 4.0)
		_chip(kind, start, vel, _rng.randf_range(0.3, 0.42), gravity, landing)


func _chip(kind: StringName, at: Vector2, vel: Vector2, life: float, gravity: float, floor_y: float) -> void:
	var colors: Array = CHIP_COLORS.get(kind, CHIP_COLORS[FeedbackRules.CHIP_LEAF])
	var color: Color = colors[_rng.randi_range(0, colors.size() - 1)]
	var tex: int = -1
	if _chip_tex.has(kind) and _rng.randf() < 0.35:
		tex = _chip_tex[kind]
	var size: Vector2 = Vector2(2, 1) if _rng.randf() < 0.3 else Vector2.ONE
	chips.spawn(at, vel, life, gravity, floor_y, color, size, tex)


## A few sparkles of `kind` rising around `at`.
func sparkles(kind: StringName, at: Vector2, count: int) -> void:
	var colors: Array = CHIP_COLORS.get(kind, CHIP_COLORS[FeedbackRules.CHIP_SPARK])
	for i: int in count:
		var p: Vector2 = at + Vector2(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 2.0))
		var vel: Vector2 = Vector2(_rng.randf_range(-4.0, 4.0), -_rng.randf_range(10.0, 20.0))
		chips.spawn(p, vel, _rng.randf_range(0.35, 0.5), 0.0, ChipParticles.NO_FLOOR,
				colors[i % colors.size()], Vector2.ONE)


func _update_embers(delta: float) -> void:
	if _campfires.is_empty() or embers == null:
		return
	var state: GameState = GameServer.state
	if state == null:
		return
	if LightLayer.darkness_at(float(state.clock.tick_in_day)) < EMBER_MIN_DARKNESS:
		return
	var view: Rect2 = view_rect()
	var colors: Array = CHIP_COLORS[FeedbackRules.CHIP_EMBER]
	for i: int in _campfires.size():
		var left: float = _ember_timers[i] - delta
		if left > 0.0:
			_ember_timers[i] = left
			continue
		_ember_timers[i] = _rng.randf_range(EMBER_INTERVAL.x, EMBER_INTERVAL.y)
		var tile: Vector2i = _campfires[i]
		if embers.alive >= EMBER_CAP or not FeedbackRules.tile_on_screen(tile, view):
			continue
		var at: Vector2 = Vector2(tile.x * TILE + 8 + _rng.randi_range(-3, 3), (tile.y + 1) * TILE - 8)
		var vel: Vector2 = Vector2(_rng.randf_range(-5.0, 5.0), -_rng.randf_range(12.0, 22.0))
		embers.spawn(at, vel, _rng.randf_range(0.6, 1.0), -6.0, ChipParticles.NO_FLOOR,
				colors[_rng.randi_range(0, colors.size() - 1)], Vector2.ONE)


# --- Helpers ---

func _lookup(target: int, tile: Vector2i) -> Sprite2D:
	match target:
		SpriteEffects.TARGET_NODE:
			return world_view.node_sprite(tile)
		SpriteEffects.TARGET_STRUCTURE:
			return world_view.structure_sprite(tile)
		SpriteEffects.TARGET_CROP:
			return world_view.crop_sprite(tile)
	return null


func _player_feet() -> Vector2:
	return Interaction.feet_center(player_view.position) if player_view != null else Vector2.ZERO


## Feet centre of player `id` as drawn; the local player's for one who is not shown.
func feet_of(id: int) -> Vector2:
	if not _is_me(id) and others != null and others.view_of(id) != null:
		return Interaction.feet_center(others.view_of(id).position)
	return _player_feet()


## Where flying icons go: the drawn player's chest.
func _player_chest() -> Vector2:
	if player_view == null:
		return Vector2.ZERO
	return player_view.position - Vector2(0, 8)


func _is_me(id: int) -> bool:
	return id == player_id


static func tile_center(tile: Vector2i) -> Vector2:
	return Vector2(tile * TILE) + Vector2(8, 8)


## Offset (px, whole) from the tile centre up to the middle of a tree's canopy for a
## sprite `height` px tall standing on the tile's bottom edge: the canopy fills about
## the top 70 %, so its middle sits 35 % down from the sprite top (oak 32x37: -16,
## pine 24x34: -14).
static func canopy_y(height: int) -> int:
	var top: int = (TILE >> 1) - height
	return top + roundi(0.35 * float(height))


func _node_texture(node_id: StringName) -> Texture2D:
	if not _node_textures.has(node_id):
		var path: String = WorldView.NODE_ART.get(node_id, "")
		_node_textures[node_id] = load(ArtStandIns.file(path)) as Texture2D if not path.is_empty() else null
	return _node_textures[node_id]


## Sort point and offset of a WorldView sprite of `size` standing bottom-centre on
## `tile` (sorting at the top edge when `walkable`).
static func placement(tile: Vector2i, size: Vector2i, walkable: bool) -> Array[Vector2]:
	var center_x: int = tile.x * TILE + (TILE >> 1)
	var top_left: Vector2i = Vector2i(center_x - (size.x >> 1), (tile.y + 1) * TILE - size.y)
	var sort_point: Vector2i = Vector2i(center_x, (tile.y if walkable else tile.y + 1) * TILE)
	var out: Array[Vector2] = [Vector2(sort_point), Vector2(top_left - sort_point)]
	return out


func _texts(items: Dictionary) -> void:
	if numbers == null or player_view == null:
		return
	var head: float = float(player_view.head_height()) if player_view.visual != null else 16.0
	var anchor: Vector2 = player_view.position - Vector2(0, head + 2.0)
	for line: String in FeedbackRules.gain_lines(items):
		numbers.add_text(line, DamageNumbers.MUTED, anchor, TEXT_LIFE_SECONDS, TEXT_RISE_PX)


func _fly_items(items: Dictionary, from: Vector2) -> void:
	var n: int = 0
	for key: Variant in items:
		if n >= MAX_FLYERS_PER_GAIN:
			break
		var def: ItemDef = ContentDB.item(StringName(str(key)))
		if def == null:
			continue
		fx.fly(UiAssets.item_icon(def.icon), from, n * FLY_STAGGER_SECONDS)
		n += 1


# --- Gathering ---

func _on_node_hit(hit_by: int, tile: Vector2i, node_id: StringName, _hits_taken: int, _hits_needed: int) -> void:
	_hit_tile = tile
	_hit_by = hit_by
	node_hit_fx(tile, node_id, hit_by)


## Wobble + chips of player `hit_by`'s hit on node `node_id` on `tile` (also the bench's
## entry point).
func node_hit_fx(tile: Vector2i, node_id: StringName, hit_by: int = player_id) -> void:
	var def: NodeDef = ContentDB.node(node_id)
	var center: Vector2 = tile_center(tile)
	var dir: int = FeedbackRules.away_sign(center.x, feet_of(hit_by).x)
	effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_WOBBLE, 0.0, dir)
	var at: Vector2 = center + Vector2(dir * 3, -2 if NodeTypes.is_tree(node_id) else 0)
	burst(FeedbackRules.hit_chips(def), at, dir, HIT_CHIPS, float((tile.y + 1) * TILE))


func _on_gather_failed(tried_by: int, tile: Vector2i, _reason: String) -> void:
	var dir: int = FeedbackRules.away_sign(tile_center(tile).x, feet_of(tried_by).x)
	effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_WOBBLE_WEAK, 0.0, dir)


func _on_node_depleted(tile: Vector2i, node_id: StringName, _depleted_to: StringName) -> void:
	node_depleted_fx(tile, node_id)


## Fell / crumble / pick / poof of node `node_id` on `tile`.
func node_depleted_fx(tile: Vector2i, node_id: StringName) -> void:
	effects.stop(SpriteEffects.TARGET_NODE, tile)
	var def: NodeDef = ContentDB.node(node_id)
	var center: Vector2 = tile_center(tile)
	var dir: int = FeedbackRules.away_sign(center.x, feet_of(_hit_by if tile == _hit_tile else player_id).x)
	var floor_y: float = float((tile.y + 1) * TILE)
	var kinds: Array[StringName] = FeedbackRules.deplete_chips(def)
	var tex: Texture2D = _node_texture(node_id)
	var walkable: bool = def != null and not def.blocks_movement
	var place: Array[Vector2] = []
	if tex != null:
		place = placement(tile, Vector2i(tex.get_size()), walkable)
	match FeedbackRules.deplete_style(def):
		FeedbackRules.DEPLETE_FELL:
			if tex != null:
				ghosts.ghost(FxSprites.GHOST_FALL, tex, 1, 0, place[0], place[1], dir)
			var canopy: float = float(canopy_y(tex.get_height() if tex != null else 2 * TILE))
			burst(kinds, center + Vector2(dir * 2, canopy), dir, 10, floor_y, 0.7, true, 220.0)
			fx.strip(DUST_FX, center + Vector2(0, 4))
		FeedbackRules.DEPLETE_CRUMBLE:
			if tex != null:
				ghosts.ghost(FxSprites.GHOST_CRUMBLE, tex, 1, 0, place[0], place[1], dir)
			burst(kinds, center + Vector2(0, 2), dir, 12, floor_y, 1.0, true)
			fx.strip(DUST_FX, center + Vector2(0, 3))
		FeedbackRules.DEPLETE_PICK:
			effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_WOBBLE, 0.0, dir)
			burst(kinds, center, dir, 8, floor_y, 0.9, true)
		_:
			if tex != null:
				ghosts.ghost(FxSprites.GHOST_CRUMBLE, tex, 1, 0, place[0], place[1], dir)
			burst(kinds, center + Vector2(0, 2), dir, 6, floor_y, 0.8, true)
			fx.strip(DUST_FX, center + Vector2(0, 3))


func _on_node_regrown(tile: Vector2i, node_id: StringName) -> void:
	effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_POP)
	var def: NodeDef = ContentDB.node(node_id)
	var kind: StringName = FeedbackRules.CHIP_SPARK if def != null and def.tool_kind == &"pickaxe" \
			else FeedbackRules.CHIP_LEAF
	var top: float = -2.0
	if NodeTypes.is_tree(node_id):
		var tex: Texture2D = _node_texture(node_id)
		top = float(canopy_y(tex.get_height() if tex != null else 2 * TILE))
	sparkles(kind, tile_center(tile) + Vector2(0, top), 4)


# --- Items ---

func _on_event(e: GameEvent) -> void:
	if e.type == &"campfire_out" or e.type == &"campfire_lit":
		rebuild_campfires()
	if e.type != &"items_gained" or not _is_me(e.player_id):
		return
	var items: Dictionary = SerialUtil.to_dict(e.data.get("items"))
	var source: String = str(e.data.get("source", ""))
	match source:
		"pickup":
			if ground_items != null:
				ground_items.note_pickup(items)
			_texts(items)
		"gather", "structure":
			if _quiet_tick != _tick():
				_texts(items)
		"harvest":
			_texts(items)
			if _gain_origin_tick == _tick():
				_fly_items(items, _gain_origin)


## What the local player harvests in this tick comes from `at` (an animal): its icons fly
## from there.
func gain_from(at: Vector2) -> void:
	_gain_origin = at
	_gain_origin_tick = _tick()


## FishingView tells what was caught, when the fish has landed: no line for it here.
func quiet_gather() -> void:
	_quiet_tick = _tick()


## "+N <item>" lines above the local player now.
func show_gains(items: Dictionary) -> void:
	_texts(items)


func _on_picked_up(_item_id: StringName, at: Vector2, texture: Texture2D) -> void:
	fx.fly(texture, at)


func _tick() -> int:
	return GameServer.state.tick if GameServer.state != null else -1


# --- Structures ---

func _on_structure_placed(_player_id: int, tile: Vector2i, id: StringName) -> void:
	fx.strip(DUST_FX, tile_center(tile) + Vector2(0, 4))
	if StructureLooks.has_look(id) and not _is_roof(id):
		effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_PLACE)
	if id in EMBER_FIRES:
		rebuild_campfires()


func _on_structure_removed(removed_by: int, tile: Vector2i, id: StringName) -> void:
	effects.stop(SpriteEffects.TARGET_STRUCTURE, tile)
	fx.strip(DUST_FX, tile_center(tile) + Vector2(0, 4))
	# An egg that is gone without anybody taking it has hatched (OutdoorFeedback).
	var hatched: bool = id == Pets.EGG and removed_by == 0
	if StructureLooks.has_look(id) and world_view.world != null and not hatched:
		var look: Dictionary = StructureLooks.LOOKS[id]
		var def: StructureDef = ContentDB.structure(id)
		var group: StringName = &"" if def == null else def.connect_group
		var mask: int = WorldChanges.connect_mask(world_view.world, tile, group)
		if _is_roof(id):
			mask = RoofsView.mask_of(world_view.world.roofs, tile, id)
		var frame: int = StructureLooks.frame_for(id, mask, false, 0, tile) if def == null \
				else StructureFrames.new_frame(world_view.world, tile, def, mask)
		var tex: Texture2D = StructureLooks.texture_at(str(look["path"]))
		var frames: int = maxi(int(look["frames"]), 1)
		@warning_ignore("integer_division")
		var cell: Vector2i = Vector2i(tex.get_width() / frames, tex.get_height())
		var sort_point: Vector2 = Vector2(tile.x * TILE + (TILE >> 1), (tile.y + 1) * TILE)
		var offset: Vector2 = Vector2(-(cell.x >> 1), -cell.y)
		if _is_roof(id):
			offset += RoofsView.DRAW_OFFSET
		ghosts.ghost(FxSprites.GHOST_CRUMBLE if collapsing.has(tile) else FxSprites.GHOST_SHRINK, tex, frames, frame,
				sort_point, offset)
	collapsing.erase(tile)
	if _chest_open and tile == _chest_tile:
		_chest_open = false
	if id in EMBER_FIRES:
		rebuild_campfires()


static func _is_roof(id: StringName) -> bool:
	var def: StructureDef = ContentDB.structure(id)
	return def != null and def.is_roof()


## The frame with the lid open of the container on `tile`, -1 when it has none (a ballista).
func _lid_frame(tile: Vector2i) -> int:
	return -1 if world_view.world == null else StructureFrames.open_frame(world_view.world.structure_id_at(tile))


func _on_door_toggled(tile: Vector2i, _open: bool) -> void:
	effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_SQUASH)


func _on_chest_opened(opened_by: int, tile: Vector2i) -> void:
	if not _is_me(opened_by):
		return
	_chest_open = true
	_chest_tile = tile
	var chest: Sprite2D = world_view.structure_sprite(tile)
	if chest != null and _lid_frame(tile) >= 0:
		chest.frame = _lid_frame(tile)
	effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_STRETCH)


func _on_panel_changed(panel: StringName) -> void:
	if not _chest_open or panel == PanelRules.CHEST:
		return
	close_chest()


## Shows the open chest closed again (1 px squash).
func close_chest() -> void:
	if not _chest_open:
		return
	_chest_open = false
	var chest: Sprite2D = world_view.structure_sprite(_chest_tile)
	if chest != null and _lid_frame(_chest_tile) >= 0:
		chest.frame = 0
	effects.start(SpriteEffects.TARGET_STRUCTURE, _chest_tile, SpriteEffects.FX_SQUASH)


func is_chest_open() -> bool:
	return _chest_open


# --- Farming ---

func _on_tile_tilled(tilled_by: int, tile: Vector2i) -> void:
	var center: Vector2 = tile_center(tile)
	fx.strip(DUST_FX, center + Vector2(0, 2))
	var kinds: Array[StringName] = [FeedbackRules.CHIP_DIRT]
	burst(kinds, center + Vector2(0, 2), FeedbackRules.away_sign(center.x, feet_of(tilled_by).x), 5,
			center.y + 6.0, 0.7, true)


func _on_crop_planted(_player_id: int, tile: Vector2i, _crop_id: StringName) -> void:
	var center: Vector2 = tile_center(tile)
	var colors: Array = CHIP_COLORS[FeedbackRules.CHIP_SEED]
	chips.spawn(center + Vector2(0, -9), Vector2(0, 10), 0.32, 420.0, center.y + 2.0, colors[0], Vector2.ONE)
	chips.spawn(center + Vector2(1, -11), Vector2(0, 10), 0.3, 420.0, center.y + 3.0, colors[1], Vector2.ONE)
	# The seed lands after ~0.15 s, then the sprout pops.
	effects.start(SpriteEffects.TARGET_CROP, tile, SpriteEffects.FX_POP, 0.15)


func _on_crop_watered(watered_by: int, tile: Vector2i, _crop_id: StringName, _uses_left: int) -> void:
	var center: Vector2 = tile_center(tile)
	var colors: Array = CHIP_COLORS[FeedbackRules.CHIP_WATER]
	var from_x: float = signf(feet_of(watered_by).x - center.x) * 3.0
	for i: int in 4:
		var at: Vector2 = center + Vector2(from_x + _rng.randf_range(-3.0, 3.0), -10.0 - _rng.randf_range(0.0, 3.0))
		var vel: Vector2 = Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-15.0, 0.0))
		chips.spawn(at, vel, 0.4, 360.0, center.y + _rng.randf_range(-2.0, 4.0), colors[i % colors.size()],
				Vector2(1, 2) if i % 2 == 0 else Vector2.ONE)


func _on_can_refilled(_player_id: int, tile: Vector2i) -> void:
	fx.strip(SPLASH_FX, tile_center(tile))


func _on_crop_grew(tile: Vector2i, crop_id: StringName, stage: int) -> void:
	var sprite: Sprite2D = world_view.crop_sprite(tile)
	if sprite == null or not FeedbackRules.tile_on_screen(tile, view_rect()):
		return
	var def: CropDef = ContentDB.crop(crop_id)
	var hold: int = -1
	if def != null and stage > 0:
		hold = WorldChanges.crop_frame(stage - 1, def.stages, sprite.hframes)
	var delay: float = FeedbackRules.stagger_delay(tile, WorldMap.world_to_tile(_player_feet()))
	effects.start(SpriteEffects.TARGET_CROP, tile, SpriteEffects.FX_POP, delay, 1, hold, sprite.frame)
	if delay > 0.0 and hold >= 0:
		sprite.frame = hold


func _on_crop_harvested(harvested_by: int, tile: Vector2i, crop_id: StringName, removed: bool) -> void:
	if _is_me(harvested_by):
		_gain_origin = tile_center(tile)
		_gain_origin_tick = _tick()
	var def: CropDef = ContentDB.crop(crop_id)
	if def != null and WorldView.CROP_ART.has(crop_id):
		var tex: Texture2D = load(ArtStandIns.file(str(WorldView.CROP_ART[crop_id]))) as Texture2D
		if tex != null:
			@warning_ignore("integer_division")
			var frames: int = maxi(tex.get_width() / TILE, 1)
			var place: Array[Vector2] = placement(tile, Vector2i(TILE, tex.get_height()), true)
			ghosts.ghost(FxSprites.GHOST_HARVEST, tex, frames,
					WorldChanges.crop_frame(def.stages - 1, def.stages, frames), place[0], place[1])
	if not removed:
		effects.start(SpriteEffects.TARGET_CROP, tile, SpriteEffects.FX_POP, 0.1)
	var kinds: Array[StringName] = [FeedbackRules.CHIP_LEAF]
	burst(kinds, tile_center(tile), 1, 3, float((tile.y + 1) * TILE) - 2.0, 0.6, true)
