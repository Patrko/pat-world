class_name Hud
extends CanvasLayer
## Overworld HUD (SPEC 4.13, 8) of the local player `player_id`, on its own canvas
## layer above the world, so the night tint (NightTint) never touches it. Build it with
## Hud.create() and add it to the game scene. View only: reads GameServer.state,
## listens to its signals, never changes state.
##
## Layout at 480x270, whole pixels, MARGIN px from the screen edges (SPEC 9.3):
## StatsPanel top left (badges and bars on the world, no panel); the ClockPanel pill
## top right with the QuestTracker GAP px below it (hidden with no active quest) and
## the QuestPing below that; the Hotbar's item slots centred at the bottom with its Q/R
## slots right of them; the InteractionPrompt next to the target's corner brackets
## with its pointer towards the target; the fainted message centred horizontally in
## the upper third of the screen, above the player (who stands at the screen centre).
##
## Task 17b: the Q/R slots show the icons of the skills in player.skill_slots (bound on
## start and again on skill_assigned / skill_unlocked for this player; the cooldown
## sweep stays on top); the LevelToast (level_up, skill_unlocked) sits centred in the
## upper third like the fainted message; the PointsHint "[K] N stat points" sits GAP px
## under the stats panel while points are unspent.
##
## Task 19a: the QuestTracker shows QuestLogModel.tracker_quest() (the tracked quest,
## else the first active one) live from the state; the QuestToast ("Quest complete!"
## with the rewards, quest_completed) sits in the upper third like the level-up toast
## (above it when both show); the QuestPing notes quest_progress and quest_ready quietly
## under the tracker. The interaction prompt says "Talk" for an NPC and hides while the
## player is in a dialogue (the dialogue box covers the hotbar then). Task 21: the NPC
## prompt never sits above the NPC (HudModel.prompt_position() `clear_above`), where its
## quest bubble and name label are. The save toast ("Saved", or "Autosave failed" in
## the warning colour) sits GAP px left of the clock for SAVE_TOAST_SECONDS after
## world_saved while the game is not paused (an autosave: the pause menu shows the
## result of its own saves).
##
## Task 27b (co-op): the CoopMessage at the top centre (below the boss bar when that shows):
## who joined or left, "2/3 in bed" while somebody waits, and how to get up. On a client the
## prompt follows the predicted player (`predicting`), who is ahead of the state.
##
## Bigger messages (AccessOptions): there is no room for them beside the clock, so the save
## toast and the quest ping stack up from the hotbar at the right edge instead, and the
## level-up toast waits until the quest toast is gone. Both keep below the co-op message and
## the notices of world events (event_rects).
##
## The level-up toast and the messages at the player's head ("+2 Wood", `numbers`) keep apart
## as well: a toast that comes when some are there takes a place clear of them and stays in it;
## while it shows, new ones and those the camera moves towards it stop at its edge.
##
## Every frame, after the main scene moved the camera (process_priority
## PROCESS_PRIORITY): stats, starving warning, clock, prompt and fainted message from
## the state. The prompt shows HudModel.interaction_verb() for Interaction.target() at
## HudModel.prompt_position() off the target's bracket bounds
## (TargetOutline.target_bounds() with world_view / npcs_view, which the main scene
## sets; without them the target tile), converted to the screen with the viewport's
## canvas (camera) transform. The hotbar is bound once and again on
## hotbar_changed, inventory_changed and player_respawned (fainting drops items without
## an inventory_changed event) for this player.

const SCENE_PATH: String = "res://src/game/hud/hud.tscn"
## Canvas layer: above the world (0), below the debug overlay (10).
const LAYER: int = 5
## Runs after the main scene's _process (priority 0), which moves the camera.
const PROCESS_PRIORITY: int = 10
const MARGIN: int = 4
const GAP: int = 2
const RIDER_STANDS_TICKS: int = 10
const FAINTED_TEXT: String = "You passed out..."
const SAVED_TEXT: String = "Saved"
const SAVE_FAILED_TEXT: String = "Autosave failed"
const SAVE_TOAST_SECONDS: float = 2.0

var player_id: int = GameServer.local_player_id

@onready var stats: StatsPanel = $Stats
@onready var clock: ClockPanel = $Clock
@onready var quest_tracker: QuestTracker = $QuestTracker
@onready var hotbar: Hotbar = $Hotbar
@onready var prompt: InteractionPrompt = $Prompt
@onready var fainted_message: HudMessage = $Fainted

var level_toast: LevelToast = null
var points_hint: PointsHint = null
## Shots left in the staffs, over the hotbar.
var charge_pips: ChargePips = null
var quest_toast: QuestToast = null
var quest_ping: QuestPing = null
var save_toast: HudMessage = null
## Feeds the tracker from the state every frame; off for the UI gallery's samples.
var track_quests: bool = true
## The world and NPC views the prompt reads its target's bracket bounds from (set by
## the main scene; null = the target tile).
var world_view: WorldView = null
var npcs_view: NpcsView = null
## Co-op client: the controller whose predicted tile and facing the prompt uses (set by the
## main scene); null = the state's.
var predicting: PlayerController = null
## The texts in the world, for the messages at the player's head (set by the main scene).
var numbers: DamageNumbers = null
## True while a panel is open: no prompt sticks out from under it.
var panel_open: bool = false
## True in build mode, whose bar takes the hotbar's place: no hotbar, no prompt.
var building: bool = false:
	set(value):
		building = value
		if is_node_ready():
			hotbar.visible = not value
var boss_bar: BossBar = null
var coop_message: CoopMessage = null
var coop_news: CoopNews = CoopNews.new()
## The jobs taken (JobsModel.tracker()), under the quest tracker, and their messages, which
## the quest ping shows when it is free and the player talks to nobody.
var job_tracker: QuestTracker = null
## The running buffs and status effects, under the stats.
var buff_bar: BuffBar = null
var effect_list: EffectList = EffectList.new()
var job_news: JobNews = JobNews.new()

## Places the world events take on the screen, and the room kept free left of the clock for
## the blood moon (EventHud sets both).
var event_rects: Array[Rect2i] = []
var clock_side: int = 0

## Where the rider was seen last, and since which tick.
var _rider_at: Vector2 = Vector2.INF
var _rider_since: int = 0
var _save_toast_left: float = 0.0
## Where the level-up toast stands, from its usual place, while it shows.
var _level_shift: int = 0
var _level_shown: bool = false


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
	charge_pips = ChargePips.new(hotbar)
	hotbar.add_child(charge_pips)
	level_toast = LevelToast.new()
	add_child(level_toast)
	quest_toast = QuestToast.new()
	add_child(quest_toast)
	quest_ping = QuestPing.new()
	add_child(quest_ping)
	job_tracker = QuestTracker.new()
	job_tracker.name = "JobTracker"
	add_child(job_tracker)
	buff_bar = BuffBar.new()
	add_child(buff_bar)
	job_news.local_id = player_id
	GameServer.job_taken.connect(job_news.taken)
	GameServer.job_dropped.connect(job_news.dropped)
	GameServer.job_progress.connect(job_news.progress)
	GameServer.job_ready.connect(job_news.ready)
	GameServer.job_completed.connect(job_news.completed)
	save_toast = HudMessage.new()
	save_toast.name = "SaveToast"
	save_toast.hide()
	add_child(save_toast)
	coop_message = CoopMessage.new()
	add_child(coop_message)
	coop_news.local_id = player_id
	GameServer.player_joined.connect(coop_news.player_joined)
	GameServer.player_left.connect(coop_news.player_left)
	GameServer.friend_code_changed.connect(_on_friend_code_changed)
	GameServer.hotbar_changed.connect(_on_hotbar_changed)
	GameServer.inventory_changed.connect(_on_inventory_changed)
	GameServer.player_respawned.connect(_on_player_respawned)
	GameServer.level_up.connect(_on_level_up)
	GameServer.skill_unlocked.connect(_on_skill_unlocked)
	GameServer.event.connect(_on_event)
	GameServer.quest_progress.connect(_on_quest_progress)
	GameServer.quest_ready.connect(_on_quest_ready)
	GameServer.quest_completed.connect(_on_quest_completed)
	GameServer.world_saved.connect(_on_world_saved)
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
		GameServer.quest_progress.disconnect(_on_quest_progress)
		GameServer.quest_ready.disconnect(_on_quest_ready)
		GameServer.quest_completed.disconnect(_on_quest_completed)
		GameServer.world_saved.disconnect(_on_world_saved)
		GameServer.player_joined.disconnect(coop_news.player_joined)
		GameServer.player_left.disconnect(coop_news.player_left)
		GameServer.job_taken.disconnect(job_news.taken)
		GameServer.job_dropped.disconnect(job_news.dropped)
		GameServer.job_progress.disconnect(job_news.progress)
		GameServer.job_ready.disconnect(job_news.ready)
		GameServer.job_completed.disconnect(job_news.completed)
		GameServer.friend_code_changed.disconnect(_on_friend_code_changed)


func _on_friend_code_changed() -> void:
	coop_news.friend_code_changed(GameServer.friend_code_status())


func _process(delta: float) -> void:
	quest_toast.advance(delta)
	var waits: bool = AccessOptions.big_messages and quest_toast.visible
	level_toast.modulate.a = 0.0 if waits else 1.0
	if not waits:
		level_toast.advance(delta)
	quest_ping.advance(delta)
	coop_news.advance(delta)
	job_news.advance(delta)
	if save_toast.visible:
		_save_toast_left -= delta
		if _save_toast_left <= 0.0:
			save_toast.hide()
	_update()


## Reads everything again from GameServer.state, which is another object now (co-op resync).
func rebind() -> void:
	_bind_hotbar()
	_bind_skills()
	_update()


## Shows `quest` in the quest tracker ({title, objectives: [{text, count, need}]});
## {} hides it. Stops the live tracking from the state (samples, the UI gallery).
func set_quest(quest: Dictionary) -> void:
	track_quests = false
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
	stats.set_cold(Warmth.is_cold(state, player_id))
	clock.set_clock(HudModel.clock_text(state.clock), HudModel.shows_moon(state.clock.phase()))
	fainted_message.set_text(FAINTED_TEXT)
	fainted_message.visible = player.fainted
	points_hint.set_points(player.stat_points)
	buff_bar.show_effects(effect_list.update(state, player))
	for slot: int in PlayerState.SKILL_SLOT_COUNT:
		hotbar.skills[slot].set_cooldown(skill_cooldown_fraction(player, slot, GameServer.tick_fraction()))
	coop_message.show_lines(coop_news.lines(), CoopNews.sleep_line(state), CoopNews.hint(state, player_id))
	if track_quests:
		quest_tracker.set_quest(QuestLogModel.tracker_quest(state, player_id))
		# A window would cut the jobs off; the talk window is below them.
		job_tracker.set_quest({} if panel_open and player.dialogue_npc == 0 else JobsModel.tracker(state, player_id))
	if not quest_ping.visible and player.dialogue_npc == 0:
		quest_ping.ping(job_news.take())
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
	var target: Dictionary = TargetFinder.find(state, player_id, predicting)
	var facing: Vector2i = player.facing if predicting == null else predicting.facing
	var tile: Vector2i = target["tile"]
	var verb: String = "" if not HudModel.shows_prompt(player) \
			else HudModel.interaction_verb(target, state.world.is_door_open(tile))
	verb = StructureVerbs.for_state(verb, state, player, target)
	if target.get("action") == Interaction.ACTION_DISMOUNT:
		# Not all the time: "Get off" is there when the horse stands.
		if player.position != _rider_at:
			_rider_at = player.position
			_rider_since = state.tick
		if state.tick - _rider_since < RIDER_STANDS_TICKS:
			verb = ""
	if verb.is_empty() or building or panel_open:
		prompt.hide()
		return
	prompt.set_verb(verb)
	var prompt_size: Vector2i = _fit(prompt)
	var world_bounds: Rect2i = TargetOutline.target_bounds(target, world_view, npcs_view)
	var to_screen: Transform2D = get_viewport().get_canvas_transform()
	var top_left: Vector2i = Vector2i((to_screen * Vector2(world_bounds.position)).round())
	var bottom_right: Vector2i = Vector2i((to_screen * Vector2(world_bounds.end)).round())
	var bounds: Rect2i = Rect2i(top_left, bottom_right - top_left)
	var clear_above: bool = target["kind"] == Interaction.KIND_NPC
	# An animal's bubble and hearts are above it; a rider's own horse has none.
	if target["kind"] == Interaction.KIND_ANIMAL and target.get("action") != Interaction.ACTION_DISMOUNT:
		clear_above = true
		# It need not stand exactly where the player looks: the sign keeps off the player.
		var animal: EntityState = state.entities.get(target.get("entity_id", 0), null)
		if animal != null:
			facing = HudModel.direction_to(animal.position - player.position, facing)
	var pos: Vector2i = HudModel.prompt_position(bounds, prompt_size, facing, _screen_size(), clear_above)
	var side: StringName = HudModel.prompt_side(facing, clear_above)
	prompt.position = Vector2(pos)
	prompt.set_pointer(side, HudModel.prompt_pointer(bounds, pos, prompt_size, side))
	# A toast says something new and goes soon; the prompt waits for it.
	var prompt_rect: Rect2 = Rect2(prompt.position, Vector2(prompt_size))
	prompt.visible = not [level_toast, quest_toast].any(func(toast: Control) -> bool:
		return toast.visible and toast.get_rect().intersects(prompt_rect))


func _layout() -> void:
	var screen: Vector2i = _screen_size()
	stats.position = Vector2(MARGIN, MARGIN)
	_fit(stats)
	var clock_size: Vector2i = _fit(clock)
	clock.position = Vector2(screen.x - MARGIN - clock_size.x, MARGIN)
	var right_bottom: int = MARGIN + clock_size.y
	for tracker: QuestTracker in [quest_tracker, job_tracker]:
		if not tracker.visible:
			continue
		var quest_size: Vector2i = Vector2i(tracker.get_combined_minimum_size())
		quest_size.x = maxi(quest_size.x, clock_size.x)
		tracker.size = Vector2(quest_size)
		tracker.position = Vector2(screen.x - MARGIN - quest_size.x, right_bottom + GAP)
		right_bottom += GAP + quest_size.y
	hotbar.position = Vector2(floori((screen.x - hotbar.items_width()) / 2.0),
			screen.y - MARGIN - int(hotbar.size.y))
	if AccessOptions.big_messages:
		var bottom: int = int(hotbar.position.y)
		for note: Control in [save_toast, quest_ping]:
			if note.visible:
				var note_size: Vector2i = _fit(note)
				bottom -= GAP + note_size.y
				note.position = Vector2(screen.x - MARGIN - note_size.x, bottom)
	else:
		if save_toast.visible:
			var toast_size: Vector2i = _fit(save_toast)
			save_toast.position = Vector2(int(clock.position.x) - clock_side - GAP - toast_size.x, MARGIN)
			if coop_message.visible and coop_message.get_rect().intersects(save_toast.get_rect()):
				save_toast.position.y = coop_message.get_rect().end.y + GAP
		if quest_ping.visible:
			var ping_size: Vector2i = _fit(quest_ping)
			quest_ping.position = Vector2(screen.x - MARGIN - ping_size.x, right_bottom + GAP)
	if fainted_message.visible:
		var message_size: Vector2i = _fit(fainted_message)
		fainted_message.position = Vector2(floori((screen.x - message_size.x) / 2.0),
				floori(screen.y / 3.0) - floori(message_size.y / 2.0))
	var left_bottom: int = MARGIN + int(stats.size.y) + GAP
	if buff_bar.visible:
		buff_bar.position = Vector2(MARGIN, left_bottom)
		left_bottom += int(buff_bar.size.y) + GAP
	# The tip of an effect lies over the hint's place.
	points_hint.modulate.a = 0.0 if buff_bar.tip.visible else 1.0
	if points_hint.visible:
		_fit(points_hint)
		points_hint.position = Vector2(MARGIN, left_bottom)
	if coop_message.visible:
		var message_size: Vector2i = _fit(coop_message)
		var top: int = MARGIN
		if boss_bar != null and boss_bar.is_shown():
			top = int(boss_bar.bar_origin().y) + BossBar.HEIGHT + BossBar.GAP + GAP
		coop_message.position = Vector2(floori((screen.x - message_size.x) / 2.0), top)
		# A big message would reach into the moon beside the clock.
		if clock_side > 0 and top == MARGIN:
			coop_message.position.x = clampf(clock.position.x - float(clock_side + GAP + message_size.x), float(MARGIN),
					coop_message.position.x)
	_layout_toasts(screen)


## The quest and level-up toasts, centred horizontally: the lower one centred on the
## upper third line (where one toast alone sits, clear of the player at the screen
## centre), the quest toast GAP px above the level-up toast when both show; further down when
## something is there already (_push_toasts()). For the level-up toast's place among the
## messages see _level_shift_for().
func _layout_toasts(screen: Vector2i) -> void:
	var shows_level: bool = level_toast.visible and level_toast.modulate.a > 0.0
	if not shows_level:
		_level_shift = 0
	elif not _level_shown:
		_level_shift = _level_shift_for(screen)
	_level_shown = shows_level
	_place_toasts(screen, _level_shift)
	if numbers == null:
		return
	var to_world: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
	var blocked: Array[Rect2] = []
	if shows_level:
		for toast: Control in [level_toast, quest_toast]:
			if toast.visible:
				blocked.append(to_world * toast.get_rect().grow(1.0))
	numbers.keep_clear(blocked, (to_world * Vector2(0, MARGIN)).y)


## How far from its usual place a new level-up toast stands: the first of here, above the
## messages at the player's head and below the player where it covers none of them.
func _level_shift_for(screen: Vector2i) -> int:
	var area: Rect2 = numbers.message_area() if numbers != null else Rect2()
	if not area.has_area():
		return 0
	area = get_viewport().get_canvas_transform() * area
	_place_toasts(screen, 0)
	var usual: Rect2 = level_toast.get_rect()
	var below: float = maxf(area.end.y, screen.y / 2.0 + 4.0) + GAP
	for top: float in [usual.position.y, floorf(area.position.y) - GAP - usual.size.y, ceilf(below)]:
		if top < MARGIN or top + usual.size.y + GAP > hotbar.position.y:
			continue
		var shift: int = int(top - usual.position.y)
		_place_toasts(screen, shift)
		if [level_toast, quest_toast].all(func(toast: Control) -> bool:
			return not toast.visible or not toast.get_rect().grow(1.0).intersects(area)):
			return shift
	return 0


func _place_toasts(screen: Vector2i, level_shift: int) -> void:
	var y: int = floori(screen.y / 3.0)
	var below: Control = null
	for toast: Control in [level_toast, quest_toast]:
		if not toast.visible:
			continue
		var fitted: Vector2i = _fit(toast)
		var stands_alone: bool = below == null or AccessOptions.big_messages
		var top: int = y - floori(fitted.y / 2.0) if stands_alone else int(below.position.y) - GAP - fitted.y
		if toast == level_toast:
			top += level_shift
		elif level_shift != 0 and top < MARGIN and not stands_alone:
			top = int(below.get_rect().end.y) + GAP
		toast.position = Vector2(floori((screen.x - fitted.x) / 2.0), maxi(top, MARGIN))
		below = toast
	_push_toasts()


## Moves both toasts down, together, until they are below the co-op message and
## the notice they would cover.
func _push_toasts() -> void:
	var taken: Array[Rect2i] = event_rects.duplicate()
	if coop_message.visible:
		taken.append(Rect2i(coop_message.get_rect()))
	taken.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return a.position.y < b.position.y)
	for rect: Rect2i in taken:
		var push: int = 0
		for toast: Control in [level_toast, quest_toast]:
			if toast.visible and Rect2i(toast.get_rect()).grow(GAP - 1).intersects(rect):
				push = maxi(push, rect.end.y + GAP - int(toast.position.y))
		for toast: Control in [level_toast, quest_toast]:
			toast.position.y += float(push)


## The places of what shows now, on the screen: bubbles over the world keep clear of them.
func covered_rects() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for control: Control in [stats, buff_bar, clock, quest_tracker, job_tracker, quest_ping, save_toast, points_hint, hotbar,
			prompt, coop_message, level_toast, quest_toast, fainted_message]:
		if control.visible:
			out.append(Rect2i(control.get_rect()))
	out.append_array(event_rects)
	return out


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
	charge_pips.update_from(player)


## The staff in the hand has no charge left: its slot shakes.
func staff_empty() -> void:
	var player: PlayerState = _player(GameServer.state)
	if player != null:
		charge_pips.shake(player.hotbar_index)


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


## Shows the save toast for `ok` (class comment).
func show_save_toast(ok: bool) -> void:
	save_toast.set_text(SAVED_TEXT if ok else SAVE_FAILED_TEXT)
	save_toast.label.theme_type_variation = &"" if ok else &"LabelWarning"
	save_toast.show()
	_save_toast_left = SAVE_TOAST_SECONDS
	_layout()


func _on_world_saved(ok: bool, _reason: String) -> void:
	if not GameServer.paused:
		show_save_toast(ok)


func _on_event(e: GameEvent) -> void:
	if e.type == &"skill_assigned" and e.player_id == player_id:
		_bind_skills()


func _on_quest_progress(changed_player_id: int, quest: StringName, objective: int, value: int, count: int) -> void:
	if changed_player_id == player_id:
		quest_ping.ping(QuestLogModel.progress_ping(quest, objective, value, count))


func _on_quest_ready(changed_player_id: int, quest: StringName) -> void:
	if changed_player_id == player_id:
		quest_ping.ping(QuestLogModel.ready_ping(quest))


func _on_quest_completed(changed_player_id: int, quest: StringName, xp: int, items: Dictionary,
		recipes: Array) -> void:
	if changed_player_id == player_id:
		quest_toast.show_quest(quest, xp, items, recipes)
