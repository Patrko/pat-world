extends "res://tools/art/art_module.gd"
## Humanoid sheets (chars/): player, hermit, smith, farmer, trader, skeleton, goblin.
## Cell 16x24, rows = down, left, right, up (right is the mirrored left row). Columns:
## idle 2, walk 4, then attack 3 + hurt 1 (fighters) or talk 2 (NPCs).
##
## Every frame is composed from parts: legs (rows 19-22), torso (15-18), arms, head
## (8x7 at x 4, y 8, or 12 wide at x 2, y 6 for hats), and per-character overlays.
## Role letters in the templates map to palette colors per character:
##   H h i hair/hood mid, shade, light   S s L skin mid, shade, light   E eye   N ink detail
##   C c k torso mid, shade, light        V v sleeve mid, shade          A a belt / apron
##   P p legs mid, shade   B boots   T t Y hat mid, shade, light   O hat band   W w beard/bone
##   R glint (red)

const CELL: Vector2i = Vector2i(16, 24)
const DOWN: int = 0
const LEFT: int = 1
const RIGHT: int = 2
const UP: int = 3


func build() -> void:
	for spec: Dictionary in _specs():
		_sheet(spec)


# --- Character specs ---------------------------------------------------------------

func _specs() -> Array[Dictionary]:
	return [
		{
			"id": "player", "kind": "fighter", "head": "player",
			"purpose": "player character",
			"colors": {"H": "WOOD", "h": "WOOD_LO", "i": "WOOD_HI", "S": "SKIN", "s": "SKIN_LO", "L": "CREAM", "E": "INK",
				"C": "WATER", "c": "WATER_DEEP", "k": "WATER_HI", "V": "WATER", "v": "WATER_DEEP",
				"A": "UMBER", "a": "INK", "P": "WOOD_LO", "p": "UMBER", "B": "INK", "N": "INK"},
		},
		{
			"id": "hermit", "kind": "npc", "head": "hermit", "legs": "robe", "overlay": ["beard"],
			"purpose": "Hermit NPC (forest cabin, main quest giver)",
			"colors": {"H": "GRASS_LO", "h": "FOREST", "i": "GRASS", "S": "SKIN", "s": "SKIN_LO", "L": "CREAM", "E": "INK",
				"C": "WOOD", "c": "WOOD_LO", "k": "WOOD_HI", "V": "WOOD", "v": "WOOD_LO",
				"A": "GRASS_LO", "a": "FOREST", "P": "WOOD", "p": "WOOD_LO", "B": "UMBER", "W": "CREAM", "w": "PARCHMENT", "N": "INK"},
		},
		{
			"id": "smith", "kind": "npc", "head": "smith", "overlay": ["apron"],
			"purpose": "Smith NPC (camp in the rocky hills)",
			"colors": {"H": "UMBER", "h": "INK", "i": "WOOD_LO", "S": "SKIN_LO", "s": "WOOD_LO", "L": "SKIN", "E": "INK",
				"C": "STONE", "c": "STONE_LO", "k": "STONE_HI", "V": "SKIN_LO", "v": "WOOD_LO",
				"A": "WOOD", "a": "WOOD_LO", "P": "UMBER", "p": "INK", "B": "INK", "W": "UMBER", "w": "INK", "N": "INK"},
		},
		{
			"id": "farmer", "kind": "npc", "head": "farmer", "overlay": ["overalls"],
			"purpose": "Farmer NPC (homestead on the far grassland)",
			"colors": {"H": "WOOD", "h": "WOOD_LO", "i": "WOOD_HI", "S": "SKIN", "s": "SKIN_LO", "L": "CREAM", "E": "INK",
				"C": "RED", "c": "RED_LO", "k": "SKIN", "V": "RED", "v": "RED_LO",
				"A": "WATER_DEEP", "a": "WATER_DEEP", "P": "WATER", "p": "WATER_DEEP", "B": "WOOD_LO",
				"T": "GOLD", "t": "AMBER", "Y": "CREAM", "O": "RED", "N": "INK"},
		},
		{
			"id": "trader", "kind": "npc", "head": "trader", "legs": "robe", "overlay": ["backpack"],
			"purpose": "Wandering Trader NPC (appears near the bed about 1 day in 5)",
			"colors": {"H": "STONE_LO", "h": "INK", "i": "STONE", "S": "SKIN", "s": "SKIN_LO", "L": "CREAM", "E": "INK",
				"C": "PURPLE", "c": "PURPLE_LO", "k": "TAN", "V": "PURPLE", "v": "PURPLE_LO",
				"A": "GOLD", "a": "AMBER", "P": "PURPLE", "p": "PURPLE_LO", "B": "UMBER",
				"T": "PURPLE_LO", "t": "INK", "Y": "PURPLE", "O": "GOLD", "N": "INK"},
		},
		{
			"id": "skeleton", "kind": "fighter", "head": "skeleton", "legs": "bones", "torso": "ribs", "weapon": "sword",
			"purpose": "skeleton enemy (appears at night)",
			"colors": {"S": "PARCHMENT", "s": "TAN", "L": "CREAM", "E": "INK", "R": "RED",
				"C": "PARCHMENT", "c": "TAN", "k": "CREAM", "V": "PARCHMENT", "v": "TAN",
				"A": "TAN", "a": "SAND_LO", "P": "PARCHMENT", "p": "TAN", "B": "PARCHMENT", "W": "PARCHMENT", "w": "TAN", "N": "INK"},
		},
		{
			"id": "goblin", "kind": "fighter", "head": "goblin", "overlay": ["loincloth"], "weapon": "spear",
			"purpose": "goblin enemy (throws spears)",
			"colors": {"S": "OLIVE", "s": "GRASS_LO", "L": "GOLD", "E": "RED", "N": "INK", "W": "CREAM",
				"C": "WOOD_LO", "c": "UMBER", "k": "WOOD", "V": "OLIVE", "v": "GRASS_LO",
				"A": "RED", "a": "RED_LO", "P": "OLIVE", "p": "GRASS_LO", "B": "GRASS_LO"},
		},
	]


# --- Heads (rows top to bottom; [down, side(left), up]) ------------------------------

func _head(id: String, view: int) -> Dictionary:
	var x: int = 4
	var y: int = 8
	var rows: Array[PackedStringArray] = []
	match id:
		"player":
			rows = [
				["..HHHH..", ".HiiHHH.", "HiHHHHHh", "HHSSSSHh", "HSESSESh", ".SSSSSs.", "..sSSs.."],
				["..HHHH..", ".HiiHHH.", "HiHHHHHh", "SSSHHHHh", "SESSHHHh", "SSSSsHh.", ".sSSs..."],
				["..HHHH..", ".HiiHHH.", "HiHHHHHh", "HHHHHHHh", "HHHHHHhh", ".HHHHhh.", "..sSSs.."],
			]
		"hermit":
			rows = [
				["..HHHH..", ".HiiHHh.", "HiHHHHHh", "HhSSSShh", "HSESSESh", "hsWWWWsh", ".hWWWWh."],
				["..HHHH..", ".HiiHHh.", "HiHHHHHh", "SSShHHHh", "SESShHHh", "WWWWhHh.", "WWWwh..."],
				["..HHHH..", ".HiiHHh.", "HiHHHHHh", "HHHHHHHh", "HHHHHHhh", ".HHHHHh.", "..hhhh.."],
			]
		"smith":
			rows = [
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "SWWSSWWs", "SSESSESs", ".WSSSSW.", "..WWWW.."],
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "WWSSSSSs", "SESSSSSs", "WWWSSSs.", ".WWWs..."],
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "SSSSSSSs", "SSSSSSss", ".WSSSsW.", "..ssss.."],
			]
		"farmer":
			x = 2
			y = 7
			rows = [
				["....TTTT....", "...TYYTTt...", "...TOOOOt...", "TTTTTTTTTTTt", "..tHSSSSHt..", "..HSESSESh..", "...SSSSSs...", "....sSSs...."],
				["....TTTT....", "...TYYTTt...", "...TOOOOt...", "TTTTTTTTTTt.", "..SSShHHh...", "..SESShHh...", "..SSSSsh....", "...sSSs....."],
				["....TTTT....", "...TYYTTt...", "...TOOOOt...", "TTTTTTTTTTTt", "..tHHHHHHt..", "..HHHHHHhh..", "...HHHHhh...", "....sSSs...."],
			]
		"trader":
			x = 3
			y = 6
			rows = [
				["...TT.....", "...TTT....", "..TYTTt...", "..TOOOOt..", "TTTTTTTTTt", ".HSSSSSSh.", ".HSESSESh.", "..SSSSSs..", "...sSSs..."],
				["...TT.....", "...TTT....", "..TYTTt...", "..TOOOOt..", "TTTTTTTTt.", ".SSSHHHh..", ".SESSHHh..", ".SSSSsh...", "..sSSs...."],
				["...TT.....", "...TTT....", "..TYTTt...", "..TOOOOt..", "TTTTTTTTTt", ".HHHHHHHh.", ".HHHHHHhh.", "..HHHHhh..", "...sSSs..."],
			]
		"skeleton":
			rows = [
				["..SSSS..", ".SLLSSs.", "SLSSSSSs", "SEESSEEs", "SERSSREs", ".SSNSSs.", "..sSSs.."],
				["..SSSS..", ".SLLSSs.", "SLSSSSSs", "EESSSSSs", "ERSSSSss", "SSNSSSs.", ".sSSs..."],
				["..SSSS..", ".SLLSSs.", "SLSSSSSs", "SSSSSSSs", "SSSSSSss", ".SSSSSs.", "..ssss.."],
			]
		"goblin":
			y = 9
			rows = [
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "SESSSESs", ".SSNNSs.", "..sWWs.."],
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "SESSSSSs", "NSSSSSs.", ".sWss..."],
				["..SSSS..", ".SLSSSs.", "SSSSSSSs", "SSSSSSSs", ".SSSSSs.", "..ssss.."],
			]
	return {"x": x, "y": y, "rows": rows[view]}


## Goblin ears: pointy, outside the head. Pixels relative to the frame for each view.
func _goblin_ears(view: int) -> Array[Vector3i]:
	# z: 0 = skin, 1 = shade
	match view:
		0:
			return [Vector3i(3, 11, 0), Vector3i(2, 10, 0), Vector3i(1, 10, 1), Vector3i(12, 11, 1), Vector3i(13, 10, 1), Vector3i(14, 10, 1)]
		1:
			return [Vector3i(12, 11, 1), Vector3i(13, 10, 1), Vector3i(14, 9, 1)]
	return [Vector3i(3, 11, 0), Vector3i(2, 10, 0), Vector3i(1, 10, 1), Vector3i(12, 11, 1), Vector3i(13, 10, 1), Vector3i(14, 10, 1)]


# --- Poses -------------------------------------------------------------------------

## Pose parameters for a view (0 down, 1 side facing left, 2 up), action and frame.
func _pose(view: int, action: String, f: int) -> Dictionary:
	var p: Dictionary = {
		"dy": 0, "dx": 0, "head_dy": 0, "head_dx": 0, "legs": "stand",
		"arm_l": "rest", "arm_r": "rest", "eyes": "open", "mouth": false, "weapon": "hold",
	}
	match action:
		"idle":
			p["dy"] = f % 2
		"walk":
			if f % 2 == 0:
				p["dy"] = 1
				p["legs"] = "step_a" if f == 0 else "step_b"
				p["arm_l"] = "back" if f == 0 else "fwd"
				p["arm_r"] = "fwd" if f == 0 else "back"
		"attack":
			p["arm_r"] = ["windup", "strike", "recover"][f]
			p["weapon"] = ["windup", "strike", "recover"][f]
			if f == 0:
				p["head_dx"] = 1 if view == 1 else 0
				p["legs"] = "step_b" if view == 1 else "stand"
			elif f == 1:
				p["dy"] = 1
				p["dx"] = -1 if view == 1 else 0
				p["legs"] = "step_a" if view == 1 else "stand"
		"hurt":
			p["dy"] = 1
			p["head_dx"] = 1 if view == 1 else 0
			p["arm_l"] = "flail"
			p["arm_r"] = "flail"
			p["eyes"] = "closed"
			p["weapon"] = "hold"
		"talk":
			p["mouth"] = f == 0
			p["arm_r"] = "gesture" if f == 0 else "rest"
			p["dy"] = 0
	if view == 1:
		# Side view only shows the near arm.
		p["arm_l"] = "hidden"
	return p


## Arm pixels for a view, side and pose: [x, y, role] with role 0 sleeve, 1 shade, 2 hand.
func _arm(view: int, right: bool, pose: String) -> Array[Vector3i]:
	if pose == "hidden":
		return []
	if view == 1:
		match pose:
			"fwd":
				return [Vector3i(7, 15, 0), Vector3i(6, 16, 0), Vector3i(6, 17, 2)]
			"back":
				return [Vector3i(7, 15, 0), Vector3i(8, 16, 1), Vector3i(8, 17, 2)]
			"windup":
				return [Vector3i(8, 15, 0), Vector3i(9, 14, 0), Vector3i(10, 13, 2)]
			"strike":
				return [Vector3i(6, 15, 0), Vector3i(5, 15, 0), Vector3i(4, 15, 2)]
			"recover":
				return [Vector3i(7, 15, 0), Vector3i(6, 16, 0), Vector3i(5, 17, 2)]
			"flail":
				return [Vector3i(8, 15, 0), Vector3i(9, 14, 2)]
			"gesture":
				return [Vector3i(7, 15, 0), Vector3i(6, 16, 0), Vector3i(5, 15, 2)]
		return [Vector3i(7, 15, 0), Vector3i(7, 16, 0), Vector3i(7, 17, 2)]
	var x: int = 11 if right else 4
	var o: int = 1 if right else -1
	var sh: int = 1 if right else 0
	match pose:
		"fwd":
			return [Vector3i(x, 15, sh), Vector3i(x, 16, sh), Vector3i(x, 17, sh), Vector3i(x, 18, 2)]
		"back":
			return [Vector3i(x, 15, sh), Vector3i(x, 16, 2)]
		"windup":
			return [Vector3i(x, 15, sh), Vector3i(x + o, 14, sh), Vector3i(x + o, 13, 2)]
		"strike":
			if view == 2:
				return [Vector3i(x, 15, sh), Vector3i(x, 14, sh), Vector3i(x, 13, 2)]
			return [Vector3i(x, 15, sh), Vector3i(x, 16, sh), Vector3i(x - o, 17, sh), Vector3i(x - o, 18, 2)]
		"recover":
			return [Vector3i(x, 15, sh), Vector3i(x, 16, sh), Vector3i(x + o, 17, 2)]
		"flail":
			return [Vector3i(x, 15, sh), Vector3i(x + o, 14, 2)]
		"gesture":
			return [Vector3i(x, 15, sh), Vector3i(x + o, 15, sh), Vector3i(x + o, 14, 2)]
	return [Vector3i(x, 15, sh), Vector3i(x, 16, sh), Vector3i(x, 17, 2)]


# --- Frame composition -------------------------------------------------------------

func _frame(spec: Dictionary, lg: Dictionary[String, Color], dir: int, action: String, f: int) -> Canvas:
	var view: int = 0 if dir == DOWN else (2 if dir == UP else 1)
	var p: Dictionary = _pose(view, action, f)
	var cv: Canvas = canvas(CELL.x, CELL.y)
	var dy: int = p["dy"]
	var dx: int = p["dx"]
	var overlays: Array = spec.get("overlay", [])
	var legs_style: String = spec.get("legs", "normal")
	var torso_style: String = spec.get("torso", "normal")

	# Back layer: trader's backpack seen from the front or side.
	if overlays.has("backpack") and view != 2:
		_backpack(cv, lg, view, dx, dy, false)
	if view == 2 and spec.get("weapon", "") != "":
		_weapon(cv, lg, spec["weapon"], view, p["weapon"], dx, dy)

	_legs(cv, lg, view, legs_style, p["legs"], f)
	_torso(cv, lg, view, torso_style, dx, dy)
	if overlays.has("apron"):
		_apron(cv, lg, view, dx, dy)
	if overlays.has("overalls"):
		_overalls(cv, lg, view, dx, dy)
	if overlays.has("loincloth"):
		_loincloth(cv, lg, view, dx, dy)
	if view == 2 and overlays.has("backpack"):
		_backpack(cv, lg, view, dx, dy, true)

	# Arms: side view draws the near arm after the head.
	if view != 1:
		_draw_arm(cv, lg, _arm(view, false, p["arm_l"]), dx, dy)
		_draw_arm(cv, lg, _arm(view, true, p["arm_r"]), dx, dy)

	# Head.
	var head: Dictionary = _head(spec["head"], view)
	var hx: int = int(head["x"]) + dx + int(p["head_dx"])
	var hy: int = int(head["y"]) + dy + int(p["head_dy"])
	var head_rows: PackedStringArray = head["rows"]
	if p["eyes"] == "closed":
		head_rows = _close_eyes(head_rows)
	cv.stamp(head_rows, hx, hy, lg)
	if spec["head"] == "goblin":
		for e: Vector3i in _goblin_ears(view):
			cv.px(e.x + dx + int(p["head_dx"]), e.y + dy + int(p["head_dy"]), lg["S" if e.z == 0 else "s"])
	if p["mouth"]:
		_mouth(cv, lg, spec["head"], view, hx, hy)
	if overlays.has("beard"):
		_beard(cv, lg, view, dx, dy)

	if view == 1:
		_draw_arm(cv, lg, _arm(view, true, p["arm_r"]), dx, dy)
	if view != 2 and spec.get("weapon", "") != "":
		_weapon(cv, lg, spec["weapon"], view, p["weapon"], dx, dy)

	cv.outline(c("INK"))
	if dir == RIGHT:
		cv.flip_x()
	return cv


func _draw_arm(cv: Canvas, lg: Dictionary[String, Color], pixels: Array[Vector3i], dx: int, dy: int) -> void:
	for a: Vector3i in pixels:
		var role: String = ["V", "v", "S"][a.z]
		cv.px(a.x + dx, a.y + dy, lg[role])


func _close_eyes(rows: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for r: String in rows:
		# Closed eyes: the eye pixel and its outer neighbour become a dark line.
		out.append(r.replace("SE", "NN").replace("ES", "NN").replace("R", "S"))
	return out


## Open mouth for the talk frame: pixels relative to the head origin, per head and view.
func _mouth(cv: Canvas, lg: Dictionary[String, Color], head: String, view: int, hx: int, hy: int) -> void:
	if view == 2:
		return
	var down: Dictionary[String, Array] = {
		"player": [Vector2i(3, 5), Vector2i(4, 5)], "hermit": [Vector2i(3, 5), Vector2i(4, 5)],
		"smith": [Vector2i(3, 5), Vector2i(4, 5)], "farmer": [Vector2i(5, 6), Vector2i(6, 6)],
		"trader": [Vector2i(4, 7), Vector2i(5, 7)],
	}
	var side: Dictionary[String, Array] = {
		"player": [Vector2i(1, 5)], "hermit": [Vector2i(1, 5)], "smith": [Vector2i(1, 5)],
		"farmer": [Vector2i(3, 6)], "trader": [Vector2i(2, 7)],
	}
	var table: Dictionary[String, Array] = down if view == 0 else side
	if not table.has(head):
		return
	for m: Vector2i in table[head]:
		cv.px(hx + m.x, hy + m.y, lg["N"])


func _legs(cv: Canvas, lg: Dictionary[String, Color], view: int, style: String, legs: String, f: int) -> void:
	if style == "robe":
		var hem_l: int = 22
		var hem_r: int = 22
		if legs == "step_a":
			hem_r = 21
		elif legs == "step_b":
			hem_l = 21
		var x0: int = 5 if view != 1 else 6
		var x1: int = 10 if view != 1 else 9
		for y: int in range(19, 23):
			for x: int in range(x0, x1 + 1):
				var left_half: bool = x <= (x0 + x1) / 2
				if y > (hem_l if left_half else hem_r):
					continue
				cv.px(x, y, lg["p" if x == x1 or y == 22 else "P"])
		if legs == "step_a":
			cv.px(x0 + 1, 22, lg["B"])
		elif legs == "step_b":
			cv.px(x1 - 1, 22, lg["B"])
		return
	if view == 1:
		var rows: PackedStringArray = [".PPpp.", ".PPpp.", ".PPpp.", ".BBbb."]
		if legs == "step_a":
			rows = [".PPpp.", "PP..pp", "PP..pp", "BB..bb"]
		elif legs == "step_b":
			rows = [".ppPP.", "pp..PP", "pp..PP", "bb..BB"]
		if style == "bones":
			rows = [".P..p.", ".P..p.", ".P..p.", "BB.bb."]
			if legs == "step_a":
				rows = [".P..p.", "P....p", "P....p", "BB...b"]
			elif legs == "step_b":
				rows = [".p..P.", "p....P", "p....P", "bb...B"]
		cv.stamp(rows, 5, 19, lg)
		return
	# Front/back views: two legs, one lifted by a pixel while stepping.
	var lift_l: int = 1 if legs == "step_b" else 0
	var lift_r: int = 1 if legs == "step_a" else 0
	var thin: bool = style == "bones"
	_leg(cv, lg, 5 if not thin else 6, lift_l, thin, false)
	_leg(cv, lg, 9, lift_r, thin, true)


func _leg(cv: Canvas, lg: Dictionary[String, Color], x: int, lift: int, thin: bool, shade: bool) -> void:
	var bottom: int = 22 - lift
	for y: int in range(19, bottom):
		cv.px(x, y, lg["p" if shade and thin else "P"])
		if not thin:
			cv.px(x + 1, y, lg["p" if shade else "P"])
	cv.px(x, bottom, lg["B"])
	cv.px(x + 1, bottom, lg["B"])


func _torso(cv: Canvas, lg: Dictionary[String, Color], view: int, style: String, dx: int, dy: int) -> void:
	var rows: PackedStringArray = ["kCCCCc", "kCCCCc", "kCCCCc", "AAAAAa"]
	var x: int = 5
	if view == 1:
		rows = ["kCCc", "kCCc", "kCCc", "AAAa"]
		x = 6
	if style == "ribs":
		rows = ["kCCCCc", "NCNNCN", ".CNNc.", ".AAAa."]
		if view == 1:
			rows = ["kCCc", "CNCN", ".Cc.", ".Aa."]
		elif view == 2:
			rows = ["kCCCCc", ".NCCN.", "..Cc..", ".AAAa."]
	cv.stamp(rows, x + dx, 15 + dy, lg)


func _apron(cv: Canvas, lg: Dictionary[String, Color], view: int, dx: int, dy: int) -> void:
	if view == 2:
		cv.hline(5 + dx, 10 + dx, 17 + dy, lg["a"])
		return
	if view == 1:
		cv.box(5 + dx, 16 + dy, 6 + dx, 20, lg["A"])
		cv.px(5 + dx, 16 + dy, lg["a"])
		return
	cv.box(6 + dx, 16 + dy, 9 + dx, 20, lg["A"])
	cv.vline(9 + dx, 16 + dy, 20, lg["a"])
	cv.px(6 + dx, 15 + dy, lg["a"])
	cv.px(9 + dx, 15 + dy, lg["a"])


func _overalls(cv: Canvas, lg: Dictionary[String, Color], view: int, dx: int, dy: int) -> void:
	if view == 1:
		cv.box(6 + dx, 16 + dy, 7 + dx, 17 + dy, lg["P"])
		cv.px(7 + dx, 15 + dy, lg["p"])
		return
	cv.box(6 + dx, 16 + dy, 9 + dx, 17 + dy, lg["P"])
	cv.px(6 + dx, 15 + dy, lg["p"])
	cv.px(9 + dx, 15 + dy, lg["p"])
	if view == 0:
		cv.px(7 + dx, 16 + dy, c("GOLD"))


func _loincloth(cv: Canvas, lg: Dictionary[String, Color], view: int, dx: int, dy: int) -> void:
	if view == 1:
		cv.box(5 + dx, 18 + dy, 7 + dx, 19 + dy, lg["c"])
		return
	cv.box(6 + dx, 18 + dy, 9 + dx, 19 + dy, lg["c"])
	cv.px(9 + dx, 19 + dy, lg["C"])


func _beard(cv: Canvas, lg: Dictionary[String, Color], view: int, dx: int, dy: int) -> void:
	if view == 2:
		return
	if view == 1:
		cv.box(4 + dx, 15 + dy, 6 + dx, 16 + dy, lg["W"])
		cv.px(6 + dx, 16 + dy, lg["w"])
		cv.px(5 + dx, 17 + dy, lg["w"])
		return
	cv.box(6 + dx, 15 + dy, 9 + dx, 16 + dy, lg["W"])
	cv.vline(9 + dx, 15 + dy, 16 + dy, lg["w"])
	cv.hline(7 + dx, 8 + dx, 17 + dy, lg["w"])


## Trader backpack: behind the body (front/side views) or over the back (up view).
func _backpack(cv: Canvas, lg: Dictionary[String, Color], view: int, dx: int, dy: int, on_top: bool) -> void:
	var wood: Color = c("WOOD")
	var wood_lo: Color = c("WOOD_LO")
	var roll: Color = c("TAN")
	var roll_lo: Color = c("SAND_LO")
	if view == 1:
		cv.box(10 + dx, 13 + dy, 12 + dx, 20 + dy, wood)
		cv.vline(12 + dx, 13 + dy, 20 + dy, wood_lo)
		cv.hline(10 + dx, 12 + dx, 17 + dy, wood_lo)
		cv.box(9 + dx, 10 + dy, 13 + dx, 12 + dy, roll)
		cv.hline(9 + dx, 13 + dx, 12 + dy, roll_lo)
		return
	if view == 0:
		cv.box(3 + dx, 12 + dy, 12 + dx, 19 + dy, wood_lo)
		cv.box(2 + dx, 10 + dy, 13 + dx, 12 + dy, roll)
		cv.hline(2 + dx, 13 + dx, 12 + dy, roll_lo)
		return
	if on_top:
		cv.box(4 + dx, 13 + dy, 11 + dx, 20 + dy, wood)
		cv.vline(11 + dx, 13 + dy, 20 + dy, wood_lo)
		cv.hline(4 + dx, 11 + dx, 20 + dy, wood_lo)
		cv.box(5 + dx, 16 + dy, 10 + dx, 18 + dy, wood_lo)
		cv.hline(5 + dx, 10 + dx, 16 + dy, c("WOOD_HI"))
		cv.px(7 + dx, 17 + dy, c("GOLD"))
		cv.box(2 + dx, 11 + dy, 13 + dx, 13 + dy, roll)
		cv.hline(2 + dx, 13 + dx, 13 + dy, roll_lo)
		cv.px(2 + dx, 11 + dy, roll_lo)


## Held weapon for the skeleton (rusty sword) and goblin (spear).
func _weapon(cv: Canvas, lg: Dictionary[String, Color], kind: String, view: int, state: String, dx: int, dy: int) -> void:
	var blade_hi: Color = c("STONE_HI")
	var blade: Color = c("STONE")
	var hilt: Color = c("WOOD_LO")
	var shaft: Color = c("WOOD_LO")
	var tip: Color = c("STONE_HI")
	var rag: Color = c("RED")
	if kind == "sword":
		match [view, state]:
			[0, "hold"], [2, "hold"]:
				var x: int = 12 if view == 0 else 3
				cv.px(x + dx, 17 + dy, hilt)
				cv.vline(x + dx, 18 + dy, 21 + dy, blade)
				cv.px(x + dx, 18 + dy, blade_hi)
			[1, "hold"]:
				cv.px(6 + dx, 18 + dy, hilt)
				cv.line(5 + dx, 19 + dy, 3 + dx, 21 + dy, blade)
			[0, "windup"], [2, "windup"]:
				cv.vline(12 + dx, 8 + dy, 11 + dy, blade)
				cv.px(12 + dx, 8 + dy, blade_hi)
				cv.px(12 + dx, 12 + dy, hilt)
			[1, "windup"]:
				cv.px(11 + dx, 12 + dy, hilt)
				cv.line(12 + dx, 11 + dy, 14 + dx, 9 + dy, blade)
				cv.px(14 + dx, 9 + dy, blade_hi)
			[0, "strike"]:
				cv.px(10 + dx, 19 + dy, hilt)
				cv.vline(10 + dx, 20 + dy, 22, blade_hi)
			[2, "strike"]:
				cv.vline(11 + dx, 8 + dy, 12 + dy, blade)
				cv.px(11 + dx, 8 + dy, blade_hi)
			[1, "strike"]:
				cv.px(3 + dx, 15 + dy, hilt)
				cv.hline(0, 2 + dx, 15 + dy, blade_hi)
			[0, "recover"], [2, "recover"]:
				var rx: int = 12 if view == 0 else 3
				cv.line(rx + 1 + dx, 18 + dy, rx + 3 + dx, 20 + dy, blade)
			[1, "recover"]:
				cv.line(4 + dx, 18 + dy, 2 + dx, 20 + dy, blade)
		return
	# Goblin spear: held upright; raised behind the head on wind-up; gone once thrown.
	match [view, state]:
		[0, "hold"], [2, "hold"]:
			var sx: int = 12 if view == 0 else 3
			cv.vline(sx + dx, 9 + dy, 21 + dy, shaft)
			cv.vline(sx + dx, 7 + dy, 8 + dy, tip)
			cv.px(sx + dx, 6 + dy, blade_hi)
			cv.px(sx + dx + (1 if view == 0 else -1), 10 + dy, rag)
		[1, "hold"]:
			cv.vline(3 + dx, 9 + dy, 21 + dy, shaft)
			cv.vline(3 + dx, 7 + dy, 8 + dy, tip)
			cv.px(3 + dx, 6 + dy, blade_hi)
			cv.px(2 + dx, 10 + dy, rag)
		[0, "windup"], [2, "windup"]:
			cv.line(14 + dx, 16 + dy, 9 + dx, 6 + dy, shaft)
			cv.line(9 + dx, 6 + dy, 8 + dx, 4 + dy, tip)
			cv.px(10 + dx, 8 + dy, rag)
		[1, "windup"]:
			cv.line(13 + dx, 13 + dy, 5 + dx, 9 + dy, shaft)
			cv.line(4 + dx, 9 + dy, 2 + dx, 8 + dy, tip)
			cv.px(6 + dx, 10 + dy, rag)


# --- Sheet -------------------------------------------------------------------------

func _sheet(spec: Dictionary) -> void:
	var lg: Dictionary[String, Color] = {}
	var colors: Dictionary = spec["colors"]
	for k: String in colors:
		lg[k] = c(colors[k])
	if not lg.has("b"):
		lg["b"] = lg["B"]
	if not lg.has("N"):
		lg["N"] = c("INK")
	var fighter: bool = spec["kind"] == "fighter"
	var actions: Array[Array] = [["idle", 2], ["walk", 4]]
	if fighter:
		actions.append_array([["attack", 3], ["hurt", 1]])
	else:
		actions.append(["talk", 2])
	var frames: Array[Canvas] = []
	var cols: int = 0
	for a: Array in actions:
		cols += int(a[1])
	for dir: int in [DOWN, LEFT, RIGHT, UP]:
		for a2: Array in actions:
			for f: int in range(int(a2[1])):
				frames.append(_frame(spec, lg, dir, a2[0], f))
	var id: String = spec["id"]
	var action_map: Dictionary = {}
	var first: int = 0
	for a3: Array in actions:
		action_map[a3[0]] = [first, a3[1]]
		first += int(a3[1])
	var info: Dictionary = {
		"image": "chars/%s.png" % id,
		"cell": [CELL.x, CELL.y],
		"rows": ["down", "left", "right", "up"],
		"columns": cols,
		"actions": action_map,
		"anchor": [8, 23],
	}
	if fighter:
		info["windup_frame"] = "attack frame 0 is the wind-up pose (hold it as the telegraph)"
	add_png("chars/%s.png" % id, pack(frames, cols), {
		"purpose": spec["purpose"], "cell": [CELL.x, CELL.y], "rows": 4, "columns": cols,
		"actions": action_map, "sidecar": "chars/%s.json" % id,
	})
	add_json("chars/%s.json" % id, info, "frame layout for chars/%s.png" % id)
