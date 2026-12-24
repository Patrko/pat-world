class_name CombatViews
extends Node
## The combat views of the game scene (task 16a), built by setup():
## - EnemiesView and ProjectilesView in WorldView.entities_root (y-sorted with the world),
##   synced once per tick from update_views();
## - DamageNumbers on the world canvas (damage numbers, "+N XP" above the player);
## - swing and skill effects (ArcFlash, drawn in code: the fx art has no slash strips):
##   a melee swing (attack_swung, not ranged) shows its hit arc (weapon arc and reach
##   around the feet centre) as a thin pale arc; power strike (arc) a thicker gold arc
##   with a faint fill; spin slash (circle) a gold ring at its reach; the lunge (dash)
##   its arc when the dash ends (Motion.DASH_TICKS later), at the drawn position then;
##   second wind (heal) a green ring growing from the body;
## - the screen shake (ScreenShake) on player_hit for the local player: 2 px, 0.15 s
##   (1 px when blocked), applied as the camera's offset in whole pixels; on
##   boss_defeated BOSS_SHAKE_PX for BOSS_SHAKE_SECONDS;
## - task 16b: enemy wind-up telegraphs (Telegraphs, on the ground just under
##   entities_root, so they never cover the characters) and the boss HP bar (BossBar,
##   top centre of the screen).
## Co-op (task 27b): the swing and skill effects of the other players (`others`) show at
## their drawn feet; shake and XP numbers are only for the local player, and the boss_defeated
## shake for the players whose screen showed the fight (the boss bar).
## Call update_views() once per frame after the camera moved. View only.

const SHAKE_SECONDS: float = 0.15
const SHAKE_PX: int = 2
const SHAKE_BLOCKED_PX: int = 1
const SWING_COLOR: Color = Color(Color("fff6e0"), 0.8)
const SWING_SECONDS: float = 0.12
const SKILL_COLOR: Color = Color("ffd23f")
const SKILL_SECONDS: float = 0.2
const SKILL_FILL_ALPHA: float = 0.25
const HEAL_COLOR: Color = Color("5de05a")
const HEAL_SECONDS: float = 0.4
const BOSS_SHAKE_PX: int = 3
const BOSS_SHAKE_SECONDS: float = 0.35

var enemies: EnemiesView = null
var projectiles: ProjectilesView = null
var numbers: DamageNumbers = null
var shake: ScreenShake = ScreenShake.new()
var player_view: PlayerView = null
var camera: Camera2D = null
var fx_parent: Node2D = null
var telegraphs: Telegraphs = null
var boss_bar: BossBar = null
## The other players' views (co-op); null = none.
var others: RemotePlayersView = null

## Pending lunge arcs: [seconds left, aim, arc_degrees, reach, player_id].
var _pending_arcs: Array[Array] = []


func _init() -> void:
	name = "CombatViews"


## Builds the views: enemies, projectiles and effects under `entities_root`, the numbers
## under `world_parent` (the world canvas); `p_camera` gets the shake.
func setup(entities_root: Node2D, world_parent: Node, p_player_view: PlayerView, p_camera: Camera2D) -> void:
	player_view = p_player_view
	camera = p_camera
	fx_parent = entities_root
	numbers = DamageNumbers.new()
	world_parent.add_child(numbers)
	enemies = EnemiesView.new()
	enemies.numbers = numbers
	enemies.fx_parent = entities_root
	entities_root.add_child(enemies)
	projectiles = ProjectilesView.new()
	entities_root.add_child(projectiles)
	telegraphs = Telegraphs.new()
	telegraphs.enemies = enemies
	var ground: Node = entities_root.get_parent()
	if ground != null:
		ground.add_child(telegraphs)
		ground.move_child(telegraphs, entities_root.get_index())
	else:
		entities_root.add_child(telegraphs)
	boss_bar = BossBar.new()
	world_parent.add_child(boss_bar)


func _ready() -> void:
	GameServer.attack_swung.connect(_on_attack_swung)
	GameServer.skill_used.connect(_on_skill_used)
	GameServer.player_hit.connect(_on_player_hit)
	GameServer.xp_gained.connect(_on_xp_gained)
	GameServer.boss_defeated.connect(_on_boss_defeated)


func _exit_tree() -> void:
	if GameServer.attack_swung.is_connected(_on_attack_swung):
		GameServer.attack_swung.disconnect(_on_attack_swung)
		GameServer.skill_used.disconnect(_on_skill_used)
		GameServer.player_hit.disconnect(_on_player_hit)
		GameServer.xp_gained.disconnect(_on_xp_gained)
		GameServer.boss_defeated.disconnect(_on_boss_defeated)


## One frame: syncs the entity views to `state` (once per tick) and applies the shake.
func update_views(state: GameState, delta: float) -> void:
	if state == null:
		return
	enemies.sync(state)
	projectiles.sync(state)
	if telegraphs != null:
		telegraphs.update(state, GameServer.tick_fraction(), delta)
	if boss_bar != null:
		boss_bar.update_from(state, _local_player_id(), delta)
	if camera != null:
		camera.offset = shake.advance(delta)
	for i: int in range(_pending_arcs.size() - 1, -1, -1):
		var pending: Array = _pending_arcs[i]
		var left: float = pending[0]
		left -= delta
		if left > 0.0:
			pending[0] = left
			continue
		_pending_arcs.remove_at(i)
		var aim: Vector2 = pending[1]
		var arc: float = pending[2]
		var reach: float = pending[3]
		var by: int = pending[4]
		if _is_drawn(by):
			ArcFlash.swing(fx_parent, _player_center(by), aim, arc, reach, SKILL_COLOR, 2.0, SKILL_SECONDS,
					SKILL_FILL_ALPHA)


func _local_player_id() -> int:
	return player_view.controller.player_id if player_view != null and player_view.controller != null \
			else GameServer.local_player_id


func _is_me(player_id: int) -> bool:
	return player_view != null and player_view.controller != null and player_id == player_view.controller.player_id


## True for a player with a view: the local one or one of `others`.
func _is_drawn(player_id: int) -> bool:
	return _is_me(player_id) or (others != null and others.view_of(player_id) != null)


## Player `player_id`'s feet centre as drawn (the centre of its hit arcs).
func _player_center(player_id: int) -> Vector2:
	if not _is_me(player_id) and others != null and others.view_of(player_id) != null:
		return Interaction.feet_center(others.view_of(player_id).position)
	return Interaction.feet_center(player_view.position) if player_view != null else Vector2.ZERO


func _on_attack_swung(player_id: int, aim: Vector2, item: StringName, ranged: bool) -> void:
	if ranged or not _is_drawn(player_id):
		return
	var weapon: Combat.Weapon = Combat.fists()
	var def: ItemDef = ContentDB.item(item) if not item.is_empty() else null
	# A hammer blow draws its own ring (WeaponFx).
	if def != null and def.attack_style == ItemDef.STYLE_SLAM:
		return
	if def != null and Combat.is_melee_item(def):
		weapon.arc_degrees = def.arc_degrees
		weapon.reach_px = def.reach_px
	ArcFlash.swing(fx_parent, _player_center(player_id), aim, weapon.arc_degrees, weapon.reach_px, SWING_COLOR, 1.0,
			SWING_SECONDS)


func _on_skill_used(player_id: int, skill_id: StringName, _slot: int, aim: Vector2) -> void:
	if not _is_drawn(player_id):
		return
	var skill: SkillDef = ContentDB.skill(skill_id)
	var state: GameState = GameServer.state
	var player: PlayerState = null if state == null else state.players.get(player_id, null)
	if skill == null or player == null:
		return
	var weapon: Combat.Weapon = Combat.melee_weapon(player)
	var arc: float = skill.arc_degrees if skill.arc_degrees > 0.0 else weapon.arc_degrees
	var reach: float = skill.reach_px if skill.reach_px > 0.0 else weapon.reach_px
	match skill.shape:
		SkillDef.SHAPE_ARC:
			ArcFlash.swing(fx_parent, _player_center(player_id), aim, arc, reach, SKILL_COLOR, 2.0, SKILL_SECONDS,
					SKILL_FILL_ALPHA)
		SkillDef.SHAPE_CIRCLE:
			ArcFlash.ring(fx_parent, _player_center(player_id), reach, reach, SKILL_COLOR, 2.0, SKILL_SECONDS + 0.05)
		SkillDef.SHAPE_DASH:
			_pending_arcs.append([float(Motion.DASH_TICKS) / float(ClockState.TICKS_PER_SECOND), aim, arc, reach,
					player_id])
		SkillDef.SHAPE_HEAL:
			ArcFlash.ring(fx_parent, _player_center(player_id) - Vector2(0, 4), 3.0, 14.0, HEAL_COLOR, 1.0, HEAL_SECONDS)


func _on_player_hit(player_id: int, _damage: int, _hp_left: int, _source: Vector2, blocked: bool) -> void:
	if _is_me(player_id) and not EffectHits.is_tick():
		shake.start(SHAKE_BLOCKED_PX if blocked else SHAKE_PX, SHAKE_SECONDS)


func _on_xp_gained(player_id: int, amount: int, _source: String) -> void:
	if not _is_me(player_id) or amount <= 0 or numbers == null:
		return
	var head: float = float(player_view.head_height()) if player_view.visual != null else 16.0
	numbers.add_xp(amount, player_view.position - Vector2(0, head + 2.0))


func _on_boss_defeated(_def_id: StringName) -> void:
	if GameServer.role != GameServer.ROLE_OFFLINE and (boss_bar == null or not boss_bar.is_shown()):
		return
	shake.start(BOSS_SHAKE_PX, BOSS_SHAKE_SECONDS)
