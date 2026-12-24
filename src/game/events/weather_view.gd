class_name WeatherView
extends RefCounted
## The weather at the player's place (SPEC 11.7): what Weather.at() says there decides, so
## every player of a co-op world sees his own. WeatherFade has the strengths, SkyCanvas holds
## what is in the air (rain, snow, ash, fog), the splashes and puddles lie on the ground. In
## clear weather every part is hidden and nothing is worked out. View only.

var fade: WeatherFade = WeatherFade.new()
var sky: SkyCanvas = null
var splashes: SplashLayer = null
var puddles: PuddlesView = null
var fog: FogLayer = null
## FallLook id -> layer, made when it first falls.
var falls: Dictionary[StringName, FallLayer] = {}
## Tint of what falls (it is unshaded): lighter than the night around it.
var shine: Color = Color.WHITE
## Weather.at() is asked once per tick.
var now: StringName = Weather.CLEAR
var _tick: int = -1


## `world_canvas`: a node of the world (not moved); the ground parts go into `ground` before
## its child `before`.
func setup(world_canvas: Node, ground: Node, before: Node) -> void:
	sky = SkyCanvas.new()
	world_canvas.add_child(sky)
	fog = FogLayer.new()
	sky.add_child(fog)
	puddles = PuddlesView.new()
	splashes = SplashLayer.new()
	for node: Node2D in [puddles, splashes]:
		ground.add_child(node)
		ground.move_child(node, before.get_index())


## One frame, after the camera moved: the player's feet at `player_at` (world).
func update(state: GameState, player_at: Vector2, to_screen: Transform2D, screen: Vector2, delta: float) -> void:
	if state.tick != _tick:
		_tick = state.tick
		now = Weather.at(state, player_at)
	fade.advance(now, delta)
	var moved: Vector2 = sky.fit(to_screen, screen)
	sky.visible = not fade.is_clear()
	if not sky.visible:
		splashes.visible = false
		puddles.visible = false
		return
	sky.mask.update(state, WorldMap.world_to_tile(Interaction.feet_center(player_at)), delta)
	for id: StringName in FallLook.IDS:
		var density: float = FallLook.density(id, fade)
		if density <= 0.0 and not falls.has(id):
			continue
		if not falls.has(id):
			falls[id] = FallLayer.new(id)
			sky.add_child(falls[id])
		falls[id].modulate = shine
		falls[id].update(density, sky, moved, delta)
	fog.update(fade.weight(Weather.FOG), sky, player_at - Vector2(0, 8), moved, delta)
	splashes.update(FallLook.density(FallLook.RAIN, fade), sky, delta)
	puddles.update(state, fade.wetness, sky.world_rect(), delta)


## The state is another object: shows its weather at once.
func resync() -> void:
	_tick = -1
	fade.forget()
	sky.mask.forget()
