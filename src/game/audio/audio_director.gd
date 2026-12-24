class_name AudioDirector
extends Node
## All sound of a running world (SPEC 10.1), added last by main.gd (setup()). Listens to
## GameServer events and view signals, reads the state, and never changes anything.
##
## Effects: an event of the local player (`player_id`, the one the views use) is played
## plainly in the middle; the same event of another player, and everything that belongs
## to a place rather than to a player (doors, falling trees, enemies), is played from its
## position (EffectPlayer.play_at()). Interface sounds, quests, trading and sleeping are
## only for the player they happen to. Nothing plays for QUIET_MSEC after the scene or a
## world was loaded, and nothing is ever derived from what the state already holds
## (structures, depleted nodes), so loading a world is silent.
##
## Every frame: the music (MusicRules -> MusicDeck), the boss roar when the boss bar
## appears, dialogue blips while text types out, and the two nearest campfires
## (SoundRules.nearest_fire(), FIRE_SECONDS apart).
##
## Ground: footsteps come from PlayerView.stepped (the frames of the walk cycle on which a
## foot lands), the sound from the floor or the terrain under the feet. Those of the other
## players in co-op (watch_others()) come from where they walk.

const QUIET_MSEC: int = 300
const FIRE_SECONDS: float = 0.2
const CAMPFIRE_ID: StringName = &"campfire"
## A boss that was lost and found again only roars after this long.
const ROAR_REST_MSEC: int = 20000
## Relative volume of an enemy's own swing, so it never covers the fight's hits.
const ENEMY_SWING_GAIN: float = 0.6
const DEFEATED_ROAR_PITCH: float = 0.72
const BLAST_PITCH: float = 0.6
const SLAM_PITCH: float = 0.8
const BOLT_PITCH: float = 1.4

## Tests: read this state instead of GameServer's.
var state_override: GameState = null
var player_id: int = GameServer.local_player_id
var player_view: PlayerView = null
var panels: PanelManager = null
var boss_bar: BossBar = null

var effects: EffectPlayer = null
var ui: UiSounds = null
var music: MusicRules = MusicRules.new()
## Last frame's cost in microseconds.
var process_usec: int = 0

var _campfires: Array[Vector2i] = []
var _fire_left: float = 0.0
var _quiet_until: int = 0
var _boss_shown: bool = false
var _last_roar_msec: int = -ROAR_REST_MSEC
var _panel: StringName = PanelRules.NONE
var _typed: int = 0
## Attack style of the swing whose typed signal comes next.
var _style: StringName = &""
var _connected: bool = false


func _init() -> void:
	name = "AudioDirector"
	effects = EffectPlayer.new()
	add_child(effects)
	ui = UiSounds.new(effects)
	add_child(ui)


## Wires the scene's views. Call once, before adding this node to the tree.
func setup(p_player_view: PlayerView, p_panels: PanelManager, pause_menu: PauseMenu, p_boss_bar: BossBar) -> void:
	player_view = p_player_view
	panels = p_panels
	boss_bar = p_boss_bar
	if player_view != null:
		if player_view.controller != null:
			player_id = player_view.controller.player_id
		player_view.stepped.connect(_on_stepped)
	if panels != null:
		panels.panel_changed.connect(_on_panel_changed)
		panels.command_sent.connect(_on_command_sent)
		ui.watch(panels.root, false)
	if pause_menu != null:
		pause_menu.pause_changed.connect(_on_pause_changed)
		pause_menu.screen_changed.connect(_on_pause_screen_changed)
		ui.watch(pause_menu.root, true)
	SoundBank.preload_all([SoundBank.MUSIC_DAY, SoundBank.MUSIC_NIGHT, SoundBank.MUSIC_SNOW, SoundBank.MUSIC_BOSS])
	begin()


## Also plays the footsteps of the other players (co-op).
func watch_others(others: RemotePlayersView) -> void:
	others.stepped.connect(_on_other_stepped)


## A world was just entered (or replaced under the views): silence for QUIET_MSEC, and the
## places that sound are read anew.
func begin() -> void:
	_quiet_until = Time.get_ticks_msec() + QUIET_MSEC
	_boss_shown = false
	_fire_left = 0.0
	music.reset()
	_campfires.clear()
	var state: GameState = _state()
	if state == null:
		return
	for tile: Vector2i in state.world.structures:
		if state.world.structure_id_at(tile) == CAMPFIRE_ID:
			_campfires.append(tile)


func _ready() -> void:
	_connected = true
	GameServer.world_loaded.connect(_on_world_loaded)
	GameServer.event.connect(_on_event)
	GameServer.command_rejected.connect(_on_command_rejected)
	GameServer.node_hit.connect(_on_node_hit)
	GameServer.node_depleted.connect(_on_node_depleted)
	GameServer.gather_failed.connect(_on_gather_failed)
	GameServer.item_used.connect(_on_item_used)
	GameServer.item_crafted.connect(_on_item_crafted)
	GameServer.structure_placed.connect(_on_structure_placed)
	GameServer.structure_removed.connect(_on_structure_removed)
	GameServer.door_toggled.connect(_on_door_toggled)
	GameServer.chest_opened.connect(_on_chest_opened)
	GameServer.tile_tilled.connect(_on_tile_tilled)
	GameServer.crop_planted.connect(_on_crop_planted)
	GameServer.crop_watered.connect(_on_crop_watered)
	GameServer.can_refilled.connect(_on_can_refilled)
	GameServer.crop_harvested.connect(_on_crop_harvested)
	GameServer.attack_swung.connect(_on_attack_swung)
	GameServer.skill_used.connect(_on_skill_used)
	GameServer.dodged.connect(_on_dodged)
	GameServer.player_hit.connect(_on_player_hit)
	GameServer.player_fainted.connect(_on_player_fainted)
	GameServer.enemy_hit.connect(_on_enemy_hit)
	GameServer.enemy_killed.connect(_on_enemy_killed)
	GameServer.enemy_attacked.connect(_on_enemy_attacked)
	GameServer.projectile_spawned.connect(_on_projectile_spawned)
	GameServer.boss_defeated.connect(_on_boss_defeated)
	GameServer.level_up.connect(_on_level_up)
	GameServer.quest_started.connect(_on_quest_started)
	GameServer.quest_completed.connect(_on_quest_completed)
	GameServer.traded.connect(_on_traded)
	GameServer.slept.connect(_on_slept)


func _exit_tree() -> void:
	if not _connected:
		return
	_connected = false
	GameServer.world_loaded.disconnect(_on_world_loaded)
	GameServer.event.disconnect(_on_event)
	GameServer.command_rejected.disconnect(_on_command_rejected)
	GameServer.node_hit.disconnect(_on_node_hit)
	GameServer.node_depleted.disconnect(_on_node_depleted)
	GameServer.gather_failed.disconnect(_on_gather_failed)
	GameServer.item_used.disconnect(_on_item_used)
	GameServer.item_crafted.disconnect(_on_item_crafted)
	GameServer.structure_placed.disconnect(_on_structure_placed)
	GameServer.structure_removed.disconnect(_on_structure_removed)
	GameServer.door_toggled.disconnect(_on_door_toggled)
	GameServer.chest_opened.disconnect(_on_chest_opened)
	GameServer.tile_tilled.disconnect(_on_tile_tilled)
	GameServer.crop_planted.disconnect(_on_crop_planted)
	GameServer.crop_watered.disconnect(_on_crop_watered)
	GameServer.can_refilled.disconnect(_on_can_refilled)
	GameServer.crop_harvested.disconnect(_on_crop_harvested)
	GameServer.attack_swung.disconnect(_on_attack_swung)
	GameServer.skill_used.disconnect(_on_skill_used)
	GameServer.dodged.disconnect(_on_dodged)
	GameServer.player_hit.disconnect(_on_player_hit)
	GameServer.player_fainted.disconnect(_on_player_fainted)
	GameServer.enemy_hit.disconnect(_on_enemy_hit)
	GameServer.enemy_killed.disconnect(_on_enemy_killed)
	GameServer.enemy_attacked.disconnect(_on_enemy_attacked)
	GameServer.projectile_spawned.disconnect(_on_projectile_spawned)
	GameServer.boss_defeated.disconnect(_on_boss_defeated)
	GameServer.level_up.disconnect(_on_level_up)
	GameServer.quest_started.disconnect(_on_quest_started)
	GameServer.quest_completed.disconnect(_on_quest_completed)
	GameServer.traded.disconnect(_on_traded)
	GameServer.slept.disconnect(_on_slept)


func _process(delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	update(_state(), delta)
	process_usec = Time.get_ticks_usec() - start


## One frame for `state` (null = no game).
func update(state: GameState, delta: float) -> void:
	if state == null or player_view == null:
		return
	var feet: Vector2 = Interaction.feet_center(player_view.position)
	effects.listener = feet
	_update_boss()
	var ground: StringName = Terrain.name_of(state.world.terrain_at(WorldMap.world_to_tile(feet)))
	MusicDeck.play(music.update(delta, _boss_shown, FootstepRules.is_snow(ground),
			MusicRules.is_night(state.clock.phase())))
	_update_blips()
	_fire_left -= delta
	if _fire_left <= 0.0:
		_fire_left = FIRE_SECONDS
		_update_fires(feet)


func _update_boss() -> void:
	var shown: bool = boss_bar != null and boss_bar.is_shown()
	if shown == _boss_shown:
		return
	_boss_shown = shown
	var now: int = Time.get_ticks_msec()
	if shown and now - _last_roar_msec >= ROAR_REST_MSEC:
		_last_roar_msec = now
		_mine(SoundBank.BOSS_ROAR)


func _update_blips() -> void:
	if _panel != PanelRules.DIALOGUE:
		return
	var box: DialogueBox = panels.dialogue_box
	var typed: int = box.text_label.text.length()
	# Text shown all at once (skipped) does not blip.
	if SoundRules.blips(_typed, typed) and not box.is_revealed():
		_mine(SoundBank.DIALOGUE_BLIP)
	_typed = typed


## The two campfires nearest to the player crackle, everything else is silent.
func _update_fires(feet: Vector2) -> void:
	var first: int = SoundRules.nearest_fire(_campfires, feet)
	var second: int = SoundRules.nearest_fire(_campfires, feet, first) if first >= 0 else -1
	effects.set_loop(0, SoundBank.CAMPFIRE, WorldState.tile_center(_campfires[first]) if first >= 0 else Vector2.INF)
	effects.set_loop(1, SoundBank.CAMPFIRE, WorldState.tile_center(_campfires[second]) if second >= 0 else Vector2.INF)


func campfire_count() -> int:
	return _campfires.size()


# --- Playing ---

func _state() -> GameState:
	return state_override if state_override != null else GameServer.state


func _is_quiet() -> bool:
	return Time.get_ticks_msec() < _quiet_until


func _is_me(id: int) -> bool:
	return id == player_id


## A sound of the local player: in the middle, full level.
func _mine(effect: StringName, gain: float = 1.0) -> void:
	if not _is_quiet():
		effects.play(effect, gain)


## A sound of player `id` at `at`: plain when that is us, else from there.
func _of_player(effect: StringName, id: int, at: Vector2, gain: float = 1.0) -> void:
	if _is_me(id):
		_mine(effect, gain)
	else:
		_at(effect, at, gain)


## The same for something a player does where it stands.
func _by_player(effect: StringName, id: int, gain: float = 1.0) -> void:
	if _is_me(id):
		_mine(effect, gain)
		return
	var state: GameState = _state()
	var other: PlayerState = state.players.get(id, null) if state != null else null
	if other != null:
		_at(effect, other.position, gain)


## A sound of a place in the world.
func _at(effect: StringName, at: Vector2, gain: float = 1.0, pitch: float = 1.0) -> void:
	if not _is_quiet():
		effects.play_at(effect, at, gain, pitch)


func _on_tile(effect: StringName, id: int, tile: Vector2i) -> void:
	_of_player(effect, id, WorldState.tile_center(tile))


func _entity(entity_id: int) -> EntityState:
	var state: GameState = _state()
	return state.entities.get(entity_id, null) if state != null else null


# --- World ---

func _on_world_loaded(_slug: String) -> void:
	begin()


func _on_stepped(feet: Vector2) -> void:
	_mine(_step_effect(feet))


func _on_other_stepped(_id: int, feet: Vector2) -> void:
	_at(_step_effect(feet), Interaction.feet_center(feet))


## The footstep on the ground under `feet`; &"" (nothing) without a game.
func _step_effect(feet: Vector2) -> StringName:
	var state: GameState = _state()
	if state == null:
		return &""
	var tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(feet))
	return FootstepRules.effect_for(Terrain.name_of(state.world.terrain_at(tile)), state.world.floor_at(tile))


func _on_event(e: GameEvent) -> void:
	# items_gained without its source (the typed signal) cannot tell a pickup from a harvest.
	if e.type == &"items_gained" and e.data.get("source") == "pickup":
		_by_player(SoundBank.PICKUP, e.player_id)
	_weapon_event(e)


## Weapons, bombs and skills of SPEC 11.7 with the sounds there are; the low pitch makes an
## explosion of falling stone.
func _weapon_event(e: GameEvent) -> void:
	match e.type:
		&"attack_swung":
			# This event comes before its typed signal, which knows no style.
			_style = SerialUtil.to_string_name(e.data.get("style"))
		&"explosion":
			_at(SoundBank.NODE_DEPLETED, e.data["position"], 1.0, BLAST_PITCH)
		&"ground_slam":
			_at(SoundBank.NODE_DEPLETED, e.data["position"], 1.0, SLAM_PITCH)
		&"lightning_struck":
			_at(SoundBank.CRIT, e.data["from"], 0.7, BOLT_PITCH)
		&"shadow_stepped":
			_of_player(SoundBank.DODGE, e.player_id, e.data["position"])
		&"projectile_removed":
			if e.data.get("reason") == "caught":
				_at(SoundBank.PLUCK, e.data["position"])


func _on_node_hit(id: int, tile: Vector2i, node_id: StringName, _hits_taken: int, _hits_needed: int) -> void:
	_on_tile(SoundRules.gather_effect(ContentDB.node(node_id)), id, tile)


func _on_node_depleted(tile: Vector2i, node_id: StringName, _depleted_to: StringName) -> void:
	_at(SoundRules.depleted_effect(ContentDB.node(node_id)), WorldState.tile_center(tile))


func _on_gather_failed(id: int, _tile: Vector2i, _reason: String) -> void:
	if _is_me(id):
		_mine(SoundBank.UI_ERROR)


func _on_item_used(id: int, _item_id: StringName) -> void:
	_by_player(SoundBank.EAT, id)


func _on_item_crafted(id: int, _recipe_id: StringName, _times: int) -> void:
	_by_player(SoundBank.CRAFT, id)


func _on_structure_placed(id: int, tile: Vector2i, structure: StringName) -> void:
	_on_tile(SoundBank.PLACE, id, tile)
	if structure == CAMPFIRE_ID and not _campfires.has(tile):
		_campfires.append(tile)


func _on_structure_removed(id: int, tile: Vector2i, structure: StringName) -> void:
	_on_tile(SoundBank.REMOVE, id, tile)
	if structure == CAMPFIRE_ID:
		_campfires.erase(tile)


func _on_door_toggled(tile: Vector2i, _open: bool) -> void:
	_at(SoundBank.DOOR, WorldState.tile_center(tile))


func _on_chest_opened(id: int, tile: Vector2i) -> void:
	_on_tile(SoundBank.CHEST, id, tile)


func _on_tile_tilled(id: int, tile: Vector2i) -> void:
	_on_tile(SoundBank.TILL, id, tile)


func _on_crop_planted(id: int, tile: Vector2i, _crop_id: StringName) -> void:
	_on_tile(SoundBank.PLANT, id, tile)


func _on_crop_watered(id: int, tile: Vector2i, _crop_id: StringName, _uses_left: int) -> void:
	_on_tile(SoundBank.WATER, id, tile)


func _on_can_refilled(id: int, tile: Vector2i) -> void:
	_on_tile(SoundBank.WATER, id, tile)


func _on_crop_harvested(id: int, tile: Vector2i, _crop_id: StringName, _removed: bool) -> void:
	_on_tile(SoundBank.HARVEST, id, tile)


# --- Combat ---

func _on_attack_swung(id: int, _aim: Vector2, _item: StringName, ranged: bool) -> void:
	_by_player(SoundRules.swing_effect(_style, ranged), id)
	_style = &""


func _on_skill_used(id: int, _skill_id: StringName, _slot: int, _aim: Vector2) -> void:
	_by_player(SoundBank.SKILL, id)


func _on_dodged(id: int, _direction: Vector2) -> void:
	_by_player(SoundBank.DODGE, id)


func _on_player_hit(id: int, _damage: int, hp_left: int, _source: Vector2, blocked: bool) -> void:
	if hp_left > 0: # else the faint says it
		_by_player(SoundBank.BLOCK if blocked else SoundBank.PLAYER_HURT, id)


func _on_player_fainted(id: int) -> void:
	_by_player(SoundBank.FAINT, id)


func _on_enemy_hit(id: int, entity_id: int, _damage: int, crit: bool, _hp_left: int) -> void:
	var enemy: EntityState = _entity(entity_id)
	if enemy != null:
		_at(SoundBank.CRIT if crit else SoundBank.HIT, enemy.position)
	elif _is_me(id): # killed by this hit and already gone; enemy_killed has the place
		_mine(SoundBank.CRIT if crit else SoundBank.HIT)


func _on_enemy_killed(_entity_id: int, _def_id: StringName, _killer: int, _xp: int, at: Vector2) -> void:
	_at(SoundBank.ENEMY_DEATH, at)


## A melee swing; a thrown or shot projectile sounds when it appears.
func _on_enemy_attacked(entity_id: int, attack_id: StringName) -> void:
	var enemy: EntityState = _entity(entity_id)
	var def: EnemyDef = Enemies.def_of(enemy) if enemy != null else null
	if def == null:
		return
	for attack: Dictionary in def.attacks:
		if attack.get("id", &"") == attack_id and attack.get("kind") == EnemyDef.ATTACK_PROJECTILE:
			return
	_at(SoundBank.SWING, enemy.position, ENEMY_SWING_GAIN)


func _on_projectile_spawned(entity_id: int, _def_id: StringName, team: StringName) -> void:
	# A player's shot already sounded with attack_swung.
	if team == ProjectileSystem.TEAM_PLAYER:
		return
	var projectile: EntityState = _entity(entity_id)
	if projectile != null:
		_at(SoundBank.BOW, projectile.position)


## In co-op only for the players whose screen showed the fight.
func _on_boss_defeated(_def_id: StringName) -> void:
	if GameServer.role != GameServer.ROLE_OFFLINE and not _boss_shown:
		return
	if not _is_quiet():
		effects.play(SoundBank.BOSS_ROAR, 1.0, DEFEATED_ROAR_PITCH)


# --- Progress ---

func _on_level_up(id: int, _level: int, _points: int) -> void:
	_by_player(SoundBank.LEVEL_UP, id)


func _on_quest_started(id: int, _quest: StringName) -> void:
	if _is_me(id):
		_mine(SoundBank.QUEST_STARTED)


func _on_quest_completed(id: int, _quest: StringName, _xp: int, _items: Dictionary, _recipes: Array) -> void:
	if _is_me(id):
		_mine(SoundBank.QUEST_COMPLETE)


func _on_traded(id: int, _npc: int, _item: StringName, _count: int, _buy: bool, _price: int) -> void:
	if _is_me(id):
		_mine(SoundBank.COIN)


func _on_slept(id: int, _day: int) -> void:
	if _is_me(id):
		_mine(SoundBank.SLEEP)


# --- Interface ---

func _on_panel_changed(panel: StringName) -> void:
	ui.queue(SoundRules.panel_effect(_panel, panel))
	_panel = panel
	_typed = 0


func _on_command_sent(cmd: Command) -> void:
	ui.say(SoundRules.command_effect(cmd.type_name()))


## The player's panel command failed (shown as a toast).
func _on_command_rejected(id: int, command: StringName, reason: String) -> void:
	if _is_me(id) and (reason == WeaponFx.NO_CHARGE or not PanelRules.toast_text(command, reason).is_empty()):
		ui.say(SoundBank.UI_ERROR)


func _on_pause_changed(paused: bool) -> void:
	ui.queue(SoundBank.UI_CONFIRM if paused else SoundBank.UI_BACK)


func _on_pause_screen_changed(screen: StringName) -> void:
	if screen == PauseMenu.SCREEN_PAUSE:
		ui.queue(SoundBank.UI_BACK)
