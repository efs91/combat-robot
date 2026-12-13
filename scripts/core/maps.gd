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
	return _read(course_ids()[0])
