class_name Maps
extends RefCounted

const SIZE := LevelLayout.SIZE
const CATALOG: LevelCatalog = preload("res://levels/catalogue.tres")

static var _cache: Dictionary = {}


static func ids() -> Array[String]:
	var result := course_ids()
	for scene in CATALOG.arenas:
		if scene != null:
			result.append(_id(scene))
	result.append("recolte_1")   # carte de recolte dessinee dans le code
	return result


static func course_ids() -> Array[String]:
	var result: Array[String] = []
	for scene in CATALOG.courses:
		if scene != null:
			result.append(_id(scene))
	return result


static func has_level(id: String) -> bool:
	return ids().has(canonical_id(id))


static func canonical_id(id: String) -> String:
	return "course_2" if id == "course_obstacles_1" else id


static func display_name(id: String) -> String:
	return _read(id)["name"]


static func objective(id: String) -> String:
	return _read(id).get("objective", "")


static func mode_of(id: String) -> String:
	return _read(id)["mode"]


static func get_map(id: String) -> Dictionary:
	return _read(id).duplicate(true)


static func _id(scene: PackedScene) -> String:
	return scene.resource_path.get_file().get_basename()


static func _read(requested: String) -> Dictionary:
	var id := canonical_id(requested)
	if _cache.has(id):
		return _cache[id]
	for scene: PackedScene in CATALOG.courses + CATALOG.arenas:
		if scene != null and _id(scene) == id:
			var level := scene.instantiate() as LevelLayout
			var map := level.to_map()
			level.free()
			map["id"] = id
			_cache[id] = map
			return map
	if id == "recolte_1":
		_cache[id] = _harvest_1(id)
		return _cache[id]
	return _read(course_ids()[0])


static func _base(id: String) -> Dictionary:
	return {
		"id": id, "name": "Récolte : premiers pas", "mode": "harvest",
		"walls": LevelLayout.world_walls(), "track": [], "rocks": [], "holes": [],
		"checkpoints": [], "starts": [], "hospitals": [], "bases": [], "spawns": [],
		"trees": [], "depot": Rect2(), "goal": 0, "finish": Rect2(),
	}



## Recolte, scenario 1 : rapporter 10 bois a la base.
static func _harvest_1(id: String) -> Dictionary:
	var m := _base(id)
	m["depot"] = Rect2(40, 420, 130, 160)
	m["goal"] = 10
	m["walls"].append(Rect2(330, 330, 30, 340))   # une barriere a contourner
	m["trees"] = [
		Vector2(470, 200), Vector2(500, 800),
		Vector2(660, 170), Vector2(760, 240), Vector2(870, 160),
		Vector2(690, 380), Vector2(820, 420), Vector2(920, 330),
		Vector2(650, 560), Vector2(780, 620), Vector2(910, 560),
		Vector2(700, 780), Vector2(840, 820), Vector2(920, 700),
	]
	m["spawns"] = [Vector2(105, 500)]
	return m
