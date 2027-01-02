extends Control

@onready var _music: CheckButton = %MusicToggle
@onready var _music_volume: HSlider = %MusicVolume
@onready var _sound: CheckButton = %SoundToggle
@onready var _motion: CheckButton = %MotionToggle
@onready var _deep: CheckButton = %DeepToggle
@onready var _teacher_side: OptionButton = %TeacherSideSelect
@onready var _think_time: OptionButton = %ThinkTimeSelect
@onready var _bench_btn: Button = %BenchmarkButton
@onready var _bench_info: Label = %BenchmarkInfo
@onready var _bench_dialog: ConfirmationDialog = %BenchmarkDialog
@onready var _back: Button = %BackButton
@onready var _avatar_pic: TextureRect = %AvatarPortrait
@onready var _avatar_btn: Button = %AvatarButton

const _TEACHER_RIGHT_ID := 0
const _TEACHER_LEFT_ID := 1

func _ready() -> void:
	_music.button_pressed = Settings.music_enabled
	_music.toggled.connect(func(pressed: bool) -> void:
		Settings.set_music_enabled(pressed)
		SoundManager.refresh_music()
		_sync_music_volume())
	_music_volume.value = Settings.music_volume
	_music_volume.value_changed.connect(func(percent: float) -> void:
		Settings.set_music_volume(int(percent))
		SoundManager.apply_music_volume())
	_sync_music_volume()
	_sound.button_pressed = Settings.sound_enabled
	_sound.toggled.connect(_on_sound_toggled)
	_motion.button_pressed = Settings.reduce_motion
	_motion.toggled.connect(func(pressed: bool): Settings.set_reduce_motion(pressed))
	_deep.button_pressed = Settings.deep_reading
	_deep.toggled.connect(func(pressed: bool) -> void:
		Settings.set_deep_reading(pressed)
		_refresh_bench_info())
	# Spell the state out next to the switch: the switch art alone was
	# too easy to misread.
	for t: CheckButton in [_music, _sound, _motion, _deep]:
		_sync_switch_text(t, t.button_pressed)
		t.toggled.connect(func(on: bool) -> void: _sync_switch_text(t, on))
	BackGuard.watch(_teacher_side)

	_teacher_side.clear()
	_teacher_side.add_item("右側", _TEACHER_RIGHT_ID)
	_teacher_side.add_item("左側", _TEACHER_LEFT_ID)
	_teacher_side.select(_teacher_side.get_item_index(
		_TEACHER_LEFT_ID if Settings.teacher_side == "left" else _TEACHER_RIGHT_ID))
	_teacher_side.item_selected.connect(_on_teacher_side_changed)

	BackGuard.watch(_think_time)
	_think_time.clear()
	for i in Settings.THINK_TIMES.size():
		_think_time.add_item("%s（通常 %d 秒まで）" % [
			Settings.THINK_TIMES[i]["name"], Settings.longest_wait_ms(i) / 1000], i)
	_think_time.select(Settings.think_time)
	_think_time.item_selected.connect(func(idx: int) -> void:
		Settings.set_think_time(idx)
		_refresh_bench_info())
	ModalBlur.attach(_bench_dialog)
	_bench_dialog.confirmed.connect(_on_recommendation_accepted)
	_bench_btn.pressed.connect(_on_benchmark_pressed)
	_refresh_bench_info()

	_avatar_pic.texture = RoundedPortrait.thumbnail(Settings.avatar_path(Settings.avatar_id), 192)
	_avatar_btn.text = "変更" if Settings.avatar_id != "" else "選ぶ"
	_avatar_btn.pressed.connect(func() -> void:
		AvatarPicker.open("res://scenes/SettingsScreen.tscn"))

	_back.pressed.connect(_on_back)
	if Settings.start_benchmark:
		Settings.start_benchmark = false
		_on_benchmark_pressed()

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
	if BackGuard.swallows_back([_teacher_side, _think_time]):
		return
	_on_back()

# Nothing to adjust while the music is off.
func _sync_music_volume() -> void:
	_music_volume.editable = Settings.music_enabled
	_music_volume.modulate.a = 1.0 if Settings.music_enabled else 0.5

func _sync_switch_text(t: CheckButton, on: bool) -> void:
	t.text = "オン" if on else "オフ"

# --- AI benchmark (性能を測る) ----------------------------------------------

var _bench := AiBenchmark.new()

func _on_benchmark_pressed() -> void:
	if _bench.is_started():
		_bench.cancel()
		_refresh_bench_info()
		return
	_bench.start()
	_bench_btn.text = "中止"

func _process(_delta: float) -> void:
	if not _bench.is_started():
		return
	if _bench.is_running():
		_bench_info.text = "計測中… %d%%" % int(_bench.progress() * 100.0)
		return
	var speed := _bench.finish()
	if speed <= 0.0:
		_refresh_bench_info()
		_bench_info.text = "計測できませんでした。"
		return
	Settings.set_benchmark_result(speed, _bench.threads, _bench.one_thread_speed)
	_refresh_bench_info()
	var best: int = Settings.recommended_think_time(Settings.search_speed())
	if best != Settings.think_time:
		_bench_dialog.dialog_text = "この端末では「%s」（通常 %d 秒まで）が\nおすすめです。変更しますか？" % [
			Settings.THINK_TIMES[best]["name"], Settings.longest_wait_ms(best) / 1000]
		_bench_dialog.popup_centered()

func _on_recommendation_accepted() -> void:
	var best: int = Settings.recommended_think_time(Settings.search_speed())
	Settings.set_think_time(best)
	_think_time.select(best)
	_refresh_bench_info()

func _refresh_bench_info() -> void:
	if _bench.is_started():
		return  # the progress text is showing
	_bench_btn.text = "性能を測る"
	var speed: float = Settings.search_speed()
	if speed <= 0.0:
		_bench_info.text = "約 10 秒で、この端末に合う時間を調べます。"
		return
	var best: int = Settings.recommended_think_time(speed)
	_bench_info.text = "Lv 8 の読みの量：1 手に約 %d 万局面\nおすすめ：%s" % [
		Settings.top_level_nodes(Settings.think_time, speed) / 10_000, Settings.THINK_TIMES[best]["name"]]

func _exit_tree() -> void:
	_bench.cancel()

func _on_sound_toggled(pressed: bool) -> void:
	Settings.set_sound_enabled(pressed)

func _on_teacher_side_changed(idx: int) -> void:
	var id: int = _teacher_side.get_item_id(idx)
	Settings.set_teacher_side("left" if id == _TEACHER_LEFT_ID else "right")

func _on_back() -> void:
	SceneTransition.go_to("res://scenes/MainMenu.tscn")
