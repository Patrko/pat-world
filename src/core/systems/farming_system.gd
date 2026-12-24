class_name FarmingSystem
extends System
## Crop growth and soil drying (SPEC 4.8), once per in-game day.
##
## The day start is detected from the clock: when ClockState.day is past
## WorldState.farm_day (the last day processed), every day since is processed in
## order and farm_day catches up. A world that has never been processed (farm_day -1,
## or a farm_day after the clock's day) starts counting from the current day without
## processing.
##
## Processing one day, tiles row by row:
## 1. every watered crop below its final stage gains a day of progress (sometimes two near a
##    scarecrow: Farming.growth_days), and moves to
##    the next stage when the progress reaches its days_per_stage (`crop_grew`
##    {tile, crop_id, stage}, global); unwatered crops do not grow;
## 2. every crop becomes unwatered and every Terrain.TILLED_WET tile TILLED_DRY;
## 3. tilled soil without a crop counts an idle day (WorldState.tilled_idle_days); after
##    Farming.TILLED_REVERT_DAYS it reverts to its generated terrain (the override is
##    removed; `soil_reverted` {tile}, global). Soil with a crop has no count.


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var today: int = state.clock.day
	if world.farm_day < 0 or world.farm_day > today:
		world.farm_day = today
		return events
	if world.farm_day == today:
		return events
	var days: int = today - world.farm_day
	world.farm_day = today
	# After the first day nothing is watered, so only idle counts change, and after
	# TILLED_REVERT_DAYS days every idle tile has reverted: more days change nothing.
	for i: int in mini(days, Farming.TILLED_REVERT_DAYS):
		events.append_array(process_day(state))
	return events


## Processes one day start (steps 1-3 of the class comment) and returns its events.
static func process_day(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	for tile: Vector2i in _sorted(world.crops.keys()):
		var entry: Dictionary = world.crops[tile]
		var crop_id: StringName = SerialUtil.to_string_name(entry.get("crop_id"))
		var stage: int = SerialUtil.to_int(entry.get("stage"), 0)
		var progress: int = SerialUtil.to_int(entry.get("progress_days"), 0)
		var def: CropDef = ContentDB.crop(crop_id)
		if def != null and SerialUtil.to_bool(entry.get("watered"), false) and stage < def.final_stage():
			for i: int in Farming.growth_days(state, tile):
				if stage >= def.final_stage():
					break
				progress += 1
				if progress >= def.days_per_stage:
					stage += 1
					progress = 0
					events.append(GameEvent.new(&"crop_grew", {"tile": tile, "crop_id": crop_id, "stage": stage}))
		world.crops[tile] = WorldState.make_crop_entry(crop_id, stage, progress, false)
	for tile: Vector2i in _sorted(world.tile_overrides.keys()):
		if world.tile_overrides[tile] == Terrain.TILLED_WET:
			world.tile_overrides[tile] = Terrain.TILLED_DRY
	for tile: Vector2i in _sorted(world.tilled_idle_days.keys()):
		if not world.is_tilled(tile):
			world.tilled_idle_days.erase(tile)
	for tile: Vector2i in _sorted(world.tile_overrides.keys()):
		if not Terrain.is_tilled(world.tile_overrides[tile]):
			continue
		if world.crops.has(tile):
			world.tilled_idle_days.erase(tile)
			continue
		var idle: int = world.tilled_idle_days.get(tile, 0) + 1
		if idle >= Farming.TILLED_REVERT_DAYS:
			world.tile_overrides.erase(tile)
			world.tilled_idle_days.erase(tile)
			events.append(GameEvent.new(&"soil_reverted", {"tile": tile}))
		else:
			world.tilled_idle_days[tile] = idle
	return events


static func _sorted(keys: Array) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	tiles.assign(keys)
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return tiles
