extends SceneTree

# Drive the engine in self-play to produce a realistic mid-length game
# for KifuReviewer / analysis testing. Run headless:
#
#   godot --headless -s res://tools/gen_sample_kif.gd --path .
#
# Output:
#   user://sample_game.kif  (= ~/.local/share/godot/app_userdata/<proj>/sample_game.kif on Linux)
#
# Push to a connected Android device with:
#   adb push <output> /storage/emulated/0/Android/data/org.seishingakuen.shougibu/files/Documents/

const PLIES := 60
const NODES := 20_000

func _initialize() -> void:
	if not ClassDB.class_exists("ShogiCore"):
		push_error("ShogiCore not registered — build the desktop .so first")
		quit(1)
		return
	var core = ClassDB.instantiate("ShogiCore")
	const MODEL_PATH := "res://models/nnue_kp256.nnue"
	if not bool(core.load_model(MODEL_PATH)):
		push_error("load_model failed: %s" % MODEL_PATH)
		quit(1)
		return

	for i in range(PLIES):
		var mv = core.think(NODES, 0.3, 0, 1)
		if mv == null:
			print("no legal move at ply %d — game over" % (i + 1))
			break
		if not bool(core.apply_move(mv)):
			print("apply_move rejected at ply %d — aborting" % (i + 1))
			break
		if bool(core.is_checkmate()):
			print("checkmate at ply %d" % (i + 1))
			break

	var kif: String = String(core.to_kif("先手AI(Lv.4)", "後手AI(Lv.4)", "2026/04/28 23:00:00", "", ""))
	var out_path := "user://sample_game.kif"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("cannot open %s for write" % out_path)
		quit(1)
		return
	f.store_string(kif)
	f.close()
	var abs_path := ProjectSettings.globalize_path(out_path)
	print("wrote %d bytes to %s" % [kif.length(), abs_path])
	quit()
