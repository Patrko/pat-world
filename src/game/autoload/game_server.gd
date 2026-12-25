extends Node
## Autoload `GameServer`: the single authority that runs the Simulation.
##
## Views read `state` (never change it), call `submit(command)` to request changes and
## listen to the signals. Runs the simulation at a fixed 20 Hz from _process with an
## accumulator, catching up at most MAX_STEPS_PER_FRAME steps per frame (older backlog
## is dropped). Every event is emitted on `event`; events with a typed signal are also
## emitted on it, after `event`.
##
## Worlds (SPEC 4.12, task 20): new_game(name, seed) starts a world with its own save
## slot (SaveStore, user://worlds/<slug>/save.json), load_world(slug) replaces the
## running game with a saved one, save_now() saves it (pause menu). The game autosaves
## at dawn (`phase_changed` to dawn), when a player sleeps (`slept`) and after
## `autosave_minutes` of play without a save (a setting; the time in a paused game does not
## count), always after the step that produced the event, never in the middle of one. A game
## without a slot (an empty world name, the dev auto-start, a friend's world) is never
## saved.
##
## Pause (task 21): while `paused` is true the simulation does not step. _process then
## neither adds to the accumulator nor emits pre_step, so no time builds up (resuming
## never catches up a burst of steps) and tick_fraction() holds still (interpolated
## views stay where they are). Commands submitted while paused wait for the next step.
## new_game() and load_world() start the new game unpaused.
##
## Closing (task 22): close_game() drops the running game (simulation, state, slot):
## the main menu calls it on entering, so a world quit to the menu is not kept running
## or in memory behind it. Closing the window (NOTIFICATION_WM_CLOSE_REQUEST) while a
## world with a save slot runs saves it first, then quits; for that the tree's
## auto_accept_quit is off exactly while such a world runs (needs_save_on_quit()), so an
## unsaved game (dev runs, the dev scenes) still quits the normal way.
##
## Co-op (SPEC 10.3, task 27a): `role` is ROLE_OFFLINE (nothing listens on the network,
## the game runs exactly as without co-op), ROLE_HOST or ROLE_CLIENT.
## - Host: host_open() lets friends into the running world, host_close() ends that. Every
##   step then runs the commands of all players in one list, which is also sent to the
##   clients (NetHost). `paused` does nothing while the world is open. host_remove() sends
##   a friend away for as long as the world is open.
## - Client: join() leaves the running game and connects; the world comes from the host
##   (ClientWorld) and only steps with the host's frames. `state` is null until `joined`.
##   submit() sends commands to the host: their events come back with a frame. Only the own
##   player's walking shows at once: predicted_position(), input_fraction(),
##   prediction_corrected. A client's world has no save slot: it is never saved.
## - `local_player_id` is the player at this computer; it is 1 except on a client.
## - Friend code (SPEC 11.1): an open world also gets a code that friends anywhere can join with
##   (TunnelProcess), as soon as the way through the internet works, which can take minutes:
##   friend_code_status() and `friend_code_changed`. join() takes a code or an address.
## Leaving: leave() / host_close(), close_game() (going to the menu) or closing the window;
## a host saves its world and tells the clients, a client says goodbye. All of the co-op
## signals are at the end of the signal list.
##
## Dev auto-start: while `autostart` is true and no game was started or loaded, the
## first read of `state` (or submit, or the first frame) starts an unsaved game with
## DEFAULT_SEED, so main.tscn and the dev scenes run directly. The main menu sets
## `GameServer.autostart = false` in its _ready (before anything reads `state`).

## Emitted right before each simulation step: clients submit their per-tick commands
## (one MoveCommand) here, so they are applied in that step.
signal pre_step
## Every event, in the order the simulation produced it.
signal event(e: GameEvent)
## A player's selected hotbar slot changed.
signal hotbar_changed(player_id: int, index: int)
## The day phase changed (ClockState.PHASE_*).
signal phase_changed(phase: StringName)
## A new in-game day started (at 05:00).
signal day_started(day: int)
## A submitted command was rejected; `command` is its type name.
signal command_rejected(player_id: int, command: StringName, reason: String)
## A MoveCommand was rejected: the player's authoritative position, to snap back to.
signal position_corrected(player_id: int, position: Vector2)
## A player's HP reached 0; it ignores moves until it respawns.
signal player_fainted(player_id: int)
## A fainted player respawned at `position` (its spawn point).
signal player_respawned(player_id: int, position: Vector2)
## A player's hunger reached 0; it now loses HP over time.
signal starving_started(player_id: int)
## A gathering swing hit the resource node on `tile`.
signal node_hit(player_id: int, tile: Vector2i, node_id: StringName, hits_taken: int, hits_needed: int)
## The resource node on `tile` was depleted (`depleted_to`: NodeDef.DEPLETED_*).
signal node_depleted(tile: Vector2i, node_id: StringName, depleted_to: StringName)
## The depleted resource node on `tile` grew back.
signal node_regrown(tile: Vector2i, node_id: StringName)
## Items went into a player's inventory: `items` = {item_id (String): count}.
signal items_gained(player_id: int, items: Dictionary)
## A gathering swing did nothing: the held tool cannot gather the node (`reason`, e.g.
## "needs pickaxe tier 1"). Stamina and cooldown were still spent.
signal gather_failed(player_id: int, tile: Vector2i, reason: String)
## A player used (consumed) one `item_id`.
signal item_used(player_id: int, item_id: StringName)
## Something in a player's inventory changed (command or system).
signal inventory_changed(player_id: int)
## A player crafted recipe `recipe_id` `times` times.
signal item_crafted(player_id: int, recipe_id: StringName, times: int)
## A player tilled `tile` (now Terrain.TILLED_DRY in WorldState.tile_overrides).
signal tile_tilled(player_id: int, tile: Vector2i)
## A player planted `crop_id` on `tile`.
signal crop_planted(player_id: int, tile: Vector2i, crop_id: StringName)
## A player watered `tile` (`crop_id` &"" for soil without a crop); the can has
## `uses_left` waterings left.
signal crop_watered(player_id: int, tile: Vector2i, crop_id: StringName, uses_left: int)
## The crop on `tile` grew to `stage` (at a day start).
signal crop_grew(tile: Vector2i, crop_id: StringName, stage: int)
## A player harvested the crop on `tile`; `removed` = the crop is gone (else it went
## back to an earlier stage).
signal crop_harvested(player_id: int, tile: Vector2i, crop_id: StringName, removed: bool)
## A player refilled the held watering can at water.
signal can_refilled(player_id: int, tile: Vector2i)
## A player placed structure `id` on `tile` (a floor in WorldState.floors, else an
## object in WorldState.structures).
signal structure_placed(player_id: int, tile: Vector2i, id: StringName)
## A player removed structure `id` from `tile` with a hammer.
signal structure_removed(player_id: int, tile: Vector2i, id: StringName)
## The door on `tile` was opened or closed.
signal door_toggled(tile: Vector2i, open: bool)
## A player opened the chest on `tile` (show its inventory).
signal chest_opened(player_id: int, tile: Vector2i)
## A player slept until the morning of `day` (spawn point set, stamina restored).
signal slept(player_id: int, day: int)
## A player swung or fired `item` (item id; &"" = fists) along `aim` (normalized).
signal attack_swung(player_id: int, aim: Vector2, item: StringName, ranged: bool)
## Enemy `entity_id` took `damage` (from player `player_id`, 0 = none); `hp_left` after.
signal enemy_hit(player_id: int, entity_id: int, damage: int, crit: bool, hp_left: int)
## Enemy `entity_id` (`def_id`) died at `position`; `killer` (player id, 0 = none) got `xp`.
signal enemy_killed(entity_id: int, def_id: StringName, killer: int, xp: int, position: Vector2)
## A player gained `amount` XP (`source`: "kill", "gather", "craft" or "quest"; Progression).
signal xp_gained(player_id: int, amount: int, source: String)
## A player reached `level`; `points` = its unspent stat points now.
signal level_up(player_id: int, level: int, points: int)
## A player's level-up unlocked skill `skill_id` (it may also be auto-assigned to a slot).
signal skill_unlocked(player_id: int, skill_id: StringName)
## A player spent a stat point: `stat` (str/def/vit/agi) is now `value`.
signal stat_spent(player_id: int, stat: StringName, value: int)
## A player's equipment slot `slot` (weapon/shield/armor) now holds `item_id` (&"" = empty).
signal equipment_changed(player_id: int, slot: StringName, item_id: StringName)
## A player took `damage` from `source` (position); `blocked` = reduced by the shield.
signal player_hit(player_id: int, damage: int, hp_left: int, source: Vector2, blocked: bool)
## A player started a dodge along `direction` (normalized).
signal dodged(player_id: int, direction: Vector2)
## A player raised (`active`) or lowered the shield.
signal block_changed(player_id: int, active: bool)
## A player used skill `skill_id` from `slot` along `aim`.
signal skill_used(player_id: int, skill_id: StringName, slot: int, aim: Vector2)
## Projectile `entity_id` (item `def_id`, `team` player/enemy) was fired.
signal projectile_spawned(entity_id: int, def_id: StringName, team: StringName)
## Projectile `entity_id` was removed at `position` (`reason`: hit / blocked / range).
signal projectile_removed(entity_id: int, position: Vector2, reason: String)
## Enemy `entity_id` (`def_id`) appeared (spawn rules or the lair boss).
signal enemy_spawned(entity_id: int, def_id: StringName)
## Enemy `entity_id` left without dying (`reason`: "far" from every player, "dawn" for
## night-only kinds that crumble).
signal enemy_despawned(entity_id: int, reason: String)
## Enemy `entity_id` started winding up attack `attack_id`; it strikes in `ticks` ticks
## (the telegraph; see EnemyAI for the `ai` keys views may read).
signal enemy_windup(entity_id: int, attack_id: StringName, ticks: int)
## Enemy `entity_id` struck with `attack_id` (hits and projectiles follow).
signal enemy_attacked(entity_id: int, attack_id: StringName)
## Enemy `entity_id`'s AI state changed (EnemyAI.STATE_*).
signal enemy_state_changed(entity_id: int, state: StringName)
## The lair boss `def_id` was killed. (One that comes back later: event `boss_returned`.)
signal boss_defeated(def_id: StringName)
## A player found NPC `npc_id` (entity `entity_id`, home tile `home_tile`): mark it on the map.
signal npc_found(player_id: int, npc_id: StringName, entity_id: int, home_tile: Vector2i)
## The wandering trader (entity `entity_id`) arrived on `tile` for the day.
signal trader_arrived(entity_id: int, tile: Vector2i)
## The wandering trader (entity `entity_id`) left at dusk.
signal trader_left(entity_id: int)
## A player started talking to NPC entity `npc` (`npc_id`), at dialogue node `node`
## (Dialogue.current() gives the text and the offered choices).
signal dialogue_opened(player_id: int, npc: int, npc_id: StringName, node: StringName)
## A player's dialogue with NPC entity `npc` moved to node `node`.
signal dialogue_node(player_id: int, npc: int, npc_id: StringName, node: StringName)
## A player's dialogue with NPC entity `npc` ended.
signal dialogue_closed(player_id: int, npc: int)
## A dialogue choice opened the trade window for NPC entity `npc` with shop `shop`.
signal shop_opened(player_id: int, npc: int, shop: StringName)
## A player bought (`buy`) or sold `count` x `item` for `price` coins in total.
signal traded(player_id: int, npc: int, item: StringName, count: int, buy: bool, price: int)
## A player started quest `quest`.
signal quest_started(player_id: int, quest: StringName)
## Objective `objective` (index) of a player's quest `quest` is now `value` of `count`.
signal quest_progress(player_id: int, quest: StringName, objective: int, value: int, count: int)
## Every objective of a player's quest `quest` is done: it can be turned in.
signal quest_ready(player_id: int, quest: StringName)
## A player turned in quest `quest`; rewards: `xp`, `items` {item_id: count}, `recipes`.
signal quest_completed(player_id: int, quest: StringName, xp: int, items: Dictionary, recipes: Array)
## A player's tracked quest is now `quest` (&"" = none).
signal quest_tracked(player_id: int, quest: StringName)
## A player's trade with NPC entity `npc` ended.
signal shop_closed(player_id: int, npc: int)
## NPC entity `npc` (`npc_id`) says something short to a player who came near:
## Barks.text_of(npc_id, bark_id) is the text of the bubble.
signal npc_bark(player_id: int, npc: int, npc_id: StringName, bark_id: StringName)
## NPC entity `npc` shows `emote` (Npcs.EMOTES); `player_id` 0 = for everybody.
signal npc_emote(player_id: int, npc: int, emote: StringName)
## NPC `npc_id` went into its house; its body `npc` was last at `position`.
signal npc_went_inside(npc_id: StringName, npc: int, position: Vector2)
## NPC `npc_id` came out of its house as entity `npc`.
signal npc_came_out(npc_id: StringName, npc: int, position: Vector2)
## A player knocked on the door on `tile`: NPC `npc_id` stands in it as entity `npc`.
signal npc_knocked(player_id: int, npc_id: StringName, npc: int, tile: Vector2i)
## A player gave `item` to NPC `npc_id`; `taste` is liked / okay / disliked.
signal gift_given(player_id: int, npc_id: StringName, item: StringName, taste: StringName)
## A player's friendship with NPC `npc_id` is now `points` (`change` more) = `hearts` hearts.
signal friendship_changed(player_id: int, npc_id: StringName, points: int, change: int, hearts: int, hearts_before: int)
## NPC `npc_id` gave a player its present for `hearts` hearts.
signal npc_present(player_id: int, npc_id: StringName, hearts: int, items: Dictionary, recipes: Array)
## A player took / gave up the daily job `job` of NPC `npc_id`.
signal job_taken(player_id: int, npc_id: StringName, job: StringName)
signal job_dropped(player_id: int, npc_id: StringName, job: StringName)
## Progress of a player's job; when it can be handed in; handed in, with its rewards
## (`items` holds the coins too).
signal job_progress(player_id: int, npc_id: StringName, job: StringName, value: int, count: int)
signal job_ready(player_id: int, npc_id: StringName, job: StringName)
signal job_completed(player_id: int, npc_id: StringName, job: StringName, xp: int, items: Dictionary)
## A player marked a place for everybody (PingCommand).
signal pinged(player_id: int, tile: Vector2i)

## A game was started (new_game) or loaded (load_world): `state` is a new object and
## the tick counter may have jumped. Views rebuild everything from `state` here.
## `slug` is the world's save slot ("" for an unsaved game).
signal world_loaded(slug: String)
## Co-op: `role` changed (ROLE_*).
signal role_changed(role: StringName)
## Co-op, client: how far joining is. `stage`: &"connecting", &"downloading" (`progress` 0..1),
## &"loading".
signal joining(stage: StringName, progress: float)
## Co-op, client: the own player (`player_id` = local_player_id) is in the host's world and
## `state` can be read; comes right after world_loaded("").
signal joined(player_id: int)
## Co-op, client: join() did not work; the role is offline again. `reason`: NetProtocol.REASON_*
## except REASON_LEFT.
signal join_failed(reason: StringName)
## Co-op, client: the world was left without leave(): the host closed it or the connection
## broke. `state` is null and the role offline when this comes. `reason`: NetProtocol.REASON_*.
signal connection_lost(reason: StringName)
## Co-op: a player came into the world (also the own one, on a client) or left it.
signal player_joined(player_id: int, player_name: String)
signal player_left(player_id: int, player_name: String)
## Co-op: player_list() changed (someone starts joining, joined, left, was renamed).
signal players_changed
## Co-op: `sleeping` of `needed` players are in bed; the night is skipped when both are the
## same. Only comes while somebody waits in bed (0 of n: nobody any more).
signal sleeping_changed(sleeping: int, needed: int)
## Co-op, client: the own world differed from the host's (from about `tick` on, in `part` of
## the state) and was replaced: world_loaded("") came just before, every view must rebuild.
signal desync_recovered(tick: int, part: StringName)
## Co-op, client: predicted_position() moved by `offset` because the host had the player
## elsewhere; `snap`: too far to smooth. Dashes and pushes come as offsets too.
signal prediction_corrected(offset: Vector2, snap: bool)
## Co-op, host: friend_code_status() is another one (not for its `seconds`).
signal friend_code_changed
## A save finished (manual or autosave): `ok`, else `reason` says why it failed.
signal world_saved(ok: bool, reason: String)

const STEP_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND
const MAX_STEPS_PER_FRAME: int = 5
const ROLE_OFFLINE: StringName = &"offline"
const ROLE_HOST: StringName = &"host"
const ROLE_CLIENT: StringName = &"client"
## Seed of the unsaved dev game started by the auto-start (see the class comment).
const DEFAULT_SEED: int = 1
## friend_code_status(): the world is not open (or this game makes no codes), the code is being
## made, it works, there is none.
const CODE_OFF: StringName = &"off"
const CODE_MAKING: StringName = &"making"
const CODE_READY: StringName = &"ready"
const CODE_FAILED: StringName = &"failed"

## Current game state, for reading only. Null before a game exists.
var state: GameState:
	get:
		_autostart_if_pending()
		return null if _sim == null else _sim.state
	set(_value):
		push_error("GameServer.state is read-only; submit a Command instead.")

## Dev auto-start (class comment). Read in _ready and on the first use after it.
var autostart: bool = true
## The pause menu is open: the simulation does not step (class comment).
var paused: bool = false
## Where worlds are saved; tests replace it with a store on a temporary folder.
var store: SaveStore = SaveStore.new()
## Save slot of the running world ("" = unsaved game). Read-only.
var current_world_slug: String:
	get:
		return _slug
	set(_value):
		push_error("GameServer.current_world_slug is read-only; use new_game() or load_world().")
## Name of the running world ("" = unsaved game).
var current_world_name: String:
	get:
		return _info.world_name
	set(_value):
		push_error("GameServer.current_world_name is read-only.")
## Co-op role (class comment). Read-only.
var role: StringName:
	get:
		return _role
	set(_value):
		push_error("GameServer.role is read-only; use host_open(), join() or leave().")
## The player at this computer. Read-only.
var local_player_id: int:
	get:
		return GameState.OWNER_ID if _client == null or not _client.is_in else _client.net.player_id
	set(_value):
		push_error("GameServer.local_player_id is read-only.")
## Where this computer's private player token is kept; tests use their own file.
var token_path: String = NetIdentity.DEFAULT_PATH
## Address the host listens on: "*" = every network of this computer. Tests use 127.0.0.1.
var host_address: String = "*"
## Minutes of play between saves (class comment); GameSettings sets it.
var autosave_minutes: int = SettingsModel.DEFAULT_AUTOSAVE_MINUTES
## An opened world gets a friend code. Off without a screen, so no test ever goes to the internet.
var make_friend_codes: bool = DisplayServer.get_name() != "headless"
## What makes them: () -> TunnelProcess. Tests give one that stays on this computer.
var new_tunnel: Callable = func() -> TunnelProcess: return TunnelProcess.new()
## The way to the world behind a friend code: (code) -> NetLink. Tests lead it to this computer.
var code_link: Callable = SocketLink.to_code
## Why the last load_world() failed ("" after a successful one).
var last_load_error: String = ""
## `save_content_dropped` events of the last load (content ids the save names but
## data/ no longer has; they were dropped). Also emitted on `event` after world_loaded.
var load_warnings: Array[GameEvent] = []

var _sim: Simulation = null
var _accumulator: float = 0.0
var _slug: String = ""
var _info: SaveInfo = SaveInfo.new()
var _autostart_pending: bool = false
## True while _sim.step() runs: a save requested then waits for the step's end.
var _in_step: bool = false
## A save is due after the current step (autosave event, or save_now() mid-step).
var _save_pending: bool = false
## Tick of the last save (-1 = none), so closing an open world does not save it twice.
var _saved_tick: int = -1
## Steps run since the last save (or since the world was started or loaded).
var _steps_since_save: int = 0
var _role: StringName = ROLE_OFFLINE
## Set while the world is open.
var _host: NetHost = null
## Set from join() until the world is left.
var _client: ClientWorld = null
## Connections that are over but still say goodbye (at most a second).
var _closing_host: NetHost = null
var _closing_client: NetClient = null


func _ready() -> void:
	if autostart and _sim == null:
		_autostart_pending = true
		_autostart_if_pending.call_deferred()


func _autostart_if_pending() -> void:
	if not _autostart_pending:
		return
	_autostart_pending = false
	if autostart and _sim == null:
		new_game("", DEFAULT_SEED)


## Starts a new world from `world_seed`, replacing the current game. A non-empty
## `world_name` gets its own save slot (a new unique slug) and is saved at once; the
## result of that save is returned (and emitted on world_saved). An empty name starts
## an unsaved game (returns true). Emits world_loaded. `difficulty`: a Difficulty id.
func new_game(world_name: String, world_seed: int, difficulty: StringName = Difficulty.NORMAL) -> bool:
	_autostart_pending = false
	_end_coop()
	var trimmed: String = world_name.strip_edges()
	_install(Simulation.new_game(world_seed, difficulty), "" if trimmed.is_empty() else store.unique_slug(trimmed))
	_info = SaveInfo.new()
	_info.world_name = trimmed
	_info.created_unix = _now()
	load_warnings = []
	world_loaded.emit(_slug)
	if _slug.is_empty():
		return true
	return save_now()


## Drops the running game: no simulation, `state` null, no save slot, not paused. Does
## not save (the pause menu saves before quitting to the menu), except a world that is open
## to friends. Ends co-op. Safe with no game.
func close_game() -> void:
	_autostart_pending = false
	if _role == ROLE_HOST and needs_save_on_quit() and _saved_tick != _sim.state.tick:
		save_now()
	_end_coop()
	_sim = null
	_slug = ""
	_info = SaveInfo.new()
	_accumulator = 0.0
	_save_pending = false
	paused = false
	load_warnings = []
	_update_quit_guard()


## True while a world with a save slot runs: closing the window saves it first.
func needs_save_on_quit() -> bool:
	return _sim != null and not _slug.is_empty()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not (needs_save_on_quit() or _role != ROLE_OFFLINE):
		return
	if needs_save_on_quit() and not save_now():
		push_warning("GameServer: could not save %s before quitting." % _slug)
	_end_coop()
	if _closing_host != null:
		_closing_host.close_and_wait()
	if _closing_client != null:
		_closing_client.leave_and_wait()
	if is_inside_tree():
		get_tree().quit()


func _exit_tree() -> void:
	_end_coop()
	if _closing_host != null:
		_closing_host.destroy()
	if _closing_client != null:
		_closing_client.destroy()


## auto_accept_quit off while a saved world runs (class comment) or in co-op. Only the instance in
## the tree (the autoload) touches the tree's setting.
func _update_quit_guard() -> void:
	if is_inside_tree():
		get_tree().auto_accept_quit = not needs_save_on_quit() and _role == ROLE_OFFLINE


## Replaces the current game with the saved world `slug`. On failure the current game
## keeps running, `last_load_error` says why (world not found, corrupt file, newer
## save format...) and false is returned. On success emits world_loaded, then each
## load warning on `event`.
func load_world(slug: String) -> bool:
	last_load_error = ""
	var text: String = store.read(slug)
	if not store.last_error.is_empty():
		last_load_error = store.last_error
		return false
	var result: SaveFormat.LoadResult = SaveFormat.decode(text)
	if not result.ok():
		last_load_error = result.error
		return false
	_autostart_pending = false
	_end_coop()
	_install(Simulation.new(result.state), slug)
	_info = result.info
	load_warnings = result.warnings
	world_loaded.emit(_slug)
	for warning: GameEvent in load_warnings:
		push_warning("GameServer.load_world(%s): dropped unknown %s \"%s\" (%s)" % [slug,
				warning.data.get("kind"), warning.data.get("id"), warning.data.get("where")])
		event.emit(warning)
	return true


## Saves the running world to its slot now (pause menu). Returns false (and emits
## world_saved(false, reason)) when there is no game, the game has no slot, or the
## write failed. A call while a step runs only marks the save as due: it happens right
## after the step (a save never sees a half-applied step).
func save_now() -> bool:
	if _sim == null:
		world_saved.emit(false, "no game running")
		return false
	if _slug.is_empty():
		world_saved.emit(false, "this game has no save slot")
		return false
	if _in_step:
		_save_pending = true
		return true
	_save_pending = false
	_steps_since_save = 0
	_info.saved_unix = _now()
	var reason: String = store.write(_slug, SaveFormat.encode(_sim.state, _info))
	if reason.is_empty():
		_saved_tick = _sim.state.tick
	world_saved.emit(reason.is_empty(), reason)
	return reason.is_empty()


func _install(sim: Simulation, slug: String) -> void:
	_sim = sim
	_slug = slug
	_accumulator = 0.0
	_save_pending = false
	_saved_tick = -1
	_steps_since_save = 0
	paused = false
	_update_quit_guard()


## Autosave request (dawn, sleeping, enough time played): a no-op for an unsaved game.
func _request_autosave() -> void:
	if not _slug.is_empty():
		_save_pending = true


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


## Queues `cmd` for the next tick; on a client it goes to the host instead. Ignored when no
## game is running, and for commands only the host itself makes (Command.host_only).
func submit(cmd: Command) -> void:
	_autostart_if_pending()
	if cmd != null and cmd.host_only():
		push_warning("GameServer.submit: %s cannot be submitted." % cmd.type_name())
		return
	if _role == ROLE_CLIENT:
		_client.submit(cmd)
		return
	if _sim == null:
		push_warning("GameServer.submit: no game running; command ignored.")
		return
	_sim.submit(cmd)


## How far the time since the last step is towards the next one (0..1), for
## interpolating views between ticks.
func tick_fraction() -> float:
	if _role == ROLE_CLIENT:
		return _client.clock.fraction()
	return clampf(_accumulator / STEP_SECONDS, 0.0, 1.0)


## tick_fraction() for the player at this computer, whose own walking is predicted: how far
## the time since the last pre_step is towards the next one. The same as tick_fraction()
## except on a client.
func input_fraction() -> float:
	return _client.input_fraction() if _role == ROLE_CLIENT else tick_fraction()


# --- co-op ------------------------------------------------------------------------------

## Opens the running world to friends on UDP `port`, up to `max_players` in all (2-4).
## `player_name` is the owner's name; "" keeps the one the world has. Returns &"" when it is
## open now, else &"no_game", &"already_open" (or this is a client), &"bad_name"
## (Presence.is_valid_name after clean_name) or &"port_in_use".
func host_open(port: int = NetProtocol.DEFAULT_PORT, player_name: String = "",
		max_players: int = Presence.MAX_PLAYERS) -> StringName:
	_autostart_if_pending()
	if _role != ROLE_OFFLINE:
		return &"already_open"
	if _sim == null or not _sim.state.players.has(GameState.OWNER_ID):
		return &"no_game"
	var clean: String = Presence.clean_name(player_name)
	if clean.is_empty():
		clean = _sim.state.players[GameState.OWNER_ID].name
	if not Presence.is_valid_name(clean):
		return &"bad_name"
	if _closing_host != null:
		_closing_host.close_and_wait()
		_closing_host = null
	var host: NetHost = NetHost.new()
	if port < 0 or port > 65535 or host.open(host_address, port, max_players) != OK:
		return &"port_in_use"
	host.player_keys = _info.player_keys
	host.noted.connect(func(text: String) -> void: print_verbose("Co-op: " + text))
	host.roster_changed.connect(players_changed.emit)
	if make_friend_codes and host.socket_port() > 0:
		host.tunnel = new_tunnel.call()
		host.tunnel.changed.connect(friend_code_changed.emit)
		host.tunnel.start(host.socket_port())
	_host = host
	var rename: SetNameCommand = SetNameCommand.new(clean)
	rename.player_id = GameState.OWNER_ID
	_sim.submit(rename)
	_set_role(ROLE_HOST)
	return &""


## Closes the world to friends: they are told, their players leave with the next step, and
## the game goes on alone. Does nothing when it is not open.
func host_close() -> void:
	if _role != ROLE_HOST:
		return
	for player_id: int in _sim.state.players:
		if player_id != GameState.OWNER_ID:
			var leave_command: LeaveCommand = LeaveCommand.new()
			leave_command.player_id = player_id
			_sim.submit(leave_command)
	_end_coop()


## Host only: sends the friend `player_id` away, also one that is still joining. Its connection
## ends with NetProtocol.REASON_KICKED, its player leaves with the next step (`player_left`;
## the character stays in the world's save), and that computer is refused with the same reason
## until the world is closed. False when this is not a host, for the owner and for nobody.
func host_remove(player_id: int) -> bool:
	return _role == ROLE_HOST and player_id != GameState.OWNER_ID and _host.remove(player_id)


## The UDP port the open world listens on, 0 when it is not open.
func host_port() -> int:
	return 0 if _host == null else _host.port()


## The friend code of the open world: {state: CODE_*, code: "" unless ready, problem: why it failed
## (TunnelProcess.OFFLINE...), seconds: how long it has been in the making}. The code is a secret:
## only show it to the host.
func friend_code_status() -> Dictionary:
	var tunnel: TunnelProcess = null if _host == null else _host.tunnel
	if tunnel == null or tunnel.state == TunnelProcess.State.STOPPED:
		return {"state": CODE_OFF, "code": "", "problem": &"", "seconds": 0.0}
	var states: Dictionary[TunnelProcess.State, StringName] = {TunnelProcess.State.MAKING: CODE_MAKING,
			TunnelProcess.State.READY: CODE_READY, TunnelProcess.State.FAILED: CODE_FAILED}
	return {"state": states[tunnel.state], "code": tunnel.code, "problem": tunnel.problem, "seconds": tunnel.seconds()}


## Tries at once to make a friend code again after CODE_FAILED.
func retry_friend_code() -> void:
	if _host != null and _host.tunnel != null:
		_host.tunnel.retry()


## Leaves the running game (saved first when it has a slot) and joins the world behind a friend
## code (FriendCode.parse), or at `address` ("name", "1.2.3.4", or with ":port", which then
## counts instead of `port`), as `player_name`. The result comes with the signals: joining, then joined or join_failed
## (also for a bad name or address, before this returns).
func join(address: String, port: int, player_name: String) -> void:
	if needs_save_on_quit():
		save_now()
	close_game()
	var hello: NetProtocol.Hello = NetProtocol.Hello.new()
	hello.name = Presence.clean_name(player_name)
	if not Presence.is_valid_name(hello.name):
		join_failed.emit(NetProtocol.REASON_NAME)
		return
	hello.game_version = NetProtocol.game_version()
	hello.content_hash = ContentHash.of_game()
	hello.token = NetIdentity.load_token(token_path)
	if hello.token.is_empty():
		push_warning("GameServer: the player token cannot be saved; coming back to the same character will not work.")
		hello.token = Crypto.new().generate_random_bytes(NetIdentity.TOKEN_BYTES)
	_client = ClientWorld.new()
	_client.progressed.connect(joining.emit)
	_client.entered.connect(_on_client_entered)
	_client.stepped.connect(_dispatch)
	_client.input_due.connect(pre_step.emit)
	_client.corrected.connect(prediction_corrected.emit)
	_client.resynced.connect(_on_client_resynced)
	_client.ended.connect(_on_client_ended)
	_set_role(ROLE_CLIENT)
	var code: String = FriendCode.parse(address)
	if not code.is_empty():
		_client.start_link(code_link.call(code), hello)
		return
	var target: Array = NetClient.split_address(address, port)
	_client.start(target[0], target[1], hello)


## Leaves the host's world, or stops joining it. `state` is null afterwards; no signal but
## role_changed.
func leave() -> void:
	if _role == ROLE_CLIENT:
		close_game()


## The players of a co-op world by id, also those still loading it: [{id, name, local,
## stage: &"playing" / &"joining", ping_ms}]. ping_ms is 0 for the host itself; a client only
## knows its own. In single-player just the owner.
func player_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _sim == null:
		return out
	if _host != null:
		out.append(_player_entry(GameState.OWNER_ID, 0))
		out.append_array(_host.roster())
		return out
	var ids: Array[int] = _sim.state.players.keys()
	ids.sort()
	for player_id: int in ids:
		out.append(_player_entry(player_id, _client.net.ping_ms() if player_id == local_player_id and _client != null else 0))
	return out


## The own player's feet position after every move already made (class comment); on a
## client ahead of the state by the time the network takes.
func predicted_position() -> Vector2:
	if _role == ROLE_CLIENT:
		return _client.prediction.position
	return Vector2.ZERO if _sim == null else _sim.state.players[GameState.OWNER_ID].position


## The running host / client side, null in the other roles: for tests and measurements.
func net_host() -> NetHost:
	return _host


func client_world() -> ClientWorld:
	return _client


func _player_entry(player_id: int, ping_ms: int) -> Dictionary:
	return {"id": player_id, "name": _sim.state.players[player_id].name, "local": player_id == local_player_id,
			"stage": &"playing", "ping_ms": ping_ms}


func _set_role(value: StringName) -> void:
	if _role == value:
		return
	_role = value
	_update_quit_guard()
	role_changed.emit(_role)


## Ends hosting or being a client; the goodbyes are finished by _process. A client's world
## is gone then, a host's goes on.
func _end_coop() -> void:
	if _role == ROLE_OFFLINE:
		return
	if _host != null:
		_closing_host = _host
		_host.close()
		_host = null
	if _client != null:
		_client.stop()
		_closing_client = _client.net
		_closing_client.leave()
		_client = null
		_sim = null
	_set_role(ROLE_OFFLINE)


func _on_client_entered() -> void:
	_install(_client.sim, "")
	_info = SaveInfo.new()
	load_warnings = []
	world_loaded.emit(_slug)
	joined.emit(local_player_id)


func _on_client_resynced(tick: int, part: StringName) -> void:
	if not _client.is_in:
		return
	_sim = _client.sim
	world_loaded.emit(_slug)
	desync_recovered.emit(tick, part)


func _on_client_ended(reason: StringName) -> void:
	var was_in: bool = _client.is_in
	close_game()
	if was_in:
		connection_lost.emit(reason)
	else:
		join_failed.emit(reason)


## One step of an open world: the commands of the friends (NetHost) and the own ones go
## out as the frame of this tick, and exactly what that frame holds is applied here.
func _submit_frame() -> void:
	var commands: Array[Command] = _host.collect(_sim.state)
	commands.append_array(_sim.take_pending())
	var frame: NetProtocol.Frame = NetProtocol.parse_frame(_host.send_frame(_sim.state, commands))
	if frame == null:
		push_error("GameServer: could not read the own frame of tick %d." % _sim.state.tick)
		return
	for cmd: Command in frame.commands:
		_sim.submit(cmd)


func _process(delta: float) -> void:
	_autostart_if_pending()
	if _closing_host != null:
		_closing_host.poll(delta, null)
		if _closing_host.is_closed():
			_closing_host = null
	if _closing_client != null:
		_closing_client.poll(delta, null)
		if _closing_client.is_closed():
			_closing_client = null
	if _client != null:
		# A local name keeps it alive when a signal handler leaves the world.
		var client: ClientWorld = _client
		client.process(delta)
		return
	if _sim == null or (paused and _role == ROLE_OFFLINE):
		return
	if _host != null:
		_host.poll(delta, _sim.state)
	_accumulator += delta
	var steps: int = 0
	while _accumulator >= STEP_SECONDS and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= STEP_SECONDS
		steps += 1
		pre_step.emit()
		if _host != null:
			_submit_frame()
		var sim: Simulation = _sim
		_in_step = true
		var events: Array[GameEvent] = sim.step()
		_in_step = false
		_dispatch(events)
		_steps_since_save += 1
		if _steps_since_save >= autosave_minutes * 60 * ClockState.TICKS_PER_SECOND:
			_request_autosave()
		# Between steps: the step is fully applied and its events dispatched.
		if _save_pending and _sim == sim:
			save_now()
	if _accumulator >= STEP_SECONDS:
		_accumulator = 0.0
	if _host != null:
		_host.flush()


func _dispatch(events: Array[GameEvent]) -> void:
	for e: GameEvent in events:
		event.emit(e)
		match e.type:
			&"hotbar_changed":
				hotbar_changed.emit(e.player_id, SerialUtil.to_int(e.data.get("index"), 0))
			&"phase_changed":
				var phase: StringName = SerialUtil.to_string_name(e.data.get("phase"))
				if phase == ClockState.PHASE_DAWN:
					_request_autosave()
				phase_changed.emit(phase)
			&"day_started":
				day_started.emit(SerialUtil.to_int(e.data.get("day"), 0))
			&"command_rejected":
				command_rejected.emit(e.player_id, SerialUtil.to_string_name(e.data.get("command")),
						str(e.data.get("reason", "")))
			&"position_corrected":
				position_corrected.emit(e.player_id, _vec2(e.data.get("position")))
			&"player_fainted":
				player_fainted.emit(e.player_id)
			&"player_respawned":
				player_respawned.emit(e.player_id, _vec2(e.data.get("position")))
			&"starving_started":
				starving_started.emit(e.player_id)
			&"node_hit":
				node_hit.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("node_id")),
						SerialUtil.to_int(e.data.get("hits_taken"), 0), SerialUtil.to_int(e.data.get("hits_needed"), 0))
			&"node_depleted":
				node_depleted.emit(_vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("node_id")),
						SerialUtil.to_string_name(e.data.get("depleted_to")))
			&"node_regrown":
				node_regrown.emit(_vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("node_id")))
			&"items_gained":
				items_gained.emit(e.player_id, SerialUtil.to_dict(e.data.get("items")))
			&"gather_failed":
				gather_failed.emit(e.player_id, _vec2i(e.data.get("tile")), str(e.data.get("reason", "")))
			&"item_used":
				item_used.emit(e.player_id, SerialUtil.to_string_name(e.data.get("item_id")))
			&"inventory_changed":
				inventory_changed.emit(e.player_id)
			&"item_crafted":
				item_crafted.emit(e.player_id, SerialUtil.to_string_name(e.data.get("recipe_id")),
						SerialUtil.to_int(e.data.get("times"), 0))
			&"tile_tilled":
				tile_tilled.emit(e.player_id, _vec2i(e.data.get("tile")))
			&"crop_planted":
				crop_planted.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("crop_id")))
			&"crop_watered":
				crop_watered.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("crop_id")),
						SerialUtil.to_int(e.data.get("uses_left"), 0))
			&"crop_grew":
				crop_grew.emit(_vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("crop_id")),
						SerialUtil.to_int(e.data.get("stage"), 0))
			&"crop_harvested":
				crop_harvested.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("crop_id")),
						SerialUtil.to_bool(e.data.get("removed"), false))
			&"can_refilled":
				can_refilled.emit(e.player_id, _vec2i(e.data.get("tile")))
			&"structure_placed":
				structure_placed.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("id")))
			&"structure_removed":
				structure_removed.emit(e.player_id, _vec2i(e.data.get("tile")), SerialUtil.to_string_name(e.data.get("id")))
			&"door_toggled":
				door_toggled.emit(_vec2i(e.data.get("tile")), SerialUtil.to_bool(e.data.get("open"), false))
			&"chest_opened":
				chest_opened.emit(e.player_id, _vec2i(e.data.get("tile")))
			&"slept":
				_request_autosave()
				slept.emit(e.player_id, SerialUtil.to_int(e.data.get("day"), 0))
			&"attack_swung":
				attack_swung.emit(e.player_id, _vec2(e.data.get("aim")), SerialUtil.to_string_name(e.data.get("item")),
						SerialUtil.to_bool(e.data.get("ranged"), false))
			&"enemy_hit":
				enemy_hit.emit(e.player_id, SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_int(e.data.get("damage"), 0), SerialUtil.to_bool(e.data.get("crit"), false),
						SerialUtil.to_int(e.data.get("hp_left"), 0))
			&"enemy_killed":
				enemy_killed.emit(SerialUtil.to_int(e.data.get("entity_id"), 0), SerialUtil.to_string_name(e.data.get("def_id")),
						SerialUtil.to_int(e.data.get("killer"), 0), SerialUtil.to_int(e.data.get("xp"), 0),
						_vec2(e.data.get("position")))
			&"xp_gained":
				xp_gained.emit(e.player_id, SerialUtil.to_int(e.data.get("amount"), 0), str(e.data.get("source", "")))
			&"level_up":
				level_up.emit(e.player_id, SerialUtil.to_int(e.data.get("level"), 0), SerialUtil.to_int(e.data.get("points"), 0))
			&"skill_unlocked":
				skill_unlocked.emit(e.player_id, SerialUtil.to_string_name(e.data.get("skill_id")))
			&"stat_spent":
				stat_spent.emit(e.player_id, SerialUtil.to_string_name(e.data.get("stat")),
						SerialUtil.to_int(e.data.get("value"), 0))
			&"equipment_changed":
				equipment_changed.emit(e.player_id, SerialUtil.to_string_name(e.data.get("slot")),
						SerialUtil.to_string_name(e.data.get("item_id")))
			&"player_hit":
				player_hit.emit(e.player_id, SerialUtil.to_int(e.data.get("damage"), 0),
						SerialUtil.to_int(e.data.get("hp_left"), 0), _vec2(e.data.get("source")),
						SerialUtil.to_bool(e.data.get("blocked"), false))
			&"dodged":
				dodged.emit(e.player_id, _vec2(e.data.get("direction")))
			&"block_changed":
				block_changed.emit(e.player_id, SerialUtil.to_bool(e.data.get("active"), false))
			&"skill_used":
				skill_used.emit(e.player_id, SerialUtil.to_string_name(e.data.get("skill_id")),
						SerialUtil.to_int(e.data.get("slot"), 0), _vec2(e.data.get("aim")))
			&"projectile_spawned":
				projectile_spawned.emit(SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("def_id")), SerialUtil.to_string_name(e.data.get("team")))
			&"projectile_removed":
				projectile_removed.emit(SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2(e.data.get("position")),
						str(e.data.get("reason", "")))
			&"enemy_spawned":
				enemy_spawned.emit(SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("def_id")))
			&"enemy_despawned":
				enemy_despawned.emit(SerialUtil.to_int(e.data.get("entity_id"), 0), str(e.data.get("reason", "")))
			&"enemy_windup":
				enemy_windup.emit(SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("attack_id")), SerialUtil.to_int(e.data.get("ticks"), 0))
			&"enemy_attacked":
				enemy_attacked.emit(SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("attack_id")))
			&"enemy_state_changed":
				enemy_state_changed.emit(SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("state")))
			&"boss_defeated":
				boss_defeated.emit(SerialUtil.to_string_name(e.data.get("def_id")))
			&"npc_found":
				npc_found.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2i(e.data.get("home_tile")))
			&"trader_arrived":
				trader_arrived.emit(SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2i(e.data.get("tile")))
			&"trader_left":
				trader_left.emit(SerialUtil.to_int(e.data.get("entity_id"), 0))
			&"dialogue_opened":
				dialogue_opened.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0),
						SerialUtil.to_string_name(e.data.get("npc_id")), SerialUtil.to_string_name(e.data.get("node")))
			&"dialogue_node":
				dialogue_node.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0),
						SerialUtil.to_string_name(e.data.get("npc_id")), SerialUtil.to_string_name(e.data.get("node")))
			&"dialogue_closed":
				dialogue_closed.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0))
			&"shop_opened":
				shop_opened.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0),
						SerialUtil.to_string_name(e.data.get("shop")))
			&"traded":
				traded.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0), SerialUtil.to_string_name(e.data.get("item")),
						SerialUtil.to_int(e.data.get("count"), 0), SerialUtil.to_bool(e.data.get("buy"), false),
						SerialUtil.to_int(e.data.get("price"), 0))
			&"quest_started":
				quest_started.emit(e.player_id, SerialUtil.to_string_name(e.data.get("quest")))
			&"quest_progress":
				quest_progress.emit(e.player_id, SerialUtil.to_string_name(e.data.get("quest")),
						SerialUtil.to_int(e.data.get("objective"), 0), SerialUtil.to_int(e.data.get("value"), 0),
						SerialUtil.to_int(e.data.get("count"), 0))
			&"quest_ready":
				quest_ready.emit(e.player_id, SerialUtil.to_string_name(e.data.get("quest")))
			&"quest_completed":
				quest_completed.emit(e.player_id, SerialUtil.to_string_name(e.data.get("quest")),
						SerialUtil.to_int(e.data.get("xp"), 0), SerialUtil.to_dict(e.data.get("items")),
						SerialUtil.to_array(e.data.get("recipes")))
			&"quest_tracked":
				quest_tracked.emit(e.player_id, SerialUtil.to_string_name(e.data.get("quest")))
			&"shop_closed":
				shop_closed.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0))
			&"npc_bark":
				npc_bark.emit(e.player_id, SerialUtil.to_int(e.data.get("npc"), 0),
						SerialUtil.to_string_name(e.data.get("npc_id")), SerialUtil.to_string_name(e.data.get("bark_id")))
			&"npc_emote":
				npc_emote.emit(e.player_id, SerialUtil.to_int(e.data.get("entity_id"), 0),
						SerialUtil.to_string_name(e.data.get("emote")))
			&"npc_went_inside":
				npc_went_inside.emit(SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2(e.data.get("position")))
			&"npc_came_out":
				npc_came_out.emit(SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2(e.data.get("position")))
			&"npc_knocked":
				npc_knocked.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("entity_id"), 0), _vec2i(e.data.get("tile")))
			&"gift_given":
				gift_given.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("item")), SerialUtil.to_string_name(e.data.get("taste")))
			&"friendship_changed":
				friendship_changed.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("points"), 0), SerialUtil.to_int(e.data.get("change"), 0),
						SerialUtil.to_int(e.data.get("hearts"), 0), SerialUtil.to_int(e.data.get("hearts_before"), 0))
			&"npc_present":
				npc_present.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_int(e.data.get("hearts"), 0), SerialUtil.to_dict(e.data.get("items")),
						SerialUtil.to_array(e.data.get("recipes")))
			&"job_taken":
				job_taken.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("job")))
			&"job_dropped":
				job_dropped.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("job")))
			&"job_progress":
				job_progress.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("job")), SerialUtil.to_int(e.data.get("value"), 0),
						SerialUtil.to_int(e.data.get("count"), 0))
			&"job_ready":
				job_ready.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("job")))
			&"job_completed":
				job_completed.emit(e.player_id, SerialUtil.to_string_name(e.data.get("npc_id")),
						SerialUtil.to_string_name(e.data.get("job")), SerialUtil.to_int(e.data.get("xp"), 0),
						SerialUtil.to_dict(e.data.get("items")))
			&"pinged":
				pinged.emit(e.player_id, _vec2i(e.data.get("tile")))
			&"player_joined":
				player_joined.emit(e.player_id, str(e.data.get("name", "")))
				players_changed.emit()
			&"player_left":
				player_left.emit(e.player_id, str(e.data.get("name", "")))
				players_changed.emit()
			&"player_renamed":
				players_changed.emit()
			&"sleeping_changed":
				sleeping_changed.emit(SerialUtil.to_int(e.data.get("sleeping"), 0),
						SerialUtil.to_int(e.data.get("needed"), 0))


static func _vec2i(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	return Vector2i.ZERO


static func _vec2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	return Vector2.ZERO
