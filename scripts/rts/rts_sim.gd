class_name RtsSim
extends RefCounted
## Simulation du mode RTS (civilisation). Elle fait autorite : la souris et les programmes passent
## par la meme fonction command(), avec les memes regles (couts, prerequis, droits, visibilite).
## Aucun affichage ici : l'interface lit view() et detail().

const DT := 1.0 / 20.0          # 20 tours par seconde
const FOG_EVERY := 4            # brouillard recalcule tous les 4 tours
const PATHS_PER_TICK := 40      # garde-fou : chemins calcules par tour
const NEAR := 22.0              # distance de contact
const LOG_MAX := 200

var rules: Dictionary
var tile := 32.0
var n := 64                     # carte : n x n cases
var terr := PackedByteArray()   # 0 terre, 1 eau, 2 montagne
var occ := PackedInt32Array()   # entite qui bloque la case (batiment, ressource), 0 = libre
var biome := "plaine"
var seed_value := 0
var time := 0.0
var tick := 0
var speed := 1.0
var res_mult := 2.0         # quantite dans chaque arbre, buisson, carriere... (x1 faible, x2 normal, x4, x10)
var paused := false
var ended := false
var winner_team := -1
var settings: Dictionary = {}
var players: Array = []         # [{id, name, color, team, stock, techs...}]
var ents: Dictionary = {}       # id -> Ent
var next_id := 1
var projs: Array = []           # projectiles
var vm: RtsVM
var _paths_left := 0
var _buckets: Dictionary = {}   # recherche spatiale : cellule -> [ids]
var _stat_ver := 0

enum Pose { IDLE, WALK, CHOP, FORAGE, MINE, BUILD, ATTACK }
enum Facing { EAST, SOUTH, WEST, NORTH }
const ATTACK_POSE_TIME := 0.34


class Ent:
	var id := 0
	var owner := -1             # -1 : nature (ressources)
	var kind := ""              # unit, building, node
	var type := ""
	var pos := Vector2.ZERO
	var hp := 1.0
	var level := 0              # batiments a niveaux (tour, mur, porte)
	# unite
	var task: Dictionary = {}
	var task_seq := 0           # numero de la tache (les programmes attendent sa fin)
	var task_end: Dictionary = {}   # {seq, ok, msg}
	var path: Array = []
	var path_i := 0
	var carry_res := ""
	var carry := 0.0
	var cool: Array = []
	var facing := Facing.EAST
	var pose := Pose.IDLE
	var pose_since := 0.0
	var attack_since := -100.0
	var stance := ""
	var home := Vector2.ZERO
	var idle_since := 0.0       # heure ou l'unite est devenue inactive
	var attacked_by := 0
	var attacked_t := -100.0
	var inside := 0             # dans un batiment / un bateau
	var cargo: Array = []       # unites a l'interieur
	var manual := false         # commande manuelle en cours : programme suspendu
	var prog_off := false       # programme arrete par le joueur
	# batiment
	var built := 1.0            # 0..1 (fondations en cours de construction)
	var queue: Array = []       # [{u, t, total, pop}]
	var research: Dictionary = {}
	var rqueue: Array = []      # recherches en attente (deja payees)
	var rally := Vector2.INF
	var rally_node := 0         # ressource (ou ferme) sous le point de ralliement
	var gate_open := false
	var farmer := 0
	# ressource
	var amount := 0
	# bulle
	var say := ""
	var say_t := 0.0
	var say_lvl := "info"
	var said: Dictionary = {}   # texte -> temps (evite les repetitions)
	var sc: Dictionary = {}     # cache des caracteristiques
	var sc_ver := -1
	var ev_t: Dictionary = {}   # evenement -> temps du dernier
	var zones_in: Dictionary = {}
	var seen_enemy := false


# ============================================================ creation

func _init() -> void:
	rules = RtsData.rules()
	tile = RtsData.tile()
	vm = RtsVM.new(self)


## Nouvelle partie. cfg : {map:{n, terr, biome, nodes, starts, ents?}, players:[{name, team, color, ai, control}],
## start:{bois...}, pop_max, victory, victory_arg, time_limit, speed, start_units}
func setup(cfg: Dictionary) -> void:
	settings = cfg.duplicate(true)
	var m: Dictionary = cfg["map"]
	n = int(m["n"])
	terr = PackedByteArray(m["terr"])
	biome = str(m.get("biome", "plaine"))
	seed_value = int(m.get("seed", 0))
	occ = PackedInt32Array()
	occ.resize(n * n)
	speed = float(cfg.get("speed", 1.0))
	res_mult = clampf(float(cfg.get("res_mult", 2.0)), 0.5, 20.0)
	var start_res: Dictionary = cfg.get("start", rules["defaults"]["start"])
	var starts: Array = m.get("starts", [])
	var pls: Array = cfg.get("players", [])
	for i in pls.size():
		var pc: Dictionary = pls[i]
		var p := {"id": i, "name": str(pc.get("name", "Joueur %d" % (i + 1))), "team": int(pc.get("team", i)),
			"color": str(pc.get("color", RtsSim.player_color(i))), "ai": str(pc.get("ai", "")),
			"control": str(pc.get("control", cfg.get("control", "libre"))),
			"stock": {}, "techs": {}, "alive": true, "resigned": false,
			"programs": {"global": [], "family": {}, "group": {}, "ent": {}},
			"groups": {}, "group_order": [], "zones": {}, "known": {},
			"fog_vis": PackedByteArray(), "fog_exp": PackedByteArray(), "log": [], "log_seq": 0,
			"debug": {"paused": false, "step": 0}, "score": 0}
		for r in RtsData.RES:
			p["stock"][r] = int(start_res.get(r, 0))
		p["fog_vis"].resize(n * n)
		p["fog_exp"].resize(n * n)
		players.append(p)
	for nd in m.get("nodes", []):
		_spawn_node(str(nd[0]), Vector2(float(nd[1]), float(nd[2])))
	for i in players.size():
		if i < starts.size():
			var st: Vector2 = Vector2(starts[i][0], starts[i][1])
			var su: Dictionary = cfg.get("start_units", {"hotel_de_ville": 1, "villageois": 1})
			var tc := Vector2i(int(st.x / tile), int(st.y / tile))
			if int(su.get("hotel_de_ville", 1)) > 0:
				_place_building(i, "hotel_de_ville", tc, true)
			for k in range(int(su.get("villageois", 1))):
				var u := _spawn_unit(i, "villageois", st + Vector2(0, tile * 2.6) + Vector2(k * 18.0, 0))
				u.home = u.pos
	for pe in m.get("ents", []):   # carte d'editeur / mission : entites placees
		var owner := int(pe[1])
		if owner >= players.size():
			continue
		var t := str(pe[0])
		var pos := Vector2(float(pe[2]), float(pe[3]))
		match RtsData.kind_of(t):
			"building": _place_building(owner, t, Vector2i(int(pos.x / tile), int(pos.y / tile)), true)
			"unit": _spawn_unit(owner, t, pos)
	for p in players:
		if str(p["ai"]) != "":
			p["programs"]["global"] = RtsAI.program(str(p["ai"]))
	_update_fog(true)
	for p in players:
		vm.reload_player(int(p["id"]))


static func fmt(f) -> String:
	if not (f is float or f is int):
		return str(f)
	if absf(float(f) - roundf(float(f))) < 0.0001:
		return str(int(roundf(float(f))))
	return str(snappedf(float(f), 0.01))


static func player_color(i: int) -> String:
	return ["3a86ff", "e63946", "2a9d8f", "f4a261", "9b5de5", "00bbf9", "f15bb5", "8ac926"][i % 8]


func _new_ent(kind: String, type: String, owner: int, pos: Vector2) -> Ent:
	var e := Ent.new()
	e.id = next_id
	next_id += 1
	e.kind = kind
	e.type = type
	e.owner = owner
	e.pos = pos
	ents[e.id] = e
	return e


## Quantite de depart d'une ressource (selon le reglage de la partie).
func node_max(type: String) -> int:
	return int(round(float(RtsData.node(type).get("amount", 0)) * res_mult))


func _spawn_node(type: String, pos: Vector2) -> Ent:
	var d := RtsData.node(type)
	if d.is_empty():
		return null
	var e := _new_ent("node", type, -1, pos)
	e.amount = node_max(type)
	var c := _tile_of(pos)
	if _in(c) and occ[_ti(c)] == 0:
		occ[_ti(c)] = e.id
	return e


func _spawn_unit(owner: int, type: String, pos: Vector2) -> Ent:
	var d := RtsData.unit(type)
	var e := _new_ent("unit", type, owner, pos)
	e.hp = float(d["hp"])
	e.stance = "passive" if d["family"] == "villageois" or (d["weapons"] as Array).is_empty() else "defensive"
	e.home = pos
	e.task = {"k": "idle"}
	e.cool = []
	for w in d["weapons"]:
		e.cool.append(0.0)
	if owner >= 0:
		vm.on_new_entity(e)
	return e


## Pose un batiment (deja construit si done) ; tc = case en haut a gauche.
func _place_building(owner: int, type: String, tc: Vector2i, done: bool) -> Ent:
	var d := RtsData.building(type)
	var sz := int(d["size"])
	var pos := (Vector2(tc) + Vector2(sz, sz) / 2.0) * tile
	var e := _new_ent("building", type, owner, pos)
	e.built = 1.0 if done else 0.0
	e.hp = float(_bstat(e, "hp")) if done else 1.0
	e.cool = []
	for w in _weapons_def(e):
		e.cool.append(0.0)
	for y in sz:
		for x in sz:
			var c := tc + Vector2i(x, y)
			if _in(c):
				occ[_ti(c)] = e.id
	if done and owner >= 0:
		vm.on_new_entity(e)
	return e


# ============================================================ grille

func _ti(c: Vector2i) -> int:
	return c.y * n + c.x


func _in(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < n and c.y < n


func _tile_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / tile), 0, n - 1), clampi(int(p.y / tile), 0, n - 1))


func _center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * tile


func world_size() -> float:
	return n * tile


## Cases occupees par un batiment.
func _footprint(e: Ent) -> Array:
	var out: Array = []
	if e.kind != "building":
		out.append(_tile_of(e.pos))
		return out
	var sz := int(RtsData.building(e.type)["size"])
	var tc := Vector2i(roundi(e.pos.x / tile - sz / 2.0), roundi(e.pos.y / tile - sz / 2.0))
	for y in sz:
		for x in sz:
			out.append(tc + Vector2i(x, y))
	return out


## Une unite de ce domaine peut-elle passer sur cette case ?
func passable(c: Vector2i, domain: String) -> bool:
	if not _in(c):
		return false
	if domain == "air":
		return true
	var t := terr[_ti(c)]
	var o := occ[_ti(c)]
	if domain == "mer":
		return t == 1 and o == 0
	if t != 0:
		return false
	if o == 0:
		return true
	var b: Ent = ents.get(o)
	if b == null or b.kind != "building":
		return false
	var d := RtsData.building(b.type)
	if d.has("gate"):
		return b.gate_open and b.built >= 1.0
	if d.has("farm"):
		return true   # une ferme est un champ : on marche dessus
	# on peut marcher sur les cases du rectangle ou le dessin est vide
	var sz := int(d["size"])
	if sz <= 1:
		return false
	var tc := Vector2i(roundi(b.pos.x / tile - sz / 2.0), roundi(b.pos.y / tile - sz / 2.0))
	var lx := c.x - tc.x
	var ly := c.y - tc.y
	if lx < 0 or ly < 0 or lx >= sz or ly >= sz:
		return false
	return RtsArt.solid_mask(b.type, sz)[ly * sz + lx] == 0


# ============================================================ chemins (A*)

func find_path(from: Vector2, to: Vector2, domain: String, goal_tiles: Array = []) -> Array:
	if domain == "air":
		return [to]
	var s := _tile_of(from)
	var goals := {}
	if goal_tiles.is_empty():
		var g := _tile_of(to)
		if not passable(g, domain):
			g = _nearest_free(g, domain, 8)
			if g.x < 0:
				return []
		goals[_ti(g)] = true
	else:
		for g in goal_tiles:
			if passable(g, domain):
				goals[_ti(g)] = true
	if goals.is_empty():
		return []
	if goals.has(_ti(s)):
		return [to] if goal_tiles.is_empty() else []
	if not passable(s, domain):
		var s2 := _nearest_free(s, domain, 3)
		if s2.x >= 0:
			s = s2
	var target := _tile_of(to)
	var open: Array = [[0.0, _ti(s)]]
	var came := {_ti(s): -1}
	var cost := {_ti(s): 0.0}
	var found := -1
	var expanded := 0
	while not open.is_empty() and expanded < 9000:
		var cur: int = _heap_pop(open)[1]
		expanded += 1
		if goals.has(cur):
			found = cur
			break
		var cx := cur % n
		var cy := cur / n
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nc := Vector2i(cx + d.x, cy + d.y)
			if not passable(nc, domain) and not goals.has(_ti(nc)):
				continue
			if d.x != 0 and d.y != 0 and (not passable(Vector2i(cx + d.x, cy), domain) or not passable(Vector2i(cx, cy + d.y), domain)):
				continue
			var ni := _ti(nc)
			var nc_cost: float = cost[cur] + (1.414 if d.x != 0 and d.y != 0 else 1.0)
			if not cost.has(ni) or nc_cost < cost[ni]:
				cost[ni] = nc_cost
				came[ni] = cur
				_heap_push(open, [nc_cost + Vector2(nc).distance_to(Vector2(target)), ni])
	if found < 0:
		return []
	var out: Array = []
	var c := found
	while c != -1 and c != _ti(s):
		out.push_front(_center(Vector2i(c % n, c / n)))
		c = came[c]
	if goal_tiles.is_empty() and not out.is_empty():
		out[out.size() - 1] = to if passable(_tile_of(to), domain) else out.back()
	return _smooth(from, out, domain)


## Enleve les points inutiles (ligne droite libre).
func _smooth(from: Vector2, pts: Array, domain: String) -> Array:
	if pts.size() < 3:
		return pts
	var out: Array = []
	var a := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _line_free(a, pts[j], domain):
			j -= 1
		out.append(pts[j])
		a = pts[j]
		i = j + 1
	return out


func _line_free(a: Vector2, b: Vector2, domain: String) -> bool:
	# on teste un couloir (centre + deux bords) pour ne pas couper les coins
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x) * tile * 0.35
	var steps := int(a.distance_to(b) / (tile * 0.2)) + 1
	for k in range(1, steps + 1):
		var p := a.lerp(b, float(k) / steps)
		for o in [Vector2.ZERO, side, -side]:
			if not passable(_tile_of(p + o), domain):
				return false
	return true


func _nearest_free(c: Vector2i, domain: String, radius: int) -> Vector2i:
	for r in range(1, radius + 1):
		var best := Vector2i(-1, -1)
		var bd := INF
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if absi(x) != r and absi(y) != r:
					continue
				var t := c + Vector2i(x, y)
				if passable(t, domain):
					var d := Vector2(x, y).length()
					if d < bd:
						bd = d
						best = t
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if h[p][0] <= h[i][0]:
			break
		var t = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < h.size() and h[l][0] < h[m][0]:
				m = l
			if r < h.size() and h[r][0] < h[m][0]:
				m = r
			if m == i:
				break
			var t = h[m]
			h[m] = h[i]
			h[i] = t
			i = m
	return top


## Cases libres autour d'une entite (pour s'en approcher).
func _around(e: Ent, domain: String) -> Array:
	var out: Array = []
	var fp := _footprint(e)
	var inside := {}
	for c in fp:
		inside[_ti(c)] = true
	for c in fp:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1),
				Vector2i(1, -1), Vector2i(-1, 1)]:
			var t: Vector2i = c + d
			if _in(t) and not inside.has(_ti(t)) and passable(t, domain):
				out.append(t)
	return out


# ============================================================ statistiques

func pl(pid: int) -> Dictionary:
	return players[pid] if pid >= 0 and pid < players.size() else {}


func team_of(pid: int) -> int:
	return int(players[pid]["team"]) if pid >= 0 and pid < players.size() else -1


func enemies(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b and team_of(a) != team_of(b)


func has_tech(pid: int, t: String) -> bool:
	return pid >= 0 and pl(pid)["techs"].has(t)


## Recherches en cours ou en attente de ce joueur.
## Cout et duree d'un element de la file de recherches ("__niveau" = amelioration du batiment).
func _rq_cost(b: Ent, id: String) -> Dictionary:
	if id == "__niveau":
		var lv: Array = RtsData.building(b.type).get("levels", [])
		return lv[b.level + 1]["cost"] if b.level + 1 < lv.size() else {}
	return RtsData.tech(id).get("cost", {})


func _rq_start(b: Ent, id: String) -> void:
	var t := 10.0 if id == "__niveau" else float(RtsData.tech(id).get("time", 30))
	b.research = {"id": id, "t": t, "total": t}


func planned_techs(pid: int) -> Array:
	var out: Array = []
	for e in ents.values():
		if e.owner == pid and e.kind == "building":
			if not e.research.is_empty() and str(e.research["id"]) != "__niveau":
				out.append(str(e.research["id"]))
			for t in e.rqueue:
				if str(t) != "__niveau":
					out.append(str(t))
	return out


func _def(e: Ent) -> Dictionary:
	return RtsData.def_of(e.type)


func _level_def(e: Ent) -> Dictionary:
	var d := RtsData.building(e.type)
	if d.has("levels"):
		var lv: Array = d["levels"]
		return lv[clampi(e.level, 0, lv.size() - 1)]
	return d


func _bstat(e: Ent, stat: String) -> Variant:
	var ld := _level_def(e)
	return ld.get(stat, RtsData.building(e.type).get(stat, 0))


## Caracteristique d'une unite avec les ameliorations du joueur (globales et retroactives).
func stat(e: Ent, s: String) -> float:
	if e.kind == "building":
		return float(_bstat(e, s))
	if e.sc_ver != _stat_ver:
		e.sc.clear()
		e.sc_ver = _stat_ver
	var cached: Variant = e.sc.get(s)
	if cached != null:
		return cached
	var d := _def(e)
	var v := float(d.get(s, 0.0))
	var mul := 1.0
	var add := 0.0
	if e.owner >= 0:
		var tags: Array = d.get("tags", [])
		for t in pl(e.owner)["techs"]:
			for ef in RtsData.tech(t).get("effects", []):
				if ef.has("tag") and tags.has(ef["tag"]) and ef.get("stat", "") == s:
					mul *= float(ef.get("mul", 1.0))
					add += float(ef.get("add", 0.0))
	v = v * mul + add
	e.sc[s] = v
	return v


func max_hp(e: Ent) -> float:
	if e.kind == "building":
		return float(_bstat(e, "hp"))
	if e.kind == "node":
		return float(node_max(e.type))
	return stat(e, "hp")


func _weapons_def(e: Ent) -> Array:
	if e.kind == "building":
		return _bstat(e, "weapons") if _bstat(e, "weapons") is Array else []
	return _def(e).get("weapons", [])


## Armes avec les ameliorations (degats, tete chercheuse, triple tir).
func weapons(e: Ent) -> Array:
	var out: Array = []
	var tags: Array = _def(e).get("tags", []) if e.kind == "unit" else []
	for w in _weapons_def(e):
		var ww: Dictionary = (w as Dictionary).duplicate()
		if e.owner >= 0:
			for t in pl(e.owner)["techs"]:
				for ef in RtsData.tech(t).get("effects", []):
					var hit: bool = (ef.has("proj") and ef["proj"] == ww["proj"]) or (ef.has("tag") and tags.has(ef["tag"]))
					if not hit:
						continue
					if ef.get("stat", "") == "dmg":
						ww["dmg"] = float(ww["dmg"]) + float(ef.get("add", 0.0))
					if ef.has("flag"):
						ww[ef["flag"]] = true
		out.append(ww)
	return out


func domain_of(e: Ent) -> String:
	if e.kind == "unit":
		return str(_def(e)["domain"])
	return "terre"


func vision(e: Ent) -> float:
	if e.kind == "building":
		return float(RtsData.building(e.type).get("vision", 120)) if e.built >= 1.0 else 60.0
	return stat(e, "vision")


func radius(e: Ent) -> float:
	match e.kind:
		"building": return float(RtsData.building(e.type)["size"]) * tile / 2.0
		"node": return float(RtsData.node(e.type)["radius"])
	match domain_of(e):
		"air": return 12.0
		"mer": return 14.0
	return 9.0 if e.type == "villageois" else 11.0


# ============================================================ population

func pop_cap(pid: int) -> int:
	var c := 0
	for e in ents.values():
		if e.owner == pid and e.kind == "building" and e.built >= 1.0:
			c += int(RtsData.building(e.type).get("pop", 0))
	return mini(c, int(settings.get("pop_max", 200)))


func pop_used(pid: int) -> int:
	var u := 0
	for e in ents.values():
		if e.owner != pid:
			continue
		if e.kind == "unit":
			u += int(RtsData.unit(e.type)["pop"])
		elif e.kind == "building":
			for q in e.queue:
				u += int(q["pop"])   # places reservees des la mise en file
	return u


# ============================================================ boucle

func step() -> void:
	if ended or paused:
		return
	time += DT
	tick += 1
	_paths_left = PATHS_PER_TICK
	_build_buckets()
	vm.apply_pending()
	vm.run_tick()
	for e in ents.values():
		if not ents.has(e.id):
			continue
		match e.kind:
			"unit":
				if e.inside == 0:
					_tick_unit_pose(e)
			"building":
				_tick_building(e)
		if e.say_t > 0.0:
			e.say_t -= DT
			if e.say_t <= 0.0:
				e.say = ""
	_tick_projs()
	if tick % FOG_EVERY == 0:
		_update_fog(false)
		_check_sightings()
	if tick % 20 == 0:
		_check_zones()
		_check_low_stock()
		_check_victory()


func _build_buckets() -> void:
	_buckets.clear()
	for e in ents.values():
		if e.kind == "node" or e.inside != 0:
			continue
		var k := Vector2i(int(e.pos.x / 128.0), int(e.pos.y / 128.0))
		if not _buckets.has(k):
			_buckets[k] = []
		_buckets[k].append(e.id)


## Entites (unites et batiments) a moins de r du point p.
func near(p: Vector2, r: float) -> Array:
	var out: Array = []
	var a := Vector2i(int((p.x - r) / 128.0), int((p.y - r) / 128.0))
	var b := Vector2i(int((p.x + r) / 128.0), int((p.y + r) / 128.0))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var bk: Variant = _buckets.get(Vector2i(x, y))
			if bk == null:
				continue
			for id in bk:
				var e: Ent = ents.get(id)
				if e != null and e.pos.distance_to(p) <= r + radius(e):
					out.append(e)
	return out


# ============================================================ unites

func set_task(u: Ent, task: Dictionary) -> int:
	if u.task.get("k", "") == "gather" and u.task.has("farm"):
		var f: Ent = ents.get(int(u.task["farm"]))
		if f != null and f.farmer == u.id:
			f.farmer = 0
	u.task_seq += 1
	u.task = task
	u.path = []
	u.path_i = 0
	if task.get("k", "") == "idle":
		u.home = u.pos
		u.idle_since = time
	return u.task_seq


## L'unite fait-elle cette tache ? (choix "tk" des blocs)
func task_is(u: Ent, tk: String) -> bool:
	var k := str(u.task.get("k", "idle"))
	if tk.begins_with("recolte_"):
		return k == "gather" and str(u.task.get("res", "")) == tk.substr(8)
	match tk:
		"inactif": return idle_long(u)
		"deplace": return k == "move" or k == "formation"
		"depose": return k == "deposit"
		"construit": return k == "build"
		"repare": return k == "repair"
		"attaque": return k == "attack" or k == "attack_pos"
		"patrouille": return k == "patrol"
		"suit": return k == "follow"
		"protege": return k == "guard"
		"defend": return k == "defend"
		"explore": return k == "explore"
		"retraite": return k == "retreat"
		"abri": return k == "garrison"
		"debarque": return k == "unload"
	return false


## Inactive depuis au moins IDLE_DELAY secondes (evite de la reprendre entre deux missions).
const IDLE_DELAY := 2.0


func idle_long(u: Ent) -> bool:
	return str(u.task.get("k", "")) == "idle" and time - u.idle_since >= IDLE_DELAY


func _end_task(u: Ent, ok: bool, msg: String = "") -> void:
	u.task_end = {"seq": u.task_seq, "ok": ok, "msg": msg}
	if not ok and msg != "":
		tell(u, msg, "warn")
		vm.fire(u, "ev_failed", {})
	var was_manual := u.manual
	set_task(u, {"k": "idle"})
	u.task_end["seq"] = u.task_seq - 1
	if was_manual:
		u.manual = false
		vm.fire(u, "ev_manual", {})


## Avance le long du chemin vers dest (recalcule si besoin). Renvoie true une fois arrive.
func _move_to(u: Ent, dest: Vector2, goal_tiles: Array = [], arrive := 6.0) -> bool:
	if u.pos.distance_to(dest) <= arrive and goal_tiles.is_empty():
		return true
	if u.path.is_empty() or u.task.get("_dest", Vector2.INF) != dest:
		if _paths_left <= 0:
			return false
		_paths_left -= 1
		u.task["_dest"] = dest
		u.path = find_path(u.pos, dest, domain_of(u), goal_tiles)
		u.path_i = 0
		if u.path.is_empty():
			if not goal_tiles.is_empty():
				for g in goal_tiles:
					if _tile_of(u.pos) == g:
						return true
			u.task["_fail"] = int(u.task.get("_fail", 0)) + 1
			return false
	var spd := stat(u, "speed") * DT
	while u.path_i < u.path.size():
		var wp: Vector2 = u.path[u.path_i]
		var d := u.pos.distance_to(wp)
		if d <= spd:
			u.pos = wp
			u.path_i += 1
			spd -= d
			continue
		var nxt := u.pos + (wp - u.pos) / d * spd
		if not passable(_tile_of(nxt), domain_of(u)) and passable(_tile_of(u.pos), domain_of(u)):
			# coin ou construction : on revient au centre de la case puis on recalcule
			var cc := _center(_tile_of(u.pos))
			if u.pos.distance_to(cc) > 1.0:
				u.pos = u.pos.move_toward(cc, spd)
			else:
				u.path = []
			return false
		u.pos = nxt
		return false
	u.path = []
	if goal_tiles.is_empty():
		return u.pos.distance_to(dest) <= arrive + 2.0
	return true


func _move_near(u: Ent, t: Ent) -> bool:
	if _touch(u, t):
		return true
	if domain_of(u) == "air":
		return _move_to(u, t.pos, [], radius(t) + 4.0)
	if not u.path.is_empty() and u.task.get("_dest", Vector2.INF) == t.pos and t.kind != "unit":
		_move_to(u, t.pos, [])   # chemin deja calcule : on avance
		return _touch(u, t)
	var around := _around(t, domain_of(u))
	if around.is_empty():
		u.task["_fail"] = 99
		return false
	if t.kind == "unit" and u.task.get("_tpos", Vector2.INF).distance_to(t.pos) > tile:
		u.path = []
		u.task["_tpos"] = t.pos
	_move_to(u, t.pos, around)
	return _touch(u, t)


func _touch(u: Ent, t: Ent) -> bool:
	if t.kind == "unit":
		return u.pos.distance_to(t.pos) <= radius(u) + radius(t) + NEAR
	# batiment ou ressource : sur une case voisine (diagonales comprises)
	var uc := _tile_of(u.pos)
	for c in _footprint(t):
		if absi(c.x - uc.x) <= 1 and absi(c.y - uc.y) <= 1:
			return u.pos.distance_to(_center(uc)) <= tile * 0.6 or domain_of(u) == "air"
	return false


func _tick_unit_pose(u: Ent) -> void:
	var before := u.pos
	var previous := u.pose
	u.pose = Pose.IDLE
	_tick_unit(u)
	var displacement := u.pos - before
	if displacement.length_squared() > 0.0001:
		u.pose = Pose.WALK
		_face(u, displacement)
	elif time - u.attack_since < ATTACK_POSE_TIME:
		u.pose = Pose.ATTACK
	if u.pose != previous:
		u.pose_since = time


func _face(u: Ent, direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		u.facing = Facing.EAST if direction.x > 0 else Facing.WEST
	elif not is_zero_approx(direction.y):
		u.facing = Facing.SOUTH if direction.y > 0 else Facing.NORTH


func _tick_unit(u: Ent) -> void:
	for i in u.cool.size():
		u.cool[i] = maxf(0.0, float(u.cool[i]) - DT)
	var k := str(u.task.get("k", "idle"))
	if int(u.task.get("_fail", 0)) > 30:
		_end_task(u, false, "La destination est inaccessible.")
		return
	match k:
		"idle": _auto_fight(u, false)
		"move":
			if _move_to(u, u.task["p"]):
				_end_task(u, true)
		"formation":
			if _move_to(u, u.task["p"]):
				_end_task(u, true)
		"follow", "guard":
			var t: Ent = ents.get(int(u.task["id"]))
			if t == null or not _visible_ent(u.owner, t):
				_end_task(u, k == "follow", "" if k == "follow" else "Je ne vois plus qui je protège.")
				return
			if k == "guard" and _auto_fight(u, true, t.pos, 220.0):
				return
			if u.pos.distance_to(t.pos) > 60.0:
				_move_to(u, t.pos, [], 50.0)
			else:
				u.path = []
		"patrol":
			if _auto_fight(u, true):
				return
			var tgt: Vector2 = u.task["b"] if int(u.task.get("leg", 0)) == 0 else u.task["a"]
			if _move_to(u, tgt):
				u.task["leg"] = 1 - int(u.task.get("leg", 0))
				u.path = []
		"attack_pos":
			if _auto_fight(u, true):
				return
			if _move_to(u, u.task["p"]):
				_end_task(u, true)
		"defend":
			var c: Vector2 = u.task["p"]
			if _auto_fight(u, true, c, float(u.task["r"])):
				return
			if u.pos.distance_to(c) > float(u.task["r"]) * 0.5:
				_move_to(u, c, [], 20.0)
		"explore": _tick_explore(u)
		"attack": _tick_attack(u)
		"gather": _tick_gather(u)
		"deposit": _tick_deposit(u)
		"build", "repair": _tick_build(u)
		"garrison": _tick_garrison(u)
		"unload": _tick_unload(u)
		"retreat":
			var th: Ent = _nearest_own(u, func(b: Ent) -> bool:
				return b.kind == "building" and b.built >= 1.0 and int(RtsData.building(b.type).get("garrison", 0)) > b.cargo.size())
			if th == null:
				_end_task(u, false, "Je n'ai nulle part où me réfugier.")
				return
			if _move_near(u, th):
				_enter(u, th)
				_end_task(u, true)


## Comportement naturel : se defendre, tirer sur les ennemis a portee.
## chase : poursuivre ; center/r : rester pres de ce point. Renvoie true si l'unite combat.
func _auto_fight(u: Ent, chase: bool, center := Vector2.INF, r := 0.0) -> bool:
	if weapons(u).is_empty() or u.stance == "passive" and not chase:
		return false
	var look := vision(u)
	var recent := time - u.attacked_t < 4.0
	var target: Ent = null
	if u.stance == "agressive" or chase:
		target = _nearest_enemy_of(u, look)
	elif u.stance == "defensive" or u.stance == "tenir":
		target = _nearest_enemy_of(u, _max_range(u) + radius(u) + 10.0)
		if target == null and recent and u.stance == "defensive":
			var a: Ent = ents.get(u.attacked_by)
			if a != null and _visible_ent(u.owner, a):
				target = a
	if target == null:
		if u.task.get("k", "") == "idle" and u.stance == "defensive" and u.pos.distance_to(u.home) > 8.0:
			_move_to(u, u.home)
		return false
	if center != Vector2.INF and target.pos.distance_to(center) > r + 150.0:
		return false
	if u.stance == "defensive" and u.task.get("k", "") == "idle" and u.pos.distance_to(u.home) > 320.0:
		_move_to(u, u.home)   # trop loin de son poste : il revient
		return false
	_engage(u, target, u.stance != "tenir")
	return true


func _max_range(u: Ent) -> float:
	var m := 0.0
	for w in weapons(u):
		m = maxf(m, float(w["range"]))
	return m


## Tire (ou frappe) sur la cible ; s'en approche si besoin.
func _engage(u: Ent, t: Ent, can_move: bool) -> void:
	var ws := weapons(u)
	var dist := u.pos.distance_to(t.pos) - radius(t) - radius(u)
	var in_range := false
	for i in ws.size():
		var w: Dictionary = ws[i]
		if not _can_hit(w, t):
			continue
		var rng := float(w["range"]) + (NEAR if float(w["range"]) <= 0.0 else 0.0)
		if dist <= rng:
			in_range = true
			if float(u.cool[i]) <= 0.0:
				u.cool[i] = float(w["rate"])
				_fire(u, w, t)
	if not in_range and can_move:
		_move_to(u, t.pos, [], maxf(_max_range(u) * 0.8, radius(t) + radius(u)))
	elif in_range:
		u.path = []


func _can_hit(w: Dictionary, t: Ent) -> bool:
	return (w["targets"] as Array).has(domain_of(t))


func _tick_attack(u: Ent) -> void:
	var t: Ent = ents.get(int(u.task["id"]))
	if t == null or t.kind == "node":
		_end_task(u, true)
		return
	if not _visible_ent(u.owner, t):
		_end_task(u, false, "Je ne vois plus ma cible.")
		return
	var ok := false
	for w in weapons(u):
		if _can_hit(w, t):
			ok = true
	if not ok:
		_end_task(u, false, "Je ne peux pas attaquer cette cible.")
		return
	_engage(u, t, true)


func _tick_explore(u: Ent) -> void:
	if not u.task.has("p") or _move_to(u, u.task["p"]) or int(u.task.get("_fail", 0)) > 3:
		var exp: PackedByteArray = pl(u.owner)["fog_exp"]
		var best := Vector2.INF
		var bd := INF
		for k in 60:
			var c := Vector2i(randi() % n, randi() % n)
			if exp[_ti(c)] == 0 and passable(c, domain_of(u)):
				var d := _center(c).distance_to(u.pos)
				if d < bd:
					bd = d
					best = _center(c)
		if best == Vector2.INF:
			_end_task(u, true)
			tell(u, "J'ai fini d'explorer.", "ok")
			return
		u.task["p"] = best
		u.task["_fail"] = 0
		u.path = []


# ---------------------------------------------------------------- recolte

func _carry_max(u: Ent) -> int:
	return int(stat(u, "carry"))


## Le meilleur endroit pour recolter res (ressource connue, ferme libre...).
func _find_source(u: Ent, res: String, from: Vector2) -> Ent:
	var best: Ent = null
	var bd := INF
	var exp: PackedByteArray = pl(u.owner)["fog_exp"]
	var dom := domain_of(u)
	for e in ents.values():
		var ok := false
		if e.kind == "node" and e.amount > 0 and str(RtsData.node(e.type)["res"]) == res \
				and str(RtsData.node(e.type)["domain"]) == dom and exp[_ti(_tile_of(e.pos))] == 1:
			ok = true
		elif res == "nourriture" and dom == "terre" and e.kind == "building" and e.owner == u.owner \
				and RtsData.building(e.type).has("farm") and e.built >= 1.0 and (e.farmer == 0 or e.farmer == u.id):
			ok = true
		if ok:
			var d: float = e.pos.distance_to(from)
			if d < bd:
				bd = d
				best = e
	return best


func _find_drop(u: Ent, res: String) -> Ent:
	var dom := domain_of(u)
	return _nearest_own(u, func(b: Ent) -> bool:
		if b.kind != "building" or b.built < 1.0 or not (RtsData.building(b.type).get("drop", []) as Array).has(res):
			return false
		return dom != "mer" or RtsData.building(b.type).has("shore"))


func _nearest_own(u: Ent, f: Callable) -> Ent:
	var best: Ent = null
	var bd := INF
	for e in ents.values():
		if e.owner == u.owner and f.call(e):
			var d: float = e.pos.distance_to(u.pos)
			if d < bd:
				bd = d
				best = e
	return best


func _tick_gather(u: Ent) -> void:
	var res := str(u.task["res"])
	var cap := _carry_max(u)
	if u.carry_res != "" and u.carry_res != res and u.carry >= 1.0:
		u.task["phase"] = "drop"
	if str(u.task.get("phase", "go")) == "drop":
		var dp: Ent = ents.get(int(u.task.get("dp", 0)))
		if dp == null or dp.owner != u.owner:
			dp = _find_drop(u, u.carry_res)
			u.task["dp"] = dp.id if dp != null else 0
		if dp == null:
			_end_task(u, false, "Il n'y a pas de bâtiment pour déposer.")
			return
		if _move_near(u, dp):
			_deposit(u)
			u.task["phase"] = "go"
			u.task["dp"] = 0
			u.path = []
		return
	var src: Ent = ents.get(int(u.task.get("node", 0)))
	if src == null or (src.kind == "node" and src.amount <= 0) or (src.kind == "building" and src.farmer != 0 and src.farmer != u.id):
		if src != null and src.kind == "node" and int(u.task.get("node", 0)) != 0:
			vm.fire(u, "ev_depleted", {})
		src = _find_source(u, res, u.pos)
		if src == null:
			if u.carry >= 1.0:
				u.task["phase"] = "drop"
				return
			_end_task(u, false, "Je ne trouve plus de %s." % RtsData.res_label(res))
			return
		u.task["node"] = src.id
		u.path = []
	if src.kind == "building":
		src.farmer = u.id
		u.task["farm"] = src.id
		if not _move_to(u, src.pos, [], 6.0):   # le paysan travaille sur sa ferme
			return
	elif not _move_near(u, src):
		return
	if u.type == "villageois":
		match res:
			"bois": u.pose = Pose.CHOP
			"nourriture": u.pose = Pose.FORAGE
			"pierre", "metal": u.pose = Pose.MINE
		_face(u, src.pos - u.pos)
	if u.carry_res != res:
		u.carry_res = res
		u.carry = 0.0
	var rate := float(rules.get("gather_rate", 0.8)) * stat(u, "gather")
	if src.kind == "building":
		rate = float(rules.get("farm_rate", 0.6)) * stat(u, "gather")
	var before := int(u.carry)
	u.carry = minf(float(cap), u.carry + rate * DT)
	if src.kind == "node":
		src.amount -= int(u.carry) - before
		if src.amount <= 0:
			_remove(src)
	if u.carry >= cap:
		vm.fire(u, "ev_full", {})
		u.task["phase"] = "drop"
		u.path = []


func _deposit(u: Ent) -> void:
	if u.carry_res != "" and u.carry >= 1.0:
		var st: Dictionary = pl(u.owner)["stock"]
		st[u.carry_res] = int(st.get(u.carry_res, 0)) + int(u.carry)
		pl(u.owner)["score"] = int(pl(u.owner)["score"]) + int(u.carry)
	u.carry = 0.0
	u.carry_res = ""


func _tick_deposit(u: Ent) -> void:
	if u.carry < 1.0:
		_end_task(u, true)
		return
	var dp := _find_drop(u, u.carry_res)
	if dp == null:
		_end_task(u, false, "Il n'y a pas de bâtiment pour déposer.")
		return
	if _move_near(u, dp):
		_deposit(u)
		_end_task(u, true)


# ---------------------------------------------------------------- construction

func _tick_build(u: Ent) -> void:
	var b: Ent = ents.get(int(u.task["id"]))
	var repair: bool = u.task["k"] == "repair"
	if b == null or (not repair and b.built >= 1.0) or (repair and b.hp >= max_hp(b)):
		if not repair:   # mur : on continue avec le morceau suivant
			var nxt := _nearest_own(u, func(e: Ent) -> bool:
				return e.kind == "building" and e.built < 1.0 and e.pos.distance_to(u.pos) < 200.0)
			if nxt != null:
				u.task["id"] = nxt.id
				u.path = []
				return
		_end_task(u, true)
		return
	if not _move_near(u, b):
		return
	u.pose = Pose.BUILD
	_face(u, b.pos - u.pos)
	if repair:
		b.hp = minf(max_hp(b), b.hp + 15.0 * stat(u, "build") * DT)
		return
	var t := float(RtsData.building(b.type).get("time", 20))
	var before := b.built
	b.built = minf(1.0, b.built + stat(u, "build") * DT / maxf(1.0, t))
	b.hp = minf(max_hp(b), b.hp + (b.built - before) * max_hp(b))
	if b.built >= 1.0:
		b.hp = max_hp(b)
		_on_built(b)


func _on_built(b: Ent) -> void:
	tell(b, "Construction terminée !", "ok")
	b.cool = []
	for w in _weapons_def(b):
		b.cool.append(0.0)
	vm.on_new_entity(b)
	vm.fire_player(b.owner, "ev_built", {"id": b.id})
	_stat_ver += 1


func _tick_garrison(u: Ent) -> void:
	var b: Ent = ents.get(int(u.task["id"]))
	if b == null or b.owner != u.owner:
		_end_task(u, false, "Je ne peux pas entrer.")
		return
	var cap := int(RtsData.building(b.type).get("garrison", 0)) if b.kind == "building" \
		else int(_def(b).get("capacity", 0))
	if b.cargo.size() >= cap:
		_end_task(u, false, "Il n'y a plus de place.")
		return
	if b.kind == "unit":   # bateau : on va au bord
		if u.pos.distance_to(b.pos) <= tile * 2.2:
			_enter(u, b)
			_end_task(u, true)
			return
		var shore: Array = []
		var bc := _tile_of(b.pos)
		for y in range(-2, 3):
			for x in range(-2, 3):
				var c := bc + Vector2i(x, y)
				if passable(c, "terre"):
					shore.append(c)
		if shore.is_empty():
			_end_task(u, false, "Le bateau doit s'approcher du bord.")
			return
		_move_to(u, b.pos, shore)
		return
	if _move_near(u, b):
		_enter(u, b)
		_end_task(u, true)


func _enter(u: Ent, b: Ent) -> void:
	u.inside = b.id
	u.path = []
	b.cargo.append(u.id)


func _exit_all(b: Ent, at: Vector2) -> void:
	var i := 0
	for id in b.cargo:
		var u: Ent = ents.get(id)
		if u == null:
			continue
		u.inside = 0
		var c := _nearest_free(_tile_of(at), "terre", 6)
		u.pos = (_center(c) + Vector2((i % 3) - 1, (i / 3 % 3) - 1) * 9.0) if c.x >= 0 else at
		i += 1
		u.home = u.pos
		set_task(u, {"k": "idle"})
	b.cargo.clear()


func _tick_unload(u: Ent) -> void:
	var p: Vector2 = u.task["p"]
	var land := _nearest_free(_tile_of(p), "terre", 3)
	if u.cargo.is_empty():
		_end_task(u, true)
		return
	var near_land := false
	var c := _tile_of(u.pos)
	for y in range(-1, 2):
		for x in range(-1, 2):
			if passable(c + Vector2i(x, y), "terre"):
				near_land = true
	if near_land and (land.x < 0 or u.pos.distance_to(_center(land)) < tile * 3.0 or _move_to(u, p, [], tile)):
		_exit_all(u, u.pos)
		_end_task(u, true)
		return
	_move_to(u, p, [], tile * 1.5)


# ============================================================ batiments

func _tick_building(b: Ent) -> void:
	if b.built < 1.0:
		return
	for i in b.cool.size():
		b.cool[i] = maxf(0.0, float(b.cool[i]) - DT)
	# tours, hotel de ville avec des villageois a l'interieur : tir automatique
	var ws := weapons(b)
	if not ws.is_empty() and (b.type != "hotel_de_ville" or not b.cargo.is_empty()):
		var best_r := 0.0
		for w in ws:
			best_r = maxf(best_r, float(w["range"]))
		var t := _nearest_enemy_of(b, best_r + 10.0)
		if t != null:
			for i in ws.size():
				var w: Dictionary = ws[i]
				if _can_hit(w, t) and float(b.cool[i]) <= 0.0 and b.pos.distance_to(t.pos) - radius(t) <= float(w["range"]):
					b.cool[i] = float(w["rate"])
					var shots := 1 + (b.cargo.size() / 3 if b.type == "hotel_de_ville" else 0)
					for k in shots:
						_fire(b, w, t)
	# production
	if not b.queue.is_empty():
		var q: Dictionary = b.queue[0]
		q["t"] = float(q["t"]) - DT
		if float(q["t"]) <= 0.0:
			b.queue.pop_front()
			_produce_done(b, str(q["u"]))
	# recherche / amelioration
	if not b.research.is_empty():
		b.research["t"] = float(b.research["t"]) - DT
		if float(b.research["t"]) <= 0.0:
			var tid := str(b.research["id"])
			b.research = {}
			if not b.rqueue.is_empty():   # recherche suivante de la file
				_rq_start(b, str(b.rqueue.pop_front()))
			if tid == "__niveau":
				b.level += 1
				var hp_before := b.hp
				b.hp = minf(max_hp(b), hp_before + max_hp(b) * 0.5)
				b.cool = []
				for w in _weapons_def(b):
					b.cool.append(0.0)
				tell(b, "Amélioration terminée : %s !" % str(_level_def(b)["label"]), "ok")
			else:
				pl(b.owner)["techs"][tid] = true
				_stat_ver += 1
				tell(b, "Recherche terminée : %s !" % RtsData.label(tid), "ok")
				vm.fire(b, "ev_research", {"tc": tid})
				vm.fire_player(b.owner, "ev_research", {"tc": tid}, b.id)


func _produce_done(b: Ent, ut: String) -> void:
	var dom := str(RtsData.unit(ut)["domain"])
	var c := _nearest_free(_tile_of(b.pos), dom, int(RtsData.building(b.type)["size"]) + 4)
	var pos := _center(c) if c.x >= 0 else b.pos
	var u := _spawn_unit(b.owner, ut, pos)
	var rn: Ent = ents.get(b.rally_node)
	if rn != null and int(RtsData.unit(ut).get("carry", 0)) > 0:
		var res := "nourriture" if rn.kind == "building" else str(RtsData.node(rn.type)["res"])
		set_task(u, {"k": "gather", "res": res, "node": rn.id, "phase": "go"})
	elif b.rally != Vector2.INF:
		set_task(u, {"k": "move", "p": b.rally})
	vm.fire(b, "ev_produced", {"id": u.id})
	vm.fire_player(b.owner, "ev_produced", {"id": u.id}, b.id)


# ============================================================ combat

func _fire(s: Ent, w: Dictionary, t: Ent) -> void:
	if s.kind == "unit":
		s.attack_since = time
		_face(s, t.pos - s.pos)
	var proj := str(w["proj"])
	if proj == "":
		_damage(t, float(w["dmg"]), s, true)
		return
	var count := 3 if w.get("triple", false) else 1
	for k in count:
		var spread := Vector2(0, (k - (count - 1) / 2.0) * 10.0)
		projs.append({"p": s.pos + spread, "t": t.id, "tp": t.pos, "proj": proj, "dmg": float(w["dmg"]),
			"owner": s.owner, "src": s.id, "spd": float(rules["projectiles"].get(proj, {}).get("speed", 400)),
			"homing": proj == "missile" and (w.get("homing", false) or w.get("triple", false)),
			"splash": float(w.get("splash", 0)), "targets": w["targets"]})


func _tick_projs() -> void:
	var keep: Array = []
	for pr in projs:
		var t: Ent = ents.get(int(pr["t"]))
		if pr["homing"] and t != null:
			pr["tp"] = t.pos
		var to: Vector2 = pr["tp"]
		var d: float = pr["p"].distance_to(to)
		var spd: float = float(pr["spd"]) * DT
		if d <= spd:
			if t != null and t.pos.distance_to(to) <= radius(t) + 12.0:
				_damage(t, float(pr["dmg"]), ents.get(int(pr["src"])), false)
			if float(pr["splash"]) > 0.0:
				for o in near(to, float(pr["splash"])):
					if o != t and enemies(int(pr["owner"]), o.owner) and (pr["targets"] as Array).has(domain_of(o)):
						_damage(o, float(pr["dmg"]) * 0.5, ents.get(int(pr["src"])), false)
			continue
		pr["p"] = pr["p"] + (to - pr["p"]) / d * spd
		keep.append(pr)
	projs = keep


func _damage(t: Ent, dmg: float, src: Ent, melee: bool) -> void:
	if t == null or not ents.has(t.id) or t.kind == "node":
		return
	var def := stat(t, "armor") if melee else stat(t, "resist")
	if t.kind == "building":
		def = float(_bstat(t, "armor"))
	t.hp -= maxf(1.0, dmg - def)
	if src != null:
		t.attacked_by = src.id
		t.attacked_t = time
		if t.kind == "unit":
			vm.fire(t, "ev_attacked", {"id": src.id})
			_say_once(t, "Je suis attaqué !", "warn", 6.0)
		else:
			vm.fire(t, "ev_damaged", {"id": src.id})
			vm.fire_player(t.owner, "ev_damaged", {"id": t.id}, t.id)
	if t.hp <= 0.0:
		_kill(t)


func _kill(t: Ent) -> void:
	if t.kind == "building":
		_exit_all(t, t.pos)
	elif not t.cargo.is_empty():   # bateau coule : les passagers aussi
		for id in t.cargo.duplicate():
			var c: Ent = ents.get(id)
			if c != null:
				_remove(c)
		t.cargo.clear()
	var owner := t.owner
	var id := t.id
	_remove(t)
	if owner >= 0:
		vm.fire_player(owner, "ev_destroyed", {"id": id}, id)


func _remove(e: Ent) -> void:
	if not ents.has(e.id):
		return
	for c in _footprint(e):
		if _in(c) and occ[_ti(c)] == e.id:
			occ[_ti(c)] = 0
	if e.inside != 0:
		var h: Ent = ents.get(e.inside)
		if h != null:
			h.cargo.erase(e.id)
	if e.kind == "building" and e.farmer != 0:
		pass
	ents.erase(e.id)
	vm.on_removed(e)
	for p in players:
		for g in p["groups"].values():
			(g as Array).erase(e.id)


func _nearest_enemy_of(u: Ent, r: float) -> Ent:
	var best: Ent = null
	var bd := INF
	var ws := weapons(u)
	for o in near(u.pos, r):
		if not enemies(u.owner, o.owner) or not _visible_ent(u.owner, o):
			continue
		var ok := false
		for w in ws:
			if _can_hit(w, o):
				ok = true
		if not ok:
			continue
		var d: float = o.pos.distance_to(u.pos) + (60.0 if o.kind == "building" else 0.0)
		if d < bd:
			bd = d
			best = o
	return best


# ============================================================ brouillard de guerre

func _update_fog(force: bool) -> void:
	var by_team := {}
	var exp_team := {}
	for p in players:
		var tm := int(p["team"])
		if not by_team.has(tm):
			var v := PackedByteArray()
			v.resize(n * n)
			by_team[tm] = v
			exp_team[tm] = p["fog_exp"]
	for e in ents.values():
		if e.owner < 0 or e.inside != 0:
			continue
		var tm := team_of(e.owner)
		var v: PackedByteArray = by_team[tm]
		var ex: PackedByteArray = exp_team[tm]
		var c := _tile_of(e.pos)
		for o: Vector2i in _disk(vision(e)):
			var x := c.x + o.x
			var y := c.y + o.y
			if x >= 0 and y >= 0 and x < n and y < n:
				v[y * n + x] = 1
				ex[y * n + x] = 1
		by_team[tm] = v
		exp_team[tm] = ex
	for p in players:
		var v: PackedByteArray = by_team[int(p["team"])]
		p["fog_vis"] = v
		p["fog_exp"] = exp_team[int(p["team"])]   # equipe = carte exploree commune
		# batiments ennemis connus (memoire)
		var known: Dictionary = p["known"]
		for id in known.keys():
			var kp: Array = known[id]
			if v[_ti(_tile_of(Vector2(kp[1], kp[2])))] == 1 and not ents.has(id):
				known.erase(id)
		for e in ents.values():
			if e.kind == "building" and enemies(int(p["id"]), e.owner) and v[_ti(_tile_of(e.pos))] == 1:
				known[e.id] = [e.type, e.pos.x, e.pos.y, e.owner]


var _disks := {}
## Decalages (en cases) des cases vues dans un rayon r (en pixels), mis en cache.
func _disk(r: float) -> Array:
	var k := int(r)
	if _disks.has(k):
		return _disks[k]
	var out: Array = []
	var rt := int(r / tile) + 1
	for y in range(-rt, rt + 1):
		for x in range(-rt, rt + 1):
			if Vector2(x, y).length() * tile <= r:
				out.append(Vector2i(x, y))
	_disks[k] = out
	return out


## Cette entite est-elle visible maintenant pour ce joueur ?
func _visible_ent(pid: int, e: Ent) -> bool:
	if e == null or not ents.has(e.id) or e.inside != 0 and e.owner != pid:
		return false
	if pid < 0 or e.owner == pid or (e.owner >= 0 and not enemies(pid, e.owner)):
		return true
	var v: PackedByteArray = pl(pid)["fog_vis"]
	if e.kind == "node":
		return pl(pid)["fog_exp"][_ti(_tile_of(e.pos))] == 1
	return v[_ti(_tile_of(e.pos))] == 1


func visible_ent(pid: int, id: int) -> bool:
	return _visible_ent(pid, ents.get(id))


func _check_sightings() -> void:
	for e in ents.values():
		if e.owner < 0 or e.kind == "node" or e.inside != 0:
			continue
		var seen := _enemy_in(e, vision(e))
		if seen and not e.seen_enemy:
			vm.fire(e, "ev_enemy", {})
			vm.fire_player(e.owner, "ev_enemy", {"id": e.id}, e.id)
		e.seen_enemy = seen


## Un ennemi dans ce rayon ? (rapide : les entites dans les cases voisines)
func _enemy_in(u: Ent, r: float) -> bool:
	var tu := team_of(u.owner)
	var a := Vector2i(int((u.pos.x - r) / 128.0), int((u.pos.y - r) / 128.0))
	var b := Vector2i(int((u.pos.x + r) / 128.0), int((u.pos.y + r) / 128.0))
	var r2 := (r + 16.0) * (r + 16.0)
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var bk: Variant = _buckets.get(Vector2i(x, y))
			if bk == null:
				continue
			for id in bk:
				var o: Ent = ents.get(id)
				if o != null and o.owner >= 0 and o.owner != u.owner and team_of(o.owner) != tu \
						and o.pos.distance_squared_to(u.pos) <= r2:
					return true
	return false


func _nearest_enemy_any(u: Ent, r: float) -> Ent:
	var best: Ent = null
	var bd := INF
	for o in near(u.pos, r):
		if enemies(u.owner, o.owner) and _visible_ent(u.owner, o):
			var d: float = o.pos.distance_to(u.pos)
			if d < bd:
				bd = d
				best = o
	return best


# ============================================================ zones, stocks, victoire

func zone_center(pid: int, name: String) -> Vector2:
	var z: Dictionary = pl(pid)["zones"].get(name, {})
	if z.is_empty():
		return Vector2.INF
	if int(z.get("follow", 0)) != 0:
		var f: Ent = ents.get(int(z["follow"]))
		if f != null:
			return f.pos
	return Vector2(float(z["x"]), float(z["y"]))


func in_zone(pid: int, name: String, p: Vector2) -> bool:
	var c := zone_center(pid, name)
	return c != Vector2.INF and c.distance_to(p) <= float(pl(pid)["zones"][name]["r"])


func _check_zones() -> void:
	for p in players:
		var pid := int(p["id"])
		for zn in p["zones"]:
			for e in ents.values():
				if e.kind != "unit" or e.inside != 0 or not _visible_ent(pid, e):
					continue
				var now := in_zone(pid, zn, e.pos)
				var key := "%d:%s" % [pid, zn]
				var was: bool = e.zones_in.get(key, false)
				if now != was:
					e.zones_in[key] = now
					vm.fire_player(pid, "ev_zone_in" if now else "ev_zone_out", {"zn": zn, "id": e.id}, e.id)


func _check_low_stock() -> void:
	for p in players:
		vm.check_low(int(p["id"]))


func _check_victory() -> void:
	var v := str(settings.get("victory", "batiments"))
	var arg = settings.get("victory_arg", null)
	for p in players:
		if not p["alive"]:
			continue
		var pid := int(p["id"])
		var has_b := false
		for e in ents.values():
			if e.owner == pid and e.kind == "building":
				has_b = true
				break
		if not has_b or p["resigned"]:
			p["alive"] = false
			log_msg(pid, "Ta civilisation a perdu tous ses bâtiments." if not has_b else "Tu as abandonné.", "error")
	var alive_teams := {}
	for p in players:
		if p["alive"]:
			alive_teams[int(p["team"])] = true
	match v:
		"ressource":
			for p in players:
				if p["alive"] and int(p["stock"].get(str(arg[0]), 0)) >= int(arg[1]):
					_win(int(p["team"]))
					return
		"batiment":
			for p in players:
				if p["alive"] and count_of(int(p["id"]), str(arg[0])) >= int(arg[1]):
					_win(int(p["team"]))
					return
		"technologie":
			for p in players:
				if p["alive"] and has_tech(int(p["id"]), str(arg)):
					_win(int(p["team"]))
					return
		"survie":
			if time >= float(arg) and pl(0)["alive"]:
				_win(team_of(0))
				return
	var limit := float(settings.get("time_limit", 0))
	if limit > 0.0 and time >= limit:
		var best := -1
		var bs := -1
		for p in players:
			if p["alive"] and int(p["score"]) > bs:
				bs = int(p["score"])
				best = int(p["team"])
		_win(best)
		return
	if players.size() > 1 and alive_teams.size() <= 1 and v != "survie":
		_win(alive_teams.keys()[0] if alive_teams.size() == 1 else -1)
	elif players.size() > 0 and alive_teams.is_empty():
		_win(-1)


func _win(team: int) -> void:
	ended = true
	winner_team = team
	for p in players:
		log_msg(int(p["id"]), "Victoire !" if int(p["team"]) == team else "Fin de la partie.", "ok" if int(p["team"]) == team else "info")


func count_of(pid: int, type: String) -> int:
	var c := 0
	for e in ents.values():
		if e.owner == pid and e.type == type and (e.kind != "building" or e.built >= 1.0):
			c += 1
	return c


# ============================================================ messages

func log_msg(pid: int, txt: String, lvl := "info", eid := 0) -> void:
	if pid < 0 or pid >= players.size():
		return
	var p: Dictionary = players[pid]
	var lg: Array = p["log"]
	if not lg.is_empty() and lg.back()[2] == txt and int(lg.back()[3]) == eid:
		return
	p["log_seq"] = int(p["log_seq"]) + 1
	lg.append([p["log_seq"], lvl, txt, eid, snappedf(time, 0.1)])
	if lg.size() > LOG_MAX:
		lg.pop_front()


## Bulle au-dessus d'une entite (+ console). lvl : info, ok, warn, error.
func tell(e: Ent, txt: String, lvl := "info") -> void:
	_say_once(e, txt, lvl, 3.0)


func _say_once(e: Ent, txt: String, lvl: String, every: float) -> void:
	if e.said.has(txt) and time - float(e.said[txt]) < every:
		return
	e.said[txt] = time
	e.say = txt
	e.say_t = 3.0
	e.say_lvl = lvl
	log_msg(e.owner, "%s n°%d : %s" % [RtsData.label(e.type), e.id, txt], lvl, e.id)


# ============================================================ commandes

## Point d'entree unique des ordres (souris ET programmes). Renvoie "" ou un message d'erreur.
func command(pid: int, cmd: Dictionary) -> String:
	if pid < 0 or pid >= players.size() or not players[pid]["alive"]:
		return "Joueur inconnu."
	var k := str(cmd.get("k", ""))
	var ids: Array = []
	for id in cmd.get("ids", []):
		var e: Ent = ents.get(int(id))
		if e != null and e.owner == pid:
			ids.append(e)
	var manual: bool = cmd.get("manual", false)
	var err := ""
	match k:
		"resign":
			players[pid]["resigned"] = true
			return ""
		"prog_pause":
			for e in ids:
				e.prog_off = bool(cmd.get("on", true))
				tell(e, "Programme suspendu." if e.prog_off else "Programme repris.", "info")
			return ""
		"release":
			# rendre les unites a leur programme apres une commande a la main
			for e in ids:
				if e.manual:
					e.manual = false
					tell(e, "Je reprends mon programme.", "info")
					vm.fire(e, "ev_manual", {})
			return ""
		"demolish":
			# chantier : annule et rend tout ; batiment fini : detruit (rien n'est rendu)
			for e in ids:
				if e.kind != "building":
					continue
				var bd := RtsData.building(e.type)
				if e.built < 1.0:
					_refund(pid, bd["levels"][0]["cost"] if bd.has("levels") else bd["cost"])
				for q in e.queue:
					_refund(pid, RtsData.unit(str(q["u"]))["cost"])
				e.queue.clear()
				for t in e.rqueue:
					_refund(pid, _rq_cost(e, str(t)))
				e.rqueue.clear()
				log_msg(pid, "%s n°%d %s." % [RtsData.label(e.type), e.id,
					"annulé (ressources rendues)" if e.built < 1.0 else "démoli"], "info", e.id)
				_exit_all(e, e.pos)
				_remove(e)
			return ""
		"produce", "cancel", "research", "upgrade", "gate", "rally", "unload_here":
			for e in ids:
				err = _building_cmd(pid, e, k, cmd)
			return err
		"build", "wall":
			return _cmd_build(pid, ids, cmd, manual)
		"group":
			# groupe nomme (programmes de groupe) : remplace ses membres par la selection
			var g := str(cmd.get("name", "")).strip_edges().substr(0, 20)
			if g == "":
				return "Donne un nom au groupe."
			var groups: Dictionary = players[pid]["groups"]
			var mem: Array = []
			for e in ids:
				if e.kind == "unit" or e.kind == "building":
					mem.append(e.id)
			groups[g] = mem
			if not players[pid]["group_order"].has(g):
				players[pid]["group_order"].append(g)
			vm._pending[pid] = true
			return ""
	var target: Ent = ents.get(int(cmd.get("target", 0)))
	var p := Vector2(float(cmd.get("x", 0)), float(cmd.get("y", 0)))
	var i := 0
	var cols := ceili(sqrt(float(ids.size())))
	for u in ids:
		if u.kind != "unit":
			continue
		var task := {}
		match k:
			"move", "formation":
				var off := Vector2.ZERO
				if ids.size() > 1:
					off = Vector2((i % cols) - (cols - 1) / 2.0, (i / cols) - (cols - 1) / 2.0) * 26.0
				task = {"k": "move", "p": p + off}
			"attack":
				if target == null or not _visible_ent(pid, target):
					err = "Je ne vois pas cette cible."
					continue
				if not enemies(pid, target.owner):
					err = "Ce n'est pas un ennemi."
					continue
				task = {"k": "attack", "id": target.id}
			"attack_pos": task = {"k": "attack_pos", "p": p}
			"patrol": task = {"k": "patrol", "a": u.pos, "b": p}
			"follow", "guard":
				if target == null or not _visible_ent(pid, target):
					err = "Je ne vois pas cette unité."
					continue
				task = {"k": k, "id": target.id}
			"defend": task = {"k": "defend", "p": p, "r": float(cmd.get("r", 200))}
			"explore": task = {"k": "explore"}
			"retreat": task = {"k": "retreat"}
			"stop": task = {"k": "idle"}
			"stance":
				u.stance = str(cmd.get("st", "defensive"))
				continue
			"gather":
				if RtsData.unit(u.type).get("carry", 0) == 0:
					err = "Cette unité ne sait pas récolter."
					continue
				var res := str(cmd.get("res", ""))
				var node := 0
				if target != null and target.kind == "node":
					res = str(RtsData.node(target.type)["res"])
					node = target.id
				elif target != null and target.kind == "building" and RtsData.building(target.type).has("farm"):
					res = "nourriture"
					node = target.id
				if not RtsData.RES.has(res):
					err = "Ressource inconnue."
					continue
				task = {"k": "gather", "res": res, "node": node, "phase": "go"}
			"deposit": task = {"k": "deposit"}
			"help_build", "repair":
				if target == null or target.kind != "building" and not (k == "repair" and target.kind == "unit"):
					err = "Il n'y a rien à construire ici."
					continue
				if target.owner != pid:
					err = "Ce bâtiment n'est pas à toi."
					continue
				if u.type != "villageois":
					err = "Seuls les villageois construisent."
					continue
				task = {"k": "build" if k == "help_build" else "repair", "id": target.id}
			"garrison":
				if target == null or target.owner != pid:
					err = "Je ne peux pas entrer ici."
					continue
				task = {"k": "garrison", "id": target.id}
			"unload":
				task = {"k": "unload", "p": p}
			_:
				return "Ordre inconnu : %s" % k
		i += 1
		set_task(u, task)
		if manual:
			u.manual = vm.has_program(u)
	return err


func _building_cmd(pid: int, b: Ent, k: String, cmd: Dictionary) -> String:
	if b.kind != "building":
		if k == "unload_here":
			set_task(b, {"k": "unload", "p": b.pos})
		return ""
	if k == "unload_here":
		# faire sortir les unites abritees
		if b.cargo.is_empty():
			return _refuse(b, "Il n'y a personne à l'intérieur.")
		_exit_all(b, b.pos)
		return ""
	if b.built < 1.0:
		return "Ce bâtiment n'est pas encore construit."
	var d := RtsData.building(b.type)
	match k:
		"produce":
			var ut := str(cmd.get("ut", ""))
			var count := clampi(int(cmd.get("n", 1)), 1, 20)
			if not (d.get("produces", []) as Array).has(ut):
				return _refuse(b, "Je ne sais pas produire %s." % RtsData.label(ut))
			var ud := RtsData.unit(ut)
			for t in ud.get("req", []):
				if not has_tech(pid, t):
					return _refuse(b, "Il faut d'abord découvrir : %s." % RtsData.label(t))
			for c in count:
				if b.queue.size() >= 10:
					return _refuse(b, "Ma file de production est pleine.")
				if pop_used(pid) + int(ud["pop"]) > pop_cap(pid):
					return _refuse(b, "Il n'y a plus de place de population.")
				var e := _pay(pid, ud["cost"])
				if e != "":
					return _refuse(b, e)
				b.queue.append({"u": ut, "t": float(ud["time"]), "total": float(ud["time"]), "pop": int(ud["pop"])})
		"cancel":
			var qk := str(cmd.get("q", ""))
			var qi := int(cmd.get("i", -1))
			if qk == "unit" and qi >= 0 and qi < b.queue.size():   # un element precis de la file
				var uq: Dictionary = b.queue[qi]
				b.queue.remove_at(qi)
				_refund(pid, RtsData.unit(str(uq["u"]))["cost"])
				return ""
			if qk == "rq" and qi >= 0 and qi < b.rqueue.size():
				_refund(pid, _rq_cost(b, str(b.rqueue[qi])))
				b.rqueue.remove_at(qi)
				return ""
			if qk == "research" and not b.research.is_empty():
				var rid := str(b.research["id"])
				_refund(pid, _rq_cost(b, rid))
				b.research = {}
				if not b.rqueue.is_empty():
					_rq_start(b, str(b.rqueue.pop_front()))
				return ""
			if b.queue.is_empty():
				if not b.rqueue.is_empty():   # sinon : la derniere recherche en attente
					_refund(pid, _rq_cost(b, str(b.rqueue.pop_back())))
				return ""
			var q: Dictionary = b.queue.pop_back()
			_refund(pid, RtsData.unit(str(q["u"]))["cost"])
		"research":
			var tc := str(cmd.get("tc", ""))
			var td := RtsData.tech(tc)
			if td.is_empty() or not (d.get("research", []) as Array).has(tc):
				return _refuse(b, "On ne peut pas rechercher ça ici.")
			if has_tech(pid, tc):
				return _refuse(b, "C'est déjà découvert.")
			if b.rqueue.size() >= 5:
				return _refuse(b, "Ma file de recherches est pleine.")
			var planned := planned_techs(pid)
			if planned.has(tc):
				return _refuse(b, "Cette recherche est déjà prévue.")
			var miss := missing_for(pid, tc, planned)
			if miss != "":
				return _refuse(b, "Il faut d'abord découvrir : %s." % miss)
			var e := _pay(pid, td["cost"])
			if e != "":
				return _refuse(b, e)
			if b.research.is_empty():
				b.research = {"id": tc, "t": float(td["time"]), "total": float(td["time"])}
			else:
				b.rqueue.append(tc)   # occupe : la recherche attend son tour
		"upgrade":
			if not d.has("levels") or b.level + 1 >= (d["levels"] as Array).size():
				return _refuse(b, "Je ne peux pas être amélioré.")
			if b.rqueue.has("__niveau") or (not b.research.is_empty() and str(b.research["id"]) == "__niveau"):
				return _refuse(b, "L'amélioration est déjà prévue.")
			if b.rqueue.size() >= 5:
				return _refuse(b, "Ma file de recherches est pleine.")
			var nl: Dictionary = d["levels"][b.level + 1]
			for t in nl.get("req", []):
				if not has_tech(pid, t):
					return _refuse(b, "Il faut d'abord découvrir : %s." % RtsData.label(t))
			var e := _pay(pid, nl["cost"])
			if e != "":
				return _refuse(b, e)
			if b.research.is_empty():
				_rq_start(b, "__niveau")
			else:
				b.rqueue.append("__niveau")   # occupe : l'amelioration attend son tour
		"gate":
			if not d.has("gate"):
				return _refuse(b, "Je ne suis pas une porte.")
			b.gate_open = bool(cmd.get("open", true))
		"rally":
			b.rally = Vector2(float(cmd.get("x", 0)), float(cmd.get("y", 0)))
			b.rally_node = 0
			var best := tile * 0.75
			for e in ents.values():   # une ressource (ou une de mes fermes) sous le point ?
				var ok: bool = e.kind == "node" or (e.kind == "building" and e.owner == b.owner
					and RtsData.building(e.type).has("farm"))
				if ok:
					var dd: float = e.pos.distance_to(b.rally) - radius(e)
					if dd < best:
						best = dd
						b.rally_node = e.id
	return ""


func _refuse(e: Ent, msg: String) -> String:
	tell(e, msg, "warn")
	return msg


## Ce qu'il manque pour rechercher une technologie ("" = rien).
func missing_for(pid: int, tc: String, planned: Array = []) -> String:
	var miss: PackedStringArray = []
	for t in RtsData.tech(tc).get("req", []):
		if not has_tech(pid, t) and not planned.has(t):
			miss.append(RtsData.label(t))
	return ", ".join(miss)


func _pay(pid: int, cost: Dictionary) -> String:
	var st: Dictionary = pl(pid)["stock"]
	var miss: PackedStringArray = []
	for r in cost:
		var lack := int(cost[r]) - int(st.get(r, 0))
		if lack > 0:
			miss.append("%d %s" % [lack, RtsData.res_label(r)])
	if not miss.is_empty():
		return "Il manque : %s." % ", ".join(miss)
	for r in cost:
		st[r] = int(st[r]) - int(cost[r])
	return ""


func _refund(pid: int, cost: Dictionary) -> void:
	var st: Dictionary = pl(pid)["stock"]
	for r in cost:
		st[r] = int(st.get(r, 0)) + int(cost[r])


## Peut-on poser ce batiment avec sa case en haut a gauche en tc ?
func can_place(pid: int, bt: String, tc: Vector2i) -> String:
	var d := RtsData.building(bt)
	if d.is_empty():
		return "Bâtiment inconnu."
	var sz := int(d["size"])
	var exp: PackedByteArray = pl(pid)["fog_exp"]
	var water_near := false
	for y in range(-1, sz + 1):
		for x in range(-1, sz + 1):
			var c := tc + Vector2i(x, y)
			var edge := x < 0 or y < 0 or x >= sz or y >= sz
			if edge:
				if _in(c) and terr[_ti(c)] == 1:
					water_near = true
				continue
			if not _in(c) or terr[_ti(c)] != 0 or (occ[_ti(c)] != 0 and not (bt == "porte" and _own_wall(pid, occ[_ti(c)]))):
				return "On ne peut pas construire ici."
			if exp[_ti(c)] == 0:
				return "Cet endroit n'est pas encore exploré."
			for e in near(_center(c), tile * 0.7):
				if e.kind == "unit" and domain_of(e) == "terre" and e.inside == 0 and e.owner != pid:
					return "Quelqu'un gêne la construction."
	if d.has("shore") and not water_near:
		return "Le port doit être construit au bord de l'eau."
	return ""


## Mur a ce joueur (une porte peut le remplacer).
func _own_wall(pid: int, id: int) -> bool:
	var e: Ent = ents.get(id)
	return e != null and e.owner == pid and e.type == "mur"


## Une porte posee sur un mur : le mur disparait.
func _clear_walls(pid: int, bt: String, tc: Vector2i) -> void:
	if bt != "porte":
		return
	var sz := int(RtsData.building(bt)["size"])
	for y in sz:
		for x in sz:
			var c := tc + Vector2i(x, y)
			if _in(c) and _own_wall(pid, occ[_ti(c)]):
				_remove(ents[occ[_ti(c)]])


func can_build(pid: int, bt: String) -> String:
	var d := RtsData.building(bt)
	if d.is_empty():
		return "Bâtiment inconnu."
	for t in d.get("req", []):
		if not has_tech(pid, t):
			return "Il faut d'abord découvrir : %s." % RtsData.label(t)
	var st: Dictionary = pl(pid)["stock"]
	var cost: Dictionary = d["levels"][0]["cost"] if d.has("levels") else d["cost"]
	for r in cost:
		if int(st.get(r, 0)) < int(cost[r]):
			return "Pas assez de %s." % RtsData.res_label(r)
	return ""


## Emplacement libre pour bt pres du point p (case en haut a gauche), ou (-1,-1).
func find_spot(pid: int, bt: String, p: Vector2) -> Vector2i:
	var d := RtsData.building(bt)
	if d.is_empty():
		return Vector2i(-1, -1)
	var sz := int(d["size"])
	var c := _tile_of(p)
	for r in range(2, 18):
		for k in r * 8:
			var a := TAU * k / (r * 8)
			var tc := c + Vector2i(roundi(cos(a) * r) - sz / 2, roundi(sin(a) * r) - sz / 2)
			if can_place(pid, bt, tc) == "" and _spot_clear(tc, sz):
				return tc
	return Vector2i(-1, -1)


## Laisse un passage autour des batiments.
func _spot_clear(tc: Vector2i, sz: int) -> bool:
	for y in range(-1, sz + 1):
		for x in range(-1, sz + 1):
			var c := tc + Vector2i(x, y)
			if _in(c) and occ[_ti(c)] != 0:
				var o: Ent = ents.get(occ[_ti(c)])
				if o != null and o.kind == "building" and not RtsData.building(o.type).has("wall"):
					return false
	return true


func _cmd_build(pid: int, builders: Array, cmd: Dictionary, manual: bool) -> String:
	var vill: Array = []
	for u in builders:
		if u.kind == "unit" and u.type == "villageois":
			vill.append(u)
	var foundations: Array = []
	if str(cmd["k"]) == "wall":
		var bt := str(cmd.get("bt", "mur"))
		var e := can_build(pid, bt)
		if e != "":
			return e
		var a := _tile_of(Vector2(float(cmd.get("x", 0)), float(cmd.get("y", 0))))
		var b := _tile_of(Vector2(float(cmd.get("x2", 0)), float(cmd.get("y2", 0))))
		var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
		var done := {}
		for s in steps + 1:
			var c := Vector2i(roundi(lerpf(a.x, b.x, float(s) / maxf(1, steps))), roundi(lerpf(a.y, b.y, float(s) / maxf(1, steps))))
			if done.has(_ti(c)) or can_place(pid, bt, c) != "":
				continue
			done[_ti(c)] = true
			var cost: Dictionary = RtsData.building(bt)["levels"][0]["cost"]
			if _pay(pid, cost) != "":
				log_msg(pid, "Mur : pas assez de ressources pour la suite.", "warn")
				break
			_clear_walls(pid, bt, c)
			foundations.append(_place_building(pid, bt, c, false))
		if foundations.is_empty():
			return "On ne peut pas construire de mur ici."
	else:
		var bt := str(cmd.get("bt", ""))
		var e := can_build(pid, bt)
		if e != "":
			if not vill.is_empty():
				tell(vill[0], e, "warn")
			return e
		var tc: Vector2i
		if cmd.has("tx"):
			tc = Vector2i(int(cmd["tx"]), int(cmd["ty"]))
		else:
			var sz := int(RtsData.building(bt)["size"])
			tc = _tile_of(Vector2(float(cmd.get("x", 0)), float(cmd.get("y", 0)))) - Vector2i(sz / 2, sz / 2)
		e = can_place(pid, bt, tc)
		if e != "":
			if not vill.is_empty():
				tell(vill[0], e, "warn")
			return e
		var d := RtsData.building(bt)
		var pe := _pay(pid, d["levels"][0]["cost"] if d.has("levels") else d["cost"])
		if pe != "":
			return pe
		_clear_walls(pid, bt, tc)
		foundations.append(_place_building(pid, bt, tc, false))
	for u in vill:
		set_task(u, {"k": "build", "id": foundations[0].id})
		if manual:
			u.manual = vm.has_program(u)
	return ""


# ============================================================ vues (interface, reseau)

## Etat visible par un joueur (pid = -1 : observateur, voit tout).
func view(pid: int) -> Dictionary:
	var es: Array = []
	for e in ents.values():
		if e.inside != 0:
			continue
		if pid >= 0 and e.kind != "node" and not _visible_ent(pid, e):
			continue
		if pid >= 0 and e.kind == "node" and pl(pid)["fog_exp"][_ti(_tile_of(e.pos))] == 0:
			continue
		var fl := 0
		if e.kind == "building" and e.built < 1.0: fl |= 1
		if e.gate_open: fl |= 2
		if e.carry >= 1.0: fl |= 4
		if not e.path.is_empty(): fl |= 8
		if e.kind == "unit" and str(e.task.get("k", "")) != "idle": fl |= 16
		if vm.has_program(e) and not e.prog_off and not e.manual: fl |= 32
		if e.manual: fl |= 64
		if e.research.size() > 0 or e.queue.size() > 0: fl |= 128
		var extra: Variant = e.carry_res if e.kind == "unit" else (e.built if e.kind == "building" else e.amount)
		es.append([e.id, e.type, e.owner, snappedf(e.pos.x, 0.1), snappedf(e.pos.y, 0.1), ceili(e.hp),
			ceili(max_hp(e)) if e.kind != "node" else node_max(e.type), fl, e.level, extra,
			e.say, e.say_lvl, e.cargo.size()])
		if e.kind == "unit":
			var start: float = e.attack_since if e.pose == Pose.ATTACK else e.pose_since
			es.back().append_array([e.facing, e.pose, snappedf(time - start, 0.01)])
	var pr: Array = []
	for p in projs:
		if pid < 0 or pl(pid)["fog_vis"][_ti(_tile_of(p["p"]))] == 1:
			var direction: Vector2 = p["tp"] - p["p"]
			pr.append([snappedf(p["p"].x, 0.1), snappedf(p["p"].y, 0.1), p["proj"], direction.angle()])
	var me := {}
	if pid >= 0:
		var p: Dictionary = pl(pid)
		me = {"stock": p["stock"].duplicate(), "pop": pop_used(pid), "cap": pop_cap(pid),
			"pop_max": int(settings.get("pop_max", 200)), "techs": p["techs"].keys(), "planned": planned_techs(pid), "control": p["control"],
			"alive": p["alive"], "zones": p["zones"].duplicate(true), "groups": p["groups"].duplicate(true),
			"known": p["known"].duplicate(), "debug": p["debug"].duplicate()}
	var pls: Array = []
	for p in players:
		pls.append([p["id"], p["name"], p["color"], p["team"], p["alive"], p["ai"], p["score"]])
	return {"t": time, "e": es, "pr": pr, "me": me, "pl": pls, "ended": ended, "win": winner_team,
		"paused": paused, "speed": speed}


func fog_of(pid: int) -> PackedByteArray:
	if pid < 0:
		var all := PackedByteArray()
		all.resize(n * n)
		all.fill(2)
		return all
	var p: Dictionary = pl(pid)
	var out := PackedByteArray()
	out.resize(n * n)
	var v: PackedByteArray = p["fog_vis"]
	var x: PackedByteArray = p["fog_exp"]
	for i in out.size():
		out[i] = 2 if v[i] == 1 else (1 if x[i] == 1 else 0)
	return out


func map_data() -> Dictionary:
	return {"n": n, "terr": terr, "biome": biome, "tile": tile, "seed": seed_value}


## Details d'une entite pour le panneau de selection.
func detail(pid: int, id: int) -> Dictionary:
	var e: Ent = ents.get(id)
	if e == null or (pid >= 0 and not _visible_ent(pid, e) and e.kind != "node"):
		return {}
	var d := {"id": e.id, "type": e.type, "label": RtsData.label(e.type), "owner": e.owner, "kind": e.kind,
		"hp": ceili(e.hp), "max": ceili(max_hp(e)) if e.kind != "node" else node_max(e.type)}
	if e.kind == "node":
		d["amount"] = e.amount
		d["res"] = RtsData.node(e.type)["res"]
		return d
	if pid >= 0 and e.owner != pid:
		return d   # ennemi : seulement ce qui se voit
	d["task"] = task_text(e)
	d["stance"] = e.stance
	d["carry"] = [e.carry_res, int(e.carry)]
	d["built"] = e.built
	d["level"] = e.level
	d["queue"] = e.queue.duplicate(true)
	d["research"] = e.research.duplicate()
	d["rqueue"] = e.rqueue.duplicate()
	d["cargo"] = e.cargo.size()
	d["gate"] = e.gate_open
	d["manual"] = e.manual
	d["prog_off"] = e.prog_off
	if e.kind == "unit":
		d["stats"] = {"armor": stat(e, "armor"), "resist": stat(e, "resist"), "speed": stat(e, "speed"),
			"vision": stat(e, "vision")}
		d["weapons"] = weapons(e)
	else:
		d["stats"] = {"armor": float(_bstat(e, "armor"))}
		d["weapons"] = weapons(e)
		if RtsData.building(e.type).has("levels"):
			d["level_label"] = _level_def(e)["label"]
	d.merge(vm.ctx_info(e), true)
	return d


func task_text(e: Ent) -> String:
	if e.kind == "building":
		if e.built < 1.0:
			return "en construction (%d %%)" % int(e.built * 100)
		if not e.research.is_empty():
			return "recherche : %s" % ("amélioration" if e.research["id"] == "__niveau" else RtsData.label(str(e.research["id"])))
		if not e.queue.is_empty():
			return "produit : %s" % RtsData.label(str(e.queue[0]["u"]))
		return "inactif"
	match str(e.task.get("k", "idle")):
		"idle": return "inactif"
		"move", "formation": return "se déplace"
		"gather": return "récolte : %s" % RtsData.res_label(str(e.task["res"]))
		"deposit": return "dépose"
		"build": return "construit"
		"repair": return "répare"
		"attack": return "attaque"
		"attack_pos": return "attaque une position"
		"patrol": return "patrouille"
		"follow": return "suit"
		"guard": return "protège"
		"defend": return "défend une zone"
		"explore": return "explore"
		"retreat": return "bat en retraite"
		"garrison": return "va se mettre à l'abri"
		"unload": return "débarque"
	return str(e.task.get("k", ""))


# ============================================================ sauvegarde

func save_state() -> Dictionary:
	var es: Array = []
	for e in ents.values():
		es.append(_ent_dict(e))
	return {"v": 1, "n": n, "terr": terr, "occ": occ, "biome": biome, "seed": seed_value, "time": time, "tick": tick,
		"speed": speed, "settings": settings, "players": players, "ents": es, "next_id": next_id, "projs": projs,
		"ended": ended, "win": winner_team, "vm": vm.save_state()}


func load_state(d: Dictionary) -> void:
	n = int(d["n"])
	terr = d["terr"]
	occ = d["occ"]
	biome = str(d["biome"])
	seed_value = int(d.get("seed", 0))
	time = float(d["time"])
	tick = int(d["tick"])
	speed = float(d.get("speed", 1.0))
	settings = d["settings"]
	res_mult = clampf(float(settings.get("res_mult", 1.0)), 0.5, 20.0)   # anciennes sauvegardes : x1
	players = d["players"]
	next_id = int(d["next_id"])
	projs = d.get("projs", [])
	ended = bool(d.get("ended", false))
	winner_team = int(d.get("win", -1))
	ents.clear()
	for ed in d["ents"]:
		var e := Ent.new()
		for k in ed:
			e.set(k, ed[k])
		ents[e.id] = e
	_stat_ver += 1
	vm.load_state(d.get("vm", {}))


func _ent_dict(e: Ent) -> Dictionary:
	var out := {}
	for prop in e.get_property_list():
		var nm: String = prop["name"]
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and nm != "sc" and nm != "sc_ver":
			out[nm] = e.get(nm)
	return out


func save_text() -> String:
	return var_to_str(save_state())


static func from_text(txt: String) -> RtsSim:
	var d = str_to_var(txt)
	if not (d is Dictionary) or int(d.get("v", 0)) != 1:
		return null
	var s := RtsSim.new()
	s.load_state(d)
	return s
