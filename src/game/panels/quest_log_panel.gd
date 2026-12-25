class_name QuestLogPanel
extends GamePanel
## Quest log (task 19a, SPEC 4.11, 4.13; J): the local player's active and completed
## quests. View only: shows QuestLogModel results and asks for a TrackQuestCommand
## (command_requested) when Track is pressed.
##
## List (an ItemList in an InsetPanel, scrolling): the active quests (QuestLogModel
## order: ready to turn in first), each with a marker icon (the gold "!" when ready,
## the gold arrow when tracked), then a "Completed" heading and the completed quests in
## the muted colour. Mouse only (no keyboard focus).
## Details of the selected quest: the title (highlight colour, wrapped), "From <giver>"
## (muted), the description (wrapped), one row per objective with its count/need
## (muted when done), "Return to <giver>" in the highlight colour when every objective
## is done, the rewards (XP, items as slots with counts, recipes), and the Track button
## for an active quest ("Tracked", disabled, for the one the HUD tracker shows).
## With no quest at all the list says so. bind() rebuilds only what changed, so it can
## run every tick.
##
## Below the active quests stands "Jobs today" (SPEC 11.8): the jobs taken (JobsModel). A
## job's details have the giver's portrait, and in place of Track "Give up", which asks once
## more (GIVE_UP_SURE) before it sends the DropJobCommand.

const TITLE: String = "Quests"
const COMPLETED_HEADING: String = "Completed"
const EMPTY_TEXT: String = "No quests yet"
## In place of a quest while nobody was asked for one yet.
const START_TEXT: String = "A few people live far out on this island. Find their houses and talk to them: they need help, and they give good things for it."
const LIST_SIZE: Vector2i = Vector2i(118, 168)
const DETAILS_WIDTH: int = 150
const COLUMN_GAP: int = 6
const ROW_GAP: int = 2
const READY_ICON: Texture2D = preload("res://assets/placeholder/ui/icon_quest.png")
const TRACK_ICON: Texture2D = preload("res://assets/placeholder/ui/icon_track.png")
## SPEC 9.3 palette: text CREAM, highlight GOLD, muted UI_MUTED (list rows).
const TEXT_COLOR: Color = Color("fff6e0")
const HIGHLIGHT_COLOR: Color = Color("ffd23f")
const MUTED_COLOR: Color = Color("b8a8e8")
const TRACK_TEXT: String = "Track"
const TRACKED_TEXT: String = "Tracked"
const GIVE_UP_TEXT: String = "Give up"
const GIVE_UP_SURE: String = "Really give up?"
const PORTRAIT_GAP: int = 5

var list: ItemList = null
var title_label: Label = null
var giver_label: Label = null
var description_label: Label = null
var objectives_box: VBoxContainer = null
var return_label: Label = null
var rewards_box: VBoxContainer = null
var track_button: Button = null
## The giver of the job shown (hidden for quests).
var portrait: PortraitBox = null
var give_up_button: Button = null

## Quest shown in the details (&"" = none).
var selected: StringName = &""

var _entries: Dictionary = {}
var _details: Dictionary = {}
## List row -> quest id (&"" for the heading and the empty-list row).
var _row_ids: Array[StringName] = []

static var _blank_icon: ImageTexture = null


func _init() -> void:
	name = "QuestLogPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", ROW_GAP)
	add_child(column)
	column.add_child(_label(TITLE, &"LabelTitle"))
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(body)
	body.add_child(_build_list())
	body.add_child(_build_details())


func _build_list() -> Control:
	var well: PanelContainer = PanelContainer.new()
	well.name = "ListWell"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	list = ItemList.new()
	list.name = "Quests"
	list.custom_minimum_size = Vector2(LIST_SIZE)
	list.fixed_icon_size = Vector2i(8, 8)
	list.select_mode = ItemList.SELECT_SINGLE
	list.focus_mode = FOCUS_NONE
	list.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	list.item_selected.connect(_on_item_selected)
	well.add_child(list)
	return well


func _build_details() -> Control:
	var details: VBoxContainer = VBoxContainer.new()
	details.name = "Details"
	details.custom_minimum_size = Vector2(DETAILS_WIDTH, 0)
	details.mouse_filter = MOUSE_FILTER_IGNORE
	details.add_theme_constant_override(&"separation", ROW_GAP)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Head"
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", PORTRAIT_GAP)
	details.add_child(head)
	portrait = PortraitBox.new()
	portrait.visible = false
	head.add_child(portrait)
	var names: VBoxContainer = VBoxContainer.new()
	names.name = "Names"
	names.mouse_filter = MOUSE_FILTER_IGNORE
	names.add_theme_constant_override(&"separation", ROW_GAP)
	head.add_child(names)
	title_label = _label("", &"LabelHighlight")
	title_label.name = "Title"
	names.add_child(title_label)
	giver_label = _label("", &"LabelMuted")
	giver_label.name = "Giver"
	names.add_child(giver_label)
	description_label = _label("", &"")
	description_label.name = "Description"
	details.add_child(description_label)
	objectives_box = VBoxContainer.new()
	objectives_box.name = "Objectives"
	objectives_box.mouse_filter = MOUSE_FILTER_IGNORE
	objectives_box.add_theme_constant_override(&"separation", 1)
	details.add_child(objectives_box)
	return_label = _label("", &"LabelHighlight")
	return_label.name = "Return"
	details.add_child(return_label)
	rewards_box = VBoxContainer.new()
	rewards_box.name = "Rewards"
	rewards_box.mouse_filter = MOUSE_FILTER_IGNORE
	rewards_box.add_theme_constant_override(&"separation", 1)
	details.add_child(rewards_box)
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	details.add_child(spacer)
	track_button = Button.new()
	track_button.name = "Track"
	track_button.text = TRACK_TEXT
	track_button.focus_mode = FOCUS_NONE
	track_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	track_button.pressed.connect(_on_track_pressed)
	details.add_child(track_button)
	give_up_button = Button.new()
	give_up_button.name = "GiveUp"
	give_up_button.text = GIVE_UP_TEXT
	give_up_button.focus_mode = FOCUS_NONE
	give_up_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	give_up_button.visible = false
	give_up_button.pressed.connect(_on_give_up_pressed)
	details.add_child(give_up_button)
	return details


func bind(state: GameState) -> void:
	var log_entries: Dictionary = {} if state == null else QuestLogModel.entries(state, player_id)
	if state != null:
		log_entries["jobs"] = JobsModel.entries(state, player_id)
	var is_new: bool = log_entries != _entries or _row_ids.is_empty()
	if is_new:
		_entries = log_entries
		_rebuild_list()
	select(QuestLogModel.selection(_entries, selected))
	if is_new and _details.is_empty():
		_show_details()


## Shows quest `quest_id` in the details and selects its row.
func select(quest_id: StringName) -> void:
	if quest_id != selected:
		give_up_button.text = GIVE_UP_TEXT
	selected = quest_id
	var row: int = _row_ids.find(quest_id) if not quest_id.is_empty() else -1
	if row >= 0 and not list.is_selected(row):
		list.select(row)
		list.ensure_current_is_visible()
	elif row < 0:
		list.deselect_all()
	var entry: Dictionary = _entry(quest_id)
	if entry != _details:
		_details = entry
		_show_details()


## The details shown (a QuestLogModel entry, {} = none).
func details() -> Dictionary:
	return _details


## The row of quest `quest_id` in the list (-1 = not listed).
func row_of(quest_id: StringName) -> int:
	return _row_ids.find(quest_id)


func _entry(quest_id: StringName) -> Dictionary:
	for key: String in ["active", "jobs", "completed"]:
		for e: Dictionary in _entries.get(key, []):
			if e["quest_id"] == quest_id:
				return e
	return {}


func _rebuild_list() -> void:
	var scroll: float = list.get_v_scroll_bar().value
	list.clear()
	_row_ids.clear()
	var active: Array = _entries.get("active", [])
	var completed: Array = _entries.get("completed", [])
	for e: Dictionary in active:
		var icon: Texture2D = READY_ICON if e["ready"] else (TRACK_ICON if e["tracked"] else blank_icon())
		var row: int = list.add_item(str(e["title"]), icon)
		list.set_item_tooltip_enabled(row, false)
		list.set_item_custom_fg_color(row, TEXT_COLOR)
		_row_ids.append(e["quest_id"])
	if active.is_empty() and completed.is_empty():
		_add_line(EMPTY_TEXT, MUTED_COLOR)
	_add_line(JobsModel.HEADING, HIGHLIGHT_COLOR)
	var jobs: Array = _entries.get("jobs", [])
	for e: Dictionary in jobs:
		var job_row: int = list.add_item(str(e["title"]), READY_ICON if e["ready"] else blank_icon())
		list.set_item_tooltip_enabled(job_row, false)
		list.set_item_custom_fg_color(job_row, TEXT_COLOR)
		_row_ids.append(e["quest_id"])
	if jobs.is_empty():
		_add_line(JobsModel.NONE_TEXT, MUTED_COLOR)
	if not completed.is_empty():
		_add_line(COMPLETED_HEADING, HIGHLIGHT_COLOR)
		for e: Dictionary in completed:
			var row: int = list.add_item(str(e["title"]), blank_icon())
			list.set_item_tooltip_enabled(row, false)
			list.set_item_custom_fg_color(row, MUTED_COLOR)
			_row_ids.append(e["quest_id"])
	list.force_update_list_size()
	list.get_v_scroll_bar().value = scroll


## A row that is no quest and cannot be picked: a heading or "none".
func _add_line(text: String, color: Color) -> void:
	var row: int = list.add_item(text, null, false)
	list.set_item_custom_fg_color(row, color)
	list.set_item_tooltip_enabled(row, false)
	_row_ids.append(&"")


func _show_details() -> void:
	for box: VBoxContainer in [objectives_box, rewards_box]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	if _details.is_empty():
		for label: Label in [title_label, giver_label, description_label, return_label]:
			label.text = ""
		if _row_ids.all(func(id: StringName) -> bool: return id.is_empty()):
			description_label.text = TextWrap.wrap(START_TEXT, TextWrap.theme_font(), TextWrap.theme_font_size(), DETAILS_WIDTH)
		track_button.visible = false
		portrait.visible = false
		give_up_button.visible = false
		return
	var font: Font = TextWrap.theme_font()
	var font_size: int = TextWrap.theme_font_size()
	var job_npc: StringName = JobsModel.npc_of(selected)
	var names_width: int = DETAILS_WIDTH
	portrait.visible = not job_npc.is_empty()
	give_up_button.visible = portrait.visible
	if portrait.visible:
		portrait.show_face(job_npc, Portraits.HAPPY if _details["ready"] else Portraits.NEUTRAL)
		names_width -= PortraitBox.SIZE + PORTRAIT_GAP
	title_label.text = TextWrap.wrap(str(_details["title"]), font, font_size, names_width)
	giver_label.text = TextWrap.wrap("From the %s" % _details["giver"], font, font_size, names_width)
	description_label.text = TextWrap.wrap(str(_details["description"]), font, font_size, DETAILS_WIDTH)
	var objectives: Array = _details["objectives"]
	for i: int in objectives.size():
		objectives_box.add_child(_objective_row(i, objectives[i], font, font_size))
	return_label.text = str(_details["return_text"])
	return_label.visible = not return_label.text.is_empty()
	_show_rewards(_details["rewards"], font, font_size)
	var active: bool = not _details["done"] and job_npc.is_empty()
	track_button.visible = active
	track_button.disabled = _details["tracked"]
	track_button.text = TRACKED_TEXT if _details["tracked"] else TRACK_TEXT


func _objective_row(index: int, objective: Dictionary, font: Font, font_size: int) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Objective%d" % index
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 4)
	var style: StringName = &"LabelMuted" if objective["done"] else &""
	var count_text: String = HudModel.objective_count(objective["count"], objective["need"])
	var count_width: int = TextWrap.text_width(count_text, font, font_size)
	var text: Label = _label(TextWrap.wrap(str(objective["text"]), font, font_size,
			DETAILS_WIDTH - count_width - (4 if count_width > 0 else 0)), style)
	text.name = "Text"
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text)
	if not count_text.is_empty():
		var count: Label = _label(count_text, style)
		count.name = "Count"
		count.size_flags_vertical = SIZE_SHRINK_BEGIN
		row.add_child(count)
	return row


func _show_rewards(reward: Dictionary, font: Font, font_size: int) -> void:
	rewards_box.add_child(_label("Rewards", &"LabelMuted"))
	var xp: int = SerialUtil.to_int(reward.get("xp"), 0)
	if xp > 0:
		rewards_box.add_child(_label("%d XP" % xp, &""))
	var items: Array = reward.get("items", [])
	if not items.is_empty():
		var slots: HBoxContainer = HBoxContainer.new()
		slots.name = "Items"
		slots.mouse_filter = MOUSE_FILTER_IGNORE
		slots.add_theme_constant_override(&"separation", 2)
		for item: Dictionary in items:
			var slot: ItemSlot = PanelSlot.ITEM_SLOT_SCENE.instantiate() as ItemSlot
			slot.name = "Item_%s" % item["item_id"]
			slot.mouse_filter = MOUSE_FILTER_IGNORE
			slots.add_child(slot)
			slot.set_item(SerialUtil.to_string_name(item["icon"]), SerialUtil.to_int(item["count"], 1))
		rewards_box.add_child(slots)
	for recipe: Variant in reward.get("recipes", []):
		rewards_box.add_child(_label(TextWrap.wrap(QuestLogModel.RECIPE_FORMAT % str(recipe), font, font_size,
				DETAILS_WIDTH), &""))


## A transparent 8x8 icon, so rows without a marker keep their text aligned.
static func blank_icon() -> ImageTexture:
	if _blank_icon == null:
		var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
		_blank_icon = ImageTexture.create_from_image(image)
	return _blank_icon


func _on_item_selected(row: int) -> void:
	if row < 0 or row >= _row_ids.size() or _row_ids[row].is_empty():
		select(selected)
		return
	select(_row_ids[row])


func _on_give_up_pressed() -> void:
	var npc_id: StringName = JobsModel.npc_of(selected)
	if npc_id.is_empty() or _details.is_empty():
		return
	if give_up_button.text != GIVE_UP_SURE:
		give_up_button.text = GIVE_UP_SURE
		return
	give_up_button.text = GIVE_UP_TEXT
	var cmd: DropJobCommand = DropJobCommand.new(npc_id)
	cmd.player_id = player_id
	command_requested.emit(cmd)


func _on_track_pressed() -> void:
	if _details.is_empty() or _details["done"] or _details["tracked"]:
		return
	var cmd: TrackQuestCommand = TrackQuestCommand.new(_details["quest_id"])
	cmd.player_id = player_id
	command_requested.emit(cmd)
