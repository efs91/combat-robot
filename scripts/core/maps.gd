class_name Maps
extends RefCounted
## Definition des cartes (dessinees en code, monde de 1000 x 1000 pas).
## Pour ajouter une carte : ecrire une fonction qui renvoie un Dictionary
## et l'ajouter dans IDS + get_map().

const IDS := ["course_1", "course_obstacles_1", "combat_1", "recolte_1"]
const SIZE := 1000.0


static func display_name(id: String) -> String:
	match id:
		"course_1": return "Course"
		"course_obstacles_1": return "Course avec obstacles"
		"combat_1": return "Combat"
		"recolte_1": return "Récolte : premiers pas"
	return id


static func get_map(id: String) -> Dictionary:
	match id:
		"course_1": return _race(id, false)
		"course_obstacles_1": return _race(id, true)
		"combat_1": return _combat(id)
		"recolte_1": return _harvest_1(id)
	return _race("course_1", false)


static func mode_of(id: String) -> String:
	if id.begins_with("combat"):
		return "combat"
	if id.begins_with("recolte"):
		return "harvest"
	return "race"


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
		"trees": [],      # Array[Vector2] : arbres (recolte : bois)
		"depot": Rect2(), # recolte : la base ou l'on depose
		"goal": 0,        # recolte : bois a rapporter pour gagner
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
