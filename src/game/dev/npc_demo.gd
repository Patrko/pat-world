extends Node
## Dev scene for task 19b (NPC idle / talk animation) in the real game:
##   tools/godot.sh --path . --scene res://src/game/dev/npc_demo.tscn            (watch)
##   tools/godot.sh --path . --scene res://src/game/dev/npc_demo.tscn -- --shots (saves
##     docs/screenshots/task19b_{npcs,talk,trader}.png + _3x, then quits)
##
## Before it instances main.tscn it stages a situation by writing GameServer.state
## directly (dev only: views never do this). At noon the Hermit stands on the free tile
## nearest his door with nothing tall in front (worldgen may put a tree right below the
## door, which would hide him), waiting; the player stands one tile left of him facing
## down (turned to him for the talk, so the HUD prompt does not cover his bubble in the
## other shots). The Smith and the Farmer are moved (with their home tiles) to free
## tiles a few tiles left and right, so all three are on screen. The Smith's ore quest
## is active with the ore in the bag (a "?" bubble); the Hermit and the Farmer offer
## their first quests ("!"). Timeline (seconds after the game scene starts):
## - SHOT_NPCS: idle NPCs, quest bubbles, the Hermit's name label (shot `npcs`);
## - TALK_AT: a real TalkCommand to the Hermit; SHOT_TALK after it, mid-reveal, the
##   Hermit faces the player and talks (shot `talk`);
## - CLOSE_AT: a real CloseDialogueCommand;
## - TRADER_AT: the trader is placed near the player and `trader_arrived` emitted (the
##   simulation's arrival is a 1-in-5 daily roll); SHOT_TRADER during its puff and fade-in
##   (shot `trader`);
## - LEAVE_AT: the clock jumps to dusk, so TraderSystem really removes the trader
##   (`trader_left`): puff and ghost fade-out (logged, no shot).

const MAIN_SCENE: String = "res://main.tscn"
const SHOT_DIR: String = "res://docs/screenshots/"
const UPSCALE: int = 3
const SHOT_NPCS: float = 1.2
const TALK_AT: float = 1.6
const SHOT_TALK: float = 1.95
const CLOSE_AT: float = 3.2
const TRADER_AT: float = 3.6
const SHOT_TRADER: float = 3.7
const LEAVE_AT: float = 5.5
const END_AT: float = 6.5
## Wanted offsets from the Hermit's tile (nearest free tile is used).
const SMITH_OFFSET: Vector2i = Vector2i(-6, 2)
const FARMER_OFFSET: Vector2i = Vector2i(6, 2)
const TRADER_OFFSET: Vector2i = Vector2i(2, -4)
const SEARCH_RADIUS: int = 4
## The Hermit waits this long (ticks) before he may wander off his demo spot.
const HERMIT_WAIT_TICKS: int = 200

var _main: Node = null
var _shots: bool = false
var _elapsed: float = 0.0
var _done: Dictionary[StringName, bool] = {}
var _shot_busy: bool = false
var _hermit_id: int = 0
var _trader_tile: Vector2i = Vector2i.ZERO
var _failed: bool = false


func _ready() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("npc_demo: no game running")
		return
	if not _stage(state, state.players[1]):
		push_error("npc_demo: could not stage the NPCs")
		if _shots:
			get_tree().quit(1)
		return
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)


func _process(delta: float) -> void:
	if _main == null:
		return
	_elapsed += delta
	if _once(&"npcs", SHOT_NPCS):
		_shoot(&"npcs")
	if _once(&"talk_cmd", TALK_AT):
		_face(Vector2i.RIGHT)
		var talk: TalkCommand = TalkCommand.new(_hermit_id)
		talk.player_id = 1
		GameServer.submit(talk)
	if _once(&"talk", SHOT_TALK):
		_shoot(&"talk")
	if _once(&"close", CLOSE_AT):
		var leave: CloseDialogueCommand = CloseDialogueCommand.new()
		leave.player_id = 1
		GameServer.submit(leave)
		_face(Vector2i.DOWN)
	if _once(&"trader_in", TRADER_AT):
		_bring_trader()
	if _once(&"trader", SHOT_TRADER):
		_shoot(&"trader")
	if _once(&"trader_out", LEAVE_AT):
		GameServer.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR, 0)
		print("npc_demo: clock at dusk, the trader leaves")
	if _once(&"end", END_AT) and _shots:
		_finish.call_deferred()


func _once(key: StringName, at: float) -> bool:
	if _done.has(key) or _elapsed < at:
		return false
	_done[key] = true
	return true


func _stage(state: GameState, player: PlayerState) -> bool:
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	var hermit: EntityState = Npcs.entity_of(state, &"hermit")
	if hermit == null:
		return false
	_hermit_id = hermit.id
	var door: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(hermit.position))
	var hermit_tile: Vector2i = _talk_spot(state, door)
	if hermit_tile == Vector2i(-1, -1):
		return false
	# The Hermit stands there (his home for the demo) and waits until the talk.
	hermit.position = _feet(hermit_tile)
	hermit.facing = Vector2i.DOWN
	hermit.ai.clear()
	hermit.ai[NpcSystem.KEY_WAIT] = float(HERMIT_WAIT_TICKS)
	state.npcs[&"hermit"].home_tile = hermit_tile
	var stand: Vector2i = hermit_tile + Vector2i.LEFT
	player.position = _feet(stand)
	player.facing = Vector2i.DOWN
	var taken: Array[Vector2i] = [hermit_tile, stand]
	for pair: Array in [[&"smith", SMITH_OFFSET], [&"farmer", FARMER_OFFSET]]:
		var npc_id: StringName = pair[0]
		var offset: Vector2i = pair[1]
		var entity: EntityState = Npcs.entity_of(state, npc_id)
		var tile: Vector2i = _free_tile(state, hermit_tile + offset, taken)
		if entity == null or tile == Vector2i(-1, -1):
			return false
		taken.append(tile)
		entity.position = _feet(tile)
		entity.ai.clear()
		state.npcs[npc_id].home_tile = tile
	_trader_tile = _free_tile(state, stand + TRADER_OFFSET, taken)
	# The Smith's ore quest, ready to turn in ("?").
	player.inventory.add(&"copper_ore", 10)
	Quests.start(state, 1, &"smith_ore")
	# No random visit of the trader today (this scene brings it).
	if state.npcs.has(Npcs.TRADER):
		state.npcs[Npcs.TRADER].schedule_day = state.clock.day
	print("npc_demo: hermit %s, player %s, trader tile %s" % [hermit_tile, stand, _trader_tile])
	return true


## Tile nearest the Hermit's `door` tile (rings up to SEARCH_RADIUS) where he and the
## player (one tile left) fit and nothing blocking (a tree) stands in front of either,
## so neither is hidden; (-1, -1) when none.
func _talk_spot(state: GameState, door: Vector2i) -> Vector2i:
	for r: int in range(SEARCH_RADIUS + 1):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var tile: Vector2i = door + Vector2i(dx, dy)
				var ok: bool = true
				for offset: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.DOWN, Vector2i(-1, 1)]:
					if Collision.is_box_blocked(state, _feet(tile + offset), Collision.PLAYER_BOX):
						ok = false
						break
				# Nothing to interact with below the player (no prompt over the bubbles).
				if ok and state.world.node_id_at(tile + Vector2i(-1, 1)).is_empty():
					return tile
	return Vector2i(-1, -1)


## Nearest tile to `wanted` (rings up to SEARCH_RADIUS) where a body fits with nothing
## blocking (a tree) in front, not in `taken` and with no body on it; (-1, -1) when none.
func _free_tile(state: GameState, wanted: Vector2i, taken: Array[Vector2i]) -> Vector2i:
	for r: int in range(SEARCH_RADIUS + 1):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var tile: Vector2i = wanted + Vector2i(dx, dy)
				if taken.has(tile) or Npcs.at_tile(state, tile) != null:
					continue
				if not Collision.is_box_blocked(state, _feet(tile), Collision.PLAYER_BOX) \
						and not Collision.is_box_blocked(state, _feet(tile + Vector2i.DOWN), Collision.PLAYER_BOX):
					return tile
	return Vector2i(-1, -1)


## Turns the player (state and the controller's predicted facing, which it would send
## back otherwise). Dev staging.
func _face(dir: Vector2i) -> void:
	GameServer.state.players[1].facing = dir
	var controller: PlayerController = _main.get("controller") as PlayerController
	if controller != null:
		controller.facing = dir


func _bring_trader() -> void:
	var state: GameState = GameServer.state
	if _trader_tile == Vector2i(-1, -1):
		push_warning("npc_demo: no tile for the trader")
		return
	var trader: EntityState = Npcs.spawn(state, Npcs.TRADER, _trader_tile)
	GameServer.trader_arrived.emit(trader.id, _trader_tile)
	print("npc_demo: trader %d arrives on %s" % [trader.id, _trader_tile])


func _shoot(shot: StringName) -> void:
	if not _shots or _shot_busy:
		return
	_shot_busy = true
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var big: Image = img.duplicate() as Image
	big.resize(img.get_width() * UPSCALE, img.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	var stem: String = SHOT_DIR + "task19b_" + String(shot)
	for pair: Array in [[img, stem + ".png"], [big, stem + "_%dx.png" % UPSCALE]]:
		var image: Image = pair[0]
		var path: String = pair[1]
		if image.save_png(ProjectSettings.globalize_path(path)) != OK:
			push_error("npc_demo: cannot save %s" % path)
			_failed = true
	print("npc_demo: saved %s at %.2f s (tick %d)" % [stem + ".png", _elapsed, GameServer.state.tick])
	_shot_busy = false


func _finish() -> void:
	get_tree().quit(1 if _failed else 0)


## Feet position centred on `tile` (a player's or an NPC's box).
static func _feet(tile: Vector2i) -> Vector2:
	return LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX)
