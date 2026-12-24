class_name EventSounds
extends RefCounted
## The sounds of version 2.0 (SPEC 11.3 to 11.8) for an AudioDirector, which owns it, passes
## it every GameEvent (on_event()) and calls update() every frame. EventRules says which
## sound; this knows from where, for whom and when. View only: reads the state, never
## changes it.
##
## Besides events it watches the state, so what goes on when a world is loaded or a friend
## joins in the middle sounds right at once: bombs and boomerangs in the air, whirling
## players, the dragon's wings, lava and sulfur vents nearby, animals that call now and then,
## a special enemy coming near, the heat.

## The loop slots of EffectPlayer used here (0 and 1 are the campfires).
const LOOP_LAVA: int = 2
const LOOP_VENT: int = 3
const LOOP_BOOMERANG: int = 4
const LOOP_FUSE: int = 5
const LOOP_WHIRL: int = 6

## The state is looked over this often (seconds).
const LOOK_EVERY: float = 0.2
## Lava and vents are searched this far around the player (tiles).
const SPOT_TILES: int = 9
## A call of an animal in earshot: pause in seconds, distance, volume.
const CALL_PAUSE: Vector2 = Vector2(9.0, 22.0)
const CALL_RANGE_PX: float = 176.0
const CALL_GAIN: float = 0.45
const BABY_PITCH: float = 1.45
const ELITE_RANGE_PX: float = 152.0
const ELITE_REST: float = 8.0
const HEAT_REST: float = 40.0
const THUNDER_RANGE_PX: float = 1100.0
## Closer than this the lightning cracks, farther away it only rolls.
const THUNDER_NEAR_PX: float = 176.0
const BLAST_RANGE_PX: float = 480.0
const ALARM_RANGE_PX: float = 640.0
const DRAGON_RANGE_PX: float = 560.0
const WING_SECONDS: float = 0.62
const FALL_SECONDS: float = 1.0
## Friends hear a ping however far away it is.
const PING_LEAST_GAIN: float = 0.55
const TICK_SECONDS: float = 0.05

var _audio: AudioDirector = null
## Sounds that come a little later: [seconds left, effect, position or INF, gain, pitch, range].
var _later: Array[Array] = []
var _look: float = 0.0
var _call: float = CALL_PAUSE.x
var _wing: float = 0.0
var _elite_rest: float = 0.0
var _heat_rest: float = 0.0
var _hot: bool = false
var _told: Dictionary[int, bool] = {}
## Where the enemies near the player were at the last look: one that vanished is only here.
var _last_seen: Dictionary[int, Vector2] = {}
## Entity id of the thing a loop follows, 0 = none.
var _boomerang: int = 0
var _bomb: int = 0
var _bomb_flies: bool = false
var _whirler: int = 0
var _dragon: int = 0
var _spot_tile: Vector2i = Vector2i(-9999, -9999)
var _lava: Vector2 = Vector2.INF
var _vent: Vector2 = Vector2.INF
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(audio: AudioDirector) -> void:
	_audio = audio
	_rng.randomize()


## Another world: nothing of the old one goes on.
func reset() -> void:
	_later.clear()
	_told.clear()
	_last_seen.clear()
	_look = 0.0
	_call = CALL_PAUSE.x
	_hot = false
	_heat_rest = 0.0
	_elite_rest = 0.0
	_boomerang = 0
	_bomb = 0
	_whirler = 0
	_dragon = 0
	_spot_tile = Vector2i(-9999, -9999)
	_lava = Vector2.INF
	_vent = Vector2.INF


# --- Events ---

func on_event(e: GameEvent) -> void:
	if EventRules.PRIVATE.has(e.type):
		_private(EventRules.PRIVATE[e.type], e.player_id)
	elif EventRules.DONE_AT_TILE.has(e.type):
		_audio._on_tile(EventRules.DONE_AT_TILE[e.type], e.player_id, _tile(e))
	elif EventRules.AT_TILE.has(e.type):
		_audio.effects_at(EventRules.AT_TILE[e.type], WorldState.tile_center(_tile(e)), 1.0, 1.0,
				ALARM_RANGE_PX if e.type == &"alarm_rang" else SpatialRules.RANGE_PX)
	elif EventRules.AT_POSITION.has(e.type):
		_audio._at(EventRules.AT_POSITION[e.type], _position(e))
	elif EventRules.AT_ENTITY.has(e.type):
		_at_entity(EventRules.AT_ENTITY[e.type], _id(e))
	elif EventRules.FOR_ALL.has(e.type):
		_audio._mine(EventRules.FOR_ALL[e.type])
	elif EventRules.SPECIAL.has(e.type):
		_special(e)
	if e.type == &"fishing_started":
		_after(0.34, SoundBank.FISH_PLOP, WorldState.tile_center(_tile(e)))
	elif e.type == &"animal_petted":
		_speak(_id(e), false, 1.0, 0.45)


func _special(e: GameEvent) -> void:
	match e.type:
		&"attack_swung":
			_audio._by_player(EventRules.swing_effect(SerialUtil.to_string_name(e.data.get("style")),
					SerialUtil.to_bool(e.data.get("ranged"), false)), e.player_id)
		&"projectile_spawned":
			_on_projectile(e)
		&"projectile_removed":
			if e.data.get("reason") == "caught":
				_audio._at(SoundBank.BOOMERANG_CATCH, _position(e))
		&"charges_changed":
			var staff: ItemDef = ContentDB.item(SerialUtil.to_string_name(e.data.get("item")))
			# The shot that took a new crystal.
			if _audio._is_me(e.player_id) and staff != null and _int(e, "loaded") == staff.charge_shots - 1:
				_after(0.18, SoundBank.STAFF_RELOAD, Vector2.INF)
		&"grapple_used":
			_after(0.1, SoundBank.GRAPPLE_PULL, _position(e, "to"))
		&"shadow_stepped":
			_audio._of_player(SoundBank.SHADOW_STEP, e.player_id, _position(e))
		&"skill_marked":
			_fall(_position(e), _int(e, "ticks"), 1.0)
		&"explosion":
			_audio.effects_at(EventRules.blast_effect(SerialUtil.to_string_name(e.data.get("source"))), _position(e), 1.0, 1.0,
					BLAST_RANGE_PX)
		&"danger_area":
			_on_danger(e)
		&"strike_landed":
			if e.data.get("kind") == Strikes.LIGHTNING:
				_thunder(_position(e))
		&"turret_fired":
			_audio._at(SoundBank.CANNON if e.data.get("id") == &"cannon" else SoundBank.BALLISTA, WorldState.tile_center(_tile(e)))
		&"structure_damaged":
			if _int(e, "hp_left") > 0:
				_audio._at(EventRules.damage_effect(_structure(e)), WorldState.tile_center(_tile(e)))
		&"structure_destroyed":
			_audio._at(EventRules.break_effect(_structure(e)), WorldState.tile_center(_tile(e)))
		&"player_teleported":
			_audio._of_player(SoundBank.TELEPORT, e.player_id, _position(e))
			if not _audio._is_me(e.player_id):
				_audio._at(SoundBank.TELEPORT, _position(e, "from"))
		&"effect_started":
			_on_status(e)
		&"egg_warm":
			if SerialUtil.to_bool(e.data.get("warm"), false):
				_audio._at(SoundBank.ANIMAL_HEARTS, WorldState.tile_center(_tile(e)), 0.5, 0.75)
		&"fishing_ended":
			if e.data.get("reason") == "pulled_in":
				_audio._by_player(SoundBank.FISH_REEL, e.player_id)
		&"kill_streak":
			if _audio._is_me(e.player_id):
				_audio._mine(SoundBank.STREAK, 1.0, EventRules.streak_pitch(_int(e, "kills")))
		&"kill_streak_ended":
			if _int(e, "kills") >= 3:
				_private(SoundBank.STREAK_END, e.player_id)
		&"blood_moon_wave":
			var side: Vector2 = _position(e, "direction")
			_audio.effects_from(SoundBank.HORN, side.x * SpatialRules.MAX_PAN)
		_:
			_creature_event(e)
			_people_event(e)


func _creature_event(e: GameEvent) -> void:
	match e.type:
		&"animal_hit":
			if not EventRules.is_lasting(e): # burning hurts twice a second, that is no blow
				_at_entity(SoundBank.HIT, _id(e))
				_speak(_id(e), true)
		&"animal_killed":
			_audio._at(SoundBank.animal_voice(SerialUtil.to_string_name(e.data.get("def_id")), true), _position(e), 0.9, 0.85)
		&"animal_collected":
			_at_entity(EventRules.collect_effect(SerialUtil.to_string_name(e.data.get("item"))), _id(e))
			_speak(_id(e), false, 0.7, 0.5)
		&"animal_looked":
			if _audio._is_me(e.player_id):
				_speak(_id(e), false)
		&"pet_following":
			_audio._by_player(SoundBank.PET_CALL, e.player_id)
			_speak(_id(e), false, 1.0, 0.45)
		&"pet_attacked", &"pet_got_up":
			_speak(_id(e), false, 0.8)
		&"pet_hit":
			_speak(_id(e), true, 0.8)
		&"pet_fell":
			_speak(_id(e), true, 1.0, 0.1, 0.8)
		&"mounted":
			_audio._by_player(SoundBank.MOUNT, e.player_id)
			_speak(_id(e), false, 0.8, 0.4)
		&"dismounted":
			_audio._by_player(SoundBank.DISMOUNT, e.player_id)
			if e.data.get("reason") == "thrown":
				_speak(_id(e), true)
		&"enemy_despawned":
			var at: Vector2 = _last_seen.get(_id(e), Vector2.INF)
			if at.is_finite() and e.data.get("reason") == BloodMoon.DESPAWN_SMOKE:
				_audio._at(SoundBank.SMOKE, at)
			elif at.is_finite() and e.data.get("reason") == Elites.DESPAWN_ESCAPED:
				_audio._at(SoundBank.GOLDEN_AWAY, at)
		&"enemy_windup":
			var winder: EntityState = _audio._entity(_id(e))
			if winder != null and winder.def_id == EventRules.DRAGON:
				_audio._at(SoundBank.DRAGON_GROWL, winder.position, 1.0, 0.85 if e.data.get("attack_id") == DragonSystem.BREATH else 1.0)
		&"enemy_state_changed":
			if e.data.get("state") == DragonSystem.STATE_TAKEOFF:
				_at_entity(SoundBank.DRAGON_TAKEOFF, _id(e))


func _people_event(e: GameEvent) -> void:
	match e.type:
		&"npc_bark":
			if _audio._is_me(e.player_id):
				_at_entity(SoundBank.BUBBLE, _int(e, "npc"))
		&"gift_given":
			_private(EventRules.gift_effect(SerialUtil.to_string_name(e.data.get("taste"))), e.player_id)
		&"friendship_changed":
			if _audio._is_me(e.player_id) and _int(e, "hearts") > _int(e, "hearts_before"):
				_after(0.7, SoundBank.HEART_GAINED, Vector2.INF)
		&"pinged":
			if _audio._is_me(e.player_id):
				_audio._mine(SoundBank.PING)
			else:
				var away: Vector2 = WorldState.tile_center(_tile(e)) - _audio.effects.listener
				_audio.effects_from(SoundBank.PING, SpatialRules.pan(away), maxf(SpatialRules.gain(away), PING_LEAST_GAIN))
		&"player_joined":
			if not _audio._is_me(e.player_id):
				_audio._mine(SoundBank.FRIEND_JOINED)
		&"player_left":
			if not _audio._is_me(e.player_id):
				_audio._mine(SoundBank.FRIEND_LEFT)


func _on_projectile(e: GameEvent) -> void:
	var style: StringName = SerialUtil.to_string_name(e.data.get("style"))
	if style == ItemDef.STYLE_STAR:
		_audio._at(SoundBank.STAR_SHOT, _position(e))
	elif style == ItemDef.STYLE_BOMB:
		_bomb = _id(e)
		_bomb_flies = true
	elif style == ItemDef.STYLE_BOOMERANG:
		_boomerang = _id(e)
	if e.data.get("team") != ProjectileSystem.TEAM_PLAYER: # a player's shot sounded with its swing
		_audio._at(EventRules.shot_effect(SerialUtil.to_string_name(e.data.get("def_id"))), _position(e))


## A marked circle: something lands there in `ticks`.
func _on_danger(e: GameEvent) -> void:
	var attack: StringName = SerialUtil.to_string_name(e.data.get("attack_id"))
	var at: Vector2 = _position(e)
	if attack == DragonSystem.FIREBALL:
		_fall(at, _int(e, "ticks"), 1.25, 0.6)
	elif _id(e) == 0 and Strikes.KINDS.has(attack):
		_audio._at(SoundBank.STRIKE_WARNING, at)
		if attack == Strikes.METEOR:
			_fall(at, _int(e, "ticks"), 1.0)


## The whistle of something falling, started so that it ends when it lands.
func _fall(at: Vector2, ticks: int, pitch: float, gain: float = 1.0) -> void:
	_after(maxf(float(ticks) * TICK_SECONDS - FALL_SECONDS / pitch, 0.0), SoundBank.METEOR_FALL, at, gain, pitch)


func _thunder(at: Vector2) -> void:
	var distance: float = at.distance_to(_audio.effects.listener)
	_after(EventRules.thunder_delay(distance), SoundBank.THUNDER_NEAR if distance < THUNDER_NEAR_PX else SoundBank.THUNDER_FAR,
			at, 1.0, 1.0, THUNDER_RANGE_PX)


func _on_status(e: GameEvent) -> void:
	var effect: StringName = EventRules.status_effect(SerialUtil.to_string_name(e.data.get("effect")))
	if effect.is_empty():
		return
	if _id(e) != 0:
		_at_entity(effect, _id(e), 0.7)
	elif e.player_id != 0:
		_audio._by_player(effect, e.player_id)


# --- Every frame ---

func update(state: GameState, feet: Vector2, delta: float) -> void:
	for i: int in range(_later.size() - 1, -1, -1):
		var entry: Array = _later[i]
		entry[0] = float(entry[0]) - delta
		if float(entry[0]) <= 0.0:
			_later.remove_at(i)
			_play_later(entry)
	_elite_rest -= delta
	_heat_rest -= delta
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_look_around(state, feet)
		_update_heat(state)
		_update_spots(state, feet)
	_follow(state, delta)
	_call -= delta
	if _call <= 0.0:
		_call = _rng.randf_range(CALL_PAUSE.x, CALL_PAUSE.y)
		_call_out(state, feet)


func _play_later(entry: Array) -> void:
	var at: Vector2 = entry[2]
	if at.is_finite():
		_audio.effects_at(entry[1], at, entry[3], entry[4], entry[5])
	else:
		_audio._mine(entry[1], entry[3], entry[4])


## One look over the entities: the things loops follow, and special enemies that came near.
func _look_around(state: GameState, feet: Vector2) -> void:
	_last_seen.clear()
	_dragon = 0
	for id: int in state.entities:
		var e: EntityState = state.entities[id]
		if e.kind == EntityState.KIND_PROJECTILE:
			# Also those that were in the air when the world was loaded.
			if ThrownWeapons.is_thrown(e):
				var style: StringName = ThrownWeapons.style_of(e)
				if style == ItemDef.STYLE_BOMB and not state.entities.has(_bomb):
					_bomb = id
				elif style == ItemDef.STYLE_BOOMERANG and not state.entities.has(_boomerang):
					_boomerang = id
			continue
		if e.kind != EntityState.KIND_ENEMY:
			continue
		var distance: float = e.position.distance_to(feet)
		if distance < SpatialRules.RANGE_PX:
			_last_seen[id] = e.position
		if e.def_id == EventRules.DRAGON:
			_dragon = id
		if distance < ELITE_RANGE_PX and Elites.is_elite(e) and not _told.has(id):
			_told[id] = true
			if _elite_rest <= 0.0:
				_elite_rest = ELITE_REST
				_audio._at(SoundBank.ELITE_NEAR, e.position)
	for id: int in _told.keys():
		if not state.entities.has(id):
			_told.erase(id)
	_whirler = 0
	var nearest: float = SpatialRules.RANGE_PX
	for id: int in state.players:
		var player: PlayerState = state.players[id]
		if not player.skill_ticks.is_empty() and SkillSystem.is_whirling(player) and player.position.distance_to(feet) < nearest:
			nearest = player.position.distance_to(feet)
			_whirler = id


func _update_heat(state: GameState) -> void:
	var hot: bool = Heat.is_hot(state, _audio.player_id)
	if hot and not _hot and _heat_rest <= 0.0:
		_heat_rest = HEAT_REST
		_audio._mine(SoundBank.HEAT_WARNING)
	_hot = hot


## The nearest lava and the nearest living sulfur vent, searched again on every new tile.
func _update_spots(state: GameState, feet: Vector2) -> void:
	var here: Vector2i = WorldMap.world_to_tile(feet)
	if here == _spot_tile:
		return
	_spot_tile = here
	_lava = Vector2.INF
	_vent = Vector2.INF
	for y: int in range(-SPOT_TILES, SPOT_TILES + 1):
		for x: int in range(-SPOT_TILES, SPOT_TILES + 1):
			var tile: Vector2i = here + Vector2i(x, y)
			var at: Vector2 = WorldState.tile_center(tile)
			var distance: float = at.distance_squared_to(feet)
			if state.world.map.terrain_at(tile) == Terrain.LAVA and distance < _lava.distance_squared_to(feet):
				_lava = at
			if state.world.map.node_at(tile) == NodeTypes.SULFUR_VENT and distance < _vent.distance_squared_to(feet):
				_vent = at


func _follow(state: GameState, delta: float) -> void:
	var effects: EffectPlayer = _audio.effects
	effects.set_loop(LOOP_LAVA, SoundBank.LAVA, _lava)
	effects.set_loop(LOOP_VENT, SoundBank.VENT, _vent)
	effects.set_loop(LOOP_BOOMERANG, SoundBank.BOOMERANG, _entity_at(state, _boomerang))
	var bomb: EntityState = state.entities.get(_bomb, null)
	if _bomb_flies and (bomb == null or bomb.velocity.is_zero_approx()):
		_bomb_flies = false
		if bomb != null:
			_audio._at(SoundBank.BOMB_LAND, bomb.position)
	effects.set_loop(LOOP_FUSE, SoundBank.BOMB_FUSE, _entity_at(state, _bomb))
	var whirler: PlayerState = state.players.get(_whirler, null)
	var whirls: bool = whirler != null and SkillSystem.is_whirling(whirler)
	effects.set_loop(LOOP_WHIRL, SoundBank.WHIRLWIND, whirler.position if whirls else Vector2.INF)
	var dragon: EntityState = state.entities.get(_dragon, null)
	if dragon == null or not DragonSystem.is_airborne(dragon):
		_wing = 0.0
		return
	_wing -= delta
	if _wing <= 0.0:
		_wing = WING_SECONDS
		_audio.effects_at(SoundBank.DRAGON_WING, dragon.position, 1.0, 1.0, DRAGON_RANGE_PX)


## Now and then one animal in earshot says something.
func _call_out(state: GameState, feet: Vector2) -> void:
	var near: Array[int] = []
	for animal: EntityState in Animals.all(state):
		if animal.position.distance_to(feet) < CALL_RANGE_PX and not Pets.is_down(animal):
			near.append(animal.id)
	if not near.is_empty():
		_speak(near[_rng.randi_range(0, near.size() - 1)], false, CALL_GAIN)


# --- Helpers ---

func _private(effect: StringName, id: int) -> void:
	if _audio._is_me(id):
		_audio._mine(effect)


func _at_entity(effect: StringName, id: int, gain: float = 1.0) -> void:
	var entity: EntityState = _audio._entity(id)
	if entity != null:
		_audio._at(effect, entity.position, gain)


## Animal `id` calls (hurt or calm), `wait` seconds from now. Its place is taken now.
func _speak(id: int, hurt: bool, gain: float = 1.0, wait: float = 0.0, pitch: float = 1.0) -> void:
	var animal: EntityState = _audio._entity(id)
	if animal == null:
		return
	var voice: StringName = SoundBank.animal_voice(animal.def_id, hurt)
	if voice.is_empty():
		return
	var rate: float = pitch * (BABY_PITCH if Animals.is_baby(animal) else 1.0)
	if wait > 0.0:
		_after(wait, voice, animal.position, gain, rate)
	else:
		_audio._at(voice, animal.position, gain, rate)


func _after(seconds: float, effect: StringName, at: Vector2, gain: float = 1.0, pitch: float = 1.0,
		range_px: float = SpatialRules.RANGE_PX) -> void:
	_later.append([seconds, effect, at, gain, pitch, range_px])


static func _entity_at(state: GameState, id: int) -> Vector2:
	var entity: EntityState = state.entities.get(id, null)
	return entity.position if entity != null else Vector2.INF


static func _structure(e: GameEvent) -> StructureDef:
	return ContentDB.structure(SerialUtil.to_string_name(e.data.get("id")))


static func _id(e: GameEvent) -> int:
	return _int(e, "entity_id")


static func _int(e: GameEvent, key: String) -> int:
	return SerialUtil.to_int(e.data.get(key), 0)


static func _tile(e: GameEvent) -> Vector2i:
	return e.data.get("tile", Vector2i.ZERO)


static func _position(e: GameEvent, key: String = "position") -> Vector2:
	return e.data.get(key, Vector2.ZERO)
