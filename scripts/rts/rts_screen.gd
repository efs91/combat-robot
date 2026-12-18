class_name RtsScreen
extends Control
## Ecran du mode Strategie (RTS) : preparation de la partie, jeu a la souris, programmes par blocs,
## debogage (pause, pas a pas, points d'arret, variables, console), sauvegardes.
## La partie tourne ici (hors ligne). Toutes les actions passent par sim.command(), comme les programmes.

signal quit_requested

const SAVE_DIR := "user://parties_rts"
const PROG_DIR := "user://programmes_rts"
const MISSIONS := "res://rts/missions.json"
const LVL_COL := {"info": "eef1f5", "ok": "8be9a8", "warn": "ffd166", "error": "ff7b7b"}

var sim: RtsSim = null
var pid := 0
var remote := false            # partie de la classe : la simulation tourne sur le serveur (_R())
var observer := false          # professeur : regarde sans donner d'ordres
var mirror_key := ""           # professeur : partie seule de cet eleve (envoyee par l'eleve), sinon partie de la classe
var _solo_sent: RtsSim = null  # (eleve) partie dont la carte a ete envoyee au professeur
var _solo_gen := -1
var _solo_t := 0.0
var _solo_n := 0
var _solo_log := -1
var _solo_prog := 0
var _watch_sig := ""
var _remote_btns: Array = []   # boutons caches en partie de classe (sauver, vitesse...)
var follow_opt: OptionButton
var _acc := 0.0
var _ui_t := 0.0
var _fog_t := 0.0
var _vd := {}
var sel: Array = []
var _ctl_groups := {}
var _last_group_key := -1
var _last_group_t := 0
var _mode := ""
var _mode_arg := {}
var _confirm_always := false
var _sel_sig := ""
var _act_checks: Array = []
var _mission := {}
var _ended_shown := false

# preparation
var setup_root: Control
var o_type: OptionButton
var o_mission: OptionButton
var o_map: OptionButton
var o_size: OptionButton
var o_biome: OptionButton
var o_seed: SpinBox
var o_ais: OptionButton
var o_lvl: OptionButton
var o_res: OptionButton
var o_mult: OptionButton
var o_pop: OptionButton
var o_vic: OptionButton
var o_ctrl: OptionButton
var mission_text: Label
var setup_rows := {}
var _missions: Array = []
var _maps: Array = []

# jeu
var game_root: Control
var view: RtsView
var mini: RtsMinimap
var res_labels := {}
var pop_label: Label
var time_label: Label
var goal_label: Label
var speed_btn: Button
var pause_btn: Button
var info: RichTextLabel
var coord_lbl: Label
var group_bar: HFlowContainer
var _group_sig := ""
var _group_click := {"g": "", "t": 0}
var info_pic: TextureRect
var queue_box: HFlowContainer
var _queue_sig := ""
var _queue_bars: Array = []
var actions: HFlowContainer
var feed: RichTextLabel
var hint: Label
var end_panel: PanelContainer
var end_title: Label
var dlg_confirm: ConfirmationDialog
var _pending_cmd := {}
var build_pop: PopupPanel
var build_scroll: ScrollContainer
var build_grid: GridContainer
const BUILD_TILE := Vector2(158, 120)
const BUILD_GAP := 6

# programmes
var prog_root: PanelContainer
var editor: BlockEditor
var scope_opt: OptionButton
var _scopes: Array = []
var _scope_i := 0
var inspect: RichTextLabel
var console: RichTextLabel
var con_filter: OptionButton
var dbg_label: Label
var dbg_pause: Button
var lib_pop: PopupPanel
var lib_list: ItemList
var lib_name: LineEdit
var _con_sig := ""


func _exit_tree() -> void:
	Sfx.music("music_menu")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	Sfx.music("music_menu")
	_load_missions()
	_build_setup()
	_build_game()
	game_root.visible = false


# ================================================================ preparation

func _load_missions() -> void:
	var f := FileAccess.open(MISSIONS, FileAccess.READ)
	if f != null:
		var d = JSON.parse_string(f.get_as_text())
		if d is Array:
			_missions = d


func _opt(items: Array, sel_i: int = 0) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for it in items:
		o.add_item(str(it))
	o.select(sel_i)
	return o


func _stock_icon(id: String, tooltip: String) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = RtsArt.texture("icons", id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.tooltip_text = tooltip
	return icon


func _row(parent: Control, label: String, c: Control) -> HBoxContainer:
	var h := UiTheme.hbox(10)
	var l := UiTheme.label(label, 15, UiTheme.TEXT_DIM)
	l.custom_minimum_size.x = 210
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	parent.add_child(h)
	return h


func _build_setup() -> void:
	setup_root = Control.new()
	setup_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(setup_root)
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup_root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	setup_root.add_child(center)
	var p := UiTheme.panel(UiTheme.PANEL, 22)
	p.custom_minimum_size.x = 640
	center.add_child(p)
	var v := UiTheme.vbox(8)
	p.add_child(v)
	var t := UiTheme.label("Stratégie : bâtis ta civilisation", 30, UiTheme.WARN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiTheme.label("Récolte, construis, recherche… et programme tes habitants avec des blocs !", 15, UiTheme.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())
	o_type = _opt(["Contre l'ordinateur", "Bac à sable (seul)", "Mission"])
	o_type.item_selected.connect(func(_i: int) -> void: _update_setup())
	_row(v, "Type de partie", o_type)
	var mnames: Array = []
	for m in _missions:
		mnames.append(str(m.get("titre", "?")))
	o_mission = _opt(mnames if not mnames.is_empty() else ["(aucune)"])
	o_mission.item_selected.connect(func(_i: int) -> void: _update_setup())
	setup_rows["mission"] = _row(v, "Mission", o_mission)
	mission_text = UiTheme.label("", 14, UiTheme.TEXT)
	mission_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission_text.custom_minimum_size.x = 580
	v.add_child(mission_text)
	_maps = RtsMapGen.list_saved()
	o_map = _opt(["Carte aléatoire"] + _maps)
	o_map.item_selected.connect(func(_i: int) -> void: _update_setup())
	setup_rows["map"] = _row(v, "Carte", o_map)
	o_size = _opt(["Petite", "Moyenne", "Grande"], 1)
	setup_rows["size"] = _row(v, "Taille", o_size)
	var bl: Array = []
	for b in RtsData.biomes():
		bl.append(str(RtsData.biomes()[b].get("label", b)).capitalize())
	o_biome = _opt(bl)
	setup_rows["biome"] = _row(v, "Paysage", o_biome)
	o_seed = SpinBox.new()
	o_seed.min_value = 0
	o_seed.max_value = 99999
	o_seed.tooltip_text = "0 = une carte au hasard. Le même numéro donne toujours la même carte."
	setup_rows["seed"] = _row(v, "Numéro de carte (0 = hasard)", o_seed)
	o_ais = _opt(["1 ordinateur", "2 ordinateurs", "3 ordinateurs"])
	setup_rows["ais"] = _row(v, "Adversaires", o_ais)
	o_lvl = _opt(["Facile", "Moyen", "Difficile"])
	setup_rows["lvl"] = _row(v, "Niveau de l'ordinateur", o_lvl)
	o_res = _opt(["Peu (100 bois)", "Normal", "Beaucoup"], 1)
	setup_rows["res"] = _row(v, "Ressources de départ", o_res)
	o_mult = _opt(["Faible (×1)", "Normal (×2)", "Élevé (×4)", "Énorme (×10)"], 1)
	o_mult.tooltip_text = "Quantité de bois, nourriture, pierre et métal dans chaque arbre, buisson, carrière, mine…"
	setup_rows["mult"] = _row(v, "Ressources sur la carte", o_mult)
	o_pop = _opt(["50", "100", "200"], 2)
	setup_rows["pop"] = _row(v, "Population maximum", o_pop)
	o_vic = _opt(["Détruire tous les bâtiments ennemis", "Meilleur score en 10 minutes", "Meilleur score en 20 minutes"])
	setup_rows["vic"] = _row(v, "Victoire", o_vic)
	o_ctrl = _opt(["Libre : souris et programmes", "Programmes seulement"], 1)
	o_ctrl.tooltip_text = "« Programmes seulement » : la souris sert à regarder et choisir, les ordres viennent des programmes."
	_row(v, "Commandes", o_ctrl)
	v.add_child(HSeparator.new())
	var h := UiTheme.hbox(8)
	v.add_child(h)
	var play := UiTheme.button("Jouer !", _start_new, UiTheme.GOOD)
	play.add_theme_font_size_override("font_size", 20)
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(play)
	h.add_child(UiTheme.button("Charger une partie", _load_game_menu, UiTheme.PANEL_LIGHT))
	h.add_child(UiTheme.button("Éditeur de cartes", _open_map_editor, UiTheme.ACCENT.darkened(0.3)))
	h.add_child(UiTheme.button("Retour", func() -> void: quit_requested.emit(), UiTheme.BAD.darkened(0.3)))
	_update_setup()


func _update_setup() -> void:
	var mission := o_type.selected == 2
	var sandbox := o_type.selected == 1
	var random_map := o_map.selected == 0
	setup_rows["mission"].visible = mission
	mission_text.visible = mission
	for k in ["map", "res", "mult", "pop", "vic"]:
		setup_rows[k].visible = not mission
	for k in ["size", "biome", "seed"]:
		setup_rows[k].visible = not mission and random_map
	for k in ["ais", "lvl"]:
		setup_rows[k].visible = not mission and not sandbox
	if mission and o_mission.selected < _missions.size():
		mission_text.text = str(_missions[o_mission.selected].get("texte", ""))


func _start_new() -> void:
	var size_name: String = ["petite", "moyenne", "grande"][o_size.selected]
	var biome: String = RtsData.biomes().keys()[o_biome.selected]
	var seed_v := int(o_seed.value)
	if seed_v == 0:
		seed_v = randi_range(1, 99999)
	var ais: Array = []
	var lvl: String = ["facile", "moyen", "difficile"][o_lvl.selected]
	if o_type.selected == 0:
		for i in o_ais.selected + 1:
			ais.append(lvl)
	var start: Dictionary = [{"bois": 100, "nourriture": 0, "pierre": 0, "metal": 0},
		{"bois": 200, "nourriture": 100, "pierre": 50, "metal": 0},
		{"bois": 500, "nourriture": 500, "pierre": 300, "metal": 300}][o_res.selected]
	var cfg := {"pop_max": [50, 100, 200][o_pop.selected], "start": start, "res_mult": [1.0, 2.0, 4.0, 10.0][o_mult.selected],
		"victory": "batiments", "time_limit": [0, 600, 1200][o_vic.selected]}
	_mission = {}
	if o_type.selected == 2 and o_mission.selected < _missions.size():
		_mission = _missions[o_mission.selected]
		var mc: Dictionary = _mission.get("cfg", {})
		size_name = str(mc.get("size", "petite"))
		biome = str(mc.get("biome", "plaine"))
		seed_v = int(mc.get("seed", 1))
		ais = mc.get("ais", [])
		cfg["start"] = mc.get("start", start)
		cfg["victory"] = str(mc.get("victory", "batiments"))
		cfg["victory_arg"] = mc.get("victory_arg", null)
		cfg["time_limit"] = 0
		cfg["pop_max"] = 200
	var m: Dictionary
	if o_type.selected != 2 and o_map.selected > 0:
		m = RtsMapGen.load_map(str(_maps[o_map.selected - 1]))
		if m.is_empty():
			_toast("Impossible de lire cette carte.")
			return
	else:
		m = RtsMapGen.generate(seed_v, size_name, biome, ais.size() + 1)
	var ctrl := "libre" if o_ctrl.selected == 0 else "programmes"
	var pls: Array = [{"name": "Toi", "team": 0, "control": ctrl}]
	for i in ais.size():
		pls.append({"name": "Ordinateur %d (%s)" % [i + 1, str(ais[i])], "team": i + 1, "ai": str(ais[i])})
	cfg["map"] = m
	cfg["players"] = pls
	var s := RtsSim.new()
	s.setup(cfg)
	_start_game(s, 0)


func _start_game(s: RtsSim, p: int) -> void:
	Sfx.music("music_rts")
	sim = s
	pid = p
	_acc = 0.0
	_ended_shown = false
	sel = []
	_ctl_groups = {}
	_mode = ""
	setup_root.visible = false
	game_root.visible = true
	end_panel.visible = false
	prog_root.visible = false
	view.my_pid = pid
	view.zoom = 1.0
	view.set_map(sim.map_data())
	mini.refresh_terrain()
	_refresh(true)
	# camera sur l'hotel de ville
	for e in _vd.get("e", []):
		if int(e[2]) == pid and str(e[1]) == "hotel_de_ville":
			view.center_on(Vector2(float(e[3]), float(e[4])))
			break
	goal_label.text = _goal_text()
	_set_sel([])
	if not _mission.is_empty():
		_toast(str(_mission.get("texte", "")), 8.0)


func _goal_text() -> String:
	var st: Dictionary = _g_settings()
	match str(st.get("victory", "batiments")):
		"ressource":
			var a: Array = st.get("victory_arg", ["bois", 100])
			return "But : avoir %d %s" % [int(a[1]), RtsData.res_label(str(a[0]))]
		"batiment":
			var a: Array = st.get("victory_arg", ["maison", 1])
			return "But : %d × %s" % [int(a[1]), RtsData.label(str(a[0]))]
		"technologie":
			return "But : découvrir %s" % RtsData.label(str(st.get("victory_arg", "")))
		"survie":
			return "But : survivre %s" % UiTheme.fmt_time(float(st.get("victory_arg", 300)))
	if float(st.get("time_limit", 0)) > 0:
		return "But : meilleur score en %s" % UiTheme.fmt_time(float(st["time_limit"]))
	return "But : détruire les bâtiments ennemis"


# ================================================================ acces a la partie (locale ou serveur)

func _on() -> bool:
	return sim != null or remote


## Donnees de la partie distante : celle de la classe, ou la partie seule d'un eleve regardee par le professeur.
func _R() -> Dictionary:
	if mirror_key != "":
		return Net.rts_solo.get(mirror_key, {})
	return Net.rts


## (eleve) le professeur regarde ma partie seule : je lui envoie ce que je vois, 4 fois par seconde.
func _solo_push(delta: float) -> void:
	_solo_t -= delta
	if _solo_t > 0.0:
		return
	_solo_t = 0.25
	if _solo_sent != sim or _solo_gen != Net.rts_solo_gen:
		_solo_sent = sim
		_solo_gen = Net.rts_solo_gen
		_solo_n = 0
		_solo_log = -1
		_solo_prog = 0
		var md := sim.map_data()
		var st: Dictionary = sim.settings.duplicate()
		st.erase("map")
		Net.rts_solo_start({"n": md["n"], "terr": (md["terr"] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE),
			"biome": md["biome"], "tile": md["tile"], "pid": pid, "settings": st})
	var v := sim.view(pid)
	var es: Array = []
	var nodes: Array = []
	for e in v["e"]:
		if RtsData.kind_of(str(e[1])) == "node":
			nodes.append(e)
		else:
			es.append(e)
	v["e"] = es
	if _solo_n % 4 == 0:
		v["fog"] = sim.fog_of(pid).compress(FileAccess.COMPRESSION_DEFLATE)
		v["nodes"] = nodes
	var p: Dictionary = sim.pl(pid)
	if not p.is_empty():
		if int(p["log_seq"]) != _solo_log:
			_solo_log = int(p["log_seq"])
			v["log"] = (p["log"] as Array).slice(-60)
		if _solo_n % 8 == 0:
			var h := str(p["programs"]).hash()
			if h != _solo_prog:
				_solo_prog = h
				v["progs"] = p["programs"]
	_solo_n += 1
	if sel.size() == 1:
		v["detail"] = sim.detail(pid, int(sel[0]))
	v["cam"] = [view.cam.x + view.size.x / view.zoom / 2.0, view.cam.y + view.size.y / view.zoom / 2.0, view.zoom]
	v["sel"] = sel.slice(0, 60)
	Net.rts_solo_view(v)


## Partie de la classe : la simulation est sur le serveur.
func start_remote() -> void:
	var inf: Dictionary = _R().get("info", {})
	if inf.is_empty():
		return
	Sfx.music("music_rts")
	remote = true
	sim = null
	observer = bool(inf.get("observer", false))
	pid = int(inf.get("pid", -1))
	_mission = {}
	_ended_shown = false
	sel = []
	_mode = ""
	setup_root.visible = false
	game_root.visible = true
	end_panel.visible = false
	prog_root.visible = false
	for b in _remote_btns:
		(b as Control).visible = false
	pause_btn.visible = observer and mirror_key == ""
	speed_btn.visible = observer and mirror_key == ""
	follow_opt.visible = observer and mirror_key == ""
	view.my_pid = pid
	editor.set_read_only(observer)
	view.set_map({"n": inf["n"], "terr": inf["terr"], "biome": inf["biome"], "tile": inf["tile"]})
	mini.refresh_terrain()
	_R()["fog_new"] = true
	_refresh(true)
	goal_label.text = _goal_text()
	_set_sel([])
	_center_home()


func _center_home() -> void:
	for e in _vd.get("e", []):
		if (int(e[2]) == pid or pid < 0) and str(e[1]) == "hotel_de_ville":
			view.center_on(Vector2(float(e[3]), float(e[4])))
			return


func _g_settings() -> Dictionary:
	if remote:
		return _R().get("info", {}).get("settings", {})
	return sim.settings


func _g_cmd(cmd: Dictionary) -> String:
	if observer:
		return "Tu regardes la partie : seuls les élèves donnent des ordres."
	if remote:
		Net.rts_cmd(cmd)
		return ""
	return sim.command(pid, cmd)


func _g_detail(id: int) -> Dictionary:
	if remote:
		var d: Dictionary = _R().get("detail", {})
		return d if int(d.get("id", -1)) == id else {}
	return sim.detail(pid, id)


func _g_prog(scope: String, key: String) -> Array:
	if remote:
		var pr: Dictionary = _R().get("progs", {})
		var v: Variant = pr.get(scope, [] if scope == "global" else {})
		if scope == "global":
			return v if v is Array else []
		return (v as Dictionary).get(key, []) if v is Dictionary else []
	return sim.vm.get_program(pid, scope, key)


## Tous les programmes du joueur sauf celui-ci (scope, key).
func _g_all_progs(skip_scope: String, skip_key: String) -> Array:
	var all: Dictionary = {}
	if remote:
		all = _R().get("progs", {})
	elif not sim.pl(pid).is_empty():
		all = sim.pl(pid)["programs"]
	var out: Array = []
	if skip_scope != "global" and all.get("global") is Array:
		out.append(all["global"])
	for sc in ["family", "group", "ent"]:
		var d: Variant = all.get(sc, {})
		if d is Dictionary:
			for k in d:
				if not (sc == skip_scope and str(k) == skip_key) and d[k] is Array:
					out.append(d[k])
	return out


## Numeros des unites / batiments qui ont un programme individuel.
func _g_ent_prog_ids() -> Array:
	if remote:
		var v: Variant = (_R().get("progs", {}) as Dictionary).get("ent", {})
		return (v as Dictionary).keys() if v is Dictionary else []
	var p: Dictionary = sim.pl(pid)
	if p.is_empty():
		return []
	return (p["programs"]["ent"] as Dictionary).keys()


func _g_set_prog(scope: String, key: String, prog: Array) -> void:
	if observer:
		return
	if remote:
		Net.rts_prog(scope, key, prog)
		# copie locale en attendant la confirmation du serveur
		var pr: Dictionary = _R().get("progs", {})
		if scope == "global":
			pr["global"] = prog
		else:
			if not pr.has(scope):
				pr[scope] = {}
			pr[scope][key] = prog
		_R()["progs"] = pr
		return
	sim.vm.set_program(pid, scope, key, prog)


func _g_log() -> Array:
	if remote:
		return _R().get("log", [])
	return sim.pl(pid).get("log", []) if sim != null and pid >= 0 else []


func _g_debug() -> Dictionary:
	if not remote and sim != null and pid >= 0:
		return sim.pl(pid)["debug"]
	return _vd.get("me", {}).get("debug", {"paused": false})


func _team(p: int) -> int:
	for x in _vd.get("pl", []):
		if int(x[0]) == p:
			return int(x[3])
	return -1


func _enemies(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and a != b and _team(a) != _team(b)


## Peut-on poser ce batiment ici ? (calcul local, le serveur verifie de nouveau)
func _can_place(bt: String, tc: Vector2i) -> String:
	if not remote:
		return sim.can_place(pid, bt, tc)
	var sz := int(RtsData.building(bt)["size"])
	var fog: PackedByteArray = _R().get("fog", PackedByteArray())
	var occupied := {}
	for e in _vd.get("e", []):
		var k := RtsData.kind_of(str(e[1]))
		if bt == "porte" and str(e[1]) == "mur" and int(e[2]) == pid:
			continue   # une porte peut remplacer un de mes murs
		if k == "building":
			var bs := int(RtsData.building(str(e[1]))["size"])
			var c0 := Vector2i(int(float(e[3]) / view.tile) - bs / 2, int(float(e[4]) / view.tile) - bs / 2)
			if bs % 2 == 0:
				c0 = Vector2i(roundi(float(e[3]) / view.tile) - bs / 2, roundi(float(e[4]) / view.tile) - bs / 2)
			for y in bs:
				for x in bs:
					occupied[c0 + Vector2i(x, y)] = true
		elif k == "node":
			occupied[Vector2i(int(float(e[3]) / view.tile), int(float(e[4]) / view.tile))] = true
	for y in sz:
		for x in sz:
			var c := tc + Vector2i(x, y)
			if c.x < 0 or c.y < 0 or c.x >= view.n or c.y >= view.n or view.terr[c.y * view.n + c.x] != 0 or occupied.has(c):
				return "On ne peut pas construire ici."
			if fog.size() == view.n * view.n and fog[c.y * view.n + c.x] == 0:
				return "Cet endroit n'est pas encore exploré."
	return ""


## Ce batiment est-il disponible (decouvertes et ressources) ?
func _can_build(bt: String) -> String:
	var d := RtsData.building(bt)
	var techs: Array = _vd.get("me", {}).get("techs", [])
	for t in d.get("req", []):
		if not techs.has(t):
			return "Il faut d'abord découvrir : %s." % RtsData.label(str(t))
	return _check_cost(d["levels"][0]["cost"] if d.has("levels") else d["cost"])


func _missing_for(tc: String) -> String:
	var techs: Array = _vd.get("me", {}).get("techs", [])
	var planned: Array = _vd.get("me", {}).get("planned", [])
	var miss: PackedStringArray = []
	for t in RtsData.tech(tc).get("req", []):
		if not techs.has(t) and not planned.has(t):
			miss.append(RtsData.label(str(t)))
	return ", ".join(miss)


# ================================================================ interface de jeu

func _build_game() -> void:
	game_root = Control.new()
	game_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(game_root)
	var root := UiTheme.vbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_root.add_child(root)
	# barre du haut
	var top := UiTheme.panel(UiTheme.PANEL, 5)
	root.add_child(top)
	var h := UiTheme.hbox(10)
	top.add_child(h)
	for r in RtsData.RES:
		h.add_child(_stock_icon(r, RtsData.res_label(r)))
		var l := UiTheme.label("0", 17)
		l.tooltip_text = RtsData.res_label(r)
		l.custom_minimum_size.x = 48
		res_labels[r] = l
		h.add_child(l)
	h.add_child(_stock_icon("population", "Population"))
	pop_label = UiTheme.label("", 17)
	pop_label.tooltip_text = "Population : habitants / places (construis des maisons pour en avoir plus)"
	h.add_child(pop_label)
	time_label = UiTheme.label("0:00", 17, UiTheme.TEXT_DIM)
	h.add_child(time_label)
	goal_label = UiTheme.label("", 14, UiTheme.WARN)
	goal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_label.clip_text = true
	h.add_child(goal_label)
	pause_btn = UiTheme.button("Pause", _toggle_pause, UiTheme.PANEL_LIGHT)
	h.add_child(pause_btn)
	speed_btn = UiTheme.button("Vitesse ×1", _cycle_speed, UiTheme.PANEL_LIGHT)
	h.add_child(speed_btn)
	var bp := UiTheme.button("Programmes (P)", _toggle_programs, UiTheme.ACCENT)
	h.add_child(bp)
	follow_opt = OptionButton.new()
	follow_opt.focus_mode = Control.FOCUS_NONE
	follow_opt.tooltip_text = "Regarder la partie comme un joueur (brouillard, programmes, console)"
	follow_opt.visible = false
	follow_opt.item_selected.connect(_on_follow)
	h.add_child(follow_opt)
	var bsave := UiTheme.button("Sauver", _save_game, UiTheme.PANEL_LIGHT)
	h.add_child(bsave)
	_remote_btns.append(bsave)
	h.add_child(UiTheme.button("Abandonner", _resign, UiTheme.BAD.darkened(0.4)))
	h.add_child(UiTheme.button("Quitter", _quit_game, UiTheme.BAD.darkened(0.3)))
	# carte
	var mid := Control.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	view = RtsView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid.add_child(view)
	view.clicked.connect(_on_click)
	view.double_clicked.connect(_on_double)
	view.rect_selected.connect(_on_rect)
	view.right_clicked.connect(_on_right)
	view.placed.connect(_on_placed)
	coord_lbl = UiTheme.label("", 14)
	coord_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coord_lbl.add_theme_color_override("font_outline_color", Color("101318"))
	coord_lbl.add_theme_constant_override("outline_size", 5)
	coord_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	coord_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	coord_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	coord_lbl.offset_right = -10
	coord_lbl.offset_bottom = -6
	coord_lbl.tooltip_text = "Position de la souris, comme dans les blocs (x vers la droite, y vers le haut)"
	mid.add_child(coord_lbl)
	# groupes crees (armee...) : un clic les selectionne, double clic centre la camera
	group_bar = HFlowContainer.new()
	group_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	group_bar.offset_left = 8
	group_bar.offset_top = 8
	group_bar.offset_right = 420
	group_bar.add_theme_constant_override("h_separation", 4)
	group_bar.add_theme_constant_override("v_separation", 4)
	group_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(group_bar)
	feed = RichTextLabel.new()
	feed.bbcode_enabled = true
	feed.fit_content = true
	feed.scroll_active = false
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	feed.offset_left = 8
	feed.offset_right = 560
	feed.offset_top = -150
	feed.offset_bottom = -6
	feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed.add_theme_font_size_override("normal_font_size", 14)
	feed.add_theme_constant_override("outline_size", 4)
	feed.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	mid.add_child(feed)
	hint = UiTheme.label("", 16, UiTheme.WARN)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.offset_top = 8
	hint.offset_left = -300
	hint.offset_right = 300
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("outline_size", 5)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(hint)
	# panneau du bas : minimap | infos | actions
	var bottom := UiTheme.panel(UiTheme.PANEL, 6)
	bottom.custom_minimum_size.y = 186
	root.add_child(bottom)
	var bh := UiTheme.hbox(8)
	bottom.add_child(bh)
	mini = RtsMinimap.new()
	mini.view = view
	mini.custom_minimum_size = Vector2(172, 172)
	mini.right_clicked.connect(func(w: Vector2) -> void: _on_right(w, false))
	bh.add_child(mini)
	var ip := UiTheme.panel(Color("23262e"), 6)
	ip.custom_minimum_size.x = 330
	bh.add_child(ip)
	var ih := UiTheme.hbox(8)
	ip.add_child(ih)
	info_pic = TextureRect.new()
	info_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	info_pic.custom_minimum_size = Vector2(64, 64)
	info_pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ih.add_child(info_pic)
	var iv := UiTheme.vbox(4)
	iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ih.add_child(iv)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.scroll_active = true
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("normal_font_size", 13)
	info.add_theme_font_size_override("bold_font_size", 15)
	iv.add_child(info)
	queue_box = HFlowContainer.new()
	queue_box.add_theme_constant_override("h_separation", 4)
	queue_box.add_theme_constant_override("v_separation", 4)
	iv.add_child(queue_box)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bh.add_child(sc)
	actions = HFlowContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("h_separation", 5)
	actions.add_theme_constant_override("v_separation", 5)
	sc.add_child(actions)
	# fin de partie
	end_panel = UiTheme.panel(UiTheme.PANEL, 24)
	end_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	game_root.add_child(end_panel)
	var ev := UiTheme.vbox(12)
	end_panel.add_child(ev)
	end_title = UiTheme.label("", 34, UiTheme.WARN)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	var eh := UiTheme.hbox(8)
	ev.add_child(eh)
	eh.add_child(UiTheme.button("Regarder la carte", func() -> void: end_panel.visible = false, UiTheme.PANEL_LIGHT))
	eh.add_child(UiTheme.button("Nouvelle partie", _back_to_setup, UiTheme.GOOD))
	eh.add_child(UiTheme.button("Quitter", func() -> void: quit_requested.emit(), UiTheme.BAD.darkened(0.3)))
	end_panel.visible = false
	# confirmation : ordre a la main sur une unite programmee
	dlg_confirm = ConfirmationDialog.new()
	dlg_confirm.title = "Commande à la main"
	dlg_confirm.dialog_text = "Ces unités suivent un programme.\nLeur donner cet ordre à la main ?\nLeur programme reprendra quand l'ordre sera fini."
	dlg_confirm.ok_button_text = "Oui"
	dlg_confirm.cancel_button_text = "Non"
	dlg_confirm.add_button("Oui, ne plus demander", true, "always")
	dlg_confirm.confirmed.connect(func() -> void: _send(_pending_cmd))
	dlg_confirm.custom_action.connect(func(_a: StringName) -> void:
		_confirm_always = true
		dlg_confirm.hide()
		_send(_pending_cmd))
	add_child(dlg_confirm)
	# menu de construction
	build_pop = PopupPanel.new()
	build_pop.add_theme_stylebox_override("panel", UiTheme.box(Color("1d2230"), 10, 12, Color("3b475c")))
	add_child(build_pop)
	var bv := UiTheme.vbox(10)
	build_pop.add_child(bv)
	bv.add_child(UiTheme.label("Que construire ?", 16, UiTheme.WARN))
	build_scroll = ScrollContainer.new()
	build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(build_scroll)
	build_grid = GridContainer.new()
	build_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_grid.add_theme_constant_override("h_separation", BUILD_GAP)
	build_grid.add_theme_constant_override("v_separation", BUILD_GAP)
	build_scroll.add_child(build_grid)
	_build_programs()


func _on_follow(i: int) -> void:
	var p := i - 1
	Net.master_cmd("m_rts_ctl", ["follow", float(p)])
	pid = p
	view.my_pid = p
	_set_sel([])
	_R()["fog_new"] = true


## Ce que l'eleve envoie au professeur pour son ecran miroir.
func mirror_state() -> Dictionary:
	var st := {"scr": "rts", "solo": not remote, "on": _on(), "prog": prog_root.visible}
	if prog_root.visible and _scope_i < _scopes.size():
		st["pscope"] = [str(_scopes[_scope_i][0]), str(_scopes[_scope_i][1])]
		st["ped"] = editor.program.duplicate(true)   # programme en cours d'ecriture (copie : il change sur place)
		st["pui"] = editor.get_ui_state()
	return st


var _m_prog := {}
var _m_ped: Variant = null


## (professeur) l'eleve ouvre / ferme son programme ou change de programme : pareil ici.
## Entre deux changements, le professeur peut ouvrir ou fermer le panneau lui-meme.
func apply_mirror_state(st: Dictionary) -> void:
	if not remote:
		return
	var want := {"o": bool(st.get("prog", false)), "s": st.get("pscope", [])}
	if want != _m_prog:
		_m_prog = want
		_m_ped = null
		if want["o"] != prog_root.visible:
			_toggle_programs()
		var sc: Array = want["s"]
		if want["o"] and sc.size() == 2:
			_fill_scopes(-1)
			for i in _scopes.size():
				if str(_scopes[i][0]) == str(sc[0]) and str(_scopes[i][1]) == str(sc[1]):
					_select_scope(i)
					break
	if prog_root.visible and st.has("ped"):
		if st["ped"] != _m_ped:
			_m_ped = st["ped"]
			editor.set_program((st["ped"] as Array).duplicate(true))
		editor.apply_ui_state(st.get("pui", {}))


## (professeur, partie seule) meme camera et meme selection que l'eleve.
func _follow_student() -> void:
	var c: Array = _vd.get("cam", [])
	if c.size() == 3:
		view.zoom = float(c[2])
		view.center_on(Vector2(float(c[0]), float(c[1])))
	var s: Array = _vd.get("sel", [])
	if s != sel:
		_set_sel(s.duplicate())


## (professeur, ecran miroir) regarder la partie comme ce joueur. false = pas encore connu.
func follow_name(n: String) -> bool:
	var pls: Array = _vd.get("pl", [])
	for i in pls.size():
		if str(pls[i][1]) == n:
			_fill_follow()
			follow_opt.select(i + 1)
			_on_follow(i + 1)
			return true
	return false


func _fill_follow() -> void:
	if follow_opt.item_count == (_vd.get("pl", []) as Array).size() + 1:
		return
	follow_opt.clear()
	follow_opt.add_item("Tout voir")
	for p in _vd.get("pl", []):
		follow_opt.add_item("Voir comme %s" % str(p[1]))
	follow_opt.select(pid + 1)


func _back_to_setup() -> void:
	if remote:
		remote = false
		quit_requested.emit()
		return
	sim = null
	game_root.visible = false
	setup_root.visible = true
	_maps = RtsMapGen.list_saved()
	o_map.clear()
	o_map.add_item("Carte aléatoire")
	for m in _maps:
		o_map.add_item(str(m))
	_update_setup()


func _quit_game() -> void:
	_apply_program()
	_back_to_setup()


func _toast(msg: String, dur: float = 3.0) -> void:
	hint.text = msg
	var tw := create_tween()
	hint.modulate.a = 1.0
	tw.tween_interval(dur)
	tw.tween_property(hint, "modulate:a", 0.0, 0.6)


# ================================================================ boucle

func _process(delta: float) -> void:
	if not _on():
		return
	_update_coords()
	if remote and _R().is_empty():
		_remote_over()
		return
	if sim != null and not sim.ended and not sim.paused:
		_acc += delta * sim.speed
		var steps := 0
		while _acc >= RtsSim.DT and steps < 8:
			sim.step()
			_acc -= RtsSim.DT
			steps += 1
		if steps >= 8:
			_acc = 0.0
	if sim != null and Net.rts_solo_watched:
		_solo_push(delta)
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.1
		_refresh(false)
	if _mode == "build" or _mode == "wall":
		_update_ghost()


func _refresh(force: bool) -> void:
	if remote:
		_vd = _R().get("view", {})
		if _vd.is_empty():
			return
		view.set_view(_vd)
		if _R().get("fog_new", false):
			_R()["fog_new"] = false
			view.set_fog(_R()["fog"])
		for m in _R().get("msgs", []):
			_toast(str(m))
		_R()["msgs"] = []
		var ctx := ""
		if prog_root.visible:
			ctx = _ctx_key()
		var wsig := "%s|%s" % [str(sel.slice(0, 1)), ctx]
		if mirror_key != "":
			_follow_student()
		elif wsig != _watch_sig or Engine.get_process_frames() % 60 == 0:
			_watch_sig = wsig
			Net.rts_watch(sel.slice(0, 1), ctx)
	else:
		_vd = sim.view(pid)
		view.set_view(_vd)
		_fog_t -= 0.1
		if force or _fog_t <= 0.0:
			_fog_t = 0.3
			view.set_fog(sim.fog_of(pid))
	mini.queue_redraw()
	var me: Dictionary = _vd.get("me", {})
	var st: Dictionary = me.get("stock", {})
	for r in RtsData.RES:
		res_labels[r].text = str(int(st.get(r, 0)))
	pop_label.text = "Pop %d/%d" % [int(me.get("pop", 0)), mini_cap(me)]
	time_label.text = UiTheme.fmt_time(float(_vd.get("t", 0)))
	pause_btn.text = "Reprendre" if bool(_vd.get("paused", false)) else "Pause"
	speed_btn.text = "Vitesse ×%s" % RtsSim.fmt(_vd.get("speed", 1.0))
	# la selection ne garde que ce qui existe encore
	var alive := {}
	for e in _vd.get("e", []):
		alive[int(e[0])] = true
	var keep := sel.filter(func(id: int) -> bool: return alive.has(id))
	if keep.size() != sel.size():
		_set_sel(keep)
	if observer and mirror_key == "":
		_fill_follow()
	_update_info()
	_update_checks()
	_update_feed()
	_update_groups()
	if prog_root.visible:
		_update_debug()
	if bool(_vd.get("ended", false)) and not _ended_shown:
		_ended_shown = true
		var win := int(_vd.get("win", -1))
		end_title.text = ("Partie terminée" if pid < 0 else ("Victoire !" if win == _team(pid) else ("Égalité" if win < 0 else "Défaite…")))
		end_panel.visible = true
		Sfx.music("")
		if pid >= 0:
			Sfx.play("victory" if win == _team(pid) else "defeat", 0.0, 0.0)


func mini_cap(me: Dictionary) -> int:
	return mini(int(me.get("cap", 0)), int(me.get("pop_max", 200)))


func _toggle_pause() -> void:
	if remote:
		Net.master_cmd("m_rts_ctl", ["resume" if bool(_vd.get("paused", false)) else "pause", 0.0])
	elif sim != null:
		sim.paused = not sim.paused


func _cycle_speed() -> void:
	var sp := [1.0, 2.0, 4.0, 0.5]
	var i := sp.find(float(_vd.get("speed", 1.0)))
	var nxt: float = sp[(i + 1) % sp.size()]
	if remote:
		Net.master_cmd("m_rts_ctl", ["speed", nxt])
	elif sim != null:
		sim.speed = nxt


func _resign() -> void:
	if _on() and not bool(_vd.get("ended", false)) and not observer:
		_g_cmd({"k": "resign"})


func _remote_over() -> void:
	remote = false
	_toast("La partie de la classe est terminée.")
	quit_requested.emit()


# ================================================================ barre des groupes

func _group_members(g: String) -> Array:
	var out: Array = []
	for id in (_vd.get("me", {}).get("groups", {}) as Dictionary).get(g, []):
		var r := view.row(int(id))
		if not r.is_empty() and int(r[2]) == pid:
			out.append(int(id))
	return out


func _update_groups() -> void:
	var groups: Dictionary = _vd.get("me", {}).get("groups", {})
	var sig := ""
	for g in groups:
		sig += "%s:%d|" % [str(g), _group_members(str(g)).size()]
	if sig == _group_sig:
		return
	_group_sig = sig
	for c in group_bar.get_children():
		group_bar.remove_child(c)
		c.queue_free()
	if observer:
		return
	for g in groups:
		var gname := str(g)
		var n := _group_members(gname).size()
		var b := UiTheme.button("%s (%d)" % [gname, n], func() -> void: _pick_group(gname), UiTheme.PANEL_LIGHT)
		b.add_theme_font_size_override("font_size", 14)
		b.tooltip_text = "Groupe « %s » : %d unité(s)\nClic : sélectionner · double clic : aller voir" % [gname, n]
		b.disabled = n == 0
		group_bar.add_child(b)


func _pick_group(g: String) -> void:
	_set_sel(_group_members(g))
	var now := Time.get_ticks_msec()
	if _group_click["g"] == g and now - int(_group_click["t"]) < 400:
		_center_sel()
	_group_click = {"g": g, "t": now}


# ================================================================ selection

func _set_sel(ids: Array) -> void:
	sel = ids
	view.sel = {}
	for id in ids:
		view.sel[id] = true
	view.queue_redraw()
	_rebuild_actions()
	_update_info()


func _my_sel() -> Array:
	var out: Array = []
	for id in sel:
		var r := view.row(id)
		if not r.is_empty() and int(r[2]) == pid:
			out.append(id)
	return out


func _on_click(w: Vector2, shift: bool, _ctrl: bool) -> void:
	if _mode in ["patrol", "attack_pos", "rally", "unload"]:
		_do_point_mode(w)
		return
	var e := view.ent_at(w)
	if e.is_empty():
		if not shift:
			_set_sel([])
		return
	var id := int(e[0])
	if shift and int(e[2]) == pid:
		var s := sel.duplicate()
		if s.has(id):
			s.erase(id)
		else:
			s.append(id)
		_set_sel(s)
	else:
		_set_sel([id])


func _on_double(w: Vector2) -> void:
	var e := view.ent_at(w)
	if e.is_empty() or int(e[2]) != pid:
		return
	var t := str(e[1])
	var r := Rect2(view.cam, view.size / view.zoom)
	var ids: Array = []
	for x in view.ents:
		if int(x[2]) == pid and str(x[1]) == t and r.has_point(Vector2(float(x[3]), float(x[4]))):
			ids.append(int(x[0]))
	_set_sel(ids)


func _on_rect(r: Rect2, shift: bool) -> void:
	var units: Array = []
	var blds: Array = []
	for e in view.ents:
		if int(e[2]) != pid or not r.has_point(Vector2(float(e[3]), float(e[4]))):
			continue
		if RtsData.kind_of(str(e[1])) == "unit":
			units.append(int(e[0]))
		else:
			blds.append(int(e[0]))
	var ids: Array = units if not units.is_empty() else blds
	if shift:
		var s := _my_sel()
		for id in ids:
			if not s.has(id):
				s.append(id)
		ids = s
	_set_sel(ids)


func _unhandled_key_input(event: InputEvent) -> void:
	if not _on() or not game_root.visible or not (event is InputEventKey) or not event.pressed:
		return
	var k := event as InputEventKey
	if k.keycode >= KEY_1 and k.keycode <= KEY_9:
		var n := int(k.keycode - KEY_0)
		if k.ctrl_pressed:
			_ctl_groups[n] = _my_sel()
			_toast("Groupe %d : %d sélectionné(s)" % [n, (_ctl_groups[n] as Array).size()], 1.5)
		elif _ctl_groups.has(n):
			_set_sel((_ctl_groups[n] as Array).duplicate())
			if _last_group_key == n and Time.get_ticks_msec() - _last_group_t < 400:
				_center_sel()
			_last_group_key = n
			_last_group_t = Time.get_ticks_msec()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE:
		if _mode != "":
			_cancel_mode()
		elif prog_root.visible:
			_toggle_programs()
		else:
			_set_sel([])
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_P and not prog_root.visible:
		_toggle_programs()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_H:
		for e in view.ents:
			if int(e[2]) == pid and str(e[1]) == "hotel_de_ville":
				view.center_on(Vector2(float(e[3]), float(e[4])))
				break
		get_viewport().set_input_as_handled()


func _center_sel() -> void:
	var s := Vector2.ZERO
	var c := 0
	for id in sel:
		var r := view.row(id)
		if not r.is_empty():
			s += Vector2(float(r[3]), float(r[4]))
			c += 1
	if c > 0:
		view.center_on(s / c)


# ================================================================ ordres

func _free_control() -> bool:
	return str(_vd.get("me", {}).get("control", "libre")) == "libre"


func _on_right(w: Vector2, shift: bool) -> void:
	if _mode != "":
		_cancel_mode()
		return
	var mine := _my_sel()
	if mine.is_empty() or not _on():
		return
	if not _free_control():
		_toast("Mode « programmes seulement » : ce sont tes programmes qui donnent les ordres.")
		return
	var units: Array = []
	var gatherers: Array = []
	var vill: Array = []
	var blds: Array = []
	for id in mine:
		var r := view.row(id)
		var t := str(r[1])
		if RtsData.kind_of(t) == "unit":
			units.append(id)
			if int(RtsData.unit(t).get("carry", 0)) > 0:
				gatherers.append(id)
			if t == "villageois":
				vill.append(id)
		else:
			blds.append(id)
	if units.is_empty():
		_send({"k": "rally", "ids": blds, "x": w.x, "y": w.y})
		view.ping(w, Color("ffeb3b"))
		return
	var tg := view.ent_at(w)
	if tg.is_empty():
		_order({"k": "attack_pos" if shift else "move", "ids": units, "x": w.x, "y": w.y})
		view.ping(w, Color("e53935") if shift else Color("69f0ae"))
		return
	var tt := str(tg[1])
	var kind := RtsData.kind_of(tt)
	var owner := int(tg[2])
	var tid := int(tg[0])
	view.ping(Vector2(float(tg[3]), float(tg[4])), Color("ffeb3b"))
	if kind == "node":
		if not gatherers.is_empty():
			_order({"k": "gather", "ids": gatherers, "target": tid})
		var rest := units.filter(func(id: int) -> bool: return not gatherers.has(id))
		if not rest.is_empty():
			_order({"k": "move", "ids": rest, "x": w.x, "y": w.y})
		return
	if owner >= 0 and owner != pid and _enemies(pid, owner):
		_order({"k": "attack", "ids": units, "target": tid})
		return
	if owner == pid and kind == "building":
		var bd := RtsData.building(tt)
		if (int(tg[7]) & 1) != 0 and not vill.is_empty():
			_order({"k": "help_build", "ids": vill, "target": tid})
		elif bd.has("farm") and not vill.is_empty():
			_order({"k": "gather", "ids": [vill[0]], "target": tid})
		elif int(tg[5]) < int(tg[6]) and not vill.is_empty():
			_order({"k": "repair", "ids": vill, "target": tid})
		elif int(bd.get("garrison", 0)) > 0:
			_order({"k": "garrison", "ids": units, "target": tid})
		else:
			_order({"k": "move", "ids": units, "x": w.x, "y": w.y})
		return
	if owner == pid and kind == "unit" and int(RtsData.unit(tt).get("capacity", 0)) > 0:
		_order({"k": "garrison", "ids": units, "target": tid})
		return
	if owner == pid and kind == "unit":
		_order({"k": "follow", "ids": units, "target": tid})
		return
	_order({"k": "move", "ids": units, "x": w.x, "y": w.y})


## Ordre a la main pour des unites : confirmation si elles ont un programme.
func _order(cmd: Dictionary) -> void:
	cmd["manual"] = true
	var programmed := false
	for id in cmd.get("ids", []):
		var r := view.row(int(id))
		if not r.is_empty() and (int(r[7]) & 32) != 0:
			programmed = true
	if programmed and not _confirm_always:
		_pending_cmd = cmd
		dlg_confirm.popup_centered()
		return
	_send(cmd)


func _send(cmd: Dictionary) -> void:
	if not _on():
		return
	var err := _g_cmd(cmd)
	if err != "":
		_toast(err)
	_ui_t = 0.0
	_sel_sig = ""


func _cancel_mode() -> void:
	_mode = ""
	_mode_arg = {}
	view.ghost = {}
	view.queue_redraw()
	hint.text = ""


func _set_mode(m: String, arg: Dictionary, msg: String) -> void:
	if not _free_control():
		_toast("Mode « programmes seulement » : ce sont tes programmes qui donnent les ordres.")
		return
	_mode = m
	_mode_arg = arg
	hint.modulate.a = 1.0
	hint.text = msg + "  (clic droit ou Échap : annuler)"


func _do_point_mode(w: Vector2) -> void:
	var mine := _my_sel()
	match _mode:
		"patrol": _order({"k": "patrol", "ids": mine, "x": w.x, "y": w.y})
		"attack_pos": _order({"k": "attack_pos", "ids": mine, "x": w.x, "y": w.y})
		"rally": _send({"k": "rally", "ids": mine, "x": w.x, "y": w.y})
		"unload": _order({"k": "unload", "ids": mine, "x": w.x, "y": w.y})
	view.ping(w, Color("ffeb3b"))
	_cancel_mode()


func _tile_at(w: Vector2) -> Vector2i:
	return Vector2i(int(floor(w.x / view.tile)), int(floor(w.y / view.tile)))


func _update_ghost() -> void:
	var bt := str(_mode_arg.get("bt", "maison"))
	var sz := int(RtsData.building(bt)["size"])
	var w := view.to_world(view.get_local_mouse_position())
	var tc := _tile_at(w) - Vector2i(sz / 2, sz / 2)
	if _mode == "wall" and _mode_arg.has("from"):
		var a: Vector2i = _mode_arg["from"]
		var steps := maxi(absi(tc.x - a.x), absi(tc.y - a.y))
		var cells: Array = []
		var ok := true
		for s in steps + 1:
			var c := Vector2i(roundi(lerpf(a.x, tc.x, float(s) / maxf(1, steps))), roundi(lerpf(a.y, tc.y, float(s) / maxf(1, steps))))
			if not cells.has(c):
				cells.append(c)
		view.ghost = {"bt": bt, "tc": tc, "ok": ok, "cells": cells}
	else:
		view.ghost = {"bt": bt, "tc": tc, "ok": _can_place(bt, tc) == ""}
	view.queue_redraw()


func _on_placed(w: Vector2) -> void:
	var bt := str(_mode_arg.get("bt", "maison"))
	var sz := int(RtsData.building(bt)["size"])
	var tc := _tile_at(w) - Vector2i(sz / 2, sz / 2)
	var vill := _my_sel().filter(func(id: int) -> bool: return str(view.row(id)[1]) == "villageois")
	if _mode == "build":
		_order({"k": "build", "ids": vill, "bt": bt, "tx": tc.x, "ty": tc.y})
		if not Input.is_key_pressed(KEY_SHIFT):
			_cancel_mode()
	elif _mode == "wall":
		if not _mode_arg.has("from"):
			_mode_arg["from"] = tc
			_mode_arg["from_w"] = w
			hint.text = "Clique où le mur s'arrête."
		else:
			var a: Vector2 = _mode_arg["from_w"]
			_order({"k": "wall", "ids": vill, "bt": bt, "x": a.x, "y": a.y, "x2": w.x, "y2": w.y})
			_cancel_mode()


# ================================================================ panneau d'actions

func _act(text: String, cb: Callable, tip: String = "", check: Callable = Callable(),
		col: Color = UiTheme.PANEL_LIGHT, icon: Texture2D = null, level: int = 0) -> Button:
	var b := UiTheme.button(text, cb, col)
	if icon != null:
		b.text = ""
		b.accessibility_name = text
		b.custom_minimum_size = Vector2(50, 46)
		b.icon = icon
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 32)
		b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.42))
		if level > 0:
			var badge := UiTheme.label(str(level), 11)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_color_override("font_outline_color", Color("171b25"))
			badge.add_theme_constant_override("outline_size", 4)
			b.add_child(badge)
			badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			badge.offset_left = -12
			badge.offset_top = 1
		if tip.is_empty():
			tip = text
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 13)
	actions.add_child(b)
	if check.is_valid():
		_act_checks.append([b, check, tip])
		var unavailable: String = check.call()
		if not unavailable.is_empty():
			b.disabled = true
			b.tooltip_text += "\n⚠ " + unavailable
	return b


func _sel_signature() -> String:
	var parts: PackedStringArray = []
	for id in _my_sel():
		var r := view.row(id)
		parts.append("%d:%s:%d:%d:%d" % [id, str(r[1]), int(r[7]) & (1 | 2 | 32 | 64), int(r[8]), int(r[12])])
	parts.append(str((_vd.get("me", {}).get("techs", []) as Array).size()))
	parts.append(str((_vd.get("me", {}).get("planned", []) as Array).size()))
	return ",".join(parts)


func _rebuild_actions() -> void:
	_sel_sig = _sel_signature()
	for c in actions.get_children():
		actions.remove_child(c)
		c.queue_free()
	_act_checks.clear()
	var mine := _my_sel()
	if mine.is_empty() or not _on():
		return
	var rows: Array = []
	var types := {}
	for id in mine:
		var r := view.row(id)
		rows.append(r)
		types[str(r[1])] = true
	var first: Array = rows[0]
	var t0 := str(first[1])
	var building_selected := types.size() == 1 and RtsData.kind_of(t0) == "building"
	var all_units := true
	for r in rows:
		if RtsData.kind_of(str(r[1])) != "unit":
			all_units = false
	if all_units:
		var team_u: Color = view.colors.get(pid, Color.WHITE)
		if types.has("villageois"):
			_act("Construire…", _open_build_menu.bind(false), "Construire un bâtiment", Callable(), UiTheme.GOOD.darkened(0.2),
				_cmd_icon("construction"))
			_act("Mur / porte…", _open_build_menu.bind(true), "Mur ou porte : deux clics, le début et la fin du mur",
				Callable(), UiTheme.GOOD.darkened(0.35), RtsArt.texture("buildings", "mur_0", team_u))
		_act("Stop", func() -> void: _order({"k": "stop", "ids": _my_sel()}), "Stop : arrêter ce qu'il fait",
			Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("stop"))
		var military := false
		var transport := false
		for r in rows:
			if not RtsData.unit(str(r[1])).get("weapons", []).is_empty() and str(r[1]) != "villageois":
				military = true
			if int(RtsData.unit(str(r[1])).get("capacity", 0)) > 0:
				transport = true
		if military:
			_act("Attaquer une position", func() -> void: _set_mode("attack_pos", {}, "Clique sur la position à attaquer."),
				"", Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("attaque"))
			_act("Patrouiller", func() -> void: _set_mode("patrol", {}, "Clique sur le bout de la patrouille."),
				"", Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("patrouille"))
		_act("Explorer", func() -> void: _order({"k": "explore", "ids": _my_sel()}), "Explorer la carte",
			Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("explorer"))
		_act("Retraite", func() -> void: _order({"k": "retreat", "ids": _my_sel()}), "Retraite : revenir à la base",
			Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("retraite"))
		if transport:
			_act("Débarquer…", func() -> void: _set_mode("unload", {}, "Clique sur la côte où débarquer."),
				"Débarquer les passagers", Callable(), UiTheme.PANEL_LIGHT, _cmd_icon("sortie"))
		var st := OptionButton.new()
		st.focus_mode = Control.FOCUS_NONE
		st.add_item("Posture…")
		for c in BlockDefs.CHOICES["st"]:
			st.add_icon_item(_cmd_icon(STANCE_ICONS.get(str(c[0]), "armure")), str(c[1]))
		st.add_theme_constant_override("icon_max_width", 24)
		st.add_theme_font_size_override("font_size", 13)
		st.tooltip_text = "Comment réagir face aux ennemis"
		st.item_selected.connect(func(i: int) -> void:
			if i > 0:
				_send({"k": "stance", "ids": _my_sel(), "st": str(BlockDefs.CHOICES["st"][i - 1][0])}))
		actions.add_child(st)
	elif building_selected and (int(first[7]) & 1) == 0:
		var d := RtsData.building(t0)
		var team: Color = view.colors.get(pid, Color.WHITE)
		for ut in d.get("produces", []):
			var ud := RtsData.unit(str(ut))
			_act("Produire : %s" % RtsData.label(str(ut)),
				func() -> void: _send({"k": "produce", "ids": _my_sel(), "ut": str(ut)}),
				"Produire : %s\nCoût : %s\nTemps : %d s" % [RtsData.label(str(ut)), RtsData.cost_text(ud["cost"]), int(ud["time"])],
				_check_unit.bind(str(ut)), UiTheme.ACCENT.darkened(0.35), RtsArt.texture("units", str(ut), team))
		var techs: Array = _vd.get("me", {}).get("techs", [])
		var planned: Array = _vd.get("me", {}).get("planned", [])
		var listed := {}
		for tc in d.get("research", []):
			if techs.has(tc) or planned.has(tc):
				continue   # deja decouverte, en cours ou dans la file : on propose la suivante
			var id := str(tc)
			var td := RtsData.tech(id)
			var separator := id.rfind("_")
			var suffix := id.substr(separator + 1)
			var level := suffix.to_int() if suffix.is_valid_int() else 0
			var family := id.left(separator) if level > 0 else id
			if listed.has(family):
				continue   # une seule amelioration a la fois par famille : la suivante apparait ensuite
			listed[family] = true
			var button := _act(RtsData.label(id), func() -> void: _send({"k": "research", "ids": [_my_sel()[0]], "tc": id}),
				"%s\n%s\nCoût : %s" % [RtsData.label(id), str(td.get("desc", "")), RtsData.cost_text(td["cost"])],
				_check_tech.bind(id), Color("7e57c2").darkened(0.3), RtsArt.technology_icon(family), level)
			var subject := RtsArt.technology_subject(family)
			if subject != null:
				var picture := TextureRect.new()
				picture.texture = subject
				picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
				button.add_child(picture)
				picture.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
				picture.offset_left = 2
				picture.offset_top = -19
				picture.offset_right = 21
				picture.offset_bottom = 0
		if d.has("levels") and int(first[8]) + 1 < (d["levels"] as Array).size():
			var next_level := int(first[8]) + 1
			var nl: Dictionary = d["levels"][next_level]
			var upgrade := "Améliorer : %s" % str(nl.get("label", ""))
			_act(upgrade, func() -> void: _send({"k": "upgrade", "ids": _my_sel()}),
				"%s\nCoût : %s" % [upgrade, RtsData.cost_text(nl["cost"])], Callable(), UiTheme.WARN.darkened(0.4),
				RtsArt.texture("buildings", RtsArt.building_id(t0, next_level, 1.0, false), team), next_level + 1)
		if d.has("gate"):
			var closed := (int(first[7]) & 2) == 0
			_act("Ouvrir la porte" if closed else "Fermer la porte", func() -> void:
				var r := view.row(_my_sel()[0])
				_send({"k": "gate", "ids": _my_sel(), "open": (int(r[7]) & 2) == 0}),
				"", Callable(), UiTheme.PANEL_LIGHT,
				RtsArt.texture("buildings", RtsArt.building_id(t0, int(first[8]), 1.0, closed), team))
		if d.get("produces", []).is_empty() and not d.get("research", []).is_empty():
			_act("Annuler la dernière recherche en attente", func() -> void: _send({"k": "cancel", "ids": _my_sel()}),
				"Annuler la dernière recherche en attente\nRend les ressources.", Callable(), UiTheme.PANEL_LIGHT,
				RtsArt.texture("commands", "annuler"))
		if not d.get("produces", []).is_empty():
			_act("Annuler la dernière production", func() -> void: _send({"k": "cancel", "ids": _my_sel()}),
				"Annuler la dernière production\nRend les ressources.", Callable(), UiTheme.PANEL_LIGHT,
				RtsArt.texture("commands", "annuler"))
			_act("Point de ralliement", func() -> void: _set_mode("rally", {}, "Clique où les nouvelles unités iront."),
				"Point de ralliement des nouvelles unités", Callable(), UiTheme.PANEL_LIGHT, RtsArt.texture("commands", "ralliement"))
		if int(d.get("garrison", 0)) > 0 and int(first[12]) > 0:
			_act("Faire sortir les unités (%d)" % int(first[12]), func() -> void: _send({"k": "unload_here", "ids": _my_sel()}),
				"", Callable(), UiTheme.PANEL_LIGHT, RtsArt.texture("commands", "sortie"))
	# demolir (ou annuler un chantier) : seulement des batiments
	var all_buildings := true
	var any_site := false
	for r in rows:
		if RtsData.kind_of(str(r[1])) != "building":
			all_buildings = false
		elif (int(r[7]) & 1) != 0:
			any_site = true
	if all_buildings:
		var dem_txt := "Annuler la construction" if any_site and rows.size() == 1 else "Démolir"
		_act(dem_txt, _ask_demolish, "%s\n%s" % [dem_txt, "Chantier : les ressources sont rendues.\nBâtiment fini : il est détruit, rien n'est rendu."],
			Callable(), UiTheme.BAD.darkened(0.35), _cmd_icon("demolir"))
	# programmes
	var any_manual := false
	var any_prog := false
	for r in rows:
		if (int(r[7]) & 64) != 0:
			any_manual = true
		if (int(r[7]) & 32) != 0:
			any_prog = true
	if any_manual:
		_act("Rendre au programme", func() -> void: _send({"k": "release", "ids": _my_sel()}), "Le programme reprend la main",
			Callable(), UiTheme.ACCENT.darkened(0.2), _building_command_icon(building_selected, "reprendre"))
	if any_prog:
		_act("Suspendre le programme", func() -> void: _send({"k": "prog_pause", "ids": _my_sel(), "on": true}),
			"", Callable(), UiTheme.PANEL_LIGHT, _building_command_icon(building_selected, "pause"))
	else:
		var d0: Dictionary = _g_detail(int(mine[0]))
		if d0.get("prog_off", false):
			_act("Reprendre le programme", func() -> void: _send({"k": "prog_pause", "ids": _my_sel(), "on": false}),
				"", Callable(), UiTheme.PANEL_LIGHT, _building_command_icon(building_selected, "reprendre"))
	_act("Créer un groupe…", _ask_group, "Créer un groupe avec son propre programme", Callable(), UiTheme.PANEL_LIGHT,
		_building_command_icon(building_selected, "groupe"))
	_act("Programme…", _open_program_for_sel, "Ouvrir le programme de cette famille", Callable(), UiTheme.ACCENT,
		_building_command_icon(building_selected, "programme"))


func _ask_demolish() -> void:
	var ids := _my_sel()
	if ids.is_empty():
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = "Démolir"
	var r := view.row(int(ids[0]))
	var site := not r.is_empty() and (int(r[7]) & 1) != 0
	dlg.dialog_text = ("Annuler ce chantier ? Les ressources te sont rendues." if site and ids.size() == 1
		else "Démolir %d bâtiment(s) ? Un bâtiment fini est détruit, rien n'est rendu." % ids.size())
	dlg.ok_button_text = "Oui"
	dlg.cancel_button_text = "Non"
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		_send({"k": "demolish", "ids": ids})
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()


func _building_command_icon(_building_selected: bool, id: String) -> Texture2D:
	return _cmd_icon(id)


const STANCE_ICONS := {"agressive": "attaque", "defensive": "armure", "tenir": "tenir", "passive": "passive"}


func _cmd_icon(id: String) -> Texture2D:
	return RtsArt.texture("commands", id)


## Image BBCode d'une ressource pour le panneau d'infos.
func _res_img(r: String) -> String:
	return "[img=16x16]res://assets/rts/icons/%s.png[/img]" % r if ResourceLoader.exists("res://assets/rts/icons/%s.png" % r) else RtsData.res_label(r)


## Coût en images : une icône + un nombre par ressource.
func _cost_row(cost: Dictionary, dim: bool = false) -> HBoxContainer:
	var h := UiTheme.hbox(4)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var any := false
	for r in RtsData.RES:
		if int(cost.get(r, 0)) <= 0:
			continue
		any = true
		var ic := _stock_icon(str(r), RtsData.res_label(str(r)))
		ic.custom_minimum_size = Vector2(16, 16)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
		var l := UiTheme.label(str(int(cost[r])), 12, UiTheme.TEXT_DIM if dim else UiTheme.TEXT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	if not any:
		h.add_child(UiTheme.label("gratuit", 12, UiTheme.TEXT_DIM))
	return h


func _check_unit(ut: String) -> String:
	var ud := RtsData.unit(ut)
	var me: Dictionary = _vd.get("me", {})
	for t in ud.get("req", []):
		if not (me.get("techs", []) as Array).has(t):
			return "Il faut d'abord découvrir : %s" % RtsData.label(str(t))
	if int(me.get("pop", 0)) + int(ud["pop"]) > mini_cap(me):
		return "Plus de place : construis des maisons"
	return _check_cost(ud["cost"])


func _check_tech(tc: String) -> String:
	var miss := _missing_for(tc)
	if miss != "":
		return "Il faut d'abord découvrir : %s" % miss
	return _check_cost(RtsData.tech(tc)["cost"])


func _check_cost(cost: Dictionary) -> String:
	var st: Dictionary = _vd.get("me", {}).get("stock", {})
	for r in cost:
		if int(st.get(r, 0)) < int(cost[r]):
			return "Pas assez de %s" % RtsData.res_label(str(r))
	return ""


func _update_checks() -> void:
	if _sel_signature() != _sel_sig:
		_rebuild_actions()
		return
	for c in _act_checks:
		var b: Button = c[0]
		if not is_instance_valid(b):
			continue
		var err: String = (c[1] as Callable).call()
		b.disabled = err != ""
		b.tooltip_text = str(c[2]) + ("\n⚠ " + err if err != "" else "")


func _open_build_menu(walls: bool) -> void:
	for c in build_grid.get_children():
		build_grid.remove_child(c)
		c.queue_free()
	var team: Color = view.colors.get(pid, Color.WHITE)
	for bt in RtsData.buildings():
		var is_wall: bool = bt == "mur" or bt == "porte"
		if is_wall != walls:
			continue
		var d := RtsData.building(bt)
		var cost: Dictionary = d["levels"][0]["cost"] if d.has("levels") else d["cost"]
		var err := _can_build(bt)
		var title := RtsData.label(bt)
		var cost_text := RtsData.cost_text(cost)
		var b := UiTheme.button("", func() -> void:
			build_pop.hide()
			_set_mode("wall" if walls else "build", {"bt": bt},
				"Clique sur la carte pour poser : %s" % title if not walls else "Clique où le mur commence."),
			UiTheme.PANEL_LIGHT)
		b.custom_minimum_size = BUILD_TILE
		b.accessibility_name = title
		b.disabled = err != ""
		b.tooltip_text = "%s\nCoût : %s" % [title, cost_text]
		if not str(d.get("desc", "")).is_empty():
			b.tooltip_text += "\n" + str(d["desc"])
		if b.disabled:
			b.tooltip_text += "\n⚠ " + err
		var art := RtsArt.texture("buildings", RtsArt.building_id(bt, 0, 1.0, false), team)
		_build_card(b, art, title, cost)
		build_grid.add_child(b)
	var room := get_viewport_rect().size
	var columns := clampi(floori((room.x - 56.0) / (BUILD_TILE.x + BUILD_GAP)), 1, 4)
	build_grid.columns = mini(columns, maxi(1, build_grid.get_child_count()))
	var rows := ceili(float(build_grid.get_child_count()) / build_grid.columns)
	var width := build_grid.columns * (BUILD_TILE.x + BUILD_GAP) - BUILD_GAP + 18.0
	var height := rows * (BUILD_TILE.y + BUILD_GAP) - BUILD_GAP
	build_scroll.custom_minimum_size = Vector2(width, minf(height, maxf(120.0, room.y - 100.0)))
	build_scroll.scroll_vertical = 0
	build_pop.reset_size()
	build_pop.popup_centered()


func _build_card(button: Button, art: Texture2D, title: String, cost: Dictionary) -> void:
	var content := UiTheme.vbox(2)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 7
	content.offset_right = -7
	content.offset_top = 6
	content.offset_bottom = -6
	if button.disabled:
		content.modulate.a = 0.53
	var picture := TextureRect.new()
	picture.texture = art
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(picture)
	var name_label := UiTheme.label(title, 14)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(name_label)
	content.add_child(_cost_row(cost))


func _ask_group() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Créer un groupe"
	var v := UiTheme.vbox(6)
	v.add_child(UiTheme.label("Nom du groupe (par exemple : gardes) :", 14))
	var le := LineEdit.new()
	le.max_length = 20
	v.add_child(le)
	dlg.add_child(v)
	dlg.confirmed.connect(func() -> void:
		_send({"k": "group", "ids": _my_sel(), "name": le.text.strip_edges()})
		_toast("Groupe « %s » créé. Tu peux lui écrire un programme." % le.text.strip_edges()))
	dlg.close_requested.connect(dlg.queue_free)
	dlg.confirmed.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(360, 120))
	le.grab_focus()


# ================================================================ informations

func _update_info() -> void:
	if not _on():
		return
	if sel.is_empty():
		var me: Dictionary = _vd.get("me", {})
		var txt := "[b]Ta civilisation[/b]\n"
		txt += "Découvertes : %d\n" % (me.get("techs", []) as Array).size()
		var groups: Dictionary = me.get("groups", {})
		if not groups.is_empty():
			txt += "Groupes : %s\n" % ", ".join(PackedStringArray(groups.keys()))
		txt += "\n[color=#9aa3b2]Clic : choisir · glisser : sélection en rectangle · clic droit : ordre\n"
		txt += "Molette : zoom · flèches / ZQSD : caméra · Ctrl+1..9 : groupes · H : hôtel de ville · P : programmes[/color]"
		info.text = txt
		info_pic.texture = RtsArt.texture("buildings", "hotel_de_ville", view.colors.get(pid, Color.WHITE))
		_update_queue({})
		return
	if sel.size() > 1:
		var count := {}
		for id in sel:
			var r := view.row(id)
			if not r.is_empty():
				count[str(r[1])] = int(count.get(str(r[1]), 0)) + 1
		var parts: PackedStringArray = []
		var first_t := ""
		for t in count:
			if first_t == "":
				first_t = str(t)
			parts.append("%s %d × %s" % [_kind_img(str(t), 22), count[t], RtsData.label(t)])
		info.text = "[b]%d sélectionnés[/b]\n%s" % [sel.size(), "\n".join(parts)]
		info_pic.texture = _kind_tex(first_t)
		_update_queue({})
		return
	var d := _g_detail(int(sel[0]))
	if d.is_empty():
		info.text = ""
		info_pic.texture = null
		_update_queue({})
		return
	var owner := int(d.get("owner", -1))
	var row0 := view.row(int(sel[0]))
	info_pic.texture = _kind_tex(str(d.get("type", row0[1] if not row0.is_empty() else "")), int(row0[8]) if row0.size() > 8 else 0,
		owner)
	_update_queue(d if owner == pid else {})
	var txt := "[b]%s[/b] [color=#9aa3b2]n°%d[/color]" % [str(d["label"]).capitalize(), int(d["id"])]
	if owner >= 0:
		var pl: Array = _vd.get("pl", [])
		if owner < pl.size():
			txt += "  [color=#%s]%s[/color]" % [str(pl[owner][2]), str(pl[owner][1])]
	txt += "\n"
	if d["kind"] == "node":
		txt += "Reste : %d %s" % [int(d.get("amount", 0)), _res_img(str(d.get("res", "")))]
		info.text = txt
		return
	txt += "Vie : %d / %d\n" % [int(d["hp"]), int(d["max"])]
	if owner != pid:
		info.text = txt
		return
	txt += "Tâche : %s\n" % str(d.get("task", ""))
	var carry: Array = d.get("carry", ["", 0])
	if int(carry[1]) > 0:
		txt += "Porte : %d %s\n" % [int(carry[1]), _res_img(str(carry[0]))]
	if d.has("level_label"):
		txt += "Niveau : %s\n" % str(d["level_label"])
	var stt: Dictionary = d.get("stats", {})
	if d["kind"] == "unit":
		txt += "Armure %s · résistance %s · vitesse %s\n" % [RtsSim.fmt(stt.get("armor", 0)), RtsSim.fmt(stt.get("resist", 0)),
			RtsSim.fmt(stt.get("speed", 0))]
		txt += "Posture : %s\n" % str(d.get("stance", ""))
	for wpn in d.get("weapons", []):
		txt += "Arme : %s dégâts, portée %s\n" % [RtsSim.fmt(wpn.get("dmg", 0)), RtsSim.fmt(wpn.get("range", 0))]
	var scope := str(d.get("scope", ""))
	if scope != "":
		txt += "[color=#4c97ff]Programme : %s%s[/color]\n" % [_scope_label(scope),
			" (pris en main)" if d.get("manual", false) else (" (suspendu)" if d.get("prog_off", false) else "")]
	info.text = txt


## Image d'une unite, d'un batiment ou d'une ressource (couleur du joueur).
func _kind_tex(t: String, level: int = 0, owner: int = -1) -> Texture2D:
	if t == "":
		return null
	var team: Color = view.colors.get(owner if owner >= 0 else pid, Color.WHITE)
	match RtsData.kind_of(t):
		"unit": return RtsArt.texture("units", t, team)
		"building": return RtsArt.texture("buildings", RtsArt.building_id(t, level, 1.0, false), team)
	return RtsArt.texture("resources", t)


func _kind_img(t: String, px: int) -> String:
	var folder: String = {"unit": "units", "building": "buildings"}.get(RtsData.kind_of(t), "resources")
	var id := RtsArt.building_id(t, 0, 1.0, false) if folder == "buildings" else t
	var path := "res://assets/rts/%s/%s.png" % [folder, id]
	return "[img=%dx%d]%s[/img]" % [px, px, path] if ResourceLoader.exists(path) else ""


## File d'attente en images : unites en production et recherche, avec barre d'avancement.
func _update_queue(d: Dictionary) -> void:
	var items: Array = []   # [texture, nom, avancement (-1 = en attente)]
	var rs: Dictionary = d.get("research", {})
	if not rs.is_empty():
		var tid := str(rs.get("id", ""))
		var sep := tid.rfind("_")
		var suf := tid.substr(sep + 1)
		var fam := tid.left(sep) if suf.is_valid_int() else tid
		items.append([RtsArt.technology_icon(fam), ("Amélioration" if tid == "__niveau" else "Recherche : " + RtsData.label(tid)),
			1.0 - float(rs["t"]) / maxf(0.01, float(rs["total"])), "research", 0])
	var rq: Array = d.get("rqueue", [])
	for ri in rq.size():
		var t2 := str(rq[ri])
		var sep2 := t2.rfind("_")
		var fam2 := t2.left(sep2) if t2.substr(sep2 + 1).is_valid_int() else t2
		if t2 == "__niveau":
			items.append([RtsArt.texture("commands", "construction"), "En attente : Amélioration", -1.0, "rq", ri])
		else:
			items.append([RtsArt.technology_icon(fam2), "En attente : " + RtsData.label(t2), -1.0, "rq", ri])
	var q: Array = d.get("queue", [])
	for i in q.size():
		var it: Dictionary = q[i]
		items.append([RtsArt.texture("units", str(it["u"]), view.colors.get(pid, Color.WHITE)), RtsData.label(str(it["u"])),
			1.0 - float(it["t"]) / maxf(0.01, float(it["total"])) if i == 0 else -1.0, "unit", i])
	var sig := str(d.get("id", 0)) + ":"
	for it in items:
		sig += str(it[1]) + ("*" if float(it[2]) >= 0.0 else "") + "|"
	if sig != _queue_sig:
		_queue_sig = sig
		for c in queue_box.get_children():
			queue_box.remove_child(c)
			c.queue_free()
		_queue_bars.clear()
		for it in items:
			var cell := PanelContainer.new()
			cell.add_theme_stylebox_override("panel", UiTheme.box(Color("2f3442"), 6, 2, Color("4a5468")))
			cell.tooltip_text = str(it[1]) + "\nClic : retirer de la file (ressources rendues)"
			cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var bid := int(d.get("id", 0))
			var qk := str(it[3])
			var qi := int(it[4])
			cell.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
						and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not observer:
					_send({"k": "cancel", "ids": [bid], "q": qk, "i": qi})
					Sfx.play("ui_delete", -4.0))
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 1)
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(cv)
			var pic := TextureRect.new()
			pic.texture = it[0]
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(34, 34)
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.add_child(pic)
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(34, 5)
			bar.max_value = 1.0
			bar.step = 0.0
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_theme_stylebox_override("background", UiTheme.box(Color("161922"), 2, 0))
			bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.GOOD, 2, 0))
			bar.visible = float(it[2]) >= 0.0
			if not bar.visible:
				pic.modulate.a = 0.6
			cv.add_child(bar)
			_queue_bars.append(bar)
			queue_box.add_child(cell)
	for i in mini(items.size(), _queue_bars.size()):
		(_queue_bars[i] as ProgressBar).value = maxf(0.0, float(items[i][2]))


## x et y de la souris sur la carte, dans le repere des blocs (y vers le haut).
func _update_coords() -> void:
	if coord_lbl == null or view.n <= 0:
		return
	var m := view.get_local_mouse_position()
	if not Rect2(Vector2.ZERO, view.size).has_point(m):
		coord_lbl.text = ""
		return
	var w := view.to_world(m)
	var ws := float(view.n * view.tile)
	if w.x < 0.0 or w.y < 0.0 or w.x > ws or w.y > ws:
		coord_lbl.text = ""
		return
	coord_lbl.text = "x %d   y %d" % [roundi(w.x), roundi(ws - w.y)]


func _scope_label(s: String) -> String:
	match s:
		"ent": return "individuel"
		"group": return "de groupe"
		"family": return "de famille"
		"global": return "global"
	return s


func _log_lines() -> Array:
	return _g_log()


func _update_feed() -> void:
	var lg := _log_lines()
	var now := float(_vd.get("t", 0))
	var lines: PackedStringArray = []
	for l in lg.slice(-6):
		if now - float(l[4]) > 12.0:
			continue
		lines.append("[color=#%s]%s[/color]" % [LVL_COL.get(str(l[1]), "ffffff"), str(l[2])])
	feed.text = "\n".join(lines)


# ================================================================ sauvegardes

func _save_game() -> void:
	if sim == null:
		return
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var dt := Time.get_datetime_dict_from_system()
	var name := "partie_%04d-%02d-%02d_%02dh%02d" % [dt["year"], dt["month"], dt["day"], dt["hour"], dt["minute"]]
	var f := FileAccess.open("%s/%s.txt" % [SAVE_DIR, name], FileAccess.WRITE)
	if f == null:
		_toast("Impossible d'enregistrer la partie.")
		return
	f.store_string(sim.save_text())
	f.close()
	_toast("Partie enregistrée : %s" % name)


func _load_game_menu() -> void:
	var pop := PopupPanel.new()
	var v := UiTheme.vbox(6)
	pop.add_child(v)
	v.add_child(UiTheme.label("Parties enregistrées", 16, UiTheme.WARN))
	var lst := ItemList.new()
	lst.custom_minimum_size = Vector2(380, 260)
	v.add_child(lst)
	var d := DirAccess.open(SAVE_DIR)
	var files: Array = []
	if d != null:
		for f in d.get_files():
			if f.ends_with(".txt"):
				files.append(f.get_basename())
	files.sort()
	files.reverse()
	for f in files:
		lst.add_item(str(f))
	var h := UiTheme.hbox(6)
	v.add_child(h)
	h.add_child(UiTheme.button("Charger", func() -> void:
		var s := lst.get_selected_items()
		if s.is_empty():
			return
		var fa := FileAccess.open("%s/%s.txt" % [SAVE_DIR, files[s[0]]], FileAccess.READ)
		if fa == null:
			return
		var loaded := RtsSim.from_text(fa.get_as_text())
		pop.hide()
		if loaded == null:
			_toast("Ce fichier n'est pas une partie valide.")
			return
		_mission = {}
		_start_game(loaded, 0), UiTheme.GOOD))
	h.add_child(UiTheme.button("Supprimer", func() -> void:
		var s := lst.get_selected_items()
		if s.is_empty():
			return
		DirAccess.remove_absolute("%s/%s.txt" % [SAVE_DIR, files[s[0]]])
		files.remove_at(s[0])
		lst.remove_item(s[0]), UiTheme.BAD.darkened(0.3)))
	h.add_child(UiTheme.button("Fermer", func() -> void: pop.hide(), UiTheme.PANEL_LIGHT))
	pop.popup_hide.connect(pop.queue_free)
	add_child(pop)
	pop.popup_centered()


func _open_map_editor() -> void:
	var ed := RtsMapEditor.new()
	ed.closed.connect(func() -> void:
		ed.queue_free()
		setup_root.visible = true
		_back_to_setup())
	setup_root.visible = false
	add_child(ed)


# ================================================================ programmes

func _build_programs() -> void:
	prog_root = UiTheme.panel(Color("1c1f26"), 6)
	prog_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prog_root.offset_top = 46
	prog_root.offset_bottom = -192   # le panneau du bas (minimap, selection) reste visible
	game_root.add_child(prog_root)
	var v := UiTheme.vbox(6)
	prog_root.add_child(v)
	var h := UiTheme.hbox(6)
	v.add_child(h)
	h.add_child(UiTheme.label("Programme :", 15))
	scope_opt = OptionButton.new()
	scope_opt.focus_mode = Control.FOCUS_NONE
	scope_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_opt.tooltip_text = "Priorité : commande à la main > individuel > groupe > famille.\nLe programme global commande toute la civilisation."
	scope_opt.item_selected.connect(_on_scope)
	h.add_child(scope_opt)
	h.add_child(UiTheme.button("Appliquer", _apply_program, UiTheme.GOOD))
	h.add_child(UiTheme.button("Bibliothèque…", _open_library, UiTheme.PANEL_LIGHT))
	h.add_child(UiTheme.button("Fermer", _toggle_programs, UiTheme.BAD.darkened(0.3)))
	var dh := UiTheme.hbox(6)
	v.add_child(dh)
	dbg_pause = UiTheme.button("Pause des programmes", _dbg_toggle, UiTheme.WARN.darkened(0.4))
	dbg_pause.tooltip_text = "Arrête tous tes programmes (le jeu continue)"
	dh.add_child(dbg_pause)
	var bs := UiTheme.button("Pas à pas", _dbg_step, UiTheme.PANEL_LIGHT)
	bs.tooltip_text = "Exécute un seul bloc"
	dh.add_child(bs)
	dbg_label = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	dbg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dbg_label.clip_text = true
	dh.add_child(dbg_label)
	var bph := UiTheme.label("Clic droit sur un bloc : point d'arrêt", 12, UiTheme.TEXT_DIM)
	dh.add_child(bph)
	# editeur (le plus de place possible) | variables + console a droite
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(split)
	editor = BlockEditor.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(editor)
	editor.set_mode("rts")
	var side := UiTheme.vbox(6)
	side.custom_minimum_size.x = 300
	split.add_child(side)
	var ip := UiTheme.panel(Color("101216"), 6)
	ip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(ip)
	inspect = RichTextLabel.new()
	inspect.bbcode_enabled = true
	inspect.add_theme_font_size_override("normal_font_size", 13)
	ip.add_child(inspect)
	var ch := UiTheme.hbox(6)
	side.add_child(ch)
	ch.add_child(UiTheme.label("Console", 14, UiTheme.WARN))
	con_filter = _opt(["Tout", "Avertissements et erreurs", "Erreurs", "Sélection seulement"])
	con_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	con_filter.item_selected.connect(func(_i: int) -> void: _con_sig = "")
	ch.add_child(con_filter)
	var cp := UiTheme.panel(Color("101216"), 6)
	cp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cp.size_flags_stretch_ratio = 1.6
	side.add_child(cp)
	console = RichTextLabel.new()
	console.bbcode_enabled = true
	console.scroll_following = true
	console.add_theme_font_size_override("normal_font_size", 13)
	cp.add_child(console)
	prog_root.visible = false
	_build_library()


func _toggle_programs() -> void:
	if not _on():
		return
	if prog_root.visible:
		_apply_program()
		prog_root.visible = false
		editor.set_highlight([])
		return
	prog_root.visible = true
	_fill_scopes(-1)
	_update_debug()


func _open_program_for_sel() -> void:
	var mine := _my_sel()
	if mine.is_empty():
		return
	if not prog_root.visible:
		prog_root.visible = true
	var r := view.row(int(mine[0]))
	var fam := RtsData.family_of(str(r[1]))
	# une seule unite / un seul batiment choisi : son programme individuel ; plusieurs : leur famille
	var want: Array = ["ent", str(mine[0])] if mine.size() == 1 else ["family", fam]
	_fill_scopes(-1)
	for i in _scopes.size():
		if _scopes[i][0] == want[0] and _scopes[i][1] == want[1]:
			_select_scope(i)
			return


func _fill_scopes(keep: int) -> void:
	var cur: Array = _scopes[_scope_i] if _scope_i < _scopes.size() else ["global", ""]
	_scopes = [["global", "", "Global : toute ma civilisation"]]
	var fams := RtsData.families()
	for f in fams:
		_scopes.append(["family", f, "Famille : %s" % str(fams[f])])
	var groups: Dictionary = _vd.get("me", {}).get("groups", {})
	for g in groups:
		_scopes.append(["group", g, "Groupe : %s (%d)" % [g, (groups[g] as Array).size()]])
	# programmes individuels deja crees (pour les retrouver) + l'unite selectionnee
	var ent_ids: Array = []
	for k in _g_ent_prog_ids():
		if not _g_prog("ent", str(k)).is_empty():
			ent_ids.append(str(k))
	var mine := _my_sel()
	if mine.size() == 1 and not ent_ids.has(str(mine[0])):
		ent_ids.append(str(mine[0]))
	for k in ent_ids:
		var r := view.row(int(k))
		var nm := RtsData.label(str(r[1])) if not r.is_empty() else "unité"
		_scopes.append(["ent", k, "Individuel : %s n°%s" % [nm, k]])
	scope_opt.clear()
	var found := 0
	for i in _scopes.size():
		var s: Array = _scopes[i]
		var has := not _g_prog(str(s[0]), str(s[1])).is_empty()
		scope_opt.add_item(str(s[2]) + ("   (programmé)" if has else ""))
		if s[0] == cur[0] and s[1] == cur[1]:
			found = i
	_scope_i = found if keep < 0 else keep
	scope_opt.select(_scope_i)
	_load_scope()


func _on_scope(i: int) -> void:
	_apply_program()
	_select_scope(i)


func _select_scope(i: int) -> void:
	_scope_i = i
	scope_opt.select(i)
	_load_scope()


## Contextes d'un programme : quels blocs ont un sens pour lui.
func _scope_ctx(s: Array) -> Array:
	match str(s[0]):
		"global":
			return ["global"]
		"group":
			return ["unit", "gatherer", "worker", "building"]
		"family":
			if str(s[1]) == "batiments":
				return ["building"]
			var types: Array = []
			for ut in RtsData.units():
				if str(RtsData.unit(ut).get("family", "")) == str(s[1]):
					types.append(ut)
			return _ctx_of_types(types)
		"ent":
			var r := view.row(int(str(s[1])))
			if r.is_empty():
				return []
			if RtsData.kind_of(str(r[1])) == "building":
				return ["building"]
			return _ctx_of_types([str(r[1])])
	return []


func _ctx_of_types(types: Array) -> Array:
	var out: Array = ["unit"]
	for t in types:
		if int(RtsData.unit(t).get("carry", 0)) > 0 and not out.has("gatherer"):
			out.append("gatherer")
		if float(RtsData.unit(t).get("build", 0)) > 0 and not out.has("worker"):
			out.append("worker")
	return out


func _load_scope() -> void:
	var s: Array = _scopes[_scope_i]
	editor.set_scope_ctx(_scope_ctx(s))
	editor.group_names = (_vd.get("me", {}).get("groups", {}) as Dictionary).keys()
	# variables / listes communes declarees dans les autres programmes
	var sv: Array = []
	var sl: Array = []
	for other in _g_all_progs(str(s[0]), str(s[1])):
		var sp := BlockDefs.shared_split(other)
		for n in sp[0]:
			if not sv.has(n):
				sv.append(n)
		for n in sp[1]:
			if not sl.has(n):
				sl.append(n)
	editor.shared_vars = sv
	editor.shared_lists = sl
	var prog := _g_prog(str(s[0]), str(s[1]))
	editor.set_program(prog.duplicate(true) if not prog.is_empty() else BlockDefs.sanitize([]))
	_con_sig = ""


func _apply_program() -> void:
	if not _on() or observer or _scopes.is_empty() or _scope_i >= _scopes.size():
		return
	var s: Array = _scopes[_scope_i]
	var before := JSON.stringify(_g_prog(str(s[0]), str(s[1])))
	var now := BlockDefs.sanitize(editor.program)
	if JSON.stringify(now) == before:
		return
	var nb := 0
	for st in now:
		if st is Dictionary and st.get("t", "") == "stack":
			nb += BlockDefs.count_blocks(st.get("c", []))
	if before == "[]" and nb == 0:
		return
	_g_set_prog(str(s[0]), str(s[1]), now)
	_toast("Programme appliqué : %s" % str(s[2]), 2.0)


func _dbg_toggle() -> void:
	if observer:
		return
	var paused := bool(_g_debug().get("paused", false))
	if remote:
		Net.rts_debug("resume" if paused else "pause", "")
		_vd.get("me", {}).get("debug", {})["paused"] = not paused
		return
	var dbg: Dictionary = sim.pl(pid)["debug"]
	dbg["paused"] = not paused
	dbg["key"] = ""
	dbg["step"] = 0


func _ctx_key() -> String:
	var s: Array = _scopes[_scope_i] if _scope_i < _scopes.size() else ["global", ""]
	if s[0] == "global":
		return "g"
	if s[0] == "ent":
		return "e%s" % str(s[1])
	if sel.size() == 1:
		return "e%d" % int(sel[0])
	return ""


func _dbg_step() -> void:
	if observer:
		return
	var ck := _ctx_key()
	var key := "g%d" % pid if ck == "g" else ck
	if remote:
		Net.rts_debug("step", key)
		return
	var dbg: Dictionary = sim.pl(pid)["debug"]
	dbg["paused"] = true
	dbg["step"] = int(dbg.get("step", 0)) + 1
	dbg["key"] = key


## Variables, blocs en cours, console.
func _update_debug() -> void:
	var dbg := _g_debug()
	dbg_pause.text = "Reprendre les programmes" if dbg.get("paused", false) else "Pause des programmes"
	dbg_label.text = "❚❚ Programmes en pause" if dbg.get("paused", false) else "▶ Programmes en marche"
	var s: Array = _scopes[_scope_i] if _scope_i < _scopes.size() else ["global", ""]
	var inf := {}
	var who := ""
	if remote:
		inf = _R().get("ctx", {})
		var ck := _ctx_key()
		who = "programme global" if ck == "g" else ("n°%s" % ck.substr(1) if ck != "" else "")
	elif s[0] == "global":
		inf = sim.vm.global_info(pid)
		who = "programme global"
	elif sel.size() == 1:
		var e: RtsSim.Ent = sim.ents.get(int(sel[0]))
		if e != null and e.owner == pid:
			inf = sim.vm.ctx_info(e)
			who = "%s n°%d" % [RtsData.label(e.type), e.id]
	elif s[0] == "ent":
		var e: RtsSim.Ent = sim.ents.get(int(str(s[1])))
		if e != null:
			inf = sim.vm.ctx_info(e)
			who = "%s n°%d" % [RtsData.label(e.type), e.id]
	editor.set_highlight(inf.get("cur", []))
	var txt := "[b]Variables[/b] [color=#9aa3b2](%s)[/color]\n" % (who if who != "" else "choisis une unité sur la carte")
	var vars: Dictionary = inf.get("vars", {})
	for k in vars:
		txt += "%s = [color=#ffd166]%s[/color]\n" % [k, RtsSim.fmt(vars[k])]
	var lists: Dictionary = inf.get("lists", {})
	for k in lists:
		var l: Array = lists[k]
		var items: PackedStringArray = []
		for x in l.slice(0, 12):
			items.append(RtsSim.fmt(x))
		txt += "%s : [color=#8be9a8][%s%s][/color]\n" % [k, ", ".join(items), "…" if l.size() > 12 else ""]
	inspect.text = txt
	# console
	var lg := _log_lines()
	var f := con_filter.selected
	var sig := "%d/%d/%d" % [f, lg.back()[0] if not lg.is_empty() else 0, int(sel[0]) if sel.size() == 1 else 0]
	if sig == _con_sig:
		return
	_con_sig = sig
	var lines: PackedStringArray = []
	for l in lg:
		var lvl := str(l[1])
		if f == 1 and lvl != "warn" and lvl != "error":
			continue
		if f == 2 and lvl != "error":
			continue
		if f == 3 and (sel.size() != 1 or int(l[3]) != int(sel[0])):
			continue
		lines.append("[color=#9aa3b2]%s[/color] [color=#%s]%s[/color]" % [UiTheme.fmt_time(float(l[4])),
			LVL_COL.get(lvl, "ffffff"), str(l[2])])
	console.text = "\n".join(lines)


# ---------------------------------------------------------------- bibliotheque de programmes

func _build_library() -> void:
	lib_pop = PopupPanel.new()
	add_child(lib_pop)
	var v := UiTheme.vbox(6)
	lib_pop.add_child(v)
	v.add_child(UiTheme.label("Bibliothèque de programmes", 16, UiTheme.WARN))
	lib_list = ItemList.new()
	lib_list.custom_minimum_size = Vector2(380, 220)
	v.add_child(lib_list)
	var h := UiTheme.hbox(6)
	v.add_child(h)
	lib_name = LineEdit.new()
	lib_name.placeholder_text = "nom du programme"
	lib_name.max_length = 40
	lib_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(lib_name)
	h.add_child(UiTheme.button("Enregistrer", _lib_save, UiTheme.GOOD))
	var h2 := UiTheme.hbox(6)
	v.add_child(h2)
	h2.add_child(UiTheme.button("Charger", _lib_load, UiTheme.ACCENT))
	h2.add_child(UiTheme.button("Dupliquer", _lib_dup, UiTheme.PANEL_LIGHT))
	h2.add_child(UiTheme.button("Supprimer", _lib_del, UiTheme.BAD.darkened(0.3)))
	var h3 := UiTheme.hbox(6)
	v.add_child(h3)
	h3.add_child(UiTheme.button("Copier (exporter)", func() -> void:
		DisplayServer.clipboard_set(JSON.stringify(BlockDefs.sanitize(editor.program)))
		_toast("Programme copié : colle-le où tu veux pour le partager."), UiTheme.PANEL_LIGHT))
	h3.add_child(UiTheme.button("Coller (importer)", func() -> void:
		var d = JSON.parse_string(DisplayServer.clipboard_get())
		if not (d is Array):
			_toast("Le presse-papiers ne contient pas de programme.")
			return
		editor.set_program(BlockDefs.sanitize(d))
		lib_pop.hide()
		_toast("Programme importé. Clique sur « Appliquer »."), UiTheme.PANEL_LIGHT))
	h3.add_child(UiTheme.button("Fermer", func() -> void: lib_pop.hide(), UiTheme.PANEL_LIGHT))
	lib_list.item_selected.connect(func(i: int) -> void: lib_name.text = lib_list.get_item_text(i))


func _lib_files() -> Array:
	var out: Array = []
	var d := DirAccess.open(PROG_DIR)
	if d != null:
		for f in d.get_files():
			if f.ends_with(".json"):
				out.append(f.get_basename())
	out.sort()
	return out


func _open_library() -> void:
	lib_list.clear()
	for f in _lib_files():
		lib_list.add_item(str(f))
	lib_pop.popup_centered()


func _lib_path(name: String) -> String:
	return "%s/%s.json" % [PROG_DIR, name.strip_edges().validate_filename()]


func _lib_save() -> void:
	var nm := lib_name.text.strip_edges()
	if nm == "":
		_toast("Donne un nom au programme.")
		return
	DirAccess.make_dir_recursive_absolute(PROG_DIR)
	var f := FileAccess.open(_lib_path(nm), FileAccess.WRITE)
	if f == null:
		_toast("Impossible d'enregistrer.")
		return
	f.store_string(JSON.stringify(BlockDefs.sanitize(editor.program)))
	f.close()
	_open_library()
	_toast("Programme « %s » enregistré." % nm)


func _lib_read(nm: String) -> Array:
	var f := FileAccess.open(_lib_path(nm), FileAccess.READ)
	if f == null:
		return []
	var d = JSON.parse_string(f.get_as_text())
	return BlockDefs.sanitize(d) if d is Array else []


func _lib_load() -> void:
	var s := lib_list.get_selected_items()
	if s.is_empty():
		return
	editor.set_program(_lib_read(lib_list.get_item_text(s[0])))
	lib_pop.hide()
	_toast("Programme chargé. Clique sur « Appliquer » pour l'utiliser.")


func _lib_dup() -> void:
	var s := lib_list.get_selected_items()
	if s.is_empty():
		return
	var nm := lib_list.get_item_text(s[0])
	var prog := _lib_read(nm)
	var nn := nm + " (copie)"
	var f := FileAccess.open(_lib_path(nn), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prog))
		f.close()
	_open_library()


func _lib_del() -> void:
	var s := lib_list.get_selected_items()
	if s.is_empty():
		return
	DirAccess.remove_absolute(_lib_path(lib_list.get_item_text(s[0])))
	_open_library()
