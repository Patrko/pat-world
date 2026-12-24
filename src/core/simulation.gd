class_name Simulation
extends RefCounted
## Runs the game: owns the GameState, queues submitted commands and advances the state
## one fixed tick (1/20 s) per step(). Pure logic, no Nodes; GameServer drives it in
## the game, tests drive it directly.
##
## A step: apply the queued commands in submission order (a rejected command produces
## a `command_rejected` event {command, reason} instead, followed by the command's
## on_rejected() events), then run the systems in their fixed order, then
## QuestSystem.process() over every event of the step so far (quest progress), then
## increment state.tick.

var state: GameState
var _systems: Array[System] = []
var _queue: Array[Command] = []


func _init(p_state: GameState = null) -> void:
	state = p_state if p_state != null else GameState.new()
	# Fixed order. Add new systems here. Combat: MotionSystem (forced motion, lunge
	# strikes), ProjectileSystem, then EnemyAISystem, all before CooldownSystem so every
	# hit source (commands and these systems) sees the same invulnerability windows.
	# DragonSystem is the AI of the dragon; BurningGround and StatusEffects after everything
	# that can put an effect on somebody. RaidSystem is the AI of a blood moon's raiders; what the
	# world does by itself (WeatherSystem to Strikes) comes after the fights. SpawnSystem after
	# the AI: new enemies act from the next tick on.
	_systems = [
		SleepSystem.new(),
		ClockSystem.new(),
		SurvivalSystem.new(),
		TrampleSystem.new(),
		MotionSystem.new(),
		ProjectileSystem.new(),
		SkillSystem.new(),
		EnemyAISystem.new(),
		RaidSystem.new(),
		DragonSystem.new(),
		BurningGround.new(),
		StatusEffects.new(),
		DefenceSystem.new(),
		WeatherSystem.new(),
		BloodMoon.new(),
		Meteors.new(),
		Strikes.new(),
		SpawnSystem.new(),
		AnimalSystem.new(),
		FishingSystem.new(),
		CooldownSystem.new(),
		KillStreak.new(),
		BuffSystem.new(),
		RegrowSystem.new(),
		FarmingSystem.new(),
		StructureSystem.new(),
		PickupSystem.new(),
		NpcSystem.new(),
		TraderSystem.new(),
	]


## A new game for `world_seed`: world map generated, player 1 at the centre of the map's
## spawn tile with new-character stats, clock at day 1 07:00, the NPCs at their
## dwellings (Npcs.create_all), some animals around the start
## (AnimalSystem.place_start_groups). `difficulty`: a Difficulty id.
static func new_game(world_seed: int, difficulty: StringName = Difficulty.NORMAL) -> Simulation:
	var s: GameState = GameState.create(world_seed)
	s.world.events.difficulty = Difficulty.clean(difficulty)
	var player: PlayerState = PlayerState.new(1)
	player.spawn_point = WorldMap.tile_to_world(s.world.map.spawn_tile)
	player.position = player.spawn_point
	s.players[player.id] = player
	Npcs.create_all(s)
	AnimalSystem.place_start_groups(s)
	return Simulation.new(s)


## Removes the systems whose script is `system_script` (e.g. EnemyAISystem), for tests
## that check rules without that system. The game never calls it.
func remove_system(system_script: Script) -> void:
	var kept: Array[System] = []
	for system: System in _systems:
		if system.get_script() != system_script:
			kept.append(system)
	_systems = kept


## Queues `cmd` to be applied at the start of the next step. Commands submitted while
## a step runs wait for the following step.
func submit(cmd: Command) -> void:
	if cmd == null:
		return
	_queue.append(cmd)


## Number of commands waiting for the next step.
func pending_count() -> int:
	return _queue.size()


## Takes the waiting commands out of the queue, in order (the host of a co-op world sends
## them to its clients before it submits them again).
func take_pending() -> Array[Command]:
	var commands: Array[Command] = _queue
	_queue = []
	return commands


## Advances the simulation by one tick and returns the events it produced, in order.
func step() -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var commands: Array[Command] = _queue
	_queue = []
	for cmd: Command in commands:
		var reason: String = StatusEffects.block_reason(state, cmd.player_id, cmd.type_name())
		if reason.is_empty():
			reason = cmd.validate(state)
		if reason.is_empty():
			var in_bed: bool = _is_sleeping(cmd.player_id)
			events.append_array(cmd.apply(state))
			if in_bed and Sleep.GETS_UP.has(cmd.type_name()):
				events.append_array(Sleep.get_up(state, state.players[cmd.player_id]))
		else:
			events.append(GameEvent.new(&"command_rejected",
					{"command": cmd.type_name(), "reason": reason}, cmd.player_id))
			events.append_array(cmd.on_rejected(state))
	for system: System in _systems:
		events.append_array(system.tick(state))
	events.append_array(QuestSystem.process(state, events))
	state.tick += 1
	return events


func _is_sleeping(player_id: int) -> bool:
	return state.players.has(player_id) and state.players[player_id].sleeping
