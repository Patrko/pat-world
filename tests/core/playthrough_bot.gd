class_name PlaythroughBot
extends RefCounted
## Task 22: a headless bot that plays a world through Simulation commands only, the way
## a player at the keyboard would: one MoveCommand per tick (walking or sprinting along
## AStarGrid2D paths over Collision.is_tile_blocked, kept up to date from the step's
## events), gather swings, crafting at stations in range, placing and picking up
## structures, farming, sword swings and dodges against enemies, talking through
## dialogues, eating and bandaging when needed. It is told where things are (WorldMap
## nodes and dwellings, entities) but changes nothing directly.
##
## The scripted playthrough (test_playthrough.gd) drives it phase by phase; the bot
## keeps counters (kills, crafts per station, structures placed/removed, harvests,
## faints, rejections) and a timeline of milestones with day/time, level, HP, hunger.

const PLAYER_ID: int = 1
## Hotbar slot used to bring an item from the backpack into the hand.
const HOLD_SLOT: int = 7
const DIRS4: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const DIRS8: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
const ENGAGED: Array[StringName] = [EnemyAI.STATE_NOTICE, EnemyAI.STATE_CHASE, EnemyAI.STATE_WINDUP,
		EnemyAI.STATE_ATTACK, EnemyAI.STATE_COOLDOWN]
const TILE: float = float(WorldMap.TILE_SIZE)
## Enemies after the player within this distance are fought.
const THREAT_RADIUS_PX: float = 9.0 * TILE
## Any enemy this close is fought.
const CLOSE_RADIUS_PX: float = 2.5 * TILE
## Sprint from this much stamina down to SPRINT_STOP.
const SPRINT_START: float = 60.0
const SPRINT_STOP: float = 30.0
## Eat when hunger falls below this.
const EAT_BELOW: float = 55.0
## Heal (bandage, potion) below this fraction of max HP.
const HEAL_BELOW: float = 0.45
## Run from a fight below this fraction of max HP when nothing heals.
const FLEE_BELOW: float = 0.2
## A swing comes this many ticks after the enemy got into reach (a human's reaction).
const REACTION_TICKS: int = 5
## Stat points go round-robin over this list.
const STAT_ORDER: Array[StringName] = [&"str", &"vit", &"str", &"def"]

enum { ARRIVED, REPLAN, FAILED }

var sim: Simulation
var state: GameState
var player: PlayerState
## Timeline lines.
var timeline: Array[String] = []
## Things that went wrong (the test prints them; the asserts decide what matters).
var problems: Array[String] = []
var ticks_run: int = 0
## Hard limit on ticks for the whole run.
var tick_limit: int = 200000
var kills: Dictionary[StringName, int] = {}
var crafts_at: Dictionary[StringName, int] = {}
var placed: Dictionary[StringName, int] = {}
var removed: Dictionary[StringName, int] = {}
var harvests: int = 0
var faints: int = 0
var meals: int = 0
var heals: int = 0
var max_level_seen: int = 1
## Enemy strikes (wind-ups that ended), hits on the player and the damage they did.
var enemy_strikes: int = 0
var enemy_windups: int = 0
var dodges_done: int = 0
var hits_taken: int = 0
var damage_taken: int = 0
## "command: reason" -> count, for the player's rejected commands.
var rejections: Dictionary[String, int] = {}
var min_hp_fraction: float = 1.0
var min_hunger: float = 100.0
## Enemy kinds the bot hunts right now (it chases them even when they flee).
var wanted: Dictionary[StringName, bool] = {}
## Fight the lair boss only when true; otherwise walk away from it.
var allow_boss: bool = false
## Dodge telegraphed strikes of big hitters (a careful player); false = trade blows.
var dodges: bool = true
## Print a fight trace line every this many ticks (0 = off).
var trace_every: int = 0
## While true the bot does not leave its spot to fight (inside the shelter).
var hold_position: bool = false
## Home base.
var bed_tile: Vector2i = Vector2i(-1, -1)
var door_tile: Vector2i = Vector2i(-1, -1)
var inside_tile: Vector2i = Vector2i(-1, -1)
var chest_tile: Vector2i = Vector2i(-1, -1)

var _astar: AStarGrid2D
var _sprinting: bool = false
var _stat_index: int = 0
## Enemy entity id -> tick until which it is not chased.
var _ignore: Dictionary[int, int] = {}
var _fighting: bool = false
## Ticks the current fight target has been within reach.
var _in_reach_ticks: int = 0
## Set by gather_node when the held tool cannot gather the node.
var _gather_failed: bool = false
## XP gained per source ("kill", "gather", "craft", "quest").
var xp_by_source: Dictionary[String, int] = {}


func _init(p_sim: Simulation) -> void:
	sim = p_sim
	state = sim.state
	player = state.players[PLAYER_ID]
	_build_grid()


# --- timeline --------------------------------------------------------------------------

## "D1 07:00 L1 HP 100/100 hunger 100 stamina 100".
func status() -> String:
	return "D%d %02d:%02d L%d HP %d/%d hunger %d bag %d/%d" % [state.clock.day, state.clock.hour(),
			state.clock.minute(), player.level, player.hp, player.max_hp, roundi(player.hunger),
			Inventory.SIZE - free_slots(), Inventory.SIZE]


func note(text: String) -> void:
	timeline.append("%s | %s" % [status(), text])


func problem(text: String) -> void:
	problems.append("%s | %s" % [status(), text])


func out_of_time(deadline: int = -1) -> bool:
	return ticks_run >= tick_limit or (deadline >= 0 and ticks_run >= deadline)


# --- stepping --------------------------------------------------------------------------

## Submits the reflex commands (eat, heal, stat points) and `cmds`, steps once and reads
## the events. Returns them.
func step(cmds: Array[Command] = []) -> Array[GameEvent]:
	for cmd: Command in _reflexes():
		sim.submit(cmd)
	for cmd: Command in cmds:
		sim.submit(cmd)
	var events: Array[GameEvent] = sim.step()
	ticks_run += 1
	_on_events(events)
	if not player.fainted:
		min_hp_fraction = minf(min_hp_fraction, float(player.hp) / float(player.max_hp))
	min_hunger = minf(min_hunger, player.hunger)
	return events


## Steps without commands of its own for `n` ticks (threats are fought).
func wait(n: int) -> void:
	var deadline: int = ticks_run + n
	while not out_of_time(deadline):
		if not _fighting and handle_threats():
			continue
		step()


## Steps until `cond` holds or `budget` ticks passed (threats are fought). Returns cond.
func wait_until(cond: Callable, budget: int) -> bool:
	var deadline: int = ticks_run + budget
	while not cond.call():
		if out_of_time(deadline):
			return false
		if not handle_threats():
			step()
	return true


func _wait_respawn() -> void:
	while player.fainted and not out_of_time():
		step()


func _reflexes() -> Array[Command]:
	var out: Array[Command] = []
	if player.fainted or player.hp <= 0:
		return out
	if player.stat_points > 0:
		out.append(SpendStatPointCommand.new(STAT_ORDER[_stat_index % STAT_ORDER.size()]))
		_stat_index += 1
	if float(player.hp) < float(player.max_hp) * HEAL_BELOW:
		var heal: int = _best_slot(func(d: ItemDef) -> int: return d.heal_value if d.food_value <= 0.0 else 0)
		if heal >= 0:
			out.append(UseItemCommand.new(heal))
			heals += 1
			return out
	if player.hunger < EAT_BELOW:
		var room: float = SurvivalSystem.HUNGER_MAX - player.hunger
		var food: int = _best_slot(func(d: ItemDef) -> int:
			if d.food_value <= 0.0 or d.id == &"raw_meat":
				return 0
			return 1000 - absi(roundi(room - d.food_value)))
		if food < 0 and player.hunger < 15.0:
			food = _slot_of(&"raw_meat")
		if food >= 0:
			out.append(UseItemCommand.new(food))
			meals += 1
	return out


## Inventory slot whose item scores highest (> 0) with `score(ItemDef) -> int`, or -1.
func _best_slot(score: Callable) -> int:
	var best: int = -1
	var best_score: int = 0
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack == null:
			continue
		var def: ItemDef = ContentDB.item(stack.item_id)
		if def == null:
			continue
		var s: int = score.call(def)
		if s > best_score:
			best = i
			best_score = s
	return best


func _on_events(events: Array[GameEvent]) -> void:
	for e: GameEvent in events:
		match e.type:
			&"command_rejected":
				if e.player_id == PLAYER_ID:
					var key: String = "%s: %s" % [e.data.get("command", ""), e.data.get("reason", "")]
					rejections[key] = rejections.get(key, 0) + 1
			&"enemy_killed":
				if SerialUtil.to_int(e.data.get("killer"), 0) == PLAYER_ID:
					var def_id: StringName = SerialUtil.to_string_name(e.data.get("def_id"))
					kills[def_id] = kills.get(def_id, 0) + 1
					if kills[def_id] == 1:
						note("first %s killed" % def_id)
			&"player_fainted":
				if e.player_id == PLAYER_ID or SerialUtil.to_int(e.data.get("player_id"), 0) == PLAYER_ID:
					faints += 1
					note("FAINTED")
			&"structure_placed":
				_refresh_event_tile(e)
				var placed_id: StringName = SerialUtil.to_string_name(e.data.get("id"))
				if e.player_id == PLAYER_ID:
					placed[placed_id] = placed.get(placed_id, 0) + 1
			&"structure_removed":
				_refresh_event_tile(e)
				var removed_id: StringName = SerialUtil.to_string_name(e.data.get("id"))
				if e.player_id == PLAYER_ID:
					removed[removed_id] = removed.get(removed_id, 0) + 1
			&"node_depleted", &"node_regrown", &"door_toggled":
				_refresh_event_tile(e)
			&"item_crafted":
				var recipe: RecipeDef = ContentDB.recipe(SerialUtil.to_string_name(e.data.get("recipe_id")))
				if recipe != null:
					crafts_at[recipe.station] = crafts_at.get(recipe.station, 0) + 1
			&"crop_harvested":
				harvests += 1
			&"xp_gained":
				if e.player_id == PLAYER_ID:
					var source: String = str(e.data.get("source", ""))
					xp_by_source[source] = xp_by_source.get(source, 0) + SerialUtil.to_int(e.data.get("amount"), 0)
			&"enemy_attacked":
				enemy_strikes += 1
			&"enemy_windup":
				enemy_windups += 1
			&"dodged":
				if e.player_id == PLAYER_ID:
					dodges_done += 1
			&"player_hit":
				if e.player_id == PLAYER_ID:
					hits_taken += 1
					damage_taken += SerialUtil.to_int(e.data.get("damage"), 0)
			&"level_up":
				if e.player_id == PLAYER_ID:
					max_level_seen = maxi(max_level_seen, player.level)
					note("level %d" % player.level)
			&"quest_started":
				note("quest started: %s" % e.data.get("quest", ""))
			&"quest_completed":
				note("quest done: %s (+%s XP)" % [e.data.get("quest", ""), e.data.get("xp", 0)])
			&"npc_found":
				note("found %s" % e.data.get("npc_id", ""))
			&"day_started":
				note("day %d starts" % state.clock.day)
			&"boss_defeated":
				note("BOSS DEFEATED")


# --- paths -----------------------------------------------------------------------------

func _build_grid() -> void:
	var map: WorldMap = state.world.map
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, map.width, map.height)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	var mask: PackedByteArray = map.walkable_mask()
	for y: int in map.height:
		for x: int in map.width:
			if mask[y * map.width + x] == 0:
				_astar.set_point_solid(Vector2i(x, y), true)
	for tile: Vector2i in state.world.structures:
		_refresh(tile)
	for tile: Vector2i in state.world.node_state:
		_refresh(tile)


## Events carry their tile as a Vector2i (not the array of a save).
func _refresh_event_tile(e: GameEvent) -> void:
	var tile: Vector2i = e.data["tile"]
	_refresh(tile)


func _refresh(tile: Vector2i) -> void:
	if _astar.is_in_boundsv(tile):
		_astar.set_point_solid(tile, Collision.is_tile_blocked(state, tile))


## Feet position standing in the middle of `tile`.
static func stand_position(tile: Vector2i) -> Vector2:
	return Vector2(tile.x * WorldMap.TILE_SIZE + 8, tile.y * WorldMap.TILE_SIZE + 11)


## Tile under the player's feet centre.
func my_tile() -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(player.position))


func feet() -> Vector2:
	return Interaction.feet_center(player.position)


func is_free(tile: Vector2i) -> bool:
	return _astar.is_in_boundsv(tile) and not _astar.is_point_solid(tile)


func path_to(target: Vector2i) -> Array[Vector2i]:
	var start: Vector2i = my_tile()
	if not is_free(target):
		return []
	var was_solid: bool = _astar.is_point_solid(start)
	if was_solid:
		_astar.set_point_solid(start, false)
	var path: Array[Vector2i] = _astar.get_id_path(start, target)
	if was_solid:
		_astar.set_point_solid(start, true)
	return path


static func _facing_of(v: Vector2, fallback: Vector2i) -> Vector2i:
	if v.length() < 0.0001:
		return fallback
	if absf(v.x) >= absf(v.y):
		return Vector2i.RIGHT if v.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if v.y > 0.0 else Vector2i.UP


## The MoveCommand of one tick toward the feet position `goal`.
func move_cmd(goal: Vector2, may_sprint: bool = true) -> MoveCommand:
	var delta: Vector2 = goal - player.position
	if _sprinting and (player.stamina < SPRINT_STOP or not may_sprint):
		_sprinting = false
	elif not _sprinting and may_sprint and player.stamina >= SPRINT_START and delta.length() > 24.0:
		_sprinting = true
	var sprint: bool = _sprinting and delta.length() > 2.0
	var length: float = MoveCommand.speed(sprint, Combat.is_blocking(player), StatusEffects.speed_factor(player)) \
			/ float(ClockState.TICKS_PER_SECOND)
	var motion: Vector2 = delta.limit_length(length)
	var target: Vector2 = Collision.move_and_slide(state, player.position, motion, Collision.PLAYER_BOX)
	return MoveCommand.new(target, _facing_of(motion, player.facing), sprint)


## Walks to `target` (a free tile) until `done` holds (checked every tick; invalid =
## arriving is enough). Fights threats on the way. Returns true when done.
func travel(target: Vector2i, done: Callable = Callable(), budget: int = 6000) -> bool:
	var deadline: int = ticks_run + budget
	for attempt: int in 40:
		if done.is_valid() and done.call():
			return true
		if out_of_time(deadline):
			return false
		if not done.is_valid() and my_tile() == target \
				and player.position.distance_to(stand_position(target)) < 0.1:
			return true
		var path: Array[Vector2i] = path_to(target)
		if path.is_empty():
			return false
		var result: int = _follow(path, done, deadline)
		if result == FAILED:
			return false
		if result == ARRIVED:
			return not done.is_valid() or done.call()
	return false


func _follow(path: Array[Vector2i], done: Callable, deadline: int) -> int:
	var i: int = 1 if path.size() > 1 else 0
	var stuck: int = 0
	while i < path.size():
		if out_of_time(deadline):
			return FAILED
		if done.is_valid() and done.call():
			return ARRIVED
		if player.fainted:
			_wait_respawn()
			return REPLAN
		if handle_threats():
			return REPLAN
		var tile: Vector2i = path[i]
		if Collision.is_tile_blocked(state, tile):
			_refresh(tile)
			return REPLAN
		var goal: Vector2 = stand_position(tile)
		if player.position.distance_to(goal) < 0.05:
			i += 1
			continue
		var before: Vector2 = player.position
		step([move_cmd(goal, path.size() - i > 3)])
		if player.position.distance_to(before) < 0.01 and player.forced_ticks_left == 0:
			stuck += 1
			if stuck > 15:
				return REPLAN
		else:
			stuck = 0
	return ARRIVED


## Free tiles next to `tile` (8 neighbours) nearest to the player first.
func free_neighbours(tile: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in DIRS8:
		if is_free(tile + d):
			out.append(tile + d)
	var here: Vector2 = feet()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return WorldState.tile_center(a).distance_squared_to(here) < WorldState.tile_center(b).distance_squared_to(here))
	return out


## Walks until `tile` is within reach (Gathering.in_reach) and the player's box does not
## overlap it. Returns true then.
func reach(tile: Vector2i, budget: int = 6000) -> bool:
	var ok: Callable = func() -> bool:
		return Gathering.in_reach(player.position, tile) \
				and not Collision.tiles_under(player.position, Collision.PLAYER_BOX).has(tile)
	if ok.call():
		return true
	for stand: Vector2i in free_neighbours(tile):
		if travel(stand, ok, budget):
			return true
		if out_of_time():
			return false
	return ok.call()


# --- items -----------------------------------------------------------------------------

func count(item_id: StringName) -> int:
	return player.inventory.count_of(item_id)


func _slot_of(item_id: StringName) -> int:
	var found: int = -1
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and stack.item_id == item_id:
			if i < Inventory.HOTBAR_SIZE:
				return i
			if found < 0:
				found = i
	return found


func held_id() -> StringName:
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	return &"" if stack == null else stack.item_id


## Selects `item_id` in the hotbar (bringing it to HOLD_SLOT from the backpack). True
## when it is held afterwards.
func hold(item_id: StringName) -> bool:
	if held_id() == item_id:
		return true
	var slot: int = _slot_of(item_id)
	if slot < 0:
		return false
	if slot < Inventory.HOTBAR_SIZE:
		step([SelectHotbarCommand.new(slot)])
	else:
		step([MoveItemCommand.new(slot, HOLD_SLOT), SelectHotbarCommand.new(HOLD_SLOT)])
	return held_id() == item_id


## The best tool of `kind` held (highest tier), or false when there is none.
func hold_tool(kind: StringName) -> bool:
	var best: StringName = &""
	var best_tier: int = -1
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack == null:
			continue
		var def: ItemDef = ContentDB.item(stack.item_id)
		if def != null and def.tool_kind == kind and def.tool_tier > best_tier:
			best = def.id
			best_tier = def.tool_tier
	return not best.is_empty() and hold(best)


## Selects a hotbar slot whose item is not a weapon or tool, so attacks use the equipped
## weapon.
func hold_fight_hand() -> void:
	if not Combat.holds_weapon_or_tool(Gathering.held_item(player)):
		return
	for i: int in Inventory.HOTBAR_SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack == null or not Combat.holds_weapon_or_tool(ContentDB.item(stack.item_id)):
			step([SelectHotbarCommand.new(i)])
			return


## Equips `item_id` from the inventory. True when it is equipped afterwards.
func equip(item_id: StringName) -> bool:
	var slot: int = _slot_of(item_id)
	if slot < 0:
		return false
	step([EquipCommand.new(slot)])
	var def: ItemDef = ContentDB.item(item_id)
	var ok: bool = player.equipment.get(def.equip_slot, &"") == item_id
	if ok:
		note("equipped %s" % item_id)
	return ok


# --- actions ---------------------------------------------------------------------------

## Submits `cmd` alone and steps; true when it was not rejected.
func act(cmd: Command) -> bool:
	for e: GameEvent in step([cmd]):
		if e.type == &"command_rejected" and e.player_id == PLAYER_ID and e.data.get("command") == cmd.type_name():
			return false
	return true


func _wait_action_ready(stamina_needed: float) -> void:
	var guard: int = 0
	while (player.action_cooldown_ticks > 0 or player.stamina < stamina_needed) and guard < 400 \
			and not out_of_time():
		if not handle_threats():
			step()
		guard += 1


## Nearest node tile (by straight distance from the player) whose live node is one of
## `node_ids`, within `radius` tiles of `around` (default: the player), not in `skip`.
func nearest_node(node_ids: Array[StringName], radius: float = 60.0, skip: Dictionary = {},
		around: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	var center: Vector2i = my_tile() if around == Vector2i(-1, -1) else around
	var here: Vector2i = my_tile()
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	for tile: Vector2i in state.world.map.nodes:
		if skip.has(tile) or Vector2(tile - center).length() > radius:
			continue
		var live: StringName = state.world.live_node_at(tile)
		if live.is_empty() or not node_ids.has(live):
			continue
		var d: float = Vector2(tile - here).length()
		if d < best_d:
			best_d = d
			best = tile
	return best


## Gathers nodes of `node_ids` (with the best tool of `tool_kind`, "" = hands) until
## the inventory holds `want` of `item_id`. True when it does.
func gather(node_ids: Array[StringName], item_id: StringName, want: int, tool_kind: StringName = &"",
		radius: float = 60.0, budget: int = 12000) -> bool:
	var deadline: int = ticks_run + budget
	var skip: Dictionary = {}
	var empty_nodes: int = 0
	while count(item_id) < want:
		if out_of_time(deadline):
			problem("gather %s: out of time with %d/%d" % [item_id, count(item_id), want])
			return false
		var tile: Vector2i = nearest_node(node_ids, radius, skip)
		if tile == Vector2i(-1, -1):
			problem("gather %s: no %s within %d tiles" % [item_id, node_ids, radius])
			return false
		var before: int = count(item_id)
		_gather_failed = false
		if not gather_node(tile, tool_kind):
			if _gather_failed:
				return false
			skip[tile] = true
		elif count(item_id) == before:
			empty_nodes += 1
			if empty_nodes >= 3:
				problem("gather %s: nothing gained (inventory full?) %s" % [item_id, inventory_line()])
				return false
	return true


## "wood x12, stone x3, ..." for the timeline.
func inventory_line() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null:
			parts.append("%s x%d" % [stack.item_id, stack.count])
	return ", ".join(parts)


func free_slots() -> int:
	var n: int = 0
	for i: int in Inventory.SIZE:
		if player.inventory.get_slot(i) == null:
			n += 1
	return n


## Swings at the node on `tile` until it is depleted. False when it could not be reached
## or gathered.
func gather_node(tile: Vector2i, tool_kind: StringName = &"") -> bool:
	for attempt: int in 6:
		if state.world.live_node_at(tile).is_empty():
			return true
		if not reach(tile):
			return false
		var swings: int = 0
		while not state.world.live_node_at(tile).is_empty() and swings < 40:
			_wait_action_ready(Gathering.STAMINA_COST)
			if not Gathering.in_reach(player.position, tile):
				break
			# Fights in between change the held item: take the tool again.
			if tool_kind.is_empty():
				hold_fight_hand()
			elif not hold_tool(tool_kind):
				problem("no %s to gather %s" % [tool_kind, state.world.live_node_at(tile)])
				_gather_failed = true
				return false
			var events: Array[GameEvent] = step([GatherCommand.new(tile)])
			swings += 1
			for e: GameEvent in events:
				if e.type == &"gather_failed":
					problem("gather failed at %s: %s" % [tile, e.data.get("reason", "")])
					_gather_failed = true
					return false
		if state.world.live_node_at(tile).is_empty():
			return true
	return false


## Walks to within range of the nearest `station` structure (hand: anywhere).
func go_to_station(station: StringName) -> bool:
	if station == &"hand" or Crafting.station_in_range(state, player.position, station):
		return true
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	for tile: Vector2i in state.world.structures:
		if state.world.structure_id_at(tile) == station:
			var d: float = WorldState.tile_center(tile).distance_to(feet())
			if d < best_d:
				best_d = d
				best = tile
	if best == Vector2i(-1, -1):
		problem("no %s placed" % station)
		return false
	var near: Callable = func() -> bool: return Crafting.station_in_range(state, player.position, station)
	for stand: Vector2i in free_neighbours(best):
		if travel(stand, near):
			return true
	return near.call()


## Crafts `recipe_id` `times` times at its station. True on success.
func craft(recipe_id: StringName, times: int = 1) -> bool:
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	if recipe != null and recipe.station == RecipeDef.STATION_CAMPFIRE:
		light_campfires()
	if recipe == null or not go_to_station(recipe.station):
		return false
	var reason: String = Crafting.check(state, PLAYER_ID, recipe_id, times)
	if not reason.is_empty():
		problem("craft %s x%d: %s" % [recipe_id, times, reason])
		return false
	return act(CraftCommand.new(recipe_id, times))


## Lights the campfires again that the rain put out (one that still gets wet stays out).
func light_campfires() -> void:
	for tile: Vector2i in state.world.working_structures(StructureDef.WORK_FIRE):
		if Campfires.is_out(state.world, tile) and not Weather.is_rained_on(state, tile) and hold(&"wood"):
			interact(tile)


## Places held `item_id` on `tile`. True on success.
func place(item_id: StringName, tile: Vector2i) -> bool:
	if not reach(tile):
		problem("place %s: cannot reach %s" % [item_id, tile])
		return false
	if not hold(item_id):
		problem("place %s: none held" % item_id)
		return false
	var reason: String = Building.place_check(state, PLAYER_ID, tile)
	if not reason.is_empty():
		problem("place %s at %s: %s" % [item_id, tile, reason])
		return false
	return act(PlaceStructureCommand.new(tile))


## Picks up the structure on `tile` with a hammer. True on success.
func pick_up(tile: Vector2i) -> bool:
	if not reach(tile) or not hold_tool(&"hammer"):
		return false
	return act(RemoveStructureCommand.new(tile))


## Uses the structure on `tile` (door, bed). True on success.
func interact(tile: Vector2i) -> bool:
	if not Gathering.in_reach(player.position, tile) and not reach(tile):
		return false
	return act(InteractCommand.new(tile))


## True when every tile of the w x h rectangle at `origin` can take a structure.
func is_buildable_rect(origin: Vector2i, size: Vector2i) -> bool:
	var world: WorldState = state.world
	for y: int in range(origin.y, origin.y + size.y):
		for x: int in range(origin.x, origin.x + size.x):
			var t: Vector2i = Vector2i(x, y)
			if not world.map.in_bounds(t) or not Terrain.is_land(world.terrain_at(t)) or world.map.is_footprint(t):
				return false
			if not world.node_id_at(t).is_empty() or world.has_structure_or_floor(t) or world.crops.has(t) \
					or world.is_tilled(t):
				return false
	return true


## Nearest origin (spiral around `center`) of a free `size` rectangle with a free ring
## of `margin` tiles around it.
func find_site(center: Vector2i, size: Vector2i, margin: int = 1) -> Vector2i:
	for r: int in range(0, 30):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var origin: Vector2i = center + Vector2i(dx, dy)
				var outer: Vector2i = origin - Vector2i(margin, margin)
				if is_buildable_rect(outer, size + Vector2i(margin, margin) * 2):
					return origin
	return Vector2i(-1, -1)


## Puts every stack of `items` into the home chest (walking to it).
func stash(items: Array[StringName]) -> void:
	var chest: Inventory = state.world.container_at(chest_tile)
	if chest == null:
		return
	var near: Callable = func() -> bool: return Building.container_in_range(player.position, chest_tile)
	for stand: Vector2i in free_neighbours(chest_tile):
		if near.call() or travel(stand, near, 3000):
			break
	if not near.call():
		problem("cannot reach the chest")
		return
	for i: int in Inventory.SIZE:
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack == null or not items.has(stack.item_id):
			continue
		var target: int = _chest_slot(chest, stack)
		if target < 0:
			problem("chest full")
			return
		act(ContainerMoveCommand.new(ContainerMoveCommand.PLAYER, i, chest_tile, target, -1))


func _chest_slot(chest: Inventory, stack: ItemStack) -> int:
	for j: int in chest.slot_count():
		var there: ItemStack = chest.get_slot(j)
		if there != null and there.item_id == stack.item_id and there.data.is_empty() and stack.data.is_empty() \
				and there.count < Inventory.max_stack_of(there.item_id):
			return j
	for j: int in chest.slot_count():
		if chest.get_slot(j) == null:
			return j
	return -1


# --- fighting --------------------------------------------------------------------------

func _dist_to(enemy: EntityState) -> float:
	return Enemies.body_center(enemy).distance_to(feet())


## The enemy to fight now, or null: the nearest living enemy that is after the player
## within THREAT_RADIUS_PX, or any within CLOSE_RADIUS_PX; the boss only when
## allow_boss; fleeing enemies only when wanted.
func threat() -> EntityState:
	var best: EntityState = null
	var best_d: float = INF
	for enemy: EntityState in Enemies.living(state):
		if _ignore.get(enemy.id, -1) > state.tick:
			continue
		if LairBoss.is_boss(enemy) and not allow_boss:
			continue
		var d: float = _dist_to(enemy)
		var st: StringName = EnemyAI.state_of(enemy)
		var after_me: bool = ENGAGED.has(st) and EnemyAI.target_of(enemy) == PLAYER_ID
		if st == EnemyAI.STATE_FLEE and not wanted.has(enemy.def_id):
			continue
		if (after_me and d <= THREAT_RADIUS_PX) or d <= CLOSE_RADIUS_PX \
				or (wanted.has(enemy.def_id) and d <= THREAT_RADIUS_PX):
			if d < best_d:
				best_d = d
				best = enemy
	return best


## Fights while there is a threat. True when it fought at all.
func handle_threats() -> bool:
	if _fighting or player.fainted or hold_position:
		return false
	var first: EntityState = threat()
	if first == null:
		return false
	fight(first)
	return true


## Fights `target` even if it was given up on before (see fight()).
func fight_again(target: EntityState, budget: int = 2400) -> void:
	_ignore.erase(target.id)
	fight(target, budget)


## Fights `target` (then any other threat) until none is left. Returns when the target
## is dead, out of reach for long, or the player fainted.
func fight(target: EntityState, budget: int = 2400) -> void:
	_fighting = true
	var deadline: int = ticks_run + budget
	var current: EntityState = target
	var best_d: float = INF
	var since_better: int = 0
	var fled: bool = false
	while not out_of_time(deadline):
		if player.fainted:
			_wait_respawn()
			break
		if current == null or not state.entities.has(current.id) or current.hp <= 0 \
				or _ignore.get(current.id, -1) > state.tick:
			current = threat()
			best_d = INF
			since_better = 0
			if current == null:
				break
		var d: float = _dist_to(current)
		if d < best_d - 1.0 or d <= Combat.weapon_of(player).reach_px + current.radius + 4.0:
			best_d = d
			since_better = 0
		else:
			since_better += 1
		if since_better > 160:
			_ignore[current.id] = state.tick + 600
			current = null
			continue
		if float(player.hp) < float(player.max_hp) * FLEE_BELOW and not _has_heal() \
				and current.hp > 12:
			fled = true
			_flee(current)
			current = null
			continue
		_fight_tick(current)
	_fighting = false
	if fled:
		note("fled from a fight")


func _has_heal() -> bool:
	for id: StringName in [&"bandage", &"health_potion"]:
		if count(id) > 0:
			return true
	return false


## Runs away from `enemy` (sprinting along the direction away) for up to 200 ticks or
## until no enemy is after the player within the threat radius.
func _flee(enemy: EntityState) -> void:
	for i: int in 200:
		if player.fainted or out_of_time():
			return
		if not state.entities.has(enemy.id) or _dist_to(enemy) > THREAT_RADIUS_PX * 1.5:
			return
		var away: Vector2 = (feet() - Enemies.body_center(enemy)).normalized()
		var goal: Vector2 = player.position + away * 48.0
		var cmd: MoveCommand = move_cmd(goal, true)
		if cmd.target_position.distance_to(player.position) < 0.5:
			# Cornered: slide sideways.
			cmd = move_cmd(player.position + Vector2(-away.y, away.x) * 48.0, true)
		step([cmd])


## One tick of fighting `enemy`: dodge a strike about to land (big hitters only), close
## in, swing or use a skill.
func _fight_tick(enemy: EntityState) -> void:
	var cmds: Array[Command] = []
	hold_fight_hand()
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	var to: Vector2 = Enemies.body_center(enemy) - feet()
	var d: float = to.length()
	var aim: Vector2 = to.normalized() if d > 0.001 else Vector2(player.facing)
	var reach_px: float = weapon.reach_px + enemy.radius - 0.5
	var danger: EntityState = _incoming_strike()
	if trace_every > 0 and state.tick % trace_every == 0:
		print("    t%d d=%.0f %s %s hp %d at %s | player hp %d st %d pos %s" % [state.tick, d, enemy.def_id,
				EnemyAI.state_of(enemy), enemy.hp, enemy.position, player.hp, roundi(player.stamina), player.position])
	if dodges and danger != null and player.forced_ticks_left == 0 and player.dodge_cooldown_ticks == 0 \
			and player.stamina >= Combat.DODGE_STAMINA_COST:
		var away: Vector2 = (feet() - Enemies.body_center(danger)).normalized()
		cmds.append(DodgeCommand.new(away))
	elif d > reach_px * 0.8:
		var direct: MoveCommand = move_cmd(player.position + aim * (d - reach_px * 0.6), d > 2.0 * TILE)
		if d > 3.0 * TILE or direct.target_position.distance_to(player.position) < 0.3:
			# Far, or something in the way: walk the path around it.
			var path: Array[Vector2i] = path_to(WorldMap.world_to_tile(Enemies.body_center(enemy)))
			var goal: Vector2 = stand_position(path[1]) if path.size() > 1 else player.position + to
			cmds.append(move_cmd(goal, true))
		else:
			cmds.append(direct)
	elif d < reach_px * 0.4:
		cmds.append(move_cmd(player.position - aim * 4.0, false))
	_in_reach_ticks = _in_reach_ticks + 1 if d <= reach_px else 0
	if _in_reach_ticks > REACTION_TICKS and player.action_cooldown_ticks == 0 and player.forced_ticks_left == 0:
		# Against big hitters keep enough stamina for a dodge.
		var reserve: float = Combat.DODGE_STAMINA_COST if dodges and _is_big_hitter(enemy) else 0.0
		var skill: int = _ready_skill(enemy, reserve)
		if skill >= 0:
			cmds.append(UseSkillCommand.new(skill, aim))
		elif player.stamina >= weapon.stamina_cost + reserve:
			cmds.append(AttackCommand.new(aim))
	step(cmds)


## Skill slot to use on `enemy` now, or -1: power strike / spin slash / lunge when ready
## with stamina to spare; only on enemies worth it.
func _ready_skill(enemy: EntityState, reserve: float) -> int:
	if enemy.hp < 15:
		return -1
	for slot: int in PlayerState.SKILL_SLOT_COUNT:
		var skill_id: StringName = player.skill_slots[slot]
		if skill_id.is_empty():
			continue
		var skill: SkillDef = ContentDB.skill(skill_id)
		if skill == null or skill.shape == &"heal" or skill.shape == &"dash" or player.level < skill.unlock_level:
			continue
		if player.skill_cooldowns.get(skill_id, 0) > 0 or player.stamina < skill.stamina_cost + maxf(reserve, 10.0):
			continue
		return slot
	return -1


## Enemies hitting for 9+ before defense: worth dodging.
static func _is_big_hitter(enemy: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(enemy)
	return def != null and def.strength >= 9


## An enemy whose melee wind-up ends within 4 ticks with the player in its reach (only
## enemies hitting for 8+ before defense), or null.
func _incoming_strike() -> EntityState:
	for enemy: EntityState in Enemies.living(state):
		if EnemyAI.state_of(enemy) != EnemyAI.STATE_WINDUP or EnemyAI.windup_left_of(enemy) > 4:
			continue
		if not _is_big_hitter(enemy):
			continue
		var def: EnemyDef = Enemies.def_of(enemy)
		var attack: Dictionary = {}
		for a: Dictionary in def.attacks:
			if StringName(a.get("id", &"")) == EnemyAI.attack_id_of(enemy):
				attack = a
		if attack.is_empty() or StringName(attack.get("kind", &"")) != &"melee":
			continue
		if _dist_to(enemy) <= float(attack.get("range_px", 0.0)) + Combat.PLAYER_BODY_RADIUS_PX + 6.0:
			return enemy
	return null


## Nearest living enemy of `def_id` within `radius_px` of the player, or null.
func nearest_enemy(def_id: StringName, radius_px: float) -> EntityState:
	var best: EntityState = null
	var best_d: float = radius_px
	for enemy: EntityState in Enemies.living(state):
		if enemy.def_id != def_id or _ignore.get(enemy.id, -1) > state.tick:
			continue
		var d: float = _dist_to(enemy)
		if d <= best_d:
			best_d = d
			best = enemy
	return best


## Hunts until `n` more `def_id` were killed: goes after the nearest one in sight range,
## otherwise roams around `around` (spawns come to the player). True when done.
func hunt(def_id: StringName, n: int, around: Vector2i, roam_tiles: int = 14, budget: int = 9000) -> bool:
	var goal: int = kills.get(def_id, 0) + n
	var deadline: int = ticks_run + budget
	wanted[def_id] = true
	var roam: int = 0
	var spots: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1),
			Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	while kills.get(def_id, 0) < goal and not out_of_time(deadline):
		var enemy: EntityState = nearest_enemy(def_id, 30.0 * TILE)
		if enemy != null:
			var close: Callable = func() -> bool:
				return not state.entities.has(enemy.id) or _dist_to(enemy) <= 3.0 * TILE
			var tile: Vector2i = WorldMap.world_to_tile(Enemies.body_center(enemy))
			if is_free(tile):
				travel(tile, close, 400)
			if state.entities.has(enemy.id) and _dist_to(enemy) <= 4.0 * TILE:
				fight(enemy)
			elif state.entities.has(enemy.id):
				_ignore[enemy.id] = state.tick + 400
			collect_loot()
			continue
		var spot: Vector2i = _free_near(around + spots[roam % spots.size()] * roam_tiles)
		roam += 1
		var seen: Callable = func() -> bool: return nearest_enemy(def_id, 20.0 * TILE) != null
		if spot != Vector2i(-1, -1):
			travel(spot, seen, 900)
		else:
			wait(40)
	wanted.erase(def_id)
	var ok: bool = kills.get(def_id, 0) >= goal
	if not ok:
		problem("hunt %s: %d of %d" % [def_id, kills.get(def_id, 0) - (goal - n), n])
	return ok


## A roaming centre for hunting `def_id`: the free tile (on a 4-tile grid within
## `search` tiles of `near`) with the most tiles of the kind's biomes, in rings where it
## spawns, within 10 tiles. Ties: nearest to `near`.
func hunting_ground(def_id: StringName, near: Vector2i, search: int = 40) -> Vector2i:
	var def: EnemyDef = ContentDB.enemy(def_id)
	var map: WorldMap = state.world.map
	var best: Vector2i = near
	var best_score: int = -1
	var best_d: float = INF
	for dy: int in range(-search, search + 1, 4):
		for dx: int in range(-search, search + 1, 4):
			var c: Vector2i = near + Vector2i(dx, dy)
			if not is_free(c):
				continue
			var score: int = 0
			for sy: int in range(-10, 11, 2):
				for sx: int in range(-10, 11, 2):
					var t: Vector2i = c + Vector2i(sx, sy)
					var ring: int = map.ring_at(t)
					if ring >= 0 and ring < def.spawn_weights.size() and def.spawn_weights[ring] > 0.0 \
							and def.biome_ids.has(map.terrain_at(t)):
						score += 1
			var d: float = Vector2(dx, dy).length()
			if score > best_score or (score == best_score and d < best_d):
				best = c
				best_score = score
				best_d = d
	return best


## Nearest free tile to `tile` (spiral), or (-1, -1).
func _free_near(tile: Vector2i) -> Vector2i:
	for r: int in range(0, 8):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and is_free(tile + Vector2i(dx, dy)):
					return tile + Vector2i(dx, dy)
	return Vector2i(-1, -1)


## Walks over the ground items within 5 tiles to pick them up.
func collect_loot(radius_tiles: float = 5.0) -> void:
	for guard: int in 12:
		var best: EntityState = null
		var best_d: float = radius_tiles * TILE
		for entity_id: int in state.entities:
			var e: EntityState = state.entities[entity_id]
			if e.kind != EntityState.KIND_GROUND_ITEM:
				continue
			var d: float = e.position.distance_to(feet())
			if d <= best_d:
				best_d = d
				best = e
		if best == null:
			return
		var item: EntityState = best
		var tile: Vector2i = WorldMap.world_to_tile(item.position)
		var gone: Callable = func() -> bool: return not state.entities.has(item.id)
		if not is_free(tile) or not travel(tile, gone, 300):
			# Step onto it directly (items next to walls).
			for i: int in 40:
				if gone.call():
					break
				step([move_cmd(item.position + Vector2(0, 3), false)])
		if not gone.call():
			return


# --- dialogue --------------------------------------------------------------------------

## Walks to NPC `npc_id` and talks until nothing is left to do: turns in what is
## ready, accepts what is offered (several conversations when needed). Knocks when it is
## inside its house.
func talk_to(npc_id: StringName) -> bool:
	if not state.npcs.has(npc_id):
		problem("no %s in this world" % npc_id)
		return false
	var dialogue: DialogueDef = ContentDB.dialogue(ContentDB.npc(npc_id).dialogue)
	for conversation: int in 4:
		if not _meet_npc(npc_id):
			problem("could not talk to %s" % npc_id)
			return false
		var npc: EntityState = Npcs.entity_of(state, npc_id)
		var did: bool = false
		for guard: int in 16:
			var cur: Dictionary = Dialogue.current(state, PLAYER_ID)
			if cur.is_empty():
				break
			var node: StringName = cur["node"]
			var choice: int = _pick_choice(dialogue, node, cur["choices"])
			if choice < 0:
				act(CloseDialogueCommand.new())
				break
			did = true
			if not act(DialogueChoiceCommand.new(npc.id, node, choice)):
				problem("dialogue choice %s/%d rejected" % [node, choice])
				act(CloseDialogueCommand.new())
				return false
		if player.dialogue_npc != 0:
			act(CloseDialogueCommand.new())
		if not did:
			break
	return true


## Opens a talk with `npc_id`: goes to it, or to its door when it is inside.
func _meet_npc(npc_id: StringName) -> bool:
	var npc_state: NpcState = state.npcs[npc_id]
	for attempt: int in 12:
		var was_inside: bool = npc_state.inside
		var door: Vector2i = npc_state.home_tile + Vector2i.UP
		var near: Callable = func() -> bool:
			if npc_state.inside != was_inside:
				return true
			if was_inside:
				return Gathering.in_reach(player.position, door)
			return Npcs.in_talk_reach(player, Npcs.entity_of(state, npc_id))
		if not near.call():
			var tile: Vector2i = npc_state.home_tile if was_inside \
					else WorldMap.world_to_tile(Interaction.feet_center(Npcs.entity_of(state, npc_id).position))
			travel(tile if is_free(tile) else _free_near(tile), near, 6000)
		if npc_state.inside != was_inside or not near.call():
			continue
		if act(KnockCommand.new(door) if was_inside else TalkCommand.new(npc_state.entity_id)):
			return true
	return false


func quest(quest_id: StringName) -> StringName:
	return Quests.status(player, quest_id)


## Choice index to take at `node`: turn in > accept > open an offer > back to the start
## from another node; -1 = close.
func _pick_choice(dialogue: DialogueDef, node: StringName, offered: Array) -> int:
	var choices: Array[Dictionary] = DialogueDef.choices_of(dialogue.node(node))
	var best: int = -1
	var best_score: int = 0
	for entry: Variant in offered:
		var index: int = (entry as Dictionary)["index"]
		var choice: Dictionary = choices[index]
		var score: int = 0
		for action: Dictionary in DialogueDef.actions_of(choice):
			var type: StringName = DialogueDef.type_of(action)
			if type == DialogueDef.ACTION_TURN_IN_QUEST:
				score = maxi(score, 4)
			elif type == DialogueDef.ACTION_START_QUEST:
				score = maxi(score, 3)
		for cond: Dictionary in DialogueDef.conditions_of(choice):
			if DialogueDef.type_of(cond) == DialogueDef.CONDITION_QUEST and StringName(cond.get("state", &"")) == &"available":
				score = maxi(score, 2)
		if score == 0 and node != dialogue.start and DialogueDef.choice_next(choice) == dialogue.start:
			score = 1
		if score > best_score:
			best_score = score
			best = index
	return best


## Buys `n` of `item_id` from NPC `npc_id` (must be in dialogue range). True on success.
func buy(npc_id: StringName, item_id: StringName, n: int) -> bool:
	var npc: EntityState = Npcs.entity_of(state, npc_id)
	var shop: ShopDef = Trading.shop_of(state, npc.id) if npc != null else null
	if shop == null:
		return false
	for i: int in shop.entries.size():
		if StringName(shop.entries[i].get("item", &"")) == item_id:
			return act(TradeCommand.new(npc.id, i, n, true))
	return false


## Sells `n` of `item_id` to NPC `npc_id`. True on success.
func sell(npc_id: StringName, item_id: StringName, n: int) -> bool:
	var npc: EntityState = Npcs.entity_of(state, npc_id)
	var shop: ShopDef = Trading.shop_of(state, npc.id) if npc != null else null
	if shop == null:
		return false
	for i: int in shop.entries.size():
		if StringName(shop.entries[i].get("item", &"")) == item_id:
			return act(TradeCommand.new(npc.id, i, n, false))
	return false
