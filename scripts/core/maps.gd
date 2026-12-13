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
	result.append_array(["recolte_1", "recolte_2", "recolte_3"])   # cartes de recolte dessinees dans le code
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
	if id == "recolte_2":
		_cache[id] = _harvest_2(id)
		return _cache[id]
	if id == "recolte_3":
		var v := _harvest_2(id)
		v["name"] = "Récolte : le village"
		v["goal"] = {"maison": 1, "ferme": 1, "caserne": 1, "universite": 1}
		v["objective"] = "Construis une maison, une ferme, une caserne et une université. Tes habitants peuvent t'aider !"
		_cache[id] = v
		return v
	return _read(course_ids()[0])


static func _base(id: String) -> Dictionary:
	return {
		"id": id, "name": "Récolte : premiers pas", "mode": "harvest",
		"walls": LevelLayout.world_walls(), "track": [], "rocks": [], "holes": [],
		"checkpoints": [], "starts": [], "hospitals": [], "bases": [], "spawns": [],
		"sources": [], "depot": Rect2(), "goal": 0, "finish": Rect2(),
	}



## Recolte, scenario 1 : rapporter 10 bois a la base.
static func _harvest_1(id: String) -> Dictionary:
	var m := _base(id)
	m["depot"] = Rect2(40, 420, 130, 160)
	m["goal"] = 10
	m["objective"] = "Rapporte 10 bois à la base."
	m["walls"].append(Rect2(330, 330, 30, 340))   # une barriere a contourner
	for p in [
		Vector2(470, 200), Vector2(500, 800),
		Vector2(660, 170), Vector2(760, 240), Vector2(870, 160),
		Vector2(690, 380), Vector2(820, 420), Vector2(920, 330),
		Vector2(650, 560), Vector2(780, 620), Vector2(910, 560),
		Vector2(700, 780), Vector2(840, 820), Vector2(920, 700),
	]:
		m["sources"].append(["arbre", p])
	m["spawns"] = [Vector2(105, 500)]
	return m


## Recolte, scenario 2 : les 5 ressources, rapporter 5 de chaque.
static func _harvest_2(id: String) -> Dictionary:
	var m := _base(id)
	m["name"] = "Récolte : toutes les ressources"
	m["depot"] = Rect2(435, 420, 130, 160)
	m["goal"] = {"bois": 5, "pierre": 5, "nourriture": 5, "métal": 5, "eau": 5}
	m["objective"] = "Rapporte 5 bois, 5 pierres, 5 nourritures, 5 métal et 5 eau à la base."
	m["spawns"] = [Vector2(500, 640)]
	for p in [Vector2(120, 140), Vector2(220, 110), Vector2(150, 260), Vector2(270, 230)]:
		m["sources"].append(["arbre", p])
	for p in [Vector2(760, 130), Vector2(870, 200), Vector2(780, 260)]:
		m["sources"].append(["rocher", p])
	for p in [Vector2(130, 760), Vector2(230, 840), Vector2(110, 880), Vector2(260, 720)]:
		m["sources"].append(["buisson", p])
	for p in [Vector2(860, 800), Vector2(760, 880)]:
		m["sources"].append(["mine", p])
	m["sources"].append(["lac", Vector2(500, 150)])
	m["walls"].append(Rect2(330, 330, 30, 340))
	m["walls"].append(Rect2(640, 330, 30, 340))
	return m
