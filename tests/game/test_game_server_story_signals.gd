extends TestCase
## GameServer typed signals for the task 18 events (NPCs, trader, dialogue, trade, quests).

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")

var _server: Node
var _got: Array = []


func before_each() -> void:
	_server = GameServerScript.new()
	_got = []
	for signal_name: String in ["npc_found", "trader_arrived", "trader_left", "dialogue_opened", "dialogue_node",
			"dialogue_closed", "shop_opened", "traded", "quest_started", "quest_progress", "quest_ready",
			"quest_completed", "quest_tracked"]:
		var record: Callable = func(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null,
				e: Variant = null, g: Variant = null) -> void:
			var args: Array = [signal_name]
			for value: Variant in [a, b, c, d, e, g]:
				if value != null:
					args.append(value)
			_got.append(args)
		_server.connect(signal_name, record)


func after_each() -> void:
	_server.free()


func test_story_signals() -> void:
	var events: Array[GameEvent] = [
		GameEvent.new(&"npc_found", {"npc_id": &"smith", "entity_id": 4, "position": Vector2(1, 2),
				"home_tile": Vector2i(31, 9)}, 1),
		GameEvent.new(&"trader_arrived", {"entity_id": 9, "position": Vector2(3, 4), "tile": Vector2i(5, 6)}),
		GameEvent.new(&"trader_left", {"entity_id": 9}),
		GameEvent.new(&"dialogue_opened", {"npc": 4, "npc_id": &"smith", "node": &"greet"}, 1),
		GameEvent.new(&"dialogue_node", {"npc": 4, "npc_id": &"smith", "node": &"ore_offer"}, 1),
		GameEvent.new(&"dialogue_closed", {"npc": 4}, 1),
		GameEvent.new(&"shop_opened", {"npc": 4, "shop": &"smith"}, 1),
		GameEvent.new(&"traded", {"npc": 4, "shop": &"smith", "item": &"coal", "count": 2, "buy": true, "price": 6}, 1),
		GameEvent.new(&"quest_started", {"quest": &"smith_ore"}, 1),
		GameEvent.new(&"quest_progress", {"quest": &"smith_ore", "objective": 0, "value": 3, "count": 10}, 1),
		GameEvent.new(&"quest_ready", {"quest": &"smith_ore"}, 1),
		GameEvent.new(&"quest_completed", {"quest": &"smith_ore", "xp": 60, "items": {&"coin": 15},
				"recipes": [&"iron_shield"]}, 1),
		GameEvent.new(&"quest_tracked", {"quest": &""}, 1),
	]
	_server.call("_dispatch", events)
	assert_eq(_got, [
		["npc_found", 1, &"smith", 4, Vector2i(31, 9)],
		["trader_arrived", 9, Vector2i(5, 6)],
		["trader_left", 9],
		["dialogue_opened", 1, 4, &"smith", &"greet"],
		["dialogue_node", 1, 4, &"smith", &"ore_offer"],
		["dialogue_closed", 1, 4],
		["shop_opened", 1, 4, &"smith"],
		["traded", 1, 4, &"coal", 2, true, 6],
		["quest_started", 1, &"smith_ore"],
		["quest_progress", 1, &"smith_ore", 0, 3, 10],
		["quest_ready", 1, &"smith_ore"],
		["quest_completed", 1, &"smith_ore", 60, {&"coin": 15}, [&"iron_shield"]],
		["quest_tracked", 1, &""],
	])
