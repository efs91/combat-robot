extends RpgWorld
## Coordonnées du plan en blocs de 4 cases. Un bloc = 1,51 s en chariot-limace.
const SIZE := Vector2i(1200, 1120)
const MAP_ID := "grandes_routes"
const SCALE := 4
const DENSITY_CELL := 8
const HORIZON := 40   # cases regardées devant soi pour un long trajet (le reste au fur et à mesure)
# Mêmes couleurs que Robot Combat. La simulation ne dépend pas de la vue 3D.
const MAP_COLORS := {T_FOREST: Color("447b3e"), T_ROCK: Color("a48f78"),
	T_WATER: Color("2599b6"), T_TOWN: Color("e2be86"), T_WALL: Color("92724a"),
	T_ROAD: Color("d89b52")}
const TownBuildings := preload("res://scripts/rpg/rpg_town_buildings.gd")
const VillesPlan := preload("res://scripts/rpg/villes_plan.gd")
const TOWN_CROSSING_SECONDS := 30.0
const G := Vector2i(90, 200)
const M := Vector2i(600, 66)
const S := Vector2i(75, 952)
const N := Vector2i(600, 1050)
const C := Vector2i(600, 560)
const B := Vector2i(1125, 952)
const A := Vector2i(1090, 290)
const HEART := Vector2i(944, 56)
const ARCHIVES := Vector2i(1142, 60)
const TOWNS := [G, M, S, N, C, B, A]
const SOILS := [T_GRASS, T_MUD, T_SAND, T_SNOW, T_SAND, T_SNOW]
const TINT := [Color("92b958"), Color("54784d"), Color("eab665"), Color("dceaf2"),
		Color("754738"), Color("a8a2dc")]
## Le repaire des voleurs : au bord ouest du monde, derrière les montagnes, loin des villes et des routes.
const REPAIRE := Vector2i(34, 580)
## L'ancien repaire, près de Crossbourg : son chemin reste, car le sol 3D est déjà dessiné avec.
const VIEUX_CAMP := Vector2i(-56, -48)
## Le PNJ des voleurs, dans une ruelle de chaque ville (cases depuis le centre).
const PASSEURS := [Vector2i(29, 13), Vector2i(-32, -26), Vector2i(33, 34), Vector2i(-35, -32), Vector2i(-17, 38),
	Vector2i(-14, 41), Vector2i(-27, -35)]
## Le maître de guilde, sur la place de chaque ville, à l'écart des autres (cases depuis le centre).
const GUILDES := [Vector2i(-12, -1), Vector2i(4, 12), Vector2i(-15, 2), Vector2i(11, -17), Vector2i(11, 6), Vector2i(-4, 1), Vector2i(0, 1)]
const BRIDGES := [Vector2i(300, 200), Vector2i(520, 360), Vector2i(720, 360)]

# Points de passage des convois. Les deux voies du marais rejoignent la même ville.
const ROADS := [
	[G, [146, 161], [187, 176], [232, 209], [270, 200], [330, 200], [374, 153], [450, 176], [503, 113], [558, 111], M],
	[G, [118, 294], [198, 325], [218, 403], [307, 415], [375, 482], [463, 466], [512, 530], C],
	[M, [550, 152], [590, 202], [499, 270], [520, 333], [520, 390], [457, 424], [520, 468], C],
	[M, [676, 141], [631, 185], [710, 240], [687, 311], [720, 338], [720, 390], [681, 414], [702, 479], C],
	[C, [693, 541], [736, 484], [813, 503], [881, 449], [860, 406], [959, 382], [984, 323], A],
	[C, [526, 597], [435, 587], [409, 664], [313, 682], [256, 751], [169, 778], [145, 851], S],
	[C, [671, 594], [777, 603], [800, 678], [891, 690], [941, 769], [1036, 781], [1057, 867], B],
	[C, [567, 614], [636, 680], [621, 722], [560, 752], [547, 805], [630, 865], [600, 918], [600, 975], N],
	[S, [177, 919], [221, 982], [308, 991], [384, 1054], [471, 1026], [524, 1063], N],
	[N, [672, 1022], [760, 1047], [863, 999], [939, 1019], [979, 953], [1054, 927], B],
	[A, [1012, 243], [1034, 180], [935, 137], [944, 91], HEART],
	[A, [1147, 241], [1117, 198], [1169, 150], [1142, 108], ARCHIVES]
]
const RIDGES := [
	[[-4, 548], [125, 486], [246, 538], [202, 667], [169, 778], [221, 982], [175, 1124]],
	[[1204, 482], [1083, 517], [979, 480], [985, 625], [1036, 781], [979, 953], [1044, 1124]],
	[[190, 864], [351, 931], [494, 912], [600, 944], [759, 914], [911, 932], [1005, 868]],
	[[831, -4], [881, 187], [829, 308], [902, 440], [979, 480]],
	[[1070, -4], [1078, 151], [1057, 202]],
	[[126, 223], [223, 268], [188, 345]],
	[[528, 161], [477, 206], [401, 230]],
	[[618, 299], [644, 390], [601, 481]],
	[[301, 535], [350, 602], [379, 637]],
	[[853, 561], [836, 636], [930, 675]],
	[[451, 708], [547, 693], [585, 696]],
	[[772, 781], [692, 790], [606, 778]],
	[[362, 1123], [339, 1087], [389, 1002]],
	[[809, 936], [841, 963], [833, 991]]
]
const RIVER := [[264, -3], [322, 92], [300, 166], [300, 230], [356, 290],
	[434, 360], [550, 360], [627, 383], [687, 360], [752, 360], [830, 308]]

var atlas: Image
var atlas_png := PackedByteArray()
var navigation := AStarGrid2D.new()
var ground := PackedByteArray()
var climate := PackedByteArray()
var quiet_points: Array[Vector2] = []
var npc_points: Array[Vector2] = []   # PNJ hors des villes : pas de monstre sur leurs pieds
var patrols: Array[Dictionary] = []
var loaded_mobs: Dictionary = {}
var outdoor_zones: Array[int] = []
var population_seed := 0


static func _cell(point: Vector2i) -> Vector2i:
	return point * SCALE + Vector2i.ONE * 2


static func map_rules(source: Dictionary, interiors := true, varied_towns := true) -> Dictionary:
	var rules := source.duplicate(true)
	rules.monde.largeur = SIZE.x * SCALE
	rules.monde.hauteur = SIZE.y * SCALE
	rules.monde.repere_y = _cell(C).y
	# Dix minutes de course pour quinze minutes en chariot de départ.
	rules.stats.vitesse = float(rules.transports.transport_1.vitesse) * 1.5
	for i in TOWNS.size():
		var town: Dictionary = rules.villes["ville_%d" % (i + 1)]
		var center := _cell(TOWNS[i])
		town.x = center.x
		town.y = center.y
		if interiors:
			town.rayon = roundi(rules.stats.vitesse * TOWN_CROSSING_SECONDS / (2.0 * float(rules.monde.tuile)))
	if interiors:
		rules.buildings = TownBuildings.plans(rules, varied_towns)
		for npc in rules.pnj.values():
			if TownBuildings.PLAZA.has(npc.role):
				var offset := TownBuildings.outdoor_position(npc, varied_towns)
				npc.dx = offset.x
				npc.dy = offset.y
		for id in rules.buildings:
			var npc: Dictionary = rules.pnj[id]
			var town: Dictionary = rules.villes[npc.ville]
			var position: Vector2i = rules.buildings[id].npc
			npc.dx = position.x - int(town.x)
			npc.dy = position.y - int(town.y)
		for i in PASSEURS.size():
			rules.pnj["passeur_%d" % (i + 1)].merge({"dx": PASSEURS[i].x, "dy": PASSEURS[i].y}, true)
			rules.pnj["guilde_%d" % (i + 1)].merge({"dx": GUILDES[i].x, "dy": GUILDES[i].y}, true)
			var vendeuse := TownBuildings.marchande("ville_%d" % (i + 1))
			rules.pnj["marche_%d" % (i + 1)].merge({"dx": vendeuse.x, "dy": vendeuse.y}, true)
	var den := _cell(REPAIRE) - _cell(C)
	rules.pnj.receleur.merge({"ville": "ville_5", "dx": den.x, "dy": den.y}, true)
	# PNJ des quêtes et lieux, hors des villes : « carte » = position sur le plan (blocs de 4 cases)
	for d: Dictionary in rules.pnj.values() + rules.get("lieux", {}).values():
		if d.has("carte"):
			var cell := _cell(Vector2i(int(d.carte[0]), int(d.carte[1])))
			d.dx = cell.x - int(rules.villes[d.ville].x)
			d.dy = cell.y - int(rules.villes[d.ville].y)
	rules.zones = _population(source, int(rules.villes.ville_1.rayon) if interiors else 0)
	# Bandes pour la musique de région. Les contours précis sont calculés par _biome.
	rules.regions = []
	for row in range(0, SIZE.y, 16):
		var start := 0
		var biome := _biome(0, row)
		for x in range(8, SIZE.x + 1, 8):
			if x == SIZE.x or _biome(x, row) != biome:
				var region: Dictionary = source.regions[biome].duplicate()
				region.merge({"x0": start * SCALE, "x1": x * SCALE, "y0": row * SCALE,
					"y1": (row + 16) * SCALE}, true)
				rules.regions.append(region)
				start = x
				biome = _biome(x, row)
	return rules


static func _population(source: Dictionary, town_radius: int) -> Array:
	var result := []
	var species := [[], [], [], [], [], []]
	var lairs := [Vector2i(225, 378), Vector2i(763, 274), Vector2i(52, 642),
		Vector2i(764, 858), Vector2i(1137, 597)]
	for original in source.zones:
		var old := Vector2i(int(original.x), int(original.y))
		var zone: Dictionary = original.duplicate()
		if old.y <= 44 and old.x >= 384:
			var room := _cell(HEART if old.x == 528 else ARCHIVES)
			zone.x = room.x
			zone.y = room.y + old.y - 32
			result.append(zone)
			continue
		for i in source.regions.size():
			var region: Dictionary = source.regions[i]
			if old.x < region.x0 or old.x >= region.x1 or old.y < region.y0 or old.y >= region.y1:
				continue
			if source.monstres[zone.monstre].get("unique", false):
				var lair := _cell(lairs[i])
				zone.x = lair.x
				zone.y = lair.y
				result.append(zone)
			elif not species[i].has(zone.monstre):
				species[i].append(zone.monstre)
			break

	var territories: Array[Dictionary] = []
	var starter_biomes := [0, 1, 2, 3, 0, 4, 5]
	var sides := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT]
	for i in TOWNS.size():
		var pool: Array = species[starter_biomes[i]]
		pool.sort_custom(func(a: String, b: String) -> bool:
			return int(source.monstres[a].niveau) < int(source.monstres[b].niveau))
		for side in sides.size():
			var distance := ceili(float(town_radius) / SCALE) + 22 if town_radius > 0 else 19
			var point: Vector2i = TOWNS[i] + sides[side] * distance
			var monster: String = pool[[0, 0, 2, 1][side]]
			var territory := _territory(point, monster)
			territory.sortie = _cell(TOWNS[i]) + sides[side] * (town_radius + 6 if town_radius > 0 else 16)
			if town_radius > 0:
				territory.city_clearance = distance * SCALE - town_radius - 3
			territory.direction = sides[side]
			territories.append(territory)

	# Les territoires se partagent les mêmes frontières, jusqu'aux bords du monde.
	var counts := [0, 0, 0, 0, 0, 0]
	for y in range(56, SIZE.y, 112):
		for x in range(60, SIZE.x, 120):
			var point := Vector2i(x, y)
			if TOWNS.any(func(town: Vector2i) -> bool: return town.distance_squared_to(point) < 95 * 95):
				continue
			var biome := _biome(x, y)
			var pool: Array = species[biome]
			var monster: String = pool[counts[biome] % pool.size()]
			counts[biome] += 1
			territories.append(_territory(point, monster))
	for zone in territories:
		var center := Vector2(zone.x, zone.y)
		var limit := Vector2(SIZE * SCALE)
		var outline := PackedVector2Array([Vector2.ZERO, Vector2(limit.x, 0), limit, Vector2(0, limit.y)])
		for neighbor in territories:
			var other := Vector2(neighbor.x, neighbor.y)
			if center != other:
				outline = _clip_territory(outline, (center + other) * 0.5, (other - center).normalized())
		var radius := 0.0
		var circle_radius := INF
		var previous := outline[-1]
		for corner in outline:
			radius = maxf(radius, corner.distance_to(center))
			var edge := corner - previous
			if edge.length_squared() > 0.001:
				circle_radius = minf(circle_radius, absf(edge.cross(center - previous)) / edge.length())
			previous = corner
		zone.rayon = radius
		zone.rayon_cercle = minf(circle_radius, float(zone.get("city_clearance", INF)))
		zone.contour = outline
		result.append(zone)
	return result


static func _territory(point: Vector2i, monster: String) -> Dictionary:
	var center := _cell(point)
	return {"monstre": monster, "x": center.x, "y": center.y, "nombre": 0, "plein_air": true}


static func _clip_territory(outline: PackedVector2Array, midpoint: Vector2, normal: Vector2) -> PackedVector2Array:
	var clipped := PackedVector2Array()
	var previous := outline[-1]
	var previous_side := (previous - midpoint).dot(normal)
	for vertex in outline:
		var side := (vertex - midpoint).dot(normal)
		if (side <= 0.0) != (previous_side <= 0.0):
			clipped.append(previous.lerp(vertex, previous_side / (previous_side - side)))
		if side <= 0.0:
			clipped.append(vertex)
		previous = vertex
		previous_side = side
	return clipped


static func _biome(x: int, y: int) -> int:
	if y < 510:
		if x > 850 + int(y * 0.16):
			return 5
		if x > 300 + maxi(0, y - 224) and y < 365:
			return 1
		return 0
	if x < 207 + int(32 * sin(y * 0.014)):
		return 2
	if x > 1000 + int(36 * sin(y * 0.015)):
		return 4
	return 3 if y > 577 + absi(x - C.x) / 8 else 0


static func tile_biome(x: int, y: int) -> int:
	return _biome(x / SCALE, y / SCALE)


func _line(points: Array, kind: int, radius: int) -> void:
	var previous := Vector2.ZERO
	for i in points.size():
		var raw = points[i]
		var point := Vector2(raw[0], raw[1])
		if i > 0:
			var steps := ceili(previous.distance_to(point) * 2)
			for j in steps + 1:
				var p := Vector2i(previous.lerp(point, float(j) / steps).round())
				for y in range(maxi(0, p.y - radius), mini(SIZE.y, p.y + radius + 1)):
					for x in range(maxi(0, p.x - radius), mini(SIZE.x, p.x + radius + 1)):
						ground[y * SIZE.x + x] = kind
		previous = point


func setup(world_seed: int = -1) -> void:
	layout = map_rules(RpgData.rules())
	super.setup(world_seed)
	loaded_mobs.clear()
	outdoor_zones.clear()
	for i in zones.size():
		if zones[i].get("plein_air", false):
			outdoor_zones.append(i)
	# Ces postes servent à la simulation. La carte affiche les grands territoires.
	for post in patrols:
		post.vivants = 0
		zones.append(post)
		for i in post.nombre:
			_spawn_mob(zones.size() - 1)


func join(character: Dictionary) -> int:
	if character.get("carte", "") != MAP_ID:
		character["carte"] = MAP_ID
		if store == null or store.dir != "user://rpg/grandes_routes":
			character["pos"] = []
	return super.join(character)


func _generate(seed_value: int) -> void:
	population_seed = seed_value
	ground.resize(SIZE.x * SIZE.y)
	climate.resize(ground.size())
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.065
	for y in SIZE.y:
		for x in SIZE.x:
			var i := y * SIZE.x + x
			var bio := _biome(x, y)
			climate[i] = bio
			var density := noise.get_noise_2d(x, y)
			ground[i] = SOILS[bio]
			if density > 0.36:
				ground[i] = T_ROCK if bio in [2, 4] else T_FOREST
			elif density < (-0.46 if bio == 1 else -0.65):
				ground[i] = T_WATER
	for ridge in RIDGES:
		_line(ridge, T_ROCK, 2)
	_line(RIVER, T_WATER, 1)
	for route in ROADS:
		_line(route, T_ROAD, 1)
	var camp := _cell(C) + VIEUX_CAMP
	_line([C, camp / SCALE], T_ROAD, 1)
	# Les raccourcis à grande distance utilisent une grille de quatre cases.
	for city in map_section("villes").values():
		var town := Vector2i(city.x, city.y) / SCALE
		var radius := ceili(float(city.rayon) / SCALE)
		for y in range(town.y - radius, town.y + radius + 1):
			for x in range(town.x - radius, town.x + radius + 1):
				var i := y * SIZE.x + x
				if Vector2i(x, y).distance_squared_to(town) <= radius * radius and ground[i] != T_ROAD:
					ground[i] = T_GRASS
	_build_navigation()
	_expand_terrain()
	_settlements()
	atlas_png = atlas.save_png_to_buffer()
	_place_patrols()
	ground.clear()
	climate.clear()


func _place_patrols() -> void:
	quiet_points.clear()
	patrols.clear()
	for p in BRIDGES + [HEART, ARCHIVES, REPAIRE]:
		quiet_points.append(Vector2(_cell(p)))
	npc_points.clear()
	for d: Dictionary in layout.pnj.values():
		if d.has("carte"):
			npc_points.append(Vector2(_cell(Vector2i(int(d.carte[0]), int(d.carte[1])))))
	# Les passages suivent les intersections réelles, même si une route est déplacée.
	for road in ROADS:
		for i in range(1, road.size()):
			var a := Vector2(road[i - 1][0], road[i - 1][1])
			var b := Vector2(road[i][0], road[i][1])
			for ridge in RIDGES:
				for j in range(1, ridge.size()):
					var cross_point = Geometry2D.segment_intersects_segment(a, b,
						Vector2(ridge[j - 1][0], ridge[j - 1][1]), Vector2(ridge[j][0], ridge[j][1]))
					if cross_point != null:
						quiet_points.append(Vector2(_cell(Vector2i(cross_point.round()))))

	# Chaque groupe a son propre point de retour, y compris après sa réapparition.
	for road in ROADS:
		for i in range(1, road.size()):
			var a := Vector2(road[i - 1][0], road[i - 1][1])
			var b := Vector2(road[i][0], road[i][1])
			var count := maxi(1, roundi(a.distance_to(b) / 27.0))
			for j in count:
				var cell := _cell(Vector2i(a.lerp(b, (j + 0.5) / count).round()))
				if not _can_spawn(cell):
					continue
				var nearest := {}
				for zone in layout.zones:
					if not zone.get("plein_air", false):
						continue
					if Geometry2D.is_point_in_polygon(Vector2(cell), zone.contour):
						nearest = zone
						break
				if not nearest.is_empty():
					patrols.append({"monstre": nearest.monstre, "x": cell.x, "y": cell.y,
						"rayon": 5, "nombre": 2, "patrouille": true})
	for zone in layout.zones:
		if not zone.has("sortie"):
			continue
		var direction: Vector2i = zone.direction
		var lateral := Vector2i(-direction.y, direction.x)
		for offset in range(24):
			var cell: Vector2i = zone.sortie + direction * offset
			if not _can_spawn(cell):
				cell += lateral * (2 if offset % 2 == 0 else -2)
			if _can_spawn(cell):
				patrols.append({"monstre": zone.monstre, "x": cell.x, "y": cell.y,
					"rayon": 0, "nombre": 2, "patrouille": true})
				break


func _can_spawn(cell: Vector2i) -> bool:
	if not passable(cell, true):
		return false
	for point in quiet_points:
		if point.distance_squared_to(Vector2(cell)) < 48 * 48:
			return false
	for point in npc_points:
		if point.distance_squared_to(Vector2(cell)) < 12 * 12:
			return false
	return true


func _spawn_mob(zi: int) -> void:
	var zone: Dictionary = zones[zi]
	var on_road := bool(zone.get("patrouille", false))
	if not on_road:
		super._spawn_mob(zi)
		return
	var center := Vector2i(zone.x, zone.y)
	var radius := int(zone.rayon)
	for attempt in 100:
		var offset := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius
		var cell := center + Vector2i(offset.round())
		if not _can_spawn(cell) or (radius > 0 and terr[_ti(cell)] != T_ROAD):
			continue
		_spawn_at(zi, cell)
		return


func _spawn_at(zi: int, cell: Vector2i) -> int:
	# La création commune conserve les variantes et les statistiques.
	var zone: Dictionary = zones[zi]
	var spawn := {"monstre": zone.monstre, "x": cell.x, "y": cell.y,
		"rayon": 0, "vivants": zone.vivants}
	var id := next_id
	zones[zi] = spawn
	super._spawn_mob(zi)
	zone.vivants = spawn.vivants
	zones[zi] = zone
	return id


func step() -> void:
	if not paused:
		_update_outdoor_mobs()
	super.step()


func _update_outdoor_mobs() -> void:
	var keep := {}
	var width := ceili(float(w) / sector)
	var height := ceili(float(h) / sector)
	for id in pc_of:
		var player := pc(id)
		if player == null:
			continue
		var center := _sector_xy(player.sector)
		for y in range(maxi(0, center.y - ACTIVE_RANGE - 1), mini(height, center.y + ACTIVE_RANGE + 2)):
			for x in range(maxi(0, center.x - ACTIVE_RANGE - 1), mini(width, center.x + ACTIVE_RANGE + 2)):
				var coord := Vector2i(x, y)
				keep[coord] = true
				var offset := coord - center
				if not loaded_mobs.has(coord) and maxi(absi(offset.x), absi(offset.y)) <= ACTIVE_RANGE:
					loaded_mobs[coord] = _populate_sector(coord)
	for coord in loaded_mobs.keys():
		if keep.has(coord):
			continue
		var group: Dictionary = loaded_mobs[coord]
		# Garder les cadavres jusqu'à la fin de leur délai de réapparition.
		if group.keys().any(func(id: int) -> bool: return ents[id].dead):
			continue
		for id in group:
			var mob: Ent = ents[id]
			zones[mob.zone].vivants -= 1
			_remove(mob)
		loaded_mobs.erase(coord)


func _populate_sector(coord: Vector2i) -> Dictionary:
	var group := {}
	var sampler := RandomNumberGenerator.new()
	sampler.seed = hash(Vector3i(coord.x, coord.y, population_seed))
	var origin := coord * sector
	var bounds := Rect2i(origin, Vector2i.ONE * sector)
	for zi in outdoor_zones:
		var zone: Dictionary = zones[zi]
		var center := Vector2i(zone.x, zone.y)
		var radius := float(zone.rayon)
		var closest := center.clamp(bounds.position, bounds.end - Vector2i.ONE)
		if Vector2(closest - center).length_squared() >= radius * radius:
			continue
		for y in range(origin.y, mini(bounds.end.y, h), DENSITY_CELL):
			for x in range(origin.x, mini(bounds.end.x, w), DENSITY_CELL):
				var cell := Vector2i(sampler.randi_range(x, mini(x + DENSITY_CELL, w) - 1),
					sampler.randi_range(y, mini(y + DENSITY_CELL, h) - 1))
				var outline: PackedVector2Array = zone.contour
				if not Geometry2D.is_point_in_polygon(Vector2(cell), outline) or not _can_spawn(cell):
					continue
				var distance := _territory_depth(Vector2(cell), Vector2(center), outline)
				# Neuf monstres pour un disque de rayon 22 au centre.
				var chance := (64.0 * 9.0 / (PI * 22.0 * 22.0)) * lerpf(1.0, 0.16, smoothstep(0.22, 1.0, distance))
				if sampler.randf() < chance:
					group[_spawn_at(zi, cell)] = true
	return group


static func _territory_depth(point: Vector2, center: Vector2, outline: PackedVector2Array) -> float:
	var fraction := 0.0
	var previous := outline[-1]
	for vertex in outline:
		var edge := vertex - previous
		var width := edge.cross(center - previous)
		if absf(width) > 0.001:
			fraction = maxf(fraction, 1.0 - edge.cross(point - previous) / width)
		previous = vertex
	return fraction


func _tick_mob(mob: Ent) -> void:
	var zi := mob.zone
	if not mob.dead or zi < 0 or not zones[zi].get("plein_air", false):
		super._tick_mob(mob)
		return
	mob.dead_t -= DT
	if mob.dead_t <= 0.0:
		var group: Dictionary = loaded_mobs[_sector_xy(_sector_of(mob.home))]
		group.erase(mob.id)
		_remove(mob)
		zones[zi].vivants -= 1
		group[_spawn_at(zi, tile_of(mob.home))] = true


func _build_navigation() -> void:
	navigation.region = Rect2i(Vector2i.ZERO, SIZE)
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	navigation.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	navigation.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	navigation.update()
	atlas = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	for y in SIZE.y:
		for x in SIZE.x:
			var p := Vector2i(x, y)
			var i := y * SIZE.x + x
			var kind := ground[i]
			var color: Color = TINT[climate[i]]
			if kind in [T_FOREST, T_ROCK, T_WATER]:
				navigation.set_point_solid(p)
				color = MAP_COLORS[kind]
				if kind == T_ROCK:
					color = Color("665f62")
			elif kind == T_ROAD:
				color = Color("f5b04e")
			atlas.set_pixel(x, y, color)
	for bridge in BRIDGES:
		atlas.fill_rect(Rect2i(bridge - Vector2i(2, 2), Vector2i(5, 5)), Color("864923"))
	# Écarter les groupes de monstres des obstacles sans percer de nouveaux passages.
	for zone in layout.zones:
		if zone.get("plein_air", false):
			continue
		var p := Vector2i(int(zone.x), int(zone.y)) / SCALE
		if navigation.is_point_solid(p):
			var center := _cell(_nearby(p))
			zone.x = center.x
			zone.y = center.y


func _nearby(p: Vector2i) -> Vector2i:
	for radius in range(0, 40):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var candidate := p + Vector2i(x, y)
				if navigation.is_in_boundsv(candidate) and not navigation.is_point_solid(candidate):
					return candidate
	return p


func _expand_terrain() -> void:
	# Agrandissement natif du plan, sans boucle GDScript sur les 21 millions de cases.
	var image := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_L8, ground)
	image.resize(w, h, Image.INTERPOLATE_NEAREST)
	terr = image.get_data()
	town_of.resize(w * h)
	town_of.fill(0)


func _settlements() -> void:
	var towns := map_section("villes")
	for id in towns:
		var town: Dictionary = towns[id]
		var center := Vector2i(int(town.x), int(town.y))
		var radius := int(town.rayon)
		var square: Rect2i = TownBuildings.SQUARES[id]
		var directions := gates(center)
		for y in range(-radius - 2, radius + 3):
			for x in range(-radius - 2, radius + 3):
				var offset := Vector2i(x, y)
				var index := _ti(center + offset)
				var distance := offset.length()
				if distance < radius - 0.5:
					var paved := square.has_point(offset) or terr[index] == T_ROAD
					if id == "ville_1":
						paved = paved or absi(x) <= 3 or absi(y) <= 3 or absi(y + 23) <= 2 or absi(y - 24) <= 2
					terr[index] = T_TOWN if paved else T_GRASS
					town_of[index] = 1
				elif distance <= radius + 0.5:
					if directions.any(func(dir: Vector2) -> bool:
						return dir.dot(Vector2(offset)) > 0.0 and absf(dir.cross(Vector2(offset))) <= 3.0):
						terr[index] = T_ROAD
						town_of[index] = 1
					else:
						terr[index] = T_WALL
				elif distance <= radius + 2:
					terr[index] = T_ROAD
		if TownBuildings.STREETS.has(id):
			_pave_districts(id, center, TownBuildings.STREETS[id])
		for y in range(-radius, radius, SCALE):
			for x in range(-radius, radius, SCALE):
				var cell := center + Vector2i(x, y)
				var terrain := terr[_ti(cell)]
				if terrain in [T_TOWN, T_WALL, T_ROAD]:
					atlas.set_pixel(cell.x / SCALE, cell.y / SCALE, MAP_COLORS[terrain])
	for plan in layout.buildings.values():
		var rect: Rect2i = plan.rect
		var door: Vector2i = plan.door
		for y in range(door.y + 1, door.y + 6):
			for x in range(door.x - 1, door.x + 2):
				terr[_ti(Vector2i(x, y))] = T_TOWN
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, y)
				terr[_ti(cell)] = T_WALL if TownBuildings.blocked(plan, cell) else T_TOWN
		atlas.fill_rect(Rect2i(rect.position / SCALE, Vector2i.ONE + rect.size / SCALE), plan.color)
	var centre := Vector2i(towns.ville_1.x, towns.ville_1.y)
	for decalage in preload("res://scripts/rpg/gloupville.gd").obstacles():
		var c: Vector2i = centre + decalage
		terr[_ti(c)] = T_WALL
		# Un détour de longue portée ne doit pas viser le milieu d'une maison.
		if _cell(c / SCALE) == c:
			navigation.set_point_solid(c / SCALE)
	# les villes refaites : maisons, étals et monument de leur plan (scripts/rpg/villes_plan.gd)
	for id in VillesPlan.VILLES:
		var town: Dictionary = towns[id]
		var middle := Vector2i(int(town.x), int(town.y))
		for decalage in VillesPlan.obstacles(VillesPlan.plan(id, layout, gates(middle))):
			var c: Vector2i = middle + decalage
			terr[_ti(c)] = T_WALL
			if _cell(c / SCALE) == c:
				navigation.set_point_solid(c / SCALE)
	for id in TownBuildings.PORTAILS:
		var place: Array = TownBuildings.PORTAILS[id]
		var stand: Array = TownBuildings.MARCHES[id]
		var cases: Array[Vector2i] = []
		VillesPlan._bloc(cases, Vector2(place[0], place[1]), place[2], Vector2(2.07, 1.06))
		VillesPlan._bloc(cases, Vector2(stand[0], stand[1]), stand[2], TownBuildings.STAND + Vector2(0.2, 0.2))
		for decalage in cases:
			var c := Vector2i(int(towns[id].x), int(towns[id].y)) + decalage
			terr[_ti(c)] = T_WALL
			if _cell(c / SCALE) == c:
				navigation.set_point_solid(c / SCALE)
	for target in [HEART, ARCHIVES]:
		_dungeon(_cell(target))


## Directions des portes d'une ville (centre en cases) : les quatre points cardinaux et chaque grande route.
static func gates(center: Vector2i) -> Array[Vector2]:
	var directions: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
	var marker := Vector2i(center / SCALE)
	for route in ROADS:
		if route[0] == marker:
			directions.append((Vector2(route[1][0], route[1][1]) - Vector2(marker)).normalized())
		elif route[-1] == marker:
			directions.append((Vector2(route[-2][0], route[-2][1]) - Vector2(marker)).normalized())
	return directions


func _pave_districts(id: String, center: Vector2i, streets: Array) -> void:
	var segments: Array[Vector4] = []
	for street: Array in streets:
		for i in range(1, street.size()):
			var start: Vector2i = center + street[i - 1]
			var end: Vector2i = center + street[i]
			segments.append(Vector4(start.x, start.y, end.x, end.y))
			_pave_street(Vector2(start), Vector2(end), 2)
	for building: Dictionary in layout.buildings.values():
		if building.town != id:
			continue
		var door := Vector2(building.door) + Vector2(0, 2)
		var junction := door
		var nearest := INF
		for segment in segments:
			var point := Geometry2D.get_closest_point_to_segment(door,
				Vector2(segment.x, segment.y), Vector2(segment.z, segment.w))
			if point.y >= door.y - 0.5 and point.distance_squared_to(door) < nearest:
				junction = point
				nearest = point.distance_squared_to(door)
		_pave_street(door, junction, 1)
	for npc in layout.pnj.values():
		if npc.ville == id and TownBuildings.PLAZA.has(npc.role):
			var position := Vector2(center + Vector2i(npc.dx, npc.dy))
			_pave_street(position, position, 2)


func _pave_street(start: Vector2, end: Vector2, width: int) -> void:
	var steps := maxi(1, ceili(start.distance_to(end) * 2.0))
	for i in steps + 1:
		var point := Vector2i(start.lerp(end, float(i) / steps).round())
		for y in range(point.y - width, point.y + width + 1):
			for x in range(point.x - width, point.x + width + 1):
				var index := _ti(Vector2i(x, y))
				if town_of[index] == 1 and terr[index] != T_WALL:
					terr[index] = T_TOWN


func _walk(entity: Ent, destination: Vector2, arrive: float) -> bool:
	# Un détour peut augmenter la distance à vol d'oiseau pendant plusieurs minutes.
	if entity.kind == "pc" and not entity.path.is_empty() and entity.task.get("_dest") == destination:
		entity.task["_best_t"] = time
	return super._walk(entity, destination, arrive)


func find_path(from: Vector2, to: Vector2, mob := false, limite := 4000) -> Array:
	if mob or from.distance_to(to) < 24 * tile:
		return super.find_path(from, to, mob, limite)
	var start := tile_of(from) / SCALE
	var goal := tile_of(to) / SCALE
	# Dans les salles, le calcul précis prend le relais au seuil sud.
	for dungeon: Vector2i in [HEART, ARCHIVES]:
		var entrance := _center(_cell(dungeon) + Vector2i(0, 24))
		if Vector2(start - dungeon).length() < 6:
			return super.find_path(from, entrance, false) + find_path(entrance, to)
		if Vector2(goal - dungeon).length() < 6:
			return find_path(from, entrance) + super.find_path(entrance, to, false)
	# On part tout de suite vers la cible, au plus court (pas de préférence pour les routes) : on ne regarde
	# que les HORIZON prochaines cases. Au bout, le chemin est vide et _walk redemande la suite d'ici.
	var etape := to
	if from.distance_to(to) > HORIZON * tile:
		etape = from + (to - from).normalized() * HORIZON * tile
	if _straight(from, etape, false):
		return [etape]
	# Un obstacle tout près (arbre, rocher, eau, maison, mur) : on le contourne sur place.
	var local := super.find_path(from, etape, false)
	if not local.is_empty() and (local.back() as Vector2).distance_to(etape) < tile * 3.0:
		return local
	# Obstacle trop grand pour le contourner sur place (un lac, une montagne) : la grille de quatre cases
	# donne le détour, dont on ne garde que le prochain tronçon.
	return _detour(from, to, start, goal)


## Le prochain tronçon d'un grand détour, par la grille de quatre cases : tout droit tant que rien ne bloque.
func _detour(from: Vector2, to: Vector2, start: Vector2i, goal: Vector2i) -> Array:
	var destination := to
	if navigation.is_point_solid(goal):
		goal = _nearby(goal)
		destination = _center(_cell(goal))
	var route := navigation.get_id_path(start, goal)
	if route.is_empty():
		return []
	var points: Array = []
	var long := 0.0
	var prev := from
	for i in range(1, route.size()):
		var p := destination if i == route.size() - 1 else _center(_cell(route[i]))
		points.append(p)
		long += prev.distance_to(p)
		prev = p
		if long > HORIZON * 2 * tile:
			break
	var path: Array = []
	var last := from
	var i := 0
	while i < points.size():
		var j := i
		while j + 1 < points.size() and _straight(last, points[j + 1], false):
			j += 1
		if _straight(last, points[j], false):
			path.append(points[j])
		else:
			var local := super.find_path(last, points[j], false)
			if local.is_empty():
				return path
			path.append_array(local)
		last = path.back()
		i = j + 1
	return path
