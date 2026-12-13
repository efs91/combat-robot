class_name Simulation
extends RefCounted
## Simulation d'une partie : robots, programmes, capteurs, tirs, regles.
## Purement logique (aucun Node) : tourne sur le serveur, ou en local hors ligne.
## Pas de temps fixe (DT), donc le meme programme donne toujours le meme resultat.

const DT := 1.0 / 30.0
const R := 16.0                # rayon d'un robot
const SPEED := 120.0           # pas par seconde
const TURN_SPEED := 360.0      # degres par seconde
const JUMP_DIST := 120.0
const JUMP_LANDING := 0.15     # un saut est un peu plus lent que marcher
const ROCK_R := 19.0
const SHOT_SPEED := 450.0
const SHOT_DMG := 25.0
const SHOT_R := 16.0           # rayon d'un tir (touche si le capteur "ennemi" le voit)
const SHOOT_TIME := 0.5
const SHOT_ANIMATION_TIME := 0.35
const MAX_HP := 100.0
const SHIELD_DRAIN := 30.0     # energie / s quand le bouclier est sorti
const SHIELD_REGEN := 15.0
const SHIELD_HIT := 10.0
const RESPAWN_TIME := 3.0
const HEAL_RATE := 10.0        # hopital : 10 % de la vie max par seconde (plein en 10 s)
const NAV_CELL := 20.0         # pilote auto : taille des cases pour trouver un chemin
const GOTO_LIFE := 20.0        # pilote auto : abandonne un trajet au bout de 20 s
const JUST_GAP := 30.0         # "juste devant" : a moins de 30 pas
const FAR_GAP := 5000.0        # "devant" : sans limite (plus grand que la carte)
const ENEMY_GAP := 5000.0
const FALL_TIME := 1.5
const COUNTDOWN := 3.0
## Recolte : les sources de ressources. r : rayon, w : quantite (-1 = sans fin), regrow : repousse (s)
const SOURCES := {
	"arbre": {"res": "bois", "r": 22.0, "w": 5, "regrow": 15.0},
	"rocher": {"res": "pierre", "r": 24.0, "w": 5, "regrow": 20.0},
	"buisson": {"res": "nourriture", "r": 18.0, "w": 3, "regrow": 10.0},
	"mine": {"res": "métal", "r": 28.0, "w": 6, "regrow": 25.0},
	"lac": {"res": "eau", "r": 46.0, "w": -1, "regrow": 0.0},
}
const RESOURCES := ["bois", "pierre", "nourriture", "métal", "eau"]
const BAG_MAX := 5             # le sac du robot (toutes ressources)
const HARVEST_TIME := 1.0      # 1 ressource par seconde
const REACH_GAP := 24.0        # recolter : bord du robot a moins de 24 pas de la source
## Batiments (construits a la base) et leur prix.
const BUILDINGS := {
	"maison": {"bois": 5, "pierre": 3},         # +1 habitant possible
	"ferme": {"bois": 4, "eau": 2},             # produit de la nourriture
	"caserne": {"pierre": 5, "métal": 3},       # permet d'entrainer des soldats
	"universite": {"pierre": 5, "métal": 3, "eau": 3},   # recolte plus rapide
}
const HABITANT_COST := {"nourriture": 2}
const SOLDAT_COST := {"nourriture": 3, "métal": 2}
const SOLDATS_PER_BARRACK := 5
const FARM_TIME := 5.0         # une ferme : 1 nourriture toutes les 5 s
const UNIV_BONUS := 0.5        # chaque universite : recolte 50 % plus rapide
const MAX_HELPERS := 20        # habitants + soldats d'un joueur
const WRITE_TIME := 0.1         # "ecrire dans la console" prend un peu de temps
const LOG_SENT := 4             # dernieres lignes de console envoyees dans chaque instantane
const OPS_PER_TICK := 200      # garde-fou

const TEAM_COLORS := [
	"e63946", "3a86ff", "2a9d8f", "f4a261", "9b5de5", "00bbf9",
	"f15bb5", "8ac926", "ff7f11", "6a4c93", "1982c4", "c9184a",
]


class Robot:
	var id := ""
	var name := ""
	var team := 0
	var color := Color.WHITE
	var dummy := false
	var program: Array = []
	var block_count := 0
	var speed_factor := 1.0
	var pos := Vector2.ZERO
	var ang := 0.0
	var spawn_pos := Vector2.ZERO
	var spawn_ang := 0.0
	var hp := MAX_HP
	var energy := 100.0
	var shield := false
	var alive := true
	var respawn_t := 0.0
	var action: Dictionary = {}
	var stack: Array = []
	var vars: Dictionary = {}
	var cur_block := 0
	var finished := false
	var finish_time := 0.0
	var checkpoint := 0
	var kills := 0
	var deaths := 0
	var falls := 0
	var jump_h := 0.0
	var falling := false
	var shoot_t := 0.0
	var thread_src: Array = [] # une liste de blocs par pile "quand le programme est lance"
	var threads: Array = []    # fils en cours : {stack, action, cur} (tournent en meme temps)
	var cur_blocks: Array = [] # bloc en cours de chaque fil (pour le surligner)
	var lists: Dictionary = {} # listes de l'eleve : nom -> Array (textes ou nombres)
	var say := ""              # bulle ("dire")
	var say_t := -1.0          # duree restante de la bulle (-1 : sans fin)
	var log: Array = []        # console : [[numero, texte], ...] (les dernieres)
	var log_seq := 0
	var cargo := {}            # recolte : ressources portees {bois: 2, ...}
	var stock := {}            # recolte : ressources deposees a la base (partagees avec ses habitants)
	var owner_ref: WeakRef = null   # habitant / soldat : le robot du joueur (faible : pas de cycle)
	var role := ""             # "" (robot du joueur), "habitant" ou "soldat"
	var num := 0               # numero de l'habitant / du soldat (1, 2...)
	var helpers: Array = []    # robot du joueur : ses habitants et soldats
	var buildings: Array = []  # robot du joueur : [{k, p}]
	var farm_t := 0.0


var map: Dictionary = {}
var map_id := ""
var mode := "race"
var duration := 120.0
var speed_bonus := true
var phase := "countdown"   # countdown -> running -> ended
var countdown := COUNTDOWN
var time := 0.0
var robots: Array = []      # Array[Robot]
var helpers: Array = []     # habitants et soldats (recolte)
var shots: Array = []
var team_names: Array = []
var _by_id := {}
var sources: Array = []     # recolte : [{k (arbre...), p, w (restant), t (repousse)}]
var _nav := PackedByteArray()   # pilote auto : 1 = case bloquee
var _nav_n := 0


func setup(p_map_id: String, p_duration: float, p_speed_bonus: bool = true) -> void:
	map_id = p_map_id
	map = Maps.get_map(p_map_id)
	mode = map["mode"]
	duration = p_duration
	speed_bonus = p_speed_bonus and mode == "race"
	sources = []
	for e in map["sources"]:
		sources.append({"k": e[0], "p": e[1], "w": SOURCES[e[0]]["w"], "t": 0.0})


static func team_color(team: int) -> Color:
	if team < 0:
		return Color(0.55, 0.55, 0.55)
	return Color.html(TEAM_COLORS[team % TEAM_COLORS.size()])


func add_robot(id: String, p_name: String, team: int, program: Array, dummy: bool = false) -> void:
	var r := Robot.new()
	r.id = id
	r.name = p_name
	r.team = team
	r.dummy = dummy
	r.color = team_color(team)
	_set_program_data(r, program)
	robots.append(r)
	_by_id[id] = r


func _set_program_data(r: Robot, program: Array) -> void:
	r.thread_src = BlockDefs.runnable_threads(program)
	r.set_meta("habitant_src", BlockDefs.runnable_threads(program, "on_habitant"))
	r.set_meta("soldat_src", BlockDefs.runnable_threads(program, "on_soldat"))
	program = BlockDefs.runnable(program)
	r.program = program
	r.block_count = BlockDefs.count_blocks(program)
	r.speed_factor = BlockDefs.speed_factor(r.block_count) if speed_bonus else 1.0


## Place les robots et lance le compte a rebours.
func start(skip_countdown: bool = false) -> void:
	_place_all()
	for r in robots:
		_reset_robot(r)
		r.cargo = {}
		r.stock = {}
		r.helpers = []
		r.buildings = []
		r.farm_t = 0.0
		r.say = ""
		r.log = []
		r.lists = {}
	helpers = []
	phase = "running" if skip_countdown else "countdown"
	countdown = 0.0 if skip_countdown else COUNTDOWN


## Change le programme d'un robot en pleine partie (combat).
func set_program(id: String, program: Array) -> void:
	var r: Robot = _by_id.get(id)
	if r == null or r.dummy:
		return
	_set_program_data(r, program)
	if r.falling:
		return
	r.action = {}
	r.jump_h = 0.0
	r.vars = {}
	_start_threads(r)


func _place_all() -> void:
	if mode == "race":
		var start: Array = map["starts"][0]
		for r in robots:
			r.spawn_pos = start[0]
			r.spawn_ang = start[1]
		return
	if mode == "harvest":
		var k := 0
		for r in robots:
			r.spawn_pos = map["spawns"][0] + Vector2((k % 2) * 40.0 - 20.0, (k / 2) * 36.0 - 60.0)
			r.spawn_pos.y = clampf(r.spawn_pos.y, 40.0, Maps.SIZE - 40.0)
			r.spawn_ang = 0.0
			k += 1
		return
	# combat
	var teams: Array = []
	for r in robots:
		if not r.dummy and not teams.has(r.team):
			teams.append(r.team)
	var bases: Array = map["bases"]
	var use_bases := teams.size() <= bases.size()
	var count_in_team := {}
	var i := 0
	for r in robots:
		if r.dummy:
			r.spawn_pos = Vector2(500, 640)
			r.spawn_ang = 180.0
			continue
		if use_bases:
			var b: Array = bases[teams.find(r.team)]
			var j: int = count_in_team.get(r.team, 0)
			count_in_team[r.team] = j + 1
			var off := Vector2((j % 3) - 1, (j / 3) - (1 if j >= 3 else 0)) * 34.0
			if j == 0:
				off = Vector2.ZERO
			r.spawn_pos = b[0] + off
			r.spawn_ang = b[1]
		else:
			var spawns: Array = map["spawns"]
			r.spawn_pos = spawns[i % spawns.size()] + Vector2(0, 34) * float(i / spawns.size())
			r.spawn_ang = rad_to_deg((Vector2(500, 500) - r.spawn_pos).angle())
		i += 1


func _reset_robot(r: Robot) -> void:
	r.pos = r.spawn_pos
	r.ang = r.spawn_ang
	r.hp = MAX_HP
	r.energy = 100.0
	r.shield = false
	r.alive = true
	r.action = {}
	r.vars = {}
	r.jump_h = 0.0
	r.checkpoint = 0
	r.shoot_t = 0.0
	r.falling = false
	_start_threads(r)


## Un fil par pile "quand le programme est lance".
func _start_threads(r: Robot) -> void:
	r.threads = []
	for src in r.thread_src:
		r.threads.append({"stack": [{"l": src, "i": 0, "k": "seq"}], "action": {}, "cur": 0})
	r.stack = []
	r.action = {}


# ---------------------------------------------------------------- boucle

func step() -> void:
	if phase == "ended":
		return
	if phase == "countdown":
		countdown -= DT
		if countdown <= 0.0:
			countdown = 0.0
			phase = "running"
		return
	time += DT
	for t in sources:
		if t["w"] == 0:
			t["t"] -= DT
			if t["t"] <= 0.0:
				t["w"] = SOURCES[t["k"]]["w"]
	for r in robots:
		_tick_robot(r)
		_tick_farms(r)
	for h in helpers.duplicate():
		_tick_robot(h)
	_tick_shots()
	if _check_end():
		phase = "ended"


func _tick_robot(r: Robot) -> void:
	if r.finished:
		return
	if not r.alive:
		r.respawn_t -= DT
		if r.respawn_t <= 0.0:
			_reset_robot(r)
		return
	if r.shield:
		r.energy -= SHIELD_DRAIN * DT
		if r.energy <= 0.0:
			r.energy = 0.0
			r.shield = false
	else:
		r.energy = minf(100.0, r.energy + SHIELD_REGEN * DT)
	if mode == "combat":
		for h in map["hospitals"]:
			if h.has_point(r.pos):
				r.hp = minf(MAX_HP, r.hp + HEAL_RATE * DT)
	r.shoot_t = maxf(0.0, r.shoot_t - DT)
	if r.say_t > 0.0:
		r.say_t -= DT
		if r.say_t <= 0.0:
			r.say = ""
			r.say_t = -1.0
	if r.dummy:
		return
	# chaque fil tourne a son tour (r.stack / r.action = ceux du fil en cours)
	var gen: Array = r.threads
	r.cur_blocks = []
	for th in gen:
		r.stack = th["stack"]
		r.action = th["action"]
		r.cur_block = th["cur"]
		if not r.action.is_empty():
			_progress(r, DT)
		if not is_same(r.threads, gen):
			break   # le robot est reparti de zero (chute)
		if r.action.is_empty() and not r.finished and r.alive and not r.falling:
			_run(r)
		th["stack"] = r.stack
		th["action"] = r.action
		th["cur"] = r.cur_block
		if r.cur_block != 0 and not r.stack.is_empty():
			r.cur_blocks.append(r.cur_block)
		if r.falling:
			r.threads = [th]   # il tombe : tout s'arrete
			break
		if r.finished or not r.alive:
			break
	if r.falling or not is_same(r.threads, gen):
		return
	# action montree (animation) : un deplacement de preference
	r.action = {}
	for th in r.threads:
		var k := str(th["action"].get("k", ""))
		if ["move", "goto", "jump", "turn"].has(k):
			r.action = th["action"]
			break
		if r.action.is_empty():
			r.action = th["action"]


func _check_end() -> bool:
	if time >= duration:
		return true
	if mode == "race" or mode == "harvest":
		for r in robots:
			if not r.dummy and not r.finished:
				return false
		return true
	return false


# ---------------------------------------------------------- interpreteur

func _run(r: Robot) -> void:
	var ops := 0
	while ops < OPS_PER_TICK:
		if r.stack.is_empty():
			return
		var f: Dictionary = r.stack.back()
		var l: Array = f["l"]
		if f["i"] >= l.size():
			match f["k"]:
				"seq":
					r.stack.pop_back()
					continue
				"repeat":
					f["n"] -= 1
					if f["n"] > 0:
						f["i"] = 0
					else:
						r.stack.pop_back()
					return   # une boucle laisse la main a chaque tour
				"forever":
					f["i"] = 0
					return
				"until":
					if _cond(r, f["c"]):
						r.stack.pop_back()
						continue
					f["i"] = 0
					return
			r.stack.pop_back()
			continue
		var b: Dictionary = l[f["i"]]
		f["i"] += 1
		ops += 1
		r.cur_block = int(b.get("id", 0))
		if _exec(r, b):
			return


## Execute un bloc. Renvoie true si une action qui prend du temps a commence.
func _exec(r: Robot, b: Dictionary) -> bool:
	var p: Dictionary = b.get("p", {})
	var fwd := Vector2.from_angle(deg_to_rad(r.ang))
	match str(b.get("t", "")):
		"move":
			return _start_move(r, fwd, _num(r, p.get("n", "0")))
		"back":
			return _start_move(r, -fwd, _num(r, p.get("n", "0")))
		"add_x":
			return _start_move(r, Vector2.RIGHT, _num(r, p.get("n", "0")))
		"add_y":
			return _start_move(r, Vector2.UP, _num(r, p.get("n", "0")))   # y vers le haut, comme Scratch
		"turn_r":
			return _start_turn(r, _num(r, p.get("n", "0")))
		"turn_l":
			return _start_turn(r, -_num(r, p.get("n", "0")))
		"goto":
			return _start_goto(r, str(p.get("d", "hopital")), false)
		"repair":
			if _on_hospital(r):
				r.action = {"k": "repair"}
				return true
			return _start_goto(r, "hopital", true)
		"aim":
			if mode == "combat" and not r.shield and _nearest_enemy(r, true) != null:
				r.action = {"k": "aim", "life": 1.5}
			else:
				r.action = {"k": "wait", "t": 0.2}
			return true
		"print":
			r.log_seq += 1
			r.log.append([r.log_seq, _text(r, p.get("s", ""))])
			if r.log.size() > LOG_SENT:
				r.log.pop_front()
			r.action = {"k": "wait", "t": WRITE_TIME}
			return true
		"say":
			r.say = _text(r, p.get("s", ""))
			r.say_t = -1.0
		"say_for":
			r.say = _text(r, p.get("s", ""))
			var st := _num(r, p.get("n", "0"))
			r.say_t = -1.0
			if st > 0.0:
				r.action = {"k": "wait", "t": st}
				r.say_t = st
				return true
		"harvest":
			var t = _source_near(r)
			if t != null and bag_size(r) < BAG_MAX:
				r.action = {"k": "harvest", "t": HARVEST_TIME / (1.0 + UNIV_BONUS * _count_buildings(r, "universite"))}
			else:
				r.action = {"k": "wait", "t": 0.2}
			return true
		"deposit":
			if _on_depot(r) and bag_size(r) > 0:
				for k in r.cargo:
					r.stock[k] = int(r.stock.get(k, 0)) + int(r.cargo[k])
				r.cargo = {}
				_check_goal(r)
			r.action = {"k": "wait", "t": 0.4}
			return true
		"build":
			var kind := str(p.get("b", "maison"))
			if BUILDINGS.has(kind) and _on_depot(r) and _pay(r, BUILDINGS[kind], "construire"):
				var home := _home(r)
				home.buildings.append({"k": kind, "p": _building_spot(home)})
				_check_goal(r)
			r.action = {"k": "wait", "t": 0.5}
			return true
		"make_habitant", "train_soldat":
			var soldier: bool = b["t"] == "train_soldat"
			_new_helper(r, "soldat" if soldier else "habitant")
			r.action = {"k": "wait", "t": 0.5}
			return true
		"jump":
			r.action = {"k": "jump", "t": 0.0, "dur": JUMP_DIST / (SPEED * r.speed_factor) + JUMP_LANDING,
				"from": r.pos, "to": r.pos + fwd * JUMP_DIST}
			return true
		"shoot":
			if mode == "combat" and not r.shield:
				_fire(r)
				r.action = {"k": "wait", "t": SHOOT_TIME}
			else:
				r.action = {"k": "wait", "t": 0.2}
			return true
		"shield_on":
			if r.energy > 5.0:
				r.shield = true
		"shield_off":
			r.shield = false
		"wait":
			var t := _num(r, p.get("n", "0"))
			if t > 0.0:
				r.action = {"k": "wait", "t": t}
				return true
		"wait_until":
			if not _cond(r, p.get("cond", {})):
				r.action = {"k": "wait_until", "c": p.get("cond", {})}
				return true
		"repeat":
			var n := int(round(_num(r, p.get("n", "0"))))
			if n > 0:
				r.stack.append({"l": b.get("c", []), "i": 0, "k": "repeat", "n": n})
		"forever":
			r.stack.append({"l": b.get("c", []), "i": 0, "k": "forever"})
		"until":
			if not _cond(r, p.get("cond", {})):
				r.stack.append({"l": b.get("c", []), "i": 0, "k": "until", "c": p.get("cond", {})})
		"if":
			if _cond(r, p.get("cond", {})):
				r.stack.append({"l": b.get("c", []), "i": 0, "k": "seq"})
		"if_else":
			if _cond(r, p.get("cond", {})):
				r.stack.append({"l": b.get("c", []), "i": 0, "k": "seq"})
			else:
				r.stack.append({"l": b.get("e", []), "i": 0, "k": "seq"})
		"set_var":
			r.vars[str(p.get("v", "compteur")).strip_edges()] = _num(r, p.get("n", "0"))
		"change_var":
			var vn := str(p.get("v", "compteur")).strip_edges()
			r.vars[vn] = float(r.vars.get(vn, 0.0)) + _num(r, p.get("n", "0"))
		"list_add", "list_del", "list_clear", "list_set":
			var ln := str(p.get("l", "liste")).strip_edges()
			if not BlockDefs.BUILTIN_LISTS.has(ln):   # les listes du robot ne se modifient pas
				if not r.lists.has(ln):
					r.lists[ln] = []
				var arr: Array = r.lists[ln]
				var idx := int(_num(r, p.get("n", "1"))) - 1   # 1 = premier element, comme Scratch
				match str(b.get("t", "")):
					"list_add":
						if arr.size() < BlockDefs.MAX_LIST:
							arr.append(_val(r, p.get("s", "")))
					"list_del":
						if idx >= 0 and idx < arr.size():
							arr.remove_at(idx)
					"list_clear":
						arr.clear()
					"list_set":
						if idx >= 0 and idx < arr.size():
							arr[idx] = _val(r, p.get("s", ""))
	return false


func _start_move(r: Robot, dir: Vector2, dist: float) -> bool:
	if absf(dist) < 0.01:
		return false
	if dist < 0.0:
		dir = -dir
		dist = -dist
	r.action = {"k": "move", "v": dir, "rem": minf(dist, 3000.0)}
	return true


func _start_turn(r: Robot, deg: float) -> bool:
	if absf(deg) < 0.01:
		return false
	r.action = {"k": "turn", "rem": clampf(deg, -3600.0, 3600.0)}
	return true


## Valeur d'un champ numerique : un nombre, une variable, ou x / y / direction / vie / energie.
func _num(r: Robot, s) -> float:
	if s is Dictionary:   # bloc rond : variable ou calcul
		match str(s.get("t", "")):
			"item", "len", "list", "join": return _to_num(_val(r, s))
			"enemy_shot", "ally_shot": return float(_shooter_index(r, s["t"] == "ally_shot"))
			"var": return _num(r, s.get("v", ""))
			"add": return _num(r, s.get("a", "")) + _num(r, s.get("b", ""))
			"sub": return _num(r, s.get("a", "")) - _num(r, s.get("b", ""))
			"mul": return _num(r, s.get("a", "")) * _num(r, s.get("b", ""))
			"div":
				var d := _num(r, s.get("b", ""))
				return 0.0 if absf(d) < 1e-9 else _num(r, s.get("a", "")) / d
		return 0.0
	var t := str(s).strip_edges().replace(",", ".")
	if t.is_valid_float():
		return t.to_float()
	match t.to_lower():
		"x": return r.pos.x
		"y": return Maps.SIZE - r.pos.y
		"direction": return r.ang
		"vie": return r.hp
		"energie", "énergie": return r.energy
		"sac": return float(bag_size(r))
		"bois", "pierre", "nourriture", "eau": return float(r.stock.get(t.to_lower(), 0))
		"métal", "metal": return float(r.stock.get("métal", 0))
		"mon numéro": return float(r.num)
	return float(r.vars.get(t, 0.0))


## Valeur d'une case : nombre ou texte (element de liste, nom d'ennemi...).
func _val(r: Robot, v) -> Variant:
	if v is Dictionary:
		match str(v.get("t", "")):
			"item":
				var arr := _list(r, str(v.get("l", "")))
				var i := int(_num(r, v.get("a", "1"))) - 1
				return arr[i] if i >= 0 and i < arr.size() else ""
			"len":
				return float(_list(r, str(v.get("l", ""))).size())
			"join":   # texte + texte, comme Scratch
				return (_text(r, v.get("a", "")) + _text(r, v.get("b", ""))).substr(0, 200)
			"list":
				var parts: PackedStringArray = []
				for x in _list(r, str(v.get("l", ""))):
					parts.append(fmt_num(x) if x is float else str(x))
				return " ".join(parts)
		return _num(r, v)
	var t := str(v).strip_edges()
	var tn := t.replace(",", ".")
	if tn.is_valid_float():
		return tn.to_float()
	if ["x", "y", "direction", "vie", "energie", "énergie", "sac", "metal", "mon numéro"].has(t.to_lower()) or RESOURCES.has(t.to_lower()) or r.vars.has(t):
		return _num(r, t)
	return t.substr(0, 60)


static func _to_num(x) -> float:
	if x is float or x is int:
		return float(x)
	var t := str(x).strip_edges().replace(",", ".")
	return t.to_float() if t.is_valid_float() else 0.0


## Deux valeurs egales ? (nombres, sinon textes sans tenir compte des majuscules)
static func _same(a, b) -> bool:
	var na := a is float or str(a).replace(",", ".").is_valid_float()
	var nb := b is float or str(b).replace(",", ".").is_valid_float()
	if na and nb:
		return absf(_to_num(a) - _to_num(b)) < 0.0001
	return str(a).to_lower() == str(b).to_lower()


## Les ennemis (ou les allies) de r, dans l'ordre des listes "ennemis" / "alliés".
func _group(r: Robot, allies: bool) -> Array:
	var out: Array = []
	if mode != "combat":
		return out
	for o in robots:
		if o == r:
			continue
		var ok: bool = _is_enemy(r, o) if not allies else (not o.dummy and o.team == r.team)
		if ok:
			out.append(o)
	return out


## Numero (dans la liste ennemis / alliés) de celui dont le tir est en vol (le plus recent), 0 sinon.
func _shooter_index(r: Robot, allies: bool) -> int:
	var group := _group(r, allies)
	var best = null
	var bt := -1.0
	for sh in shots:
		if group.has(sh["o"]) and float(sh.get("t", 0.0)) >= bt:
			bt = float(sh.get("t", 0.0))
			best = sh["o"]
	return group.find(best) + 1 if best != null else 0


## Une liste : celles du robot (ennemis, vie des ennemis...) ou celles de l'eleve.
func _list(r: Robot, name: String) -> Array:
	if not BlockDefs.BUILTIN_LISTS.has(name):
		return r.lists.get(name, [])
	var out: Array = []
	if name == "habitants" or name == "soldats":
		for h in _home(r).helpers:
			if h.role + "s" == name:
				out.append(float(h.num))
		return out
	for o in _group(r, name.ends_with("alliés")):
		if name.begins_with("vie"):
			out.append(float(ceil(o.hp)) if o.alive else 0.0)
		elif name.begins_with("énergie"):
			out.append(float(int(o.energy)))
		else:
			out.append(o.name)
	return out


## Texte a ecrire / dire : le texte tape, ou la valeur d'un bloc rond (variable, calcul).
func _text(r: Robot, v) -> String:
	if v is Dictionary:
		var x = _val(r, v)
		return fmt_num(x) if x is float else str(x)
	return str(v).substr(0, 60)


static func fmt_num(f: float) -> String:
	if absf(f - roundf(f)) < 0.0001:
		return str(int(roundf(f)))
	return str(snappedf(f, 0.01))


func _lists_out(r: Robot) -> Dictionary:
	var out := {}
	for k in r.lists:
		out[k] = (r.lists[k] as Array).slice(0, 30)
	return out


func _vars_out(r: Robot) -> Dictionary:
	var out := {}
	for k in r.vars:
		out[k] = snappedf(float(r.vars[k]), 0.01)
	return out


## Bloc hexagonal (capteur, comparaison, et / ou / non). Case vide = faux.
func _cond(r: Robot, c) -> bool:
	c = BlockDefs.conv_cond(c)
	if not (c is Dictionary):
		return false
	match str(c.get("t", "")):
		"lt": return _num(r, c.get("a", "")) < _num(r, c.get("b", ""))
		"gt": return _num(r, c.get("a", "")) > _num(r, c.get("b", ""))
		"eq": return _same(_val(r, c.get("a", "")), _val(r, c.get("b", "")))
		"has":
			var want = _val(r, c.get("a", ""))
			for x in _list(r, str(c.get("l", ""))):
				if _same(x, want):
					return true
			return false
		"and": return _cond(r, c.get("a")) and _cond(r, c.get("b"))
		"or": return _cond(r, c.get("a")) or _cond(r, c.get("b"))
		"not": return not _cond(r, c.get("a"))
		"enemy_fires": return _shooter_index(r, false) > 0
		"ally_fires": return _shooter_index(r, true) > 0
		"sense", "sense_d":
			var w := str(c.get("w", "mur"))
			var z := clampi(int(c.get("z", 0)), 0, BlockDefs.ZONE_ON)
			if c["t"] == "sense_d":
				z = clampi(z | 1, 1, BlockDefs.ZONE_VISIBLE - 1)
			if z == BlockDefs.ZONE_VISIBLE:
				return _visible(r, w)
			if z == BlockDefs.ZONE_ON:
				return _on(r, w)
			var just := z % 2 == 0
			var gap := JUST_GAP if just else (ENEMY_GAP if w == "ennemi" else FAR_GAP)
			if c["t"] == "sense_d":
				gap = maxf(0.0, _num(r, c.get("d", 0)))
			var angle: float
			if z / 2 < 4:
				angle = r.ang + [0.0, 180.0, -90.0, 90.0][z / 2]   # par rapport au robot
			else:
				angle = -90.0 if z / 2 == 4 else 90.0              # haut / bas de l'ecran
			return _sense(r, w, angle, gap)
	return false


# ---------------------------------------------------------------- capteurs

func _sense(r: Robot, what: String, angle_deg: float, max_gap: float) -> bool:
	var d := Vector2.from_angle(deg_to_rad(angle_deg))
	match what:
		"mur":
			for w in map["walls"]:
				if _ray_rect(r.pos, d, w, max_gap):
					return true
		"trou":
			for h in map["holes"]:
				if _ray_rect(r.pos, d, h, max_gap):
					return true
		"obstacle":
			for c in map["rocks"]:
				if _ray_circle(r.pos, d, c, ROCK_R + R, max_gap):
					return true
		"arbre", "rocher", "buisson", "mine", "lac":
			for t in sources:
				if t["k"] == what and t["w"] != 0 and _ray_circle(r.pos, d, t["p"], SOURCES[what]["r"] + R, max_gap):
					return true
		"hopital":
			for h in map["hospitals"]:
				if _ray_rect(r.pos, d, h, max_gap):
					return true
		"ennemi", "allie":
			for o in robots:
				if o != r and o.alive and not o.finished and _is_kind(r, o, what):
					if _ray_circle(r.pos, d, o.pos, R + SHOT_R, max_gap) and _line_clear(r.pos, o.pos):
						return true
	return false


func _is_kind(r: Robot, o: Robot, what: String) -> bool:
	if mode == "race":
		return false
	if what == "ennemi":
		return _is_enemy(r, o)
	return not o.dummy and not r.dummy and o.team == r.team


## Zone "sur la case" : le robot est dessus / au contact.
func _on(r: Robot, what: String) -> bool:
	match what:
		"hopital": return _on_hospital(r)
		"trou":
			for h in map["holes"]:
				if h.has_point(r.pos):
					return true
		"obstacle":
			for c in map["rocks"]:
				if r.pos.distance_to(c) < R + ROCK_R + 2.0:
					return true
		"arbre", "rocher", "buisson", "mine", "lac":
			for t in sources:
				if t["k"] == what and r.pos.distance_to(t["p"]) <= reach(what):
					return true
		"mur":
			for w in map["walls"]:
				if _rect_dist(r.pos, w) < R + 2.0:
					return true
		"ennemi", "allie":
			for o in robots:
				if o != r and o.alive and _is_kind(r, o, what) and r.pos.distance_to(o.pos) < R * 2.0 + 4.0:
					return true
	return false


## Aucun mur entre a et b ? (les murs cachent les ennemis)
func _line_clear(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 4.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		for w in map["walls"]:
			if w.has_point(p):
				return false
	return true


func _is_enemy(a: Robot, b: Robot) -> bool:
	return mode != "race" and (a.team != b.team or a.dummy or b.dummy)


## Un robot (cercle de rayon R) qui avance depuis o dans la direction d
## touche-t-il le rectangle avant d'avoir parcouru max_gap ?
func _ray_rect(o: Vector2, d: Vector2, rect: Rect2, max_gap: float) -> bool:
	var g := rect.grow(R)
	if g.has_point(o):
		# deja au contact : on regarde si le rectangle est bien de ce cote
		var cp := Vector2(clampf(o.x, rect.position.x, rect.end.x), clampf(o.y, rect.position.y, rect.end.y))
		var v := cp - o
		if v.length() < 0.01:
			return true
		return v.normalized().dot(d) > 0.5
	var tmin := -INF
	var tmax := INF
	for axis in 2:
		var oa: float = o[axis]
		var da: float = d[axis]
		var lo: float = g.position[axis]
		var hi: float = g.end[axis]
		if absf(da) < 1e-9:
			if oa < lo or oa > hi:
				return false
		else:
			var t1 := (lo - oa) / da
			var t2 := (hi - oa) / da
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return false
	return tmin >= 0.0 and tmin <= max_gap


func _ray_circle(o: Vector2, d: Vector2, c: Vector2, rr: float, max_gap: float) -> bool:
	var oc := c - o
	var t := oc.dot(d)
	if t <= 0.0:
		return false
	var perp2 := oc.length_squared() - t * t
	if perp2 > rr * rr:
		return false
	var gap := t - sqrt(rr * rr - perp2)
	return gap <= max_gap


# ---------------------------------------------------------------- actions

func _progress(r: Robot, dt: float) -> void:
	var a := r.action
	var f := r.speed_factor
	match a["k"]:
		"move":
			var step := minf(a["rem"], SPEED * f * dt)
			var np: Vector2 = r.pos + a["v"] * step
			if _blocked(r, r.pos, np, false):
				r.action = {}
				_check_finish(r)
				return
			r.pos = np
			a["rem"] -= step
			if _check_hole(r) or _check_finish(r):
				return
			if a["rem"] <= 0.001:
				r.action = {}
		"turn":
			var s := minf(absf(a["rem"]), TURN_SPEED * f * dt) * signf(a["rem"])
			r.ang = wrapf(r.ang + s, -180.0, 180.0)
			a["rem"] -= s
			if absf(a["rem"]) < 0.001:
				r.action = {}
		"jump":
			a["t"] += dt
			var k := clampf(a["t"] / a["dur"], 0.0, 1.0)
			var np: Vector2 = a["from"].lerp(a["to"], k)
			if _blocked(r, r.pos, np, true):
				r.jump_h = 0.0
				r.action = {}
				_check_finish(r)
				_check_hole(r)
				return
			r.pos = np
			r.jump_h = sin(k * PI)
			if _check_finish(r):
				return
			if k >= 1.0:
				r.jump_h = 0.0
				r.action = {}
				_check_hole(r)
		"wait":
			a["t"] -= dt
			if a["t"] <= 0.0:
				r.action = {}
		"wait_until":
			if _cond(r, a["c"]):
				r.action = {}
		"harvest":
			a["t"] -= dt
			if a["t"] <= 0.0:
				r.action = {}
				var t = _source_near(r)
				if t != null and bag_size(r) < BAG_MAX:
					var res: String = SOURCES[t["k"]]["res"]
					r.cargo[res] = int(r.cargo.get(res, 0)) + 1
					if t["w"] > 0:
						t["w"] -= 1
						if t["w"] == 0:
							t["t"] = SOURCES[t["k"]]["regrow"]
		"goto":
			_progress_goto(r, a, dt)
		"repair":
			if r.hp >= MAX_HP or not _on_hospital(r):
				r.action = {}
		"aim":
			var e: Robot = _nearest_enemy(r, true)
			a["life"] -= dt
			if e == null or a["life"] <= 0.0 or r.shield:
				r.action = {}
				return
			var want := rad_to_deg((e.pos - r.pos).angle())
			if _turn_toward(r, want, dt):
				_fire(r)
				r.action = {"k": "wait", "t": SHOOT_TIME}
		"fall":
			a["t"] -= dt
			if a["t"] <= 0.0:
				_reset_robot(r)   # retour au depart, le programme recommence
		_:
			r.action = {}


func _rect_dist(p: Vector2, rect: Rect2) -> float:
	return p.distance_to(Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y)))


## Bloque si le robot entre (davantage) dans un mur, un rocher ou un autre robot.
func _blocked(r: Robot, old: Vector2, new: Vector2, walls_only: bool) -> bool:
	for w in map["walls"]:
		var dn := _rect_dist(new, w)
		if dn < R and dn < _rect_dist(old, w) - 1e-6:
			return true
	if walls_only or r.jump_h > 0.0:
		return false
	for c in map["rocks"]:
		var dn: float = new.distance_to(c)
		if dn < R + ROCK_R and dn < old.distance_to(c) - 1e-6:
			return true
	for t in sources:
		var dn: float = new.distance_to(t["p"])
		var sr: float = SOURCES[t["k"]]["r"]
		if dn < R + sr and dn < old.distance_to(t["p"]) - 1e-6:
			return true
	if mode == "combat":
		for o in robots:
			if o != r and o.alive:
				var dn: float = new.distance_to(o.pos)
				if dn < R + R and dn < old.distance_to(o.pos) - 1e-6:
					return true
	return false


func _check_hole(r: Robot) -> bool:
	if mode != "race" or r.jump_h > 0.0:
		return false
	for h in map["holes"]:
		if h.grow(4.0).has_point(r.pos):
			r.falling = true
			r.falls += 1
			r.stack = []
			r.action = {"k": "fall", "t": FALL_TIME}
			return true
	return false


func _check_finish(r: Robot) -> bool:
	if mode != "race" or r.finished:
		return false
	var checkpoints: Array = map["checkpoints"]
	if r.checkpoint < checkpoints.size():
		var next: Rect2 = checkpoints[r.checkpoint]
		if next.has_point(r.pos):
			r.checkpoint += 1
	var finish: Rect2 = map["finish"]
	if r.checkpoint == checkpoints.size() and finish.has_area() and _rect_dist(r.pos, finish) <= R:
		r.finished = true
		r.finish_time = time
		r.action = {}
		r.jump_h = 0.0
		return true
	return false


func _fire(r: Robot) -> void:
	r.shoot_t = SHOT_ANIMATION_TIME
	var d := Vector2.from_angle(deg_to_rad(r.ang))
	shots.append({"p": r.pos + d * (R + 4.0), "v": d * SHOT_SPEED, "o": r, "life": 1.6, "t": time})


func _tick_shots() -> void:
	for i in range(shots.size() - 1, -1, -1):
		var s: Dictionary = shots[i]
		var hit := false
		for sub in 3:
			s["p"] += s["v"] * (DT / 3.0)
			for w in map["walls"]:
				if w.has_point(s["p"]):
					hit = true
					break
			if hit:
				break
			for o in robots:
				if o.alive and o != s["o"] and _is_enemy(s["o"], o) and o.jump_h < 0.3 \
						and o.pos.distance_to(s["p"]) < R + SHOT_R:
					_hit(o, s["o"])
					hit = true
					break
			if hit:
				break
		s["life"] -= DT
		if hit or s["life"] <= 0.0:
			shots.remove_at(i)


func _hit(o: Robot, shooter: Robot) -> void:
	if o.shield:
		o.energy = maxf(0.0, o.energy - SHIELD_HIT)
		return
	o.hp -= SHOT_DMG
	if o.hp <= 0.0:
		o.hp = 0.0
		o.alive = false
		o.shield = false
		o.action = {}
		o.respawn_t = RESPAWN_TIME
		o.deaths += 1
		if not shooter.dummy:
			shooter.kills += 1


# ---------------------------------------------------------------- sorties

## Infos fixes envoyees une fois au debut de la partie.
func meta() -> Array:
	var out: Array = []
	for r in robots:
		out.append({"id": r.id, "name": r.name, "team": r.team, "color": r.color.to_html(false),
			"dummy": r.dummy, "sf": r.speed_factor, "nb": r.block_count})
	return out


## Etat courant, envoye ~15 fois par seconde.
func snapshot() -> Dictionary:
	var rs: Array = []
	var has_checkpoints: bool = not map.get("checkpoints", []).is_empty()
	for r in robots:
		var fl := 0
		if r.alive: fl |= 1
		if r.shield: fl |= 2
		if r.jump_h > 0.0: fl |= 4
		if r.finished: fl |= 8
		if r.falling: fl |= 16
		var ak := str(r.action.get("k", ""))
		if ak == "move" or ak == "jump" or ak == "goto": fl |= 32
		if r.shoot_t > 0.0: fl |= 64
		var jp := 0.0
		var move_ang: float = r.ang
		if ak == "move" or ak == "goto":
			var direction: Vector2 = r.action["v"]
			move_ang = rad_to_deg(direction.angle())
		if ak == "jump":
			jp = clampf(r.action["t"] / r.action["dur"], 0.0, 1.0)
		rs.append([snappedf(r.pos.x, 0.1), snappedf(r.pos.y, 0.1), snappedf(r.ang, 0.1), int(ceil(r.hp)), fl,
			int(r.energy), r.cur_blocks, r.kills, snappedf(r.jump_h, 0.01), r.deaths,
			snappedf(r.finish_time, 0.01), r.falls, r.speed_factor, snappedf(jp, 0.01),
			snappedf(move_ang, 0.1), snappedf(r.shoot_t, 0.001), bag_size(r), r.stock.duplicate(),
			r.say, _vars_out(r), r.log, _lists_out(r)])
		if has_checkpoints:
			rs.back().append(r.checkpoint)
	var ss: Array = []
	var shot_angles: Array = []
	for s in shots:
		ss.append(Vector2(snappedf(s["p"].x, 0.1), snappedf(s["p"].y, 0.1)))
		var velocity: Vector2 = s["v"]
		shot_angles.append(snappedf(rad_to_deg(velocity.angle()), 0.1))
	return {"ph": phase, "cd": countdown, "t": time, "tl": maxf(0.0, duration - time), "r": rs, "s": ss,
		"sa": shot_angles, "tr": sources.map(func(t: Dictionary) -> int: return int(t["w"])),
		"h": _helpers_out(), "b": _buildings_out()}


## Habitants et soldats : [x, y, angle, n° du joueur, soldat ?, sac, bulle, numero]
func _helpers_out() -> Array:
	var out: Array = []
	for h in helpers:
		out.append([snappedf(h.pos.x, 0.1), snappedf(h.pos.y, 0.1), snappedf(h.ang, 0.1),
			robots.find(_home(h)), 1 if h.role == "soldat" else 0, bag_size(h), h.say, h.num])
	return out


## Batiments : [n° du joueur, genre, x, y]
func _buildings_out() -> Array:
	var out: Array = []
	for i in robots.size():
		for bd in robots[i].buildings:
			out.append([i, bd["k"], snappedf(bd["p"].x, 0.1), snappedf(bd["p"].y, 0.1)])
	return out


## Classement final. ranking : [{id, name, team, txt}] ; teams : [{team, name, score}]
func results() -> Dictionary:
	var list: Array = []
	for r in robots:
		if not r.dummy:
			list.append(r)
	var ranking: Array = []
	var team_scores := {}
	if mode == "race":
		list.sort_custom(func(a: Robot, b: Robot) -> bool:
			if a.finished != b.finished:
				return a.finished
			if a.finished:
				return a.finish_time < b.finish_time
			if a.checkpoint != b.checkpoint:
				return a.checkpoint > b.checkpoint
			var checkpoints: Array = map["checkpoints"]
			var target: Rect2 = checkpoints[a.checkpoint] if a.checkpoint < checkpoints.size() else map["finish"]
			return _rect_dist(a.pos, target) < _rect_dist(b.pos, target))
		var n := list.size()
		for i in n:
			var r: Robot = list[i]
			var entry := {"id": r.id, "name": r.name, "team": r.team, "txt": "pas arrivé"}
			if r.finished:
				entry["txt"] = "%.2f s" % r.finish_time
				entry["time"] = r.finish_time
			ranking.append(entry)
			team_scores[r.team] = team_scores.get(r.team, 0) + (n - i)
	elif mode == "harvest":
		list.sort_custom(func(a: Robot, b: Robot) -> bool:
			if a.finished != b.finished:
				return a.finished
			if a.finished:
				return a.finish_time < b.finish_time
			return stock_total(a) > stock_total(b))
		var n := list.size()
		for i in n:
			var r: Robot = list[i]
			var txt := ("objectif atteint en %.2f s" % r.finish_time) if r.finished else "%d ressource(s) rapportée(s)" % stock_total(r)
			ranking.append({"id": r.id, "name": r.name, "team": r.team, "txt": txt})
			team_scores[r.team] = team_scores.get(r.team, 0) + stock_total(r)
	else:
		list.sort_custom(func(a: Robot, b: Robot) -> bool:
			if a.kills != b.kills:
				return a.kills > b.kills
			return a.deaths < b.deaths)
		for r in list:
			ranking.append({"id": r.id, "name": r.name, "team": r.team,
				"txt": "%d robot(s) détruit(s), %d fois détruit" % [r.kills, r.deaths]})
			team_scores[r.team] = team_scores.get(r.team, 0) + r.kills
	var teams: Array = []
	for t in team_scores:
		var tn := str(team_names[t]) if t < team_names.size() else "Équipe %d" % (t + 1)
		teams.append({"team": t, "name": tn, "score": team_scores[t]})
	teams.sort_custom(func(a, b) -> bool: return a["score"] > b["score"])
	return {"ranking": ranking, "teams": teams, "mode": mode}


# ---------------------------------------------------------------- pilote auto

## Capteur "visible" : dans n'importe quelle direction, sans limite (les murs cachent les ennemis).
func _visible(r: Robot, what: String) -> bool:
	match what:
		"ennemi": return _nearest_enemy(r, true) != null
		"allie":
			for o in robots:
				if o != r and o.alive and _is_kind(r, o, "allie") and _line_clear(r.pos, o.pos):
					return true
			return false
		"hopital": return mode == "combat" and not map["hospitals"].is_empty()
		"mur": return true
		"obstacle": return not map["rocks"].is_empty()
		"arbre", "rocher", "buisson", "mine", "lac": return _nearest_source(r, what) != null
		"trou": return not map["holes"].is_empty()
	return false


func _nearest_enemy(r: Robot, visible_only: bool) -> Robot:
	var best: Robot = null
	var bd := INF
	for o in robots:
		if o != r and o.alive and not o.finished and _is_enemy(r, o):
			var d: float = r.pos.distance_to(o.pos)
			if d < bd and (not visible_only or _line_clear(r.pos, o.pos)):
				best = o
				bd = d
	return best


func _on_hospital(r: Robot) -> bool:
	if mode != "combat":
		return false
	for h in map["hospitals"]:
		if h.has_point(r.pos):
			return true
	return false


## Tourne vers l'angle voulu ; renvoie true quand le robot y est.
func _turn_toward(r: Robot, want: float, dt: float) -> bool:
	var diff := wrapf(want - r.ang, -180.0, 180.0)
	var s := TURN_SPEED * r.speed_factor * dt
	if absf(diff) <= s:
		r.ang = wrapf(want, -180.0, 180.0)
		return true
	r.ang = wrapf(r.ang + s * signf(diff), -180.0, 180.0)
	return false


func _goto_target(r: Robot, dest: String):
	match dest:
		"hopital":   # son hopital = son point de depart
			if mode != "combat":
				return null
			var best = null
			for h in map["hospitals"]:
				if h.has_point(r.spawn_pos):
					return r.spawn_pos
				var c: Vector2 = h.get_center()
				if best == null or r.pos.distance_to(c) < r.pos.distance_to(best):
					best = c
			return best   # depart hors d'un hopital : le plus proche
		"ennemi":
			var e: Robot = _nearest_enemy(r, false)
			return e.pos if e != null else null
		"centre":
			return Vector2(Maps.SIZE / 2.0, Maps.SIZE / 2.0)
		"arbre", "rocher", "buisson", "mine", "lac":
			var t = _nearest_source(r, dest)
			return t["p"] if t != null else null
		"base":
			var dp: Rect2 = map["depot"]
			return dp.get_center() if dp.has_area() else null
	return null


func _goto_arrived(r: Robot, dest: String, target: Vector2) -> bool:
	match dest:
		"hopital":
			return r.pos.distance_to(target) < 8.0
		"ennemi":
			return r.pos.distance_to(target) < R * 2.0 + 60.0 and _line_clear(r.pos, target)
		"arbre", "rocher", "buisson", "mine", "lac":
			return r.pos.distance_to(target) < reach(dest) - 4.0
		"base":
			return _on_depot(r)
	return r.pos.distance_to(target) < 8.0


func _start_goto(r: Robot, dest: String, repair: bool) -> bool:
	var t = _goto_target(r, dest)
	if t == null or _goto_arrived(r, dest, t):
		if repair and _on_hospital(r):
			r.action = {"k": "repair"}
			return true
		return false
	r.action = {"k": "goto", "d": dest, "repair": repair, "path": [], "replan": 0.0,
		"life": GOTO_LIFE, "v": Vector2.from_angle(deg_to_rad(r.ang))}
	return true


func _progress_goto(r: Robot, a: Dictionary, dt: float) -> void:
	var t = _goto_target(r, a["d"])
	a["life"] -= dt
	if t == null or a["life"] <= 0.0:
		r.action = {}
		return
	if _goto_arrived(r, a["d"], t):
		r.action = {"k": "repair"} if a["repair"] else {}
		return
	a["replan"] -= dt
	var path: Array = a["path"]
	if a["replan"] <= 0.0 or path.is_empty():
		path = _nav_path(r.pos, t)
		a["path"] = path
		a["replan"] = 0.5
	while path.size() > 1 and r.pos.distance_to(path[0]) < 6.0:
		path.pop_front()
	if path.is_empty():
		r.action = {}
		return
	var wp: Vector2 = path[0]
	var dir := (wp - r.pos).normalized()
	a["v"] = dir
	if not _turn_toward(r, rad_to_deg(dir.angle()), dt) and absf(wrapf(rad_to_deg(dir.angle()) - r.ang, -180.0, 180.0)) > 60.0:
		return   # tourne d'abord sur place
	var step := minf(r.pos.distance_to(wp), SPEED * r.speed_factor * dt)
	var np: Vector2 = r.pos + dir * step
	if _blocked(r, r.pos, np, false):
		return   # quelqu'un gene : on attend
	r.pos = np


func _nav_build() -> void:
	_nav_n = int(Maps.SIZE / NAV_CELL)
	_nav.resize(_nav_n * _nav_n)
	for y in _nav_n:
		for x in _nav_n:
			var c := Vector2((x + 0.5) * NAV_CELL, (y + 0.5) * NAV_CELL)
			var b := 0
			for w in map["walls"]:
				if _rect_dist(c, w) < R + 2.0:
					b = 1
			for h in map["holes"]:
				if _rect_dist(c, h) < R:
					b = 1
			for k in map["rocks"]:
				if c.distance_to(k) < R + ROCK_R + 2.0:
					b = 1
			for k in map["sources"]:
				if c.distance_to(k[1]) < R + float(SOURCES[k[0]]["r"]) + 2.0:
					b = 1
			_nav[y * _nav_n + x] = b


func _nav_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / NAV_CELL), 0, _nav_n - 1), clampi(int(p.y / NAV_CELL), 0, _nav_n - 1))


func _nav_free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _nav_n and c.y < _nav_n and _nav[c.y * _nav_n + c.x] == 0


## Ligne droite sans case bloquee ?
func _nav_line(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 6.0) + 1
	for i in range(1, n + 1):
		if not _nav_point_free(a.lerp(b, float(i) / n)):
			return false
	return true


## Le robot peut-il se trouver a ce point (sans toucher mur, trou, rocher, arbre) ?
func _nav_point_free(p: Vector2) -> bool:
	for w in map["walls"]:
		if _rect_dist(p, w) < R + 1.0:
			return false
	for h in map["holes"]:
		if _rect_dist(p, h) < R:
			return false
	for k in map["rocks"]:
		if p.distance_to(k) < R + ROCK_R + 1.0:
			return false
	for k in map["sources"]:
		if p.distance_to(k[1]) < R + float(SOURCES[k[0]]["r"]) + 1.0:
			return false
	return true


## Chemin (A*) de a vers b en evitant murs, trous et rochers. Renvoie des points de passage.
func _nav_path(a: Vector2, b: Vector2) -> Array:
	if _nav_n == 0:
		_nav_build()
	if _nav_line(a, b):
		return [b]
	var start := _nav_cell(a)
	var goal := _nav_cell(b)
	if not _nav_free(goal):
		# but dans un mur : la case libre la plus proche
		var bestd := INF
		var g0 := goal
		for y in range(maxi(0, g0.y - 4), mini(_nav_n, g0.y + 5)):
			for x in range(maxi(0, g0.x - 4), mini(_nav_n, g0.x + 5)):
				var c := Vector2i(x, y)
				var cd := Vector2((x + 0.5) * NAV_CELL, (y + 0.5) * NAV_CELL).distance_to(b) + a.distance_to(Vector2((x + 0.5) * NAV_CELL, (y + 0.5) * NAV_CELL)) * 0.01
				if _nav_free(c) and cd < bestd:
					bestd = cd
					goal = c
	var n := _nav_n
	var gs := PackedFloat32Array()
	gs.resize(n * n)
	gs.fill(INF)
	var from := PackedInt32Array()
	from.resize(n * n)
	from.fill(-1)
	var si := start.y * n + start.x
	var gi := goal.y * n + goal.x
	gs[si] = 0.0
	var open: Array = [si]
	var found := false
	var guard := 0
	while not open.is_empty() and guard < n * n * 2:
		guard += 1
		var bi := 0
		var bf := INF
		for k in open.size():
			var id: int = open[k]
			var f: float = gs[id] + Vector2(id % n - goal.x, id / n - goal.y).length()
			if f < bf:
				bf = f
				bi = k
		var cur: int = open[bi]
		open.remove_at(bi)
		if cur == gi:
			found = true
			break
		var cx := cur % n
		var cy := cur / n
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nc := Vector2i(cx + dx, cy + dy)
				if not _nav_free(nc):
					continue
				if dx != 0 and dy != 0 and (not _nav_free(Vector2i(cx + dx, cy)) or not _nav_free(Vector2i(cx, cy + dy))):
					continue   # pas de coin coupe
				var ni := nc.y * n + nc.x
				var g: float = gs[cur] + (1.4142 if dx != 0 and dy != 0 else 1.0)
				if g < gs[ni]:
					gs[ni] = g
					from[ni] = cur
					if not open.has(ni):
						open.append(ni)
	if not found:
		return [b]
	var cells: Array = []
	var c := gi
	while c != si and c >= 0:
		cells.push_front(Vector2((c % n + 0.5) * NAV_CELL, (c / n + 0.5) * NAV_CELL))
		c = from[c]
	if _nav_free(_nav_cell(b)):
		cells.append(b)
	# raccourcis : on saute les points visibles en ligne droite
	var out: Array = []
	var pos := a
	var i := 0
	while i < cells.size():
		var j := cells.size() - 1
		while j > i and not _nav_line(pos, cells[j]):
			j -= 1
		out.append(cells[j])
		pos = cells[j]
		i = j + 1
	return out


# ---------------------------------------------------------------- recolte

## Le robot du joueur (lui-meme, ou celui de cet habitant / soldat).
static func _home(r: Robot) -> Robot:
	if r.owner_ref != null:
		var o = r.owner_ref.get_ref()
		if o != null:
			return o
	return r


func _count_buildings(r: Robot, kind: String) -> int:
	var n := 0
	for bd in _home(r).buildings:
		if bd["k"] == kind:
			n += 1
	return n


func _count_role(r: Robot, role: String) -> int:
	var n := 0
	for h in _home(r).helpers:
		if h.role == role:
			n += 1
	return n


## Paie avec les ressources de la base ; sinon le robot dit ce qui manque.
func _pay(r: Robot, cost: Dictionary, what: String) -> bool:
	var st: Dictionary = r.stock
	var missing: PackedStringArray = []
	for k in cost:
		var lack := int(cost[k]) - int(st.get(k, 0))
		if lack > 0:
			missing.append("%d %s" % [lack, k])
	if not missing.is_empty():
		_tell(r, "Pour %s, il manque : %s" % [what, ", ".join(missing)])
		return false
	for k in cost:
		st[k] = int(st[k]) - int(cost[k])
	return true


func _tell(r: Robot, txt: String) -> void:
	r.say = txt
	r.say_t = 2.0


## Cree un habitant ou un soldat a la base (le robot doit y etre).
func _new_helper(r: Robot, role: String) -> void:
	var home := _home(r)
	if not _on_depot(r):
		_tell(r, "Je dois être à la base.")
		return
	if home.helpers.size() >= MAX_HELPERS:
		_tell(r, "Il y a déjà trop de monde !")
		return
	if role == "habitant" and _count_role(r, "habitant") >= _count_buildings(r, "maison"):
		_tell(r, "Il faut une maison de plus pour un nouvel habitant.")
		return
	if role == "soldat" and _count_role(r, "soldat") >= SOLDATS_PER_BARRACK * _count_buildings(r, "caserne"):
		_tell(r, "Il faut une caserne pour entraîner des soldats.")
		return
	if not _pay(r, HABITANT_COST if role == "habitant" else SOLDAT_COST,
			"un habitant" if role == "habitant" else "un soldat"):
		return
	var h := Robot.new()
	h.owner_ref = weakref(home)
	h.role = role
	h.num = _count_role(r, role) + 1
	h.id = "%s/%s%d" % [home.id, role, h.num]
	h.name = "%s %d" % [role, h.num]
	h.team = home.team
	h.color = home.color
	h.stock = home.stock      # meme Dictionary : la base est partagee
	h.thread_src = home.get_meta("habitant_src" if role == "habitant" else "soldat_src", [])
	h.speed_factor = home.speed_factor
	h.spawn_pos = map["depot"].get_center() + Vector2(((h.num - 1) % 3) * 25.0 - 25.0, ((h.num - 1) / 3 % 3) * 25.0 - 25.0)
	h.spawn_ang = home.ang
	_reset_robot(h)
	home.helpers.append(h)
	helpers.append(h)


## Fermes : de la nourriture arrive toute seule a la base.
func _tick_farms(r: Robot) -> void:
	var n := _count_buildings(r, "ferme")
	if n == 0:
		return
	r.farm_t += DT * n
	while r.farm_t >= FARM_TIME:
		r.farm_t -= FARM_TIME
		r.stock["nourriture"] = int(r.stock.get("nourriture", 0)) + 1
	_check_goal(r)


## Place libre autour de la base pour un nouveau batiment.
func _building_spot(home: Robot) -> Vector2:
	var dp: Rect2 = map["depot"]
	var c := dp.get_center()
	var taken: Array = []
	for r in robots:
		for bd in r.buildings:
			taken.append(bd["p"])
	for ring in range(1, 8):
		var rad := maxf(dp.size.x, dp.size.y) / 2.0 + 45.0 * ring
		var steps := 8 * ring
		for i in steps:
			var p := c + Vector2.from_angle(TAU * i / steps) * rad
			if p.x < 30 or p.y < 30 or p.x > Maps.SIZE - 30 or p.y > Maps.SIZE - 30:
				continue
			var ok := true
			for q in taken:
				if p.distance_to(q) < 50.0:
					ok = false
			for w in map["walls"]:
				if _rect_dist(p, w) < 24.0:
					ok = false
			for t in map["sources"]:
				if p.distance_to(t[1]) < float(SOURCES[t[0]]["r"]) + 26.0:
					ok = false
			if ok:
				return p
	return c


## La source (non vide) la plus proche, ou null. kind "" : n'importe laquelle.
func _nearest_source(r: Robot, kind: String = ""):
	var best = null
	var bd := INF
	for t in sources:
		if t["w"] != 0 and (kind == "" or t["k"] == kind):
			var d: float = r.pos.distance_to(t["p"]) - float(SOURCES[t["k"]]["r"])
			if d < bd:
				best = t
				bd = d
	return best


## Une source (non vide) a portee, pour recolter, ou null.
func _source_near(r: Robot):
	var t = _nearest_source(r)
	if t != null and r.pos.distance_to(t["p"]) <= reach(t["k"]):
		return t
	return null


## Distance (centre a centre) pour recolter sur cette source.
static func reach(kind: String) -> float:
	return R + float(SOURCES[kind]["r"]) + REACH_GAP


static func bag_size(r: Robot) -> int:
	var n := 0
	for k in r.cargo:
		n += int(r.cargo[k])
	return n


static func stock_total(r: Robot) -> int:
	var n := 0
	for k in r.stock:
		n += int(r.stock[k])
	return n


func _check_goal(r: Robot) -> void:
	var home := _home(r)
	if _goal_met(home) and not home.finished:
		home.finished = true
		home.finish_time = time


## Objectif de la carte : un nombre (de bois) ou {ressource ou batiment: quantite}.
func _goal_met(r: Robot) -> bool:
	var g = map.get("goal", 0)
	if g is Dictionary:
		if g.is_empty():
			return false
		for k in g:
			var have := _count_buildings(r, k) if BUILDINGS.has(k) else int(r.stock.get(k, 0))
			if have < int(g[k]):
				return false
		return true
	return int(g) > 0 and int(r.stock.get("bois", 0)) >= int(g)


func _on_depot(r: Robot) -> bool:
	var dp: Rect2 = map["depot"]
	return dp.has_area() and dp.grow(6.0).has_point(r.pos)
