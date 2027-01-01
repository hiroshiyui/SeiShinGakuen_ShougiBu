class_name ThinkingGlow
extends ColorRect

# The breathing border and the ripples around a portrait while its owner is
# thinking. It follows `target` instead of being its child, so that it can
# lie behind the whole layout: the ripples then pass under the 持ち駒 row,
# the name and the board rather than over them.

const _SHADER := preload("res://assets/shaders/thinking_glow.gdshader")
const FADE_SEC := 0.4

var target: Control = null
var radius := 6.0  # of the portrait's corners
var margin := 48.0  # how far the ripples spread

var _tween: Tween = null
var _active := false
var _elapsed := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	set_process(false)

func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _SHADER
	mat.set_shader_parameter("margin", margin)
	mat.set_shader_parameter("radius", radius)
	material = mat

# Counted here rather than with the shader's TIME, so that every turn starts
# with a breath in: the weaker opponents answer within a second or two.
func _process(delta: float) -> void:
	_elapsed += delta
	_follow_target()
	(material as ShaderMaterial).set_shader_parameter("elapsed", _elapsed)

func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if active:
		(material as ShaderMaterial).set_shader_parameter("motion", 0.0 if Settings.reduce_motion else 1.0)
		_elapsed = 0.0
		_follow_target()
		visible = true
		set_process(true)
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0 if active else 0.0, Settings.anim(FADE_SEC))
	if not active:
		_tween.tween_callback(hide)
		_tween.tween_callback(set_process.bind(false))

func _follow_target() -> void:
	size = target.size + Vector2.ONE * 2.0 * margin
	global_position = target.global_position - Vector2.ONE * margin
	(material as ShaderMaterial).set_shader_parameter("size", size)
