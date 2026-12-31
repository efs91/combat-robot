class_name RpgView
extends Control
## Dessin du monde du mode Jeu de role (vue de dessus). Ne connait que la vue envoyee par le monde
## (rows compactes) et le terrain par secteurs. La camera suit le Gloupon du joueur.
## Les textures de carte et les sprites sont dans res://assets/rpg/.

signal clicked_ground(p: Vector2)
signal lache                       # le bouton qui faisait suivre la souris est relâché : on s'arrête
signal clicked_ent(id: int, kind: String)
signal hovered(id: int)

const GLOUPON := preload("res://assets/sprites/gloupon.png")
const GLOUPON_DIRECTIONS := preload("res://assets/sprites/gloupon_directions.png")
const GLOUPON_ATTAQUE := preload("res://assets/sprites/gloupon_attaque.png")   # colonnes : élan, départ, le coup touche, retour ; lignes : face, dos (tools/poses_2d.py)
const TERRAIN_SHADER := preload("res://scripts/rpg/rpg_terrain.gdshader")
const TownBuildings := preload("res://scripts/rpg/rpg_town_buildings.gd")
const TERRAIN_PATH := "res://assets/rpg/tuiles/"
const TERRAIN_MATERIALS := [&"herbe", &"foret", &"boue", &"sable", &"neige", &"chemin", &"pave", &"eau"]
const TREES := [["chene", "arbre_ronde", "erable"], ["saule", "cypres", "paletuvier"],
	["chene", "arbre_ronde", "erable"], ["sapin", "epicea", "pin_givre"],
	["erable", "chene", "erable"], ["pin_givre", "epicea", "arbre_ronde"]]
const ROCKS := ["rocher", "rocher", "rocher_sable", "rocher_givre", "rocher_sable", "rocher_givre"]
const CELL := 192.0
const ACTION_AGE := 15
const ACTION_KIND := 16
const DIRECTION := 17
const HIT_AGE := 18
const FALL_AGE := 19
const LOOK := 20                   # equipement visible (personnages)
const ACTION_SKILL := 21
const MOUNT := 23                  # transport chevauche (0 : a pied)
const RIDE_HEIGHT := 24.0          # hauteur du cavalier au-dessus du sol
const GUILDE := 27                 # nom de sa guilde ("" : aucune)
const HORSE := 24                  # niveau du cheval monte (0 : a pied)
const HORSE_SIZE := 112.0          # cote d'une case de la planche du cheval (tools/chevaux_2d.py)
const HORSE_FRAMES := 9            # colonnes : a l'arret, puis 8 images de galop ; lignes : profil, face, dos
const JOB := 22                    # metier du personnage en tenue ("" sinon)
const SKILL_FX_PATH := "res://assets/rpg/effets/"
const WORN_TINTS := [Color("c39466"), Color("ef9a6b"), Color("dcb56b"),
	Color("a1aec4"), Color("c2d4eb"), Color("f0edf5"), Color("73dcff"),
	Color("c1a0ff"), Color("ff866f"), Color("9bb9ff")]
const TCOL := {RpgWorld.T_GRASS: Color("91b343"), RpgWorld.T_FOREST: Color("447b3e"),
	RpgWorld.T_WATER: Color("2599b6"), RpgWorld.T_ROAD: Color("d89b52"),
	RpgWorld.T_TOWN: Color("e2be86"), RpgWorld.T_WALL: Color("92724a"),
	RpgWorld.T_FLOWERS: Color("a6c85b"), RpgWorld.T_SAND: Color("efbd77"),
	RpgWorld.T_SNOW: Color("e1edf6"), RpgWorld.T_MUD: Color("76674a"), RpgWorld.T_ROCK: Color("a48f78")}
const ROW_KIND := 1

var tile := 32
var sector := 32
var w := 192
var h := 192
var terr := PackedByteArray()      # cases connues (255 = pas encore chargee)
var _terrain_pixels := PackedByteArray() # paires [type de sol, biome] lues par le shader
var _terrain_texture: ImageTexture
var _terrain_material: ShaderMaterial
var _terrain_dirty := false
var _map_biome := Callable()
var _overview := false
var buildings: Array = []
var _visible_buildings: Array[Dictionary] = []
# batiments photographies dans Rare Earth Road Online (tools/batiments_2d.py), du fond vers l'avant
const PHOTOS := "res://rpg/batiments.json"
const PHOTO_PATH := "res://assets/rpg/batiments/"
const PHOTO_LOADS := 4             # images chargees au plus par image dessinee : pas d'a-coup en arrivant dans une ville
var _photo_towns: Array = []       # par ville : {"rect", "photos"}
var _photo_loads := 0
var _photo_cells := {}             # case cachee par une photo -> 0 : pave dessous, 1 : herbe, 2 : eau d'une mare
var _planters := {}                # cases bloquees qu'aucune photo ne cache : une jardiniere
var _shop_photos := {}             # coin de la boutique -> sa photo
var cam := Vector2.ZERO
var zoom := 1.0
var rows: Array = []
var by_id := {}
var me_id := 0
var target_id := 0
var hover_id := 0
var fx_seen := {}
var floating: Array = []           # [pos, texte, couleur, age]
var skill_fx: Array[RpgSkillFx] = []
var _disp := {}                    # id -> position affichee (lissage)
var _from := {}                    # id -> position affichee au moment du dernier instantane
var _to := {}                      # id -> position du dernier instantane
var _snap_at := 0.0                # heure (_t) du dernier instantane
var _snap_dt := 0.1                # intervalle moyen entre deux instantanes
var mini_img: Image                # mini-carte, mise a jour secteur par secteur
var _t := 0.0
var _motion_time := 0.0
var _lag := {}                     # id -> temps perdu par un monstre ralenti ou fige : son animation suit
var _snapshot_time := -1.0
var _snapshot_received := 0.0
var _paused := false
var _greet_id := 0
var _greet_at := -10.0
var _textures := {}
var font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	font = ThemeDB.fallback_font
	_terrain_material = ShaderMaterial.new()
	_terrain_material.shader = TERRAIN_SHADER
	for parameter in TERRAIN_MATERIALS:
		_terrain_material.set_shader_parameter(parameter, _tex(TERRAIN_PATH + str(parameter) + ".png"))
	var ground := ColorRect.new()
	ground.name = "Sol"
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.show_behind_parent = true
	ground.material = _terrain_material
	add_child(ground)
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(p_w: int, p_h: int, p_tile: int, p_sector: int, overview: Image = null,
		map_biome := Callable()) -> void:
	w = p_w
	h = p_h
	tile = p_tile
	sector = p_sector
	terr.resize(w * h)
	terr.fill(255)
	_map_biome = map_biome
	_overview = overview != null
	_terrain_texture = null
	_terrain_dirty = true
	_load_photos()
	if _map_biome.is_valid():
		var texture_data := Image.create_empty(w, h, false, Image.FORMAT_RG8)
		texture_data.fill(Color(1.0, 0.0, 0.0))
		_terrain_pixels = texture_data.get_data()
		mini_img = overview if _overview else Image.create(w, h, false, Image.FORMAT_RGB8)
		if not _overview:
			mini_img.fill(Color("0f141b"))
		return
	_terrain_pixels.resize(w * h * 2)
	_terrain_pixels.fill(0)
	for i in w * h:
		_terrain_pixels[i * 2] = 255
	var biomes := {"marais": 1, "desert": 2, "neige": 3, "forges": 4, "citadelle": 5}
	for region in RpgData.rules().get("regions", []):
		var biome := int(biomes.get(region["biome"], 0))
		for y in range(clampi(int(region["y0"]), 0, h), clampi(int(region["y1"]), 0, h)):
			for x in range(clampi(int(region["x0"]), 0, w), clampi(int(region["x1"]), 0, w)):
				_terrain_pixels[(y * w + x) * 2 + 1] = biome
	_terrain_texture = null
	_terrain_dirty = true
	mini_img = Image.create(w, h, false, Image.FORMAT_RGB8)
	mini_img.fill(Color("0f141b"))


## Les photos des villes n'existent que pour le monde des Grandes Routes.
func _load_photos() -> void:
	_photo_towns.clear()
	_photo_cells.clear()
	_planters.clear()
	_shop_photos.clear()
	if not _map_biome.is_valid() or not FileAccess.file_exists(PHOTOS):
		return
	var towns: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PHOTOS))
	for id in towns:
		var town := {"rect": Rect2(), "photos": []}
		for p: Dictionary in towns[id]["photos"]:
			var body: Array = p["corps"]
			var photo := {"tex": PHOTO_PATH + str(p["image"]), "alpha": 1.0, "flat": p.has("plat"), "depth": float(p["sol"]) * tile,
				"rect": Rect2(p["x"] * tile, p["y"] * tile, p["l"] * tile, p["h"] * tile),
				"body": Rect2(body[0] * tile, body[1] * tile, body[2] * tile, body[3] * tile)}
			if p.has("boutique"):
				photo["shop"] = Vector2i(int(p["boutique"][0]), int(p["boutique"][1]))
				_shop_photos[photo["shop"]] = photo
			town["rect"] = photo["rect"] if town["photos"].is_empty() else (town["rect"] as Rect2).merge(photo["rect"])
			town["photos"].append(photo)
		for c: Array in towns[id]["cases"]:
			_photo_cells[Vector2i(int(c[0]), int(c[1]))] = int(c[2])
			if c.size() > 3:
				_planters[Vector2i(int(c[0]), int(c[1]))] = true
		town["photos"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["depth"] < b["depth"])
		_photo_towns.append(town)


## Les photos a l'ecran, du fond vers l'avant (celles posees au sol sont dessinees tout de suite).
## Les images d'une ville quittee sont liberees.
func _visible_photos(seen: Rect2) -> Array:
	var out: Array = []
	_photo_loads = PHOTO_LOADS
	for town: Dictionary in _photo_towns:
		if not seen.intersects(town["rect"]):
			if town.has("loaded"):
				town.erase("loaded")
				for photo: Dictionary in town["photos"]:
					_textures.erase(photo["tex"])
			continue
		town["loaded"] = true
		for photo: Dictionary in town["photos"]:
			if seen.intersects(photo["rect"]):
				if photo["flat"]:
					_draw_photo(photo)
				else:
					out.append(photo)
	return out


func _photo_tex(path: String) -> Texture2D:
	if not _textures.has(path):
		if _photo_loads <= 0:
			return null
		_photo_loads -= 1
	return _tex(path)


## Recoit le terrain d'un secteur (sx, sy) : sector * sector octets.
func set_sector(sx: int, sy: int, data: PackedByteArray) -> void:
	for y in sector:
		for x in sector:
			var gx := sx * sector + x
			var gy := sy * sector + y
			if gx >= 0 and gy >= 0 and gx < w and gy < h and y * sector + x < data.size():
				terr[gy * w + gx] = data[y * sector + x]
				_terrain_pixels[(gy * w + gx) * 2] = terr[gy * w + gx]
				if _photo_cells.has(Vector2i(gx, gy)):   # sous une maison photographiee : le sol d'a cote
					_terrain_pixels[(gy * w + gx) * 2] = [RpgWorld.T_TOWN, RpgWorld.T_GRASS, RpgWorld.T_WATER][_photo_cells[Vector2i(gx, gy)]]
				_terrain_dirty = true
				if _map_biome.is_valid():
					_terrain_pixels[(gy * w + gx) * 2 + 1] = _map_biome.call(gx, gy)
				if not _overview and mini_img != null:
					mini_img.set_pixel(gx, gy, TCOL.get(int(data[y * sector + x]), Color("0f141b")))


func has_overview() -> bool:
	return _overview


func has_sector(sx: int, sy: int) -> bool:
	var gx := mini(sx * sector, w - 1)
	var gy := mini(sy * sector, h - 1)
	return terr[gy * w + gx] != 255


## Secteurs manquants autour d'une position (pour les demander au monde).
func missing_sectors(p: Vector2, ring := 1) -> Array:
	var out: Array = []
	var sx := int(p.x / tile) / sector
	var sy := int(p.y / tile) / sector
	var sw := (w + sector - 1) / sector
	var sh := (h + sector - 1) / sector
	for dy in range(-ring, ring + 1):
		for dx in range(-ring, ring + 1):
			var q := Vector2i(sx + dx, sy + dy)
			if q.x >= 0 and q.y >= 0 and q.x < sw and q.y < sh and not has_sector(q.x, q.y):
				out.append(q)
	return out


## Secteurs pas encore recus, sur tout le monde (pour la carte du monde), au plus `limit`.
func all_missing_sectors(limit: int, skip: Dictionary = {}) -> Array:
	var out: Array = []
	var sw := (w + sector - 1) / sector
	var sh := (h + sector - 1) / sector
	for sy in sh:
		for sx in sw:
			if not has_sector(sx, sy) and not skip.has("%d,%d" % [sx, sy]):
				out.append(Vector2i(sx, sy))
				if out.size() >= limit:
					return out
	return out


var _fiche: Dictionary = {}
var _signes := {}                # PNJ -> ce qu'il a pour moi (RpgQuetes.signe), refait à chaque vue


## « ! » or : une nouvelle quête ; « ? » vert : il m'attend ; « ? » gris : j'ai une des siennes en cours.
func _draw_signe(r: Array, at: Vector2) -> void:
	var qui := str(r[2])
	if not _signes.has(qui):
		_signes[qui] = "" if int(r[8]) & RpgQuetes.COMPAGNON else RpgQuetes.signe(_fiche, qui)
	var etat := str(_signes[qui])
	if etat != "":
		var haut := at + Vector2(0, -26 + sin(_t * 2.4) * 2.0)
		draw_circle(haut, 11.0, Color("3e2723"))
		draw_circle(haut, 9.0, {"nouvelle": Color("ffca28"), "finie": Color("66bb6a"), "en_cours": Color("b0bec5")}[etat])
		draw_string(ThemeDB.fallback_font, haut + Vector2(-8, 6), "!" if etat == "nouvelle" else "?", HORIZONTAL_ALIGNMENT_CENTER, 16, 16, Color("3e2723"))


func set_view(v: Dictionary) -> void:
	_fiche = v.get("c", {})
	_signes = {}
	rows = v.get("e", [])
	var stamp := float(v.get("t", _snapshot_time))
	if stamp != _snapshot_time:
		_snapshot_received = _motion_time
		_snapshot_time = stamp
		# interpolation : on part de la position affichee et on rejoint la nouvelle en un intervalle
		var gap := _t - _snap_at
		if gap > 0.02 and gap < 1.0:
			_snap_dt = lerpf(_snap_dt, gap, 0.25)
		_snap_at = _t
		var nf := {}
		var nt := {}
		for r in rows:
			var id := int(r[0])
			var p := Vector2(float(r[3]), float(r[4]))
			var cur: Vector2 = _disp.get(id, p)
			nf[id] = p if cur.distance_to(p) > 200.0 else cur
			nt[id] = p
		_from = nf
		_to = nt
	_paused = bool(v.get("c", {}).get("pause", false))
	me_id = int(v.get("me", 0))
	by_id = {}
	for r in rows:
		by_id[int(r[0])] = r
	for f in v.get("fx", []):
		var fid := int(f["id"])
		if fx_seen.has(fid):
			continue
		fx_seen[fid] = _t
		var spell: Dictionary = f.get("skill", {})
		if RpgSkillFx.STYLES.has(str(spell.get("id", ""))):
			var age := maxf(stamp - float(f["t"]), 0.0)
			var anim := RpgSkillFx.new(spell, _motion_time - maxf(age - 0.08, 0.0))
			if age < anim.duration:
				skill_fx.append(anim)
		if str(f["txt"]) != "":
			# ecarte les textes qui apparaissent au meme endroit (sinon ils se chevauchent)
			var fp := Vector2(float(f["x"]), float(f["y"]))
			var n := 0
			for o in floating:
				if float(o[3]) < 0.7 and (o[0] as Vector2).distance_to(fp) < 60.0:
					n += 1
			fp += Vector2((18.0 if n % 2 == 1 else -18.0) * float(mini(n, 1)), -24.0 * n)
			var k := str(f["k"])
			floating.append([fp, str(f["txt"]), _fx_color(k), 0.0, k in ["crit", "level", "xp", "burn"], k == "xp"])
	if fx_seen.size() > 400:
		for k in fx_seen.keys():
			if _t - float(fx_seen[k]) > 5.0:
				fx_seen.erase(k)
	queue_redraw()


func _fx_color(k: String) -> Color:
	match k:
		"hurt": return Color("ff5252")
		"crit": return Color("ffd740")
		"burn": return Color("ff8a3d")
		"heal": return Color("69f0ae")
		"mana": return Color("40c4ff")
		"xp": return Color("b388ff")
		"level": return Color("ffeb3b")
		"skill": return Color("ce93d8")
		"gold": return Color("ffd54f")
		"miss": return Color("cfd8dc")
		"item": return Color("ffffff")
	return Color.WHITE


func row(id: int) -> Array:
	return by_id.get(id, [])


func play_greeting(id: int) -> void:
	_greet_id = id
	_greet_at = _motion_time


func me_pos() -> Vector2:
	var r := row(me_id)
	return Vector2(float(r[3]), float(r[4])) if not r.is_empty() else cam


func to_screen(p: Vector2) -> Vector2:
	return (p - cam) * zoom + size / 2.0


func to_world(s: Vector2) -> Vector2:
	return (s - size / 2.0) / zoom + cam


## Un clic : j'y vais. Le bouton reste enfoncé sur le sol : je suis la souris, et je m'arrête quand on relâche.
const TENU := 0.3                  # s : au-delà, ce n'est plus un clic
var _tenu := 0                     # le bouton enfoncé (0 : aucun)
var _tenu_a := 0.0
var _suit := false
var _suite_a := 0.0
var _suite := Vector2.INF

func suit_la_souris() -> bool:
	return _suit


func _suivre_souris() -> void:
	if _tenu == 0 or (_t - _tenu_a < TENU and Input.is_mouse_button_pressed(_tenu)):
		return
	var seul: bool = bool(_fiche.get("prog", false)) or bool(_fiche.get("dead", false))   # mon programme décide, ou je suis à terre
	if seul or not Input.is_mouse_button_pressed(_tenu):
		if _suit and not seul:
			lache.emit()
		_tenu = 0
		_suit = false
		return
	if not _suit:
		_suit = true
		_suite = Vector2.INF
	if _t < _suite_a:
		return
	var moi := me_pos()
	var vers := (to_world(get_local_mouse_position()) - moi).limit_length(16.0 * tile)
	if vers.length() < 20.0:
		return
	var but := moi + vers
	while not _libre(but) and but.distance_to(moi) > tile:   # la souris est sur l'eau, un mur... : juste devant
		but -= vers.normalized() * tile * 0.5
	if but.distance_to(moi) > tile * 0.6 and but.distance_to(_suite) > 6.0:
		_suite = but
		_suite_a = _t + 0.15
		clicked_ground.emit(but)


## Une case pas encore reçue est libre.
func _libre(p: Vector2) -> bool:
	var x := floori(p.x / tile)
	var y := floori(p.y / tile)
	return x >= 0 and y >= 0 and x < w and y < h and terr[y * w + x] not in [RpgWorld.T_FOREST, RpgWorld.T_WATER, RpgWorld.T_WALL, RpgWorld.T_ROCK]


func _process(delta: float) -> void:
	_t += delta
	_suivre_souris()
	if not _paused:
		_motion_time += delta
	var f := clampf((_t - _snap_at) / maxf(0.03, _snap_dt), 0.0, 1.0)
	var nd := {}
	for r in rows:
		var id := int(r[0])
		var p := Vector2(float(r[3]), float(r[4]))
		var a: Vector2 = _from.get(id, p)
		var b: Vector2 = _to.get(id, p)
		nd[id] = a.lerp(b, f)
		if str(r[1]) == "mob" and int(r[8]) & (512 | 256 | 32) != 0 and not _paused:
			_lag[id] = float(_lag.get(id, 0.0)) + delta * (1.0 if int(r[8]) & (256 | 32) != 0 else 0.55)
	_disp = nd
	if _lag.size() > 100:
		for id in _lag.keys():
			if not nd.has(id):
				_lag.erase(id)
	if me_id != 0:
		var target: Vector2 = _disp.get(me_id, me_pos())
		cam = target if cam.distance_to(target) > 400.0 else cam.lerp(target, minf(1.0, delta * 10.0))
	var i := 0
	while i < floating.size():
		floating[i][3] = float(floating[i][3]) + delta
		if float(floating[i][3]) > (2.2 if floating[i].size() > 5 and floating[i][5] else 1.5):
			floating.remove_at(i)
		else:
			i += 1
	for index in range(skill_fx.size() - 1, -1, -1):
		if _motion_time - skill_fx[index].started >= skill_fx[index].duration:
			skill_fx.remove_at(index)
	queue_redraw()


func _pos(r: Array) -> Vector2:
	return _disp.get(int(r[0]), Vector2(float(r[3]), float(r[4])))


# ------------------------------------------------------------ entrees

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var id := _pick(ev.position)
		if id != hover_id:
			hover_id = id
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if id != 0 and id == int((_fiche.get("fam", {}) as Dictionary).get("id", 0)) else CURSOR_ARROW
			hovered.emit(id)
	elif ev is InputEventMouseButton and ev.pressed:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom * 1.1, 0.5, 2.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom / 1.1, 0.5, 2.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			var id := _pick(mb.position)
			if id != 0 and id != me_id:
				clicked_ent.emit(id, str(row(id)[ROW_KIND]))
			else:
				var destination := to_world(mb.position)
				var building := _building_at(destination)
				if not building.is_empty() and not _building_open(building):
					destination = (Vector2(building.door) + Vector2(0.5, -0.5)) * tile
				clicked_ground.emit(destination)
				_tenu = mb.button_index
				_tenu_a = _t
		accept_event()


func _pick(s: Vector2) -> int:
	var wp := to_world(s)
	var best := 0
	var bd := 34.0 / zoom * zoom
	for r in rows:
		var p := _pos(r)
		if _under_roof(p):
			continue
		var k := str(r[1])
		var c := p + (Vector2(0, -18) if k != "drop" else Vector2.ZERO)
		var rad := 30.0 * _size_of(r) if k != "drop" else 18.0
		var d := c.distance_to(wp)
		if d < rad and d < bd:
			bd = d
			best = int(r[0])
	return best


func _size_of(r: Array) -> float:
	if str(r[1]) != "mob":
		return 1.0
	return float(RpgData.section("variantes").get(str(r[13]), {}).get("taille", 1.0))


# ------------------------------------------------------------ dessin

func _draw() -> void:
	if terr.is_empty():
		draw_rect(Rect2(Vector2.ZERO, size), Color("0f151b"))
		return
	var tl := to_world(Vector2.ZERO)
	var br := to_world(size)
	_update_terrain(tl, br)
	var first := (Vector2i((tl / tile).floor()) - Vector2i.ONE).clamp(Vector2i.ZERO, Vector2i(w, h))
	var last := (Vector2i((br / tile).ceil()) + Vector2i(1, 2)).clamp(Vector2i.ONE, Vector2i(w, h))
	var bounds := Rect2i(first, last - first)
	_visible_buildings.clear()
	for building: Dictionary in buildings:
		if bounds.intersects(building.rect.grow(2)):
			_visible_buildings.append(building)
	var props := _draw_ground_details(bounds)
	var photos := _visible_photos(Rect2(tl, br - tl))
	for building in _visible_buildings:
		if not _shop_photos.has(building.rect.position) or _building_open(building):
			_draw_building(building)
	_draw_skill_fx(true)
	var sorted := rows.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool:
		var ka := 0 if str(a[1]) == "drop" else 1
		var kb := 0 if str(b[1]) == "drop" else 1
		if ka != kb:
			return ka < kb
		return _pos(a).y < _pos(b).y)
	var next := [0, 0]   # prochain decor, prochaine photo
	for r in sorted:
		if _under_roof(_pos(r)):
			continue
		if str(r[1]) != "drop":
			_draw_behind(_pos(r).y, props, photos, next)
		match str(r[1]):
			"drop": _draw_drop(r)
			"mob": _draw_mob(r)
			"npc": _draw_npc(r)
			"pc": _draw_pc(r)
			"pet": _draw_pet(r)
		if int(r[8]) & (32 | 64 | 128 | 256 | 512) != 0:
			_draw_status(r)
	_draw_behind(INF, props, photos, next)
	_draw_skill_fx(false)
	for r in sorted:
		if not _under_roof(_pos(r)):
			_draw_overhead(r)
	for f in floating:
		var age := float(f[3])
		var big: bool = f.size() > 5 and f[5]
		var p := to_screen(f[0]) + Vector2(0, -age * (22.0 if big else 30.0))
		var col: Color = f[2]
		col.a = 1.0 - maxf(0.0, age - (1.6 if big else 1.0)) / 0.5
		var fs := 26 if big else (22 if f[4] else 16)
		_text_center(p, str(f[1]), fs, col)


## Les decors et les batiments plus au fond que y, dans l'ordre.
func _draw_behind(y: float, props: Array[Vector2i], photos: Array, next: Array) -> void:
	while true:
		var prop := _prop_depth(props[next[0]]) if next[0] < props.size() else INF
		var photo: float = photos[next[1]]["depth"] if next[1] < photos.size() else INF
		if minf(prop, photo) > y or minf(prop, photo) == INF:
			return
		if prop <= photo:
			_draw_tall_prop(props[next[0]])
			next[0] += 1
		else:
			_draw_photo(photos[next[1]])
			next[1] += 1


## Batiment photographie. Il devient transparent quand je suis derriere ; une boutique ouverte montre son interieur.
func _draw_photo(photo: Dictionary) -> void:
	var building := {}
	if photo.has("shop"):
		for b in _visible_buildings:
			if b.rect.position == photo["shop"]:
				building = b
		if not building.is_empty() and _building_open(building):
			photo["alpha"] = 1.0
			return
	var me := row(me_id)
	var hides := false
	if not me.is_empty() and not photo["flat"] and _pos(me).y < photo["depth"]:
		hides = (photo["body"] as Rect2).intersects(Rect2(_pos(me) - Vector2(0.4, 1.6) * tile, Vector2(0.8, 1.5) * tile))
	photo["alpha"] = move_toward(photo["alpha"], 0.4 if hides else 1.0, get_process_delta_time() * 4.0)
	var tex := _photo_tex(photo["tex"])
	if tex != null:
		var rect: Rect2 = photo["rect"]
		draw_texture_rect(tex, Rect2(to_screen(rect.position), rect.size * zoom), false, Color(1, 1, 1, photo["alpha"]))
	if not building.is_empty():
		_draw_sign(building)


func _draw_skill_fx(on_ground: bool) -> void:
	var offset := to_screen(Vector2.ZERO)
	for anim in skill_fx:
		if (anim.mode == RpgSkillFx.Mode.ZONE) != on_ground:
			continue
		var tex := _tex(SKILL_FX_PATH + anim.id + ".png")
		if tex == null:
			continue
		var target := row(anim.follow)
		var center := _pos(target) if not target.is_empty() else anim.center
		anim.draw(self, tex, offset, zoom, _motion_time - anim.started, center)


func _update_terrain(tl: Vector2, br: Vector2) -> void:
	if _terrain_dirty:
		var data := Image.create_from_data(w, h, false, Image.FORMAT_RG8, _terrain_pixels)
		if _terrain_texture == null:
			_terrain_texture = ImageTexture.create_from_image(data)
			_terrain_material.set_shader_parameter(&"carte", _terrain_texture)
		else:
			_terrain_texture.update(data)
		_terrain_dirty = false
	_terrain_material.set_shader_parameter(&"origine", tl / tile)
	_terrain_material.set_shader_parameter(&"etendue", (br - tl) / tile)
	_terrain_material.set_shader_parameter(&"temps", _motion_time)


func _tile_kind(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return 255
	return terr[y * w + x]


func _tile_variant(x: int, y: int) -> int:
	return posmod((x * 7297) ^ (y * 6151) ^ (x * y * 31), 997)


func _prop_depth(cell: Vector2i) -> float:
	return (cell.y + 0.73) * tile


func _draw_ground_details(bounds: Rect2i) -> Array[Vector2i]:
	var tall: Array[Vector2i] = []
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var kind := _tile_kind(x, y)
			if _photo_cells.get(Vector2i(x, y), 0) == 2:
				continue   # mare : ni touffe ni fleur sur l'eau
			var variation := _tile_variant(x, y)
			var pos := Vector2((x + 0.5) * tile, (y + 0.66) * tile)
			match kind:
				RpgWorld.T_FOREST, RpgWorld.T_WALL, RpgWorld.T_ROCK:
					if kind != RpgWorld.T_WALL or _planters.has(Vector2i(x, y)) or (not _photo_cells.has(Vector2i(x, y))
							and _building_at(Vector2(x + 0.5, y + 0.5) * tile).is_empty()):
						tall.append(Vector2i(x, y))
				RpgWorld.T_FLOWERS:
					_draw_scenery("fleurs", pos, 0.88, 0.42)
				RpgWorld.T_GRASS:
					if variation % 19 == 0:
						_draw_scenery("touffe", pos, 0.63, 0.30)
				RpgWorld.T_MUD:
					if variation % 17 == 0:
						_draw_scenery("roseaux", pos, 0.58, 0.62)
				RpgWorld.T_SAND:
					if variation % 29 == 0:
						_draw_scenery("succulente", pos, 0.59, 0.36)
				RpgWorld.T_SNOW:
					if variation % 31 == 0:
						_draw_scenery("buisson_givre", pos, 0.65, 0.45)
				RpgWorld.T_WATER:
					if variation % 6 == 0 and _tile_kind(x, y + 1) == RpgWorld.T_MUD:
						_draw_scenery("nenuphars", pos, 0.66, 0.43)
				RpgWorld.T_TOWN:
					if variation % 4 == 0 and _tile_kind(x, y - 1) == RpgWorld.T_WALL and _building_at(pos).is_empty() \
							and not _photo_cells.has(Vector2i(x, y - 1)):
						tall.append(Vector2i(x, y))
	return tall


func _building_at(position: Vector2) -> Dictionary:
	var cell := Vector2i((position / tile).floor())
	for building in _visible_buildings:
		if (building.rect as Rect2i).has_point(cell):
			return building
	return {}


func _building_open(building: Dictionary) -> bool:
	return TownBuildings.inside(building, Vector2i((me_pos() / tile).floor()))


func _under_roof(position: Vector2) -> bool:
	var building := _building_at(position)
	return not building.is_empty() and not _building_open(building)


func _draw_building(building: Dictionary) -> void:
	var rect: Rect2i = building.rect
	var color: Color = building.color
	var extent := Vector2(rect.size)
	var door_x := float(building.door.x - rect.position.x) + 0.5
	var unit := tile * zoom
	var origin := to_screen(Vector2(rect.position) * tile)
	var interior := _building_open(building)
	var frame := Color("3c2824")
	draw_set_transform(origin, 0.0, Vector2.ONE * unit)
	draw_rect(Rect2(Vector2(0.12, 0.27), extent).grow(0.1), Color(0.11, 0.08, 0.06, 0.36))
	draw_rect(Rect2(Vector2.ZERO, extent), frame)
	if interior:
		draw_rect(Rect2(Vector2.ONE, extent - Vector2(2, 2)), Color("aa7c52"))
		for row in range(2, rect.size.y - 1):
			draw_line(Vector2(1, row), Vector2(extent.x - 1, row), Color("785435"), 0.045)
			for x in range(2 + row % 2, rect.size.x - 1, 2):
				draw_line(Vector2(x, row - 1), Vector2(x, row), Color("785435"), 0.04)
		draw_rect(Rect2(door_x - 1, 3.75, 2, extent.y - 5.2), color.darkened(0.2))
		draw_rect(Rect2(door_x - 0.88, 3.87, 1.76, extent.y - 5.44), Color("d6b787"), false, 0.055)
		for counter: Rect2i in building.counters:
			var top := Rect2(Vector2(counter.position - rect.position), Vector2(counter.size))
			draw_rect(top.grow(-0.06), Color("61402b"))
			draw_rect(Rect2(top.position + Vector2(0.12, 0.1), top.size - Vector2(0.24, 0.36)), Color("a57546"))
		draw_rect(Rect2(door_x - 0.5, extent.y - 1.04, 1, 1.05), Color("9b7550"))
	else:
		var eave := extent.y - 1.3
		draw_rect(Rect2(0.12, eave, extent.x - 0.24, 1.25), Color("d6b688"))
		for x in range(0, rect.size.x, 2):
			draw_rect(Rect2(x + 0.08, eave, 0.15, 1.25), frame)
			if absf(x + 0.8 - door_x) > 0.75:
				draw_rect(Rect2(x + 0.45, eave + 0.29, 0.59, 0.48), frame)
				draw_rect(Rect2(x + 0.51, eave + 0.35, 0.47, 0.36), Color("e6b365"))
		var ridge := eave * 0.49
		draw_colored_polygon(PackedVector2Array([Vector2(0, eave), Vector2(0.65, ridge),
			Vector2(0, 0), Vector2(extent.x, 0), Vector2(extent.x - 0.65, ridge), Vector2(extent.x, eave)]), color)
		draw_colored_polygon(PackedVector2Array([Vector2(0, eave), Vector2(0.65, ridge),
			Vector2(extent.x - 0.65, ridge), Vector2(extent.x, eave)]), color.darkened(0.23))
		for y in range(1, floori(eave / 0.43)):
			var roof_y := y * 0.43
			var inset := 0.65 * (1.0 - absf(roof_y - ridge) / ridge)
			draw_line(Vector2(inset, roof_y), Vector2(extent.x - inset, roof_y), color.darkened(0.32), 0.055)
			for x in range(1, rect.size.x):
				var roof_x := x + 0.5 * (y % 2)
				draw_line(Vector2(roof_x, roof_y), Vector2(roof_x, roof_y + 0.27), color.darkened(0.2), 0.035)
		draw_line(Vector2(0.63, ridge), Vector2(extent.x - 0.63, ridge), color.lightened(0.26), 0.17)
		draw_rect(Rect2(extent.x - 2.45, ridge - 0.84, 0.87, 1.1), frame)
		draw_rect(Rect2(extent.x - 2.55, ridge - 0.92, 1.08, 0.5), Color("82766a"))
		draw_rect(Rect2(door_x - 0.54, extent.y - 1.13, 1.08, 1.08), frame)
		draw_rect(Rect2(door_x - 0.42, extent.y - 0.93, 0.84, 0.88), Color("201914"))
	draw_set_transform(Vector2.ZERO)
	var item := str(building.item)
	if interior and item != "":
		var path := RpgItemIcon.image_path(item)
		if path != "":
			var icon := _tex(path)
			if icon != null:
				for counter: Rect2i in building.counters:
					var position := to_screen((Vector2(counter.position) + Vector2(0.75, -0.05)) * tile)
					draw_texture_rect_region(icon, Rect2(position, Vector2.ONE * unit * 0.6), RpgItemIcon.image_region(item, icon))
	if not interior:
		_draw_sign(building)


## Le nom de la boutique, au-dessus de sa porte.
func _draw_sign(building: Dictionary) -> void:
	var extent := Vector2(building.rect.size)
	var unit := tile * zoom
	var label := Langue.lire(str(building.label))
	var text_size := clampi(roundi(unit * 0.48), 9, 17)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var text_position := to_screen(Vector2(building.rect.position) * tile) + Vector2((extent.x * unit - width) * 0.5, (extent.y - 1.42) * unit)
	draw_rect(Rect2(text_position - Vector2(5, text_size), Vector2(width + 10, text_size + 4)), Color("3c2824"))
	draw_string(font, text_position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color("f5d6a0"))


func _draw_tall_prop(cell: Vector2i) -> void:
	var kind := _tile_kind(cell.x, cell.y)
	var biome := _terrain_pixels[(cell.y * w + cell.x) * 2 + 1]
	var variation := _tile_variant(cell.x, cell.y)
	var pos := Vector2((cell.x + 0.5) * tile, _prop_depth(cell))
	match kind:
		RpgWorld.T_FOREST:
			pos.x += (float(variation % 7) - 3.0) * tile * 0.032
			var scale_f := 0.87 + float(variation % 7) * 0.043
			var sprite: String = TREES[biome][variation % 3]
			draw_ellipse_shadow(to_screen(pos - Vector2(0, tile * 0.05)), tile * zoom * 0.62)
			_draw_scenery(sprite, pos, 1.65 * scale_f, 2.0 * scale_f)
		RpgWorld.T_ROCK:
			var scale_f := 0.78 + float(variation % 6) * 0.075
			var sprite: String = ROCKS[biome]
			if variation % 3 != 0:
				sprite += str(variation % 3 + 1)
			pos.x += (float(variation % 5) - 2.0) * tile * 0.065
			_draw_scenery(sprite, pos, 1.22 * scale_f, 0.92 * scale_f)
		RpgWorld.T_WALL:
			if _planters.has(cell):
				_draw_scenery("jardiniere", pos, 0.8, 0.88)
			else:
				_draw_wall(cell, pos)
		RpgWorld.T_TOWN:
			_draw_scenery("jardiniere", pos, 0.66, 0.73)


func _draw_wall(cell: Vector2i, pos: Vector2) -> void:
	var left := _tile_kind(cell.x - 1, cell.y) == RpgWorld.T_WALL
	var right := _tile_kind(cell.x + 1, cell.y) == RpgWorld.T_WALL
	var above := _tile_kind(cell.x, cell.y - 1) == RpgWorld.T_WALL
	var below := _tile_kind(cell.x, cell.y + 1) == RpgWorld.T_WALL
	if not below and _tile_kind(cell.x, cell.y + 1) != RpgWorld.T_ROAD:
		for side in [-1, 1]:
			var next_x := cell.x + int(side)
			var adjacent := _tile_kind(next_x, cell.y)
			if adjacent not in [RpgWorld.T_WALL, RpgWorld.T_ROAD] and _tile_kind(next_x, cell.y + 1) == RpgWorld.T_WALL:
				var midpoint := pos + Vector2(0.5 * float(side), 0.5) * tile
				_draw_scenery("mur", midpoint, 1.04, 0.70, 0.86 * float(side))
	if left or right:
		_draw_scenery("mur", pos, 1.02, 0.86)
		if not (left and right):
			_draw_scenery("poteau", pos, 0.64, 1.03)
	elif above or below:
		_draw_scenery("mur_vertical", pos, 0.81, 1.36)
	else:
		_draw_scenery("poteau", pos, 0.80, 1.12)


func _draw_scenery(sprite: String, p: Vector2, width: float, height: float, shear := 0.0) -> void:
	var tex := _tex(TERRAIN_PATH + sprite + ".png")
	if tex != null:
		var extent := Vector2(width, height) * (tile * zoom)
		var corner := -Vector2(extent.x * 0.5, extent.y)
		if shear == 0.0:
			draw_texture_rect(tex, Rect2(to_screen(p) + corner, extent), false)
		else:
			draw_set_transform_matrix(Transform2D(Vector2(1, shear), Vector2.DOWN, to_screen(p)))
			draw_texture_rect(tex, Rect2(corner, extent), false)
			draw_set_transform(Vector2.ZERO)


func _tex(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _textures[path]


func _age(r: Array, index: int, duration: float) -> float:
	if r.size() <= index:
		return duration * 0.4 if index == ACTION_AGE and int(r[8]) & 4 else duration
	return clampf(float(r[index]) + minf(_motion_time - _snapshot_received, 0.25), 0.0, duration)


func _direction(r: Array) -> Vector2:
	if r.size() > DIRECTION:
		return r[DIRECTION]
	return Vector2.LEFT if float(r[9]) < 0 else Vector2.RIGHT


func _action_kind(r: Array) -> int:
	return int(r[ACTION_KIND]) if r.size() > ACTION_KIND else RpgWorld.Action.ATTACK


func _sprite_pose(tex: Texture2D, sp: Vector2, side: float, src: Rect2, face: float,
		tint: Color, squash := Vector2.ONE, tilt := 0.0) -> void:
	draw_set_transform(sp, tilt, Vector2(face * squash.x, squash.y))
	draw_texture_rect_region(tex, Rect2(-side * 0.5, -side * 0.90, side, side), src, tint)
	draw_set_transform(Vector2.ZERO)


# Une seule convention pour les nouvelles planches du bestiaire et du héros de profil.
# La taille d'une case est libre. Les planches historiques gardent leurs propres poses.
const CLIP_FRAMES := 10
enum Clip { IDLE, MOVE, ACTION }


static func has_clips(tex: Texture2D) -> bool:
	return tex != null and tex.get_width() * Clip.size() == tex.get_height() * CLIP_FRAMES and tex.get_width() % CLIP_FRAMES == 0


static func clip_cell(elapsed: float, moving: bool, phase: float, dead: bool) -> Vector2i:
	var track := Clip.IDLE
	var progress := 0.0
	if not dead:
		if phase < 1.0:
			track = Clip.ACTION
			progress = phase
		else:
			track = Clip.MOVE if moving else Clip.IDLE
			var duration := 0.8 if moving else 1.4
			progress = fposmod(elapsed, duration) / duration
	var frame := clampi(int(progress * CLIP_FRAMES), 0, CLIP_FRAMES - 1)
	return Vector2i(frame, track)


static func clip_source(tex: Texture2D, cell: Vector2i) -> Rect2:
	var side := float(tex.get_width()) / CLIP_FRAMES
	return Rect2(Vector2(cell) * side, Vector2.ONE * side)


func _pose_source(tex: Texture2D, frame: int) -> Rect2:
	var side := float(tex.get_height())
	return Rect2(side * frame, 0, side, side)


func _action_effect(sp: Vector2, heading: Vector2, side: float, phase: float, action: int, ink: Color) -> void:
	if phase >= 0.75:
		return
	var fade := 1.0 - phase / 0.75
	if action == RpgWorld.Action.ATTACK:
		var angle := heading.angle()
		var c := sp + heading * side * 0.10 + Vector2.UP * side * 0.31
		var swing := angle - 0.88 + phase * 0.9
		draw_arc(c, side * (0.32 + phase * 0.16), swing, swing + 0.93, 16, Color(ink, fade * 0.72), 2.4 * zoom, true)
		return
	var c := sp + Vector2.UP * side * (0.13 + phase * 0.27)
	_ring(sp, side * (0.18 + phase * 0.48), Color(ink, fade * 0.64))
	for i in 5:
		var a := i * TAU / 5.0 + phase * 2.0
		var q := c + Vector2(cos(a), sin(a) * 0.48) * side * (0.17 + phase * 0.3)
		draw_circle(q, maxf(1.0, side * 0.025 * fade), Color(ink, fade), true, -1.0, true)


# Indices du tableau LOOK. -1 dessine le corps entre les calques portés.
const BODY := -1
# Tenue de metier : pieces portees a la place de l'armure [casque, torse, bottes, pantalon] (indices de LOOK).
const SUIT_SLOTS := {1: "casque", 2: "torse", 4: "bottes", 5: "pantalon"}
const SUIT_CUT := {"marchand": "legere", "chasseur": "intermediaire", "voleur": "legere"}
const SUIT_TINTS := {"marchand": Color(1.75, 1.3, 0.45), "chasseur": Color(0.5, 1.15, 1.75), "voleur": Color(1.35, 0.35, 0.4)}
const LAYERS_SIDE := [3, BODY, 4, 5, 2, 1, 0]
const LAYERS_FRONT := [BODY, 4, 5, 2, 1, 3, 0]
const LAYERS_BACK := [0, BODY, 4, 5, 2, 1, 3]


func _draw_gloupon(p: Vector2, r: Array, tint: Color, scale_f: float) -> void:
	var moving := int(r[8]) & 2 != 0
	var dead := int(r[8]) & 1 != 0
	var heading := _direction(r)
	var facing := -1.0 if float(r[9]) < 0.0 else 1.0
	var phase := _age(r, ACTION_AGE, RpgWorld.ACTION_TIME) / RpgWorld.ACTION_TIME
	var attacking := phase < 1.0 and not dead
	var action := _action_kind(r)
	var spell := action != RpgWorld.Action.ATTACK
	var row_i := 3
	var col := int(_motion_time * 5.0) % 4
	var tex := GLOUPON
	if moving:
		row_i = 0
		col = int(_motion_time * 10.0) % 8
	if attacking:
		row_i = 2
		col = clampi(int(phase * 8.0), 0, 7)
	if r.size() > DIRECTION and absf(heading.y) > absf(heading.x):
		tex = GLOUPON_DIRECTIONS
		col = 0 if heading.y > 0 else 1
		row_i = 2
		if moving:
			row_i = int(_motion_time * 7.0) % 2
		if attacking:
			tex = GLOUPON_ATTAQUE
			row_i = col
			col = 0 if phase < 0.16 else (1 if phase < 0.30 else (2 if phase < 0.74 else 3))
		facing = 1.0
	var sz := 64.0 * zoom * scale_f
	var mod := Color(1, 1, 1).lerp(tint, 0.35)
	var fall := _age(r, FALL_AGE, RpgWorld.ACTION_TIME) / RpgWorld.ACTION_TIME if dead else 0.0
	if dead:
		mod = mod.lerp(Color(0.6, 0.6, 0.6, 0.6), fall)
	else:
		mod = mod.lerp(Color("ff9387"), 0.45 * (1.0 - _age(r, HIT_AGE, RpgWorld.IMPACT_TIME) / RpgWorld.IMPACT_TIME))
	var sp := to_screen(p)
	if _horse(r) == 0:
		draw_ellipse_shadow(sp, sz * 0.32)
	var lift := sin(phase * PI) * sz * 0.10 if attacking and spell else 0.0
	var step := heading * sin(phase * PI) * sz * 0.11 if attacking and not spell else Vector2.ZERO
	var directions := tex != GLOUPON
	var back := directions and heading.y <= 0.0   # vu de dos
	var planche := "" if not directions else ("_attaque" if tex == GLOUPON_ATTAQUE else "_directions")   # celle des calques portés
	var src := Rect2(col * CELL, row_i * CELL, CELL, CELL)
	# Planches RPG optionnelles par vue, indépendantes du Gloupon de l'arène.
	var angle := ("dos" if back else "face") if directions else "profil"
	var folder := "res://assets/rpg/animations/gloupon/" + angle + "/"
	var sheet := _tex(folder + "gloupon.png")
	var cell := Vector2i.ZERO
	var body_src := src
	if has_clips(sheet):
		cell = clip_cell(_motion_time, moving, phase, dead)
		tex = sheet
		body_src = clip_source(tex, cell)
	else:
		folder = ""
	var look: Array = r[LOOK] if r.size() > LOOK and r[LOOK] is Array else []
	var suit := str(r[JOB]) if r.size() > JOB and SUIT_CUT.has(str(r[JOB])) else ""
	var body := sp + step + Vector2.UP * lift
	var layers := LAYERS_SIDE
	if dead or look.size() < 5:
		layers = [BODY]
	elif directions:
		layers = LAYERS_BACK if back else LAYERS_FRONT
	for slot: int in layers:
		if slot == BODY:
			_sprite_pose(tex, body, sz, body_src, facing, mod, Vector2.ONE, fall * PI * 0.5)
		elif suit != "" and SUIT_SLOTS.has(slot):
			# dessin dedie s'il existe (porte/tenue_marchand_torse.png...), sinon vetement simple aux couleurs du metier
			var piece := str(SUIT_SLOTS[slot])
			var own := "tenue_%s_%s" % [suit, piece]
			if _tex("res://assets/rpg/porte/%s%s.png" % [own, planche]) != null:
				_draw_worn(own, body, sz, src, facing, mod, planche, folder, cell)
			else:
				_draw_worn("%s_%s" % [piece, SUIT_CUT[suit]], body, sz, src, facing, mod * (SUIT_TINTS[suit] as Color), planche, folder, cell)
		elif slot < look.size():
			_draw_worn(str(look[slot]), body, sz, src, facing, mod, planche, folder, cell)
	var has_skill_fx := r.size() > ACTION_SKILL and RpgSkillFx.STYLES.has(str(r[ACTION_SKILL]))
	if attacking and not has_skill_fx:
		var ink := Color("a6ffc9") if action == RpgWorld.Action.HEAL else (Color("a6e3ff") if spell else Color("fff3bf"))
		_action_effect(sp, heading, sz, phase, action, ink)


## Chaque calque porte reprend la grille du corps, y compris pour les vues de face et de dos.
func _draw_worn(id: String, p: Vector2, side: float, src: Rect2, face: float,
		mod: Color, planche: String, folder: String, cell: Vector2i) -> void:
	if id == "":
		return
	var parts := id.rsplit("_", true, 1)
	var graded := parts.size() == 2 and parts[1].is_valid_int()
	# Chaque calque peut passer au nouveau format séparément.
	for base: String in [folder, "res://assets/rpg/porte/"]:
		if base.is_empty():
			continue
		var modern := base == folder
		var suffix := ".png" if modern else planche + ".png"
		var texture := _tex(base + id + suffix)
		var generic := texture == null and graded
		if generic:
			texture = _tex(base + parts[0] + suffix)
		if texture == null or (modern and not has_clips(texture)):
			continue
		if generic:
			var degree := clampi(int(parts[1]), 1, WORN_TINTS.size())
			mod *= WORN_TINTS[degree - 1]
		_sprite_pose(texture, p, side, clip_source(texture, cell) if modern else src, face, mod)
		return


func draw_ellipse_shadow(c: Vector2, rx: float) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * rx * 0.35))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.22))


func _draw_pc(r: Array) -> void:
	var p := _pos(r)
	if int(r[0]) == target_id or int(r[0]) == me_id:
		_ring(to_screen(p), 22.0 * zoom, Color("69f0ae") if int(r[0]) == me_id else Color("ffd740"))
	var seat := _seat(r)
	var front := false
	var ground := p
	var foot := r
	if seat > 0.0:
		# assis sur son transport ou son cheval : plus haut, et sans marcher
		r = r.duplicate()
		r[8] = int(r[8]) & ~2
		p.y -= seat
	if _horse(foot) > 0:
		draw_ellipse_shadow(to_screen(ground), 34.0 * zoom)
		front = _direction(foot).y > absf(_direction(foot).x)
		if not front:
			_draw_horse(ground, foot)
	_draw_gloupon(p, r, Color.html(str(r[12])), 1.0)
	if front:
		_draw_horse(ground, foot)   # de face, l'encolure passe devant le cavalier


func _horse(r: Array) -> int:
	return int(r[HORSE]) if r.size() > HORSE and int(r[8]) & 1 == 0 else 0


## Hauteur du cavalier : 0 a pied.
func _seat(r: Array) -> float:
	if _rides(r):
		return RIDE_HEIGHT
	if _horse(r) == 0:
		return 0.0
	return 46.0 if _direction(r).y > absf(_direction(r).x) else 38.0


func _draw_horse(p: Vector2, r: Array) -> void:
	var tex := _tex("res://assets/rpg/animations/montures/cheval_%d.png" % _horse(r))
	if tex == null:
		return
	var heading := _direction(r)
	var line := 0
	var face := -1.0 if float(r[9]) < 0.0 else 1.0
	if absf(heading.y) > absf(heading.x):
		line = 1 if heading.y > 0.0 else 2
		face = 1.0
	var frame := 1 + int(_motion_time * 14.0) % (HORSE_FRAMES - 1) if int(r[8]) & 2 != 0 else 0
	var side := float(tex.get_width()) / HORSE_FRAMES
	_sprite_pose(tex, to_screen(p), HORSE_SIZE * zoom, Rect2(frame * side, line * side, side, side), face, Color.WHITE)


func _rides(r: Array) -> bool:
	return r.size() > MOUNT and int(r[MOUNT]) != 0


## Ce transport a-t-il un cavalier ?
func _ridden(id: int) -> bool:
	for r in rows:
		if _rides(r) and int(r[MOUNT]) == id:
			return true
	return false


func _draw_pet(r: Array) -> void:
	var p := _pos(r)
	var id := str(r[2])
	var atlas := _tex("res://assets/rpg/animations/familiers/%s.png" % id)
	var tex := atlas if atlas != null else _tex("res://assets/rpg/familiers/%s.png" % id)
	var sp := to_screen(p)
	var moving := int(r[8]) & 2 != 0
	var phase := _age(r, ACTION_AGE, RpgWorld.ACTION_TIME) / RpgWorld.ACTION_TIME
	var flying := id == "luciole"
	var wingbeat := _motion_time * 12.0
	var hop := (4.0 + 2.0 * sin(_motion_time * 5.0)) * zoom if flying else 0.0
	if moving and not flying:
		hop += absf(sin(wingbeat * 0.6)) * 4.0 * zoom
	draw_ellipse_shadow(sp, 10.0 * zoom)
	if tex != null:
		var sz := (64.0 if id.begins_with("transport_") else 36.0) * zoom   # les transports sont plus gros
		var frame := 0
		if atlas != null:
			if moving or flying:
				frame = 1 + (int(wingbeat) % 2)
			if phase < 0.38 and not flying:
				frame = 2
		var ink := Color("fff5a2") if flying else Color("ffdb88")
		if flying:
			draw_circle(sp + Vector2.UP * (hop + sz * 0.45), sz * 0.44, Color(ink, 0.12 + 0.08 * sin(wingbeat)))
		var face := -1.0 if float(r[9]) < 0.0 else 1.0
		var src := _pose_source(tex, frame)
		var tilt := 0.0
		var heading := _direction(r)
		var views := _tex("res://assets/rpg/animations/familiers/%s_directions.png" % id)
		if absf(heading.y) > absf(heading.x) and views != null:
			# il monte ou il descend : vue de face / de dos si elle est dessinee (arret, course, course, puis ramasse s'il y a 4 poses)
			var cut := views.get_height() / 2.0
			if phase < 0.38 and views.get_width() >= int(cut) * 4:
				frame = 3
			tex = views
			src = Rect2(cut * frame, 0.0 if heading.y > 0.0 else cut, cut, cut)
			face = 1.0
		elif id.begins_with("transport_") and moving:
			tilt = heading.y * 0.35 * face   # sinon il s'incline vers sa route
		_sprite_pose(tex, sp + Vector2.UP * hop, sz, src, face, Color.WHITE, Vector2.ONE, tilt)
		if phase < 1.0:
			_action_effect(sp, _direction(r), sz * 0.95, phase, _action_kind(r), Color("a6ffc9") if flying else ink)
		return
	var col := Color.html(str(r[12]))
	var c := sp + Vector2(0, -10.0 * zoom - hop)
	if str(r[2]) == "luciole":
		draw_circle(c + Vector2(0, -8 * zoom), 14.0 * zoom, Color(col, 0.25 + 0.15 * sin(_t * 6.0)))
		draw_circle(c + Vector2(0, -8 * zoom), 6.0 * zoom, col)
		return
	draw_circle(c, 9.0 * zoom, col)
	draw_circle(c + Vector2(-6, -8) * zoom, 3.5 * zoom, col.darkened(0.2))
	draw_circle(c + Vector2(6, -8) * zoom, 3.5 * zoom, col.darkened(0.2))
	var f := float(r[9])
	draw_circle(c + Vector2(3.0 * f, -1) * zoom, 1.6 * zoom, Color.BLACK)
	draw_circle(c + Vector2(-2.0 * f, -1) * zoom, 1.6 * zoom, Color.BLACK)


func _draw_npc(r: Array) -> void:
	var p := _pos(r)
	var npc_id := str(r[2])
	var tex := _tex("res://assets/rpg/pnj/%s.png" % npc_id)
	if tex == null and npc_id.begins_with("passeur_"):   # Le Murmure : le meme dans toutes les villes
		tex = _tex("res://assets/rpg/pnj/passeur.png")
	if tex == null:
		var template := str(RpgData.npc(npc_id).get("sprite", ""))
		if template != "":
			tex = _tex("res://assets/rpg/pnj/%s.png" % template)
	if tex != null:
		var sz := 64.0 * zoom
		var sp := to_screen(p)
		var id := int(r[0])
		var phase := _motion_time * 3.2 + id * 1.37
		var greeting := 0.0
		if id == _greet_id:
			greeting = sin(PI * clampf((_motion_time - _greet_at) / 0.65, 0.0, 1.0))
		var facing := -1.0 if (id == hover_id or greeting > 0.0) and me_pos().x < p.x else 1.0
		var breath := sin(phase) * 0.022
		draw_ellipse_shadow(sp, sz * 0.28)
		if str(r[2]).begins_with("teleporteur_"):
			var glow := Color("83ddf4")
			for i in 3:
				var a := phase + i * TAU / 3.0
				var sparkle := sp + Vector2(cos(a) * 0.32, -0.13 - fposmod(a, TAU) * 0.031) * sz
				draw_circle(sparkle, 1.9 * zoom, Color(glow, 0.30 + 0.18 * sin(a)), true, -1.0, true)
		_sprite_pose(tex, sp - Vector2(0, sz * 0.045 * greeting), sz, _pose_source(tex, 0), facing, Color.WHITE,
			Vector2(1.0 - breath * 0.45, 1.0 + breath - 0.07 * greeting), 0.10 * greeting * facing)
	else:
		_draw_gloupon(p, r, Color("ffcc80"), 1.0)
		# chapeau de PNJ
		var c := to_screen(p) + Vector2(0, -50 * zoom)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-12, 4) * zoom, c + Vector2(12, 4) * zoom, c + Vector2(0, -14) * zoom]),
			Color("7e57c2"))


func _mob_atlas(id: String) -> Texture2D:
	var sheet := _tex("res://assets/rpg/animations/bestiaire_30/%s.png" % id)
	return sheet if has_clips(sheet) else _tex("res://assets/rpg/animations/monstres/%s.png" % id)


func _draw_mob(r: Array) -> void:
	var p := _pos(r)
	var sp := to_screen(p)
	var d := RpgData.monster(str(r[2]))
	var s := _size_of(r)
	var col := Color.html(str(r[12]))
	var dead := int(r[8]) & 1 != 0
	if dead:
		col = col.darkened(0.5)
		col.a = 0.45
	if int(r[0]) == target_id:
		_ring(sp, 24.0 * zoom * s, Color("ff5252"))
	elif int(r[0]) == hover_id:
		_ring(sp, 24.0 * zoom * s, Color(1, 1, 1, 0.6))
	draw_ellipse_shadow(sp, 18.0 * zoom * s)
	var id := str(r[2])
	if id.begins_with("bandit_"):
		id = "bandit"   # un seul dessin pour tous les niveaux de bandits
	var atlas := _mob_atlas(id)
	var tex := atlas if atlas != null else _tex("res://assets/rpg/monstres/%s.png" % id)
	var bounce := 0.0 if dead else absf(sin(_t * (9.0 if int(r[8]) & 2 else 3.0) + float(r[0]))) * 4.0 * zoom
	if int(r[8]) & 4:
		bounce += 6.0 * zoom
	var z := zoom * s
	if tex != null:
		_draw_mob_art(r, sp, tex, atlas != null, d, z)
		return
	var c := sp + Vector2(0, -16 * z - bounce)
	var eye := Color.WHITE if not dead else Color(1, 1, 1, 0.4)
	var flip := float(r[9])
	match str(d.get("forme", "goutte")):
		"goutte":
			draw_circle(c + Vector2(0, 4 * z), 15 * z, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -4) * z, c + Vector2(10, -4) * z, c + Vector2(0, -22) * z]), col)
			draw_circle(c + Vector2(-5, -6) * z, 3 * z, col.lightened(0.4))
		"boule_piquante":
			for i in 10:
				var a := TAU * i / 10.0 + _t * 0.5
				draw_line(c, c + Vector2(cos(a), sin(a)) * 19 * z, col.darkened(0.3), 3 * z)
			draw_circle(c, 13 * z, col)
		"champignon":
			draw_rect(Rect2(c + Vector2(-6, 0) * z, Vector2(12, 14) * z), Color("fff3e0"))
			draw_circle(c + Vector2(0, -2 * z), 16 * z, col)
			draw_circle(c + Vector2(-7, -8) * z, 3 * z, Color.WHITE)
			draw_circle(c + Vector2(6, -5) * z, 2.5 * z, Color.WHITE)
		"insecte":
			draw_circle(c + Vector2(-8, -10) * z, 8 * z, Color(1, 1, 1, 0.6))
			draw_circle(c + Vector2(8, -10) * z, 8 * z, Color(1, 1, 1, 0.6))
			draw_circle(c, 11 * z, col)
			draw_line(c + Vector2(-9, -2) * z, c + Vector2(9, -2) * z, Color("3e2723"), 3 * z)
			draw_line(c + Vector2(-9, 5) * z, c + Vector2(9, 5) * z, Color("3e2723"), 3 * z)
		"loup":
			draw_rect(Rect2(c + Vector2(-14, -6) * z, Vector2(28, 16) * z), col)
			draw_circle(c + Vector2(14 * flip, -8) * z, 9 * z, col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(10 * flip, -14) * z, c + Vector2(16 * flip, -14) * z,
				c + Vector2(13 * flip, -24) * z]), col.darkened(0.2))
		"crapaud":
			draw_circle(c + Vector2(0, 4) * z, 16 * z, col)
			draw_circle(c + Vector2(-8, -10) * z, 6 * z, col)
			draw_circle(c + Vector2(8, -10) * z, 6 * z, col)
		"serpent":
			for i in 5:
				var k := float(i) / 4.0
				draw_circle(c + Vector2((-14 + 7 * i) * flip, 8 + sin(_t * 6.0 + i) * 3.0) * z, (6 + 3 * k) * z, col.darkened(0.1 * (4 - i)))
			c += Vector2(14 * flip, 0) * z
		"scorpion":
			draw_circle(c + Vector2(0, 6) * z, 13 * z, col)
			draw_circle(c + Vector2(-14 * flip, -2) * z, 6 * z, col.darkened(0.2))
			draw_line(c + Vector2(-10 * flip, 0) * z, c + Vector2(-16 * flip, -18) * z, col, 4 * z)
			draw_circle(c + Vector2(-14 * flip, -20) * z, 4 * z, col.darkened(0.4))
			draw_circle(c + Vector2(14 * flip, 4) * z, 5 * z, col.darkened(0.2))
		"fantome":
			var wob := sin(_t * 3.0 + float(r[0])) * 3.0 * z
			draw_circle(c + Vector2(0, -2 * z + wob), 14 * z, Color(col, 0.85 * col.a))
			draw_rect(Rect2(c + Vector2(-14 * z, -2 * z + wob), Vector2(28, 14) * z), Color(col, 0.85 * col.a))
			for i in 3:
				draw_circle(c + Vector2((-9 + 9 * i) * z, 12 * z + wob), 5 * z, Color(col, 0.85 * col.a))
		"oiseau":
			draw_circle(c + Vector2(0, 2) * z, 12 * z, col)
			var flap := sin(_t * 12.0) * 8.0 * z
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 0) * z, c + Vector2(-24 * z, -6 * z - flap), c + Vector2(-8, 8) * z]), col.darkened(0.2))
			draw_colored_polygon(PackedVector2Array([c + Vector2(6, 0) * z, c + Vector2(24 * z, -6 * z - flap), c + Vector2(8, 8) * z]), col.darkened(0.2))
			draw_colored_polygon(PackedVector2Array([c + Vector2(10 * flip, -2) * z, c + Vector2(18 * flip, 0) * z, c + Vector2(10 * flip, 3) * z]), Color("ffb300"))
		"golem":
			draw_rect(Rect2(c + Vector2(-15, -14) * z, Vector2(30, 30) * z), col)
			draw_rect(Rect2(c + Vector2(-23, -8) * z, Vector2(8, 20) * z), col.darkened(0.15))
			draw_rect(Rect2(c + Vector2(15, -8) * z, Vector2(8, 20) * z), col.darkened(0.15))
			draw_rect(Rect2(c + Vector2(-9, -24) * z, Vector2(18, 12) * z), col.lightened(0.1))
		"cactus":
			draw_rect(Rect2(c + Vector2(-8, -18) * z, Vector2(16, 34) * z), col)
			draw_rect(Rect2(c + Vector2(-18, -6) * z, Vector2(10, 6) * z), col)
			draw_rect(Rect2(c + Vector2(-18, -16) * z, Vector2(6, 12) * z), col)
			draw_rect(Rect2(c + Vector2(8, -2) * z, Vector2(10, 6) * z), col)
			draw_rect(Rect2(c + Vector2(12, -12) * z, Vector2(6, 12) * z), col)
			draw_circle(c + Vector2(0, -20) * z, 4 * z, Color("f06292"))
		"cristal":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24) * z, c + Vector2(13, -4) * z, c + Vector2(0, 16) * z,
				c + Vector2(-13, -4) * z]), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24) * z, c + Vector2(5, -4) * z, c + Vector2(0, 16) * z]), col.lightened(0.35))
		"souche":
			draw_rect(Rect2(c + Vector2(-14, -14) * z, Vector2(28, 30) * z), col)
			draw_rect(Rect2(c + Vector2(-16, -18) * z, Vector2(32, 6) * z), col.lightened(0.2))
			draw_line(c + Vector2(-14, 16) * z, c + Vector2(-20, 20) * z, col, 4 * z)
			draw_line(c + Vector2(14, 16) * z, c + Vector2(20, 20) * z, col, 4 * z)
		_:
			draw_circle(c, 15 * z, col)
	if not dead:
		draw_circle(c + Vector2(-5 + 2 * flip, -4) * z, 3.5 * z, eye)
		draw_circle(c + Vector2(5 + 2 * flip, -4) * z, 3.5 * z, eye)
		draw_circle(c + Vector2(-5 + 3 * flip, -4) * z, 1.6 * z, Color.BLACK)
		draw_circle(c + Vector2(5 + 3 * flip, -4) * z, 1.6 * z, Color.BLACK)
	if str(r[13]) == "unique":
		draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -24) * z, c + Vector2(-6, -34) * z, c + Vector2(0, -26) * z,
			c + Vector2(6, -34) * z, c + Vector2(10, -24) * z]), Color("ffd740"))


func _draw_mob_art(r: Array, sp: Vector2, tex: Texture2D, animated: bool, data: Dictionary, z: float) -> void:
	var form := str(data.get("forme", ""))
	var id := str(r[2])
	var flying := form == "insecte" or (form == "fantome" and id != "momiot") or (form == "oiseau" and id != "pingouinet")
	var heavy := form in ["golem", "souche"]
	var spring := form in ["goutte", "crapaud", "champignon"]
	var moving := int(r[8]) & 2 != 0
	var dead := int(r[8]) & 1 != 0
	var sz := 56.0 * z
	var frame := 0
	var phase := _age(r, ACTION_AGE, RpgWorld.ACTION_TIME) / RpgWorld.ACTION_TIME
	var impact := 1.0 - _age(r, HIT_AGE, RpgWorld.IMPACT_TIME) / RpgWorld.IMPACT_TIME
	var clips := has_clips(tex)
	var clock := _motion_time - float(_lag.get(int(r[0]), 0.0))
	var cycle := fposmod(clock * (4.0 if heavy else 6.0) + float(r[0]) * 0.43, 1.0)
	var facing := -1.0 if float(r[9]) < 0.0 else 1.0
	var dir := _direction(r)
	var tint := Color.WHITE.lerp(Color("8fd3ff"), 0.45) if int(r[8]) & 512 != 0 else Color.WHITE   # ralenti : bleu de froid
	tint = tint.lerp(Color("ff9e92"), 0.52 * impact)
	var stretch := sin(clock * 4.0 + float(r[0])) * (0.045 if spring else 0.022)
	var squash := Vector2(1.0 - stretch, 1.0 + stretch)
	var lean := 0.0
	if dead:
		var fall := _age(r, FALL_AGE, RpgWorld.ACTION_TIME) / RpgWorld.ACTION_TIME
		fall = ease(fall, 0.5)
		tint = Color.WHITE.lerp(Color(0.48, 0.47, 0.55, 0.36), fall)
		lean = fall * 0.96 * facing
		squash.y = 1.0 - fall * 0.38
	elif clips:
		# La planche contient déjà les appuis, le saut et la préparation du coup.
		squash = Vector2.ONE
		if flying:
			sp.y -= sz * 0.095
	elif phase < 1.0:
		var lunge := sin(phase * PI)
		frame = 2 if phase >= 0.11 and phase < 0.76 else 0
		sp += dir * sz * lunge * 0.15 + Vector2.UP * lunge * sz * 0.06
		squash += Vector2(lunge * 0.07, -lunge * 0.035)
		lean = 0.16 * facing * lunge
	else:
		if flying:
			sp.y -= (0.095 + 0.05 * sin(clock * 7.0 + float(r[0]))) * sz
			frame = int(clock * 13.0 + float(r[0])) % 2
		elif moving:
			var lift := sin(cycle * PI)
			if form != "serpent":
				sp.y -= lift * sz * (0.16 if spring else 0.065)
			frame = 1 if cycle > 0.16 and cycle < 0.84 else 0
			lean = sin(cycle * TAU) * 0.06 * facing
	if not dead:
		sp.x += sin(impact * TAU * 2.0) * impact * sz * 0.035
	var src := _pose_source(tex, frame if animated else 0)
	if clips:
		var cell := clip_cell(clock + float(r[0]) * 0.43, moving, phase, dead)
		src = clip_source(tex, cell)
	_sprite_pose(tex, sp, sz, src, facing, tint, squash, lean)
	if not dead and phase < 1.0:
		_action_effect(sp, dir, sz, phase, RpgWorld.Action.ATTACK, Color.html(str(r[12])).lightened(0.57))


func _draw_drop(r: Array) -> void:
	var sp := to_screen(_pos(r))
	var id := str(r[2])
	var mine := int(r[8]) & 8 != 0
	var a := 1.0 if mine else 0.5
	var bob := sin(_t * 3.0 + float(r[0])) * 2.0
	if int(r[14]) > 0:
		_draw_seal_beacon(sp, int(r[14]))
	if int(r[0]) == hover_id:
		_ring(sp, 14.0 * zoom, Color(1, 1, 1, 0.7))
	elif RpgQuetes.est_objet_de_quete(id):   # à trouver pour une quête : un cercle doré qui bat
		_ring(sp, (15.0 + sin(_t * 3.0) * 3.0) * zoom, Color("ffd740"))
	var ip := RpgItemIcon.image_path(id)
	var tex := _tex(ip) if ip != "" else null
	if tex != null:
		var sz := 28.0 * zoom
		draw_texture_rect_region(tex, Rect2(sp - Vector2(sz / 2, sz / 2 + bob), Vector2(sz, sz)), RpgItemIcon.image_region(id, tex), Color(1, 1, 1, a))
		return
	var d := RpgData.item(id)
	var rar := RpgData.rarity(int(r[14]))
	match "or" if id == "or" else str(d.get("type", "")):
		"or":
			for i in 3:
				draw_circle(sp + Vector2(-5 + i * 5, -i * 3 + bob), 5 * zoom, Color("ffca28", a))
				draw_arc(sp + Vector2(-5 + i * 5, -i * 3 + bob), 5 * zoom, 0, TAU, 12, Color("ff8f00", a), 1.0)
		"potion":
			var pc := Color("e53935", a) if str(d.get("effet", "")) == "vie" else Color("1e88e5", a)
			draw_circle(sp + Vector2(0, 2 + bob), 7 * zoom, pc)
			draw_rect(Rect2(sp + Vector2(-2.5, -9 + bob), Vector2(5, 6) * zoom), Color("eeeeee", a))
		"pilule":
			draw_line(sp + Vector2(-5, 3 + bob), sp + Vector2(0, bob), Color("ffffff", a), 5.0 * zoom)
			draw_line(sp + Vector2(0, bob), sp + Vector2(5, -3 + bob), Color("ab47bc", a), 5.0 * zoom)
		"arme", "armure", "bijou":
			var rc := Color.html(str(rar.get("couleur", "#e0e0e0")))
			rc.a = a
			draw_rect(Rect2(sp + Vector2(-8, -8 + bob), Vector2(16, 16) * zoom), Color("5d4037", a))
			draw_rect(Rect2(sp + Vector2(-8, -8 + bob), Vector2(16, 16) * zoom), rc, false, 2.0)
			draw_line(sp + Vector2(-5, 5 + bob), sp + Vector2(5, -5 + bob), Color("cfd8dc", a), 3.0)
		_:
			draw_circle(sp + Vector2(0, bob), 7 * zoom, Color("8d6e63", a))
			draw_circle(sp + Vector2(-2, -2 + bob), 2.5 * zoom, Color("d7ccc8", a))


## Un objet « Seal of » au sol : halo, rayons qui tournent, onde et colonne de lumiere de la couleur du seal.
func _draw_seal_beacon(c: Vector2, rar: int) -> void:
	var col := Color.html(str(RpgData.rarity(rar).get("couleur", "#ffffff")))
	var vide := Color(col, 0.0)
	var rx := (46.0 + 9.0 * rar) * zoom * (1.0 + 0.05 * sin(_t * 3.0))
	var ry := rx * 0.45
	for i in 24:   # halo
		var a := TAU * i / 24.0
		var b := TAU * (i + 1) / 24.0
		draw_primitive(PackedVector2Array([c, c + Vector2(cos(a) * rx, sin(a) * ry), c + Vector2(cos(b) * rx, sin(b) * ry)]),
			PackedColorArray([Color(col, 0.85), vide, vide]), PackedVector2Array())
	for i in 8:   # rayons
		var a := TAU * i / 8.0 + _t * 0.6
		draw_primitive(PackedVector2Array([c, c + Vector2(cos(a - 0.09) * rx, sin(a - 0.09) * ry) * 1.25, c + Vector2(cos(a + 0.09) * rx, sin(a + 0.09) * ry) * 1.25]),
			PackedColorArray([Color(col.lightened(0.3), 0.75), vide, vide]), PackedVector2Array())
	var onde := fposmod(_t * 0.6, 1.0)
	_ring(c, rx * onde * 1.2, Color(col.lightened(0.2), 1.0 - onde))
	var haut := Vector2(0, -(120.0 + 30.0 * rar) * zoom)
	for l: Array in [[17.0, 0.4, col], [5.0, 0.85, col.lightened(0.55)]]:   # colonne : large, puis son coeur
		var dx := Vector2(float(l[0]) * zoom, 0)
		var plein := Color(l[2] as Color, float(l[1]))
		var rien := Color(l[2] as Color, 0.0)
		draw_primitive(PackedVector2Array([c - dx, c, c + haut, c - dx + haut]), PackedColorArray([rien, plein, rien, rien]), PackedVector2Array())
		draw_primitive(PackedVector2Array([c, c + dx, c + dx + haut, c + haut]), PackedColorArray([plein, rien, rien, rien]), PackedVector2Array())
	for i in 6:   # etincelles qui montent
		var p := fposmod(_t * 0.45 + i / 6.0, 1.0)
		draw_circle(c + Vector2(sin(i * 2.4 + _t) * 13.0 * zoom, haut.y * 0.6 * p), 2.0 * zoom, Color(col.lightened(0.4), 1.0 - p))


func _ring(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.45))
	draw_polyline(pts, col, 2.0)


## Etats anormaux (drapeaux du serveur) : gel, brulure, choc, etourdi, ralenti.
func _draw_status(r: Array) -> void:
	var f := int(r[8])
	if f & 1 != 0:
		return
	var sp := to_screen(_pos(r))
	if str(r[1]) == "pc" and _seat(r) > 0.0:
		sp.y -= _seat(r) * zoom
	var s := (_size_of(r) if str(r[1]) == "mob" else 1.0) * zoom
	var mid := sp + Vector2(0, -24.0 * s)
	var t := _motion_time
	if f & 32 != 0:
		# gele : bloc de glace bleu clair et eclats
		draw_rect(Rect2(mid - Vector2(24, 28) * s, Vector2(48, 50) * s), Color(0.62, 0.88, 1.0, 0.38))
		draw_rect(Rect2(mid - Vector2(24, 28) * s, Vector2(48, 50) * s), Color(0.85, 0.97, 1.0, 0.8), false, 2.0)
		for i in 3:
			var x := (-14.0 + i * 14.0) * s
			draw_line(mid + Vector2(x, -20 * s), mid + Vector2(x + 6 * s, -8 * s), Color(1, 1, 1, 0.8), 1.5)
	elif f & 512 != 0:
		# ralenti : flocons qui tournent doucement
		for i in 3:
			var a := t * 1.2 + i * TAU / 3.0
			_flake(mid + Vector2(cos(a) * 20.0, sin(a) * 8.0 - 6.0) * s, 4.0 * s, Color("b3e5fc"))
	if f & 64 != 0:
		# brulure : petites flammes qui dansent
		for i in 4:
			var ph := t * 6.0 + i * 1.7
			var base := mid + Vector2((-15.0 + i * 10.0) * s, (12.0 - absf(sin(ph)) * 10.0) * s)
			draw_circle(base, 5.0 * s, Color(1.0, 0.45, 0.1, 0.75))
			draw_circle(base + Vector2(0, -4 * s), 3.0 * s, Color(1.0, 0.85, 0.3, 0.85))
	if f & 128 != 0:
		# choc : eclairs jaunes autour
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var jit := sin(t * 23.0 + i * 3.0) * 3.0
			var pts := PackedVector2Array([mid + Vector2(side * 22 + jit, -22) * s, mid + Vector2(side * 14, -8) * s,
				mid + Vector2(side * 24 - jit, -4) * s, mid + Vector2(side * 16, 12) * s])
			draw_polyline(pts, Color("ffee58"), 2.5)
	if f & 256 != 0:
		# etourdi : etoiles qui tournent au-dessus de la tete
		var head := sp + Vector2(0, -60.0 * s)
		for i in 3:
			var a := t * 4.0 + i * TAU / 3.0
			_flake(head + Vector2(cos(a) * 16.0, sin(a) * 5.0) * s, 4.5 * s, Color("ffd740"))


func _flake(p: Vector2, r: float, col: Color) -> void:
	for i in 3:
		var a := i * PI / 3.0
		var d := Vector2(cos(a), sin(a)) * r
		draw_line(p - d, p + d, col, 1.6)


func _draw_overhead(r: Array) -> void:
	var k := str(r[1])
	var sp := to_screen(_pos(r))
	var s := _size_of(r)
	var top := sp + Vector2(0, (-62.0 if k != "mob" else -55.0 * s) * zoom)
	if k == "pc" and _seat(r) > 0.0:
		top.y -= _seat(r) * zoom
	if k == "drop":
		if int(r[0]) == hover_id or int(r[14]) > 0 or RpgWorld.is_goods(str(r[2])) or RpgQuetes.est_objet_de_quete(str(r[2])):
			_text_center(sp + Vector2(0, -16 if int(r[14]) == 0 else -30), str(r[11]), 13 if int(r[14]) == 0 else 17, Color.html(str(RpgData.rarity(int(r[14])).get("couleur", "#ffffff"))))
		return
	var dead := int(r[8]) & 1 != 0
	var name_col := Color.WHITE
	var haut := 0.0   # place prise au-dessus du nom : la guilde, puis le métier
	if k == "mob":
		var lvl := int(r[7])
		name_col = Color("ffccbc") if str(r[13]) == "normal" else Color("ffd740")
		var show := int(r[0]) == hover_id or int(r[0]) == target_id or float(r[5]) < float(r[6])
		if show and not dead:
			_bar(top + Vector2(0, 8), 44.0 * s, float(r[5]) / maxf(1.0, float(r[6])), Color("e53935"))
			_text_center(top - Vector2(0, 4), Langue.m("ecran.niv_4", [str(r[11]), lvl]), 13, name_col)
	elif k == "npc":
		_text_center(top, str(r[11]), 14, Color("ffe082"))
		if str(r[10]) == "":
			_draw_signe(r, top)
	elif k == "pet":
		if float(r[6]) > 1.0 and _ridden(int(r[0])):
			# chevauche : seulement la vie, sous le transport (le nom du cavalier est deja au-dessus)
			_bar(sp + Vector2(0, 8 * zoom), 40.0, float(r[5]) / maxf(1.0, float(r[6])), Color("8d6e63"))
		elif float(r[6]) > 1.0:
			# transport : nom et vie toujours visibles
			_text_center(sp + Vector2(0, -74 * zoom), str(r[11]), 12, Color("ffe0b2"))
			if not dead:
				_bar(sp + Vector2(0, -70 * zoom), 40.0, float(r[5]) / maxf(1.0, float(r[6])), Color("8d6e63"))
		elif int(r[0]) == hover_id:
			_text_center(sp + Vector2(0, -32 * zoom), str(r[11]), 12, Color("ffe0b2"))
	else:
		_text_center(top, str(r[11]), 14, Color("b9f6ca") if int(r[0]) == me_id else Color.WHITE)
		if r.size() > GUILDE and str(r[GUILDE]) != "":
			haut += 16.0
			_text_center(top - Vector2(0, haut), "[%s]" % str(r[GUILDE]), 13, Color("e9c25d"))
		if r.size() > 22 and str(r[22]) != "":
			haut += 16.0
			var jd: Dictionary = (RpgData.section("commerce").get("metiers", {}) as Dictionary).get(str(r[22]), {})
			_text_center(top - Vector2(0, haut), "[%s]" % str(jd.get("label", r[22])), 12, Color.html(str(jd.get("couleur", "#ffd54f"))))
		if not dead:
			_bar(top + Vector2(0, 6), 40.0, float(r[5]) / maxf(1.0, float(r[6])), Color("43a047"))
	var say := Langue.lire(str(r[10]))
	if say != "":
		_bubble(top + Vector2(0, -20 - haut), say)


func _bar(c: Vector2, wpx: float, f: float, col: Color) -> void:
	var r := Rect2(c - Vector2(wpx / 2.0, 0), Vector2(wpx, 5))
	draw_rect(r, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(r.position, Vector2(wpx * clampf(f, 0.0, 1.0), 5)), col)


func _text_center(p: Vector2, txt: String, fs: int, col: Color) -> void:
	txt = Langue.lire(txt)
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(font, p - Vector2(tw / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, col.a * 0.85))
	draw_string(font, p - Vector2(tw / 2.0, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _bubble(p: Vector2, txt: String) -> void:
	var fs := 13
	var maxw := 220.0
	var lines := font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs)
	var bw := minf(maxw, lines.x) + 14.0
	var bh := lines.y + 8.0
	var r := Rect2(p - Vector2(bw / 2.0, bh), Vector2(bw, bh))
	draw_rect(r, Color(1, 1, 1, 0.93))
	draw_rect(r, Color(0.2, 0.2, 0.2), false, 1.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(5, 0), p + Vector2(0, 6)]), Color(1, 1, 1, 0.93))
	draw_multiline_string(font, r.position + Vector2(7, fs + 2), txt, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs, -1, Color(0.1, 0.1, 0.1))


## Petite carte du monde (pour la mini-carte) : une couleur par case.
func minimap_image() -> Image:
	return mini_img
