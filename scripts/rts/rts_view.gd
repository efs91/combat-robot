class_name RtsView
extends Control
## Vue de la carte du mode RTS : terrain, ressources, batiments, unites, brouillard, bulles.
## Ne connait que ce que le joueur voit (donnees de RtsSim.view / fog_of) : marche aussi en reseau.
## Souris : clic / rectangle = selection, clic droit = ordre, molette = zoom,
## bouton du milieu (ou espace + glisser) = deplacer la camera. Fleches / ZQSD = camera.

signal clicked(world: Vector2, shift: bool, ctrl: bool)
signal double_clicked(world: Vector2)
signal rect_selected(r: Rect2, shift: bool)
signal right_clicked(world: Vector2, shift: bool)
signal placed(world: Vector2)
signal painted(world: Vector2, first: bool)

const RES_COL := {"nourriture": Color("e5534b"), "bois": Color("a0522d"), "pierre": Color("9e9e9e"), "metal": Color("ffd54f")}
const SAY_COL := {"info": Color("ffffff"), "ok": Color("b9f6ca"), "warn": Color("ffe082"), "error": Color("ff8a80")}
const PROJ_COL := {"fleche": Color("5d4037"), "balle": Color("212121"), "missile": Color("ff5722"), "bombe": Color("000000")}
const TERRAIN_PIXELS := 32
const SHORE_LAND := [Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]
const ANIM_CELL := 64
const DIRECTION_COLUMNS := [0, 1, 0, 2]
const FACING_VECTORS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const WALK_FRAMES := [1, 0, 2, 0]
const WORK_ATLASES := {RtsSim.Pose.CHOP: "coupe", RtsSim.Pose.FORAGE: "cueillette",
	RtsSim.Pose.MINE: "mine", RtsSim.Pose.BUILD: "construction"}

var n := 0
var tile := 32
var terr := PackedByteArray()
var biome := "plaine"
var cam := Vector2.ZERO          # coin haut-gauche visible (monde)
var zoom := 1.0
var ents: Array = []             # lignes de RtsSim.view
var projs: Array = []
var known: Dictionary = {}       # batiments ennemis memorises : id -> [type, x, y, owner]
var zones: Dictionary = {}
var colors: Dictionary = {}      # owner -> Color
var my_pid := 0
var sel: Dictionary = {}         # id -> true
var _snd_prev := {}               # id -> ligne precedente (pour les sons)
var _snd_techs := -1
const WORK_SOUNDS := {RtsSim.Pose.CHOP: "chop", RtsSim.Pose.MINE: "mine", RtsSim.Pose.FORAGE: "forage",
	RtsSim.Pose.BUILD: "hammer"}
const PROJ_SOUNDS := {"": "sword", "fleche": "arrow", "balle": "musket", "missile": "cannon", "bombe": "cannon"}
var _wall_tiles := {}             # cases ou il y a un mur ou une porte
var ghost := {}                  # {bt, tc:Vector2i, ok:bool, wall_from:Vector2i}
var hover_id := 0
var show_zones := true
var pings: Array = []            # [pos, t, color] : petits cercles d'ordre
var paint_mode := false          # editeur de cartes : le clic gauche peint
var starts: Array = []           # editeur : positions de depart a dessiner
var _painting := false
var _terrain_img: Image

var _terrain_tex: ImageTexture
var _fog_tex: ImageTexture
var _fog_img: Image
var _press := {}
var _pan := {}
var _drag_rect := Rect2()
var _last_click := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK


## Carte (une seule fois par partie).
## Sons de la partie : on compare avec la vue precedente. Seulement ce qui est a l'ecran
## (sauf les annonces : unite prete, construction finie, decouverte, alerte).
func _sounds(v: Dictionary) -> void:
	var rows: Array = v.get("e", [])
	var now := {}
	for e in rows:
		now[int(e[0])] = e
	var techs: int = (v.get("me", {}).get("techs", []) as Array).size()
	var first := _snd_prev.is_empty()
	var old := _snd_prev
	_snd_prev = now
	if first or not is_visible_in_tree():
		_snd_techs = techs
		return
	if _snd_techs >= 0 and techs > _snd_techs:
		Sfx.play("research", -3.0, 0.0, 1.0)
	_snd_techs = techs
	var screen := Rect2(Vector2(-40, -40), size + Vector2(80, 80))
	for id in now:
		var e: Array = now[id]
		var t := str(e[1])
		var kind := RtsData.kind_of(t)
		var mine := int(e[2]) == my_pid
		var on := screen.has_point(to_screen(Vector2(float(e[3]), float(e[4]))))
		var p: Variant = old.get(id)
		if p == null:
			if mine and kind == "unit":
				Sfx.play("unit_ready", -6.0, 0.0, 1.5)
			continue
		var pr: Array = p
		if mine and kind == "building" and (int(pr[7]) & 1) != 0 and (int(e[7]) & 1) == 0:
			Sfx.play("built", -4.0, 0.0, 1.0)
		if mine and int(e[5]) < int(pr[5]):
			Sfx.play("alert", -6.0, 0.0, 25.0)
		if not on or kind != "unit" or e.size() < 16:
			continue
		if mine and t == "villageois" and (int(pr[7]) & 4) != 0 and (int(e[7]) & 4) == 0:
			Sfx.play("deposit", -10.0, 0.1, 0.4)
		var pose := int(e[14])
		var ppose := int(pr[14]) if pr.size() > 14 else -1
		if pose == RtsSim.Pose.ATTACK and (ppose != pose or float(e[15]) < float(pr[15])):
			var ws: Array = RtsData.unit(t).get("weapons", [])
			var proj := str(ws[0].get("proj", "")) if not ws.is_empty() else ""
			Sfx.play(str(PROJ_SOUNDS.get(proj, "sword")), -8.0, 0.12, 0.12)
		elif mine and WORK_SOUNDS.has(pose):
			Sfx.play(str(WORK_SOUNDS[pose]), -14.0, 0.12, 0.6)
	for id in old:
		if now.has(id):
			continue
		var pr: Array = old[id]
		var t := str(pr[1])
		var kind := RtsData.kind_of(t)
		if not Rect2(Vector2(-40, -40), size + Vector2(80, 80)).has_point(to_screen(Vector2(float(pr[3]), float(pr[4])))):
			continue
		if int(pr[5]) >= int(pr[6]):
			continue   # pleine vie : il est entre dans un batiment (ou sorti du champ de vision)
		if kind == "unit":
			Sfx.play("death", -6.0, 0.1, 0.15)
		elif kind == "building":
			Sfx.play("collapse", -4.0, 0.05, 0.5)


func set_map(md: Dictionary) -> void:
	n = int(md["n"])
	tile = int(md.get("tile", 32))
	terr = PackedByteArray(md["terr"])
	biome = str(md.get("biome", "plaine"))
	_terrain_img = terrain_image(n, terr, biome, TERRAIN_PIXELS)
	_terrain_tex = ImageTexture.create_from_image(_terrain_img)
	_fog_img = Image.create(n, n, false, Image.FORMAT_LA8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	queue_redraw()


## Image du terrain (k pixels par case), utilisee aussi par la minimap et l'editeur de cartes.
static func terrain_image(nn: int, tr: PackedByteArray, bio: String, k: int) -> Image:
	var img := Image.create(nn * k, nn * k, false, Image.FORMAT_RGB8)
	paint_tiles(img, nn, tr, bio, k, [])
	return img


## Redessine ces cases (toutes si cells est vide) dans l'image du terrain.
static func paint_tiles(img: Image, nn: int, tr: PackedByteArray, bio: String, k: int, cells: Array) -> void:
	var b: Dictionary = RtsData.biomes().get(bio, RtsData.biomes().get("plaine", {}))
	var g1 := Color(str(b.get("ground", "7cb342")))
	var g2 := Color(str(b.get("ground2", "8bc34a")))
	var wc := Color(str(b.get("water", "4fc3f7")))
	var mc := Color(str(b.get("mountain", "8d6e63")))
	var rng := RandomNumberGenerator.new()
	var todo: Array = cells
	if cells.is_empty():
		todo = []
		for y in nn:
			for x in nn:
				todo.append(Vector2i(x, y))
	for cell: Vector2i in todo:
		var x := cell.x
		var y := cell.y
		if x < 0 or y < 0 or x >= nn or y >= nn:
			continue
		rng.seed = y * nn + x + 7
		var t := tr[y * nn + x]
		var shore := t == 1 and _near(nn, tr, x, y, 0)
		if k > 4:
			var image := _terrain_art(nn, tr, cell, bio, k)
			if image != null:
				img.blit_rect(image, Rect2i(0, 0, k, k), cell * k)
				continue
		for py in k:
			for px in k:
				var c: Color
				match t:
					1:
						c = wc.darkened(0.08 * float((x + y + px) % 3 == 0))
						if shore:
							c = c.lightened(0.18)   # rivage : plus clair pres de la terre
					2:
						c = mc.lightened(0.12 if (px + py) < k else 0.0).darkened(rng.randf() * 0.08)
					_:
						c = g1.lerp(g2, rng.randf() * 0.7)
				img.set_pixel(x * k + px, y * k + py, c)


## Editeur de cartes : met a jour des cases du terrain.
func update_tiles(cells: Array) -> void:
	if _terrain_img == null:
		return
	var all: Array = []
	for c: Vector2i in cells:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not all.has(c + d):
				all.append(c + d)
	paint_tiles(_terrain_img, n, terr, biome, TERRAIN_PIXELS, all)
	_terrain_tex.update(_terrain_img)
	queue_redraw()


static func _near(nn: int, tr: PackedByteArray, x: int, y: int, want: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cx: int = x + d.x
		var cy: int = y + d.y
		if cx >= 0 and cy >= 0 and cx < nn and cy < nn and tr[cy * nn + cx] == want:
			return true
	return false


static func _terrain_art(nn: int, tr: PackedByteArray, p: Vector2i, biome_id: String, k: int) -> Image:
	match tr[p.y * nn + p.x]:
		1:
			for i in SHORE_LAND.size():
				var q: Vector2i = p + SHORE_LAND[i]
				if q.x >= 0 and q.y >= 0 and q.x < nn and q.y < nn and tr[q.y * nn + q.x] == 0:
					return RtsArt.terrain(biome_id, "rivage", k, i)
			return RtsArt.terrain(biome_id, "eau", k)
		2:
			return RtsArt.terrain(biome_id, "montagne", k)
	return RtsArt.terrain(biome_id, "terre_2" if (p.x * 17 + p.y * 31 + p.x * p.y) % 7 < 3 else "terre", k)


## Brouillard : 0 jamais vu, 1 deja vu, 2 visible.
func set_fog(f: PackedByteArray) -> void:
	if _fog_img == null or f.size() != n * n:
		return
	var data := PackedByteArray()
	data.resize(n * n * 2)
	for i in f.size():
		var v := f[i]
		data[i * 2 + 1] = 235 if v == 0 else (120 if v == 1 else 0)
	_fog_img.set_data(n, n, false, Image.FORMAT_LA8, data)
	_fog_tex.update(_fog_img)


func set_view(v: Dictionary) -> void:
	_sounds(v)
	ents = v.get("e", [])
	projs = v.get("pr", [])
	var me: Dictionary = v.get("me", {})
	known = me.get("known", {})
	zones = me.get("zones", {})
	for p in v.get("pl", []):
		colors[int(p[0])] = Color(str(p[2]))
	queue_redraw()


# ================================================================ camera

func world_size() -> float:
	return float(n * tile)


func to_screen(p: Vector2) -> Vector2:
	return (p - cam) * zoom


func to_world(s: Vector2) -> Vector2:
	return s / zoom + cam


func center_on(p: Vector2) -> void:
	cam = p - size / zoom / 2.0
	_clamp_cam()
	queue_redraw()


func _clamp_cam() -> void:
	var vis := size / zoom
	var ws := world_size()
	cam.x = clampf(cam.x, -vis.x * 0.3, maxf(-vis.x * 0.3, ws - vis.x * 0.7))
	cam.y = clampf(cam.y, -vis.y * 0.3, maxf(-vis.y * 0.3, ws - vis.y * 0.7))


func _zoom_at(s: Vector2, f: float) -> void:
	var w := to_world(s)
	zoom = clampf(zoom * f, 0.35, 2.5)
	cam = w - s / zoom
	_clamp_cam()
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or n == 0:
		return
	var foc := get_viewport().gui_get_focus_owner()
	if foc is LineEdit or foc is TextEdit:
		return
	var d := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q): d.x -= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): d.x += 1
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_Z): d.y -= 1
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): d.y += 1
	if d != Vector2.ZERO:
		cam += d.normalized() * 700.0 * delta / zoom
		_clamp_cam()
		queue_redraw()
	var now := Time.get_ticks_msec() / 1000.0
	if not pings.is_empty():
		pings = pings.filter(func(p: Array) -> bool: return now - float(p[1]) < 0.6)
		queue_redraw()


# ================================================================ souris

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(mb.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_pan = {"m": mb.position, "c": cam} if mb.pressed else {}
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if Input.is_key_pressed(KEY_SPACE):
						_pan = {"m": mb.position, "c": cam}
						return
					if paint_mode:
						_painting = true
						painted.emit(to_world(mb.position), true)
						return
					if not ghost.is_empty():
						placed.emit(to_world(mb.position))
						return
					_press = {"p": mb.position, "shift": mb.shift_pressed, "ctrl": mb.ctrl_pressed}
					if mb.double_click:
						double_clicked.emit(to_world(mb.position))
						_press = {}
				else:
					if not _pan.is_empty():
						_pan = {}
						return
					if _painting:
						_painting = false
						return
					if _press.is_empty():
						return
					var a: Vector2 = _press["p"]
					if a.distance_to(mb.position) > 6.0:
						var r := Rect2(to_world(a), Vector2.ZERO).expand(to_world(mb.position))
						rect_selected.emit(r, bool(_press["shift"]))
					else:
						clicked.emit(to_world(mb.position), bool(_press["shift"]), bool(_press["ctrl"]))
					_press = {}
					_drag_rect = Rect2()
					queue_redraw()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					right_clicked.emit(to_world(mb.position), mb.shift_pressed)
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _pan.is_empty():
			cam = Vector2(_pan["c"]) - (mm.position - Vector2(_pan["m"])) / zoom
			_clamp_cam()
			queue_redraw()
			return
		if _painting:
			painted.emit(to_world(mm.position), false)
			return
		if not _press.is_empty():
			_drag_rect = Rect2(Vector2(_press["p"]), Vector2.ZERO).expand(mm.position)
			queue_redraw()
		var w := to_world(mm.position)
		var h := ent_at(w)
		var hid: int = int(h[0]) if not h.is_empty() else 0
		if hid != hover_id:
			hover_id = hid
			queue_redraw()
		if not ghost.is_empty():
			queue_redraw()
	elif event is InputEventMagnifyGesture:
		_zoom_at((event as InputEventMagnifyGesture).position, (event as InputEventMagnifyGesture).factor)
	elif event is InputEventPanGesture:
		cam += (event as InputEventPanGesture).delta * 20.0 / zoom
		_clamp_cam()
		queue_redraw()


## Entite sous ce point (unites d'abord, puis batiments, puis ressources).
func ent_at(w: Vector2) -> Array:
	var best: Array = []
	var bd := INF
	var best_rank := 9
	for e in ents:
		var t := str(e[1])
		var kind := RtsData.kind_of(t)
		var p := Vector2(float(e[3]), float(e[4]))
		var r := _radius(kind, t) + 4.0
		var hit := false
		if kind == "building":
			var hs := float(RtsData.building(t)["size"]) * tile / 2.0
			hit = absf(w.x - p.x) <= hs and absf(w.y - p.y) <= hs
		else:
			hit = p.distance_to(w) <= r
		if not hit:
			continue
		var rank := 0 if kind == "unit" else (1 if kind == "building" else 2)
		var d := p.distance_to(w)
		if rank < best_rank or rank == best_rank and d < bd:
			best = e
			bd = d
			best_rank = rank
	return best


func row(id: int) -> Array:
	for e in ents:
		if int(e[0]) == id:
			return e
	return []


func _radius(kind: String, t: String) -> float:
	match kind:
		"building": return float(RtsData.building(t)["size"]) * tile / 2.0
		"node": return float(RtsData.node(t)["radius"])
	match str(RtsData.unit(t).get("domain", "terre")):
		"air": return 12.0
		"mer": return 14.0
	return 9.0 if t == "villageois" else 11.0


func ping(w: Vector2, col: Color) -> void:
	pings.append([w, Time.get_ticks_msec() / 1000.0, col])
	queue_redraw()


# ================================================================ dessin

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d1b2a"))
	if n == 0 or _terrain_tex == null:
		return
	var ws := world_size()
	var map_r := Rect2(to_screen(Vector2.ZERO), Vector2(ws, ws) * zoom)
	draw_texture_rect(_terrain_tex, map_r, false)
	var view_r := Rect2(cam - Vector2(80, 80), size / zoom + Vector2(160, 160))
	# zones
	if show_zones:
		for zn in zones:
			var z: Dictionary = zones[zn]
			if z.has("x"):
				var c := to_screen(Vector2(float(z["x"]), float(z["y"])))
				draw_arc(c, float(z["r"]) * zoom, 0, TAU, 48, Color(1, 1, 1, 0.55), 2.0)
				draw_string(get_theme_default_font(), c + Vector2(-30, -float(z["r"]) * zoom - 4), str(zn),
					HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(1, 1, 1, 0.8))
	# batiments ennemis memorises (sous le brouillard)
	for id in known:
		var k: Array = known[id]
		var kp := Vector2(float(k[1]), float(k[2]))
		if view_r.has_point(kp) and row(int(id)).is_empty():
			_draw_building(str(k[0]), kp, int(k[3]), 1.0, 0, false, 0.55)
	# ordre : ressources, batiments, unites (les avions au-dessus)
	var air: Array = []
	_wall_tiles.clear()   # murs / portes : pour tourner la palissade dans le sens du mur
	for e in ents:
		if str(e[1]) == "mur" or str(e[1]) == "porte":
			_wall_tiles[Vector2i(floori(float(e[3]) / tile), floori(float(e[4]) / tile))] = true
	for pass_i in 3:
		for e in ents:
			var t := str(e[1])
			var kind := RtsData.kind_of(t)
			var p := Vector2(float(e[3]), float(e[4]))
			if not view_r.has_point(p):
				continue
			if pass_i == 0 and kind == "node":
				_draw_node(t, p, int(e[0]) == hover_id)
			elif pass_i == 1 and kind == "building":
				_draw_sel(e, kind, t, p)
				_draw_building(t, p, int(e[2]), float(e[9]), int(e[8]), (int(e[7]) & 2) != 0, 1.0)
			elif pass_i == 2 and kind == "unit":
				if str(RtsData.unit(t).get("domain", "")) == "air":
					air.append(e)
					continue
				_draw_sel(e, kind, t, p)
				_draw_unit(e, t, p)
	for e in air:
		var p := Vector2(float(e[3]), float(e[4]))
		_draw_sel(e, "unit", str(e[1]), p)
		_draw_unit(e, str(e[1]), p)
	for pr in projs:
		var pp := to_screen(Vector2(float(pr[0]), float(pr[1])))
		var id := str(pr[2])
		var radius := maxf(2.0, (4.0 if id in ["missile", "bombe"] else 2.5) * zoom)
		draw_set_transform(pp, float(pr[3]) if pr.size() > 3 else 0.0)
		if not _draw_sprite("projectiles", id, Vector2.ZERO, radius * 3.5):
			draw_circle(Vector2.ZERO, radius, PROJ_COL.get(id, Color.BLACK))
		draw_set_transform(Vector2.ZERO)
	# brouillard
	if _fog_tex != null:
		draw_texture_rect(_fog_tex, map_r, false, Color.BLACK)
	# barres de vie, bulles (par-dessus le brouillard pour rester lisibles)
	for e in ents:
		var t := str(e[1])
		var kind := RtsData.kind_of(t)
		if kind == "node":
			continue
		var p := Vector2(float(e[3]), float(e[4]))
		if not view_r.has_point(p):
			continue
		var r := _radius(kind, t)
		var hp := float(e[5])
		var mx := float(e[6])
		if sel.has(int(e[0])) or hp < mx or int(e[0]) == hover_id:
			_bar(to_screen(p + Vector2(0, -r - 7)), r * 2.0 * zoom, hp / maxf(1.0, mx),
				Color("4caf50") if int(e[2]) == my_pid else Color("e53935"))
		if kind == "building" and (int(e[7]) & 1) != 0:
			_bar(to_screen(p + Vector2(0, r + 4)), r * 2.0 * zoom, float(e[9]), Color("ffca28"))
		var fl := int(e[7])
		if int(e[2]) == my_pid and (fl & 32) != 0:
			_badge(to_screen(p + Vector2(r * 0.8, -r * 0.9)), "{}", Color("4c97ff"))
		elif int(e[2]) == my_pid and (fl & 64) != 0:
			_badge(to_screen(p + Vector2(r * 0.8, -r * 0.9)), "M", Color("ff9800"))
		if str(e[10]) != "":
			_bubble(to_screen(p + Vector2(0, -r - 12)), str(e[10]), str(e[11]))
	for i in starts.size():
		var sp := to_screen(Vector2(float(starts[i][0]), float(starts[i][1])))
		var col: Color = Color(RtsSim.player_color(i))
		draw_circle(sp, 18.0 * zoom, Color(col, 0.6))
		draw_arc(sp, 18.0 * zoom, 0, TAU, 32, Color.WHITE, 2.0)
		draw_string(get_theme_default_font(), sp + Vector2(-10, 6), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 20, 18, Color.WHITE)
	# fantome de construction
	if not ghost.is_empty():
		_draw_ghost()
	for pg in pings:
		var age := Time.get_ticks_msec() / 1000.0 - float(pg[1])
		var col: Color = pg[2]
		col.a = 1.0 - age / 0.6
		draw_arc(to_screen(pg[0]), (6.0 + age * 30.0) * zoom, 0, TAU, 24, col, 2.0)
	if _drag_rect.size.length() > 6.0:
		draw_rect(_drag_rect, Color(0.3, 1, 0.4, 0.15))
		draw_rect(_drag_rect, Color(0.3, 1, 0.4, 0.9), false, 1.5)


func _draw_sel(e: Array, kind: String, t: String, p: Vector2) -> void:
	if not sel.has(int(e[0])):
		return
	var r := _radius(kind, t)
	var c := to_screen(p)
	if kind == "building":
		var hs := r * zoom + 3.0
		draw_rect(Rect2(c - Vector2(hs, hs), Vector2(hs, hs) * 2.0), Color("69f0ae"), false, 2.0)
	else:
		_ellipse(c + Vector2(0, r * 0.6 * zoom), r * 1.2 * zoom, r * 0.55 * zoom, Color("69f0ae"), 2.0)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, w)


## Mur dans une ligne verticale (voisins au-dessus / en dessous, pas a cote) :
## on dessine seulement le poteau de l'image ; les poteaux empiles font une palissade.
func _draw_wall_vertical(art: String, p: Vector2, c: Vector2, side: float, team: Color, alpha: float) -> bool:
	var tc := Vector2i(floori(p.x / tile), floori(p.y / tile))
	var horiz := _wall_tiles.has(tc + Vector2i(1, 0)) or _wall_tiles.has(tc + Vector2i(-1, 0))
	var vert := _wall_tiles.has(tc + Vector2i(0, 1)) or _wall_tiles.has(tc + Vector2i(0, -1))
	if horiz or not vert:
		return false
	var texture := RtsArt.texture("buildings", art, team)
	if texture == null:
		return false
	var tw := float(texture.get_width())
	var post := Rect2(tw * 2.0 / 64.0, 0, tw * 15.0 / 64.0, float(texture.get_height()))
	var w := side * 0.3
	var col := Color(1, 1, 1, alpha)
	# deux poteaux par case, decales, pour une palissade continue
	draw_texture_rect_region(texture, Rect2(c + Vector2(-w * 0.5, -side * 0.75), Vector2(w, side)), post, col)
	draw_texture_rect_region(texture, Rect2(c + Vector2(-w * 0.5, -side * 0.25), Vector2(w, side)), post, col)
	return true


func _draw_sprite(category: String, id: String, center: Vector2, side: float,
		team := Color.WHITE, alpha := 1.0) -> bool:
	var texture := RtsArt.texture(category, id, team)
	if texture == null:
		return false
	var extent := Vector2.ONE * side
	draw_texture_rect(texture, Rect2(center - extent * 0.5, extent), false, Color(1, 1, 1, alpha))
	return true


func _draw_node(t: String, p: Vector2, hov: bool) -> void:
	var c := to_screen(p)
	var r := float(RtsData.node(t)["radius"]) * zoom
	if _draw_sprite("resources", t, c, maxf(float(tile) * zoom, r * 2.25)):
		if hov:
			draw_arc(c, r + 3.0, 0, TAU, 24, Color(1, 1, 1, 0.7), 1.5)
		return
	match t:
		"arbre":
			draw_circle(c + Vector2(0, r * 0.55), r * 0.28, Color("5d4037"))
			draw_circle(c + Vector2(-r * 0.15, -r * 0.1), r * 0.9, Color("2e7d32"))
			draw_circle(c + Vector2(r * 0.25, -r * 0.3), r * 0.6, Color("388e3c"))
			draw_circle(c + Vector2(-r * 0.3, -r * 0.45), r * 0.35, Color("43a047"))
		"buisson":
			draw_circle(c, r * 0.85, Color("558b2f"))
			for o in [Vector2(-0.35, -0.2), Vector2(0.3, -0.3), Vector2(0.05, 0.3), Vector2(0.4, 0.2)]:
				draw_circle(c + o * r, r * 0.17, Color("e53935"))
		"poisson":
			_ellipse(c, r, r * 0.55, Color(1, 1, 1, 0.5), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, 0), c + Vector2(r * 0.1, -r * 0.25),
				c + Vector2(r * 0.4, 0), c + Vector2(r * 0.1, r * 0.25)]), Color("1565c0"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.4, 0), c + Vector2(r * 0.7, -r * 0.2),
				c + Vector2(r * 0.7, r * 0.2)]), Color("1565c0"))
		"carriere":
			# gros rochers gris clair cernes de noir + petit cube de pierre
			var rock := PackedVector2Array([c + Vector2(-r, r * 0.6), c + Vector2(-r * 0.7, -r * 0.4),
				c + Vector2(-r * 0.1, -r * 0.9), c + Vector2(r * 0.7, -r * 0.5), c + Vector2(r, r * 0.6)])
			draw_colored_polygon(rock, Color("cfd8dc"))
			draw_polyline(rock + PackedVector2Array([rock[0]]), Color("263238"), 2.0)
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.1), Vector2(r * 0.6, r * 0.55)), Color("90a4ae"))
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 0.1), Vector2(r * 0.6, r * 0.55)), Color("263238"), false, 1.5)
		"mine":
			# rocher sombre avec pepites jaunes brillantes
			var rock := PackedVector2Array([c + Vector2(-r, r * 0.6), c + Vector2(-r * 0.6, -r * 0.6),
				c + Vector2(r * 0.2, -r * 0.9), c + Vector2(r, r * 0.6)])
			draw_colored_polygon(rock, Color("5d4037"))
			draw_polyline(rock + PackedVector2Array([rock[0]]), Color("1b0f0a"), 2.0)
			for o in [Vector2(-0.45, 0.2), Vector2(0.05, -0.35), Vector2(0.45, 0.3), Vector2(0.0, 0.25)]:
				draw_circle(c + o * r, r * 0.17, Color("ffeb3b"))
				draw_arc(c + o * r, r * 0.17, 0, TAU, 10, Color("f57f17"), 1.0)
		_:
			draw_circle(c, r, Color.GRAY)
	if hov:
		draw_arc(c, r + 3.0, 0, TAU, 24, Color(1, 1, 1, 0.7), 1.5)


func _draw_building(t: String, p: Vector2, owner: int, built: float, level: int, gate_open: bool, alpha: float) -> void:
	var d := RtsData.building(t)
	var hs := float(d["size"]) * tile / 2.0 * zoom
	var c := to_screen(p)
	var pc: Color = colors.get(owner, Color.GRAY)
	var art := RtsArt.building_id(t, level, built, gate_open)
	if t == "mur" and _draw_wall_vertical(art, p, c, hs * 2.0, pc, alpha):
		return
	if _draw_sprite("buildings", art, c, hs * 2.0, pc, alpha):
		return
	var a := alpha * (0.55 if built < 1.0 else 1.0)
	var body := Rect2(c - Vector2(hs, hs) + Vector2(2, 2), Vector2(hs, hs) * 2.0 - Vector2(4, 4))
	match t:
		"mur", "porte":
			var stone: Color = [Color("a1887f"), Color("9e9e9e"), Color("78909c")][clampi(level, 0, 2)]
			stone.a = a
			if t == "porte" and gate_open:
				draw_rect(Rect2(body.position, Vector2(body.size.x * 0.25, body.size.y)), stone)
				draw_rect(Rect2(body.position + Vector2(body.size.x * 0.75, 0), Vector2(body.size.x * 0.25, body.size.y)), stone)
			else:
				draw_rect(body, stone)
				draw_rect(body, Color(0, 0, 0, 0.35 * a), false, 1.0)
			if t == "porte":
				draw_rect(Rect2(body.position + Vector2(0, body.size.y * 0.4), Vector2(body.size.x, body.size.y * 0.2)), Color(pc, a))
			else:
				draw_line(body.position + Vector2(0, body.size.y / 2), body.end - Vector2(0, body.size.y / 2), Color(0, 0, 0, 0.25 * a), 1.0)
			return
		"tour":
			var tc: Color = [Color("a1887f"), Color("bdbdbd"), Color("90a4ae"), Color("78909c"), Color("607d8b")][clampi(level, 0, 4)]
			draw_rect(body, Color(tc, a))
			for i in 3:
				draw_rect(Rect2(body.position + Vector2(i * body.size.x / 2.5, -4 * zoom), Vector2(body.size.x / 5, 5 * zoom)), Color(tc, a))
			draw_rect(Rect2(c - Vector2(hs * 0.3, hs * 0.1), Vector2(hs * 0.6, hs * 0.5)), Color(0.15, 0.1, 0.05, a))
			draw_rect(Rect2(body.position, Vector2(body.size.x, 4 * zoom)), Color(pc, a))
			_stars(c + Vector2(0, hs - 4), level)
			return
		"ferme":
			draw_rect(body, Color(Color("c5a35a"), a))
			for i in 5:
				var y := body.position.y + body.size.y * (i + 0.5) / 5.0
				draw_line(Vector2(body.position.x + 3, y), Vector2(body.end.x - 3, y), Color(Color("7cb342"), a), 3.0 * zoom)
			draw_rect(body, Color(pc, a * 0.9), false, 2.0)
			return
	# batiment generique : murs + toit a la couleur du joueur
	var wall_col: Color = {"hotel_de_ville": Color("efebe9"), "maison": Color("ffe0b2"), "caserne": Color("bcaaa4"),
		"ecurie": Color("d7ccc8"), "garage": Color("b0bec5"), "universite": Color("e1f5fe"), "forge": Color("8d6e63"),
		"armurerie": Color("a1887f"), "port": Color("d7ccc8"), "aeroport": Color("cfd8dc")}.get(t, Color("d7ccc8"))
	var roof_h := body.size.y * 0.45
	draw_rect(Rect2(body.position + Vector2(0, roof_h * 0.6), Vector2(body.size.x, body.size.y - roof_h * 0.6)), Color(wall_col, a))
	draw_colored_polygon(PackedVector2Array([body.position + Vector2(-2, roof_h), body.position + Vector2(body.size.x / 2, -2),
		body.position + Vector2(body.size.x + 2, roof_h)]), Color(pc.darkened(0.1), a))
	draw_rect(Rect2(c + Vector2(-hs * 0.18, hs * 0.35), Vector2(hs * 0.36, hs * 0.6)), Color(Color("5d4037"), a))
	if t != "maison" and hs > 14.0:
		var lbl := RtsData.label(t)
		var fs := clampi(int(11 * zoom), 8, 16)
		draw_string(get_theme_default_font(), Vector2(body.position.x, c.y + fs * 0.1), lbl.substr(0, 14),
			HORIZONTAL_ALIGNMENT_CENTER, body.size.x, fs, Color(0.1, 0.1, 0.1, a))
	if built < 1.0:
		for i in 4:
			var x := body.position.x + body.size.x * (i + 0.5) / 4.0
			draw_line(Vector2(x, body.position.y), Vector2(x, body.end.y), Color(0.4, 0.25, 0.1, 0.8), 2.0)


func _stars(c: Vector2, level: int) -> void:
	for i in level:
		draw_circle(c + Vector2((i - (level - 1) / 2.0) * 7.0 * zoom, 0), 2.5 * zoom, Color("ffeb3b"))


func _draw_unit_animation(e: Array, id: String, center: Vector2, team: Color) -> bool:
	if e.size() < 16:
		return false
	var facing := clampi(int(e[13]), 0, DIRECTION_COLUMNS.size() - 1)
	var pose := int(e[14])
	var elapsed := maxf(float(e[15]), 0.0)
	var row := 0
	var atlas := id
	match pose:
		RtsSim.Pose.WALK:
			row = WALK_FRAMES[int(elapsed * 8.0) % WALK_FRAMES.size()]
		RtsSim.Pose.ATTACK:
			row = 4 if elapsed < 0.16 else 3
		_:
			if id == "villageois" and WORK_ATLASES.has(pose):
				atlas = WORK_ATLASES[pose]
				row = int(elapsed * 5.0) % 2
	var tex := RtsArt.texture("animations", atlas, team)
	if tex == null:
		return false
	var column: int = DIRECTION_COLUMNS[facing]
	var source := Rect2(column * ANIM_CELL, row * ANIM_CELL, ANIM_CELL, ANIM_CELL)
	var side := float(tile) * zoom
	var flip := -1.0 if facing == RtsSim.Facing.WEST else 1.0
	if pose == RtsSim.Pose.WALK and row != 0:
		center.y -= side * 0.025
	elif pose == RtsSim.Pose.ATTACK and row == 4:
		center += FACING_VECTORS[facing] * side * 0.10 * (1.0 - elapsed / 0.16)
	draw_set_transform(center, 0.0, Vector2(flip, 1.0))
	draw_texture_rect_region(tex, Rect2(Vector2.ONE * -side * 0.5, Vector2.ONE * side), source)
	draw_set_transform(Vector2.ZERO)
	if id == "villageois" and atlas == id and (int(e[7]) & 4) != 0:
		var horizontal := facing == RtsSim.Facing.EAST or facing == RtsSim.Facing.WEST
		var carried := center + Vector2(side * 0.25 * flip if horizontal else 0.0, side * 0.13)
		_draw_sprite("icons", str(e[9]), carried, side * 0.43)
	return true


func _draw_unit(e: Array, t: String, p: Vector2) -> void:
	var d := RtsData.unit(t)
	var c := to_screen(p)
	var pc: Color = colors.get(int(e[2]), Color.GRAY)
	var r := _radius("unit", t) * zoom
	if _draw_unit_animation(e, t, c, pc):
		_cargo(e, c, r)
		return
	var art := t
	if t == "villageois" and (int(e[7]) & 4) != 0 and not str(e[9]).is_empty():
		art += "_" + str(e[9])
	if _draw_sprite("units", art, c, float(tile) * zoom, pc):
		_cargo(e, c, r)
		return
	var dom := str(d.get("domain", "terre"))
	var tags: Array = d.get("tags", [])
	if dom == "air":
		draw_circle(c + Vector2(6, 10) * zoom, r * 0.7, Color(0, 0, 0, 0.25))
		var pts := PackedVector2Array([c + Vector2(r, 0), c + Vector2(-r * 0.7, -r * 0.8), c + Vector2(-r * 0.3, 0),
			c + Vector2(-r * 0.7, r * 0.8)])
		draw_colored_polygon(pts, pc)
		draw_polyline(pts + PackedVector2Array([pts[0]]), pc.darkened(0.5), 1.5)
		if t == "helicoptere":
			draw_line(c + Vector2(-r * 1.2, -r * 0.2), c + Vector2(r * 1.2, r * 0.2), Color(0.1, 0.1, 0.1), 1.5)
		return
	if dom == "mer":
		var hull := PackedVector2Array([c + Vector2(-r, -r * 0.3), c + Vector2(r * 0.7, -r * 0.3), c + Vector2(r * 1.1, 0),
			c + Vector2(r * 0.7, r * 0.45), c + Vector2(-r * 0.8, r * 0.45)])
		draw_colored_polygon(hull, Color("6d4c41"))
		draw_rect(Rect2(c + Vector2(-r * 0.6, -r * 0.3), Vector2(r * 1.1, r * 0.35)), pc)
		draw_line(c + Vector2(0, -r * 0.3), c + Vector2(0, -r * 1.1), Color("3e2723"), 1.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.1), c + Vector2(r * 0.6, -r * 0.5),
			c + Vector2(0, -r * 0.45)]), Color.WHITE)
		_cargo(e, c, r)
		return
	# terre : petit personnage rond (style Gloupon) ou vehicule
	if tags.has("vehicule") or t.begins_with("tank") or t.begins_with("voiture"):
		draw_rect(Rect2(c - Vector2(r, r * 0.65), Vector2(r * 2, r * 1.3)), pc.darkened(0.15))
		draw_rect(Rect2(c - Vector2(r, r * 0.65), Vector2(r * 2, r * 1.3)), Color(0, 0, 0, 0.5), false, 1.5)
		draw_circle(c, r * 0.45, pc.lightened(0.2))
		draw_line(c, c + Vector2(r * 1.3, 0), Color("263238"), 3.0 * zoom)
		return
	if tags.has("cavalier") or t.begins_with("cavalier"):
		_ellipse(c + Vector2(0, r * 0.35), r * 1.1, r * 0.5, Color("6d4c41"), r * 0.6)
	draw_circle(c, r, pc)
	draw_arc(c, r, 0, TAU, 20, pc.darkened(0.45), 1.5)
	draw_circle(c + Vector2(-r * 0.33, -r * 0.2), r * 0.25, Color.WHITE)
	draw_circle(c + Vector2(r * 0.33, -r * 0.2), r * 0.25, Color.WHITE)
	draw_circle(c + Vector2(-r * 0.28, -r * 0.18), r * 0.11, Color.BLACK)
	draw_circle(c + Vector2(r * 0.38, -r * 0.18), r * 0.11, Color.BLACK)
	# arme
	var ws: Array = d.get("weapons", [])
	if t == "villageois":
		var res := str(e[9])
		if res != "" and (int(e[7]) & 4) != 0:
			draw_circle(c + Vector2(r * 0.9, r * 0.5), r * 0.4, RES_COL.get(res, Color.WHITE))
	elif not ws.is_empty():
		var pj := str(ws[0].get("proj", ""))
		if pj == "":
			draw_line(c + Vector2(r * 0.7, r * 0.3), c + Vector2(r * 1.5, -r * 0.6), Color("eceff1"), 2.0 * zoom)
		elif pj == "fleche":
			draw_arc(c + Vector2(r * 1.0, 0), r * 0.7, -PI / 2, PI / 2, 10, Color("5d4037"), 2.0 * zoom)
		else:
			draw_line(c + Vector2(r * 0.5, r * 0.2), c + Vector2(r * 1.6, r * 0.2), Color("263238"), 3.0 * zoom)


func _cargo(e: Array, c: Vector2, r: float) -> void:
	if int(e[12]) > 0:
		draw_string(get_theme_default_font(), c + Vector2(-r, r * 1.6), "%d" % int(e[12]), HORIZONTAL_ALIGNMENT_CENTER,
			r * 2.0, 11, Color.WHITE)


func _bar(c: Vector2, w: float, f: float, col: Color) -> void:
	w = maxf(w, 16.0)
	draw_rect(Rect2(c - Vector2(w / 2, 2), Vector2(w, 4)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(c - Vector2(w / 2, 2), Vector2(w * clampf(f, 0, 1), 4)), col)


func _badge(c: Vector2, txt: String, col: Color) -> void:
	draw_circle(c, 7, col)
	draw_string(get_theme_default_font(), c + Vector2(-7, 4), txt, HORIZONTAL_ALIGNMENT_CENTER, 14, 10, Color.WHITE)


func _bubble(c: Vector2, txt: String, lvl: String) -> void:
	var font := get_theme_default_font()
	var fs := 12
	var w := minf(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 220.0) + 12.0
	var r := Rect2(c - Vector2(w / 2, 20), Vector2(w, 18))
	var sb := StyleBoxFlat.new()
	sb.bg_color = SAY_COL.get(lvl, Color.WHITE)
	sb.set_corner_radius_all(6)
	sb.border_color = Color(0, 0, 0, 0.5)
	sb.set_border_width_all(1)
	draw_style_box(sb, r)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -2), c + Vector2(4, -2), c + Vector2(0, 4)]), sb.bg_color)
	draw_string(font, r.position + Vector2(6, 13), txt, HORIZONTAL_ALIGNMENT_LEFT, w - 10, fs, Color(0.1, 0.1, 0.1))


func _draw_ghost() -> void:
	var bt := str(ghost["bt"])
	var sz := int(RtsData.building(bt)["size"])
	var col := Color(0.3, 1, 0.4, 0.45) if ghost.get("ok", false) else Color(1, 0.3, 0.3, 0.45)
	var cells: Array = ghost.get("cells", [ghost["tc"]])
	for tc in cells:
		var r := Rect2(to_screen(Vector2(tc) * tile), Vector2(sz, sz) * tile * zoom)
		draw_rect(r, col)
		_draw_sprite("buildings", RtsArt.building_id(bt, 0, 0.0, false), r.get_center(), r.size.x,
			colors.get(my_pid, Color.WHITE), 0.65)
		draw_rect(r, Color(col, 0.9), false, 2.0)
