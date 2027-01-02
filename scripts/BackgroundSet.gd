class_name BackgroundSet
extends Resource
## A shareable list of background images for `RandomBackground`.
##
## Images are referenced by path, not preloaded, so a scene only loads the
## one it actually shows. Keep one `.tres` per rotation and point every
## scene that uses that rotation at it, so the lists can't drift apart.
##
## `weights` is optional: leave it empty for a uniform pick, or give one
## relative weight per path (e.g. 1.0 for the regulars, 0.3 for a rarer
## "special" image).

@export_file("*.webp", "*.png", "*.jpg") var paths: Array[String] = []
@export var weights: Array[float] = []

# Slots in the queue of recent picks. With shuffle on, an image in the queue
# is not picked again until newer picks push it out.
const QUEUE_SLOTS := 2

# Recent picks, oldest first, per set (resource_path -> Array of image
# paths). Static because the resource itself is freed with the scene that
# uses it, so a plain member would forget everything on a scene change.
static var _recent: Dictionary = {}


## Returns the index of a randomly chosen path, honouring `weights`.
## -1 when there is nothing to pick from. With `shuffle` on, the last
## `QUEUE_SLOTS` shuffled picks are skipped; with it off, the queue is
## neither read nor changed.
func pick_index(shuffle: bool = false) -> int:
	if paths.is_empty():
		return -1
	if not shuffle:
		var all: Array[int] = []
		all.assign(range(paths.size()))
		return _pick_from(all)
	var recent: Array = _recent.get(resource_path, [])
	# Always leave at least one image to pick, however short the list is.
	_trim(recent, mini(QUEUE_SLOTS, paths.size() - 1))
	var candidates: Array[int] = []
	for i in paths.size():
		if not recent.has(paths[i]):
			candidates.append(i)
	var picked := _pick_from(candidates)
	recent.append(paths[picked])
	_recent[resource_path] = recent
	return picked


func _pick_from(candidates: Array[int]) -> int:
	if weights.is_empty():
		return candidates.pick_random()
	if weights.size() != paths.size():
		push_warning("BackgroundSet %s: %d weights for %d paths; picking uniformly"
				% [resource_path, weights.size(), paths.size()])
		return candidates.pick_random()
	var total := 0.0
	for i in candidates:
		total += maxf(weights[i], 0.0)
	if total <= 0.0:
		push_warning("BackgroundSet %s: no image with a weight to pick; picking uniformly"
				% resource_path)
		return candidates.pick_random()
	var roll := randf() * total
	for i in candidates:
		roll -= maxf(weights[i], 0.0)
		if roll < 0.0:
			return i
	return candidates.back()


static func _trim(queue: Array, size: int) -> void:
	while queue.size() > size:
		queue.pop_front()
