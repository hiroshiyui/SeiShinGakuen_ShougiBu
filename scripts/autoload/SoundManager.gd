extends Node

# Scene -> theme music, a file in assets/music/ (tools/gen_music.py). Going
# between two scenes with the same track does not interrupt it; a scene that
# is not listed is silent.
const SCENE_MUSIC := {
	"res://scenes/MainMenu.tscn": "title",
	# A side trip from the title: its theme goes on. NetworkLobby is left out
	# on purpose: LAN players sit together, and two phones would clash.
	"res://scenes/CharacterPicker.tscn": "title",
	"res://scenes/SettingsScreen.tscn": "settings",
	# GameController asks for "game" itself, unless it is a LAN game.
	"res://scenes/Main.tscn": KEEP_MUSIC,
	"res://scenes/TsumeShogi.tscn": "tsume",
	# 棋譜検討: the list and the board.
	"res://scenes/KifuLibrary.tscn": "review",
	"res://scenes/KifuReviewer.tscn": "review",
	"res://scenes/Credits.tscn": "credits",
	# A short visit from the title (first launch) or from settings.
	"res://scenes/AvatarPicker.tscn": KEEP_MUSIC,
}
# As a track in SCENE_MUSIC: let whatever is playing go on.
const KEEP_MUSIC := "*"
const MUSIC_BUS := "Music"
const MUSIC_FADE_IN_SEC := 1.5
const MUSIC_FADE_OUT_SEC := 1.0

var _sound_cache := {}
var _music: AudioStreamPlayer
var _music_name := ""  # asked for
var _music_playing := ""  # in the player, perhaps fading out
var _music_fade: Tween

func _ready() -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, MUSIC_BUS)
	apply_music_volume()
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)
	# Auto-wire a click SFX on every BaseButton (Button, CheckButton,
	# OptionButton, the 投了/待った/閉じる buttons, suggestion rows, etc.)
	# so we don't have to touch each call site. `node_added` only fires for
	# future additions, so we also sweep the already-live tree once.
	get_tree().node_added.connect(_on_node_added)
	_hook_subtree(get_tree().root)

func _hook_subtree(node: Node) -> void:
	_on_node_added(node)
	for child in node.get_children():
		_hook_subtree(child)

func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_play_click):
		node.pressed.connect(_play_click)
	# A screen: SceneTree.scene_changed does not fire for the first one.
	elif node.get_parent() == get_tree().root and node.scene_file_path != "":
		var track: String = SCENE_MUSIC.get(node.scene_file_path, "")
		if track != KEEP_MUSIC:
			play_music(track)

# Play this track from assets/music/ until another one is asked for. One
# that does not loop, such as "game_over", is heard once and then it is quiet.
# "" fades the music out.
func play_music(track: String) -> void:
	if track == _music_name:
		return
	_music_name = track
	refresh_music()

# Fade to what the track and Settings.music_enabled ask for. A track that is
# still fading out comes back up where it is; another track waits for the
# fade-out and then fades in from its beginning.
func refresh_music() -> void:
	if _music_fade != null:
		_music_fade.kill()
		_music_fade = null
	var wanted := _music_name if Settings.music_enabled else ""
	if _music.playing and wanted != _music_playing:
		_fade_music(0.0, MUSIC_FADE_OUT_SEC)
		_music_fade.tween_callback(_music.stop)
		if wanted != "":
			_music_fade.tween_callback(_start_music.bind(wanted))
	elif _music.playing:
		_fade_music(1.0, MUSIC_FADE_IN_SEC)
	elif wanted != "":
		_start_music(wanted)

# The player's volume belongs on the bus: the fades move the track's own volume.
# Squared, because the ear hears half the amplitude as much more than half.
func apply_music_volume() -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(MUSIC_BUS),
		pow(Settings.music_volume / 100.0, 2.0))

func _start_music(track: String) -> void:
	_music_playing = track
	_music.stream = load("res://assets/music/%s.ogg" % track)
	# A jingle would be half over before it had faded in.
	var loops: bool = _music.stream.loop
	_music.volume_linear = 0.0 if loops else 1.0
	_music.play()
	if loops:
		_fade_music(1.0, MUSIC_FADE_IN_SEC)

func _fade_music(volume: float, seconds: float) -> void:
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_linear", volume, seconds) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _play_click() -> void:
	play("click")

func play(sound_name: String) -> void:
	if not Settings.sound_enabled:
		return
	var stream = _get_sound(sound_name)
	if stream == null:
		return
	
	var player := AudioStreamPlayer.new()
	add_child(player)
	player.stream = stream
	player.play()
	player.finished.connect(player.queue_free)

func _get_sound(sound_name: String) -> AudioStream:
	if _sound_cache.has(sound_name):
		return _sound_cache[sound_name]
	
	# FileAccess.file_exists() is false on Android for sound-file paths —
	# the APK only carries the imported .sample / .oggvorbisstr.
	# ResourceLoader.exists() works on both platforms (same gotcha as
	# PieceView's texture load).
	var path := ""
	for ext in [".ogg", ".wav"]:
		var candidate := "res://assets/sounds/%s%s" % [sound_name, ext]
		if ResourceLoader.exists(candidate):
			path = candidate
			break
	if path == "":
		push_error("Sound file does not exist: assets/sounds/%s.{ogg,wav}" % sound_name)
		return null

	var stream = load(path)
	if stream == null:
		# If load fails, it might be because the .import file isn't ready.
		# In Godot 4, .wav files are imported as AudioStreamWAV.
		push_error("Failed to load sound: " + path + ". (Wait for Godot to import it if you just added it)")
		return null
		
	_sound_cache[sound_name] = stream
	return stream
