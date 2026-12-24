class_name StructureFeedback
extends Node
## What building, damage and the working pieces look and feel like (SPEC 11.5), next to
## WorldFeedback, whose particles, sprites and pools it uses:
## - a new floor or roof tile pops in (walls and furniture: WorldFeedback);
## - structure_damaged: the piece shakes away from the blow and chips of its material fly;
##   structure_destroyed: it crumbles in a cloud; structure_repaired: sparkles;
## - trap_triggered: the piece jumps; turret_fired: recoil, and smoke at a cannon's mouth;
##   alarm_rang: rings of sound; sprinkler_watered: drops; structure_collected: the honey
##   flies to the player;
## - player_teleported: rings in the pad's colour at both ends;
## - explosion: a ring as wide as the blast, sparks, smoke and a shake of the screen; the
##   flash only when the player allows flashing (AccessOptions);
## - sand_dug: a puff of sand;
## - health bars (StructureBars).
## Everything only for what is on the screen. It also says why E or the hammer did nothing
## where the player could not know (a teleporter without a partner). View only.

const POPS: int = 12
## Edge of a tile popping in, per STEP seconds.
const POP_SIZES: Array[int] = [22, 20, 18, 17]
const POP_STEP: float = 0.035
const SAND_KINDS: Array[StringName] = [FeedbackRules.CHIP_SEED]
const EXPLOSION_SECONDS: float = 0.35
const EXPLOSION_COLOR: Color = Color("ff8a1f")
const EXPLOSION_CORE: Color = Color("fff6e0")
const EXPLOSION_SHAKE_PX: int = 3
const EXPLOSION_SHAKE_SECONDS: float = 0.25
## Farther than this from the player an explosion shakes nothing.
const EXPLOSION_SHAKE_REACH: float = 260.0
const RING_COLOR: Color = Color("ffd23f")

## Command type -> {core reason: what the player reads}.
const HINTS: Dictionary[StringName, Dictionary] = {
	&"interact": {
		"needs a second teleporter of this colour": "Build a second teleporter first",
		"teleporter is recharging": "The teleporter needs a moment",
		"no room on the other side": "No room on the other side",
		"nothing ready yet": "No honey yet",
	},
}


class Pop:
	var sprite: Sprite2D = null
	var left: float = 0.0


var feedback: WorldFeedback = null
var world_view: WorldView = null
var shake: ScreenShake = null
var bars: StructureBars = StructureBars.new()
var _pops: Array[Pop] = []
var _next_pop: int = 0


func _init() -> void:
	name = "StructureFeedback"


func setup(p_feedback: WorldFeedback, p_shake: ScreenShake) -> void:
	feedback = p_feedback
	world_view = feedback.world_view
	shake = p_shake
	for i: int in POPS:
		var pop: Pop = Pop.new()
		pop.sprite = Sprite2D.new()
		pop.sprite.name = "Pop%d" % i
		pop.sprite.visible = false
		feedback.fx_layer.add_child(pop.sprite)
		_pops.append(pop)
	world_view.add_child(bars)
	if world_view.world != null:
		bars.rebuild(world_view.world)


func _ready() -> void:
	GameServer.event.connect(_on_event)
	GameServer.command_rejected.connect(_on_command_rejected)


func _exit_tree() -> void:
	if GameServer.event.is_connected(_on_event):
		GameServer.event.disconnect(_on_event)
		GameServer.command_rejected.disconnect(_on_command_rejected)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(bars) and bars.get_parent() == null:
		bars.free()


## GameServer.state is another object now (a co-op resync).
func resync(world: WorldState) -> void:
	bars.rebuild(world)


func _process(delta: float) -> void:
	for pop: Pop in _pops:
		if pop.sprite.visible:
			pop.left -= delta
			if pop.left <= 0.0:
				pop.sprite.visible = false
			else:
				_size_pop(pop)
	if world_view == null or world_view.world == null:
		return
	var state: GameState = GameServer.state
	var player: PlayerState = null if state == null else state.players.get(feedback.player_id, null)
	bars.update_view(world_view.world, player != null and Building.holds_hammer(player), feedback.view_rect(), delta)


## Shows event `e` (already applied to the world).
func _on_event(e: GameEvent) -> void:
	if world_view.world == null:
		return
	bars.apply_event(world_view.world, e)
	match e.type:
		&"player_teleported":
			_teleported(e)
			return
		&"explosion":
			var at: Variant = e.data.get("position")
			if at is Vector2:
				var center: Vector2 = at
				explosion_fx(center, SerialUtil.to_float(e.data.get("radius"), 32.0))
			return
	var value: Variant = e.data.get("tile")
	if not value is Vector2i:
		return
	var tile: Vector2i = value
	if not FeedbackRules.tile_on_screen(tile, feedback.view_rect()):
		return
	var id: StringName = SerialUtil.to_string_name(e.data.get("id"))
	match e.type:
		&"structure_placed":
			_pop_in(tile, ContentDB.structure(id))
		&"structure_damaged":
			var source: Variant = e.data.get("source")
			damaged_fx(tile, ContentDB.structure(id), source if source is Vector2 else WorldState.tile_center(tile))
		&"structure_destroyed":
			destroyed_fx(tile, ContentDB.structure(id))
		&"structure_repaired":
			feedback.effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_STRETCH)
			feedback.sparkles(FeedbackRules.CHIP_SPARK, WorldState.tile_center(tile), 7)
		&"trap_triggered":
			feedback.effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_STRETCH)
			feedback.sparkles(FeedbackRules.CHIP_IRON, WorldState.tile_center(tile), 3)
		&"turret_fired":
			var target: Variant = e.data.get("position")
			fired_fx(tile, id, target if target is Vector2 else WorldState.tile_center(tile))
		&"alarm_rang":
			var top: Vector2 = WorldState.tile_center(tile) - Vector2(0, 8)
			for i: int in 2:
				ArcFlash.ring(feedback.fx_layer, top, 6.0 + i * 8.0, 40.0 + i * 24.0, RING_COLOR, 1.0, 0.6 + i * 0.25)
		&"sprinkler_watered":
			_drops(tile, SerialUtil.to_array(e.data.get("tiles")))
		&"structure_collected":
			feedback.effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_STRETCH)
			feedback.sparkles(FeedbackRules.CHIP_SPARK, WorldState.tile_center(tile), 4)
			if e.player_id == feedback.player_id:
				feedback.fx.fly(UiAssets.item_icon(ItemInfo.icon_of(SerialUtil.to_string_name(e.data.get("item_id")))),
						WorldState.tile_center(tile))
		&"teleporter_linked":
			_colored_sparkles(WorldState.tile_center(tile), StructureFrames.link_color(world_view.world, tile), 8)
		&"sand_dug":
			var center: Vector2 = WorldState.tile_center(tile)
			feedback.fx.strip(WorldFeedback.DUST_FX, center + Vector2(0, 2))
			feedback.burst(SAND_KINDS, center + Vector2(0, 2), 1, 8, center.y + 6.0, 0.8, true)


# --- Building and damage -----------------------------------------------------------

## The chips a piece of material `def` throws.
static func chips_of(def: StructureDef) -> Array[StringName]:
	if def == null:
		return [FeedbackRules.CHIP_DIRT]
	if def.connect_group == &"hedge":
		return [FeedbackRules.CHIP_LEAF, FeedbackRules.CHIP_WOOD]
	match def.material:
		&"stone":
			return [FeedbackRules.CHIP_STONE]
		&"brick":
			return [FeedbackRules.CHIP_BRICK, FeedbackRules.CHIP_STONE]
		&"iron":
			return [FeedbackRules.CHIP_IRON, FeedbackRules.CHIP_SPARK]
	return [FeedbackRules.CHIP_WOOD]


## A blow from `source` (world px) on the piece on `tile`.
func damaged_fx(tile: Vector2i, def: StructureDef, source: Vector2) -> void:
	var center: Vector2 = WorldState.tile_center(tile)
	var dir: int = FeedbackRules.away_sign(center.x, source.x)
	feedback.effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_WOBBLE, 0.0, dir)
	feedback.burst(chips_of(def), center + Vector2(-dir * 4, 0), -dir, 6, float((tile.y + 1) * WorldMap.TILE_SIZE), 0.9)


## The piece on `tile` breaks: WorldFeedback draws its old look, crumbling.
func destroyed_fx(tile: Vector2i, def: StructureDef) -> void:
	var center: Vector2 = WorldState.tile_center(tile)
	feedback.collapsing[tile] = true
	feedback.burst(chips_of(def), center, 1, 16, float((tile.y + 1) * WorldMap.TILE_SIZE), 1.2, true)
	for offset: Vector2 in [Vector2(-6, 3), Vector2(6, 3), Vector2(0, -4)]:
		feedback.fx.strip(WorldFeedback.DUST_FX, center + offset)


## The floor or roof tile just laid, drawn a little too big and back to its size.
func _pop_in(tile: Vector2i, def: StructureDef) -> void:
	if def == null or not (def.is_floor() or def.is_roof()):
		return
	var pop: Pop = _pops[_next_pop]
	_next_pop = (_next_pop + 1) % _pops.size()
	var world: WorldState = world_view.world
	var sprite: Sprite2D = pop.sprite
	sprite.frame = 0
	var center: Vector2 = WorldState.tile_center(tile)
	if def.is_roof():
		sprite.texture = StructureLooks.texture_at(str(StructureLooks.LOOKS[def.id]["path"]))
		sprite.hframes = 16
		sprite.frame = RoofsView.mask_of(world.roofs, tile, def.id)
		center += RoofsView.DRAW_OFFSET
		feedback.fx.strip(WorldFeedback.DUST_FX, center)
	else:
		sprite.texture = StructureLooks.texture_at(str(StructureLooks.FLOOR_ART[def.id]))
		sprite.hframes = StructureLooks.floor_columns(def.id)
		sprite.frame = WorldChanges.floor_mask(world, tile, def.id)
	sprite.position = center
	# On a roof that is open over the player only its pop shows, see-through.
	sprite.modulate.a = 1.0 if def.is_floor() else maxf(world_view.roofs.alpha_at(tile), 0.6)
	sprite.visible = true
	pop.left = POP_STEP * POP_SIZES.size()
	_size_pop(pop)


static func _size_pop(pop: Pop) -> void:
	var step: int = clampi(POP_SIZES.size() - ceili(pop.left / POP_STEP), 0, POP_SIZES.size() - 1)
	pop.sprite.scale = Vector2.ONE * (float(POP_SIZES[step]) / float(WorldMap.TILE_SIZE))


# --- Working pieces ----------------------------------------------------------------

## The shot of the ballista or cannon on `tile` at `target`.
func fired_fx(tile: Vector2i, id: StringName, target: Vector2) -> void:
	var center: Vector2 = WorldState.tile_center(tile)
	var aim: Vector2 = (target - center).normalized()
	feedback.effects.start(SpriteEffects.TARGET_STRUCTURE, tile, SpriteEffects.FX_SQUASH)
	if id != &"cannon":
		return
	var mouth: Vector2 = center + aim * 13.0 - Vector2(0, 5)
	feedback.fx.strip(WorldFeedback.DUST_FX, mouth)
	feedback.sparkles(FeedbackRules.CHIP_EMBER, mouth, 5)


func _drops(tile: Vector2i, _watered: Array) -> void:
	var colors: Array = WorldFeedback.CHIP_COLORS[FeedbackRules.CHIP_WATER]
	var center: Vector2 = WorldState.tile_center(tile)
	for i: int in 16:
		var out: Vector2 = Vector2.from_angle(TAU * float(i) / 16.0)
		feedback.chips.spawn(center + Vector2(0, -6), Vector2(out.x * 42.0, out.y * 24.0 - 52.0), 0.55, 260.0,
				center.y + out.y * 14.0 + 4.0, colors[i % colors.size()], Vector2(1, 2) if i % 3 == 0 else Vector2.ONE)


# --- Teleporter and explosion ------------------------------------------------------

func _teleported(e: GameEvent) -> void:
	var tile: Variant = e.data.get("tile")
	var color: Color = StructureFrames.LINK_COLORS[0]
	if tile is Vector2i:
		color = StructureFrames.link_color(world_view.world, tile)
	var from: Variant = e.data.get("from")
	var to: Variant = e.data.get("position")
	if from is Vector2:
		teleport_fx(from, color, false)
	if to is Vector2:
		teleport_fx(to, color, true)


## Rings closing where the player left (`arrives` false) or opening where he comes out, with
## the feet at `feet`.
func teleport_fx(feet: Vector2, color: Color, arrives: bool) -> void:
	var center: Vector2 = feet - Vector2(0, 6)
	for i: int in 3:
		var small: float = 2.0 + i * 2.0
		var wide: float = 16.0 + i * 5.0
		ArcFlash.ring(feedback.fx_layer, center, small if arrives else wide, wide if arrives else small, color,
				1.0, 0.25 + i * 0.1)
	_colored_sparkles(center, color, 12)


func _colored_sparkles(at: Vector2, color: Color, count: int) -> void:
	for i: int in count:
		var out: Vector2 = Vector2.from_angle(TAU * float(i) / float(count))
		feedback.chips.spawn(at + out * Vector2(8, 5), Vector2(out.x * 6.0, -22.0 - float(i % 3) * 9.0), 0.5, 0.0,
				ChipParticles.NO_FLOOR, color if i % 3 != 0 else Color("fff6e0"), Vector2.ONE)


## A blast `radius` px wide around `center`.
func explosion_fx(center: Vector2, radius: float) -> void:
	if feedback.view_rect().grow(radius).has_point(center):
		var ring: ArcFlash = ArcFlash.ring(feedback.fx_layer, center, radius * 0.35, radius, EXPLOSION_COLOR, 2.0,
				EXPLOSION_SECONDS)
		if AccessOptions.allows_flashing():
			ring.fill_alpha = 0.45
			ArcFlash.ring(feedback.fx_layer, center, radius * 0.5, radius * 0.6, EXPLOSION_CORE, 3.0, 0.1).fill_alpha = 0.7
		ArcFlash.ring(feedback.fx_layer, center, 3.0, radius * 0.7, EXPLOSION_CORE, 1.0, EXPLOSION_SECONDS * 0.7)
		for i: int in 7:
			var out: Vector2 = Vector2.ZERO if i == 6 else Vector2.from_angle(TAU * float(i) / 6.0) * radius * 0.55
			feedback.fx.strip(WorldFeedback.DUST_FX, center + out)
		var kinds: Array[StringName] = [FeedbackRules.CHIP_EMBER, FeedbackRules.CHIP_DIRT]
		feedback.burst(kinds, center, 1, 18, center.y + 8.0, 1.4, true)
	var distance: float = feedback.feet_of(feedback.player_id).distance_to(center)
	if shake != null and distance < EXPLOSION_SHAKE_REACH:
		shake.start(maxi(roundi(EXPLOSION_SHAKE_PX * (1.0 - distance / EXPLOSION_SHAKE_REACH)), 1), EXPLOSION_SHAKE_SECONDS)


# --- Words -------------------------------------------------------------------------

## What the player reads when command `command` was refused for `reason` ("" = nothing).
static func hint_for(command: StringName, reason: String) -> String:
	var hints: Dictionary = HINTS.get(command, {})
	return str(hints.get(reason, ""))


func _on_command_rejected(who: int, command: StringName, reason: String) -> void:
	var text: String = hint_for(command, reason)
	if who == feedback.player_id and not text.is_empty() and feedback.panels != null:
		feedback.panels.show_toast(text)
