class_name OutdoorFeedback
extends Node
## Effects of version 2.0's outdoor events (SPEC 11.3, 11.4), next to WorldFeedback, whose
## pools it uses: stumps (chips and a wobble per hit, crumbling when dug out), saplings
## (planted with a puff of earth, dug out with leaves), a treasure (TreasurePop) and the
## hatching of an egg (shell pieces, the empty shell for a moment). Listens to
## GameServer.event (on_event(), called directly by tests). View only.

const SHELL_COLORS: Array[Color] = [Color("f0501e"), Color("ffb43c"), Color("a8281c"), Color("fff0a0")]
const SHELL_CHIPS: int = 16
const SHELL_SECONDS: float = 1.6
const SHELL_FADE_SECONDS: float = 0.5

var feedback: WorldFeedback = null


func _init() -> void:
	name = "OutdoorFeedback"


func _ready() -> void:
	GameServer.event.connect(on_event)


func _exit_tree() -> void:
	if GameServer.event.is_connected(on_event):
		GameServer.event.disconnect(on_event)


func on_event(e: GameEvent) -> void:
	if feedback == null or not e.data.get("tile") is Vector2i:
		return
	var tile: Vector2i = e.data["tile"]
	var center: Vector2 = WorldFeedback.tile_center(tile)
	var floor_y: float = float((tile.y + 1) * WorldMap.TILE_SIZE)
	match e.type:
		&"stump_hit":
			var dir: int = FeedbackRules.away_sign(center.x, feedback.feet_of(e.player_id).x)
			feedback.effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_WOBBLE, 0.0, dir)
			feedback.burst([FeedbackRules.CHIP_WOOD], center + Vector2(dir * 2, 0), dir, WorldFeedback.HIT_CHIPS + 1, floor_y)
		&"stump_removed":
			feedback.effects.stop(SpriteEffects.TARGET_NODE, tile)
			_stump_ghost(tile, SerialUtil.to_string_name(e.data.get("node_id")))
			feedback.burst([FeedbackRules.CHIP_WOOD, FeedbackRules.CHIP_DIRT], center + Vector2(0, 2), 1, 12, floor_y, 1.0, true)
			feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(0, 3))
		&"sapling_planted":
			feedback.effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_POP)
			feedback.burst([FeedbackRules.CHIP_DIRT], center + Vector2(0, 3), 1, 6, floor_y, 0.6, true)
			feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(0, 5))
		&"sapling_removed":
			feedback.effects.stop(SpriteEffects.TARGET_NODE, tile)
			feedback.burst([FeedbackRules.CHIP_LEAF, FeedbackRules.CHIP_DIRT], center, 1, 9, floor_y, 0.8, true)
			feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(0, 4))
		&"treasure_found":
			_treasure(tile, center, e)
		&"egg_hatched":
			_hatch(tile, center)
		&"egg_warm":
			if SerialUtil.to_bool(e.data.get("warm"), false):
				feedback.sparkles(FeedbackRules.CHIP_EMBER, center, 6)


func _stump_ghost(tile: Vector2i, node_id: StringName) -> void:
	var texture: Texture2D = load(WorldView.stump_art(node_id)) as Texture2D
	if texture == null:
		return
	var place: Array[Vector2] = WorldFeedback.placement(tile, Vector2i(texture.get_size()), true)
	feedback.ghosts.ghost(FxSprites.GHOST_CRUMBLE, texture, 1, 0, place[0], place[1])


func _treasure(tile: Vector2i, center: Vector2, e: GameEvent) -> void:
	feedback.burst([FeedbackRules.CHIP_DIRT], center + Vector2(0, 2), 1, 16, center.y + 9.0, 1.2, true)
	feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(-5, 3))
	feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(5, 4))
	TreasurePop.spawn(feedback.world_view.entities_root, tile, SerialUtil.to_dict(e.data.get("items")),
			feedback if e.player_id == feedback.player_id else null)


func _hatch(tile: Vector2i, center: Vector2) -> void:
	for i: int in SHELL_CHIPS:
		var angle: float = PI + PI * (float(i) + 0.5) / float(SHELL_CHIPS)
		var velocity: Vector2 = Vector2.from_angle(angle) * (46.0 + 11.0 * float(i % 4))
		feedback.chips.spawn(center + Vector2(0, -4), velocity, 0.5 + 0.05 * float(i % 3), 260.0,
				center.y + 7.0 - float(i % 3), SHELL_COLORS[i % SHELL_COLORS.size()], Vector2(2, 2))
	feedback.fx.strip(&"pickup_sparkle", center + Vector2(0, -6))
	feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(0, 4))
	if AccessOptions.allows_flashing():
		ArcFlash.ring(feedback.fx_layer, center + Vector2(0, -2), 4.0, 22.0, SHELL_COLORS[1], 2.0, 0.35)
	var shell: Sprite2D = Sprite2D.new()
	shell.name = "EggShell"
	StructureLooks.apply(shell, Pets.EGG, tile, AnimalLooks.EGG_HATCHED)
	# Under the little dragon, which stands on the same tile.
	shell.position.y -= 4.0
	shell.offset.y += 4.0
	feedback.world_view.entities_root.add_child(shell)
	if not shell.is_inside_tree():
		return
	var tween: Tween = shell.create_tween()
	tween.tween_interval(SHELL_SECONDS)
	tween.tween_property(shell, "modulate:a", 0.0, SHELL_FADE_SECONDS)
	tween.tween_callback(shell.queue_free)
