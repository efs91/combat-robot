class_name RtsMapGen
extends RefCounted
## Cartes du mode RTS : generees a partir d'une graine, ou creees avec l'editeur (fichiers JSON).
## Format : {n, terr (PackedByteArray : 0 terre, 1 eau, 2 montagne), biome, seed, nodes: [[type, x, y]],
##           starts: [[x, y]], ents: [[type, joueur, x, y]], name}

const SIZES := {"petite": 48, "moyenne": 64, "grande": 96}
const DIR := "user://cartes_rts"


static func generate(seed_value: int, size_name: String, biome: String, players: int) -> Dictionary:
	var n: int = SIZES.get(size_name, 64)
	var tile := RtsData.tile()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var bio: Dictionary = RtsData.biomes().get(biome, RtsData.biomes().get("plaine", {}))
	var terr := PackedByteArray()
	terr.resize(n * n)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.06
	var forest := FastNoiseLite.new()
	forest.seed = seed_value + 7
	forest.frequency = 0.09
	for y in n:
		for x in n:
			var e := noise.get_noise_2d(x, y)
			var edge := minf(minf(x, y), minf(n - 1 - x, n - 1 - y)) / float(n)
			if e < -0.32 or (edge < 0.04 and e < 0.1):
				terr[y * n + x] = 1
			elif e > 0.48:
				terr[y * n + x] = 2
	# une mer d'un cote pour les bateaux
	var side := rng.randi() % 4
	var depth := int(n * 0.12)
	for y in n:
		for x in n:
			var d := [x, y, n - 1 - x, n - 1 - y][side] as int
			if d < depth - int(3.0 * sin(float(x + y) * 0.3)):
				terr[y * n + x] = 1
	# departs sur un cercle, equilibres
	var starts: Array = []
	var a0 := rng.randf() * TAU
	var c := Vector2(n / 2.0, n / 2.0)
	var players_n := maxi(1, players)
	for i in players_n:
		var a := a0 + TAU * i / players_n
		var p := c + Vector2.from_angle(a) * n * 0.3
		starts.append(Vector2i(clampi(int(p.x), 8, n - 9), clampi(int(p.y), 8, n - 9)))
	for s in starts:
		for y in range(-8, 9):
			for x in range(-8, 9):
				var t: Vector2i = s + Vector2i(x, y)
				if t.x >= 0 and t.y >= 0 and t.x < n and t.y < n and Vector2(x, y).length() <= 8.0:
					terr[t.y * n + t.x] = 0
	# tous les departs relies par la terre
	for i in range(1, starts.size()):
		if not _connected(terr, n, starts[0], starts[i]):
			_carve(terr, n, starts[0], starts[i])
	var used := {}
	var nodes: Array = []
	for i in starts.size():
		var s: Vector2i = starts[i]
		var a := a0 + TAU * i / players_n + PI   # ressources vers l'interieur : symetriques
		var put := func(type: String, dist: float, ang: float, count: int, spread: float) -> void:
			for k in count:
				var base := Vector2(s) + Vector2.from_angle(a + ang) * dist
				var off := Vector2.from_angle(TAU * k / maxf(1, count)) * spread * (0.4 + 0.6 * float(k % 3) / 2.0)
				var t := _free_near(terr, n, used, Vector2i(base + off), type == "poisson")
				if t.x >= 0:
					used[t.y * n + t.x] = true
					nodes.append([type, (t.x + 0.5) * tile, (t.y + 0.5) * tile])
		put.call("buisson", 5.0, 0.9, 6, 1.5)
		put.call("arbre", 9.0, -0.6, 14, 2.6)
		put.call("carriere", 7.0, 2.2, 2, 0.8)
		put.call("mine", 7.5, -2.2, 2, 0.8)
	# forets et ressources dispersees
	for y in n:
		for x in n:
			if terr[y * n + x] != 0 or used.has(y * n + x):
				continue
			var far := true
			for s in starts:
				if Vector2(s).distance_to(Vector2(x, y)) < 9.0:
					far = false
			if not far:
				continue
			if forest.get_noise_2d(x, y) > 0.32 and rng.randf() < 0.55 * float(bio.get("trees", 1.0)):
				used[y * n + x] = true
				nodes.append(["arbre", (x + 0.5) * tile, (y + 0.5) * tile])
			elif rng.randf() < 0.004 * float(bio.get("bushes", 1.0)):
				used[y * n + x] = true
				nodes.append(["buisson", (x + 0.5) * tile, (y + 0.5) * tile])
			elif rng.randf() < 0.002:
				used[y * n + x] = true
				nodes.append(["carriere" if rng.randf() < 0.5 else "mine", (x + 0.5) * tile, (y + 0.5) * tile])
	for y in n:
		for x in n:
			if terr[y * n + x] == 1 and rng.randf() < 0.012 and _near_land(terr, n, x, y, 3):
				nodes.append(["poisson", (x + 0.5) * tile, (y + 0.5) * tile])
	var st: Array = []
	for s in starts:
		st.append([(s.x + 0.5) * tile, (s.y + 0.5) * tile])
	return {"n": n, "terr": terr, "biome": biome, "seed": seed_value, "nodes": nodes, "starts": st, "ents": [],
		"name": "Carte aléatoire n°%d" % seed_value}


static func _free_near(terr: PackedByteArray, n: int, used: Dictionary, c: Vector2i, water: bool) -> Vector2i:
	for r in range(0, 6):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var t := c + Vector2i(x, y)
				if t.x < 1 or t.y < 1 or t.x >= n - 1 or t.y >= n - 1 or used.has(t.y * n + t.x):
					continue
				if terr[t.y * n + t.x] == (1 if water else 0):
					return t
	return Vector2i(-1, -1)


static func _near_land(terr: PackedByteArray, n: int, x: int, y: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var tx := x + dx
			var ty := y + dy
			if tx >= 0 and ty >= 0 and tx < n and ty < n and terr[ty * n + tx] == 0:
				return true
	return false


static func _connected(terr: PackedByteArray, n: int, a: Vector2i, b: Vector2i) -> bool:
	var seen := PackedByteArray()
	seen.resize(n * n)
	var todo: Array = [a]
	seen[a.y * n + a.x] = 1
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if c == b:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var t: Vector2i = c + d
			if t.x >= 0 and t.y >= 0 and t.x < n and t.y < n and seen[t.y * n + t.x] == 0 and terr[t.y * n + t.x] == 0:
				seen[t.y * n + t.x] = 1
				todo.append(t)
	return false


static func _carve(terr: PackedByteArray, n: int, a: Vector2i, b: Vector2i) -> void:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for s in steps + 1:
		var p := Vector2(a).lerp(Vector2(b), float(s) / maxf(1, steps))
		for y in range(-1, 2):
			for x in range(-1, 2):
				var t := Vector2i(p) + Vector2i(x, y)
				if t.x >= 0 and t.y >= 0 and t.x < n and t.y < n:
					terr[t.y * n + t.x] = 0


# ---------------------------------------------------------------- cartes enregistrees (editeur)

static func list_saved() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	return out


static func save_map(name: String, m: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var d := m.duplicate(true)
	d["terr"] = Marshalls.raw_to_base64(m["terr"])
	d["name"] = name
	var f := FileAccess.open("%s/%s.json" % [DIR, name.validate_filename()], FileAccess.WRITE)
	if f == null:
		return "Impossible d'enregistrer la carte."
	f.store_string(JSON.stringify(d))
	return ""


static func load_map(name: String) -> Dictionary:
	var f := FileAccess.open("%s/%s.json" % [DIR, name.validate_filename()], FileAccess.READ)
	if f == null:
		return {}
	return from_json(f.get_as_text())


static func from_json(txt: String) -> Dictionary:
	var d = JSON.parse_string(txt)
	if not (d is Dictionary) or not d.has("n") or not d.has("terr"):
		return {}
	var n := clampi(int(d["n"]), 16, 160)
	var terr := Marshalls.base64_to_raw(str(d["terr"]))
	if terr.size() != n * n:
		return {}
	var out := {"n": n, "terr": terr, "biome": str(d.get("biome", "plaine")), "seed": int(d.get("seed", 0)),
		"nodes": [], "starts": [], "ents": [], "name": str(d.get("name", "carte"))}
	for nd in d.get("nodes", []):
		if nd is Array and nd.size() == 3 and RtsData.nodes().has(str(nd[0])):
			out["nodes"].append([str(nd[0]), float(nd[1]), float(nd[2])])
	for s in d.get("starts", []):
		if s is Array and s.size() == 2:
			out["starts"].append([float(s[0]), float(s[1])])
	for e in d.get("ents", []):
		if e is Array and e.size() == 4 and RtsData.kind_of(str(e[0])) in ["unit", "building"]:
			out["ents"].append([str(e[0]), int(e[1]), float(e[2]), float(e[3])])
	return out
