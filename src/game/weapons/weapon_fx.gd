class_name WeaponFx
extends Node
## Everything the weapons, potions and skills of version 2.0 (SPEC 11.7) show in the world,
## for every player, from GameServer events and the state. This node owns the pools and routes
## the events; the parts are BlastFx (explosions), ThrownLook (what flies), GrappleFx and
## GrapplePreview (hook), GroundMarks (where bombs and meteors land), MeteorsView,
## PowerLook (bodies). main.gd calls update() once per frame after the other views, and
## resync() when the state is another object. View only: never changes the state.

const STAFF_COLORS: Dictionary[StringName, Color] = {
	ItemDef.STYLE_FIREBALL: Color("ff8a1f"),
	ItemDef.STYLE_SHARDS: Color("6fd0ff"),
	ItemDef.STYLE_LIGHTNING: Color("ffd23f"),
}
const BUFF_COLORS: Dictionary[StringName, Color] = {
	&"speed": Color("6fd0ff"), &"strength": Color("ff4d4d"), &"regen": Color("5de05a"), &"luck": Color("e0f878"),
	&"fire_proof": Color("ffa62b"), &"invisible": Color("e4f0ff"), &"giant": Color("ff5fa0"),
}
## Why an attack did not work -> the words over the head.
const PROBLEMS: Dictionary[String, String] = {
	"needs a mana crystal": "No mana crystal",
	"nothing to grab there": "Nothing to grab",
	"it is too heavy": "Too heavy",
	"it is too close": "Too close",
	"no room to land there": "No room to land",
}
const NO_CHARGE: String = "needs a mana crystal"
const PROBLEM_COLOR: Color = Color("ffa62b")
const PROBLEM_PAUSE: float = 0.9
const BOLT_SECONDS: float = 0.26
const VIEW_MARGIN: float = 48.0
const SPEED_STREAK_PX: float = 11.0
const HEAVY_SHAKE_REACH: float = 90.0

## The held staff is empty (own player): the hotbar shakes its slot.
signal staff_empty

var feedback: WorldFeedback = null
var combat: CombatViews = null
var animals: AnimalsView = null
var others: RemotePlayersView = null
var controller: PlayerController = null
var shake: ScreenShake = null
var ground: FxCanvas = null
var air: FxCanvas = null
var glow: FxCanvas = null
var sparks: ChipParticles = null
var lights: FxLights = null
var marks: GroundMarks = null
var meteors: MeteorsView = null
var ropes: GrappleFx = null
var preview: GrapplePreview = null
var blasts: BlastFx = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## The own player may aim (no panel open): set by the main scene.
var aims: bool = true
## Where the hook preview aims instead of at the mouse (demo and tests); INF = the mouse.
var aim_override: Vector2 = Vector2.INF
## Microseconds of the last update().
var update_usec: int = 0

var _view_rect: Rect2 = Rect2()
var _problem_left: float = 0.0
var _streak_from: Dictionary[int, Vector2] = {}
## Player id -> PowerLook.steps already shown.
var _steps: Dictionary[int, int] = {}


func _init() -> void:
	name = "WeaponFx"
	rng.seed = 1107


func setup(p_feedback: WorldFeedback, p_combat: CombatViews, p_animals: AnimalsView, p_others: RemotePlayersView) -> void:
	feedback = p_feedback
	combat = p_combat
	animals = p_animals
	others = p_others
	shake = combat.shake
	controller = feedback.player_view.controller
	var world_view: WorldView = feedback.world_view
	var under: Node = world_view.entities_root
	ground = FxCanvas.new(48)
	ground.name = "WeaponGround"
	marks = GroundMarks.new()
	lights = FxLights.new()
	for node: Node in [ground, lights.glow_root, marks]:
		world_view.add_child(node)
		world_view.move_child(node, under.get_index())
	var top: Node2D = feedback.fx_layer
	air = FxCanvas.new(96)
	air.name = "WeaponAir"
	top.add_child(air)
	ropes = GrappleFx.new(self)
	top.add_child(ropes)
	glow = FxCanvas.new(96, true)
	glow.name = "WeaponGlow"
	top.add_child(glow)
	sparks = ChipParticles.new(224, true)
	sparks.name = "WeaponSparks"
	sparks.set_process(false)
	top.add_child(sparks)
	meteors = MeteorsView.new()
	top.add_child(meteors)
	preview = GrapplePreview.new()
	top.add_child(preview)
	top.add_child(lights)
	blasts = BlastFx.new(self)
	combat.projectiles.weapon_fx = self


func _ready() -> void:
	GameServer.event.connect(_on_event)
	GameServer.command_rejected.connect(_on_command_rejected)


func _exit_tree() -> void:
	if GameServer.event.is_connected(_on_event):
		GameServer.event.disconnect(_on_event)
		GameServer.command_rejected.disconnect(_on_command_rejected)


## Ends every effect: GameServer.state is another object now, or the world is left.
func resync() -> void:
	for canvas: FxCanvas in [ground, air, glow]:
		canvas.clear()
	lights.clear()
	ropes.clear()
	preview.clear()
	marks.begin(0.0)
	marks.finish()
	meteors.begin(0.0)
	meteors.finish()
	blasts.last_center = Vector2.INF
	blasts.last_tick = -1
	_streak_from.clear()
	_steps.clear()


## Records, ropes and lights that live now (tests, the bench).
func active_count() -> int:
	return ground.active_count() + air.active_count() + glow.active_count() + ropes.active_count() + lights.active_count()


func update(state: GameState, delta: float) -> void:
	if state == null or feedback == null:
		return
	var start: int = Time.get_ticks_usec()
	_view_rect = feedback.view_rect().grow(VIEW_MARGIN)
	_problem_left -= delta
	_update_marks(state, delta)
	for id: int in state.players:
		var view: PlayerView = view_of(id)
		if view != null:
			_update_player(state.players[id], view, delta)
	_update_preview(state, delta)
	ropes.advance(delta)
	ground.advance(delta)
	air.advance(delta)
	glow.advance(delta)
	sparks.advance(delta)
	lights.advance(delta, LightLayer.darkness_at(float(state.clock.tick_in_day)))
	update_usec = Time.get_ticks_usec() - start


# --- Helpers for the parts -----------------------------------------------------------

## True when `at` is on the screen or up to `margin` px off it.
func is_near(at: Vector2, margin: float = 0.0) -> bool:
	return _view_rect.grow(margin).has_point(at)


## The view of player `id`, null when he has none.
func view_of(id: int) -> PlayerView:
	if feedback.player_view != null and id == feedback.player_view.shown_player_id():
		return feedback.player_view
	return others.view_of(id) if others != null else null


## The drawn body of enemy or animal `id`, null when it has none.
func body_of(id: int) -> Node2D:
	var enemy: Node2D = combat.enemies.view_of(id)
	if enemy != null:
		return enemy
	return animals.view_of(id) if animals != null else null


func scatter(px: float) -> Vector2:
	return Vector2(rng.randf_range(-px, px), rng.randf_range(-px, px))


## One shining pixel that flies and dies.
func spark(at: Vector2, velocity: Vector2, life: float, color: Color) -> void:
	sparks.spawn(at, velocity, life, 0.0, ChipParticles.NO_FLOOR, color, Vector2.ONE)


## A star spark that glints for `life` seconds.
func twinkle(at: Vector2, life: float, is_bright: bool) -> void:
	var color: Color = Color("ffc8ff") if is_bright else Color("a050ff")
	spark(at, Vector2(rng.randf_range(-5, 5), rng.randf_range(-12, -2)), life, color)
	if is_bright:
		glow.streak(at + Vector2(-2, 0), at + Vector2(2, 0), color, 1.0, life * 0.5)
		glow.streak(at + Vector2(0, -2), at + Vector2(0, 2), Color.WHITE, 1.0, life * 0.4)


func frost_puff(at: Vector2) -> void:
	for i: int in 3:
		var puff: FxCanvas.Item = air.part(&"meteor_trail", at + scatter(4.0), 2, 3, 0.35, 0.05 * float(i))
		if puff != null:
			puff.color = Color(0.75, 0.92, 1.0, 0.8)
			puff.velocity = scatter(10.0) + Vector2(0, -8)
	for i: int in 5:
		sparks.spawn(at, scatter(40.0) + Vector2(0, -25), 0.35, 160.0, at.y + 9.0, Color("e4f0ff") if i % 2 == 0
				else Color("6fd0ff"), Vector2.ONE)


# --- Each frame ----------------------------------------------------------------------

func _update_marks(state: GameState, delta: float) -> void:
	marks.begin(delta)
	meteors.begin(delta)
	for view: ProjectileView in combat.projectiles.all():
		if view.look == null:
			continue
		view.look.advance(delta)
		if view.look.style == ItemDef.STYLE_BOMB and not view.is_finished():
			var progress: float = 1.0 - (view.look.fuse_left - GameServer.tick_fraction()) / float(view.look.fuse_ticks)
			var flies: bool = view.position.distance_to(view.look.target) > 4.0
			marks.add(view.look.target, view.look.blast_radius, progress, view.look.is_hot, flies)
	for id: int in state.players:
		var player: PlayerState = state.players[id]
		for skill_id: StringName in player.skill_targets:
			var skill: SkillDef = ContentDB.skill(skill_id)
			if skill == null or not player.skill_ticks.has(skill_id):
				continue
			var left: float = maxf(float(player.skill_ticks[skill_id]) - GameServer.tick_fraction(), 0.0)
			var target: Vector2 = player.skill_targets[skill_id]
			marks.add(target, skill.reach_px, 1.0 - left / float(maxi(skill.delay_ticks, 1)), left < 6.0, false)
			var at: Vector2 = meteors.add(target, left / float(ClockState.TICKS_PER_SECOND))
			if at.is_finite():
				lights.hold(-id, target, FxLights.LARGE, Color("ff8a1f"), 1.0 - left / 9.0)
				if rng.randf() < delta * 50.0:
					glow.strip(&"meteor_trail", at + Vector2(12, -22) + scatter(5.0))
	marks.finish()
	meteors.finish()


func _update_player(player: PlayerState, view: PlayerView, delta: float) -> void:
	view.power.update(delta, player)
	if player.fainted or not is_near(view.position):
		return
	if view.power.is_whirling:
		if rng.randf() < delta * 22.0:
			var out: Vector2 = Vector2.from_angle(rng.randf() * TAU)
			air.streak(view.position + out * 15.0 + Vector2(0, -6), view.position + out * 27.0 + Vector2(0, -6),
					Color("fff6e0", 0.8), 1.0, 0.12)
		if rng.randf() < delta * 9.0:
			feedback.fx.strip(WorldFeedback.DUST_FX, view.position + scatter(12.0) * Vector2(1.0, 0.4))
	if _steps.get(player.id, view.power.steps) != view.power.steps:
		heavy_step(view)
	_steps[player.id] = view.power.steps
	if view.power.is_giant:
		_flatten(view.position)
	var last: Vector2 = _streak_from.get(player.id, view.position)
	var way: Vector2 = view.position - last
	if way.length() < SPEED_STREAK_PX:
		return
	_streak_from[player.id] = view.position
	if way.length() < 60.0 and Buffs.speed_factor(player) > 1.0 and not view.power.is_hidden_look:
		_speed_lines(view, way.normalized())


## Bushes already picked get no event when a giant treads on them.
func _flatten(feet: Vector2) -> void:
	var world: WorldState = feedback.world_view.world
	if world == null:
		return
	var box: Vector2 = Collision.PLAYER_BOX + Vector2.ONE * TrampleSystem.MARGIN_PX * 2.0
	for tile: Vector2i in Collision.tiles_under(feet + Vector2(0.0, TrampleSystem.MARGIN_PX), box):
		TroddenLook.apply(feedback.world_view, world, tile)


## Pale lines along the ground behind a fast runner.
func _speed_lines(view: PlayerView, way: Vector2) -> void:
	var side: Vector2 = way.orthogonal()
	for i: int in 3:
		var start: Vector2 = view.position + side * float(i - 1) * 4.0 - way * (6.0 + 3.0 * float((i + rng.randi()) % 3)) \
				+ Vector2(0, -2.0 - 5.0 * float(i % 2))
		air.streak(start - way * rng.randf_range(10.0, 17.0), start, Color("e4f0ff" if i != 1 else "6fd0ff", 0.85), 1.0, 0.18)


func _update_preview(state: GameState, delta: float) -> void:
	var player: PlayerState = state.players.get(feedback.player_id, null)
	if controller == null or not aims or not GrapplePreview.is_wanted(player):
		preview.clear()
		return
	preview.update(state, player, controller.predicted, feedback.player_view.position,
			aim_override if aim_override.is_finite() else feedback.world_view.get_global_mouse_position(), delta)


# --- Events --------------------------------------------------------------------------

func _on_event(e: GameEvent) -> void:
	if feedback == null:
		return
	var at: Vector2 = _vector(e.data.get("position"))
	match e.type:
		&"attack_swung":
			_on_attack(e)
		&"explosion":
			if at.is_finite():
				blasts.show(at, SerialUtil.to_float(e.data.get("radius"), 32.0), SerialUtil.to_string_name(e.data.get("source")))
		&"node_depleted":
			var tile: Variant = e.data.get("tile")
			if tile is Vector2i and GameServer.state != null:
				var broken: Vector2i = tile
				blasts.node_broke(broken, SerialUtil.to_string_name(e.data.get("node_id")), GameServer.state.tick)
		&"node_hit":
			_on_node_hit(e)
		&"ground_slam":
			if at.is_finite():
				_slam(e.player_id, SerialUtil.to_float(e.data.get("radius"), 26.0))
		&"lightning_struck":
			_lightning(e)
		&"boomerang_turned":
			if at.is_finite() and is_near(at):
				air.ring(at + Vector2(0, -5), 3.0, 9.0, Color("fff6e0"), 1.0, 0.16, 0.0, 5)
		&"grapple_used":
			_on_grapple(e)
		&"buff_started":
			_drink(e.player_id, SerialUtil.to_string_name(e.data.get("buff")))
		&"buff_ended":
			_buff_over(e.player_id, SerialUtil.to_string_name(e.data.get("buff")))
		&"skill_marked":
			var caster: PlayerView = view_of(e.player_id)
			if caster != null and at.is_finite():
				caster.play_swing(at - caster.position)
				glow.ring(caster.position + Vector2(0, -float(caster.head_height()) - 4.0), 8.0, 2.0, Color("ffd23f"), 1.0, 0.25)
		&"skill_struck":
			_on_skill_struck(e)
		&"shadow_stepped":
			_shadow_step(e)


func _on_attack(e: GameEvent) -> void:
	var view: PlayerView = view_of(e.player_id)
	var item: ItemDef = ContentDB.item(SerialUtil.to_string_name(e.data.get("item"))) \
			if not SerialUtil.to_string_name(e.data.get("item")).is_empty() else null
	if view == null or item == null:
		return
	var aim: Vector2 = _vector(e.data.get("aim"))
	view.power.show_weapon(item, aim if aim.is_finite() else Vector2.ZERO)
	if not STAFF_COLORS.has(item.attack_style) or not is_near(view.position):
		return
	# Muzzle glow at the tip of the staff.
	var color: Color = STAFF_COLORS[item.attack_style]
	var tip: Vector2 = view.position + view.power.blade_tip()
	glow.disc(tip, 4.0, Color(color, 0.7), 0.1)
	glow.ring(tip, 2.0, 7.0, color, 1.0, 0.14)
	glow.disc(tip, 2.0, Color.WHITE, 0.07)
	for i: int in 5:
		spark(tip, aim.normalized() * 30.0 + scatter(30.0), 0.2, color if i % 2 == 0 else Color("fff6e0"))
	lights.flash(tip, FxLights.SMALL, color, 0.2)


## The star pickaxe sparkles on every node of its row.
func _on_node_hit(e: GameEvent) -> void:
	var tile: Variant = e.data.get("tile")
	var player: PlayerState = GameServer.state.players.get(e.player_id, null) if GameServer.state != null else null
	if not tile is Vector2i or player == null:
		return
	var item: ItemDef = Gathering.held_item(player)
	if item == null or item.mine_row <= 1:
		return
	var hit: Vector2i = tile
	var at: Vector2 = WorldState.tile_center(hit)
	if not is_near(at):
		return
	glow.strip(&"lightning_hit", at, 0.0, 0.0, 1).color = Color("ffc8ff")
	for i: int in 4:
		twinkle(at + scatter(7.0), 0.3 + 0.08 * float(i), i % 2 == 0)


## The hammer: a ring as wide as the blow, dust all around, cracks that fade.
func _slam(player_id: int, radius: float) -> void:
	var view: PlayerView = view_of(player_id)
	var feet: Vector2 = view.position if view != null else feedback.feet_of(player_id)
	var center: Vector2 = Interaction.feet_center(feet)
	_shake_at(center, 3, 0.18, 200.0)
	if not is_near(center, radius):
		return
	ground.strip(&"hammer_slam", center)
	ground.decal(&"hammer_slam", 5, center, 1.1, 0.25, 0.3)
	ground.ring(center, radius * 0.4, radius, Color("fff6e0"), 2.0, 0.2)
	ground.ring(center, radius * 0.2, radius * 0.9, Color("f5c080"), 1.0, 0.32, 0.05)
	for i: int in 6:
		var out: Vector2 = Vector2.from_angle(TAU * float(i) / 6.0)
		feedback.fx.strip(WorldFeedback.DUST_FX, center + out * Vector2(radius, radius * 0.75))
	var kinds: Array[StringName] = [FeedbackRules.CHIP_DIRT, FeedbackRules.CHIP_STONE]
	feedback.burst(kinds, center, 1, 12, center.y + 7.0, 1.2, true)


func _lightning(e: GameEvent) -> void:
	var from: Vector2 = _vector(e.data.get("from"))
	var view: PlayerView = view_of(e.player_id)
	if view != null:
		from = view.position + view.power.blade_tip()
	var points: PackedVector2Array = PackedVector2Array([from])
	var wet: Array[bool] = []
	var ids: Array = SerialUtil.to_array(e.data.get("entity_ids"))
	var positions: Array = SerialUtil.to_array(e.data.get("positions"))
	var wet_list: Array = SerialUtil.to_array(e.data.get("wet"))
	for i: int in positions.size():
		var at: Vector2 = _vector(positions[i])
		if not at.is_finite():
			continue
		points.append(at)
		wet.append(i < wet_list.size() and wet_list[i] == true)
	if points.size() < 2 or not from.is_finite() or not (is_near(from) or is_near(points[1])):
		return
	glow.bolt(BoltShape.through(points, wet, rng), BOLT_SECONDS)
	var flashes: bool = AccessOptions.allows_flashing()
	for i: int in range(1, points.size()):
		var is_wet: bool = wet[i - 1]
		var hits: bool = i - 1 < ids.size()
		if hits:
			glow.strip(&"lightning_flash" if is_wet else &"lightning_hit", points[i], 0.0, 0.0, 0 if flashes else 1)
			for k: int in 8 if is_wet else 5:
				sparks.spawn(points[i], scatter(70.0) + Vector2(0, -30), 0.35, 180.0, points[i].y + 10.0,
						Color("6fd0ff") if is_wet else Color("ffd23f"), Vector2.ONE)
		elif flashes:
			glow.strip(&"lightning_hit", points[i])
		lights.flash(points[i], FxLights.MIDDLE, Color("fff2be"), 0.25)


func _on_grapple(e: GameEvent) -> void:
	ropes.start(e)
	var view: PlayerView = view_of(e.player_id)
	var landing: Vector2 = _vector(e.data.get("landing"))
	if view == null or not landing.is_finite():
		return
	if SerialUtil.to_int(e.data.get("entity_id"), 0) == 0:
		var seconds: float = float(SerialUtil.to_int(e.data.get("ticks"), 1)) / float(ClockState.TICKS_PER_SECOND)
		view.power.pull(landing - view.position, seconds)
		view.start_trail(seconds)


func _drink(player_id: int, buff: StringName) -> void:
	var view: PlayerView = view_of(player_id)
	if view == null or not is_near(view.position):
		return
	var color: Color = BUFF_COLORS.get(buff, Color("fff6e0"))
	var head: Vector2 = view.position + Vector2(0, -14)
	for i: int in 6:
		var out: Vector2 = Vector2.from_angle(TAU * float(i) / 6.0)
		var puff: FxCanvas.Item = air.part(&"meteor_trail", head + out * Vector2(6, 4), 2, 3, 0.4 + 0.05 * float(i % 3))
		if puff != null:
			puff.color = Color(color.lerp(Color.WHITE, 0.25), 0.9)
			puff.velocity = out * Vector2(16, 9) + Vector2(0, -10)
	air.ring(view.position + Vector2(0, -2), 5.0, 17.0, color, 2.0, 0.3)
	for i: int in 8:
		spark(head + scatter(7.0), Vector2(0, -rng.randf_range(12.0, 34.0)), rng.randf_range(0.4, 0.8), color)
	lights.flash(view.position, FxLights.SMALL, color, 0.35, 0.7)


func _buff_over(player_id: int, buff: StringName) -> void:
	var view: PlayerView = view_of(player_id)
	if view == null or not is_near(view.position):
		return
	air.ring(view.position + Vector2(0, -8), 12.0, 4.0, Color(BUFF_COLORS.get(buff, Color.WHITE) as Color, 0.8), 1.0, 0.25)
	if buff == &"giant" or buff == &"invisible":
		for i: int in 4:
			feedback.fx.strip(WorldFeedback.DUST_FX, view.position + scatter(10.0))


func _on_skill_struck(e: GameEvent) -> void:
	var skill: SkillDef = ContentDB.skill(SerialUtil.to_string_name(e.data.get("skill_id")))
	var view: PlayerView = view_of(e.player_id)
	if skill == null or view == null or skill.shape != SkillDef.SHAPE_WHIRL or not is_near(view.position):
		return
	var player: PlayerState = GameServer.state.players.get(e.player_id, null) if GameServer.state != null else null
	var reach: float = skill.reach_px * (Buffs.reach_factor(player) if player != null else 1.0)
	ground.ring(Interaction.feet_center(view.position), reach * 0.7, reach, Color("ffd23f"), 1.0, 0.16)


## A dark puff where the player was and where he comes out, and shadows on the way.
func _shadow_step(e: GameEvent) -> void:
	var from: Vector2 = _vector(e.data.get("from"))
	var to: Vector2 = _vector(e.data.get("position"))
	var view: PlayerView = view_of(e.player_id)
	if not from.is_finite() or not to.is_finite():
		return
	if view != null:
		view.jump_to(to)
	if not is_near(from) and not is_near(to):
		return
	var big: float = view.power.size_now() if view != null else 1.0
	for i: int in 2:
		var at: Vector2 = from if i == 0 else to
		air.strip(&"shadow_smoke", at, 0.05 * float(i)).scale = 2.0 if big > 1.5 else 1.0
		for k: int in 7:
			spark(at + scatter(7.0) + Vector2(0, -8), scatter(18.0) + Vector2(0, -16), rng.randf_range(0.3, 0.55),
					Color("a050ff") if k % 2 == 0 else Color("5a2ca0"))
	air.ring(to + Vector2(0, -3), 4.0, 16.0, Color("a050ff"), 1.0, 0.25, 0.05)
	var row: int = _row_of(to - from)
	for i: int in 4:
		var ghost: FxCanvas.Item = air.decal(&"shadow_step", row * 3 + mini(i, 2), from.lerp(to, 0.15 + 0.22 * float(i)),
				0.16 + 0.06 * float(i), 0.2)
		if ghost != null:
			ghost.color = Color(1, 1, 1, 0.85)
			ghost.scale = 2.0 if big > 1.5 else 1.0


## Row of a shadow_step picture (down, left, right, up).
static func _row_of(way: Vector2) -> int:
	if absf(way.x) > absf(way.y):
		return 1 if way.x < 0.0 else 2
	return 3 if way.y < 0.0 else 0


## A giant put a foot down: dust, and a small shake close by.
func heavy_step(view: PlayerView) -> void:
	if not view.power.is_giant or not is_near(view.position):
		return
	feedback.fx.strip(WorldFeedback.DUST_FX, view.position + Vector2(-9, -1))
	feedback.fx.strip(WorldFeedback.DUST_FX, view.position + Vector2(9, -1))
	ground.ring(view.position + Vector2(0, -3), 6.0, 15.0, Color("fff2be", 0.6), 1.0, 0.18)
	_shake_at(view.position, 1, 0.09, HEAVY_SHAKE_REACH)


func _shake_at(at: Vector2, pixels: int, seconds: float, reach: float) -> void:
	var distance: float = feedback.feet_of(feedback.player_id).distance_to(at)
	if distance < reach:
		shake.start(maxi(roundi(float(pixels) * (1.0 - distance / reach)), 1), seconds)


func _on_command_rejected(who: int, command: StringName, reason: String) -> void:
	if feedback == null or who != feedback.player_id or command != &"attack" or not PROBLEMS.has(reason):
		return
	if reason == NO_CHARGE:
		staff_empty.emit()
	if _problem_left > 0.0:
		return
	_problem_left = PROBLEM_PAUSE
	var view: PlayerView = feedback.player_view
	feedback.numbers.add_text(PROBLEMS[reason], PROBLEM_COLOR, view.position - Vector2(0, view.head_height() + 2), 0.9, 8.0)


static func _vector(value: Variant) -> Vector2:
	return value if value is Vector2 else Vector2.INF
