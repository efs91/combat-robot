extends RefCounted
## Décor des villes refaites (toutes sauf Gloupville, qui a son plan à elle : gloupville.gd) : maisons d'ambiance
## le long des rues et de l'enceinte, étals autour de la place, monument au centre de la place.
## Partagé par la simulation (obstacles du serveur) et la construction 3D (tools/villes) : les deux voient le même plan.
## Calculé à partir de ce que le serveur sait déjà (rpg_town_buildings.gd : rues, place, boutiques, PNJ ; portes).
## Mètres depuis le centre de la ville, X vers l'est, Z vers le sud. Une case du serveur = 2 m.

const TB := preload("res://scripts/rpg/rpg_town_buildings.gd")
## Villes refaites (on avance une ville à la fois ; les autres gardent leurs boîtes).
const VILLES := ["ville_2", "ville_3", "ville_4", "ville_5", "ville_6", "ville_7"]
const MAISON := 5.4          # demi-côté de l'emprise d'une maison d'ambiance
const ETAL := Vector2(2.2, 1.3)
const MONUMENT := 4.2        # rayon du monument
const RUE := 5.0             # demi-largeur pavée d'une rue (2 cases de part et d'autre de l'axe)
const ALLEE := 3.0           # demi-largeur de l'allée d'une boutique
const MAX_MAISONS := 72
const MAX_MARES := 9
## Bâtiment emblématique de chaque ville (phare, halle, tour...) : demi-côté de son emprise. Absent : pas d'emblème.
const EMBLEMES := {"ville_3": 5.8, "ville_4": 5.2, "ville_5": 6.6, "ville_6": 5.6, "ville_7": 4.4}
static var _cache := {}


## Le plan d'une ville (en cache). layout : règles de la carte (RpgWorld.layout ou monde_routes.map_rules).
static func plan(id: String, layout: Dictionary, gates: Array) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var town: Dictionary = layout.villes[id]
	var c := Vector2i(int(town.x), int(town.y))
	var p := {"id": id, "rayon": float(town.rayon) * 2.0, "rues": [], "allees": [], "boutiques": [], "pnj": [],
		"portes": gates, "place": Rect2(), "maisons": [], "etals": [], "monument": Vector2.ZERO, "mares": [], "embleme": []}
	for street: Array in TB.STREETS.get(id, []):
		var line := PackedVector2Array()
		for q: Vector2i in street:
			line.append(Vector2(q) * 2.0)
		p.rues.append(line)
	var sq: Rect2i = TB.SQUARES[id]
	p.place = Rect2(Vector2(sq.position) * 2.0 - Vector2.ONE, Vector2(sq.size) * 2.0)
	for bid in layout.buildings:
		var b: Dictionary = layout.buildings[bid]
		if b.town != id:
			continue
		var r: Rect2i = b.rect
		var door := Vector2(Vector2i(b.door) - c) * 2.0
		p.boutiques.append({"id": bid, "rect": Rect2(Vector2(r.position - c) * 2.0 - Vector2.ONE, Vector2(r.size) * 2.0),
			"porte": door})
		# l'allée pavée de la porte jusqu'à la rue la plus proche (comme monde_routes._pave_districts)
		var from := door + Vector2(0, 4)
		var best := from
		var nearest := INF
		for line: PackedVector2Array in p.rues:
			for i in range(1, line.size()):
				var q := Geometry2D.get_closest_point_to_segment(from, line[i - 1], line[i])
				if q.y >= from.y - 1.0 and q.distance_squared_to(from) < nearest:
					best = q
					nearest = q.distance_squared_to(from)
		p.allees.append(PackedVector2Array([door, best]))
	for nid in layout.pnj:
		var n: Dictionary = layout.pnj[nid]
		if n.ville == id and TB.PLAZA.has(n.role):
			p.pnj.append(Vector2(float(n.dx), float(n.dy)) * 2.0)
	_placer(p)
	# l'ancien repaire, près de Crossbourg : aucune maison ni étal dessus (la ville 3D est construite ainsi).
	# Les passeurs des voleurs, eux, se glissent entre les maisons : ils ne changent pas le plan. Le maître de guilde, le marché et les PNJ des quêtes non plus.
	for nid in layout.pnj:
		var n: Dictionary = layout.pnj[nid]
		if n.ville == id and not TB.PLAZA.has(n.role) and not n.get("passeur", false) and not n.get("guilde", false) and not n.get("marche", false) and not n.has("carte"):
			var q := Vector2(-56, -48) * 2.0 if n.get("repaire", false) else Vector2(float(n.dx), float(n.dy)) * 2.0
			p.maisons = p.maisons.filter(func(m: Array) -> bool: return q.distance_to(Vector2(m[0], m[1])) > MAISON * 1.42 + 2.0)
			p.etals = p.etals.filter(func(e: Array) -> bool: return q.distance_to(Vector2(e[0], e[1])) > 4.0)
	_cache[id] = p
	return p


## Distance (signée) au bord pavé des rues et des allées des boutiques.
static func rue(p: Dictionary, q: Vector2) -> float:
	var d := INF
	for line: PackedVector2Array in p.rues:
		for i in range(1, line.size()):
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, line[i - 1], line[i])) - RUE)
	for line: PackedVector2Array in p.allees:
		d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, line[0], line[1])) - ALLEE)
	return d


## Sol pavé : rues, allées, place, devant des boutiques.
static func pave(p: Dictionary, q: Vector2) -> float:
	var d := rue(p, q)
	var sq: Rect2 = p.place
	var o := (q - sq.get_center()).abs() - sq.size * 0.5
	d = minf(d, maxf(o.x, o.y))
	for b: Dictionary in p.boutiques:
		var r: Rect2 = (b.rect as Rect2).grow(1.5)
		var e := (q - r.get_center()).abs() - r.size * 0.5
		d = minf(d, maxf(e.x, e.y))
	return d


## Un point libre pour le décor (marge en mètres) : ni rue, ni place, ni boutique, ni PNJ, ni porte de l'enceinte.
static func libre(p: Dictionary, q: Vector2, marge := 0.0, place := true) -> bool:
	if q.length() > float(p.rayon) - 9.0 - marge:
		return false
	if rue(p, q) < marge:
		return false
	if place and (p.place as Rect2).grow(1.5 + marge).has_point(q):
		return false
	for b: Dictionary in p.boutiques:
		if (b.rect as Rect2).grow(2.0 + marge).has_point(q):
			return false
		var door: Vector2 = b.porte
		if Rect2(door + Vector2(-3.5, 0), Vector2(7, 11)).grow(marge).has_point(q):
			return false
	for n: Vector2 in p.pnj:
		if q.distance_to(n) < 4.5 + marge:
			return false
	# devant les portes de l'enceinte : un couloir dégagé sur les derniers mètres avant le mur
	for g: Vector2 in p.portes:
		if q.dot(g.normalized()) > float(p.rayon) - 31.0 and absf(q.cross(g.normalized())) < 8.0 + marge:
			return false
	return true


static func _emprise_libre(p: Dictionary, q: Vector2, yaw: float, demi: float) -> bool:
	var b := Basis(Vector3.UP, yaw)
	for x in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for z in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var o := b * Vector3(x * demi, 0, z * demi)
			if not libre(p, q + Vector2(o.x, o.z), 0.3):
				return false
	return true


static func _maison_libre(p: Dictionary, q: Vector2, yaw: float) -> bool:
	if not _emprise_libre(p, q, yaw, MAISON):
		return false
	var em: Array = p.embleme
	if not em.is_empty() and q.distance_to(Vector2(em[0], em[1])) < MAISON + float(em[3]) * 1.3 + 1.0:
		return false
	for m: Array in p.maisons:
		if q.distance_to(Vector2(m[0], m[1])) < MAISON * 2.0 + 1.4:
			return false
	for w: Array in p.mares:
		if q.distance_to(Vector2(w[0], w[1])) < float(w[2]) + MAISON * 1.3:
			return false
	return true


## Façade vers `face` (un vecteur du plan) : l'angle du repère de la maison (+Z local = façade).
static func _yaw(face: Vector2) -> float:
	return atan2(face.x, face.y)


static func _placer(p: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(p.id)) & 0x7fffffff
	# le monument au centre de la place, à l'écart des PNJ
	var sq: Rect2 = p.place
	var best := sq.get_center()
	var score := -INF
	for j in 9:
		for i in 9:
			var q := sq.position + sq.size * Vector2((i + 0.5) / 9.0, (j + 0.5) / 9.0)
			var room := INF
			for n: Vector2 in p.pnj:
				room = minf(room, q.distance_to(n))
			for b: Dictionary in p.boutiques:
				room = minf(room, maxf(0.0, (b.rect as Rect2).grow(2.0).get_center().distance_to(q) - 6.0))
			var s := minf(room, 14.0) - q.distance_to(sq.get_center()) * 0.35
			if room > MONUMENT + 4.0 and s > score:
				score = s
				best = q
	p.monument = best
	# les étals : sur le pourtour de la place, tournés vers son centre
	var inner := sq.grow(-2.2)
	var tour := 2.0 * (inner.size.x + inner.size.y)
	var k := 0.0
	while k < tour and p.etals.size() < 6:
		var q := _perimetre(inner, k)
		var ok := q.distance_to(p.monument) > MONUMENT + 5.0
		for n: Vector2 in p.pnj:
			ok = ok and q.distance_to(n) > 5.0
		for b: Dictionary in p.boutiques:
			ok = ok and not (b.rect as Rect2).grow(3.5).has_point(q)
			ok = ok and not Rect2((b.porte as Vector2) + Vector2(-4, 0), Vector2(8, 12)).has_point(q)
		for e: Array in p.etals:
			ok = ok and q.distance_to(Vector2(e[0], e[1])) > 6.5
		if ok and q.length() < float(p.rayon) - 12.0:
			p.etals.append([q.x, q.y, _yaw(sq.get_center() - q)])
			k += 7.0
		else:
			k += 1.5
	# le bâtiment emblématique : le plus près possible de la place, façade vers la rue la plus proche
	var demi := float(EMBLEMES.get(p.id, 0.0))
	if demi > 0.0:
		var meilleur := INF
		var n_e := int(float(p.rayon) / 2.0)
		for j in range(-n_e, n_e + 1):
			for i in range(-n_e, n_e + 1):
				var q := Vector2(i, j) * 2.0
				var o := (q - sq.get_center()).abs() - sq.size * 0.5
				var d := maxf(o.x, o.y)
				if d < demi + 2.0 or d >= meilleur:
					continue
				var yaw := _yaw(_vers_rue(p, q) - q)
				if _emprise_libre(p, q, yaw, demi):
					meilleur = d
					p.embleme = [q.x, q.y, yaw, demi]
	# les maisons : d'abord le long des rues, façade sur la rue
	for line: PackedVector2Array in p.rues:
		for i in range(1, line.size()):
			var a := line[i - 1]
			var b := line[i]
			var along := (b - a).normalized()
			var normal := Vector2(-along.y, along.x)
			var s := 6.0
			while s < a.distance_to(b) - 4.0:
				for side: float in [-1.0, 1.0]:
					var retrait := rng.randf_range(0.6, 2.4)
					var q := a + along * s + normal * side * (RUE + retrait + MAISON)
					var yaw := _yaw(-normal * side) + rng.randf_range(-0.2, 0.2)
					if p.maisons.size() < MAX_MAISONS and _maison_libre(p, q, yaw):
						p.maisons.append([q.x, q.y, yaw, rng.randi() % 3])
				s += 2.5
	# les mares (et autres bassins du thème) dans les grands espaces restants
	for _i in 400:
		if p.mares.size() >= int(MARES.get(p.id, 0)):
			break
		var r := rng.randf_range(5.0, 9.0)
		var q := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(12.0, float(p.rayon) - 14.0 - r)
		if _mare_libre(p, q, r):
			p.mares.append([q.x, q.y, r])
	# puis contre l'enceinte, façade vers le centre, et un second rang
	for ring: float in [float(p.rayon) - 9.0 - MAISON - 1.0, float(p.rayon) - 9.0 - MAISON * 3.0 - 3.0]:
		var step := 2.0 / ring
		var a := rng.randf() * TAU
		for _i in int(TAU / step):
			a += step
			var q := Vector2(cos(a), sin(a)) * ring
			var yaw := _yaw(-q) + rng.randf_range(-0.3, 0.3)
			if p.maisons.size() < MAX_MAISONS and _maison_libre(p, q, yaw):
				p.maisons.append([q.x, q.y, yaw, rng.randi() % 3])
	# enfin les îlots intérieurs, façade vers la rue la plus proche
	var pas := 6.0
	var bord := int(float(p.rayon) / pas)
	for j in range(-bord, bord + 1):
		for i in range(-bord, bord + 1):
			var q := Vector2(i, j) * pas + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var yaw := _yaw(_vers_rue(p, q) - q) + rng.randf_range(-0.35, 0.35)
			if p.maisons.size() < MAX_MAISONS and _maison_libre(p, q, yaw):
				p.maisons.append([q.x, q.y, yaw, rng.randi() % 3])


## Bassins par ville (mares du marais, bassins gelés...). 0 : aucun.
const MARES := {"ville_2": 9, "ville_3": 2, "ville_4": 3, "ville_5": 1, "ville_6": 2, "ville_7": 4}


static func _mare_libre(p: Dictionary, q: Vector2, r: float) -> bool:
	for k in 8:
		if not libre(p, q + Vector2.from_angle(TAU * k / 8.0) * r, 1.5):
			return false
	if not libre(p, q, r):
		return false
	for m: Array in p.maisons:
		if q.distance_to(Vector2(m[0], m[1])) < r + MAISON * 1.45:
			return false
	for w: Array in p.mares:
		if q.distance_to(Vector2(w[0], w[1])) < r + float(w[2]) + 8.0:
			return false
	var em: Array = p.embleme
	if not em.is_empty() and q.distance_to(Vector2(em[0], em[1])) < r + float(em[3]) * 1.45 + 2.0:
		return false
	return true


## Le point de rue (ou d'allée) le plus proche.
static func _vers_rue(p: Dictionary, q: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var d := INF
	for line: PackedVector2Array in p.rues + p.allees:
		for i in range(1, line.size()):
			var c := Geometry2D.get_closest_point_to_segment(q, line[i - 1], line[i])
			if c.distance_squared_to(q) < d:
				d = c.distance_squared_to(q)
				best = c
	return best


static func _perimetre(r: Rect2, k: float) -> Vector2:
	var w := r.size.x
	var h := r.size.y
	k = fposmod(k, 2.0 * (w + h))
	if k < w: return r.position + Vector2(k, 0)
	k -= w
	if k < h: return r.position + Vector2(w, k)
	k -= h
	if k < w: return r.end - Vector2(k, 0)
	return Vector2(r.position.x, r.end.y - (k - w))


## Cases bloquées pour la simulation, relatives au centre de la ville (comme gloupville.gd).
static func obstacles(p: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for m: Array in p.maisons:
		_bloc(cells, Vector2(m[0], m[1]), m[2], Vector2(MAISON - 0.5, MAISON - 0.5))
	for e: Array in p.etals:
		_bloc(cells, Vector2(e[0], e[1]), e[2], ETAL)
	var em: Array = p.embleme
	if not em.is_empty():
		_bloc(cells, Vector2(em[0], em[1]), em[2], Vector2.ONE * (float(em[3]) - 0.5))
	for w: Array in p.mares:
		var centre := Vector2(w[0], w[1]) / 2.0
		var r := (float(w[2]) - 1.0) / 2.0
		for z in range(floori(centre.y - r), ceili(centre.y + r) + 1):
			for x in range(floori(centre.x - r), ceili(centre.x + r) + 1):
				if Vector2(x, z).distance_to(centre) <= r:
					cells.append(Vector2i(x, z))
	var c := Vector2i(((p.monument as Vector2) / 2.0).round())
	for z in range(c.y - 3, c.y + 4):
		for x in range(c.x - 3, c.x + 4):
			if Vector2(x, z).distance_to((p.monument as Vector2) / 2.0) <= MONUMENT / 2.0:
				cells.append(Vector2i(x, z))
	return cells


static func _bloc(cells: Array[Vector2i], p: Vector2, angle: float, rayon: Vector2) -> void:
	var c := Vector2i((p / 2.0).round())
	var n := ceili(rayon.length() / 2.0) + 1
	for z in range(c.y - n, c.y + n + 1):
		for x in range(c.x - n, c.x + n + 1):
			var q := (Vector2(x, z) * 2.0 - p).rotated(angle).abs()
			if q.x <= rayon.x and q.y <= rayon.y:
				cells.append(Vector2i(x, z))
