extends Node
## Dev scene for the task 19a screenshots (dialogue box, trade window, quest log, world
## map, HUD quest tracker) in the real game. Capture it windowed with the capture tool:
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/story_dialogue.tscn --out=docs/screenshots/task19a_dialogue.png --delay=0.8
## story_dialogue / story_shop / story_questlog / story_map / story_tracker.tscn only
## differ in `shot`. Run normally it is a playable test bed (E on the Hermit or the
## trader, J, M, Esc).
##
## Before it instances main.tscn it stages a situation by writing GameServer.state
## directly. Dev only: views never do this. At noon with enemy spawning off, the player
## stands next to the Hermit (facing him; the Hermit is put on the open tile nearest
## his home, AREA_OFFSET / AREA_SIZES) with coins and loot in the inventory, a bed as
## the spawn point (the map's home marker says "Bed"), the Hermit, Smith and trader
## found (the trader is put on an open tile TRADER_MIN_TILES..TRADER_MAX_TILES from the
## Hermit; the Farmer stays unfound, so it is not on the map) and quests in
## several states: Firewood, Slime Trouble and A Safe Bed done; Wolves at Dusk active
## and tracked (2 of 4 wolves, 1 of 2 pelts held); Ore for the Forge ready to turn in
## (10 copper ore held). Without the task 19b NPC view in the main scene, this scene adds
## idle AnimatedCharacter stand-ins at the NPCs' feet (dev only).
## Then, by `shot`:
## - dialogue: E on the Hermit (a real TalkCommand), the greeting typed out, the second
##   choice hovered;
## - shop: the player stands by the trader; TalkCommand and "Show me your wares." (a
##   real DialogueChoiceCommand) open the trade window; the x5 button of the bandages
##   is hovered (its hint at the bottom);
## - questlog: J's quest log with Wolves at Dusk selected;
## - map: M's world map; the troll lair is reached (The Troll's Lair active, its reach
##   objective done: the lair marker shows and the quest is ready);
## - tracker: the HUD alone (the dialogue closes again): Firewood is staged active with
##   10 wood held and turned in at the Hermit by real commands (TalkCommand, "Here is
##   your wood.", "Thank you.", "Goodbye."): the "Quest complete!" toast; meanwhile the
##   4th wolf is staged as killed and a second pelt added after the start, so Wolves at
##   Dusk turns ready: the tracker says "Return to Hermit" and the quiet ping shows.

const MAIN_SCENE: String = "res://main.tscn"
const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
## [item_id, count] per inventory slot from 0.
const INVENTORY: Array[Array] = [
	[&"iron_sword", 1], [&"cooked_meat", 4], [&"wood", 14], [&"torch", 5],
	[&"bandage", 2], [&"coin", 85], [&"wolf_pelt", 1], [&"slime_gel", 6],
	[&"copper_ore", 10], [&"stone", 9], [&"health_potion", 1],
]
const HOTBAR_INDEX: int = 1
const DONE_QUESTS: Array[StringName] = [&"hermit_firewood", &"hermit_slimes", &"hermit_shelter"]
const WOLVES: StringName = &"hermit_wolves"
const ORE: StringName = &"smith_ore"
const LAIR_QUEST: StringName = &"hermit_lair"
const FIREWOOD: StringName = &"hermit_firewood"
const FOUND: Array[StringName] = [&"hermit", &"smith", &"trader"]
## The bed the player slept in: this offset from the Hermit's tile.
const BED_OFFSET: Vector2i = Vector2i(-7, 5)
## Open area (top-left offset from an NPC tile, size) the staged NPCs stand in, so no
## tree crown hides them or the player beside them. The first size with room for both
## the Hermit and the trader is used: the forest of generation 2 maps often has no two
## 5x5 clearings close together.
const AREA_OFFSET: Vector2i = Vector2i(-2, -1)
const AREA_SIZES: Array[Vector2i] = [Vector2i(5, 5), Vector2i(5, 4), Vector2i(5, 3)]
## Distance (tiles) of the trader from the Hermit.
const TRADER_MIN_TILES: float = 4.0
const TRADER_MAX_TILES: float = 9.0
## The staged NPCs wait this long before they wander (still for the screenshots).
const HOLD_TICKS: int = 1200
## Where the player stands next to an NPC (offset from the NPC's tile, facing it).
const SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const HOVERED_CHOICE: int = 1
const SHOP_CHOICE: String = "Show me your wares."
const HOVERED_ROW: String = "b1"
const HOVERED_COUNT: int = 5
const TURN_IN_CHOICE: String = "Here is your wood."
const THANKS_CHOICE: String = "Thank you."
const BYE_CHOICE: String = "Goodbye."

@export_enum("dialogue", "shop", "questlog", "map", "tracker", "check") var shot: String = "dialogue"

var _main: Node = null
var _staged: bool = false
var _stand_ins: Dictionary[int, AnimatedCharacter] = {}
## Scripted dialogue steps for the tracker / shop shots: [npc_id, choice text] pending.
var _script: Array[Array] = []


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("story_preview: no game running")
		return
	stage(state, state.players[1])
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	match shot:
		"dialogue":
			talk(state, &"hermit")
		"shop":
			stand_by(state, &"trader")
			talk(state, &"trader")
			_script = [[&"trader", SHOP_CHOICE]]
		"tracker":
			talk(state, &"hermit")
			_script = [[&"hermit", TURN_IN_CHOICE], [&"hermit", THANKS_CHOICE], [&"hermit", BYE_CHOICE]]
			var wolves: PackedInt32Array = state.players[1].quests.active[WOLVES]
			wolves[0] = 4
			state.players[1].quests.active[WOLVES] = wolves
			state.players[1].inventory.add(&"wolf_pelt", 1)


func _process(_delta: float) -> void:
	_update_stand_ins()
	if _main == null:
		return
	var panels: PanelManager = _main.get("panels") as PanelManager
	if panels == null:
		return
	_run_script(panels)
	if _staged:
		return
	match shot:
		"dialogue":
			if panels.open_panel() == PanelRules.DIALOGUE:
				panels.dialogue_box.skip_reveal()
				panels.dialogue_box.hover_choice(HOVERED_CHOICE)
				_staged = true
		"shop":
			if panels.open_panel() == PanelRules.SHOP:
				panels.shop_panel.hover_button(HOVERED_ROW, HOVERED_COUNT)
				_staged = true
		"questlog":
			if panels.open_panel() != PanelRules.QUESTS:
				panels.open(PanelRules.QUESTS)
				return
			panels.quest_panel.select(WOLVES)
			_staged = true
		"map":
			if panels.open_panel() != PanelRules.MAP:
				panels.open(PanelRules.MAP)
				return
			_staged = true


## The staged situation (see the class comment). Changes state: dev only.
func stage(state: GameState, player: PlayerState) -> void:
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	state.world.enemy_spawning = false
	var hermit: EntityState = Npcs.entity_of(state, &"hermit")
	var home: Vector2i = state.npcs[&"hermit"].home_tile
	var tiles: Array[Vector2i] = _npc_tiles(state, home)
	var hermit_tile: Vector2i = tiles[0]
	hermit.position = DevPaths.stand_position(hermit_tile)
	hermit.ai.clear()
	hermit.ai[NpcSystem.KEY_WAIT] = HOLD_TICKS
	stand_by(state, &"hermit")
	for i: int in INVENTORY.size():
		player.inventory.set_slot(i, ItemStack.new(INVENTORY[i][0], INVENTORY[i][1]))
	player.hotbar_index = HOTBAR_INDEX
	player.spawn_point = DevPaths.stand_position(hermit_tile + BED_OFFSET)
	if Npcs.entity_of(state, Npcs.TRADER) == null:
		var trader: EntityState = Npcs.spawn(state, Npcs.TRADER, tiles[1])
		trader.ai[NpcSystem.KEY_WAIT] = HOLD_TICKS
	for npc_id: StringName in FOUND:
		player.found_npcs[npc_id] = true
	var quests: QuestState = player.quests
	for quest_id: StringName in DONE_QUESTS:
		quests.completed[quest_id] = true
	quests.active[WOLVES] = PackedInt32Array([2, 1])
	quests.active[ORE] = PackedInt32Array([10])
	quests.tracked = WOLVES
	match shot:
		"map":
			quests.completed[WOLVES] = true
			quests.active.erase(WOLVES)
			quests.active[LAIR_QUEST] = PackedInt32Array([1])
			quests.tracked = LAIR_QUEST
		"tracker":
			quests.completed.erase(FIREWOOD)
			quests.active[FIREWOOD] = PackedInt32Array([10])
			player.inventory.set_slot(2, ItemStack.new(&"wood", 10))


## Puts the player on a free tile beside NPC `npc_id`, facing it. Dev only.
func stand_by(state: GameState, npc_id: StringName) -> void:
	var player: PlayerState = state.players[1]
	var npc: EntityState = Npcs.entity_of(state, npc_id)
	if npc == null:
		return
	var tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(npc.position))
	var side: Vector2i = SIDES[0]
	for offset: Vector2i in SIDES:
		if DevPaths.is_open_area(state, tile + offset, Vector2i.ONE):
			side = offset
			break
	player.position = DevPaths.stand_position(tile + side)
	player.facing = -side


## The staged tiles of the Hermit (nearest his `home`) and the trader (near the Hermit),
## both in open areas of the first of AREA_SIZES that has room for the two.
func _npc_tiles(state: GameState, home: Vector2i) -> Array[Vector2i]:
	for size: Vector2i in AREA_SIZES:
		var is_open: Callable = func(tile: Vector2i) -> bool:
			return DevPaths.is_open_area(state, tile + AREA_OFFSET, size)
		var to_hermit: Array[Vector2i] = DevPaths.plan(state, home, is_open)
		if to_hermit.is_empty():
			continue
		var hermit_tile: Vector2i = to_hermit[-1]
		var to_trader: Array[Vector2i] = DevPaths.plan(state, hermit_tile, func(tile: Vector2i) -> bool:
			var d: float = Vector2(tile - hermit_tile).length()
			return d >= TRADER_MIN_TILES and d <= TRADER_MAX_TILES and is_open.call(tile))
		if not to_trader.is_empty():
			return [hermit_tile, to_trader[-1]]
	push_error("story_preview: no open ground near the Hermit for him and the trader")
	return [home, home]


## Submits a real TalkCommand to NPC `npc_id`.
func talk(state: GameState, npc_id: StringName) -> void:
	var npc: EntityState = Npcs.entity_of(state, npc_id)
	if npc == null:
		return
	var cmd: TalkCommand = TalkCommand.new(npc.id)
	cmd.player_id = 1
	GameServer.submit(cmd)


## Index of the choice with `text` in node `node_id` of NPC `npc_id`'s dialogue, or -1.
static func choice_index(npc_id: StringName, node_id: StringName, text: String) -> int:
	var dialogue: DialogueDef = ContentDB.dialogue(ContentDB.npc(npc_id).dialogue)
	var choices: Array[Dictionary] = DialogueDef.choices_of(dialogue.node(node_id))
	for i: int in choices.size():
		if DialogueDef.choice_text(choices[i]) == text:
			return i
	return -1


## Takes the next scripted choice once the dialogue box shows its node.
func _run_script(panels: PanelManager) -> void:
	if _script.is_empty() or panels.open_panel() != PanelRules.DIALOGUE:
		return
	var player: PlayerState = GameServer.state.players[1]
	var step: Array = _script[0]
	var index: int = choice_index(step[0], player.dialogue_node, step[1])
	if index < 0:
		return
	_script.pop_front()
	var cmd: DialogueChoiceCommand = DialogueChoiceCommand.new(player.dialogue_npc, player.dialogue_node, index)
	cmd.player_id = 1
	GameServer.submit(cmd)


## Idle stand-ins for the NPC bodies, only while the main scene has no NPC view of its
## own (task 19b adds one: then nothing is drawn here). Dev only.
func _update_stand_ins() -> void:
	if _main == null or GameServer.state == null or _main.get("npcs_view") != null:
		return
	var world_view: WorldView = _main.get("world_view") as WorldView
	if world_view == null:
		return
	var alive: Dictionary[int, bool] = {}
	for npc: EntityState in Npcs.all(GameServer.state):
		alive[npc.id] = true
		var view: AnimatedCharacter = _stand_ins.get(npc.id, null)
		if view == null:
			view = CHARACTER_SCENE.instantiate() as AnimatedCharacter
			var def: NpcDef = Npcs.def_of(npc)
			view.setup(def.sheet if def != null else &"hermit")
			world_view.entities_root.add_child(view)
			_stand_ins[npc.id] = view
		view.position = npc.position.round()
		view.set_facing(npc.facing)
	for id: int in _stand_ins.keys():
		if not alive.has(id):
			_stand_ins[id].queue_free()
			_stand_ins.erase(id)
