class_name Maps
extends RefCounted
## Definition des cartes (dessinees en code, monde de 1000 x 1000 pas).
## Pour ajouter une carte : ecrire une fonction qui renvoie un Dictionary
## et l'ajouter dans IDS + get_map().

const IDS := ["course_1", "course_obstacles_1", "combat_1"]
const SIZE := 1000.0


static func display_name(id: String) -> String:
	match id:
		"course_1": return "Course"
		"course_obstacles_1": return "Course avec obstacles"
		"combat_1": return "Combat"
	return id


static func get_map(id: String) -> Dictionary:
	match id:
		"course_1": return _race(id, false)
		"course_obstacles_1": return _race(id, true)
		"combat_1": return _combat(id)
	return _race("course_1", false)


static func mode_of(id: String) -> String:
	return "combat" if id.begins_with("combat") else "race"


static func _base(id: String) -> Dictionary:
	return {
		"id": id,
		"name": display_name(id),
		"mode": mode_of(id),
		# Bords du monde
		"walls": [
			Rect2(0, 0, SIZE, 6), Rect2(0, SIZE - 6, SIZE, 6),
			Rect2(0, 0, 6, SIZE), Rect2(SIZE - 6, 0, 6, SIZE),
		],
		"rocks": [],      # Array[Vector2] : rochers (bloquent, on peut sauter par-dessus)
		"holes": [],      # Array[Rect2]  : trous (on tombe si on ne saute pas)
		"hospitals": [],  # Array[Rect2]  : zones de soin
		"bases": [],      # Array[[Vector2, angle]] : points de depart des equipes
		"spawns": [],     # Array[Vector2] : points de depart en "tous contre tous"
		"lanes": [],      # Array[float] : y du centre de chaque couloir
		"start": Rect2(),
		"finish": Rect2(),
	}


static func _race(id: String, obstacles: bool) -> Dictionary:
	var m := _base(id)
	var lanes := [121.0, 225.0, 339.0, 454.0, 573.0, 681.0]
	m["lanes"] = lanes
	m["start"] = Rect2(47, 72, 38, 706)
	m["finish"] = Rect2(897, 70, 38, 706)
	m["walls"].append(m["start"])
	m["walls"].append(m["finish"])
	if obstacles:
		for y in lanes:
			for x in [209.0, 345.0, 674.0]:
				m["rocks"].append(Vector2(x, y))
			for x in [448.0, 558.0, 779.0]:
				m["holes"].append(Rect2(x - 9, y - 22, 18, 44))
	return m


static func _combat(id: String) -> Dictionary:
	var m := _base(id)
	m["walls"].append_array([
		Rect2(102, 193, 139, 53), Rect2(241, 81, 56, 166),   # L en haut a gauche
		Rect2(398, 312, 225, 161),                            # bloc central
		Rect2(669, 556, 55, 166), Rect2(724, 557, 140, 53),   # L en bas a droite
	])
	m["hospitals"] = [Rect2(8, 12, 137, 116), Rect2(838, 684, 137, 116)]
	m["bases"] = [
		[Vector2(76, 70), 45.0], [Vector2(906, 742), -135.0],
		[Vector2(910, 90), 135.0], [Vector2(90, 910), -45.0],
	]
	m["spawns"] = [
		Vector2(76, 70), Vector2(906, 742), Vector2(500, 120), Vector2(500, 650),
		Vector2(150, 450), Vector2(850, 300), Vector2(910, 90), Vector2(90, 910),
		Vector2(300, 560), Vector2(700, 200), Vector2(500, 900), Vector2(250, 760),
		Vector2(800, 900), Vector2(370, 110), Vector2(640, 860), Vector2(960, 480),
	]
	return m
