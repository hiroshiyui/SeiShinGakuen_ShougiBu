extends SceneTree

# Theme music: which screen plays what, the 音楽 switch, and the loop. Run
# headless:
#   godot --headless -s res://scripts/tests/music_tests.gd --path .
#
# It sets Settings.music_enabled without the setter, which would save it, and
# the game screen gets its own save files.

const _SAVE := "user://music_test_save.cfg"
const _PREFS := "user://music_test_prefs.cfg"

var _fails: int = 0
var _sound: Node
var _settings: Node
var _player: AudioStreamPlayer

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	_sound = root.get_node("SoundManager")
	_settings = root.get_node("Settings")
	_player = _sound._music
	_settings._set_storage_paths_for_test(_SAVE, _PREFS)
	_settings.mode = _settings.Mode.H_VS_H
	_settings.music_enabled = true
	_settings.music_volume = _settings.MUSIC_VOLUME_DEFAULT
	_sound.apply_music_volume()
	_settings.avatar_prompted = true  # or the title opens the avatar picker

	_test_tracks()
	await _test_screens()
	await _test_switch()
	await _test_volume()
	await _test_loop()
	await _test_jingle()
	await _test_game()

	for path: String in [_SAVE, _PREFS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

	if _fails > 0:
		push_error("FAILED %d check(s)" % _fails)
	else:
		print("All music tests passed")
	quit(1 if _fails > 0 else 0)

func _check(name: String, ok: bool) -> void:
	if ok:
		print("  ok    %s" % name)
	else:
		_fails += 1
		push_error("  FAIL  %s" % name)

func _test_tracks() -> void:
	for scene: String in _sound.SCENE_MUSIC:
		_check("%s exists" % scene.get_file(), ResourceLoader.exists(scene))
		var track: String = _sound.SCENE_MUSIC[scene]
		if track == _sound.KEEP_MUSIC:
			continue
		var stream := load("res://assets/music/%s.ogg" % track) as AudioStreamOggVorbis
		_check("its track %s loops, after an intro" % track,
			stream != null and stream.loop and stream.loop_offset > 0.0)

func _open(path: String) -> Node:
	var scene: Node = load(path).instantiate()
	root.add_child(scene)
	await process_frame
	return scene

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _test_screens() -> void:
	var title := await _open("res://scenes/MainMenu.tscn")
	_check("the title screen plays its theme", _player.playing)
	_check("it starts quiet", _player.volume_linear < 0.2)
	await _wait(_sound.MUSIC_FADE_IN_SEC + 0.3)
	_check("and fades in to full volume", is_equal_approx(_player.volume_linear, 1.0))
	title.free()
	var avatars := await _open("res://scenes/AvatarPicker.tscn")
	_check("the avatar picker lets it go on",
		_player.playing and _sound._music_playing == "title"
		and _player.get_playback_position() > 1.0)
	avatars.free()
	var before := _player.get_playback_position()
	var picker := await _open("res://scenes/CharacterPicker.tscn")
	await _wait(0.5)
	_check("the opponent picker lets it go on at full volume",
		_player.playing and _sound._music_playing == "title"
		and is_equal_approx(_player.volume_linear, 1.0)
		and _player.get_playback_position() > before)
	picker.free()
	var settings := await _open("res://scenes/SettingsScreen.tscn")
	_check("settings fades the title theme out first",
		_player.playing and _sound._music_playing == "title")
	await _wait(_sound.MUSIC_FADE_OUT_SEC + _sound.MUSIC_FADE_IN_SEC + 0.4)
	_check("and then fades its own theme in",
		_player.playing and _sound._music_playing == "settings"
		and is_equal_approx(_player.volume_linear, 1.0))
	settings.free()
	var lobby := await _open("res://scenes/NetworkLobby.tscn")
	await _wait(_sound.MUSIC_FADE_OUT_SEC / 2)
	_check("the LAN lobby fades the music out gradually",
		_player.playing and _player.volume_linear > 0.1 and _player.volume_linear < 0.9)
	await _wait(_sound.MUSIC_FADE_OUT_SEC / 2 + 0.3)
	_check("and then stops it", not _player.playing)
	lobby.free()

func _test_switch() -> void:
	_settings.music_enabled = false
	var title := await _open("res://scenes/MainMenu.tscn")
	_check("no music when 音楽 is off", not _player.playing)
	_settings.music_enabled = true
	_sound.refresh_music()
	_check("turning it on starts the music", _player.playing)
	await _wait(1.0)
	_settings.music_enabled = false
	_sound.refresh_music()
	await _wait(0.3)
	_settings.music_enabled = true
	_sound.refresh_music()
	await _wait(_sound.MUSIC_FADE_IN_SEC + 0.3)
	_check("off and on again at once comes back up without starting over",
		_player.playing and is_equal_approx(_player.volume_linear, 1.0)
		and _player.get_playback_position() > 2.5)
	title.free()

func _test_volume() -> void:
	var bus := AudioServer.get_bus_index("Music")
	_check("the music has its own bus", bus > 0 and _player.bus == &"Music")
	var screen := await _open("res://scenes/SettingsScreen.tscn")
	var slider: HSlider = screen.get_node("%MusicVolume")
	_check("the slider starts in the middle, and so does the volume", slider.value == 50.0
		and is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.25))
	slider.value = 100
	_check("the slider turns the music up to full volume",
		is_equal_approx(AudioServer.get_bus_volume_linear(bus), 1.0))
	slider.value = 50
	_check("the slider turns the music down at once",
		_settings.music_volume == 50
		and is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.25))
	_check("and nothing else", is_zero_approx(AudioServer.get_bus_volume_db(0)))
	await _wait(_sound.MUSIC_FADE_OUT_SEC + _sound.MUSIC_FADE_IN_SEC + 0.4)
	_check("a fade does not undo it", is_equal_approx(_player.volume_linear, 1.0)
		and is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.25))
	var toggle: CheckButton = screen.get_node("%MusicToggle")
	toggle.button_pressed = false
	_check("no slider while 音楽 is off", not slider.editable)
	toggle.button_pressed = true
	_check("and again when it is on", slider.editable)
	screen.free()

func _test_jingle() -> void:
	_sound.play_music("game")
	await _wait(0.3)
	_sound.play_music("game_over")
	await _wait(_sound.MUSIC_FADE_OUT_SEC + 0.2)
	_check("the jingle follows the fade-out at full volume",
		_player.playing and _sound._music_playing == "game_over"
		and is_equal_approx(_player.volume_linear, 1.0))
	var length: float = _player.stream.get_length()
	_check("it is short (%.1f s)" % length, length < 10.0)
	await _wait(length + 0.3)
	_check("and is heard only once", not _player.playing)
	_sound.play_music("game")
	_check("the next game has its theme again",
		_player.playing and _sound._music_playing == "game")
	_sound.play_music("")
	await _wait(_sound.MUSIC_FADE_OUT_SEC + 0.3)

func _test_game() -> void:
	var net: Node = root.get_node("NetSession")
	var game := await _open("res://scenes/Main.tscn")
	_check("a game has its theme", _player.playing and _sound._music_playing == "game")
	game.free()

	net.in_game = true
	game = await _open("res://scenes/Main.tscn")
	await _wait(_sound.MUSIC_FADE_OUT_SEC + 0.3)
	_check("a LAN game is silent", game._lan and not _player.playing)
	game._end_game("引き分け", "千日手")
	await _wait(0.3)
	_check("it ends without the jingle", not _player.playing)
	game._reset_game()
	await _wait(0.3)
	_check("and a rematch is silent too", not _player.playing)
	game.free()
	net.close()

func _test_loop() -> void:
	for track in ["title", "settings", "game", "tsume", "review", "credits"]:
		var stream: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % track)
		_player.stream = stream
		_player.play(stream.get_length() - 0.5)
		await _wait(1.5)
		var at := _player.get_playback_position()
		_check("%s: the end leads back into the body (now at %.1f s)" % [track, at],
			_player.playing and at > stream.loop_offset and at < stream.loop_offset + 2.0)
		_player.stop()
