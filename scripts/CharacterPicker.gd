extends Control

@onready var _grid: GridContainer = %Grid
@onready var _portrait: TextureRect = %Portrait
@onready var _portrait_placeholder: ColorRect = %PortraitPlaceholder
@onready var _portrait_missing: Label = %PortraitMissingLabel
@onready var _name: Label = %DisplayName
@onready var _level_strength: Label = %LevelStrength
@onready var _record: Label = %Record
@onready var _tagline: Label = %Tagline
@onready var _intro: Label = %Introduction
@onready var _back_btn: Button = %BackButton
@onready var _confirm_btn: Button = %ConfirmButton
@onready var _root: VBoxContainer = %Root

const _CARD_SCENE: PackedScene = preload(
	"res://scenes/components/CharacterCard.tscn")

var _chars: Array[CharacterProfile] = []
var _highlighted: int = -1
var _card_buttons: Array[CharacterCard] = []
var _card_group: ButtonGroup = ButtonGroup.new()
# Offers the AI benchmark the first time a Lv 8 character is picked.
var _bench_dialog: ConfirmationDialog

func _ready() -> void:
	_chars = Settings.list_characters()
	_populate_grid()
	_back_btn.pressed.connect(_on_back)
	_confirm_btn.pressed.connect(_on_confirm)
	_bench_dialog = ConfirmationDialog.new()
	_bench_dialog.title = "考慮時間"
	_bench_dialog.ok_button_text = "調べる"
	_bench_dialog.cancel_button_text = "あとで"
	_bench_dialog.confirmed.connect(_on_benchmark_accepted)
	_bench_dialog.canceled.connect(_on_back)
	add_child(_bench_dialog)
	ModalBlur.attach(_bench_dialog)
	_apply_safe_area()
	get_tree().root.size_changed.connect(_apply_safe_area)
	# Restore the previously-chosen card if any, else default to the
	# character whose level matches Settings.ai_level so the picker
	# opens on a sensible default rather than the first cell.
	var initial := _index_of_id(Settings.selected_character_id)
	if initial < 0:
		initial = _index_of_level(Settings.ai_level)
	if initial < 0 and _chars.size() > 0:
		initial = 0
	if initial >= 0:
		_highlight(initial)

func _populate_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_card_buttons.clear()
	for i in _chars.size():
		var card: CharacterCard = _CARD_SCENE.instantiate()
		card.button_group = _card_group
		card.setup(_chars[i])
		card.pressed.connect(_on_card_pressed.bind(i))
		_grid.add_child(card)
		_card_buttons.append(card)

func _try_load_portrait(profile: CharacterProfile) -> Texture2D:
	if profile.portrait_dir == "":
		return null
	var path := profile.portrait_dir.path_join("neutral.webp")
	if not ResourceLoader.exists(path):
		return null
	return load(path)

func _on_card_pressed(idx: int) -> void:
	# Tap-to-confirm shortcut: re-tapping the highlighted card commits.
	if idx == _highlighted:
		_on_confirm()
		return
	_highlight(idx)

func _highlight(idx: int) -> void:
	if idx < 0 or idx >= _chars.size():
		return
	_highlighted = idx
	# Setting button_pressed in a button_group auto-deselects siblings.
	_card_buttons[idx].button_pressed = true
	_update_detail(_chars[idx])

func _update_detail(profile: CharacterProfile) -> void:
	_name.text = profile.display_name
	_level_strength.text = "Lv.%d  %s" % [profile.level, profile.strength_label]
	var rec := Settings.character_record(profile.id)
	_record.text = "あなたの戦績  %d勝 %d敗" % [rec["wins"], rec["losses"]]
	_tagline.text = profile.tagline
	_intro.text = profile.introduction
	var tex := _try_load_portrait(profile)
	_portrait.texture = tex
	_portrait_placeholder.visible = tex == null
	_portrait_missing.visible = tex == null

func _index_of_id(cid: String) -> int:
	if cid == "":
		return -1
	for i in _chars.size():
		if _chars[i].id == cid:
			return i
	return -1

func _index_of_level(lvl: int) -> int:
	for i in _chars.size():
		if _chars[i].level == lvl:
			return i
	return -1

func _apply_safe_area() -> void:
	# Shares Settings.safe_area_insets with the other screens so the
	# top-cutout / bottom-nav-bar clearance stays consistent app-wide.
	Settings.apply_safe_area_to(_root)

func _on_confirm() -> void:
	if _highlighted < 0 or _highlighted >= _chars.size():
		_on_back()
		return
	var profile := _chars[_highlighted]
	Settings.select_character(profile)
	if Settings.should_offer_benchmark(profile.level):
		Settings.mark_benchmark_offered()
		_bench_dialog.dialog_text = ("%sは、端末が速いほど深く読みます。\n"
			+ "この端末に合う考慮時間を調べますか？\n"
			+ "約 10 秒で終わり、設定からいつでもできます。") % profile.display_name
		_bench_dialog.popup_centered()
		return
	_back_btn.disabled = true
	_confirm_btn.disabled = true
	SceneTransition.go_to("res://scenes/MainMenu.tscn")

func _on_benchmark_accepted() -> void:
	_back_btn.disabled = true
	_confirm_btn.disabled = true
	Settings.start_benchmark = true
	SceneTransition.go_to("res://scenes/SettingsScreen.tscn")

func _on_back() -> void:
	_back_btn.disabled = true
	_confirm_btn.disabled = true
	SceneTransition.go_to("res://scenes/MainMenu.tscn")

var _back_handled_frame: int = -1

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	_handle_back()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()

func _handle_back() -> void:
	var f: int = Engine.get_process_frames()
	if _back_handled_frame == f:
		return
	_back_handled_frame = f
	_on_back()
