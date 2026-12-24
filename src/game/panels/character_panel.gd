class_name CharacterPanel
extends GamePanel
## Character panel (task 17b, SPEC 4.10, 4.13; K): level and XP, stats, derived values,
## equipment and skills of the local player. View only: shows CharacterModel results,
## asks for commands with command_requested (SpendStatPointCommand, AssignSkillCommand)
## and leaves its equipment slots to the PanelManager like every other slot
## (SlotActions: click or right-click unequips; tooltips).
##
## Layout: the title with "Level N", the XP bar and "xp/need XP" (MAX at the cap) on
## the right; below, two columns:
## - left: "Stats" with the unspent points (highlight colour, hidden at 0), one row per
##   stat (name, value, a [+] button shown only while a point can be spent, the muted
##   hint of what the stat does), then the derived values (labels muted): health and
##   stamina maxima, attack with the weapon it uses, defense, crit chance;
## - right: "Equipment" (weapon / shield / armor slots, labelled below), then "Skills"
##   with the Q and R slots and every skill as a row: icon in a skill slot frame, name
##   (muted when locked, the icon faded), a muted line with the unlock level, stamina
##   cost and cooldown ("Unlocks at level N" when locked) and the key of the slot
##   holding it (highlight colour).
## The left column ends with two muted hint lines (skills, gear).
##
## Skills: a click on an unlocked skill picks it (highlight frame; again: unpicks);
## then Q / R (PanelManager.key_assign -> assign_picked) or a click on the Q / R slot
## assigns it. Dragging a skill row (DRAG_THRESHOLD_PX) carries its icon; released over
## the Q / R slot it assigns it. Locked skills cannot be picked or dragged.

const TITLE: String = "Character"
## Muted hint lines at the bottom of the left column.
const HINTS: Array[String] = ["Skills: click, then {skill_1}/{skill_2} or drag to a slot", "Gear: click to unequip"]
const EQUIP_LABELS: Array[String] = ["Weapon", "Shield", "Armor"]
const COLUMN_GAP: int = 10
const ROW_GAP: int = 2
## Gap between the stat rows and the derived values, and between sections.
const SECTION_GAP: int = 5
const XP_BAR_WIDTH: int = 96
## Fixed widths so the rows line up: stat name, stat value (right-aligned), derived
## label, derived value.
const STAT_NAME_WIDTH: int = 46
const STAT_VALUE_WIDTH: int = 12
const DERIVED_LABEL_WIDTH: int = 42
const DERIVED_VALUE_WIDTH: int = 24
## Gap between a derived label and its value.
const DERIVED_GAP: int = 3
## Equipment column width (the widest label and a gap), the slot centred above its label.
const EQUIP_COLUMN_WIDTH: int = 36
## The [+] button's size (SmallButton), kept while the button is hidden.
const PLUS_SIZE: Vector2i = Vector2i(11, 12)
const DRAG_THRESHOLD_PX: float = 3.0
## Where the pointer holds a dragged skill icon (from its top-left).
const DRAG_ICON_OFFSET: Vector2 = Vector2(4, 4)

var level_label: Label = null
var xp_bar: ProgressBar = null
var xp_label: Label = null
var points_label: Label = null
## Per stat key: {value: Label, plus: Button}.
var stat_widgets: Dictionary[StringName, Dictionary] = {}
var max_hp_label: Label = null
var max_stamina_label: Label = null
var attack_label: Label = null
var weapon_label: Label = null
var defense_label: Label = null
var crit_label: Label = null
var equipment_slots: Array[PanelSlot] = []
## Q, R: drop and click targets showing the assigned skills.
var skill_targets: Array[SkillSlot] = []
## Skill id -> {row: Control, slot: SkillSlot, name: Label, detail: Label, key: Label}.
var skill_widgets: Dictionary[StringName, Dictionary] = {}
var drag_icon: TextureRect = null

## The picked skill (&"" = none).
var picked_skill: StringName = &""

var _state: GameState = null
var _hovered_skill: StringName = &""
var _press_skill: StringName = &""
var _press_point: Vector2 = Vector2.ZERO
var _drag_skill: StringName = &""


func _init() -> void:
	name = "CharacterPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = _vbox("Column", ROW_GAP)
	add_child(column)
	column.add_child(_build_header())
	var body: HBoxContainer = _hbox("Body", COLUMN_GAP)
	column.add_child(body)
	body.add_child(_build_stats())
	body.add_child(_build_gear_and_skills())
	drag_icon = TextureRect.new()
	drag_icon.name = "DragIcon"
	drag_icon.top_level = true
	drag_icon.mouse_filter = MOUSE_FILTER_IGNORE
	drag_icon.visible = false
	add_child(drag_icon)


func _build_header() -> Control:
	var header: HBoxContainer = _hbox("Header", 4)
	header.add_child(_label(TITLE, &"LabelTitle"))
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(spacer)
	level_label = _label("", &"LabelHighlight")
	level_label.name = "Level"
	header.add_child(level_label)
	xp_bar = ProgressBar.new()
	xp_bar.name = "XpBar"
	xp_bar.show_percentage = false
	xp_bar.min_value = 0.0
	xp_bar.max_value = 1.0
	xp_bar.step = 0.0
	xp_bar.custom_minimum_size = Vector2(XP_BAR_WIDTH, 0)
	xp_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	xp_bar.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_child(xp_bar)
	xp_label = _label("", &"LabelMuted")
	xp_label.name = "Xp"
	header.add_child(xp_label)
	return header


func _build_stats() -> Control:
	var left: VBoxContainer = _vbox("Stats", ROW_GAP)
	var title_row: HBoxContainer = _hbox("Title", 8)
	title_row.add_child(_label("Stats", &"LabelTitle"))
	points_label = _label("", &"LabelHighlight")
	points_label.name = "Points"
	title_row.add_child(points_label)
	left.add_child(title_row)
	var rows: VBoxContainer = _vbox("Rows", 1)
	left.add_child(rows)
	for stat: StringName in PlayerState.STAT_KEYS:
		var row: HBoxContainer = _hbox(String(stat).capitalize(), 3)
		var stat_name: Label = _label(CharacterModel.STAT_NAMES[stat])
		stat_name.custom_minimum_size = Vector2(STAT_NAME_WIDTH, 0)
		stat_name.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(stat_name)
		var value: Label = _label("")
		value.name = "Value"
		value.custom_minimum_size = Vector2(STAT_VALUE_WIDTH, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(value)
		# A container sizes the button to its themed minimum (set outside the tree, a
		# size would keep the default theme's larger minimum) and keeps the space while
		# the button is hidden.
		var plus_box: CenterContainer = CenterContainer.new()
		plus_box.name = "PlusBox"
		plus_box.custom_minimum_size = Vector2(PLUS_SIZE)
		plus_box.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(plus_box)
		var plus: Button = Button.new()
		plus.name = "Plus"
		plus.text = "+"
		plus.theme_type_variation = &"SmallButton"
		plus.focus_mode = FOCUS_NONE
		plus.visible = false
		plus.pressed.connect(_on_plus_pressed.bind(stat))
		plus_box.add_child(plus)
		var hint: Label = _label(CharacterModel.STAT_HINTS[stat], &"LabelMuted")
		hint.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(hint)
		rows.add_child(row)
		stat_widgets[stat] = {"value": value, "plus": plus}
	var gap: Control = Control.new()
	gap.name = "Gap"
	gap.custom_minimum_size = Vector2(0, SECTION_GAP - ROW_GAP)
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	left.add_child(gap)
	var derived: VBoxContainer = _vbox("Derived", 0)
	left.add_child(derived)
	var row1: HBoxContainer = _hbox("Pools", DERIVED_GAP)
	max_hp_label = _derived_pair(row1, "Health")
	max_stamina_label = _derived_pair(row1, "Stamina")
	derived.add_child(row1)
	var row2: HBoxContainer = _hbox("Attack", DERIVED_GAP)
	attack_label = _derived_pair(row2, "Attack")
	weapon_label = _label("", &"LabelMuted")
	weapon_label.name = "Weapon"
	row2.add_child(weapon_label)
	derived.add_child(row2)
	var row3: HBoxContainer = _hbox("Defense", DERIVED_GAP)
	defense_label = _derived_pair(row3, "Defense")
	crit_label = _derived_pair(row3, "Crit")
	derived.add_child(row3)
	var fill: Control = Control.new()
	fill.name = "Fill"
	fill.mouse_filter = MOUSE_FILTER_IGNORE
	fill.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(fill)
	var hints: VBoxContainer = _vbox("Hints", 0)
	for text: String in HINTS:
		hints.add_child(KeyLabel.new(text, &"LabelMuted", true))
	left.add_child(hints)
	return left


## Adds a muted label `text` and a value label to `row`; returns the value label.
func _derived_pair(row: HBoxContainer, text: String) -> Label:
	var label: Label = _label(text, &"LabelMuted")
	label.custom_minimum_size = Vector2(DERIVED_LABEL_WIDTH, 0)
	row.add_child(label)
	var value: Label = _label("")
	value.name = text + "Value"
	value.custom_minimum_size = Vector2(DERIVED_VALUE_WIDTH, 0)
	row.add_child(value)
	return value


func _build_gear_and_skills() -> Control:
	var right: VBoxContainer = _vbox("Right", ROW_GAP)
	right.add_child(_label("Equipment", &"LabelTitle"))
	var gear: HBoxContainer = _hbox("Equipment", 0)
	right.add_child(gear)
	for i: int in SlotRef.EQUIP_SLOTS.size():
		var cell: VBoxContainer = _vbox(EQUIP_LABELS[i], 1)
		cell.custom_minimum_size = Vector2(EQUIP_COLUMN_WIDTH, 0)
		var slot: PanelSlot = PanelSlot.new(SlotRef.equipment_slot(i))
		slot.size_flags_horizontal = SIZE_SHRINK_CENTER
		cell.add_child(slot)
		_add_extra_slot(slot)
		equipment_slots.append(slot)
		var label: Label = _label(EQUIP_LABELS[i], &"LabelMuted")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(label)
		gear.add_child(cell)
	var gap: Control = Control.new()
	gap.name = "Gap"
	gap.custom_minimum_size = Vector2(0, SECTION_GAP - ROW_GAP)
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	right.add_child(gap)
	var skills_title: HBoxContainer = _hbox("SkillsTitle", 2)
	var title: Label = _label("Skills", &"LabelTitle")
	title.size_flags_vertical = SIZE_SHRINK_CENTER
	skills_title.add_child(title)
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	skills_title.add_child(spacer)
	for slot_index: int in PlayerState.SKILL_SLOT_COUNT:
		var key: KeyLabel = KeyLabel.new("{%s}" % CharacterModel.SLOT_ACTIONS[slot_index], &"LabelMuted", true)
		key.size_flags_vertical = SIZE_SHRINK_CENTER
		skills_title.add_child(key)
		var target: SkillSlot = SkillSlot.new()
		target.name = "Target%d" % (slot_index + 1)
		target.mouse_filter = MOUSE_FILTER_STOP
		target.gui_input.connect(_on_target_input.bind(slot_index))
		skills_title.add_child(target)
		skill_targets.append(target)
	right.add_child(skills_title)
	var rows: VBoxContainer = _vbox("Skills", 1)
	right.add_child(rows)
	for skill: SkillDef in CharacterModel.skills_in_order():
		rows.add_child(_skill_row(skill))
	return right


func _skill_row(skill: SkillDef) -> Control:
	var row: HBoxContainer = _hbox(String(skill.id), 3)
	row.mouse_filter = MOUSE_FILTER_STOP
	row.gui_input.connect(_on_skill_input.bind(skill.id))
	row.mouse_entered.connect(_on_skill_hover.bind(skill.id, true))
	row.mouse_exited.connect(_on_skill_hover.bind(skill.id, false))
	var slot: SkillSlot = SkillSlot.new()
	slot.name = "Icon"
	slot.set_icon(UiAssets.skill_icon(skill.icon))
	row.add_child(slot)
	var lines: VBoxContainer = _vbox("Lines", 0)
	lines.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(lines)
	var skill_name: Label = _label(skill.display_name)
	skill_name.name = "Name"
	lines.add_child(skill_name)
	var detail: Label = _label("", &"LabelMuted")
	detail.name = "Detail"
	lines.add_child(detail)
	var key: Label = _label("", &"LabelHighlight")
	key.name = "Key"
	key.custom_minimum_size = Vector2(6, 0)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(key)
	skill_widgets[skill.id] = {"row": row, "slot": slot, "name": skill_name, "detail": detail, "key": key}
	return row


func bind(state: GameState) -> void:
	_state = state
	var player: PlayerState = null
	if state != null and state.players.has(player_id):
		player = state.players[player_id]
	if player == null:
		for slot: PanelSlot in equipment_slots:
			slot.show_stack(null)
		return
	_set_text(level_label, CharacterModel.level_text(player.level))
	xp_bar.value = CharacterModel.xp_fraction(player.level, player.xp)
	_set_text(xp_label, CharacterModel.xp_text(player.level, player.xp))
	var points: String = CharacterModel.points_text(player.stat_points)
	_set_text(points_label, points)
	points_label.visible = not points.is_empty()
	for row: Dictionary in CharacterModel.stat_rows(player):
		var widgets: Dictionary = stat_widgets[SerialUtil.to_string_name(row["stat"])]
		_set_text(widgets["value"] as Label, str(row["value"]))
		(widgets["plus"] as Button).visible = row["can_spend"]
	var derived: Dictionary = CharacterModel.derived(player)
	_set_text(max_hp_label, str(derived["max_hp"]))
	_set_text(max_stamina_label, str(derived["max_stamina"]))
	_set_text(attack_label, str(derived["attack"]))
	_set_text(weapon_label, "(%s)" % derived["weapon_name"])
	_set_text(defense_label, str(derived["defense"]))
	_set_text(crit_label, "%d%%" % derived["crit_percent"])
	for slot: PanelSlot in equipment_slots:
		slot.show_stack(slot.ref.stack_in(state, player_id))
	if not picked_skill.is_empty() and not CharacterModel.can_assign(state, player_id, picked_skill):
		picked_skill = &""
	_bind_skills(player)


func _bind_skills(player: PlayerState) -> void:
	for row: Dictionary in CharacterModel.skill_rows(player):
		var skill_id: StringName = SerialUtil.to_string_name(row["skill_id"])
		var widgets: Dictionary = skill_widgets.get(skill_id, {})
		if widgets.is_empty():
			continue
		var unlocked: bool = row["unlocked"]
		var slot: SkillSlot = widgets["slot"]
		slot.faded = not unlocked
		slot.selected = skill_id == picked_skill
		var skill_name: Label = widgets["name"]
		skill_name.theme_type_variation = &"" if unlocked else &"LabelMuted"
		_set_text(widgets["detail"] as Label, str(row["detail"]))
		_set_text(widgets["key"] as Label, str(row["key"]))
	for i: int in skill_targets.size():
		var skill_id: StringName = player.skill_slots[i] if i < player.skill_slots.size() else &""
		var skill: SkillDef = null if skill_id.is_empty() else ContentDB.skill(skill_id)
		skill_targets[i].set_icon(null if skill == null else UiAssets.skill_icon(skill.icon))


## Picks `skill_id` (unpicks it when it is picked already); ignored for a skill that
## cannot be assigned (locked or unknown).
func pick(skill_id: StringName) -> void:
	if skill_id == picked_skill:
		picked_skill = &""
	elif CharacterModel.can_assign(_state, player_id, skill_id):
		picked_skill = skill_id
	_refresh_picked()


## Assigns the picked skill (else the hovered one) to skill slot `slot` (Q = 0, R = 1)
## and unpicks it. Returns the command sent (null = none).
func assign_picked(slot: int) -> Command:
	var skill_id: StringName = picked_skill if not picked_skill.is_empty() else _hovered_skill
	var cmd: Command = CharacterModel.assign_command(_state, player_id, slot, skill_id)
	if cmd != null:
		picked_skill = &""
		_refresh_picked()
		command_requested.emit(cmd)
	return cmd


## True when a skill is picked or hovered, so Q / R assign it.
func wants_skill_keys() -> bool:
	return not picked_skill.is_empty() or not _hovered_skill.is_empty()


## Drops `skill_id` on skill slot `slot`. Returns the command sent (null = none).
func drop_skill(skill_id: StringName, slot: int) -> Command:
	var cmd: Command = CharacterModel.assign_command(_state, player_id, slot, skill_id)
	if cmd != null:
		command_requested.emit(cmd)
	return cmd


## Index of the Q / R slot whose screen rect contains `point`, or -1.
func skill_target_at(point: Vector2) -> int:
	for i: int in skill_targets.size():
		if skill_targets[i].is_visible_in_tree() and skill_targets[i].get_global_rect().has_point(point):
			return i
	return -1


## The [+] button of `stat` (tests, captures).
func plus_button(stat: StringName) -> Button:
	return stat_widgets[stat]["plus"] if stat_widgets.has(stat) else null


## Drops the picked skill and the hover, press and drag state (the panel closed or
## switched).
func reset_input() -> void:
	picked_skill = &""
	_hovered_skill = &""
	_press_skill = &""
	_end_skill_drag()
	_refresh_picked()


func _refresh_picked() -> void:
	for skill_id: StringName in skill_widgets:
		(skill_widgets[skill_id]["slot"] as SkillSlot).selected = skill_id == picked_skill


func _end_skill_drag() -> void:
	_drag_skill = &""
	drag_icon.hide()


func _on_plus_pressed(stat: StringName) -> void:
	var cmd: Command = CharacterModel.spend_command(_state, player_id, stat)
	if cmd != null:
		command_requested.emit(cmd)


func _on_skill_input(event: InputEvent, skill_id: StringName) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_press_skill = skill_id if CharacterModel.can_assign(_state, player_id, skill_id) else &""
			_press_point = button.global_position
		elif not _drag_skill.is_empty():
			var slot: int = skill_target_at(button.global_position)
			if slot >= 0:
				drop_skill(_drag_skill, slot)
			_end_skill_drag()
			_press_skill = &""
		elif _press_skill == skill_id:
			pick(skill_id)
			_press_skill = &""
		accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null or _press_skill.is_empty():
		return
	if _drag_skill.is_empty() and motion.global_position.distance_to(_press_point) >= DRAG_THRESHOLD_PX:
		_drag_skill = _press_skill
		var skill: SkillDef = ContentDB.skill(_drag_skill)
		drag_icon.texture = null if skill == null else UiAssets.skill_icon(skill.icon)
		drag_icon.show()
	if not _drag_skill.is_empty():
		drag_icon.global_position = (motion.global_position - DRAG_ICON_OFFSET).round()


func _on_target_input(event: InputEvent, slot: int) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		if not picked_skill.is_empty():
			assign_picked(slot)
		accept_event()


func _on_skill_hover(skill_id: StringName, inside: bool) -> void:
	if inside:
		_hovered_skill = skill_id if CharacterModel.can_assign(_state, player_id, skill_id) else &""
	elif _hovered_skill == skill_id:
		_hovered_skill = &""


static func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


static func _vbox(node_name: String, separation: int) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = node_name
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", separation)
	return box


static func _hbox(node_name: String, separation: int) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.name = node_name
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", separation)
	return box
