class_name EventViews
extends Node
## Shows the world events (SPEC 11.7) in the game scene: the weather at the player's place
## (WeatherView), the red light and the words of a blood moon (MoonLook, EventHud), shooting
## stars (ShootingStars), lightning and meteors (StrikesFx), elite enemies (ElitesView), the kill streak (StreakView) and the
## smoke of doused campfires (FireSmoke). main.gd makes one, calls setup() and, after a co-op
## resync, resync(). It runs after the camera and the HUD (PRIORITY). View only: everything
## that lasts is read from the state each frame, events only add what lasts a moment, so a
## world loaded in the middle of something looks right at once.

const PRIORITY: int = 11
## The chest after a blood moon glints this many times, this far apart.
const CHEST_SPARKLES: int = 5
const CHEST_SECONDS: float = 0.35
const CHEST_FX: StringName = &"pickup_sparkle"
const CHEST_SPOTS: Array[Vector2] = [Vector2(0, -5), Vector2(-6, 2), Vector2(6, 0), Vector2(-4, -7), Vector2(5, -7)]

## How far things that shine a little are lifted out of the dark.
const SHINE: float = 0.45

var weather: WeatherView = WeatherView.new()
var moon: MoonLook = MoonLook.new()
var elites: ElitesView = ElitesView.new()
var stars: ShootingStars = ShootingStars.new()
var smoke: FireSmoke = FireSmoke.new()
var strikes: StrikesFx = StrikesFx.new()
var event_hud: EventHud = EventHud.new()

var world_view: WorldView = null
var player_view: PlayerView = null
var night_tint: NightTint = null
var feedback: WorldFeedback = null
var _chest_tile: Vector2i = Vector2i.ZERO
var _chest_left: int = 0
var _chest_wait: float = 0.0


func _init() -> void:
	name = "EventViews"
	process_priority = PRIORITY


func setup(p_world_view: WorldView, p_player_view: PlayerView, combat: CombatViews, hud: Hud, tint: NightTint,
		p_weapon_fx: WeaponFx) -> void:
	world_view = p_world_view
	player_view = p_player_view
	night_tint = tint
	night_tint.moon = moon
	feedback = p_weapon_fx.feedback
	strikes.setup(p_weapon_fx)
	var entities: Node2D = world_view.entities_root
	weather.setup(world_view, world_view, entities)
	elites.setup(combat.enemies, combat.numbers, entities, world_view, entities)
	weather.sky.add_child(stars)
	smoke.z_index = 1
	world_view.add_child(smoke)
	event_hud.hud = hud
	add_child(event_hud)


func _ready() -> void:
	GameServer.event.connect(_on_event)


func _exit_tree() -> void:
	if GameServer.event.is_connected(_on_event):
		GameServer.event.disconnect(_on_event)


func _process(delta: float) -> void:
	update(GameServer.state, get_viewport().get_canvas_transform(), get_viewport().get_visible_rect().size,
			0.0 if GameServer.paused else delta)


## One frame of `state`, seen through the camera `to_screen` on a screen of `screen` px.
func update(state: GameState, to_screen: Transform2D, screen: Vector2, delta: float) -> void:
	if state == null or world_view == null:
		return
	var fraction: float = GameServer.tick_fraction()
	var darkness: float = LightLayer.darkness_at(float(state.clock.tick_in_day) + fraction)
	weather.update(state, player_view.position, to_screen, screen, delta)
	var view: Rect2 = weather.sky.world_rect()
	stars.update(ShootingStars.is_night_of(state) and darkness > 0.5, weather.sky.area(), delta)
	weather.sky.visible = weather.sky.visible or stars.visible
	moon.advance(state, fraction, delta)
	strikes.update(state, delta)
	night_tint.flash = strikes.flash
	night_tint.weather_tint = moon.calm(weather.fade.tint(darkness))
	# Rain, smoke and the rings of elites keep part of their own colour in the dark.
	var shine: Color = night_tint.color.lerp(Color.WHITE, SHINE)
	weather.shine = shine
	elites.shine = shine
	smoke.modulate = shine
	elites.update(state, view, delta)
	smoke.update(state.world, view, delta)
	_shine(delta)
	event_hud.update(state, GameServer.local_player_id, Vector2i(screen), fraction, delta)
	if elites.has_names():
		var taken: Array[Rect2i] = []
		if event_hud.hud != null:
			taken = event_hud.hud.covered_rects()
		elites.place_names(player_view.position, to_screen, screen, taken, delta)


## GameServer.state is another object now (co-op resync).
func resync() -> void:
	weather.resync()
	moon.forget()
	elites.resync()
	smoke.forget()
	strikes.resync()
	event_hud.resync()


func _on_event(e: GameEvent) -> void:
	var state: GameState = GameServer.state
	if state == null or world_view == null:
		return
	event_hud.notices.on_event(e, GameServer.local_player_id)
	elites.on_event(e, state)
	strikes.on_event(e)
	var tile: Variant = e.data.get("tile")
	if not tile is Vector2i:
		return
	match e.type:
		&"campfire_out":
			if weather.sky.world_rect().has_point(WorldState.tile_center(tile)):
				smoke.hiss(tile)
		&"campfire_lit":
			smoke.forget()
			feedback.sparkles(FeedbackRules.CHIP_EMBER, WorldFeedback.tile_center(tile), 8)
		&"blood_moon_survived":
			if e.player_id == GameServer.local_player_id:
				_chest_tile = tile
				_chest_left = CHEST_SPARKLES
				_chest_wait = 0.0


func _shine(delta: float) -> void:
	if _chest_left <= 0:
		return
	_chest_wait -= delta
	if _chest_wait <= 0.0:
		_chest_wait = CHEST_SECONDS
		_chest_left -= 1
		var center: Vector2 = WorldState.tile_center(_chest_tile)
		FxStrip.spawn(world_view.entities_root, CHEST_FX, center + CHEST_SPOTS[_chest_left % CHEST_SPOTS.size()])
		elites.sprinkle(center, 4)
