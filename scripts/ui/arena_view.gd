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

const GLOUPON := preload("res://assets/sprites/gloupon.png")
const MECHA := preload("res://assets/sprites/mecha.png")
const CELL := 192.0
const SPRITE := 84.0              # taille du personnage dans le monde (en pas)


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
	var s := minf(size.x, size.y) / Maps.SIZE
	var off := (size - Vector2(Maps.SIZE, Maps.SIZE) * s) * 0.5
	return [off, s]


func _draw() -> void:
	var xf := _xf()
	var off: Vector2 = xf[0]
	var s: float = xf[1]
	draw_rect(Rect2(Vector2.ZERO, size), Color("15171c"))
	draw_set_transform(off, 0.0, Vector2(s, s))
	var race: bool = _map["mode"] == "race"
	draw_rect(Rect2(0, 0, Maps.SIZE, Maps.SIZE), Color("eef1f4") if race else Color("e4ead9"))
	# quadrillage : un carreau = 100 pas
	for i in range(1, 10):
		var c := Color(0, 0, 0, 0.06)
		draw_line(Vector2(i * 100, 0), Vector2(i * 100, Maps.SIZE), c, 1.0)
		draw_line(Vector2(0, i * 100), Vector2(Maps.SIZE, i * 100), c, 1.0)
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
	_draw_sim()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_texts(off, s)


func _draw_ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := i * TAU / 20
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)


func _draw_sim() -> void:
	if mid < 0 or not Net.sims.has(mid):
		return
	var sim: Dictionary = Net.sims[mid]
	var snap: Dictionary = sim["snap"]
	if snap.is_empty():
		return
	var meta: Array = sim["info"]["meta"]
	for p in snap["s"]:
		draw_circle(p, 5.0, Color("ffd60a"))
		draw_circle(p, 2.5, Color("fff3b0"))
	var rs: Array = snap["r"]
	var race: bool = _map["mode"] == "race"
	# du haut vers le bas : ceux de devant passent par-dessus
	var order: Array = range(mini(rs.size(), meta.size()))
	order.sort_custom(func(a: int, b: int) -> bool: return _pos_of(a, rs).y < _pos_of(b, rs).y)
	var base := Transform2D(0.0, Vector2(_xf()[1], _xf()[1]), 0.0, _xf()[0])
	var now := Time.get_ticks_msec() / 1000.0
	for i in order:
		var r: Array = rs[i]
		var pos := _pos_of(i, rs)
		var ang: float = _disp[i][1] if i < _disp.size() else float(r[2])
		var fl: int = r[4]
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
		# personnage (vu de profil, tourne vers la gauche ou la droite)
		var flip := -1.0 if fwd.x < -0.05 else 1.0
		var lift := jump * 26.0
		var anim := _anim_frame(race, fl, r, now + i * 0.37)
		var tex: Texture2D = GLOUPON if race else MECHA
		var src := Rect2(anim.x * CELL, anim.y * CELL, CELL, CELL)
		var mod := col.lightened(0.35) if race else Color.WHITE.lerp(col, 0.25)
		if not alive:
			mod = Color(0.4, 0.4, 0.4, 0.5)
		elif fl & 16:
			mod = mod.darkened(0.6)
		var shrink := 0.6 if fl & 16 else 1.0
		draw_set_transform_matrix(base * Transform2D(0.0, Vector2(flip * shrink, shrink), 0.0, pos + Vector2(0, -lift)))
		draw_texture_rect_region(tex, Rect2(-SPRITE / 2.0, -SPRITE + 6.0, SPRITE, SPRITE), src, mod)
		draw_set_transform_matrix(base)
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


## Case (colonne, ligne) de la planche a afficher.
## Gloupon : 0 marche (8), 1 course (8), 2 saut (8), 3 repos (4)
## Mecha   : 0 marche (7), 1 course (7), 3 saut (7), 4 : tir 0-4, bouclier 5-10
func _anim_frame(race: bool, fl: int, r: Array, t: float) -> Vector2i:
	var jump_prog: float = r[13] if r.size() > 13 else 0.0
	var moving := fl & 32 != 0
	var jumping := fl & 4 != 0
	if race:
		if jumping:
			return Vector2i(clampi(int(jump_prog * 8.0), 0, 7), 2)
		if moving:
			var fast: bool = float(r[12]) >= 1.2
			return Vector2i(int(t * (14.0 if fast else 10.0)) % 8, 1 if fast else 0)
		return Vector2i(int(t * 5.0) % 4, 3)
	if jumping:
		return Vector2i(clampi(int(jump_prog * 7.0), 0, 6), 3)
	if fl & 2:
		return Vector2i(6 + int(t * 8.0) % 4, 4)
	if fl & 64:
		return Vector2i(1 + int(t * 12.0) % 4, 4)
	if moving:
		return Vector2i(int(t * 10.0) % 7, 0)
	return Vector2i(0, 4)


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
		if combat and int(r[4]) & 1:
			var bw := 30.0
			var bp := sp + Vector2(-bw / 2.0, (Simulation.R + 4.0) * s)
			draw_rect(Rect2(bp, Vector2(bw, 4)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(bp, Vector2(bw * float(r[3]) / Simulation.MAX_HP, 4)), Color("2bb673"))
			draw_rect(Rect2(bp + Vector2(0, 5), Vector2(bw * float(r[5]) / 100.0, 3)), Color("4cc9f0"))
		if int(r[4]) & 8:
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
	draw_string_outline(_font, Vector2(8, 20), tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, Vector2(8, 20), tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
