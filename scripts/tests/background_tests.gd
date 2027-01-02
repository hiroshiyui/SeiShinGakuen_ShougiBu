extends SceneTree

# Random background rotation (BackgroundSet). Run headless:
#   godot --headless -s res://scripts/tests/background_tests.gd --path .

const TITLE_SET := "res://assets/backgrounds/title_backgrounds.tres"
const PICKS := 3000
# Scene -> expected shuffle_backgrounds. The reviewer has only two images,
# so shuffling there would just alternate them.
const SCENES := {
	"res://scenes/MainMenu.tscn": true,
	"res://scenes/KifuLibrary.tscn": true,
	"res://scenes/KifuReviewer.tscn": false,
}

var _fails: int = 0

func _initialize() -> void:
	_run("title set never repeats one of the last two images", _test_title_set)
	_run("a queue longer than the list still alternates", _test_short_list)
	_run("a single image and an empty list are handled", _test_tiny_lists)
	_run("shuffle off allows repeats", _test_shuffle_off)
	_run("each scene has the expected shuffle_backgrounds", _test_scenes)
	if _fails > 0:
		push_error("FAILED %d test(s)" % _fails)
		quit(1)
	else:
		print("All background tests passed.")
		quit()

func _run(name: String, fn: Callable) -> void:
	var err: String = fn.call()
	if err == "":
		print("  ok    %s" % name)
	else:
		_fails += 1
		push_error("  FAIL  %s — %s" % [name, err])

# Loads the set again for every pick, as a scene change does.
func _test_title_set() -> String:
	var last: Array[String] = []
	var counts := {}
	var size := 0
	for n in PICKS:
		var bg_set := ResourceLoader.load(
				TITLE_SET, "", ResourceLoader.CACHE_MODE_REPLACE) as BackgroundSet
		size = bg_set.paths.size()
		var path := bg_set.paths[bg_set.pick_index(true)]
		if last.has(path):
			return "pick %d repeated %s" % [n, path]
		last.append(path)
		if last.size() > 2:
			last.pop_front()
		counts[path] = int(counts.get(path, 0)) + 1
	for path in counts:
		print("          %5.1f%%  %s" % [100.0 * counts[path] / PICKS, path.get_file()])
	if counts.size() != size:
		return "only %d of %d images were ever picked" % [counts.size(), size]
	return ""

func _test_short_list() -> String:
	var bg_set := _make_set("short", ["a", "b"])
	var prev := bg_set.pick_index(true)
	for n in 50:
		var i := bg_set.pick_index(true)
		if i == prev:
			return "picked %d twice in a row" % i
		prev = i
	return ""

func _test_tiny_lists() -> String:
	var one := _make_set("one", ["a"])
	var none := _make_set("none", [])
	for shuffle: bool in [true, false]:
		for n in 5:
			if one.pick_index(shuffle) != 0:
				return "single image not picked"
		if none.pick_index(shuffle) != -1:
			return "empty list did not return -1"
	return ""

func _test_shuffle_off() -> String:
	var bg_set := _make_set("free", ["a", "b"])
	var prev := bg_set.pick_index()
	for n in 200:
		var i := bg_set.pick_index()
		if i == prev:
			return ""
		prev = i
	return "200 picks without one repeat"

func _test_scenes() -> String:
	for path: String in SCENES:
		var state := (load(path) as PackedScene).get_state()
		var found := false
		for n in state.get_node_count():
			var props := {}
			for p in state.get_node_property_count(n):
				props[String(state.get_node_property_name(n, p))] = state.get_node_property_value(n, p)
			if not props.has("background_set"):
				continue
			found = true
			# The editor leaves out a value equal to the default (false).
			if bool(props.get("shuffle_backgrounds", false)) != SCENES[path]:
				return "%s: shuffle_backgrounds is not %s" % [path, SCENES[path]]
		if not found:
			return "%s: no random background" % path
	return ""

func _make_set(id: String, paths: Array[String]) -> BackgroundSet:
	var bg_set := BackgroundSet.new()
	bg_set.resource_path = "res://test_background_set_%s.tres" % id
	bg_set.paths = paths
	return bg_set
