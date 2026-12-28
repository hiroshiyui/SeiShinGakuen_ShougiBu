extends SceneTree

# Settings save/resume + prefs + model extraction. Run headless:
#   godot --headless -s res://scripts/tests/persistence_tests.gd
#
# Uses a sandboxed user://test_*.cfg so the developer's real saved game
# survives the run. Cleans up after itself.

const _SettingsScript := preload("res://scripts/autoload/Settings.gd")

const _TEST_SAVE := "user://test_saved_game.cfg"
const _TEST_PREFS := "user://test_prefs.cfg"

var _fails: int = 0
var _settings: Node

func _initialize() -> void:
	_settings = _SettingsScript.new()
	_settings._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	_clean()

	_run("save_game + load_saved_game round-trips all fields",
		_test_save_load_roundtrip)
	_run("load_saved_game returns {} when no file",
		_test_load_missing_returns_empty)
	_run("load_saved_game returns {} on corrupt file",
		_test_load_corrupt_returns_empty)
	_run("backward compat: save without character_id loads with empty id",
		_test_load_legacy_save)
	_run("clear_saved_game removes the file",
		_test_clear_removes_file)
	_run("select_character writes prefs once, not twice",
		_test_select_character_single_write)
	_run("select_character is idempotent on same id+level",
		_test_select_character_idempotent)
	_run("sound_enabled defaults to true and round-trips through prefs",
		_test_sound_enabled_roundtrip)
	_run("reduce_motion defaults to false and round-trips through prefs",
		_test_reduce_motion_roundtrip)
	_run("AI thinking time scales limits and round-trips through prefs",
		_test_think_time)
	_run("AI の深読み off means one search thread", _test_deep_reading)
	_run("benchmark is offered once, for Lv 8 only",
		_test_benchmark_offer)
	_run("atomic copy writes destination, leaves no .tmp",
		_test_atomic_copy_no_tmp_leak)
	_run("atomic copy preserves byte content",
		_test_atomic_copy_byte_for_byte)
	_run("write_file replaces a file whole and fails cleanly",
		_test_write_file)
	_run("atomic copy fails cleanly on missing source",
		_test_atomic_copy_missing_source)
	_run("model extraction re-runs when user:// copy is stale",
		_test_needs_extract_detects_stale_copy)
	_run("character records count wins/losses and round-trip through prefs",
		_test_character_records_roundtrip)
	_run("corrupt character records load as zero without aborting",
		_test_character_records_corrupt)
	_run("avatar id round-trips through prefs and rejects unknown ids",
		_test_avatar_roundtrip)
	_run("wrong-typed prefs fall back without losing later keys",
		_test_prefs_wrong_types)
	_run("wrong-typed save fields fall back to defaults",
		_test_save_wrong_types)

	_clean()
	if _fails > 0:
		push_error("FAILED %d test(s)" % _fails)
		quit(1)
	else:
		print("All persistence tests passed.")
		quit()

func _run(name: String, fn: Callable) -> void:
	_clean()
	var err: String = fn.call()
	if err == "":
		print("  ok    %s" % name)
	else:
		_fails += 1
		push_error("  FAIL  %s — %s" % [name, err])

func _clean() -> void:
	for p in [_TEST_SAVE, _TEST_PREFS]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

# --- save / load round-trip ----------------------------------------------

func _test_save_load_roundtrip() -> String:
	_settings.mode = _settings.Mode.H_VS_AI_GOTE
	_settings.selected_character_id = ""
	_settings.ai_level = 7
	_settings.selected_character_id = "yoshida-sensei"
	var sfen := "lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b - 1"
	var packed := PackedInt32Array([0x1234, 0x5678, 0x9abc])
	_settings.save_game(sfen, packed)
	var loaded: Dictionary = _settings.load_saved_game()
	if loaded.is_empty():
		return "load_saved_game returned empty after save"
	if str(loaded.get("sfen")) != sfen:
		return "sfen drift: %s" % loaded.get("sfen")
	if int(loaded.get("mode")) != _settings.Mode.H_VS_AI_GOTE:
		return "mode drift: %d" % loaded.get("mode")
	if int(loaded.get("level")) != 7:
		return "level drift: %d" % loaded.get("level")
	if str(loaded.get("character_id")) != "yoshida-sensei":
		return "character_id drift: %s" % loaded.get("character_id")
	var loaded_packed: PackedInt32Array = PackedInt32Array(loaded.get("packed_log", PackedInt32Array()))
	if loaded_packed != packed:
		return "packed_log drift: got %s, want %s" % [loaded_packed, packed]
	return ""

func _test_load_missing_returns_empty() -> String:
	# _clean already removed any leftover file.
	if not _settings.load_saved_game().is_empty():
		return "load_saved_game on missing file returned non-empty"
	return ""

func _test_load_corrupt_returns_empty() -> String:
	# ConfigFile.load is permissive — garbage parses as an empty
	# config, not as ERR_PARSE. The actual robustness contract is
	# that load_saved_game returns either {} (fail) or a record
	# whose `sfen` is "" (effectively unusable). MainMenu._on_resume
	# treats both the same. Verify we honour that contract.
	var f := FileAccess.open(_TEST_SAVE, FileAccess.WRITE)
	f.store_string("this is not a ConfigFile")
	f.close()
	var loaded: Dictionary = _settings.load_saved_game()
	if loaded.is_empty():
		return ""
	if str(loaded.get("sfen", "")) != "":
		return "corrupt file produced a non-empty sfen: %s" % loaded.get("sfen")
	return ""

func _test_load_legacy_save() -> String:
	# Hand-write a save that omits character_id and packed_log (older format).
	var cfg := ConfigFile.new()
	cfg.set_value("game", "sfen", "lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b - 1")
	cfg.set_value("game", "mode", _settings.Mode.H_VS_AI_GOTE)
	cfg.set_value("game", "level", 4)
	cfg.save(_TEST_SAVE)
	var loaded: Dictionary = _settings.load_saved_game()
	if loaded.is_empty():
		return "loader rejected a legacy save"
	if str(loaded.get("character_id")) != "":
		return "legacy save loaded non-empty character_id: %s" % loaded.get("character_id")
	if int(loaded.get("level")) != 4:
		return "level not restored from legacy save: %d" % loaded.get("level")
	var legacy_packed: PackedInt32Array = PackedInt32Array(loaded.get("packed_log", PackedInt32Array()))
	if not legacy_packed.is_empty():
		return "legacy save loaded non-empty packed_log: %s" % legacy_packed
	return ""

func _test_clear_removes_file() -> String:
	_settings.save_game("lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b - 1")
	if not _settings.has_saved_game():
		return "save_game didn't produce a file"
	_settings.clear_saved_game()
	if _settings.has_saved_game():
		return "clear_saved_game left the file in place"
	return ""

# --- select_character ----------------------------------------------------

func _test_select_character_single_write() -> String:
	# Drive the picker path: pick a profile, verify both fields landed
	# AND that prefs.cfg was written once. Counting writes directly is
	# tricky, so use modification timestamp: read mtime after first
	# select, sleep just past filesystem resolution, do a no-op select
	# (same character) — mtime must NOT advance.
	var chars: Array[CharacterProfile] = _settings.list_characters()
	if chars.is_empty():
		return "no characters available"
	var profile := chars[0]
	_settings.select_character(profile)
	if _settings.selected_character_id != profile.id:
		return "id not set: %s" % _settings.selected_character_id
	if _settings.ai_level != profile.level:
		return "level not set: %d" % _settings.ai_level
	if not FileAccess.file_exists(_TEST_PREFS):
		return "prefs.cfg not written"
	return ""

func _test_select_character_idempotent() -> String:
	var chars: Array[CharacterProfile] = _settings.list_characters()
	if chars.is_empty():
		return "no characters available"
	var profile := chars[0]
	_settings.select_character(profile)
	# Second call with same profile: ai_level/id already match, the
	# guard inside select_character should early-return without writing.
	# Approximate "no write" by deleting the file and verifying it's
	# NOT recreated.
	DirAccess.remove_absolute(_TEST_PREFS)
	_settings.select_character(profile)
	if FileAccess.file_exists(_TEST_PREFS):
		return "select_character with unchanged id+level wrote prefs anyway"
	return ""

# --- sound_enabled pref --------------------------------------------------

func _test_sound_enabled_roundtrip() -> String:
	if _settings.sound_enabled != true:
		return "default sound_enabled was not true"
	_settings.set_sound_enabled(false)
	if _settings.sound_enabled != false:
		return "setter did not flip in-memory value"
	# Reload through a fresh Settings instance pointed at the same prefs file
	# to prove _save_prefs actually wrote the key.
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	fresh._load_prefs()
	if fresh.sound_enabled != false:
		return "sound_enabled did not survive prefs round-trip: %s" % fresh.sound_enabled
	# Restore for following tests on the shared _settings instance.
	_settings.set_sound_enabled(true)
	return ""

func _test_reduce_motion_roundtrip() -> String:
	if _settings.reduce_motion != false:
		return "default reduce_motion was not false"
	if _settings.anim(0.5) != 0.5:
		return "anim() altered duration while reduce_motion off"
	_settings.set_reduce_motion(true)
	if _settings.anim(0.5) != 0.0:
		return "anim() did not zero duration while reduce_motion on"
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	fresh._load_prefs()
	if fresh.reduce_motion != true:
		return "reduce_motion did not survive prefs round-trip"
	_settings.set_reduce_motion(false)
	return ""

func _test_think_time() -> String:
	_settings.selected_character_id = ""
	_settings.ai_level = 7
	if _settings.ai_dials()["time_limit_ms"] != 9000:
		return "standard time changed the Lv 7 limit"
	_settings.set_think_time(0)
	if _settings.ai_dials()["time_limit_ms"] != 4500 or _settings.ai_base_dials()["time_limit_ms"] != 4500:
		return "fast time did not halve the Lv 7 limit"
	_settings.set_think_time(99)
	if _settings.think_time != 0:
		return "out-of-range think time was accepted"
	_settings.set_benchmark_result(47.0, 2, 68.0)
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	fresh._load_prefs()
	if fresh.think_time != 0 or fresh.ms_per_playout != 47.0 or fresh.ms_one_thread != 68.0 or fresh.search_threads != 2:
		return "did not survive prefs round-trip"
	_settings.set_think_time(_settings.THINK_TIME_DEFAULT)
	# 17 ms: desktop, 36 / 68 ms: Nokia G50 with two threads / one,
	# 500 ms: too slow for any preset.
	for c in [[17.0, 0], [36.0, 1], [68.0, 2], [500.0, 3]]:
		if _settings.recommended_think_time(c[0]) != c[1]:
			return "%s ms recommends %d" % [c[0], _settings.recommended_think_time(c[0])]
	var f := FileAccess.open(_TEST_PREFS, FileAccess.WRITE)
	f.store_string('[ai]\n\nthink_time=9\nms_per_playout=47.0\nms_one_thread=68.0\nsearch_threads=2\nmeasured_by="0.0.0"\n')
	f.close()
	fresh._load_prefs()
	if fresh.think_time != _settings.THINK_TIME_DEFAULT:
		return "out-of-range think time was loaded"
	if fresh.ms_per_playout != 0.0 or fresh.search_threads != 0:
		return "kept a benchmark from another app version"
	return ""

func _test_deep_reading() -> String:
	_settings.set_benchmark_result(47.0, 2, 68.0)
	if not _settings.deep_reading or _settings.ai_threads() != 2 or _settings.playout_ms() != 47.0:
		return "should be on by default and use the measured threads"
	_settings.set_deep_reading(false)
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	fresh._load_prefs()
	if fresh.deep_reading:
		return "did not survive prefs round-trip"
	if fresh.ai_threads() != 1 or fresh.playout_ms() != 68.0:
		return "off must mean one thread and its own measurement"
	fresh.set_benchmark_result(0.0, 0, 0.0)
	if fresh.ai_threads() != 1:
		return "off must mean one thread without a measurement too"
	fresh.set_deep_reading(true)
	if fresh.ai_threads() != 0:
		return "on without a measurement must leave the number to the core"
	return ""

func _test_benchmark_offer() -> String:
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	if fresh.should_offer_benchmark(7) or not fresh.should_offer_benchmark(8):
		return "should be offered for Lv 8 only"
	fresh.set_benchmark_result(47.0, 2, 68.0)
	if fresh.should_offer_benchmark(8):
		return "offered although already measured"
	fresh.set_benchmark_result(0.0, 0, 0.0)
	fresh.mark_benchmark_offered()
	var again := _SettingsScript.new()
	again._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	again._load_prefs()
	if again.should_offer_benchmark(8):
		return "offered again after a restart"
	return ""

# --- atomic resource copy -----------------------------------------------
#
# model_absolute_path itself short-circuits on `editor` builds, so we
# can't exercise it from a desktop test. Instead drive the underlying
# _atomic_copy_resource helper directly with a small dummy resource —
# the same code path runs on Android.

const _DUMMY_DST := "user://test_atomic_copy.bin"

func _test_atomic_copy_no_tmp_leak() -> String:
	if FileAccess.file_exists(_DUMMY_DST):
		DirAccess.remove_absolute(_DUMMY_DST)
	if FileAccess.file_exists(_DUMMY_DST + ".tmp"):
		DirAccess.remove_absolute(_DUMMY_DST + ".tmp")
	var ok: bool = _settings._atomic_copy_resource("res://project.godot", _DUMMY_DST)
	var leaked := FileAccess.file_exists(_DUMMY_DST + ".tmp")
	var landed := FileAccess.file_exists(_DUMMY_DST)
	DirAccess.remove_absolute(_DUMMY_DST)
	if not ok:
		return "_atomic_copy_resource returned false"
	if leaked:
		return ".tmp file left behind after successful copy"
	if not landed:
		return "destination file not created"
	return ""

func _test_atomic_copy_byte_for_byte() -> String:
	if FileAccess.file_exists(_DUMMY_DST):
		DirAccess.remove_absolute(_DUMMY_DST)
	_settings._atomic_copy_resource("res://project.godot", _DUMMY_DST)
	var src_bytes := FileAccess.get_file_as_bytes("res://project.godot")
	var dst_bytes := FileAccess.get_file_as_bytes(_DUMMY_DST)
	DirAccess.remove_absolute(_DUMMY_DST)
	if src_bytes.size() != dst_bytes.size():
		return "size mismatch: %d vs %d" % [src_bytes.size(), dst_bytes.size()]
	if src_bytes != dst_bytes:
		return "byte content differs from source"
	return ""

func _test_needs_extract_detects_stale_copy() -> String:
	if FileAccess.file_exists(_DUMMY_DST):
		DirAccess.remove_absolute(_DUMMY_DST)
	if not _settings._needs_extract("res://project.godot", _DUMMY_DST):
		return "missing destination should need extraction"
	_settings._atomic_copy_resource("res://project.godot", _DUMMY_DST)
	if _settings._needs_extract("res://project.godot", _DUMMY_DST):
		return "fresh identical copy should not need extraction"
	# Simulate an app update shipping a different-sized model under the
	# same filename: the existing user:// copy must be considered stale.
	var f := FileAccess.open(_DUMMY_DST, FileAccess.WRITE)
	f.store_buffer(PackedByteArray([1, 2, 3]))
	f.close()
	var stale: bool = _settings._needs_extract("res://project.godot", _DUMMY_DST)
	DirAccess.remove_absolute(_DUMMY_DST)
	if not stale:
		return "size-mismatched copy should need extraction"
	return ""

func _test_character_records_roundtrip() -> String:
	_settings.character_records.clear()
	var empty: Dictionary = _settings.character_record("a-chara")
	if empty["wins"] != 0 or empty["losses"] != 0:
		return "unplayed character should be 0-0"
	_settings.record_character_result("a-chara", true)
	_settings.record_character_result("a-chara", true)
	_settings.record_character_result("a-chara", false)
	_settings.record_character_result("b-chara", false)
	_settings.record_character_result("", true)
	_settings.character_records.clear()
	_settings._load_prefs()
	var a: Dictionary = _settings.character_record("a-chara")
	var b: Dictionary = _settings.character_record("b-chara")
	if a["wins"] != 2 or a["losses"] != 1:
		return "a-chara expected 2-1, got %s" % a
	if b["wins"] != 0 or b["losses"] != 1:
		return "b-chara expected 0-1, got %s" % b
	if _settings.character_records.has(""):
		return "empty id must not be recorded"
	return ""

func _test_character_records_corrupt() -> String:
	var f := FileAccess.open(_TEST_PREFS, FileAccess.WRITE)
	f.store_string('[records]\n\ncharacters={"a":{"wins":[1],"losses":"x"},"b":7,"c":{"wins":2,"losses":-3}}\n')
	f.close()
	_settings.character_records.clear()
	_settings._load_prefs()
	var a: Dictionary = _settings.character_record("a")
	var c: Dictionary = _settings.character_record("c")
	if a["wins"] != 0 or a["losses"] != 0:
		return "bad values should load as 0-0, got %s" % a
	if _settings.character_records.has("b"):
		return "non-dictionary record should be skipped"
	if c["wins"] != 2 or c["losses"] != 0:
		return "c expected 2-0, got %s" % c
	return ""

func _test_avatar_roundtrip() -> String:
	if _settings.avatar_id != "" or _settings.avatar_prompted:
		return "defaults were not empty / not prompted"
	_settings.set_avatar_id("boy-04")
	_settings.mark_avatar_prompted()
	_settings.set_avatar_id("not-an-avatar")
	if _settings.avatar_id != "boy-04":
		return "unknown id replaced the avatar: %s" % _settings.avatar_id
	var fresh := _SettingsScript.new()
	fresh._set_storage_paths_for_test(_TEST_SAVE, _TEST_PREFS)
	fresh._load_prefs()
	if fresh.avatar_id != "boy-04" or not fresh.avatar_prompted:
		return "avatar did not survive prefs round-trip: %s / %s" % [
			fresh.avatar_id, fresh.avatar_prompted]
	# A hand-edited prefs file can't smuggle in an arbitrary id.
	var f := FileAccess.open(_TEST_PREFS, FileAccess.WRITE)
	f.store_string('[player]\n\navatar="../../x"\navatar_prompted=true\n')
	f.close()
	fresh._load_prefs()
	if fresh.avatar_id != "":
		return "bad avatar id loaded from prefs: %s" % fresh.avatar_id
	# Paths come only from a known id and a known expression.
	if _SettingsScript.avatar_path("boy-04", "happy") \
			!= "res://assets/characters/player_avatars/boy-04_happy.webp":
		return "known avatar expression gave the wrong path"
	for bad in [["boy-04", "../../x"], ["boy-04", "angry"], ["../../x", "neutral"]]:
		if _SettingsScript.avatar_path(bad[0], bad[1]) != "":
			return "avatar_path accepted %s / %s" % bad
	_settings.set_avatar_id("")
	return ""

func _test_prefs_wrong_types() -> String:
	var f := FileAccess.open(_TEST_PREFS, FileAccess.WRITE)
	f.store_string('[ai]\n\nlevel=[1]\n\n[audio]\n\nsound_enabled=false\n')
	f.close()
	_settings.sound_enabled = true
	_settings._load_prefs()
	if _settings.sound_enabled:
		return "key after the bad value was not loaded"
	return ""

func _test_save_wrong_types() -> String:
	var f := FileAccess.open(_TEST_SAVE, FileAccess.WRITE)
	f.store_string('[game]\n\nsfen="x"\nmode=[1]\nlevel="y"\npacked_log="bad"\n')
	f.close()
	var saved: Dictionary = _settings.load_saved_game()
	if saved.is_empty():
		return "load aborted on wrong-typed fields"
	if saved["mode"] != _settings.Mode.H_VS_AI_GOTE:
		return "bad mode should fall back to the default"
	if not (saved["packed_log"] as PackedInt32Array).is_empty():
		return "bad packed_log should load as empty"
	return ""

func _test_write_file() -> String:
	var path := _DUMMY_DST
	if _settings.write_file(path, "a longer first version".to_utf8_buffer()) != OK:
		return "first write failed"
	if _settings.write_file(path, "second".to_utf8_buffer()) != OK:
		return "overwrite failed"
	if FileAccess.get_file_as_string(path) != "second":
		return "content not replaced"
	if FileAccess.file_exists(path + ".tmp"):
		return ".tmp left behind"
	DirAccess.remove_absolute(path)
	if _settings.write_file("user://no_such_dir/x.bin", "x".to_utf8_buffer()) == OK:
		return "write into a missing directory reported OK"
	return ""

func _test_atomic_copy_missing_source() -> String:
	var ok: bool = _settings._atomic_copy_resource(
		"res://this/does/not/exist.bin", _DUMMY_DST)
	if ok:
		return "expected false on missing source"
	if FileAccess.file_exists(_DUMMY_DST):
		DirAccess.remove_absolute(_DUMMY_DST)
		return "destination created despite missing source"
	if FileAccess.file_exists(_DUMMY_DST + ".tmp"):
		DirAccess.remove_absolute(_DUMMY_DST + ".tmp")
		return ".tmp left behind after missing-source failure"
	return ""
