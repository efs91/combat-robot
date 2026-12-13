class_name ArenaView
extends Control
## Dessine une carte et les robots a partir des instantanes de la simulation.
## Source : Net.sims[mid] (serveur), ou rien (affiche juste la carte choisie).

var mid := -1
var map_id := "course_1"
var focus_id := ""            # robot de l'eleve (mis en valeur)
var _map: Dictionary = {}
var _disp: Array = []         # positions affichees (lissees)
var _font: Font
var _hover := false           # souris au-dessus de la carte
var _hover_pos := Vector2.ZERO

const GLOUPON := preload("res://assets/sprites/gloupon.png")
const GLOUPON_DIRECTIONS := preload("res://assets/sprites/gloupon_directions.png")
const MECHA_DIRECTIONS := preload("res://assets/sprites/mecha_directions.png")
const CELL := 192.0
const RULER_LEFT := 32.0       # place des graduations (pixels ecran)
const RULER_BOTTOM := 18.0
const SPRITE := 170.0             # taille du personnage dans le monde (en pas)
# Colonnes de l'atlas : est, sud, nord, sud-est, nord-est.
const BODY_COLUMNS := [0, 3, 1, 3, 0, 4, 2, 4]
const WALK_ROWS := [0, 2, 1, 2]
const BODY_RECT := Rect2(-SPRITE / 2.0, -SPRITE + 6.0, SPRITE, SPRITE)


func _ready() -> void:
	clip_contents = true
	_font = ThemeDB.fallback_font
	set_map(map_id)


func set_map(id: String) -> void:
	map_id = id
	_map = Maps.get_map(id)
	queue_redraw()


func set_sim(p_mid: int) -> void:
	if p_mid == mid:
		return
	mid = p_mid
	_disp.clear()
	if mid >= 0 and Net.sims.has(mid):
		set_map(Net.sims[mid]["info"]["map"])
	queue_redraw()


func _process(delta: float) -> void:
	var lm := get_local_mouse_position()
	var over := Rect2(Vector2.ZERO, size).has_point(lm) and is_visible_in_tree()
	if over or _hover:
		_hover = over
		_hover_pos = lm
		queue_redraw()
	if mid < 0 or not Net.sims.has(mid):
		return
	var snap: Dictionary = Net.sims[mid]["snap"]
	if snap.is_empty():
		return
	var rs: Array = snap["r"]
	if _disp.size() != rs.size():
		_disp.clear()
		for r in rs:
			_disp.append([Vector2(r[0], r[1]), float(r[2])])
	var k := minf(1.0, delta * 14.0)
	for i in rs.size():
		var target := Vector2(rs[i][0], rs[i][1])
		var d: Array = _disp[i]
		if d[0].distance_to(target) > 150.0:
			d[0] = target   # teleportation (reapparition)
		else:
			d[0] = d[0].lerp(target, k)
		d[1] = rad_to_deg(lerp_angle(deg_to_rad(d[1]), deg_to_rad(float(rs[i][2])), k))
	queue_redraw()


func _xf() -> Array:
	# marge au-dessus : un personnage tout en haut de la carte n'est pas coupe
	# + graduations a l'exterieur : a gauche (y) et en bas (x)
	var top := SPRITE * 0.9
	var room := size - Vector2(RULER_LEFT, RULER_BOTTOM)
	var s := minf(room.x / Maps.SIZE, room.y / (Maps.SIZE + top))
	var off := (room - Vector2(Maps.SIZE, Maps.SIZE + top) * s) * 0.5 + Vector2(RULER_LEFT, top * s)
	return [off, s]


func _draw() -> void:
	var xf := _xf()
	var off: Vector2 = xf[0]
	var s: float = xf[1]
	draw_rect(Rect2(Vector2.ZERO, size), Color("15171c"))
	draw_set_transform(off, 0.0, Vector2(s, s))
	var race: bool = _map["mode"] == "race"
	draw_rect(Rect2(0, 0, Maps.SIZE, Maps.SIZE), Color("eef1f4") if race else Color("e4ead9"))
	# quadrillage : une ligne tous les 50 pas, plus foncee tous les 100 pas
	for i in range(1, 20):
		var major := i % 2 == 0
		var c := Color(0.15, 0.25, 0.45, 0.4 if major else 0.2)
		var w := (2.0 if major else 1.0) / maxf(s, 0.01)   # epaisseur fixe a l'ecran
		draw_line(Vector2(i * 50, 0), Vector2(i * 50, Maps.SIZE), c, w)
		draw_line(Vector2(0, i * 50), Vector2(Maps.SIZE, i * 50), c, w)
	for h in _map["hospitals"]:
		draw_rect(h, Color("ffffff"))
		draw_rect(h, Color("d62828"), false, 4.0)
		var cc: Vector2 = h.get_center() + Vector2(0, -12)
		draw_rect(Rect2(cc - Vector2(6, 18), Vector2(12, 36)), Color("d62828"))
		draw_rect(Rect2(cc - Vector2(18, 6), Vector2(36, 12)), Color("d62828"))
	if race:
		for y in _map["lanes"]:
			for dy in [-39.0, 39.0]:
				draw_dashed_line(Vector2(88, y + dy), Vector2(894, y + dy), Color("222222"), 3.0, 18.0)
		draw_rect(_map["start"], Color("2bb673"))
		draw_rect(_map["finish"], Color("e63946"))
		var f: Rect2 = _map["finish"]
		var cell := 9.5
		for yy in int(f.size.y / cell):
			for xx in 4:
				if (xx + yy) % 2 == 0:
					draw_rect(Rect2(f.position + Vector2(xx * cell, yy * cell), Vector2(cell, cell)), Color(1, 1, 1, 0.35))
	for w in _map["walls"]:
		if race and (w == _map["start"] or w == _map["finish"]):
			continue
		draw_rect(w, Color("3d4451"))
		draw_rect(w.grow(-3), Color("4b5363"))
	for h in _map["holes"]:
		_draw_ellipse(h.get_center(), h.size * 0.5 + Vector2(2, 2), Color("8b1e1e"))
		_draw_ellipse(h.get_center(), h.size * 0.5 - Vector2(1, 1), Color("e02828"))
	for rk in _map["rocks"]:
		var pts := PackedVector2Array()
		for i in 5:
			pts.append(rk + Vector2.from_angle(-PI / 2 + i * TAU / 5) * 22.0)
		draw_colored_polygon(pts, Color("b5774f"))
		pts.append(pts[0])
		draw_polyline(pts, Color("7a4a2c"), 2.0)
	if _map["mode"] == "harvest":
		_draw_harvest_map()
	if race:
		_hide_other_lanes()
	var base := Transform2D(0.0, Vector2(s, s), 0.0, off)
	_draw_sim(base)
	_draw_preview(base)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_rulers(off, s)
	_draw_texts(off, s)
	_draw_hover(off, s)


## Graduations en pas sur les bords (x en haut, y a gauche, y vers le haut comme Scratch).
func _draw_rulers(off: Vector2, s: float) -> void:
	var fs := 11
	var fg := Color("c9d2e0")
	for i in range(0, 11):
		var v := i * 100
		var tx := str(v)
		var tw := _font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		# x : sous la carte
		draw_string(_font, off + Vector2(v * s - tw / 2.0, Maps.SIZE * s + fs + 3.0), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
		# y : a gauche de la carte (0 en bas)
		draw_string(_font, off + Vector2(-tw - 5.0, (Maps.SIZE - v) * s + fs / 2.0 - 1.0), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)


## Position de la souris en pas, et distance depuis le robot de l'eleve.
func _draw_hover(off: Vector2, s: float) -> void:
	if not _hover or s <= 0.0:
		return
	var w := (_hover_pos - off) / s
	if w.x < 0 or w.y < 0 or w.x > Maps.SIZE or w.y > Maps.SIZE:
		return
	var lines := ["x : %d   y : %d" % [int(w.x), int(Maps.SIZE - w.y)]]
	var robot := _focus_pos()
	if robot.x >= 0.0:
		var d := robot.distance_to(w)
		draw_dashed_line(off + robot * s, _hover_pos, Color("e63946"), 2.0, 6.0)
		lines.append("%d pas depuis ton robot" % int(round(d)))
		var dx := int(round(w.x - robot.x))
		var dy := int(round(robot.y - w.y))
		lines.append("(%+d en x, %+d en y)" % [dx, dy])
	draw_line(_hover_pos - Vector2(8, 0), _hover_pos + Vector2(8, 0), Color.BLACK, 1.0)
	draw_line(_hover_pos - Vector2(0, 8), _hover_pos + Vector2(0, 8), Color.BLACK, 1.0)
	var fs := 13
	var bw := 0.0
	for l in lines:
		bw = maxf(bw, _font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var bh := lines.size() * (fs + 4) + 6.0
	var bp := _hover_pos + Vector2(14, 14)
	if bp.x + bw + 12 > size.x:
		bp.x = _hover_pos.x - bw - 26
	if bp.y + bh > size.y:
		bp.y = _hover_pos.y - bh - 10
	draw_rect(Rect2(bp, Vector2(bw + 12, bh)), Color(0.1, 0.12, 0.16, 0.9))
	for i in lines.size():
		draw_string(_font, bp + Vector2(6, 4 + (i + 1) * (fs + 4) - 4), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Position du robot de l'eleve (ou son point de depart si aucune partie), (-1,-1) si inconnu.
func _focus_pos() -> Vector2:
	if mid >= 0 and Net.sims.has(mid):
		var meta: Array = Net.sims[mid]["info"]["meta"]
		for i in meta.size():
			if meta[i]["id"] == focus_id and i < _disp.size():
				return _disp[i][0]
	elif _map["mode"] == "race":
		return Vector2(_map["start"].end.x + Simulation.R + 10.0, _map["lanes"][0])
	elif not _map["spawns"].is_empty():
		return _map["spawns"][0]
	return Vector2(-1, -1)


## Hors partie : le personnage attend (animation de repos) a son point de depart.
func _draw_preview(base: Transform2D) -> void:
	if mid >= 0 and Net.sims.has(mid):
		return
	var pos := _focus_pos()
	if pos.x < 0.0:
		return
	var race: bool = _map["mode"] == "race"
	var col := Color("ffd166")
	var t := Time.get_ticks_msec() / 1000.0
	draw_circle(pos, Simulation.R + 9.0, Color(1, 0.88, 0.3, 0.45))
	draw_circle(pos, Simulation.R, Color(col, 0.35))
	draw_arc(pos, Simulation.R, 0, TAU, 28, col.darkened(0.2), 3.0)
	var mod := col.lightened(0.35) if race else Color.WHITE
	var aim := 0.0
	if not race:
		aim = rad_to_deg((Vector2.ONE * Maps.SIZE / 2.0 - pos).angle())
	_draw_character(base, pos, race, aim, aim, 1, [], t, mod)
	if race:
		queue_redraw()   # animation de repos


func _draw_ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := i * TAU / 20
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)


func _draw_sim(base: Transform2D) -> void:
	if mid < 0 or not Net.sims.has(mid):
		return
	var sim: Dictionary = Net.sims[mid]
	var snap: Dictionary = sim["snap"]
	if snap.is_empty():
		return
	var meta: Array = sim["info"]["meta"]
	var shot_angles: Array = snap.get("sa", [])
	for i in snap["s"].size():
		var p: Vector2 = snap["s"][i]
		if i < shot_angles.size():
			p += _cannon_offset(Vector2.from_angle(deg_to_rad(shot_angles[i])))
		draw_circle(p, Simulation.SHOT_R + 4.0, Color(1.0, 0.45, 0.1, 0.35))
		draw_circle(p, Simulation.SHOT_R - 2.0, Color("ff7b00"))
		draw_circle(p, Simulation.SHOT_R - 7.0, Color("ffd60a"))
		draw_circle(p, 4.0, Color("fff3b0"))
	var rs: Array = snap["r"]
	var race: bool = _map["mode"] == "race"
	# du haut vers le bas : ceux de devant passent par-dessus
	var order: Array = range(mini(rs.size(), meta.size()))
	order.sort_custom(func(a: int, b: int) -> bool: return _pos_of(a, rs).y < _pos_of(b, rs).y)
	var now := Time.get_ticks_msec() / 1000.0
	for i in order:
		var r: Array = rs[i]
		var pos := _pos_of(i, rs)
		var ang: float = _disp[i][1] if i < _disp.size() else float(r[2])
		var fl: int = r[4]
		if snap["ph"] != "running":
			fl &= ~(32 | 64)
		var col := Color.html(meta[i]["color"])
		var alive := fl & 1 != 0
		var jump: float = r[8]
		var fwd := Vector2.from_angle(deg_to_rad(ang))
		draw_set_transform_matrix(base)
		# anneau au sol (couleur de l'equipe) + fleche de direction
		if meta[i]["id"] == focus_id:
			draw_circle(pos, Simulation.R + 9.0, Color(1, 0.88, 0.3, 0.45))
		draw_circle(pos, Simulation.R, Color(col, 0.35 if alive else 0.15))
		draw_arc(pos, Simulation.R, 0, TAU, 28, col.darkened(0.2), 3.0)
		var tip := pos + fwd * (Simulation.R + 12.0)
		var side := fwd.orthogonal()
		draw_colored_polygon(PackedVector2Array([tip, pos + fwd * (Simulation.R + 1.0) + side * 7.0,
			pos + fwd * (Simulation.R + 1.0) - side * 7.0]), col.darkened(0.2))
		var lift := jump * 26.0
		var facing := ang
		if (fl & 32) != 0 and (fl & 4) == 0 and r.size() > 14:
			facing = float(r[14])
		var aim := float(r[2]) if fl & 64 else ang
		var mod := col.lightened(0.35) if race else Color.WHITE.lerp(col, 0.25)
		if not alive:
			mod = Color(0.4, 0.4, 0.4, 0.5)
		elif fl & 16:
			mod = mod.darkened(0.6)
		_draw_character(base, pos + Vector2(0, -lift), race, facing, aim, fl, r, now + i * 0.37, mod)
		if fl & 2:
			var c := pos + Vector2(0, -SPRITE * 0.4 - lift)
			draw_arc(c, SPRITE * 0.55, 0, TAU, 32, Color(0.3, 0.85, 1.0, 0.9), 3.0)
			draw_circle(c, SPRITE * 0.55, Color(0.3, 0.85, 1.0, 0.18))
		if not alive:
			var c2 := pos + Vector2(0, -20)
			draw_line(c2 + Vector2(-12, -12), c2 + Vector2(12, 12), Color("e63946"), 5.0)
			draw_line(c2 + Vector2(12, -12), c2 + Vector2(-12, 12), Color("e63946"), 5.0)
	draw_set_transform_matrix(base)


func _pos_of(i: int, rs: Array) -> Vector2:
	if i < _disp.size():
		return _disp[i][0]
	return Vector2(rs[i][0], rs[i][1])


func _draw_character(base: Transform2D, pos: Vector2, race: bool, facing: float,
		aim: float, fl: int, r: Array, t: float, mod: Color) -> void:
	var octant := posmod(roundi(facing / 45.0), 8)
	var column: int = BODY_COLUMNS[octant]
	var flip := -1.0 if octant >= 3 and octant <= 5 else 1.0
	var jump_prog: float = r[13] if r.size() > 13 else 0.0
	var moving := fl & 32 != 0 and fl & 1 != 0
	var jumping := fl & 4 != 0 and fl & 1 != 0
	var fast := r.size() > 12 and float(r[12]) >= 1.2
	var tex: Texture2D = GLOUPON_DIRECTIONS if race else MECHA_DIRECTIONS
	var row := 2
	var bob := 0.0
	if race and column == 0:
		# La planche d'origine contient un cycle complet pour le profil.
		tex = GLOUPON
		column = int(t * 5.0) % 4
		row = 3
		if jumping:
			column = clampi(int(jump_prog * 8.0), 0, 7)
			row = 2
		elif moving:
			column = int(t * (14.0 if fast else 10.0)) % 8
			row = 1 if fast else 0
	else:
		if race:
			column -= 1
		if jumping and jump_prog > 0.12 and jump_prog < 0.88:
			row = 3
		elif moving and not jumping:
			var step := t * (8.0 if fast else 6.0)
			row = WALK_ROWS[int(step * 2.0) % WALK_ROWS.size()]
			bob = sin(fposmod(step, 1.0) * PI) * (4.0 if fast else 2.5)
	var shrink := 0.6 if fl & 16 else 1.0
	var feet := pos - Vector2(0.0, bob)
	var weapon_base := base * Transform2D(0.0, Vector2.ONE * shrink, 0.0, feet)
	var angle := deg_to_rad(aim)
	var shot_phase := 1.0
	if fl & 64 and fl & 1:
		var remaining: float = r[15] if r.size() > 15 else Simulation.SHOT_ANIMATION_TIME
		shot_phase = clampf(1.0 - remaining / Simulation.SHOT_ANIMATION_TIME, 0.0, 1.0)
	var weapon_behind := sin(angle) < -0.45
	if not race and weapon_behind:
		_draw_cannon(weapon_base, angle, shot_phase, mod)
	draw_set_transform_matrix(base * Transform2D(0.0, Vector2(flip * shrink, shrink), 0.0, feet))
	draw_texture_rect_region(tex, BODY_RECT, Rect2(column * CELL, row * CELL, CELL, CELL), mod)
	if not race and not weapon_behind:
		_draw_cannon(weapon_base, angle, shot_phase, mod)
	draw_set_transform_matrix(base)


func _cannon_offset(direction: Vector2) -> Vector2:
	var side := lerpf(-34.0, 34.0, smoothstep(-0.65, 0.0, direction.x))
	return Vector2(absf(direction.y) * side, -49.0)


func _draw_cannon(base: Transform2D, angle: float, shot_phase: float, mod: Color) -> void:
	var direction := Vector2.from_angle(angle)
	var recoil := 9.0 * maxf(0.0, 1.0 - shot_phase * 2.5)
	var mount := _cannon_offset(direction) - direction * recoil
	draw_set_transform_matrix(base * Transform2D(angle, mount))
	draw_circle(Vector2(10, 0), 13.0, Color("182138") * mod, true, -1.0, true)
	draw_line(Vector2(11, 0), Vector2(47, 0), Color("171d37") * mod, 25.0, true)
	draw_line(Vector2(13, 0), Vector2(34, 0), Color("f6a02c") * mod, 19.0, true)
	draw_line(Vector2(14, -5), Vector2(34, -5), Color("ffd384") * mod, 4.0, true)
	draw_line(Vector2(36, 0), Vector2(48, 0), Color("394e79") * mod, 23.0, true)
	draw_line(Vector2(46, 0), Vector2(52, 0), Color("17213b") * mod, 19.0, true)
	draw_line(Vector2(52, -6), Vector2(52, 6), Color("71c5ea") * mod, 3.0, true)
	if shot_phase < 0.44:
		var fade := 1.0 - shot_phase / 0.44
		var tip := 67.0 + 26.0 * fade
		draw_colored_polygon(PackedVector2Array([Vector2(52, -8), Vector2(63, -14 * fade),
			Vector2(tip, 0), Vector2(63, 14 * fade), Vector2(52, 8)]), Color(1.0, 0.42, 0.05, fade))
		draw_colored_polygon(PackedVector2Array([Vector2(52, -4), Vector2(tip - 7, 0),
			Vector2(52, 4)]), Color(1.0, 0.95, 0.65, fade))


func _draw_hospital_labels(off: Vector2, s: float) -> void:
	for h in _map["hospitals"]:
		var c: Vector2 = off + (h.get_center() + Vector2(0, 40)) * s
		var tw := _font.get_string_size("Hôpital", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(_font, c - Vector2(tw / 2.0, 0), "Hôpital", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("d62828"))


func _draw_texts(off: Vector2, s: float) -> void:
	if mid < 0 or not Net.sims.has(mid):
		_draw_hospital_labels(off, s)
		return
	var sim: Dictionary = Net.sims[mid]
	var snap: Dictionary = sim["snap"]
	if snap.is_empty():
		return
	var meta: Array = sim["info"]["meta"]
	var rs: Array = snap["r"]
	var combat: bool = _map["mode"] == "combat"
	_draw_hospital_labels(off, s)
	for i in mini(rs.size(), meta.size()):
		var r: Array = rs[i]
		var pos: Vector2 = _disp[i][0] if i < _disp.size() else Vector2(r[0], r[1])
		var sp := off + pos * s
		var nm: String = meta[i]["name"]
		var fs := 12
		var tw := _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := sp + Vector2(-tw / 2.0, -(SPRITE + 2.0) * s - float(r[8]) * 26.0 * s)
		draw_string_outline(_font, tp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.8))
		draw_string(_font, tp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if r.size() > 18 and str(r[18]) != "":
			_draw_bubble(tp + Vector2(tw / 2.0, -fs - 4.0), str(r[18]))
		if combat and int(r[4]) & 1:
			var bw := 30.0
			var bp := sp + Vector2(-bw / 2.0, (Simulation.R + 4.0) * s)
			draw_rect(Rect2(bp, Vector2(bw, 4)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(bp, Vector2(bw * float(r[3]) / Simulation.MAX_HP, 4)), Color("2bb673"))
			draw_rect(Rect2(bp + Vector2(0, 5), Vector2(bw * float(r[5]) / 100.0, 3)), Color("4cc9f0"))
		if _map["mode"] == "harvest" and r.size() > 17:
			var ht := "sac %d/%d  -  %d bois" % [int(r[16]), Simulation.BAG_MAX, int(r[17])]
			var hw := _font.get_string_size(ht, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var hp := sp + Vector2(-hw / 2.0, (Simulation.R + 16.0) * s)
			draw_string_outline(_font, hp, ht, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			draw_string(_font, hp, ht, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffd166"))
			if int(r[4]) & 8:
				draw_string(_font, hp + Vector2(0, 15), "Objectif atteint !", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8ac926"))
		elif int(r[4]) & 8:
			draw_string(_font, sp + Vector2(-14, (Simulation.R + 16.0) * s), "Arrivé !", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8ac926"))
	# grandes annonces
	var big := ""
	var big_col := Color.WHITE
	if snap["ph"] == "countdown":
		big = str(int(ceil(float(snap["cd"]))))
	elif snap["ph"] == "running" and float(snap["t"]) < 0.8:
		big = "GO !"
		big_col = Color("8ac926")
	elif snap["ph"] == "ended":
		big = "Terminé !"
	if big != "":
		var bs := 64
		var bw2 := _font.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x
		var bp2 := size / 2.0 + Vector2(-bw2 / 2.0, bs / 3.0)
		draw_string_outline(_font, bp2, big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, 8, Color(0, 0, 0, 0.8))
		draw_string(_font, bp2, big, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, big_col)
	var tl := "Temps : " + UiTheme.fmt_time(float(snap["tl"]))
	var tpos := Vector2(off.x + 40, off.y + Maps.SIZE * s - 10)
	draw_string_outline(_font, tpos, tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, tpos, tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


## Course hors partie (apercu, test) : on ne voit que son couloir, pas ceux des adversaires.
func _hide_other_lanes() -> void:
	var lanes: Array = _map["lanes"]
	var y: float = lanes[0]
	if mid >= 0 and Net.sims.has(mid):
		var sim: Dictionary = Net.sims[mid]
		var players := 0
		for m in sim["info"]["meta"]:
			if not m.get("dummy", false):
				players += 1
		if players > 1:
			return   # vraie partie : tout le monde est visible
		var rs: Array = sim["snap"].get("r", [])
		if not rs.is_empty():
			var ry := float(rs[0][1])
			for l in lanes:
				if absf(float(l) - ry) < absf(y - ry):
					y = l
	var col := Color("e4e7eb")
	draw_rect(Rect2(0, 0, Maps.SIZE, y - 40.0), col)
	draw_rect(Rect2(0, y + 40.0, Maps.SIZE, Maps.SIZE - y - 40.0), col)


## Recolte : la base (depot) et les arbres (souche quand l'arbre est vide).
func _draw_harvest_map() -> void:
	var dp: Rect2 = _map["depot"]
	if dp.has_area():
		draw_rect(dp, Color("d9b98a"))
		draw_rect(dp, Color("8a5a2b"), false, 4.0)
		var roof := PackedVector2Array([dp.get_center() + Vector2(-34, -6), dp.get_center() + Vector2(34, -6),
			dp.get_center() + Vector2(0, -40)])
		draw_colored_polygon(roof, Color("b5452b"))
		draw_rect(Rect2(dp.get_center() + Vector2(-26, -6), Vector2(52, 40)), Color("f2e3c6"))
		draw_rect(Rect2(dp.get_center() + Vector2(-8, 12), Vector2(16, 22)), Color("8a5a2b"))
		draw_string(_font, Vector2(dp.position.x + 8, dp.end.y - 10), "Base", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("5a3a1a"))
	var tr: Array = []
	if mid >= 0 and Net.sims.has(mid):
		tr = Net.sims[mid]["snap"].get("tr", [])
	var trees: Array = _map["trees"]
	for i in trees.size():
		var p: Vector2 = trees[i]
		var w: int = int(tr[i]) if i < tr.size() else Simulation.TREE_WOOD
		draw_circle(p + Vector2(0, 6), Simulation.TREE_R, Color(0, 0, 0, 0.15))
		draw_rect(Rect2(p + Vector2(-6, -4), Vector2(12, 18)), Color("7a4a2c"))
		if w <= 0:
			draw_circle(p + Vector2(0, -4), 8.0, Color("a0682d"))
			continue
		var k := 0.6 + 0.4 * float(w) / Simulation.TREE_WOOD
		draw_circle(p + Vector2(0, -14), Simulation.TREE_R * k, Color("2d6a4f"))
		draw_circle(p + Vector2(-6, -20), Simulation.TREE_R * 0.6 * k, Color("40916c"))


## Bulle "dire" au-dessus du robot (bas de la pointe en bottom).
func _draw_bubble(bottom: Vector2, txt: String) -> void:
	var fs := 13
	var w := minf(_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 220.0)
	var lines := _font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, 220.0, fs).y
	var box := Rect2(bottom + Vector2(-w / 2.0 - 8.0, -lines - 18.0), Vector2(w + 16.0, lines + 10.0))
	box.position.x = clampf(box.position.x, 2.0, maxf(2.0, size.x - box.size.x - 2.0))
	box.position.y = maxf(box.position.y, 2.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = Color("555555")
	draw_style_box(sb, box)
	var tip := PackedVector2Array([Vector2(bottom.x - 6, box.end.y - 1), Vector2(bottom.x + 6, box.end.y - 1), bottom + Vector2(0, -2)])
	draw_colored_polygon(tip, Color.WHITE)
	draw_polyline(PackedVector2Array([tip[0], tip[2], tip[1]]), Color("555555"), 2.0)
	draw_multiline_string(_font, box.position + Vector2(8, fs + 3), txt, HORIZONTAL_ALIGNMENT_LEFT, 220.0, fs, -1, Color("222222"))
