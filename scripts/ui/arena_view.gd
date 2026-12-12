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
const MECHA := preload("res://assets/sprites/mecha.png")
const CELL := 192.0
const SPRITE := 170.0             # taille du personnage dans le monde (en pas)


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
	var top := SPRITE * 0.9
	var s := minf(size.x / Maps.SIZE, size.y / (Maps.SIZE + top))
	var off := (size - Vector2(Maps.SIZE, Maps.SIZE + top) * s) * 0.5 + Vector2(0, top * s)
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
	_draw_sim()
	_draw_preview()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_rulers(off, s)
	_draw_texts(off, s)
	_draw_hover(off, s)


## Graduations en pas sur les bords (x en haut, y a gauche, y vers le haut comme Scratch).
func _draw_rulers(off: Vector2, s: float) -> void:
	var fs := 11
	var bg := Color(1, 1, 1, 0.8)
	var fg := Color("1d3557")
	for i in range(0, 10):
		var v := i * 100
		var tx := str(v)
		var tw := _font.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var px := off + Vector2(maxf(v * s - tw / 2.0, 2.0), 2)
		draw_rect(Rect2(px - Vector2(2, 0), Vector2(tw + 4, fs + 3)), bg)
		draw_string(_font, px + Vector2(0, fs), tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
		var ty := str(int(Maps.SIZE) - v - 100)
		var py := off + Vector2(2, minf((v + 100) * s - fs / 2.0, Maps.SIZE * s - fs - 4.0))
		var tw2 := _font.get_string_size(ty, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(py - Vector2(0, 1), Vector2(tw2 + 4, fs + 3)), bg)
		draw_string(_font, py + Vector2(2, fs), ty, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)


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
func _draw_preview() -> void:
	if mid >= 0 and Net.sims.has(mid):
		return
	var pos := _focus_pos()
	if pos.x < 0.0:
		return
	var race: bool = _map["mode"] == "race"
	var col := Color("ffd166")
	var t := Time.get_ticks_msec() / 1000.0
	var cell := Vector2i(int(t * 5.0) % 4, 3) if race else Vector2i(0, 4)
	var tex: Texture2D = GLOUPON if race else MECHA
	draw_circle(pos, Simulation.R + 9.0, Color(1, 0.88, 0.3, 0.45))
	draw_circle(pos, Simulation.R, Color(col, 0.35))
	draw_arc(pos, Simulation.R, 0, TAU, 28, col.darkened(0.2), 3.0)
	var src := Rect2(cell.x * CELL, cell.y * CELL, CELL, CELL)
	var mod := col.lightened(0.35) if race else Color.WHITE
	draw_texture_rect_region(tex, Rect2(pos.x - SPRITE / 2.0, pos.y - SPRITE + 6.0, SPRITE, SPRITE), src, mod)
	if race:
		queue_redraw()   # animation de repos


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
		draw_circle(p, Simulation.SHOT_R + 4.0, Color(1.0, 0.45, 0.1, 0.35))
		draw_circle(p, Simulation.SHOT_R - 2.0, Color("ff7b00"))
		draw_circle(p, Simulation.SHOT_R - 7.0, Color("ffd60a"))
		draw_circle(p, 4.0, Color("fff3b0"))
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
	var tpos := Vector2(off.x + 40, off.y + Maps.SIZE * s - 10)
	draw_string_outline(_font, tpos, tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, tpos, tl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
