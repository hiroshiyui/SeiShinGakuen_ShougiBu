extends Control

signal pressed

@onready var _piece_view: Control = $PieceView
@onready var _count_label: Label = $CountLabel
@onready var _selected_border: Panel = $SelectedBorder
@onready var _invalid_flash: ColorRect = $InvalidFlash

var kind: int = 0
var count: int = 0:
	set(v):
		count = v
		_update_ui()

func _ready() -> void:
	_update_ui()

func setup(p_kind: int, p_text: String, p_is_gote: bool) -> void:
	kind = p_kind
	_piece_view.text = p_text
	_piece_view.is_gote = p_is_gote

# A frame as well as the tint: yellow on the amber tray is hard to see,
# and a tint alone says nothing to a colour-blind player.
func set_selected(on: bool) -> void:
	_selected_border.visible = on
	if on:
		modulate = Color(1.0, 0.9, 0.5)
	else:
		modulate = Color.WHITE

# Same red "no" as Square.flash_invalid: this piece has no legal drop.
func flash_invalid() -> void:
	_invalid_flash.modulate.a = 1.0
	_invalid_flash.visible = true
	var tween := create_tween()
	tween.tween_property(_invalid_flash, "modulate:a", 0.0, 0.3)
	tween.tween_callback(_invalid_flash.hide)

func _update_ui() -> void:
	if _count_label:
		# A number badge in the piece's empty top-right corner; "×N"
		# at the bottom used to sit on the kanji.
		_count_label.text = str(count)
		_count_label.visible = count > 1

# Android delivers a tap twice (touch + emulated mouse); listen to one
# source per platform, as Square.gd does (docs/android-gotchas.md).
func _gui_input(event: InputEvent) -> void:
	var is_press := false
	if OS.has_feature("mobile"):
		is_press = event is InputEventScreenTouch and event.pressed
	else:
		is_press = event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT
	if is_press:
		pressed.emit()
		accept_event()
