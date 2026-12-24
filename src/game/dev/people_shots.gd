extends "res://src/game/dev/story_preview.gd"
## Dev scene for task "people on screen" (SPEC 11.8, 11.10): stages the real game and saves a
## picture of everything that shows the people and the player's news: the talk window of all
## seven, the gift strip, the shop of a friend, the jobs, bubbles, going in and out, the
## buff bar, the map with every kind of marker, a mark for friends and a hint. Windowed:
##   tools/godot.sh --path . res://src/game/dev/people_shots.tscn -- --out=<folder> [--only=<part of a name>]
## Saves people_<name>.png and people_<name>_3x.png. No world is saved; settings stay in
## memory. Dev only: it writes GameServer.state directly.

const UPSCALE: int = 3
const SETTLE: int = 3
## Gives up then: an error in a step would leave the window open.
const MAX_SECONDS: float = 100.0
const PEOPLE: Array[StringName] = [&"hermit", &"smith", &"farmer", &"ranger", &"trader", &"alchemist", &"fisher"]
const AREA: Vector2i = Vector2i(15, 9)
const STUFF: Array[Array] = [
	[&"iron_sword", 1], [&"iron_axe", 1], [&"berries", 6], [&"bread", 2], [&"torch", 5], [&"bandage", 2], [&"coin", 185],
	[&"wolf_pelt", 1], [&"slime_gel", 6], [&"copper_ore", 10], [&"bone", 3],
]

var _out: String = ""
var _only: String = ""
var _middle: Vector2i = Vector2i.ZERO
var _state: GameState = null
var _player: PlayerState = null
var _panels: PanelManager = null


func _init() -> void:
	shot = "people"


func _ready() -> void:
	GameServer.make_friend_codes = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	if _out.is_empty():
		push_error("people_shots: --out=<folder> is missing")
		get_tree().quit(1)
		return
	super()
	if _main == null:
		get_tree().quit(1)
		return
	_panels = _main.get("panels") as PanelManager
	_run.call_deferred()


## The staged place is _middle, a clearing; the shots change the rest.
func stage(state: GameState, player: PlayerState) -> void:
	_state = state
	_player = player
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	state.world.enemy_spawning = false
	_middle = DevPaths.make_open_area(state, state.npcs[&"hermit"].home_tile, -AREA / 2, AREA)
	player.position = DevPaths.stand_position(_middle)
	player.facing = Vector2i.RIGHT
	for i: int in STUFF.size():
		player.inventory.set_slot(i, ItemStack.new(STUFF[i][0], STUFF[i][1]))


func _process(_delta: float) -> void:
	pass


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out) if _out.begins_with("res://") else _out)
	get_viewport().gui_disable_input = true
	get_tree().create_timer(MAX_SECONDS).timeout.connect(get_tree().quit.bind(1))
	await _frames(5)
	await _talks()
	await _gifts()
	await _shop()
	await _jobs()
	await _bubbles()
	await _night()
	await _buffs()
	await _pings()
	await _hints()
	get_tree().quit()


# --- The talk window ----------------------------------------------------------------------

func _talks() -> void:
	for i: int in PEOPLE.size():
		if not _wanted("talk_%s" % PEOPLE[i]):
			continue
		await _start_talk(PEOPLE[i], 13 + i * 15)
		await _seconds(0.14)
		if i % 2 == 0:
			await _shot("talk_%s_typing" % PEOPLE[i])
		_panels.dialogue_box.skip_reveal()
		_panels.dialogue_box.hearts.tell()
		_panels.dialogue_box.hover_choice(0)
		await _shot("talk_%s" % PEOPLE[i])
		await _end()


func _gifts() -> void:
	if not _wanted("gift"):
		return
	await _start_talk(&"hermit", 53)
	var box: DialogueBox = _panels.dialogue_box
	box.skip_reveal()
	box.hover_gift(true)
	await _shot("gift_offer")
	box.open_gifts()
	await _frames(2)
	box.gift_strip._on_slot_hover(box.gift_strip.slots[2], true)
	await _shot("gift_strip")
	box.give(2)
	await _ticks(2)
	await _seconds(0.45)
	await _shot("gift_liked_filling")
	box.skip_reveal()
	await _seconds(1.0)
	await _shot("gift_liked")
	await _end()
	await _start_talk(&"hermit", 53)
	box.skip_reveal()
	await _shot("gift_given_today")
	await _end()
	await _start_talk(&"smith", 20)
	box.skip_reveal()
	_state.players[1].inventory.set_slot(12, ItemStack.new(ContentDB.npc(&"smith").dislikes[0], 1))
	box.give(12)
	await _ticks(2)
	await _shot("gift_disliked")
	await _end()


func _shop() -> void:
	if not _wanted("shop"):
		return
	for who: Array in [[&"trader", 100], [&"smith", 0], [&"alchemist", 62]]:
		await _start_talk(who[0], who[1])
		var npc: EntityState = Npcs.entity_of(_state, who[0])
		for i: int in _panels.dialogue_box.view()["choices"].size():
			if str(_panels.dialogue_box.view()["choices"][i]["text"]).contains("wares") \
					or str(_panels.dialogue_box.view()["choices"][i]["text"]).contains("trade"):
				_panels.dialogue_box.skip_reveal()
				_panels.dialogue_box.choose(i)
		await _ticks(2)
		if _panels.open_panel() != PanelRules.SHOP:
			_player.trading_npc = npc.id
			_panels.open_shop(npc.id)
		_panels.shop_panel.hover_button("b1", 5)
		await _shot("shop_%s" % who[0])
		await _end()


# --- Jobs ---------------------------------------------------------------------------------

func _jobs() -> void:
	if not _wanted("jobs"):
		return
	_player.quests.active[&"hermit_firewood"] = PackedInt32Array([2])
	_player.quests.tracked = &"hermit_firewood"
	_player.quests.completed[ContentDB.quest_ids()[0]] = true
	_take_job(&"smith", &"smith_coal", 2)
	_take_job(&"farmer", &"farmer_goblins", 99)
	_take_job(&"fisher", &"fisher_planks", 3)
	GameServer.job_ready.emit(1, &"farmer", &"farmer_goblins")
	await _shot("jobs_hud")
	_panels.open(PanelRules.QUESTS)
	_panels.quest_panel.select(&"job:farmer")
	await _shot("jobs_log_ready")
	_panels.quest_panel.select(&"job:fisher")
	_panels.quest_panel.give_up_button.pressed.emit()
	await _shot("jobs_log_give_up")
	_panels.quest_panel.select(&"hermit_firewood")
	await _shot("jobs_log_quest")
	_panels.close()
	for npc_id: StringName in _player.bonds:
		_player.bonds[npc_id].job_id = &""
	_player.quests.active.clear()


func _take_job(npc_id: StringName, job_id: StringName, progress: int) -> void:
	var bond: NpcBond = Friendship.bond_of(_player, npc_id)
	bond.job_id = job_id
	bond.job_day = _state.clock.day
	bond.job_progress = progress


# --- Bubbles and houses -------------------------------------------------------------------

func _bubbles() -> void:
	if not _wanted("bubbles"):
		return
	var bubbles: PeopleBubbles = (_main.get("people") as PeopleOverlay).bubbles
	for big: bool in [false, true]:
		var settings: SettingsModel = SettingsModel.new()
		settings.big_messages = big
		GameSettings.update(settings)
		# Somebody at every edge, two side by side and one with an emote.
		var places: Dictionary[StringName, Vector2i] = {&"hermit": Vector2i(-3, 0), &"farmer": Vector2i(2, 0),
				&"smith": Vector2i(-1, 2), &"trader": Vector2i(0, -2), &"ranger": Vector2i(14, 3), &"fisher": Vector2i(-14, 1),
				&"alchemist": Vector2i(4, 3)}
		for npc_id: StringName in places:
			_bring(npc_id, places[npc_id])
		await _ticks(3)
		for npc_id: StringName in places:
			var npc: int = Npcs.entity_of(_state, npc_id).id
			if npc_id == &"smith" or npc_id == &"alchemist":
				bubbles.on_emote(0, npc, &"heart" if npc_id == &"smith" else &"wave")
			else:
				bubbles.say(npc, _longest_bark(npc_id) if npc_id != &"trader" else "Hello, dear!")
		await _seconds(0.4)
		await _shot("bubbles_big" if big else "bubbles")
		await _end()
	GameSettings.update(SettingsModel.new())
	var row: int = 0
	for emote: StringName in Npcs.EMOTES:
		_bring(PEOPLE[row], Vector2i(-5 + row * 2, 1))
		row += 1
	await _ticks(3)
	for i: int in Npcs.EMOTES.size():
		bubbles.on_emote(0, Npcs.entity_of(_state, PEOPLE[i]).id, Npcs.EMOTES[i])
	await _seconds(0.4)
	await _shot("bubbles_emotes")
	await _end()


func _longest_bark(npc_id: StringName) -> String:
	var out: String = ""
	for line: Dictionary in ContentDB.bark(npc_id).lines:
		if DialogueDef.text_of(line).length() > out.length():
			out = DialogueDef.text_of(line)
	return out


## The Hermit's house at one o'clock, and the Hermit half way in.
func _night() -> void:
	if not _wanted("night"):
		return
	_state.clock.tick_in_day = ClockState.ticks_at(1, 0)
	var home: Vector2i = Npcs.door_tile(_state.world.map.dwellings[&"hermit"])
	_player.position = DevPaths.stand_position(home + Vector2i(1, 2))
	var npc: EntityState = _bring(&"hermit", home - _middle)
	await _ticks(10)
	GameServer.npc_went_inside.emit(&"hermit", npc.id, npc.position)
	_state.entities.erase(npc.id)
	_state.npcs[&"hermit"].entity_id = 0
	_state.npcs[&"hermit"].inside = true
	await _seconds(0.2)
	await _shot("night_going_in")
	await _seconds(0.8)
	await _shot("night_asleep")
	_state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	_player.position = DevPaths.stand_position(_middle)
	_state.npcs[&"hermit"].inside = false


# --- Buff bar -----------------------------------------------------------------------------

func _buffs() -> void:
	if not _wanted("buffs"):
		return
	var hud: Hud = _main.get("hud") as Hud
	_player.stat_points = 2
	for id: StringName in [&"speed", &"luck"]:
		_player.buffs[id] = 4800 if id == &"luck" else 1900
	await _ticks(2)
	await _seconds(BuffBar.ANNOUNCE_SECONDS)
	hud.buff_bar.set_process(false)
	hud.buff_bar.hover(0)
	await _shot("buffs")
	hud.buff_bar.hover(-1)
	hud.buff_bar.set_process(true)
	# All status effects and the heat at once.
	hud.set_process(false)
	var list: Array[Dictionary] = hud.effect_list.update(_state, _player)
	var seconds: int = 3
	for id: StringName in EffectList.STATUS:
		list.append({"id": id, "icon": UiAssets.effect_icon(id), "name": EffectList.STATUS[id][0],
				"text": EffectList.STATUS[id][1], "fraction": seconds / 16.0, "seconds": seconds, "good": false})
		seconds += 3
	list.append({"id": EffectList.HOT, "icon": EffectList.HOT_ICON, "name": EffectList.HOT_NAME,
			"text": EffectList.HOT_TEXT, "fraction": 1.0, "seconds": -1, "good": false})
	hud.buff_bar.show_effects(list)
	hud.buff_bar.set_process(false)
	hud._layout()
	hud.buff_bar.hover(7)
	await _shot("buffs_all")
	hud.buff_bar.set_process(true)
	hud.set_process(true)
	_player.buffs.clear()
	_player.stat_points = 0


# --- Pings and the map --------------------------------------------------------------------

func _pings() -> void:
	if not _wanted("ping") and not _wanted("map"):
		return
	var names: Array[String] = ["Robin", "Sam", "Alex"]
	for i: int in names.size():
		var friend: PlayerState = PlayerState.from_dict(_player.to_dict())
		friend.id = i + 2
		friend.name = names[i]
		friend.position += [Vector2(-60, 40), Vector2(500, -300), Vector2(-900, 700)][i]
		_state.players[friend.id] = friend
	await _ticks(2)
	GameServer.pinged.emit(1, _middle + Vector2i(4, -3))
	GameServer.pinged.emit(2, _middle + Vector2i(-6, 3))
	GameServer.pinged.emit(3, _middle + Vector2i(30, -22))
	GameServer.pinged.emit(4, _middle + Vector2i(-35, 9))
	await _seconds(0.7)
	await _shot("ping")
	# Everything the map can mark.
	for npc_id: StringName in PEOPLE:
		_player.found_npcs[npc_id] = true
	if Npcs.entity_of(_state, Npcs.TRADER) == null:
		Npcs.spawn(_state, Npcs.TRADER, _middle + Vector2i(20, 3))
	var bosses: Array[StringName] = []
	for lair_id: StringName in _state.world.map.lairs:
		var boss: EnemyDef = LairBoss.boss_def(lair_id)
		if boss != null:
			bosses.append(boss.id)
			_state.world.defeated_bosses[boss.id] = true
	_player.inventory.set_slot(14, Treasure.make_map(_state, _player.position))
	Animals.spawn(_state, &"wolf", _player.position + Vector2(40, 60), 1)
	Animals.spawn(_state, &"horse", _player.position + Vector2(-300, 90), 1)
	_state.world.put_structure(_middle + Vector2i(10, 12), WorldState.make_structure_entry(&"teleporter"))
	_state.world.put_structure(_middle + Vector2i(-20, -30), WorldState.make_structure_entry(&"teleporter"))
	await _ticks(2)
	for id: int in _state.players:
		GameServer.pinged.emit(id, _middle + Vector2i(12 * id - 40, -14 + 6 * id))
	_panels.open(PanelRules.MAP)
	await _ticks(3)
	await _shot("map")
	_panels.close()


# --- Hints --------------------------------------------------------------------------------

func _hints() -> void:
	if not _wanted("hint"):
		return
	var hints: HintView = (_main.get("people") as PeopleOverlay).hints
	HintStore.path = "user://_people_shots_hints.cfg"
	hints.set_process(false)
	Animals.spawn(_state, &"chicken", _player.position + Vector2(30, 12))
	await _ticks(3)
	hints.show_hint(HintRules.ANIMAL, 1.0)
	await _shot("hint")
	hints.show_hint(HintRules.NIGHT, 1.0)
	await _shot("hint_long")
	var settings: SettingsModel = SettingsModel.new()
	settings.big_messages = true
	GameSettings.update(settings)
	hints.show_hint(HintRules.FISHING, 1.0)
	await _shot("hint_big")
	GameSettings.update(SettingsModel.new())
	hints.show_hint(&"", 0.0)
	hints.set_process(true)


# --- Helpers ------------------------------------------------------------------------------

## Puts NPC `npc_id` right of the player and starts the talk, with `points` of friendship.
func _start_talk(npc_id: StringName, points: int) -> void:
	var npc: EntityState = _bring(npc_id, Vector2i(1, 0))
	Friendship.bond_of(_player, npc_id).friendship = points
	_player.facing = Vector2i.RIGHT
	talk(_state, npc.def_id)
	while _panels.open_panel() != PanelRules.DIALOGUE:
		await get_tree().process_frame


func _end() -> void:
	_panels.close()
	await _ticks(2)
	for npc: EntityState in Npcs.all(_state):
		if npc.position.distance_to(_player.position) < 100.0:
			npc.position += Vector2(0, 2000)
			_state.entities.erase(npc.id)
			_state.npcs[npc.def_id].entity_id = 0
	await _ticks(1)


## Puts NPC `npc_id` `offset` tiles from the middle; its home is there.
func _bring(npc_id: StringName, offset: Vector2i) -> EntityState:
	var npc: EntityState = Npcs.entity_of(_state, npc_id)
	if npc != null:
		_state.entities.erase(npc.id)
	return Npcs.spawn(_state, npc_id, _middle + offset)


func _wanted(shot_name: String) -> bool:
	return _only.is_empty() or shot_name.contains(_only) or _only.contains(shot_name)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	var target: int = GameServer.state.tick + count
	while GameServer.state.tick < target:
		await get_tree().process_frame


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await _frames(SETTLE)
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var stem: String = "%s/people_%s" % [_out, shot_name]
	image.save_png(stem + ".png")
	image.resize(image.get_width() * UPSCALE, image.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	image.save_png(stem + "_3x.png")
	print("Saved ", stem)
