class_name Hud
extends CanvasLayer
## Overworld HUD (SPEC 4.13, 8) of the local player `player_id`, on its own canvas
## layer above the world, so the night tint (NightTint) never touches it. Build it with
## Hud.create() and add it to the game scene. View only: reads GameServer.state,
## listens to its signals, never changes state.
##
## Layout at 480x270, whole pixels, MARGIN px from the screen edges: StatsPanel top
## left; ClockPanel top right with the QuestTracker GAP px below it (hidden until a
## quest system exists: set_quest()); Hotbar centred at the bottom with the Q/R panel
## right of it; the InteractionPrompt beside the target tile; the fainted message
## centred horizontally in the upper third of the screen, above the player (who stands
## at the screen centre).
##
## Task 17b: the Q/R slots show the icons of the skills in player.skill_slots (bound on
## start and again on skill_assigned / skill_unlocked for this player; the cooldown
## sweep stays on top); the LevelToast (level_up, skill_unlocked) sits centred in the
## upper third like the fainted message; the PointsHint "[K] N stat points" sits GAP px
## under the stats panel while points are unspent.
##
## Every frame, after the main scene moved the camera (process_priority
## PROCESS_PRIORITY): stats, starving warning, clock, prompt and fainted message from
## the state. The prompt shows HudModel.interaction_verb() for Interaction.target() (the
## tile TargetOutline outlines) at HudModel.prompt_position(), converted to the screen
## with the viewport's canvas (camera) transform. The hotbar is bound once and again on
## hotbar_changed, inventory_changed and player_respawned (fainting drops items without
## an inventory_changed event) for this player.

const SCENE_PATH: String = "res://src/game/hud/hud.tscn"
## Canvas layer: above the world (0), below the debug overlay (10).
const LAYER: int = 5
## Runs after the main scene's _process (priority 0), which moves the camera.
const PROCESS_PRIORITY: int = 10
const MARGIN: int = 4
const GAP: int = 2
const FAINTED_TEXT: String = "You passed out..."

@export var player_id: int = 1

@onready var stats: StatsPanel = $Stats
@onready var clock: ClockPanel = $Clock
@onready var quest_tracker: QuestTracker = $QuestTracker
@onready var hotbar: Hotbar = $Hotbar
@onready var prompt: InteractionPrompt = $Prompt
@onready var fainted_message: HudMessage = $Fainted

var level_toast: LevelToast = null
var points_hint: PointsHint = null


## A new HUD instance (hud.tscn).
static func create() -> Hud:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	return packed.instantiate() as Hud


func _ready() -> void:
	layer = LAYER
	process_priority = PROCESS_PRIORITY
	fainted_message.set_text(FAINTED_TEXT)
	fainted_message.hide()
	prompt.hide()
	points_hint = PointsHint.new()
	add_child(points_hint)
	level_toast = LevelToast.new()
	add_child(level_toast)
	GameServer.hotbar_changed.connect(_on_hotbar_changed)
	GameServer.inventory_changed.connect(_on_inventory_changed)
	GameServer.player_respawned.connect(_on_player_respawned)
	GameServer.level_up.connect(_on_level_up)
	GameServer.skill_unlocked.connect(_on_skill_unlocked)
	GameServer.event.connect(_on_event)
	_bind_hotbar()
	_bind_skills()
	_update()


func _exit_tree() -> void:
	if GameServer.hotbar_changed.is_connected(_on_hotbar_changed):
		GameServer.hotbar_changed.disconnect(_on_hotbar_changed)
		GameServer.inventory_changed.disconnect(_on_inventory_changed)
		GameServer.player_respawned.disconnect(_on_player_respawned)
		GameServer.level_up.disconnect(_on_level_up)
		GameServer.skill_unlocked.disconnect(_on_skill_unlocked)
		GameServer.event.disconnect(_on_event)


func _process(delta: float) -> void:
	level_toast.advance(delta)
	_update()


## Shows `quest` in the quest tracker ({title, objectives: [{text, count, need}]});
## {} hides it.
func set_quest(quest: Dictionary) -> void:
	quest_tracker.set_quest(quest)
	_layout()


func _player(state: GameState) -> PlayerState:
	if state == null or not state.players.has(player_id):
		return null
	return state.players[player_id]


func _update() -> void:
	var state: GameState = GameServer.state
	var player: PlayerState = _player(state)
	if player == null:
		return
	stats.set_values(player.hp, player.max_hp, player.hunger, SurvivalSystem.HUNGER_MAX,
			player.stamina, player.max_stamina)
	stats.set_starving(player.starving)
	clock.set_clock(HudModel.clock_text(state.clock), HudModel.shows_moon(state.clock.phase()))
	fainted_message.visible = player.fainted
	points_hint.set_points(player.stat_points)
	for slot: int in PlayerState.SKILL_SLOT_COUNT:
		hotbar.skills[slot].set_cooldown(skill_cooldown_fraction(player, slot, GameServer.tick_fraction()))
	_layout()
	_update_prompt(state, player)


## Q/R sweep (task 16a): part of the cooldown of the skill in `slot` still to run, from
## PlayerState.skill_cooldowns, moving smoothly between ticks (`fraction` =
## GameServer.tick_fraction()); 0 for an empty slot or a ready skill.
static func skill_cooldown_fraction(player: PlayerState, slot: int, fraction: float) -> float:
	if slot < 0 or slot >= player.skill_slots.size():
		return 0.0
	var skill_id: StringName = player.skill_slots[slot]
	var left: int = player.skill_cooldowns.get(skill_id, 0)
	var skill: SkillDef = ContentDB.skill(skill_id) if not skill_id.is_empty() else null
	if left <= 0 or skill == null or skill.cooldown_ticks <= 0:
		return 0.0
	return clampf((float(left) - clampf(fraction, 0.0, 1.0)) / float(skill.cooldown_ticks), 0.0, 1.0)


func _update_prompt(state: GameState, player: PlayerState) -> void:
	var target: Dictionary = Interaction.target(state, player_id)
	var tile: Vector2i = target["tile"]
	var verb: String = "" if player.fainted else HudModel.interaction_verb(target, state.world.is_door_open(tile))
	if verb.is_empty():
		prompt.hide()
		return
	prompt.set_verb(verb)
	var prompt_size: Vector2i = _fit(prompt)
	var screen: Vector2 = get_viewport().get_canvas_transform() * Vector2(tile * WorldMap.TILE_SIZE)
	prompt.position = Vector2(HudModel.prompt_position(Vector2i(screen.round()), prompt_size,
			player.facing, _screen_size()))
	prompt.show()


func _layout() -> void:
	var screen: Vector2i = _screen_size()
	stats.position = Vector2(MARGIN, MARGIN)
	_fit(stats)
	var clock_size: Vector2i = _fit(clock)
	clock.position = Vector2(screen.x - MARGIN - clock_size.x, MARGIN)
	if quest_tracker.visible:
		var quest_size: Vector2i = Vector2i(quest_tracker.get_combined_minimum_size())
		quest_size.x = maxi(quest_size.x, clock_size.x)
		quest_tracker.size = Vector2(quest_size)
		quest_tracker.position = Vector2(screen.x - MARGIN - quest_size.x, MARGIN + clock_size.y + GAP)
	hotbar.position = Vector2(floori((screen.x - hotbar.items_width()) / 2.0),
			screen.y - MARGIN - int(hotbar.size.y))
	if fainted_message.visible:
		var message_size: Vector2i = _fit(fainted_message)
		fainted_message.position = Vector2(floori((screen.x - message_size.x) / 2.0),
				floori(screen.y / 3.0) - floori(message_size.y / 2.0))
	if points_hint.visible:
		_fit(points_hint)
		points_hint.position = Vector2(MARGIN, MARGIN + int(stats.size.y) + GAP)
	if level_toast.visible:
		var toast_size: Vector2i = _fit(level_toast)
		level_toast.position = Vector2(floori((screen.x - toast_size.x) / 2.0),
				floori(screen.y / 3.0) - floori(toast_size.y / 2.0))


## Sizes `control` to its minimum size (whole pixels) and returns that size.
static func _fit(control: Control) -> Vector2i:
	var fitted: Vector2i = Vector2i(control.get_combined_minimum_size())
	control.size = Vector2(fitted)
	return fitted


func _screen_size() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size)


func _bind_hotbar() -> void:
	var player: PlayerState = _player(GameServer.state)
	if player == null:
		return
	hotbar.set_slots(HudModel.hotbar_slots(player.inventory))
	hotbar.set_selected(player.hotbar_index)


## Shows the icons of the skills in the player's Q/R slots (HudModel.skill_icon_key()).
func _bind_skills() -> void:
	var player: PlayerState = _player(GameServer.state)
	if player == null:
		return
	for slot: int in hotbar.skills.size():
		var skill_id: StringName = player.skill_slots[slot] if slot < player.skill_slots.size() else &""
		var key: StringName = HudModel.skill_icon_key(skill_id)
		hotbar.skills[slot].set_icon(null if key.is_empty() else UiAssets.skill_icon(key))


func _on_hotbar_changed(changed_player_id: int, index: int) -> void:
	if changed_player_id == player_id:
		hotbar.set_selected(index)


func _on_inventory_changed(changed_player_id: int) -> void:
	if changed_player_id == player_id:
		_bind_hotbar()


func _on_player_respawned(changed_player_id: int, _position: Vector2) -> void:
	if changed_player_id == player_id:
		_bind_hotbar()


func _on_level_up(changed_player_id: int, level: int, _points: int) -> void:
	if changed_player_id == player_id:
		level_toast.add_level_up(level, Progression.STAT_POINTS_PER_LEVEL)


func _on_skill_unlocked(changed_player_id: int, skill_id: StringName) -> void:
	if changed_player_id != player_id:
		return
	var skill: SkillDef = ContentDB.skill(skill_id)
	level_toast.add_skill(skill.display_name if skill != null else String(skill_id))
	_bind_skills()


func _on_event(e: GameEvent) -> void:
	if e.type == &"skill_assigned" and e.player_id == player_id:
		_bind_skills()
