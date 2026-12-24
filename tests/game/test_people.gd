extends TestCase
## The people on screen (SPEC 11.8): portraits and their faces, the friendship hearts, the
## gifts of the talk window and a friend's prices in the shop.

const TRADER_TILE: Vector2i = Vector2i(12, 10)

var _fx: NpcFixture
var _box: DialogueBox = null
var _sent: Array[Command] = []


func before_each() -> void:
	_fx = NpcFixture.new(1, true, true)
	_fx.freeze_npcs()
	_sent.clear()


func after_each() -> void:
	if _box != null:
		_box.free()
		_box = null


func _open_box(npc_id: StringName) -> DialogueBox:
	var npc: EntityState = _fx.npc(npc_id)
	npc.position = NpcFixture.feet(NpcFixture.PLAYER_TILE + Vector2i.UP)
	_fx.run(TalkCommand.new(npc.id))
	_box = DialogueBox.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_box)
	_box.command_requested.connect(func(cmd: Command) -> void: _sent.append(cmd))
	_box.bind(_fx.state)
	return _box


func test_everybody_has_five_different_faces() -> void:
	for npc_id: StringName in ContentDB.npc_ids():
		assert_true(Portraits.has(npc_id), "%s has a portrait" % npc_id)
		for frame: StringName in Portraits.FRAMES:
			var picture: AtlasTexture = Portraits.texture(npc_id, frame)
			assert_not_null(picture)
			assert_eq(picture.get_size(), Vector2(32, 32))
	assert_null(Portraits.texture(&"nobody", Portraits.NEUTRAL))


func test_the_face_follows_the_talk() -> void:
	var hermit: EntityState = _fx.npc(&"hermit")
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"hello"), Portraits.NEUTRAL)
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"gift_liked"), Portraits.HAPPY)
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"job_done"), Portraits.HAPPY, "a finished job")
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"gift_disliked"), Portraits.GRUMPY)
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"gift_neutral"), Portraits.NEUTRAL)
	_fx.player.bonds[&"hermit"] = NpcBond.new()
	_fx.player.bonds[&"hermit"].present_now = 2
	assert_eq(PortraitMood.mood_of(_fx.player, hermit, &"hello"), Portraits.HAPPY, "hands over a present")


func test_mouth_moves_while_the_text_types_and_eyes_blink_at_rest() -> void:
	var typing: Dictionary[StringName, bool] = {}
	var resting: Dictionary[StringName, bool] = {}
	var happy: Dictionary[StringName, bool] = {}
	for i: int in 400:
		var seconds: float = i * 0.02
		typing[PortraitMood.frame_at(Portraits.GRUMPY, true, seconds)] = true
		resting[PortraitMood.frame_at(Portraits.NEUTRAL, false, seconds)] = true
		happy[PortraitMood.frame_at(Portraits.HAPPY, false, seconds)] = true
	assert_eq(typing.size(), 2, "talk and the face of the mood by turns")
	assert_true(typing.has(Portraits.TALK) and typing.has(Portraits.GRUMPY))
	assert_true(resting.size() == 2 and resting.has(Portraits.BLINK), "blinks")
	assert_eq(happy.keys(), [Portraits.HAPPY] as Array[StringName], "only a neutral face blinks")


func test_hearts_in_halves_and_words() -> void:
	assert_eq(FriendInfo.halves(0), 0)
	assert_eq(FriendInfo.halves(9), 0)
	assert_eq(FriendInfo.halves(10), 1, "half a heart")
	assert_eq(FriendInfo.halves(65), 6)
	assert_eq(FriendInfo.halves(100), 10)
	assert_eq(FriendInfo.text(&"smith", 65), "3 of 5 hearts: prices 9 % lower")
	assert_eq(FriendInfo.text(&"smith", 5), "0 of 5 hearts: gifts and jobs add more")
	assert_false(FriendInfo.text(&"hermit", 65).contains("price"), "the Hermit has no shop")


func test_hearts_fill_one_half_after_the_other() -> void:
	var row: HeartsRow = HeartsRow.new()
	row.set_friend(&"hermit", 30)
	assert_eq(row.shown_halves(), 3, "a new NPC: at once")
	assert_false(row.asked)
	row.set_friend(&"hermit", 50)
	assert_eq(row.shown_halves(), 3, "starts from before")
	assert_true(row.asked, "tells what they are worth")
	row.advance(HeartsRow.FILL_SECONDS)
	assert_eq(row.shown_halves(), 4)
	row.advance(2.0)
	assert_eq(row.shown_halves(), 5)
	row.advance(HeartsRow.TELL_SECONDS)
	assert_false(row.asked, "and is quiet again")
	row.set_friend(&"hermit", 10)
	assert_eq(row.shown_halves(), 1, "fewer: at once")
	row.set_friend(&"smith", 100)
	assert_eq(row.shown_halves(), 10, "another NPC: no show")
	row.free()


func test_a_gift_only_at_the_start_and_once_a_day() -> void:
	var player: PlayerState = _fx.player
	assert_false(GiftModel.offer(_fx.state, 1)["shown"], "talking to nobody")
	_fx.run(TalkCommand.new(_fx.npc(&"hermit").id))
	assert_eq(GiftModel.offer(_fx.state, 1), {"shown": true, "enabled": false, "reason": GiftModel.NOTHING})
	player.inventory.set_slot(0, ItemStack.new(ShopDef.MONEY, 5))
	assert_eq(GiftModel.offer(_fx.state, 1)["reason"], GiftModel.NOTHING, "coins are no gift")
	player.inventory.set_slot(3, ItemStack.new(&"berries", 2))
	assert_eq(GiftModel.slots(player), [3] as Array[int])
	assert_true(GiftModel.offer(_fx.state, 1)["enabled"])
	_fx.run(GiveGiftCommand.new(_fx.npc(&"hermit").id, 3))
	assert_false(GiftModel.offer(_fx.state, 1)["shown"], "at the answer: no second gift")
	_fx.run(CloseDialogueCommand.new())
	_fx.run(TalkCommand.new(_fx.npc(&"hermit").id))
	assert_eq(GiftModel.offer(_fx.state, 1)["reason"], GiftModel.GIVEN_TODAY)
	assert_eq(DialogueModel.view(_fx.state, 1)["gift"]["reason"], GiftModel.GIVEN_TODAY, "the window knows")


func test_gift_pages() -> void:
	var all: Array[int] = []
	for i: int in 8:
		all.append(i)
	assert_eq(GiftModel.page_count(0), 1)
	assert_eq(GiftModel.page_count(8), 1, "eight fit")
	assert_eq(GiftModel.page_of(all, 0), all)
	all.append(8)
	assert_eq(GiftModel.page_count(9), 2, "the last key turns the page")
	assert_eq(GiftModel.page_of(all, 0).size(), 7)
	assert_eq(GiftModel.page_of(all, 1), [7, 8] as Array[int])
	assert_eq(GiftModel.page_of(all, 2), GiftModel.page_of(all, 0), "wraps around")


func test_giving_with_the_number_keys() -> void:
	_fx.player.inventory.set_slot(4, ItemStack.new(&"berries", 2))
	var box: DialogueBox = _open_box(&"hermit")
	var gift_key: int = DialogueModel.gift_number(box.view()) - 1
	assert_eq(gift_key, box.choice_rows.size(), "the number after the choices")
	box.press_key(gift_key)
	assert_false(box.gifts_open(), "the first press shows the whole text")
	box.press_key(gift_key)
	assert_true(box.gifts_open())
	assert_false(box.choices_box.visible, "in place of the choices")
	box.press_key(3)
	assert_true(_sent.is_empty(), "nothing on that key")
	box.press_key(0)
	assert_eq(_sent.size(), 1)
	var gift: GiveGiftCommand = _sent[0] as GiveGiftCommand
	assert_not_null(gift)
	assert_eq(gift.slot, 4, "the inventory slot behind the first place")
	box.press_key(0)
	assert_eq(_sent.size(), 1, "waits for the answer")
	_fx.run(gift)
	box.bind(_fx.state)
	assert_false(box.gifts_open(), "the answer closes the strip")
	assert_true(String(box.view()["node"]).begins_with("gift_"))
	assert_eq(DialogueModel.gift_number(box.view()), 0, "not offered again")


func test_strip_names_the_thing_under_the_mouse() -> void:
	for i: int in 10:
		_fx.player.inventory.set_slot(i, ItemStack.new(&"berries", i + 1))
	var strip: GiftStrip = GiftStrip.new()
	strip.start(_fx.player)
	strip.page_changed.connect(func() -> void: strip.bind(_fx.player))
	assert_eq(strip.title_label.text, GiftStrip.TITLE)
	strip.slots[1].hover_changed.emit(strip.slots[1], true)
	assert_eq(strip.title_label.text, "Give Berries?")
	assert_true(strip.slots[1].drop_target)
	strip.press_key(GiftModel.PAGE - 1)
	assert_eq(strip.page(), 1, "More")
	assert_eq(strip.title_label.text, GiftStrip.TITLE)
	assert_eq(strip.slots[0].ref.index, 7)
	strip.free()


func test_a_friend_sees_the_normal_price_struck_through() -> void:
	var trader: EntityState = Npcs.spawn(_fx.state, Npcs.TRADER, TRADER_TILE)
	var before: Dictionary = {}
	for row: Dictionary in ShopModel.view(_fx.state, 1, trader.id)["buy"]:
		before[row["entry"]] = row["price"]
		assert_eq(row["price"], row["full_price"], "a stranger pays the normal price")
	Friendship.bond_of(_fx.player, Npcs.TRADER).friendship = 100
	var view: Dictionary = ShopModel.view(_fx.state, 1, trader.id)
	assert_eq(view["points"], 100)
	var lower: int = 0
	for row: Dictionary in view["buy"]:
		assert_eq(row["full_price"], before[row["entry"]])
		lower += 1 if row["price"] < row["full_price"] else 0
	assert_true(lower > 0, "five hearts: 15 % less")
	var panel: ShopPanel = ShopPanel.new()
	panel.set_npc(trader.id)
	panel.bind(_fx.state)
	var struck: int = 0
	for old: Node in panel.find_children("*", "Label", true, false):
		struck += 1 if old is OldPrice and not (old as OldPrice).text.is_empty() else 0
	assert_eq(struck, lower, "only where it is lower")
	panel.free()


func test_every_name_fits_in_the_shop() -> void:
	var room: int = ShopPanel.NAME_WIDTH + mini(ShopPanel.HAVE_WIDTH - ShopPanel.OLD_PRICE_WIDTH, 0)
	for shop_id: StringName in ContentDB.shop_ids():
		for entry: Dictionary in ContentDB.shop(shop_id).entries:
			var item: ItemDef = ContentDB.item(entry["item"])
			if item == null:
				continue
			var width: int = ceili(TextWrap.theme_font().get_string_size(item.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1,
					TextWrap.theme_font_size()).x)
			assert_true(width <= room, "%s: %d of %d px" % [item.display_name, width, room])
