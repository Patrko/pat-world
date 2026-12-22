class_name MenuAudio
extends Node
## Sound of the main menu (SPEC 10.1): the menu music, and the interface sounds of its
## screens. Added by MainMenu last in its _ready(). The world's counterpart is
## AudioDirector.

var effects: EffectPlayer = null
var ui: UiSounds = null


func _init() -> void:
	name = "MenuAudio"
	effects = EffectPlayer.new()
	add_child(effects)
	ui = UiSounds.new(effects)
	add_child(ui)


## Hooks the menu's screens. Call after they are built.
func setup(menu: MainMenu) -> void:
	SoundBank.preload_all([SoundBank.MUSIC_MENU])
	ui.watch(menu.root, true)
	menu.screen_changed.connect(_on_screen_changed)
	menu.confirm.cancelled.connect(_on_cancelled)


func _ready() -> void:
	MusicDeck.play(SoundBank.MUSIC_MENU)


## Every way back to the main screen that was not a button (Esc) sounds like "Back".
func _on_screen_changed(screen: StringName) -> void:
	if screen == MainMenu.SCREEN_MAIN:
		ui.queue(SoundBank.UI_BACK)


func _on_cancelled() -> void:
	ui.queue(SoundBank.UI_BACK)
