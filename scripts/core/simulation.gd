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
const HEAL_RATE := 25.0
const JUST_GAP := 30.0         # "juste devant" : a moins de 30 pas
const FAR_GAP := 5000.0        # "devant" : sans limite (plus grand que la carte)
const ENEMY_GAP := 5000.0
const FALL_TIME := 1.5
const COUNTDOWN := 3.0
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
	var kills := 0
	var deaths := 0
	var falls := 0
	var jump_h := 0.0
	var falling := false
	var shoot_t := 0.0


var map: Dictionary = {}
var map_id := ""
var mode := "race"
var duration := 120.0
var speed_bonus := true
var phase := "countdown"   # countdown -> running -> ended
var countdown := COUNTDOWN
var time := 0.0
var robots: Array = []      # Array[Robot]
var shots: Array = []
var team_names: Array = []
var _by_id := {}


func setup(p_map_id: String, p_duration: float, p_speed_bonus: bool = true) -> void:
	map_id = p_map_id
	map = Maps.get_map(p_map_id)
	mode = map["mode"]
	duration = p_duration
	speed_bonus = p_speed_bonus and mode == "race"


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
	program = BlockDefs.runnable(program)
	r.program = program
	r.block_count = BlockDefs.count_blocks(program)
	r.speed_factor = BlockDefs.speed_factor(r.block_count) if speed_bonus else 1.0


## Place les robots et lance le compte a rebours.
func start(skip_countdown: bool = false) -> void:
	_place_all()
	for r in robots:
		_reset_robot(r)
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
	r.stack = [{"l": r.program, "i": 0, "k": "seq"}]


func _place_all() -> void:
	if mode == "race":
		var lanes: Array = map["lanes"]
		var x: float = map["start"].end.x + R + 10.0
		var i := 0
		for r in robots:
			r.spawn_pos = Vector2(x, lanes[i % lanes.size()])
			r.spawn_ang = 0.0
			i += 1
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
	r.shoot_t = 0.0
	r.falling = false
	r.stack = [{"l": r.program, "i": 0, "k": "seq"}]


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
	for r in robots:
		_tick_robot(r)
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
	if r.dummy:
		return
	if not r.action.is_empty():
		_progress(r, DT)
	if r.action.is_empty() and not r.finished and r.alive:
		_run(r)


func _check_end() -> bool:
	if time >= duration:
		return true
	if mode == "race":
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
	var t := str(s).strip_edges().replace(",", ".")
	if t.is_valid_float():
		return t.to_float()
	match t.to_lower():
		"x": return r.pos.x
		"y": return Maps.SIZE - r.pos.y
		"direction": return r.ang
		"vie": return r.hp
		"energie", "énergie": return r.energy
	return float(r.vars.get(t, 0.0))


func _cond(r: Robot, c) -> bool:
	if not (c is Dictionary):
		return false
	var res := false
	var w := str(c.get("w", "mur"))
	if w == "cmp":
		var a := _num(r, c.get("a", "0"))
		var b := _num(r, c.get("b", "0"))
		match str(c.get("o", "<")):
			"<": res = a < b
			">": res = a > b
			_: res = absf(a - b) < 0.0001
	else:
		var z := clampi(int(c.get("z", 0)), 0, 11)
		var just := z % 2 == 0
		var gap := JUST_GAP if just else (ENEMY_GAP if w == "ennemi" else FAR_GAP)
		var angle: float
		if z / 2 < 4:
			angle = r.ang + [0.0, 180.0, -90.0, 90.0][z / 2]   # par rapport au robot
		else:
			angle = -90.0 if z / 2 == 4 else 90.0              # haut / bas de l'ecran
		res = _sense(r, w, angle, gap)
	if c.get("n", false):
		res = not res
	return res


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
		"ennemi":
			for o in robots:
				if o != r and o.alive and not o.finished and _is_enemy(r, o):
					if _ray_circle(r.pos, d, o.pos, R + SHOT_R, max_gap) and _line_clear(r.pos, o.pos):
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
	return a.team != b.team or a.dummy or b.dummy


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
	if _rect_dist(r.pos, map["finish"]) <= R + JUST_GAP + 1.0:
		r.finished = true
		r.finish_time = time
		r.action = {}
		r.jump_h = 0.0
		return true
	return false


func _fire(r: Robot) -> void:
	r.shoot_t = SHOT_ANIMATION_TIME
	var d := Vector2.from_angle(deg_to_rad(r.ang))
	shots.append({"p": r.pos + d * (R + 4.0), "v": d * SHOT_SPEED, "o": r, "life": 1.6})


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
	for r in robots:
		var fl := 0
		if r.alive: fl |= 1
		if r.shield: fl |= 2
		if r.jump_h > 0.0: fl |= 4
		if r.finished: fl |= 8
		if r.falling: fl |= 16
		var ak := str(r.action.get("k", ""))
		if ak == "move" or ak == "jump": fl |= 32
		if r.shoot_t > 0.0: fl |= 64
		var jp := 0.0
		var move_ang: float = r.ang
		if ak == "move":
			var direction: Vector2 = r.action["v"]
			move_ang = rad_to_deg(direction.angle())
		if ak == "jump":
			jp = clampf(r.action["t"] / r.action["dur"], 0.0, 1.0)
		rs.append([snappedf(r.pos.x, 0.1), snappedf(r.pos.y, 0.1), snappedf(r.ang, 0.1), int(ceil(r.hp)), fl,
			int(r.energy), r.cur_block, r.kills, snappedf(r.jump_h, 0.01), r.deaths,
			snappedf(r.finish_time, 0.01), r.falls, r.speed_factor, snappedf(jp, 0.01),
			snappedf(move_ang, 0.1), snappedf(r.shoot_t, 0.001)])
	var ss: Array = []
	var shot_angles: Array = []
	for s in shots:
		ss.append(Vector2(snappedf(s["p"].x, 0.1), snappedf(s["p"].y, 0.1)))
		var velocity: Vector2 = s["v"]
		shot_angles.append(snappedf(rad_to_deg(velocity.angle()), 0.1))
	return {"ph": phase, "cd": countdown, "t": time, "tl": maxf(0.0, duration - time), "r": rs, "s": ss,
		"sa": shot_angles}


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
			return a.pos.x > b.pos.x)
		var n := list.size()
		for i in n:
			var r: Robot = list[i]
			var txt := ("%.2f s" % r.finish_time) if r.finished else "pas arrivé (%d pas)" % int(r.pos.x)
			ranking.append({"id": r.id, "name": r.name, "team": r.team, "txt": txt})
			team_scores[r.team] = team_scores.get(r.team, 0) + (n - i)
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
