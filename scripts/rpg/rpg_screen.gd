class_name RpgScreen
extends Control
## Ecran du mode Jeu de role : choix / creation du Gloupon, puis interface de jeu (barres, sac,
## equipement, marchands, quetes, programmes, mini-carte, console).
## Solo : le monde tourne ici (RpgWorld) et se sauvegarde dans user://rpg/solo.
## En ligne : le monde tourne sur le serveur (Net) ; on n'envoie que des commandes.

signal quit_requested

const COLORS := ["#4fc3f7", "#81c784", "#ffb74d", "#e57373", "#ba68c8", "#fff176", "#f06292", "#a1887f"]
const NEAR_NPC := 110.0
const Routes := preload("res://scripts/rpg/monde_routes.gd")
const RpgCooldown := preload("res://scripts/rpg/rpg_cooldown.gd")

var remote := false
var watch := false                  # professeur : ecran d'un eleve regarde (lecture seule, sans son)
var kind := "classe"                # en ligne : "classe" (monde de la classe) ou "main" (monde principal)
var account := "solo"
var _prog_cache: Array = []
var progs_dlg: AcceptDialog          # programmes sauvegardes du compte
var progs_box: VBoxContainer
var _progs_name: LineEdit
var _progs_sig := ""
var _joined := false
var world: RpgWorld = null
var store: RpgStore = null
var solo_save_dir := "user://rpg/solo"
var map_layout: Dictionary = {}
var bridge_layer: Node2D
var cid := ""
var _vd: Dictionary = {}
var _me: Dictionary = {}
var _acc := 0.0
var _ui_t := 0.0
var _log_since := 0
var _skip_confirm := false
var _music_key := ""                # musique du lieu ou je suis
var _music_at := 0
var _shop_tab := ""                 # onglet ouvert chez le marchand (type d'arme, d'armure...)
var _shop_npc := ""
const GuildeUi := preload("res://scripts/rpg/rpg_guilde_ui.gd")
var _guilde_onglet := "guilde"      # chez le maitre de guilde : guilde, coffre ou membres
var _guilde_ecrit := {}             # ce qu'on y tape (nom, SP), garde quand la fenetre se refait
const MarcheUi := preload("res://scripts/rpg/rpg_marche_ui.gd")
const ParcheminsUi := preload("res://scripts/rpg/rpg_parchemins_ui.gd")
var _marche := {}                   # au marche des joueurs : onglet, recherche, objet choisi ; vide sinon
var _npc := ""                      # PNJ dont la fenetre est ouverte
var _npc_id := 0
var _pending_cmd: Dictionary = {}
var _inv_sig := ""
const SILENCE_MAX := 10.0   # en ligne, sans aucune nouvelle du serveur (il envoie 10 vues par seconde)
var _silence := 0.0
var _mini_dirty := true

var select_root: Control
var _sel_name: LineEdit = null       # ecran de choix : nom du nouveau Gloupon
var _sel_chosen: Array = []          # ecran de choix : couleur choisie ([couleur])
var _sel_swatches: Array = []
var _sel_chars: Array = []
var _m_sel_sig := ""
var _m_ped: Variant = null
var game_root: Control
var view: RpgView
var name_lbl: Label
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var xp_bar: ProgressBar
var hp_lbl: Label
var mp_lbl: Label
var xp_lbl: Label
var gold_lbl: Label
var sp_lbl: Label
var ecart_lbl: Label                  # ma plus haute maitrise est en retard sur mon niveau : moins d'XP, plus de SP
var stat_hud := {}                    # "str" / "int" -> [texte, petit « + »], sous mes barres
var points_lbl: Label
var _annonces: Array = []             # grands messages de quête à montrer, l'un après l'autre
var _annonce: Control
var target_box: PanelContainer
var target_lbl: Label
var job_lbl: Label                  # metier (commerce) sous les barres
var job_btn: Button
var cart_bar: ProgressBar           # vie et chargement de mon transport
var cart_lbl: Label
var top_panel: Control              # portrait et barres (sa hauteur change avec le metier et le transport)
var run_lbl: Label                  # etat du programme, avec ses boutons demarrer / arreter
var run_btn: Button
var halt_btn: Button
var stow_btn: Button                # ranger mon transport dans le sac
var ride_btn: Button                # monter sur mon transport / en descendre
var horse_btn: Button               # monter à cheval / en descendre
var horse_bar: ProgressBar          # vie de mon cheval
var horse_lbl: Label
var target_bar: ProgressBar
var target_states: RichTextLabel   # ceux de ma cible
var my_buffs: HFlowContainer       # mes buffs : une icone chacun, et son temps restant
var my_etats: HFlowContainer       # dessous, les mauvais effets recus (gel, brulure...), en rouge
var target_buffs: HFlowContainer   # ceux du joueur choisi
var target_menu: Control           # joueur choisi : comment ouvrir son menu, et la croix
var console: RichTextLabel
var quick: HBoxContainer
var revive_btn: Button
var prog_btn: Button
var mini: TextureRect
var win_map: PanelContainer        # grande carte (M)
var big_map: TextureRect
var big_dot: Control
var map_frame: Control              # cadre de la grande carte (coupe ce qui depasse quand on zoome)
var _map_zoom := 1.0
const MAP_OPEN_TILES := 940.0       # carte du monde a l'ouverture : cases visibles en hauteur (7 crans de molette)
var _map_center := Vector2.INF      # case au centre a l'ouverture (INF : le joueur a bouge ou zoome la carte)
var _map_drag := false
var _pings: Array = []              # points places sur la carte : {x, y, nom, t}
var _map_town := ""                 # ville affichée en plan ("" : carte du monde)
var _map_town_zoom := 1.0          # zoom où cette ville remplit le cadre
const PlanVille := preload("res://scripts/rpg/plan_ville.gd")
var _map_click := {}                # dernier « y aller » sur la carte : {p (pixels du monde), t}
var _map_press := Vector2(-1, -1)   # où le clic gauche a commencé (un clic sans glisser ouvre une ville)
var map_title: Label
var map_back: Button
var map_side: VBoxContainer         # plan de ville : liste des personnages
var map_leg: Label
var mini_dot: Control
var coords_lbl: Label                 # ma position, sur la mini-carte
var win_char: PanelContainer
var win_quests: PanelContainer
var win_recit: PanelContainer       # ce qu'on me raconte pendant une quête, et les questions
var recit_box: VBoxContainer
var _recit: Array = []              # [quête, texte] à lire
var _npc_mots: Array = []           # [quête, réplique] du PNJ à qui je parle
var _ordre := {}                    # quête -> numéros déjà choisis (énigme à mettre dans l'ordre)
var _chronos: Array = []            # [quête, étiquette] du temps qui reste
var win_npc: PanelContainer
var win_pet: PanelContainer         # le sac de mon familier (clic sur lui)
var pet_grid: GridContainer
var pet_check: CheckBox
var win_prog: Control
var win_skills: PanelContainer
var skills_btn: Button             # bouton "Competences (K)" : marque si une competence peut monter
var win_trade: PanelContainer       # echange avec un autre joueur
var trade_box: VBoxContainer
var _trade_sig := ""
var _trade_gold: LineEdit
var skills_box: VBoxContainer
var _sel_ami := 0                  # joueur choisi : mes buffs et mes soins vont sur lui
var pc_buffs: PopupMenu            # les buffs que je peux donner
var _sel_target := 0               # dernier monstre clique (cible des competences)
var _dragged := false             # un glisser-deposer vient de partir (ne pas utiliser l'objet au relachement)
var sell_confirm: ConfirmationDialog
var throw_confirm: ConfirmationDialog
var split_dlg: ConfirmationDialog
var _split_n: LineEdit
var _split_idx := -1
var _split_fam := false
var _throw_idx := -1
var _sell_idx := -1
var win_alc: PanelContainer         # fenetre d'alchimie (comme dans Silkroad)
var alc_box: VBoxContainer
var _alc_eq := -1                   # case du sac de l'equipement a ameliorer
var _alc_tool := -1                 # case du sac de l'elixir / de la tablette
var break_confirm: ConfirmationDialog
var imbue_confirm: ConfirmationDialog
var _imbue_cmd := {}
var _break_idx := -1
var party_box: VBoxContainer
var ask_box: PanelContainer
var win_debut: PanelContainer       # première partie : va voir le Sage Plouf
var _debut_vu := false
var home_box: PanelContainer        # parchemin de retour lancé : compte à rebours et bouton Annuler
var home_lbl: Label
var home_bar: ProgressBar
var ask_lbl: Label
var ask_kind := ""
var pc_menu: PopupMenu
var pause_lbl: Label
var tracker: VBoxContainer          # quetes en cours, toujours visibles
var _drag_win: Control = null
var _sk_cat := "armes"              # fenetre competences : onglet Armes / Magie
var _sk_tree := ""                  # maitrise affichee
var _drag_off := Vector2.ZERO
var _menu_pc := 0
var _sel_pc := 0                   # joueur dont je regarde la vie et les effets, en haut au centre
var inv_grid: GridContainer
var poche_grid: GridContainer       # sacoche d'alchimie : elements et poudre (cases reservees)
var eq_grid: GridContainer
var stats_box: VBoxContainer
var quests_box: VBoxContainer
var npc_box: VBoxContainer
const WIKI := {"fr": "https://rare-earth-road.fr/wiki.html#/c/programmer", "en": "https://rare-earth-road.fr/en/wiki.html#/c/programmer"}   # le cours et toutes les briques
var editor: BlockEditor
var prog_state: Label
var dbg_box: HBoxContainer
var confirm: ConfirmationDialog


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if watch:
		return   # la suite quand le serveur envoie l'ecran de l'eleve (_process)
	Sfx.music("music_rts")
	if remote:
		Net.rpg_chars.connect(_build_select)
		Net.rpg_joined.connect(_on_joined)
		Net.error_msg.connect(func(m: String) -> void:
			if game_root != null:
				_print(m, "bad")
			else:
				_toast(m))
		Net.rpg_list(kind)
	else:
		store = RpgStore.new(solo_save_dir)
		_build_select(store.chars_of(account))


## Navigateur : on sauvegarde quand l'onglet passe en arriere-plan ou se ferme.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED]:
		if world != null and cid != "":
			world.save_all()


func _exit_tree() -> void:
	if watch:
		Net.rpg_watch_stop()
		return
	if world != null and cid != "":
		_flush_program()
		world.leave(cid)
	if remote and _joined:
		_flush_program()
		Net.rpg_leave()
	Sfx.music("music_menu")


func _toast(m: String) -> void:
	var d := AcceptDialog.new()
	d.dialog_text = m
	add_child(d)
	d.popup_centered()


# ================================================================ choix du personnage

func _build_select(chars: Array) -> void:
	if game_root != null:
		return
	if select_root != null:
		select_root.queue_free()
	select_root = CenterContainer.new()
	select_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(select_root)
	var p := UiTheme.panel(UiTheme.PANEL, 22)
	p.custom_minimum_size = Vector2(760, 0)
	select_root.add_child(p)
	var v := UiTheme.vbox(12)
	p.add_child(v)
	var t := UiTheme.label(Langue.m("ecran.jeu_de_role_choisis_ton_gloupon"), 28, UiTheme.WARN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if remote and bool(Net.rpg.get("has_main", false)):
		var wh := UiTheme.hbox(8)
		v.add_child(wh)
		wh.add_child(UiTheme.label(Langue.m("ecran.monde"), 16))
		for k in [["classe", Langue.m("ecran.monde_de_la_classe")], ["main", Langue.m("ecran.monde_principal_tous_les")]]:
			var kk: String = k[0]
			var b := UiTheme.button(str(k[1]), func() -> void:
				kind = kk
				Net.rpg_list(kind), UiTheme.ACCENT if kind == kk else UiTheme.PANEL_LIGHT)
			wh.add_child(b)
	if chars.is_empty():
		v.add_child(UiTheme.label(Langue.m("ecran.tu_n_as_pas_encore_de_gloupon"), 16, UiTheme.TEXT_DIM))
	for c in chars:
		var row := UiTheme.panel(UiTheme.PANEL_LIGHT, 8)
		v.add_child(row)
		var h := UiTheme.hbox(12)
		row.add_child(h)
		var pic := TextureRect.new()
		pic.texture = load("res://assets/sprites/gloupon_portrait.png")
		pic.custom_minimum_size = Vector2(56, 46)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.modulate = Color(1, 1, 1).lerp(Color.html(str(c.get("couleur", "#ffffff"))), 0.4)
		h.add_child(pic)
		var info := UiTheme.label(Langue.m("ecran.niveau_or", [c["nom"], RpgData.niveau_txt(int(c["niveau"])), int(c["or"])]), 17)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		var cc: Dictionary = c
		h.add_child(UiTheme.button(Langue.m("ecran.jouer"), func() -> void: _start(cc), UiTheme.GOOD.darkened(0.2)))
		h.add_child(UiTheme.button(Langue.m("ecran.supprimer"), func() -> void: _ask_delete(cc), UiTheme.BAD.darkened(0.4)))
	v.add_child(HSeparator.new())
	v.add_child(UiTheme.label(Langue.m("ecran.nouveau_gloupon"), 18, UiTheme.WARN))
	var nh := UiTheme.hbox(10)
	v.add_child(nh)
	nh.add_child(UiTheme.label(Langue.m("ecran.nom"), 16))
	var name_edit := LineEdit.new()
	_sel_name = name_edit
	_sel_chars = chars
	name_edit.max_length = 16
	name_edit.placeholder_text = Langue.m("ecran.gloupy")
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(name_edit)
	var ch := UiTheme.hbox(6)
	v.add_child(ch)
	ch.add_child(UiTheme.label(Langue.m("ecran.couleur"), 16))
	var chosen := [COLORS[0]]
	var swatches: Array = []
	_sel_chosen = chosen
	_sel_swatches = swatches
	for col in COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", UiTheme.box(Color.html(col), 8, 4))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color.html(col).lightened(0.2), 8, 4))
		b.add_theme_stylebox_override("pressed", UiTheme.box(Color.html(col), 8, 4, Color.WHITE))
		b.toggle_mode = true
		b.button_pressed = col == COLORS[0]
		swatches.append(b)
		var cs: String = col
		b.pressed.connect(func() -> void:
			chosen[0] = cs
			for s in swatches:
				s.button_pressed = s == b)
		ch.add_child(b)
	var err := UiTheme.label("", 14, UiTheme.BAD)
	v.add_child(err)
	var bh := UiTheme.hbox(10)
	v.add_child(bh)
	bh.add_child(UiTheme.button(Langue.m("ecran.creer_et_jouer"), func() -> void:
		var nm := name_edit.text.strip_edges()
		if nm.length() < 2:
			err.text = Langue.m("ecran.choisis_un_nom_d_au_moins_2")
			return
		if remote:
			Net.rpg_create(kind, nm, str(chosen[0]))
			return
		var c := RpgWorld.new_character(store.new_id(), account, nm, str(chosen[0]), {})
		store.add_char(c)
		_start(c), UiTheme.GOOD))
	bh.add_child(UiTheme.spacer())
	bh.add_child(UiTheme.button(Langue.m("ecran.retour"), func() -> void: quit_requested.emit(), UiTheme.BAD.darkened(0.3)))


func _ask_delete(c: Dictionary) -> void:
	var d := ConfirmationDialog.new()
	d.title = Langue.m("ecran.supprimer")
	d.dialog_text = Langue.m("ecran.supprimer_niveau_on_ne_pourra", [c["nom"], RpgData.niveau_txt(int(c["niveau"]))])
	d.ok_button_text = Langue.m("ecran.supprimer")
	d.cancel_button_text = Langue.m("ecran.annuler")
	add_child(d)
	d.confirmed.connect(func() -> void:
		if remote:
			Net.rpg_delete(kind, str(c["id"]))
			return
		store.delete_char(account, str(c["id"]))
		_build_select(store.chars_of(account)))
	d.popup_centered()


# ================================================================ lancement

func _start(c: Dictionary) -> void:
	cid = str(c["id"])
	if remote:
		Net.rpg_join(kind, cid)   # suite dans _on_joined
		return
	select_root.queue_free()
	select_root = null
	world = _new_world()
	world.join(c)
	_prog_cache = (c.get("programmes", {}) as Dictionary).get("principal", [])
	_build_game()
	_setup_world_view({"w": world.w, "h": world.h, "tile": world.tile, "sector": world.sector,
		"grandes_routes": (world as Routes).atlas_png, "villes_interieurs": true, "villes_quartiers": true})
	_refresh()
	_load_sectors()


## Le monde solo des Grandes Routes, généré. Ben-TPS le fabrique en avance, sur un autre fil, pendant son écran d'attente.
func _new_world() -> RpgWorld:
	var routes := Routes.new()
	routes.vm = RpgVM.new(routes)
	routes.store = store
	routes.setup()
	return routes


## En ligne : le serveur nous a fait entrer dans le monde.
func _on_joined() -> void:
	var info: Dictionary = Net.rpg["info"]
	cid = str(info["cid"])
	_joined = true
	if select_root != null:
		select_root.queue_free()
		select_root = null
	_prog_cache = info.get("prog", [])
	_build_game()
	_setup_world_view(info)


func _setup_world_view(info: Dictionary) -> void:
	map_layout = {}
	var dimensions := Vector2i(int(info["w"]), int(info["h"]))
	if dimensions == Routes.SIZE * Routes.SCALE:
		map_layout = world.layout if world != null else Routes.map_rules(RpgData.rules(),
			info.get("villes_interieurs", false), info.get("villes_quartiers", false))
	_setup_view(dimensions, info)
	mini.texture = ImageTexture.create_from_image(view.mini_img)
	_mini_dirty = false
	if win_map.visible:
		big_map.texture = mini.texture
		_map_fit()


## Ce qui ne concerne que la vue 2D : image de la carte, biomes, ponts dessinés, bâtiments.
## Ben-TPS remplace cette fonction par sa vue 3D (rpg_screen_3d.gd) : n'appeler la vue 2D qu'ici.
func _setup_view(dimensions: Vector2i, info: Dictionary) -> void:
	if is_instance_valid(bridge_layer):
		bridge_layer.queue_free()
		bridge_layer = null
	var atlas: Image
	var map_biome := Callable()
	if dimensions == Routes.SIZE * Routes.SCALE:
		map_biome = Routes.tile_biome
		var png: PackedByteArray = info.get("grandes_routes", PackedByteArray())
		if not png.is_empty():
			atlas = Image.new()
			if atlas.load_png_from_buffer(png) != OK:
				atlas = null
		bridge_layer = Node2D.new()
		bridge_layer.show_behind_parent = true
		view.add_child(bridge_layer)
		bridge_layer.draw.connect(_draw_bridges.bind(bridge_layer))
		view.draw.connect(bridge_layer.queue_redraw)
	view.setup(dimensions.x, dimensions.y, int(info["tile"]), int(info["sector"]), atlas, map_biome)
	view.buildings = map_layout.get("buildings", {}).values()


func _map_towns() -> Dictionary:
	return map_layout.get("villes", RpgData.section("villes"))


func _send(cmd: Dictionary) -> String:
	if watch:
		return ""
	if remote:
		Net.rpg_cmd(cmd)
		return ""
	if world != null:
		var err := world.command(cid, cmd)
		if err != "":
			_play("ui_error", -8.0)
		return err
	return ""


## Ordre de la souris : si un programme tourne, on demande d'abord (il reprendra apres l'action).
func _order(cmd: Dictionary) -> void:
	if bool(_me.get("prog", false)) and not _skip_confirm and str(_me.get("control", "libre")) == "libre":
		_pending_cmd = cmd
		confirm.popup_centered()
		return
	_send(cmd)


func _process(delta: float) -> void:
	if watch:
		_process_watch()
		return
	if game_root == null:
		return
	if not _map_click.is_empty() and win_map != null and win_map.visible:
		big_dot.queue_redraw()   # l'onde du clic droit, à chaque image
	if remote:
		if Net.rpg.is_empty():
			return
		for sct in Net.rpg["sectors"]:
			view.set_sector(int(sct[0]), int(sct[1]), sct[2])
			_mini_dirty = true
		Net.rpg["sectors"] = []
		if Net.rpg.get("new", false):
			Net.rpg["new"] = false
			_silence = 0.0
			_apply_view(Net.rpg["view"])
		else:
			_silence += minf(delta, 0.25)   # un gel du jeu (chargement, onglet cache) ne compte pas
			if _silence > SILENCE_MAX:
				_silence = 0.0
				Net.server_silent()
		return
	if world == null:
		return
	_acc += delta
	var steps := 0
	while _acc >= RpgWorld.DT and steps < 5:
		world.step()
		_acc -= RpgWorld.DT
		steps += 1
	if steps >= 5:
		_acc = 0.0
	if steps > 0:
		_refresh()   # une vue par pas de simulation : mouvement regulier


## Professeur : l'ecran de l'eleve arrive par Net.rpg_watch.
func _process_watch() -> void:
	var src: Dictionary = Net.rpg_watch
	if src.is_empty() or (src["info"] as Dictionary).is_empty():
		return
	if src.get("fresh", false):
		src["fresh"] = false
		var info: Dictionary = src["info"]
		cid = str(info["cid"])
		_prog_cache = info.get("prog", [])
		_log_since = 0
		if select_root != null:
			select_root.queue_free()
			select_root = null
		if game_root == null:
			_build_game()
		_setup_world_view(info)
		_mini_dirty = true
	if game_root == null:
		return
	for sct in src["sectors"]:
		view.set_sector(int(sct[0]), int(sct[1]), sct[2])
		_mini_dirty = true
	src["sectors"] = []
	if src.get("new", false):
		src["new"] = false
		_apply_view(src["view"])


## Ce que l'eleve voit (envoye au professeur avec la souris) : ecran de choix du Gloupon,
## fenetres ouvertes et leur place, programme en cours d'ecriture.
func mirror_state() -> Dictionary:
	if game_root == null:
		if select_root == null or _sel_name == null:
			return {"scr": "rpg"}
		var cs: Array = []
		for c in _sel_chars:
			cs.append({"nom": c.get("nom", ""), "niveau": c.get("niveau", 1), "or": c.get("or", 0), "couleur": c.get("couleur", "#ffffff")})
		return {"scr": "rpg", "sel": {"c": cs, "n": _sel_name.text, "col": str(_sel_chosen[0]) if not _sel_chosen.is_empty() else "", "k": kind}}
	var wins: Array = []
	var pos := {}
	for pair in _mirror_windows():
		var w: Control = pair[1]
		if w.visible:
			wins.append(pair[0])
			pos[pair[0]] = [roundf(w.position.x), roundf(w.position.y)]
	var st := {"scr": "rpg", "win": wins, "wp": pos, "npc": _npc, "npc_id": _npc_id}
	if win_prog.visible:
		st["ped"] = editor.program.duplicate(true)
		st["pui"] = editor.get_ui_state()
	return st


func apply_mirror_state(st: Dictionary) -> void:
	if game_root == null:
		var sl: Dictionary = st.get("sel", {})
		if sl.is_empty():
			return
		var sig := JSON.stringify([sl.get("c", []), sl.get("k", "")])
		if sig != _m_sel_sig or select_root == null:
			_m_sel_sig = sig
			kind = str(sl.get("k", kind))
			_build_select(sl.get("c", []))
		if _sel_name != null and _sel_name.text != str(sl.get("n", "")):
			_sel_name.text = str(sl.get("n", ""))
		var col := str(sl.get("col", ""))
		for i in _sel_swatches.size():
			(_sel_swatches[i] as Button).button_pressed = i < COLORS.size() and str(COLORS[i]) == col
		return
	var wins: Array = st.get("win", [])
	var wp: Dictionary = st.get("wp", {})
	if wins.has("npc") and str(st.get("npc", "")) != "":
		_npc = str(st["npc"])
		_npc_id = int(st.get("npc_id", 0))
	for pair in _mirror_windows():
		var p: Control = pair[1]
		var on := wins.has(pair[0])
		if p.visible != on:
			match str(pair[0]):
				"map": _toggle_map()
				"prog":
					if on:
						_toggle_prog()
					else:
						p.visible = false
				"char", "quests", "skills": _toggle(p)
				_:
					p.visible = on
					_inv_sig = ""
		if on and wp.has(pair[0]):
			var a: Array = wp[pair[0]]
			p.position = Vector2(float(a[0]), float(a[1]))
	if win_prog.visible and st.has("ped"):
		if st["ped"] != _m_ped:
			_m_ped = st["ped"]
			editor.set_program((st["ped"] as Array).duplicate(true))
		editor.apply_ui_state(st.get("pui", {}))


func _mirror_windows() -> Array:
	var out: Array = []
	for pair in [["char", win_char], ["quests", win_quests], ["skills", win_skills], ["map", win_map], ["prog", win_prog],
			["npc", win_npc], ["trade", win_trade], ["alc", win_alc], ["recit", win_recit], ["fam", win_pet]]:
		if pair[1] != null:
			out.append(pair)
	return out


func _play(name: String, vol: float = 0.0, pitch_var: float = 0.08, gap: float = 0.06) -> void:
	if not watch:
		Sfx.play(name, vol, pitch_var, gap)


func _refresh() -> void:
	if world == null:
		return
	_apply_view(world.view(cid, _log_since))


## Musique du lieu : ville, zone de monstres, sinon la region. Fondu quand on change.
func _update_music() -> void:
	var r := view.row(view.me_id)
	if r.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - _music_at < 500:
		return
	_music_at = now
	var key := music_for(Vector2(float(r[3]), float(r[4])) / float(view.tile), _music_key, map_layout)
	if key != _music_key and not watch:
		_music_key = key
		Sfx.music(key, 2.5)


## Piste pour une position en cases. cur : piste actuelle (on la garde un peu plus loin, pour ne pas hesiter au bord).
static func music_for(t: Vector2, cur := "", layout: Dictionary = {}) -> String:
	var villes: Dictionary = layout.get("villes", RpgData.section("villes"))
	for vid in villes:
		var v: Dictionary = villes[vid]
		var marge := 4.0 if cur == "music_" + str(vid) else 2.0
		if t.distance_to(Vector2(float(v["x"]), float(v["y"]))) <= float(v["rayon"]) + marge:
			return _music_or("music_" + str(vid))
	var best := ""
	var best_d := 1e9
	for z in layout.get("zones", RpgData.rules().get("zones", [])):
		var k := "music_zone_" + str(z["monstre"])
		var d := t.distance_to(Vector2(float(z["x"]), float(z["y"]))) / float(z["rayon"])
		var inside := Geometry2D.is_point_in_polygon(t, z.contour) if z.has("contour") else d <= (1.15 if k == cur else 1.0)
		if inside and d < best_d:
			best_d = d
			best = k
	if best != "":
		return _music_or(best)
	for g in layout.get("regions", RpgData.rules().get("regions", [])):
		if t.x >= float(g["x0"]) and t.x < float(g["x1"]) and t.y >= float(g["y0"]) and t.y < float(g["y1"]):
			return _music_or("music_region_" + str(g["biome"]))
	return "music_rts"


static func _music_or(k: String) -> String:
	return k if ResourceLoader.exists("res://assets/sfx/%s.ogg" % k) else "music_rts"


func _apply_view(v: Dictionary) -> void:
	_vd = v
	if _vd.is_empty():
		return
	_me = _vd["c"]
	view.set_view(_vd)
	_update_music()
	_load_sectors()
	_update_hud()
	for m in _vd.get("log", []):
		_log_since = maxi(_log_since, int(m[0]))
		if str(m[2]) == "event":
			_on_event(m[4])
		else:
			_print(str(m[1]), str(m[2]))
	var fxs: Array = _vd.get("fx", [])
	var sort := fxs.any(func(f: Dictionary) -> bool: return (f.get("skill", {}) as Dictionary).has("sid"))   # il a deja son bruit
	for f in fxs:
		if not view.fx_seen.has(int(f["id"])) or float(view.fx_seen[int(f["id"])]) == view._t:
			var spell: Dictionary = f.get("skill", {})
			if spell.has("sid"):
				_play("skill_" + str(spell["sid"]), -4.0, 0.05, 0.05)
			if f.get("arc", false):   # un coup d'arc : le bruit de la fleche, meme si elle rate
				if not sort:
					_play("arrow", -10.0, 0.12, 0.08)
				if str(f["k"]) != "hurt":
					continue
			match str(f["k"]):
				"hit", "crit": _play("sword", -10.0, 0.15, 0.08)
				"hurt": _play("hit", -10.0, 0.15, 0.08)
				"level": _play("research", -4.0)
				"gold": _play("deposit", -10.0, 0.1, 0.1)
	if win_npc.visible and _npc_id != 0:
		var r := view.row(_npc_id)
		if r.is_empty() or Vector2(float(r[3]), float(r[4])).distance_to(view.me_pos()) > NEAR_NPC * 1.6:
			win_npc.visible = false
	if win_prog.visible:
		_update_prog_state()
	_update_chronos()


func _load_sectors() -> void:
	var changed := false
	var need := view.missing_sectors(view.me_pos(), 2)
	if not view.has_overview() and win_map != null and win_map.visible:
		# carte du monde ouverte : on charge tout le terrain, quelques secteurs a la fois
		var asked: Dictionary = {}
		if watch:
			asked = Net.rpg_watch.get("asked", {})
		elif remote:
			asked = Net.rpg.get("asked", {})
		need.append_array(view.all_missing_sectors(12, asked))
	for q in need:
		if watch:
			Net.rpg_wsector(q.x, q.y)
		elif remote:
			Net.rpg_sector(q.x, q.y)
		elif world != null:
			view.set_sector(q.x, q.y, world.sector_data(q.x, q.y))
			changed = true
	if not view.has_overview() and (changed or _mini_dirty):
		# mise a jour de la texture existante (pas de recreation : evite les a-coups)
		if mini.texture is ImageTexture and (mini.texture as ImageTexture).get_size() == Vector2(view.mini_img.get_size()):
			(mini.texture as ImageTexture).update(view.mini_img)
		else:
			mini.texture = ImageTexture.create_from_image(view.mini_img)
		_mini_dirty = false
		if win_map != null and win_map.visible:
			big_map.texture = mini.texture


# ================================================================ interface de jeu

func _build_game() -> void:
	game_root = Control.new()
	game_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(game_root)
	view = RpgView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_root.add_child(view)
	view.clicked_ground.connect(func(p: Vector2) -> void: _order({"k": "move", "x": p.x, "y": p.y}))
	view.lache.connect(func() -> void: _send({"k": "stop"}))
	view.clicked_ent.connect(_on_click_ent)
	# objet du sac lache sur le monde (pas sur une fenetre) : on le jette par terre
	view.set_drag_forwarding(Callable(),
		func(_p: Vector2, data: Variant) -> bool: return not watch and data is Dictionary and data.has("inv"),
		func(_p: Vector2, data: Variant) -> void: _ask_throw(int(data["inv"])))
	# --- haut gauche : portrait et barres
	var top := UiTheme.panel(Color(UiTheme.PANEL, 0.92), 8)
	top.position = Vector2(8, 8)
	game_root.add_child(top)
	top_panel = top
	var th := UiTheme.hbox(10)
	top.add_child(th)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/sprites/gloupon_portrait.png")
	pic.custom_minimum_size = Vector2(70, 58)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	th.add_child(pic)
	var bars := UiTheme.vbox(3)
	bars.custom_minimum_size.x = 240
	th.add_child(bars)
	party_box = UiTheme.vbox(4)
	party_box.position = Vector2(8, 120)
	game_root.add_child(party_box)
	ask_box = UiTheme.panel(Color(UiTheme.PANEL, 0.95), 10)
	ask_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ask_box.offset_top = 80
	ask_box.offset_left = -200
	ask_box.offset_right = 200
	ask_box.visible = false
	game_root.add_child(ask_box)
	var av := UiTheme.vbox(8)
	ask_box.add_child(av)
	ask_lbl = UiTheme.label("", 15)
	ask_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ask_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	av.add_child(ask_lbl)
	var ah := UiTheme.hbox(10)
	ah.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_child(ah)
	ah.add_child(UiTheme.button(Langue.m("ecran.accepter"), func() -> void:
		_send({"k": ask_kind + "_accept"})
		ask_box.visible = false, UiTheme.GOOD.darkened(0.2)))
	ah.add_child(UiTheme.button(Langue.m("ecran.refuser"), func() -> void:
		_send({"k": ask_kind + "_refuse"})
		ask_box.visible = false, UiTheme.BAD.darkened(0.3)))
	_build_debut()
	home_box = UiTheme.panel(Color(UiTheme.PANEL, 0.95), 8)
	home_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	home_box.offset_left = -170
	home_box.offset_right = 170
	home_box.offset_top = -152
	home_box.offset_bottom = -92
	home_box.grow_vertical = Control.GROW_DIRECTION_BEGIN   # au-dessus de la barre de raccourcis
	home_box.visible = false
	game_root.add_child(home_box)
	var bh := UiTheme.hbox(10)
	home_box.add_child(bh)
	var bv := UiTheme.vbox(4)
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_child(bv)
	home_lbl = UiTheme.label("", 15, UiTheme.WARN)
	bv.add_child(home_lbl)
	home_bar = _bar(UiTheme.ACCENT)
	home_bar.step = 0.0
	bv.add_child(home_bar)
	var stop := UiTheme.button(Langue.m("ecran.annuler"), func() -> void: _send({"k": "retour_stop"}), UiTheme.BAD.darkened(0.3))
	stop.focus_mode = Control.FOCUS_NONE
	bh.add_child(stop)
	pause_lbl = UiTheme.label(Langue.m("ecran.le_professeur_a_mis_le_monde_en"), 26, UiTheme.WARN)
	pause_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pause_lbl.offset_left = -300
	pause_lbl.offset_right = 300
	pause_lbl.offset_top = -100
	pause_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	pause_lbl.add_theme_constant_override("outline_size", 6)
	pause_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_lbl.visible = false
	game_root.add_child(pause_lbl)
	pc_menu = PopupMenu.new()
	pc_menu.add_item(Langue.m("ecran.inviter_dans_mon_groupe"), 0)
	pc_menu.add_item(Langue.m("ecran.proposer_un_duel_amical"), 1)
	pc_menu.add_item(Langue.m("ecran.le_soigner_competence_de_soin"), 2)
	pc_buffs = PopupMenu.new()
	pc_buffs.index_pressed.connect(func(i: int) -> void: _send({"k": "skill", "s": str(pc_buffs.get_item_metadata(i)), "t": _menu_pc}))
	pc_menu.add_submenu_node_item(Langue.m("ecran.lui_donner_un_buff"), pc_buffs, 7)
	pc_menu.add_item(Langue.m("ecran.le_choisir_pour_mes_buffs"), 8)
	pc_menu.add_item(Langue.m("ecran.le_relever_parchemin_de"), 3)
	pc_menu.add_item(Langue.m("ecran.le_suivre"), 4)
	pc_menu.add_item(Langue.m("ecran.echanger_vendre"), 5)
	pc_menu.add_item(Langue.m("ecran.guilde_inviter"), 6)
	pc_menu.id_pressed.connect(_on_pc_menu)
	game_root.add_child(pc_menu)
	name_lbl = UiTheme.label("", 16, UiTheme.WARN)
	bars.add_child(name_lbl)
	var hp := _bar_row(bars, Color("e53935"))
	hp_bar = hp[0]
	hp_lbl = hp[1]
	var mp := _bar_row(bars, Color("1e88e5"))
	mp_bar = mp[0]
	mp_lbl = mp[1]
	var xp := _bar_row(bars, Color("ab47bc"))
	xp_bar = xp[0]
	xp_lbl = xp[1]
	var gh := UiTheme.hbox(12)
	bars.add_child(gh)
	gold_lbl = UiTheme.label("", 14, Color("ffd54f"))
	gh.add_child(gold_lbl)
	sp_lbl = UiTheme.label("", 14, Color("80deea"))
	gh.add_child(sp_lbl)
	ecart_lbl = UiTheme.label("", 13, UiTheme.WARN)
	ecart_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ecart_lbl.custom_minimum_size.x = 240
	ecart_lbl.mouse_filter = Control.MOUSE_FILTER_STOP   # son aide au survol
	ecart_lbl.visible = false
	bars.add_child(ecart_lbl)
	# STR et INT, comme dans Silkroad : un petit « + » à côté de chacun tant qu'il me reste des points
	var sh := UiTheme.hbox(6)
	bars.add_child(sh)
	for k: String in ["str", "int"]:
		var sl := UiTheme.label("", 14)
		sh.add_child(sl)
		var plus := _plus(k)
		sh.add_child(plus)
		stat_hud[k] = [sl, plus]
	points_lbl = UiTheme.label("", 13, UiTheme.WARN)
	sh.add_child(points_lbl)
	var jh := UiTheme.hbox(8)
	jh.visible = false
	bars.add_child(jh)
	job_lbl = UiTheme.label("", 13, Color("ffd54f"))
	jh.add_child(job_lbl)
	job_btn = UiTheme.button(Langue.m("ecran.tenue"), func() -> void:
		_send({"k": "job_suit", "on": not bool(_me.get("tenue", false))}), UiTheme.ACCENT.darkened(0.3))
	job_btn.add_theme_font_size_override("font_size", 12)
	job_btn.focus_mode = Control.FOCUS_NONE
	jh.add_child(job_btn)
	ride_btn = UiTheme.button(Langue.m("ecran.monter"), _toggle_ride, UiTheme.ACCENT.darkened(0.3))
	ride_btn.add_theme_font_size_override("font_size", 12)
	ride_btn.focus_mode = Control.FOCUS_NONE
	ride_btn.tooltip_text = Langue.m("ecran.monter_sur_mon_transport_j")
	ride_btn.visible = false
	var rr := UiTheme.hbox(6)
	bars.add_child(rr)
	rr.add_child(ride_btn)
	stow_btn = UiTheme.button(Langue.m("ecran.ranger"), func() -> void: _send({"k": "cart_dismiss"}), UiTheme.PANEL_LIGHT)
	stow_btn.add_theme_font_size_override("font_size", 12)
	stow_btn.focus_mode = Control.FOCUS_NONE
	stow_btn.tooltip_text = Langue.m("ecran.ranger_mon_transport_vide_dans")
	stow_btn.visible = false
	rr.add_child(stow_btn)
	var cr := _bar_row(bars, Color("8d6e63"))
	cart_bar = cr[0]
	cart_lbl = cr[1]
	cart_bar.get_parent().visible = false
	# --- le cheval : un bouton pour monter / descendre, et sa vie (à cheval, c'est lui qui prend les coups)
	horse_btn = UiTheme.button(Langue.m("ecran.monter_a_cheval"), func() -> void:
		if bool((_me.get("cheval", {}) as Dictionary).get("monte", false)):
			_ask_dismount()
		else:
			_order({"k": "horse_ride", "on": true}), UiTheme.ACCENT.darkened(0.3))
	horse_btn.add_theme_font_size_override("font_size", 12)
	horse_btn.focus_mode = Control.FOCUS_NONE
	horse_btn.tooltip_text = Langue.m("ecran.a_cheval_j_avance_plus_vite_et")
	horse_btn.visible = false
	rr.add_child(horse_btn)
	var hr := _bar_row(bars, Color("c8a165"))
	horse_bar = hr[0]
	horse_lbl = hr[1]
	horse_bar.get_parent().visible = false
	my_buffs = _buffs_box()
	bars.add_child(my_buffs)
	my_etats = _buffs_box()
	bars.add_child(my_etats)
	# --- haut milieu : cible
	target_box = UiTheme.panel(Color(UiTheme.PANEL, 0.9), 6)
	target_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	target_box.offset_top = 8
	target_box.offset_left = -130
	target_box.offset_right = 130
	target_box.visible = false
	game_root.add_child(target_box)
	var tv := UiTheme.vbox(2)
	target_box.add_child(tv)
	target_lbl = UiTheme.label("", 14)
	target_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(target_lbl)
	target_bar = _bar(Color("e53935"))
	tv.add_child(target_bar)
	target_states = _states_label()
	target_states.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(target_states)
	target_buffs = _buffs_box()
	target_buffs.alignment = FlowContainer.ALIGNMENT_CENTER
	tv.add_child(target_buffs)
	target_menu = UiTheme.hbox(6)
	tv.add_child(target_menu)
	var aide := UiTheme.label(Langue.m("ecran.clique_encore_pour_le_menu"), 12, UiTheme.TEXT_DIM)
	aide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_menu.add_child(aide)
	var tx := UiTheme.button("✕", func() -> void:
		_sel_pc = 0
		_update_hud(), UiTheme.PANEL_LIGHT)
	tx.add_theme_font_size_override("font_size", 11)
	tx.focus_mode = Control.FOCUS_NONE
	target_menu.add_child(tx)
	# --- haut droite : mini-carte et boutons
	var tr := UiTheme.vbox(6)
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -268
	tr.offset_right = -8
	tr.offset_top = 8
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # s'agrandit vers la gauche, jamais hors de l'ecran
	tr.custom_minimum_size.x = 260
	game_root.add_child(tr)
	var mp_panel := UiTheme.panel(Color(UiTheme.PANEL, 0.92), 4)
	tr.add_child(mp_panel)
	mini = TextureRect.new()
	mini.custom_minimum_size = Vector2(252, 168)
	mini.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mini.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mini.mouse_filter = Control.MOUSE_FILTER_STOP
	mini.gui_input.connect(_on_mini_input)
	mini.clip_contents = true
	mp_panel.add_child(mini)
	mini_dot = Control.new()
	mini_dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mini_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_dot.draw.connect(_draw_mini)
	mini.add_child(mini_dot)
	var zoom_b := UiTheme.button(Langue.m("ecran.carte"), _toggle_map, Color(0, 0, 0, 0.55))
	zoom_b.add_theme_font_size_override("font_size", 12)
	zoom_b.tooltip_text = Langue.m("ecran.grande_carte_m")
	zoom_b.focus_mode = Control.FOCUS_NONE
	zoom_b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	zoom_b.offset_left = -58
	zoom_b.offset_bottom = 28
	mini.add_child(zoom_b)
	coords_lbl = UiTheme.label("", 13)
	coords_lbl.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.6), 4, 4))
	coords_lbl.tooltip_text = Langue.m("ecran.coordonnees_aide")
	coords_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # un clic ici reste un clic sur la mini-carte
	coords_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	coords_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	mini.add_child(coords_lbl)
	var bgrid := GridContainer.new()
	bgrid.columns = 2
	tr.add_child(bgrid)
	for b in [[Langue.m("ecran.personnage_c"), func() -> void: _toggle(win_char)], [Langue.m("ecran.quetes_j"), func() -> void: _toggle(win_quests)],
			[Langue.m("ecran.competences_k"), func() -> void: _toggle(win_skills)], [Langue.m("ecran.programme_p"), _toggle_prog], [Langue.m("ecran.carte_m"), _toggle_map], [Langue.m("ecran.quitter"), _quit]]:
		var btn := UiTheme.button(str(b[0]), b[1], UiTheme.PANEL_LIGHT if not Langue.est(str(b[0]), "ecran.quitter") else UiTheme.BAD.darkened(0.3))
		btn.add_theme_font_size_override("font_size", 13)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.x = 0
		btn.clip_text = true
		bgrid.add_child(btn)
		if Langue.est(str(b[0]), "ecran.programme_p"):
			prog_btn = btn
		if Langue.est(str(b[0]), "ecran.competences_k"):
			skills_btn = btn
	# demarrer / arreter le programme sans ouvrir l'editeur
	run_lbl = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	run_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr.add_child(run_lbl)
	var rh := UiTheme.hbox(4)
	tr.add_child(rh)
	run_btn = UiTheme.button(Langue.m("ecran.demarrer"), func() -> void:
		if win_prog.visible:
			_flush_program()   # editeur ferme : le programme est deja enregistre
		_send({"k": "prog_run", "on": true}), UiTheme.GOOD.darkened(0.2))
	run_btn.tooltip_text = Langue.m("ecran.demarrer_mon_programme")
	halt_btn = UiTheme.button(Langue.m("ecran.arreter"), func() -> void: _send({"k": "prog_run", "on": false}), UiTheme.BAD.darkened(0.3))
	halt_btn.tooltip_text = Langue.m("ecran.arreter_mon_programme")
	for btn: Button in [run_btn, halt_btn]:
		btn.add_theme_font_size_override("font_size", 13)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		rh.add_child(btn)
	# quetes en cours (suivi permanent)
	var tp := UiTheme.panel(Color(UiTheme.PANEL, 0.8), 6)
	tr.add_child(tp)
	tracker = UiTheme.vbox(4)
	tp.add_child(tracker)
	# --- bas gauche : console
	console = RichTextLabel.new()
	console.bbcode_enabled = true
	console.scroll_following = true
	console.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	console.offset_left = 8
	console.offset_right = 470
	console.offset_top = -170
	console.offset_bottom = -8
	console.add_theme_font_size_override("normal_font_size", 13)
	console.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.45), 8, 6))
	console.mouse_filter = Control.MOUSE_FILTER_PASS
	game_root.add_child(console)
	# --- bas milieu : raccourcis
	var qp := UiTheme.panel(Color(UiTheme.PANEL, 0.92), 6)
	qp.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	qp.offset_top = -78
	qp.offset_bottom = -8
	qp.offset_left = -100
	qp.offset_right = 100
	qp.grow_horizontal = Control.GROW_DIRECTION_BOTH   # s'elargit des deux cotes selon le nombre de boutons
	game_root.add_child(qp)
	quick = UiTheme.hbox(6)
	quick.alignment = BoxContainer.ALIGNMENT_CENTER
	qp.add_child(quick)
	revive_btn = UiTheme.button(Langue.m("ecran.revenir_en_ville"), func() -> void: _send({"k": "respawn"}), UiTheme.GOOD)
	revive_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	revive_btn.offset_left = -110
	revive_btn.offset_right = 110
	revive_btn.offset_top = 40
	revive_btn.offset_bottom = 80
	revive_btn.visible = false
	game_root.add_child(revive_btn)
	_build_windows()
	sell_confirm = ConfirmationDialog.new()
	sell_confirm.title = Langue.m("ecran.vendre")
	sell_confirm.ok_button_text = Langue.m("ecran.oui_vendre")
	sell_confirm.cancel_button_text = Langue.m("ecran.non")
	sell_confirm.confirmed.connect(func() -> void:
		if _sell_idx >= 0 and _send({"k": "sell", "i": _sell_idx, "n": 0}) == "":
			_play("victory", -10.0)
		_sell_idx = -1)
	add_child(sell_confirm)
	throw_confirm = ConfirmationDialog.new()
	throw_confirm.title = Langue.m("ecran.jeter_par_terre")
	throw_confirm.ok_button_text = Langue.m("ecran.oui_jeter")
	throw_confirm.cancel_button_text = Langue.m("ecran.non")
	throw_confirm.confirmed.connect(func() -> void:
		if _throw_idx >= 0 and _send({"k": "throw", "i": _throw_idx}) == "":
			_play("ui_snap", -8.0)
		_throw_idx = -1)
	add_child(throw_confirm)
	split_dlg = ConfirmationDialog.new()
	split_dlg.title = Langue.m("ecran.separer_la_pile")
	split_dlg.ok_button_text = Langue.m("ecran.separer")
	split_dlg.cancel_button_text = Langue.m("ecran.annuler")
	var sv := UiTheme.vbox(6)
	split_dlg.add_child(sv)
	sv.add_child(UiTheme.label(Langue.m("ecran.combien_d_objets_mettre_dans"), 14))
	_split_n = LineEdit.new()
	_split_n.custom_minimum_size.x = 120
	_split_n.text_submitted.connect(func(_t: String) -> void:
		split_dlg.hide()
		_do_split())
	sv.add_child(_split_n)
	split_dlg.confirmed.connect(_do_split)
	add_child(split_dlg)
	break_confirm = ConfirmationDialog.new()
	break_confirm.title = Langue.m("ecran.casser")
	break_confirm.ok_button_text = Langue.m("ecran.oui_casser")
	break_confirm.cancel_button_text = Langue.m("ecran.non")
	break_confirm.confirmed.connect(func() -> void:
		if _break_idx >= 0 and _send({"k": "break", "i": _break_idx}) == "":
			_play("hammer", -8.0)
		_break_idx = -1)
	add_child(break_confirm)
	imbue_confirm = ConfirmationDialog.new()
	imbue_confirm.title = Langue.m("ecran.refaire_le_tirage")
	imbue_confirm.ok_button_text = Langue.m("ecran.oui_retenter")
	imbue_confirm.cancel_button_text = Langue.m("ecran.non")
	imbue_confirm.confirmed.connect(func() -> void:
		# le sac a pu bouger pendant la question : seulement si l'objet et la tablette sont toujours la
		var inv := m_inv()
		var ie := int(_imbue_cmd["i"])
		var ix := int(_imbue_cmd["x"])
		if ie < inv.size() and ix < inv.size() and inv[ie] != null and inv[ix] != null \
				and str(inv[ie]["id"]) == _imbue_cmd["eq"] and str(inv[ix]["id"]) == _imbue_cmd["tab"]:
			_alc_launch("imbue", ie, ix))
	add_child(imbue_confirm)
	confirm = ConfirmationDialog.new()
	confirm.title = Langue.m("ecran.action_manuelle")
	confirm.dialog_text = Langue.m("ecran.ton_programme_est_en_train_de")
	confirm.ok_button_text = Langue.m("ecran.oui_a_la_main")
	confirm.cancel_button_text = Langue.m("ecran.non")
	var never := CheckBox.new()
	never.text = Langue.m("ecran.ne_plus_demander")
	confirm.add_child(never)
	confirm.confirmed.connect(func() -> void:
		_skip_confirm = never.button_pressed
		_send(_pending_cmd))
	add_child(confirm)


const STATE_NAMES := {"gel": ["⟦ecran.gele⟧", "80d8ff"], "etourdi": ["⟦ecran.etourdi⟧", "ffd740"],
	"brulure": ["⟦ecran.brulure⟧", "ff7043"], "choc": ["⟦ecran.choc⟧", "b388ff"], "poison": ["⟦ecran.poison⟧", "9ccc65"],
	"vitesse": ["⟦ecran.ralenti⟧", "4fc3f7"]}
const ETAT_ICONES := {"gel": "eclat_glace", "etourdi": "etincelles", "brulure": "mur_feu", "choc": "eclair", "poison": "venin", "vitesse": "blizzard"}


func _states_label() -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", 12)
	l.add_theme_font_size_override("bold_font_size", 12)
	l.visible = false
	return l


# le dernier dictionnaire d'une ligne de personnage, monstre ou familier : etat -> secondes restantes
static func _fins(r: Array) -> Dictionary:
	for i in range(r.size() - 1, 14, -1):
		if r[i] is Dictionary:
			return r[i]
	return {}


func _buffs_box() -> HFlowContainer:
	var b := HFlowContainer.new()
	b.add_theme_constant_override("h_separation", 4)
	b.add_theme_constant_override("v_separation", 4)
	b.custom_minimum_size.y = 32   # garde sa place : rien ne bouge quand un buff arrive ou finit
	b.visible = false
	return b


## Une icone par buff d'un joueur, son temps restant dessus ; ce qu'il fait et qui l'a donne quand on la survole.
func _show_buffs(box: HFlowContainer, r: Array) -> void:
	var list: Array = r[28] if r.size() > 28 else []
	var sig := str(list.map(func(b: Array) -> Array: return [b[0], b[2]]))
	if str(box.get_meta("sig", "[]")) != sig:
		box.set_meta("sig", sig)
		for n in box.get_children():
			box.remove_child(n)
			n.queue_free()
		for b: Array in list:
			var d := RpgData.skill(str(b[0]))
			var ic := _skill_icon(str(b[0]), 32, true, true, false)
			ic.tooltip_text = Langue.lire("%s\n%s" % [d["label"], d.get("desc", "")] + (("\n" + Langue.m("ecran.donne_par", [b[2]])) if str(b[2]) != "" else ""))
			_reste_label(ic)
			box.add_child(ic)
	for i in list.size():
		var l: Label = box.get_child(i).get_meta("reste")
		l.text = str(int(list[i][1]))
		l.modulate = Color("ff8a65") if int(list[i][1]) <= 5 else Color.WHITE   # bientot fini
	box.visible = not list.is_empty()


## Le temps restant, ecrit en bas d'une icone de buff ou d'effet.
func _reste_label(ic: Control) -> void:
	var l := UiTheme.label("", 12, Color.WHITE)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	ic.add_child(l)
	ic.set_meta("reste", l)   # jamais « le dernier enfant » : Godot y accroche la bulle quand on survole l'icone


## Une icone a cadre rouge par mauvais effet recu, son temps restant dessus ; son nom quand on la survole.
func _show_etats(box: HFlowContainer, r: Array) -> void:
	var fins := _fins(r)
	var list: Array = STATE_NAMES.keys().filter(func(k: String) -> bool: return fins.has(k))
	if box.get_meta("etats", []) != list:
		box.set_meta("etats", list)
		for n in box.get_children():
			box.remove_child(n)
			n.queue_free()
		for k: String in list:
			var ic := _skill_icon(str(ETAT_ICONES[k]), 32, true, false, false)
			for s in ["normal", "hover", "pressed"]:
				ic.add_theme_stylebox_override(s, UiTheme.box(Color("3b0f12"), 6, 2, Color("ff1744")))
			ic.tooltip_text = Langue.lire(str(STATE_NAMES[k][0]))
			_reste_label(ic)
			box.add_child(ic)
	for i in list.size():
		(box.get_child(i).get_meta("reste") as Label).text = str(maxi(0, ceili(float(fins[list[i]]))))
	box.visible = not list.is_empty()


func _show_states(l: RichTextLabel, r: Array) -> void:
	var fins := _fins(r)
	var parts: PackedStringArray = []
	for k in STATE_NAMES:
		if fins.has(k):
			parts.append("[b][color=#%s]%s[/color][/b] %.1f s" % [STATE_NAMES[k][1], STATE_NAMES[k][0], maxf(0.0, float(fins[k]))])
	var txt := "   ".join(parts)
	if l.text != txt:
		l.text = txt
	l.visible = txt != ""


func _bar(col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(0, 14)
	b.show_percentage = false
	b.add_theme_stylebox_override("fill", UiTheme.box(col, 4, 0))
	b.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.5), 4, 0))
	return b


func _bar_row(parent: Control, col: Color) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 16)
	parent.add_child(holder)
	var b := _bar(col)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(b)
	var l := UiTheme.label("", 11)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	holder.add_child(l)
	return [b, l]


func _window(title: String, w_px: float) -> Array:
	var p := UiTheme.panel(Color(UiTheme.PANEL, 0.97), 10)
	p.visible = false
	p.custom_minimum_size.x = w_px
	game_root.add_child(p)
	var v := UiTheme.vbox(8)
	p.add_child(v)
	var h := UiTheme.hbox(8)
	v.add_child(h)
	var t := UiTheme.label(title, 18, UiTheme.WARN)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.mouse_filter = Control.MOUSE_FILTER_STOP
	t.mouse_default_cursor_shape = Control.CURSOR_MOVE
	t.tooltip_text = Langue.m("ecran.glisse_ici_pour_deplacer_la")
	t.gui_input.connect(func(ev: InputEvent) -> void: _drag_input(p, ev))
	h.add_child(t)
	h.add_child(UiTheme.button("✕", func() -> void: p.visible = false, UiTheme.BAD.darkened(0.4)))
	return [p, v, t]


func _build_map_window() -> void:
	var wm := _window(Langue.m("ecran.carte_du_monde"), 920)
	win_map = wm[0]
	map_title = wm[2]
	win_map.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	win_map.position = Vector2(160, 12)
	map_back = UiTheme.button(Langue.m("ecran.carte_du_monde_2"), func() -> void: _map_show_town(""), UiTheme.ACCENT.darkened(0.3))
	map_back.focus_mode = Control.FOCUS_NONE
	map_back.visible = false
	(map_title.get_parent() as HBoxContainer).add_child(map_back)
	(map_title.get_parent() as HBoxContainer).move_child(map_back, 1)
	var body := UiTheme.hbox(8)
	wm[1].add_child(body)
	map_frame = Control.new()
	map_frame.custom_minimum_size = Vector2(900, 600)
	map_frame.clip_contents = true
	map_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	map_frame.gui_input.connect(_map_input)
	map_frame.resized.connect(_map_fit)
	body.add_child(map_frame)
	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(250, 600)
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.visible = false
	body.add_child(side_scroll)
	map_side = UiTheme.vbox(4)
	map_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(map_side)
	big_map = TextureRect.new()
	big_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_map.stretch_mode = TextureRect.STRETCH_SCALE
	big_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_frame.add_child(big_map)
	big_dot = Control.new()
	big_dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big_dot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # les photos des villes, reduites sans grain
	big_dot.draw.connect(_draw_big_map)
	big_map.add_child(big_dot)
	map_leg = UiTheme.label("", 12, UiTheme.TEXT_DIM)
	map_leg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_leg.custom_minimum_size.x = 660
	wm[1].add_child(map_leg)
	_map_show_town("")


## Taille de base de la carte (tout le monde visible dans le cadre), puis zoom et decalage.
func _map_base() -> Vector2:
	if view == null or view.w == 0:
		return map_frame.size
	var frame := map_frame.size if map_frame.size.x > 10.0 else map_frame.custom_minimum_size
	var k := minf(frame.x / float(view.w), frame.y / float(view.h))
	return Vector2(view.w, view.h) * k


func _map_fit() -> void:
	if big_map == null:
		return
	if _map_town != "":
		_map_center_town()
		return
	var base := _map_base()
	if _map_center.is_finite() and view != null and view.w > 0:
		var frame := map_frame.size if map_frame.size.x > 10.0 else map_frame.custom_minimum_size
		_map_zoom = clampf(frame.y / MAP_OPEN_TILES / (base.y / float(view.h)), 1.0, 24.0)
		big_map.position = frame * 0.5 - _map_center * (base.x * _map_zoom / float(view.w))
	big_map.size = base * _map_zoom
	_map_clamp()


## La photo de la ville affichee (null : carte du monde, ou une ville sans photo).
func _map_photo() -> Texture2D:
	return PlanVille.photo(_map_town) if _map_town != "" and map_layout.has("buildings") else null


## La place de cette photo sur la carte agrandie.
func _map_photo_rect() -> Rect2:
	var t: Dictionary = _map_towns().get(_map_town, {})
	return PlanVille.cadre(Vector2(float(t.get("x", 0)) + 0.5, float(t.get("y", 0)) + 0.5), big_map.size / Vector2(view.w, view.h))


## La carte reste dans le cadre (centree si elle est plus petite).
func _map_clamp() -> void:
	var p := big_map.position
	if _map_photo() != null:   # plan de ville : on ne sort pas de la photo
		var r := _map_photo_rect()
		for a in 2:
			p[a] = clampf(p[a], map_frame.size[a] - r.end[a], -r.position[a]) if r.size[a] > map_frame.size[a] \
				else (map_frame.size[a] - r.size[a]) * 0.5 - r.position[a]
		big_map.position = p
		return
	for a in 2:
		if big_map.size[a] <= map_frame.size[a]:
			p[a] = (map_frame.size[a] - big_map.size[a]) * 0.5
		else:
			p[a] = clampf(p[a], map_frame.size[a] - big_map.size[a], 0.0)
	big_map.position = p
	big_dot.queue_redraw()


## Point du monde (pixels) sous la souris.
func _map_world(at: Vector2) -> Vector2:
	var u := (at - big_map.position) / big_map.size
	return Vector2(clampf(u.x, 0.0, 1.0), clampf(u.y, 0.0, 1.0)) * Vector2(view.w * view.tile, view.h * view.tile)


func _map_input(ev: InputEvent) -> void:
	if view == null or view.w == 0:
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_map_drag = mb.pressed
			if mb.pressed:
				_map_press = mb.position
			elif _map_press.distance_to(mb.position) < 6.0:
				_map_left_click(mb.position)
		elif not mb.pressed:
			pass
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var z := clampf(_map_zoom * (1.25 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8),
				1.0 if _map_town == "" else _map_town_zoom, 24.0 if _map_town == "" else _map_town_zoom * 4.0)
			var u := (mb.position - big_map.position) / big_map.size
			_map_zoom = z
			_map_center = Vector2.INF
			big_map.size = _map_base() * z
			big_map.position = mb.position - u * big_map.size
			_map_clamp()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			var p := _map_world(mb.position)
			_order({"k": "move", "x": p.x, "y": p.y})
			_map_click = {"p": p, "t": Time.get_ticks_msec() / 1000.0}
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			var p := _map_world(mb.position)
			_order({"k": "ping", "x": p.x, "y": p.y})
		map_frame.accept_event()
	elif ev is InputEventMouseMotion and _map_drag:
		_map_center = Vector2.INF
		big_map.position += (ev as InputEventMouseMotion).relative
		_map_clamp()
		map_frame.accept_event()


func _toggle_map() -> void:
	if win_map == null:
		return
	win_map.visible = not win_map.visible
	if win_map.visible:
		big_map.texture = mini.texture
		_map_town = ""
		_map_show_town(_town_here())   # en ville : le plan de la ville, sinon la carte du monde
		big_dot.queue_redraw()


## La ville où je suis ("" dehors).
func _town_here() -> String:
	if view == null or view.w == 0:
		return ""
	var me := view.me_pos() / float(view.tile)
	for tid in _map_towns():
		var t: Dictionary = _map_towns()[tid]
		if me.distance_to(Vector2(float(t["x"]), float(t["y"]))) <= float(t.get("rayon", 10)) + 2.0:
			return str(tid)
	return ""


func _map_npcs() -> Dictionary:
	var all: Dictionary = map_layout.get("pnj", RpgData.section("pnj"))
	var out := {}
	for nid in all:
		if not RpgQuetes.cache(nid) and not _npc_outside(all[nid]):   # le repaire des voleurs n'est sur aucune carte
			out[nid] = all[nid]
	return out


## PNJ des quêtes installé loin des villes : sur la carte du monde, pas sur le plan de la ville.
func _npc_outside(n: Dictionary) -> bool:
	var t: Dictionary = _map_towns().get(str(n.get("ville", "")), {})
	return n.has("carte") and Vector2(float(n.get("dx", 0)), float(n.get("dy", 0))).length() > float(t.get("rayon", 10))


## Un point et son nom, sur la carte du monde.
func _map_mark(font: Font, p: Vector2, txt: String, col: Color, r: float) -> void:
	big_dot.draw_circle(p, r + 1.5, Color.BLACK)
	big_dot.draw_circle(p, r, col)
	if txt == "":
		return
	txt = Langue.lire(txt)
	var large := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	big_dot.draw_string_outline(font, p + Vector2(-large / 2.0, -r - 5.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color.BLACK)
	big_dot.draw_string(font, p + Vector2(-large / 2.0, -r - 5.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


## Où aller pour mes quêtes, et qui en propose loin des villes.
func _draw_quest_marks(font: Font, cell: Vector2) -> void:
	var all: Dictionary = map_layout.get("pnj", RpgData.section("pnj"))
	for nid in ([] if _map_town != "" else all.keys()):
		var n: Dictionary = all[nid]
		if RpgQuetes.cache(nid) or not _npc_outside(n):
			continue
		var propose: bool = (_me.get("dispo", []) as Array).any(func(q: Variant) -> bool: return str(RpgData.quest(str(q)).get("pnj", "")) == nid)
		var nom := ("! " if propose else "") + str(n.get("label", nid)) if propose or _map_zoom >= 1.75 else ""
		_map_mark(font, (_npc_cell(n) + Vector2(0.5, 0.5)) * cell, nom, Color("ffd740") if propose else Color("e0e0e0"), 5.0 if propose else 3.0)
	var suivi: Dictionary = _me.get("suivi", {})
	for q in suivi:
		if suivi[q].has("x"):
			var p := Vector2(float(suivi[q]["x"]), float(suivi[q]["y"])) / float(view.tile) * cell
			big_dot.draw_arc(p, 11.0, 0.0, TAU, 28, Color("69f0ae"), 2.5, true)
			_map_mark(font, p, "? " + RpgData.label(q), Color("69f0ae"), 4.0)


## Case (en cases de la carte) d'un personnage d'une ville.
func _npc_cell(n: Dictionary) -> Vector2:
	var t: Dictionary = _map_towns().get(str(n.get("ville", "")), {})
	return Vector2(float(t.get("x", 0)) + float(n.get("dx", 0)), float(t.get("y", 0)) + float(n.get("dy", 0)))


## Ce que fait un personnage, en un mot (pour la couleur de son point et la liste).
static func npc_kind(n: Dictionary) -> Array:
	var role := str(n.get("role", "")).to_lower()
	for row in [["arme", Langue.m("ecran.armes"), "ef5350"], ["armure", Langue.m("ecran.armures"), "64b5f6"], ["potion", Langue.m("ecran.potions"), "66bb6a"],
			["bijou", Langue.m("ecran.bijoux"), "ce93d8"], ["quête", Langue.m("ecran.quetes"), "ffd54f"], ["forgeron", Langue.m("ecran.reparations"), "ff8a65"],
			["coffre", Langue.m("ecran.coffre"), "a1887f"], ["maître d'armes", Langue.m("ecran.competences"), "4dd0e1"], ["alchimiste", Langue.m("ecran.alchimie"), "26a69a"],
			["téléport", Langue.m("ecran.teleporteur"), "f06292"], ["métier", Langue.m("ecran.metiers"), "ffb74d"], ["comptoir", Langue.m("ecran.marchandises"), "ffd740"],
			["transport", Langue.m("ecran.transports_et_chevaux"), "bcaaa4"], ["guilde", Langue.m("ecran.guilde"), "9575cd"], ["marché", Langue.m("ecran.marche"), "ffca28"], ["passeur", Langue.m("ecran.voleurs"), "e57373"], ["receleur", Langue.m("ecran.receleur"), "9e9e9e"]]:
		if role.contains(str(row[0])):
			return [row[1], Color(str(row[2]))]
	return [str(n.get("role_nom", "")), Color("e0e0e0")]


## Plan d'une ville (tid) ou carte du monde ("").
func _map_show_town(tid: String) -> void:
	_map_center = Vector2.INF
	if tid == "" and view != null and view.w > 0:   # carte du monde : autour de moi, ou de la ville dont je quitte le plan
		var from: Dictionary = _map_towns().get(_map_town, {})
		_map_center = view.me_pos() / float(view.tile) if from.is_empty() else Vector2(float(from["x"]) + 0.5, float(from["y"]) + 0.5)
	_map_town = tid
	var t: Dictionary = _map_towns().get(tid, {})
	map_back.visible = tid != ""
	map_title.text = (Langue.m("ecran.plan_de", [str(t.get("label", tid))])) if tid != "" else Langue.m("ecran.carte_du_monde")
	(map_side.get_parent() as Control).visible = tid != ""
	map_leg.text = (Langue.m("ecran.clic_sur_un_personnage_sur_le")) if tid != "" \
		else (Langue.m("ecran.clic_sur_une_ville_son_plan"))
	for ch in map_side.get_children():
		ch.queue_free()
	# plan de ville : la fenêtre prend tout l'écran (moins la liste des personnages) ; carte du monde : taille normale
	var screen := game_root.size if game_root != null and game_root.size.x > 100.0 else Vector2(1600, 900)
	if tid != "":
		map_frame.custom_minimum_size = Vector2(maxf(600.0, screen.x - 330.0), maxf(400.0, screen.y - 150.0))
		(map_side.get_parent() as Control).custom_minimum_size.y = map_frame.custom_minimum_size.y
		win_map.position = Vector2(12, 12)
		big_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		map_frame.custom_minimum_size = Vector2(900, 600)
		win_map.position = Vector2(160, 12)
		big_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	win_map.reset_size()
	_map_zoom = 1.0
	_map_fit()
	if tid == "":
		return
	map_side.add_child(UiTheme.label(Langue.m("ecran.les_personnages"), 15, UiTheme.WARN))
	var npcs := _map_npcs()
	var ids: Array = []
	for nid in npcs:
		if str(npcs[nid].get("ville", "")) == tid:
			ids.append(nid)
	ids.sort_custom(func(a: String, b: String) -> bool: return Langue.lire(str(npc_kind(npcs[a])[0])) < Langue.lire(str(npc_kind(npcs[b])[0])))
	for nid in ids:
		var n: Dictionary = npcs[nid]
		var k := npc_kind(n)
		var b := UiTheme.button("%s\n%s" % [str(n.get("label", nid)), str(k[0])], _map_talk.bind(str(nid)), Color(k[1] as Color, 0.35))
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = Langue.m("ecran.clic_aller_lui_parler", [str(n.get("label", nid)), str(n.get("role_nom", ""))])
		b.add_theme_font_size_override("font_size", 12)
		map_side.add_child(b)


## Plan de ville : la ville remplit le cadre.
func _map_center_town() -> void:
	var t: Dictionary = _map_towns().get(_map_town, {})
	if view == null or view.w == 0 or t.is_empty():
		return
	var frame := map_frame.size if map_frame.size.x > 10.0 else map_frame.custom_minimum_size
	var r := float(t.get("rayon", 10)) + 3.0
	var center := Vector2(float(t["x"]) + 0.5, float(t["y"]) + 0.5)
	var base := _map_base()
	_map_zoom = maxf(1.0, minf(frame.x, frame.y) / (2.0 * r) / (base.x / float(view.w)))
	_map_town_zoom = _map_zoom
	big_map.size = base * _map_zoom
	big_map.position = frame * 0.5 - center * (big_map.size.x / float(view.w))
	_map_clamp()


func _map_talk(nid: String) -> void:
	_order({"k": "talk", "npc": nid})
	_play("ui_snap", -10.0)


## Clic gauche sans glisser : sur la carte du monde, une ville ouvre son plan ; sur un plan, un personnage.
func _map_left_click(at: Vector2) -> void:
	var cell := big_map.size / Vector2(view.w, view.h)
	var local := at - big_map.position
	if _map_town == "":
		for tid in _map_towns():
			var t: Dictionary = _map_towns()[tid]
			var p := Vector2(float(t["x"]) + 0.5, float(t["y"]) + 0.5) * cell
			if local.distance_to(p) <= maxf(14.0, float(t.get("rayon", 10)) * cell.x * 0.6):
				_map_show_town(str(tid))
				return
		return
	var npcs := _map_npcs()
	var best := ""
	var best_d := 16.0
	for nid in npcs:
		if str(npcs[nid].get("ville", "")) != _map_town:
			continue
		var d := local.distance_to((_npc_cell(npcs[nid]) + Vector2(0.5, 0.5)) * cell)
		if d < best_d:
			best_d = d
			best = str(nid)
	var sous := PlanVille.sous(local)   # l'etiquette marche aussi bien que le point
	if best == "" and sous >= 0 and sous < _plan_rows.size():
		best = str(_plan_rows[sous][4])
	if best != "":
		_map_talk(best)


func _draw_big_map() -> void:
	if view == null or view.w == 0:
		return
	var font := ThemeDB.fallback_font
	var cell := big_map.size / Vector2(view.w, view.h)   # pixels d'ecran par case
	var lvl := int(_me.get("niveau", 1))
	var seen := {}
	if _map_town != "":
		_draw_town_plan(font, cell)
	for z in ([] if _map_town != "" else map_layout.get("zones", RpgData.rules().get("zones", []))):
		var md := RpgData.monster(str(z["monstre"]))
		var c := Vector2(float(z["x"]) + 0.5, float(z["y"]) + 0.5) * cell
		var r := float(z.get("rayon_cercle", z["rayon"])) * minf(cell.x, cell.y)
		var ml := int(md.get("niveau", 1))
		var col := Color("66bb6a") if ml < lvl - 3 else (Color("ffd54f") if ml <= lvl + 3 else Color("ef5350"))
		if z.has("contour"):
			var points := PackedVector2Array()
			for vertex: Vector2 in z.contour:
				points.append((vertex + Vector2(0.5, 0.5)) * cell)
			big_dot.draw_colored_polygon(points, Color(col, 0.035))
			points.append(points[0])
			big_dot.draw_polyline(points, Color(col, 0.25), 1.0, true)
		big_dot.draw_circle(c, r, Color(col, 0.16))
		big_dot.draw_arc(c, r, 0.0, TAU, 40, Color(col, 0.8), 1.5)
		var key := str(z["monstre"])
		if seen.has(key) and not z.has("sortie") and not (z.has("contour") and _map_zoom >= 1.75):
			continue
		seen[key] = true
		var txt := "%s%s (%d)" % ["★ " if md.get("unique", false) else "", str(md.get("label", key)), ml]
		if z.has("donjon"):
			var title := Langue.lire(str(z["donjon"]))
			var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var start := c - Vector2(width * 0.5, 12)
			big_dot.draw_string_outline(font, start, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color.BLACK)
			big_dot.draw_string(font, start, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("9eeaff"))
		txt = Langue.lire(txt)   # texte dessiné : Godot ne le traduit pas
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		c.x = clampf(c.x, w * 0.5 + 2, big_map.size.x - w * 0.5 - 2)
		big_dot.draw_string_outline(font, c + Vector2(-w / 2.0, 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color.BLACK)
		big_dot.draw_string(font, c + Vector2(-w / 2.0, 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	for tid in ([] if _map_town != "" else _map_towns().keys()):
		var t: Dictionary = _map_towns()[tid]
		var p := Vector2(float(t["x"]) + 0.5, float(t["y"]) + 0.5) * cell
		big_dot.draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color("ffd740"))
		var lab := str(t["label"]) + (Langue.m("ecran.niv_carte", [t["niveaux"]]) if t.has("niveaux") else "")
		lab = Langue.lire(lab)
		var w2 := font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		big_dot.draw_string_outline(font, p + Vector2(-w2 / 2.0, -12), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color.BLACK)
		big_dot.draw_string(font, p + Vector2(-w2 / 2.0, -12), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffd740"))
	_draw_quest_marks(font, cell)
	var now := Time.get_ticks_msec() / 1000.0
	_pings = _pings.filter(func(pg: Dictionary) -> bool: return now - float(pg["t"]) < 60.0)
	for pg in _pings:
		var pp := Vector2(float(pg["x"]), float(pg["y"])) / float(view.tile) * cell
		var pulse := 8.0 + 6.0 * absf(sin((now - float(pg["t"])) * 3.0))
		big_dot.draw_arc(pp, pulse, 0.0, TAU, 24, Color("ff4081"), 2.5)
		big_dot.draw_circle(pp, 4.0, Color("ff4081"))
		var pn := str(pg["nom"])
		var pw := font.get_string_size(pn, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		big_dot.draw_string_outline(font, pp + Vector2(-pw / 2.0, -18), pn, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color.BLACK)
		big_dot.draw_string(font, pp + Vector2(-pw / 2.0, -18), pn, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ff80ab"))
	if not _map_click.is_empty():
		var age := now - float(_map_click["t"])
		if age > 0.8:
			_map_click = {}
		else:
			var cp: Vector2 = (_map_click["p"] as Vector2) / float(view.tile) * cell
			for i in 2:
				var a := clampf((age - i * 0.12) / 0.6, 0.0, 1.0)
				if a > 0.0 and a < 1.0:
					big_dot.draw_arc(cp, lerpf(22.0, 4.0, a), 0.0, TAU, 32, Color(0.49, 1.0, 0.61, 1.0 - a), 2.5, true)
			big_dot.draw_circle(cp, 3.0, Color(0.49, 1.0, 0.61, 1.0 - age / 0.8))
	_draw_party(big_dot, cell / float(view.tile), 15, 5.0)
	var me := view.me_pos() / float(view.tile) * cell
	big_dot.draw_circle(me, 7.0, Color.BLACK)
	big_dot.draw_circle(me, 5.0, Color("69f0ae"))


## Les membres de mon groupe et leur nom, où qu'ils soient : mini-carte, carte du monde et plans des villes.
## px : pixels d'écran pour un pixel du monde ; fs : taille du nom ; r : rayon du point.
func _draw_party(c: Control, px: Vector2, fs: int, r: float) -> void:
	var font := ThemeDB.fallback_font
	var col := Color("40c4ff")
	var pris: Array[Rect2] = [Rect2(view.me_pos() * px - Vector2(r, r) * 1.4, Vector2(r, r) * 2.8)]
	var amis: Array = _me.get("groupe", [])
	for m: Array in amis:
		var p := Vector2(float(m[6]), float(m[7])) * px
		c.draw_circle(p, r + 1.5, Color.BLACK)
		c.draw_circle(p, r, col)
		pris.append(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0))
	for m: Array in amis:
		var p := Vector2(float(m[6]), float(m[7])) * px
		var taille := Vector2(font.get_string_size(str(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, fs + 2.0)
		var x := clampf(p.x - taille.x * 0.5, 0.0, maxf(0.0, c.size.x - taille.x))
		var box := Rect2()
		for i in 12:   # au-dessus du point, sinon en dessous, puis plus loin : les noms ne se chevauchent pas
			var y := p.y - r - 3.0 - taille.y * (1 + i / 2) if i % 2 == 0 else p.y + r + 3.0 + taille.y * (i / 2)
			box = Rect2(Vector2(x, y), taille)
			if y >= 0.0 and y + taille.y <= c.size.y and not pris.any(func(q: Rect2) -> bool: return q.intersects(box)):
				break
		pris.append(box)
		c.draw_string_outline(font, box.position + Vector2(0, fs), str(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color.BLACK)
		c.draw_string(font, box.position + Vector2(0, fs), str(m[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.35))


## Plan d'une ville : sa photo, puis les personnages (point de couleur, nom et métier).
var _plan_rows: Array = []


func _draw_town_plan(font: Font, cell: Vector2) -> void:
	var photo := _map_photo()
	var zone := Rect2(Vector2.ZERO, big_map.size)
	if photo != null:
		zone = _map_photo_rect()
		big_dot.draw_rect(Rect2(Vector2.ZERO, big_map.size), Color("0f151a"))
		big_dot.draw_texture_rect(photo, zone, false)
	for b in (map_layout.get("buildings", {}).values() if photo == null else []):
		if str(b.get("town", "")) != _map_town:
			continue
		var rect: Rect2i = b["rect"]
		var r := Rect2(Vector2(rect.position) * cell, Vector2(rect.size) * cell)
		var col: Color = b.get("color", Color("8d6e63"))
		big_dot.draw_rect(r, Color(col, 0.6))
		big_dot.draw_rect(r, Color(col.lightened(0.45), 0.95), false, 3.0)
	_plan_rows = []
	var npcs := _map_npcs()
	for nid in npcs:
		var n: Dictionary = npcs[nid]
		if str(n.get("ville", "")) == _map_town:
			var k := npc_kind(n)
			_plan_rows.append([(_npc_cell(n) + Vector2(0.5, 0.5)) * cell, Langue.lire(str(n.get("label", nid))), Langue.lire(str(k[0])), k[1], nid])
	PlanVille.noms(big_dot, font, cell.x, _plan_rows, zone.grow(-4.0))


func _build_windows() -> void:
	_build_map_window()
	# --- personnage : equipement, caracteristiques, sac
	var wc := _window(Langue.m("ecran.mon_gloupon"), 640)
	win_char = wc[0]
	win_char.position = Vector2(270, 90)
	var ch := UiTheme.hbox(14)
	wc[1].add_child(ch)
	var left := UiTheme.vbox(8)
	ch.add_child(left)
	left.add_child(UiTheme.label(Langue.m("ecran.equipement_clic_enlever"), 14, UiTheme.TEXT_DIM))
	eq_grid = GridContainer.new()
	eq_grid.columns = 3
	left.add_child(eq_grid)
	stats_box = UiTheme.vbox(3)
	left.add_child(stats_box)
	var right := UiTheme.vbox(8)
	ch.add_child(right)
	right.add_child(UiTheme.label(Langue.m("ecran.sac_clic_utiliser_equiper_clic"), 14, UiTheme.TEXT_DIM))
	inv_grid = GridContainer.new()
	inv_grid.columns = 6
	right.add_child(inv_grid)
	right.add_child(UiTheme.label(Langue.m("ecran.sacoche_d_alchimie_elements_et"), 14, UiTheme.TEXT_DIM))
	poche_grid = GridContainer.new()
	poche_grid.columns = 6
	right.add_child(poche_grid)
	# --- echange avec un joueur
	var wt := _window(Langue.m("ecran.echange"), 470)
	win_trade = wt[0]
	win_trade.position = Vector2(700, 110)
	trade_box = UiTheme.vbox(8)
	wt[1].add_child(trade_box)
	win_trade.visibility_changed.connect(func() -> void:
		if not win_trade.visible and not (_me.get("echange", {}) as Dictionary).is_empty():
			_send({"k": "trade_cancel"}))
	# --- sac du familier
	var wf := _window("", 340)
	win_pet = wf[0]
	win_pet.position = Vector2(920, 90)
	win_pet.set_meta("title", wf[2])
	pet_check = CheckBox.new()
	pet_check.text = Langue.m("ecran.familier_garde_le_butin")
	pet_check.focus_mode = Control.FOCUS_NONE
	pet_check.add_theme_font_size_override("font_size", 13)
	pet_check.toggled.connect(func(on: bool) -> void: _send({"k": "pet_garde", "on": on}))
	wf[1].add_child(pet_check)
	wf[1].add_child(UiTheme.label(Langue.m("ecran.familier_glisser"), 13, UiTheme.TEXT_DIM))
	pet_grid = GridContainer.new()
	pet_grid.columns = 6
	wf[1].add_child(pet_grid)
	win_pet.visibility_changed.connect(func() -> void: _inv_sig = "")   # les infobulles du sac changent
	# --- alchimie
	var wa := _window(Langue.m("ecran.alchimie"), 380)
	win_alc = wa[0]
	win_alc.position = Vector2(920, 110)
	alc_box = UiTheme.vbox(8)
	wa[1].add_child(alc_box)
	win_alc.visibility_changed.connect(func() -> void:
		if not win_alc.visible:
			_alc_eq = -1
			_alc_tool = -1
			_inv_sig = "")
	# --- quetes
	var wq := _window(Langue.m("ecran.quetes"), 420)
	win_quests = wq[0]
	win_quests.position = Vector2(270, 90)
	quests_box = UiTheme.vbox(6)
	quests_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var qsc := ScrollContainer.new()
	qsc.custom_minimum_size = Vector2(400, 440)
	qsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wq[1].add_child(qsc)
	qsc.add_child(quests_box)
	# --- histoire d'une quête
	var wr := _window(Langue.m("ecran.quetes"), 460)
	win_recit = wr[0]
	win_recit.position = Vector2(420, 120)
	recit_box = UiTheme.vbox(8)
	wr[1].add_child(recit_box)
	# --- PNJ (marchand, forgeron, coffre, quetes)
	var wn := _window("", 420)
	win_npc = wn[0]
	win_npc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	win_npc.offset_left = -440
	win_npc.offset_right = -10
	win_npc.offset_top = -200
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(400, 380)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wn[1].add_child(sc)
	npc_box = UiTheme.vbox(6)
	npc_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(npc_box)
	win_npc.set_meta("title", wn[2])
	win_npc.visibility_changed.connect(func() -> void:
		if not win_npc.visible:
			MarcheUi.fermer(self))
	# --- competences
	var wk := _window(Langue.m("ecran.competences"), 560)
	win_skills = wk[0]
	win_skills.position = Vector2(270, 80)
	skills_box = UiTheme.vbox(8)
	skills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wk[1].add_child(skills_box)
	# --- programme
	win_prog = PanelContainer.new()
	win_prog.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.BG, 0.98), 0, 8))
	win_prog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win_prog.visible = false
	game_root.add_child(win_prog)
	var pv := UiTheme.vbox(6)
	win_prog.add_child(pv)
	var ph := UiTheme.hbox(8)
	pv.add_child(ph)
	ph.add_child(UiTheme.label(Langue.m("ecran.programme_de_mon_gloupon"), 20, UiTheme.WARN))
	prog_state = UiTheme.label("", 15)
	prog_state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(prog_state)
	ph.add_child(UiTheme.button(Langue.m("ecran.lancer"), func() -> void:
		_flush_program()
		_send({"k": "prog_run", "on": true}), UiTheme.GOOD.darkened(0.2)))
	ph.add_child(UiTheme.button(Langue.m("ecran.arreter_2"), func() -> void: _send({"k": "prog_run", "on": false}), UiTheme.BAD.darkened(0.3)))
	dbg_box = UiTheme.hbox(4)
	ph.add_child(dbg_box)
	dbg_box.add_child(UiTheme.button(Langue.m("ecran.pause"), func() -> void: _send({"k": "debug", "op": "pause"}), UiTheme.PANEL_LIGHT))
	dbg_box.add_child(UiTheme.button(Langue.m("ecran.pas_a_pas"), func() -> void: _send({"k": "debug", "op": "step"}), UiTheme.PANEL_LIGHT))
	dbg_box.add_child(UiTheme.button(Langue.m("ecran.reprendre"), func() -> void: _send({"k": "debug", "op": "resume"}), UiTheme.PANEL_LIGHT))
	ph.add_child(UiTheme.button(Langue.m("ecran.mes_programmes"), _open_progs, Color("7e57c2")))
	var aide := UiTheme.button(Langue.m("ecran.aide"), func() -> void: OS.shell_open(WIKI.get(Langue.langue, WIKI["fr"])), Color("26a69a"))
	aide.tooltip_text = Langue.m("ecran.aide_wiki")
	ph.add_child(aide)
	ph.add_child(UiTheme.button(Langue.m("ecran.retour_au_jeu_p"), _toggle_prog, UiTheme.ACCENT))
	progs_dlg = AcceptDialog.new()
	progs_dlg.title = Langue.m("ecran.mes_programmes_sauvegardes")
	progs_dlg.ok_button_text = Langue.m("ecran.fermer")
	var pdv := UiTheme.vbox(8)
	pdv.custom_minimum_size = Vector2(460, 0)
	progs_dlg.add_child(pdv)
	var help := UiTheme.label(Langue.m("ecran.sauvegarde_ton_programme_pour"), 13, UiTheme.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pdv.add_child(help)
	var sh := UiTheme.hbox(6)
	pdv.add_child(sh)
	_progs_name = LineEdit.new()
	_progs_name.placeholder_text = Langue.m("ecran.nom_du_programme_ex_chasse_soin")
	_progs_name.max_length = 30
	_progs_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progs_name.text_submitted.connect(func(_t: String) -> void: _save_prog())
	sh.add_child(_progs_name)
	sh.add_child(UiTheme.button(Langue.m("ecran.sauvegarder"), _save_prog, UiTheme.GOOD.darkened(0.2)))
	var psc := ScrollContainer.new()
	psc.custom_minimum_size = Vector2(440, 260)
	psc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pdv.add_child(psc)
	progs_box = UiTheme.vbox(4)
	progs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	psc.add_child(progs_box)
	add_child(progs_dlg)
	editor = BlockEditor.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(editor)
	editor.set_mode("rpg")


## Deplacement d'une fenetre en tirant sa barre de titre.
func _drag_input(p: Control, ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_drag_win = p
			_drag_off = p.global_position - get_global_mouse_position()
			p.move_to_front()
		else:
			_drag_win = null
	elif ev is InputEventMouseMotion and _drag_win == p:
		var np := get_global_mouse_position() + _drag_off
		var vs := get_viewport_rect().size
		np.x = clampf(np.x, -p.size.x + 80.0, vs.x - 80.0)
		np.y = clampf(np.y, 0.0, vs.y - 40.0)
		p.global_position = np


func _toggle(p: Control) -> void:
	p.visible = not p.visible
	if p.visible:
		_play("ui_open", -8.0)
		_inv_sig = ""
		_update_windows()


func _toggle_prog() -> void:
	if win_prog.visible:
		_flush_program()
		win_prog.visible = false
		return
	editor.set_program(BlockDefs.sanitize(_prog_cache))   # une copie, avec les cases ajoutees depuis aux blocs
	win_prog.visible = true
	_update_prog_state()


func _open_progs() -> void:
	_progs_sig = ""
	_fill_progs()
	progs_dlg.popup_centered()
	_progs_name.grab_focus()


func _save_prog() -> void:
	var nom := _progs_name.text.strip_edges()
	if nom == "":
		_toast(Langue.m("ecran.donne_un_nom_a_ton_programme"))
		return
	_flush_program()
	if _send({"k": "prog_save", "nom": nom}) == "":
		_play("deposit", -8.0)
		_progs_name.text = ""


func _fill_progs() -> void:
	var names: Array = _me.get("progs_saves", [])
	var sig := JSON.stringify(names)
	if sig == _progs_sig:
		return
	_progs_sig = sig
	for ch in progs_box.get_children():
		ch.queue_free()
	if names.is_empty():
		progs_box.add_child(UiTheme.label(Langue.m("ecran.aucun_programme_sauvegarde_pour"), 14, UiTheme.TEXT_DIM))
		return
	progs_box.add_child(UiTheme.label(Langue.m("ecran.charger_remplace_le_programme"), 12, UiTheme.TEXT_DIM))
	names.sort()
	for n in names:
		var nom := str(n)
		var h := UiTheme.hbox(6)
		progs_box.add_child(h)
		var l := UiTheme.label(nom, 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UiTheme.button(Langue.m("ecran.charger"), func() -> void:
			if _send({"k": "prog_load", "nom": nom}) == "":
				_play("ui_snap", -8.0), UiTheme.ACCENT))
		h.add_child(UiTheme.button(Langue.m("ecran.ecraser"), func() -> void:
			_flush_program()
			_send({"k": "prog_save", "nom": nom}), UiTheme.PANEL_LIGHT))
		h.add_child(UiTheme.button("✕", func() -> void: _send({"k": "prog_del", "nom": nom}), UiTheme.BAD.darkened(0.4)))


func _flush_program() -> void:
	if editor == null or not is_instance_valid(editor):
		return
	if not win_prog.visible and editor.program.is_empty():
		return
	var now := BlockDefs.sanitize(editor.program)
	if JSON.stringify(_prog_cache) != JSON.stringify(now):
		_prog_cache = now
		_send({"k": "prog_set", "prog": now})


func _update_prog_state() -> void:
	editor.set_palier(int(_me.get("briques", BlockDefs.BRIQUES.size())))
	var on := bool(_me.get("prog", false))
	var paused := bool(_me.get("prog_pause", false))
	var dbg: Dictionary = _me.get("debug", {})
	prog_state.text = (Langue.m("ecran.le_programme_tourne") if on else Langue.m("ecran.programme_arrete")) + \
		(Langue.m("ecran.attend_la_fin_d_une_action") if paused else "") + (Langue.m("ecran.en_pause_debogage") if dbg.get("paused", false) else "")
	prog_state.add_theme_color_override("font_color", UiTheme.GOOD if on else UiTheme.TEXT_DIM)
	editor.set_highlight((_me.get("dbg", {}) as Dictionary).get("cur", []))


func _quit() -> void:
	_flush_program()
	if world != null:
		world.leave(cid)
		world = null
	if remote and _joined:
		Net.rpg_leave()
		_joined = false
	quit_requested.emit()


# ================================================================ mise a jour

## Première partie : une petite fenêtre au milieu de l'écran dit où prendre ses premières quêtes.
func _build_debut() -> void:
	var wd := _window("", 440)
	win_debut = wd[0]
	win_debut.set_meta("title", wd[2])
	win_debut.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	win_debut.grow_horizontal = Control.GROW_DIRECTION_BOTH
	win_debut.grow_vertical = Control.GROW_DIRECTION_BOTH
	var qui := RpgData.label("maitre_quetes")
	for t in [[Langue.m("ecran.debut_va_voir", [qui]), 18, UiTheme.TEXT], [Langue.m("ecran.debut_ou"), 15, UiTheme.TEXT_DIM]]:
		var l := UiTheme.label(t[0], t[1], t[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wd[1].add_child(l)
	var b := UiTheme.button(Langue.m("ecran.debut_compris"), func() -> void: win_debut.visible = false, UiTheme.GOOD.darkened(0.2))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wd[1].add_child(b)


## Montrée une fois en entrant en jeu, tant que je suis au niveau 1 sans aucune quête ; elle part dès que je parle à quelqu'un.
func _update_debut() -> void:
	var rien := (_me.get("quetes", {}) as Dictionary).is_empty()
	if not _debut_vu:
		_debut_vu = true
		if not watch and rien and int(_me.get("niveau", 1)) == 1:
			(win_debut.get_meta("title") as Label).text = Langue.m("jeu.bienvenue", [_me["nom"]])
			win_debut.visible = true
			win_debut.move_to_front()
	elif win_debut.visible and (not rien or win_npc.visible):
		win_debut.visible = false


func _update_hud() -> void:
	var m := _me
	_update_debut()
	var home := float(m.get("retour", 0.0))
	home_box.visible = home > 0.0
	if home_box.visible:
		home_bar.max_value = float(RpgData.item("parchemin_retour").get("duree", 10))
		home_bar.value = home_bar.max_value - home
		home_lbl.text = Langue.m("ecran.retour_en_ville_dans", [ceili(home)])
	name_lbl.text = Langue.m("ecran.niveau", [m["nom"], RpgData.niveau_txt(int(m.get("niveau_vu", m["niveau"])))])
	hp_bar.max_value = float(m["vie_max"])
	hp_bar.value = float(m["vie"])
	hp_lbl.text = Langue.m("ecran.vie", [int(m["vie"]), int(m["vie_max"])])
	mp_bar.max_value = float(m["mana_max"])
	mp_bar.value = float(m["mana"])
	mp_lbl.text = Langue.m("ecran.mana", [int(m["mana"]), int(m["mana_max"])])
	_show_buffs(my_buffs, view.row(view.me_id))
	_show_etats(my_etats, view.row(view.me_id))
	if not (m.get("groupe", []) as Array).is_empty():   # en groupe, le panneau ne change pas de taille
		my_buffs.visible = true
		my_etats.visible = true
	xp_bar.max_value = float(m["xp_need"])
	xp_bar.value = float(m["xp"])
	xp_lbl.text = Langue.m("ecran.xp", [int(m["xp"]), int(m["xp_need"]), "%.2f" % (floorf(float(m["xp"]) / maxf(1.0, float(m["xp_need"])) * 10000.0) / 100.0)])
	gold_lbl.text = Langue.m("ecran.or", [int(m["or"])])
	sp_lbl.text = Langue.m("ecran.sp", [int(m["sp"]), ""])
	ecart_lbl.text = _ecart_txt()
	ecart_lbl.visible = ecart_lbl.text != ""
	if ecart_lbl.visible:
		ecart_lbl.tooltip_text = Langue.lire(Langue.m("ecran.ecart_maitrise_aide"))
	for k: String in stat_hud:
		(stat_hud[k][0] as Label).text = "%s %d" % [k.to_upper(), int(m[k]) + _stat_portee(k)]
		(stat_hud[k][1] as Button).visible = int(m["points"]) > 0
	points_lbl.text = Langue.m("ecran.point_s_a_repartir_2", [int(m["points"])]) if int(m["points"]) > 0 else ""
	RpgTipButton.niveau = int(m["niveau"])
	revive_btn.visible = bool(m.get("dead", false))
	var running := bool(m.get("prog", false))
	prog_btn.text = Langue.m("ecran.programme_p") + (" ●" if running else "")
	run_lbl.text = Langue.m("ecran.mon_programme_tourne") if running else Langue.m("ecran.mon_programme_est_arrete")
	run_lbl.add_theme_color_override("font_color", UiTheme.GOOD if running else UiTheme.TEXT_DIM)
	run_btn.disabled = running
	halt_btn.disabled = not running
	# cible
	var tid := int(m.get("target", 0))
	var sr := view.row(_sel_target)
	if not sr.is_empty() and int(sr[8]) & 1 == 0:
		tid = _sel_target           # le monstre selectionne passe avant
	else:
		_sel_target = 0
	if _sel_pc != 0 and view.row(_sel_pc).is_empty():
		_sel_pc = 0                # parti trop loin
	if _sel_pc != 0:
		tid = _sel_pc              # je le regarde ; mes attaques gardent leur cible
	view.target_id = tid
	var tr := view.row(tid)
	target_box.visible = not tr.is_empty() and (str(tr[1]) == "mob" or (str(tr[1]) == "pet" and float(tr[6]) > 1.0) \
		or (str(tr[1]) == "pc" and (tid == _sel_pc or tid == _sel_target or (tr.size() > 22 and str(tr[22]) != ""))))
	if target_box.visible:
		target_lbl.text = Langue.m("ecran.niveau_2", [tr[11], RpgData.niveau_txt(int(tr[7]))])
		target_bar.max_value = float(tr[6])
		target_bar.value = float(tr[5])
		_show_states(target_states, tr)
		_show_buffs(target_buffs, tr)
		target_menu.visible = tid == _sel_pc
	_update_quick()
	_update_party()
	_update_job()
	pause_lbl.visible = bool(m.get("pause", false))
	var ici := _coords()
	coords_lbl.text = "x %d   y %d" % [ici.x, ici.y]
	mini_dot.queue_redraw()
	if win_map != null and win_map.visible:
		big_dot.queue_redraw()
	_update_windows()


func _active_skills() -> Array:
	var out: Array = []
	var known: Dictionary = _me.get("competences", {})
	for sid in RpgData.section("competences"):
		if known.has(sid) and str(RpgData.skill(sid).get("type", "")) != "passif":
			out.append(sid)
	return out.slice(0, 6)


func _update_quick() -> void:
	var inv: Array = m_inv()
	var bar: Array = _me.get("barre", [])
	_sync_recharges()
	var sig := JSON.stringify(bar) + JSON.stringify(_me.get("boutons", [])) + JSON.stringify(_me.get("competences", {}))
	for sl in bar:
		if sl is Dictionary and str(sl.get("t", "")) == "item":
			sig += "%d|" % _hot_count(str(sl["id"]))
	if quick.get_meta("sig", "") == sig:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not watch and not view.suit_la_souris():
		return   # clic en cours sur la barre : on attend qu'il soit fini
	quick.set_meta("sig", sig)
	for i in RpgWorld.HOTBAR_SIZE:
		var sl: Dictionary = bar[i] if i < bar.size() and bar[i] is Dictionary else {}
		var slot_key := JSON.stringify(sl) + str((_me.get("competences", {}) as Dictionary).has(str(sl.get("id", ""))))
		if _keep_quick(i, slot_key, sl):
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(58, 58)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.35), 6, 2, Color(1, 1, 1, 0.15)))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(1, 1, 1, 0.1), 6, 2, Color(1, 1, 1, 0.5)))
		var key := str(i + 1) if i < 9 else "clic"
		var tip := Langue.m("ecran.touche", [key]) if i < 9 else Langue.m("ecran.clic_du_milieu_de_la_souris")
		match str(sl.get("t", "")):
			"item":
				var id := str(sl["id"])
				var n := _hot_count(id)
				var icon := RpgItemIcon.new({"id": id, "q": n})
				icon.dim = n == 0
				icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				b.add_child(icon)
				if str(RpgData.item(id).get("type", "")) == "potion":
					_add_recharge(b, "potion", float(RpgData.item(id).get("recharge", 1.0)), id)
				tip += " : %s (%d)" % [RpgData.label(id), n]
			"skill":
				var sid := str(sl["id"])
				var d := RpgData.skill(sid)
				var known: bool = (_me.get("competences", {}) as Dictionary).has(sid)
				var ic := _skill_icon(sid, 54, known, false)
				ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				b.add_child(ic)
				_add_recharge(b, sid, float(d.get("recharge", 1.0)))
				tip += " : %s\n%s" % [d.get("label", sid), d.get("desc", "")]
			_:
				tip += Langue.m("ecran.vide_glisse_ici_une_competence")
		b.tooltip_text = tip + (Langue.m("ecran.clic_droit_vider_la_case") if not sl.is_empty() else "")
		var kl := UiTheme.label(key, 11, UiTheme.WARN)
		kl.position = Vector2(4, 1)
		kl.add_theme_color_override("font_outline_color", Color.BLACK)
		kl.add_theme_constant_override("outline_size", 3)
		kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(kl)
		var idx := i
		b.pressed.connect(func() -> void: _hot_use(idx))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				_hot_set(idx, {}))
		b.set_drag_forwarding(
			func(_p: Vector2) -> Variant:
				if sl.is_empty():
					return null
				b.set_drag_preview(_drag_preview(sl))
				return {"hot": sl, "from": idx},
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and data.has("hot"),
			func(_p: Vector2, data: Variant) -> void:
				var from := int(data.get("from", -1))
				var now: Array = _me.get("barre", [])
				if from >= 0 and from != idx:
					_hot_set(from, now[idx] if idx < now.size() else {}, false)   # echange
				_hot_set(idx, data["hot"]))
		_put_cell(quick, i, b, b, slot_key)
	_sync_recharges()
	# boutons crees par le programme (evenement « quand je clique sur le bouton »)
	var names := JSON.stringify(_me.get("boutons", []))
	if str(quick.get_meta("boutons", "[]")) == names:
		return
	quick.set_meta("boutons", names)
	for c in quick.get_children().slice(RpgWorld.HOTBAR_SIZE):
		quick.remove_child(c)
		c.queue_free()
	for nm in _me.get("boutons", []):
		var bn: String = str(nm)
		var pb := UiTheme.button(bn, func() -> void:
			if _send({"k": "button", "b": bn}) == "":
				_play("ui_snap", -6.0), UiTheme.ACCENT)
		pb.custom_minimum_size = Vector2(80, 58)
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 13)
		pb.tooltip_text = Langue.m("ecran.bouton_de_mon_programme_lance", [bn])
		quick.add_child(pb)


## Une potion bue, la suivante attend : jusque-là sa case ne répond plus, ni ordre ni son. Le serveur met un instant à répondre : on
## compte déjà à partir du clic.
var _potion_bue := -10.0

func _potion_reste(id: String) -> float:
	var reste := float((_me.get("recharges", {}) as Dictionary).get("potion", 0.0))
	var depuis := Time.get_ticks_msec() / 1000.0 - _potion_bue
	return maxf(reste, float(RpgData.item(id).get("recharge", 1.0)) - depuis) if depuis < 0.5 else reste


## Je clique sur cet objet : faut-il l'ignorer ?
func _potion_attend(id: String) -> bool:
	if str(RpgData.item(id).get("type", "")) != "potion":
		return false
	if _potion_reste(id) > 0.0:
		return true
	_potion_bue = Time.get_ticks_msec() / 1000.0
	_sync_recharges()
	return false


## Voile gris de recharge sur une case de la barre ou du sac ; what : l'id du sort, ou "potion" (commun a toutes les potions).
func _add_recharge(b: Button, what: String, full: float, potion := "") -> void:
	var veil := RpgCooldown.new()
	b.add_child(veil)
	b.set_meta("recharge", veil)
	b.set_meta("recharge_de", [what, full, potion])


func _sync_recharges() -> void:
	var cds: Dictionary = _me.get("recharges", {})
	for b in quick.get_children() + inv_grid.get_children():
		if b.has_meta("recharge"):
			var of: Array = b.get_meta("recharge_de")
			var reste: float = _potion_reste(of[2]) if of[2] != "" else float(cds.get(of[0], 0.0))
			b.get_meta("recharge").sync(reste, of[1])
			if of[2] != "":
				b.button_mask = 0 if reste > 0.0 else MOUSE_BUTTON_MASK_LEFT   # elle ne s'enfonce plus sous le clic


## Case de la barre deja bonne : seule la quantite change. false s'il faut la refaire.
func _keep_quick(i: int, key: String, sl: Dictionary) -> bool:
	if i >= quick.get_child_count() or str(quick.get_child(i).get_meta("key", "")) != key:
		return false
	var b: Button = quick.get_child(i)
	var id := str(sl.get("id", ""))
	match str(sl.get("t", "")):
		"item":
			var n := _hot_count(id)
			var icon: RpgItemIcon = b.get_child(0)
			if int(icon.item.get("q", -1)) != n:
				icon.dim = n == 0
				icon.set_item({"id": id, "q": n})
				b.tooltip_text = b.tooltip_text.get_slice(" : ", 0) + " : %s (%d)" % [RpgData.label(id), n] \
					+ Langue.m("ecran.clic_droit_vider_la_case")
	return true


## Nombre d'objets pour une case : l'objet exact, sinon toute sa famille (potion_vie_2 -> potion_vie_*).
func _hot_count(id: String) -> int:
	var n := 0
	for s in m_inv():
		if s != null and str(s["id"]) == id:
			n += int(s["q"])
	return n if n > 0 else _count_prefix(m_inv(), _family(id))


func _family(id: String) -> String:
	var parts := id.rsplit("_", true, 1)
	return parts[0] if parts.size() == 2 and parts[1].is_valid_int() else id


func _hot_set(i: int, slot: Dictionary, send := true) -> void:
	var bar: Array = (_me.get("barre", []) as Array).duplicate(true)
	while bar.size() < RpgWorld.HOTBAR_SIZE:
		bar.append({})
	bar[i] = slot
	_me["barre"] = bar
	quick.set_meta("sig", "")
	if send:
		_send({"k": "hotbar", "b": bar})
	_update_quick()


func _hot_use(i: int) -> void:
	var bar: Array = _me.get("barre", [])
	if i >= bar.size() or not bar[i] is Dictionary or (bar[i] as Dictionary).is_empty():
		return
	var sl: Dictionary = bar[i]
	if str(sl["t"]) == "skill":
		_use_skill(str(sl["id"]))
		return
	var id := str(sl["id"])
	var idx := -1
	var inv := m_inv()
	for k in inv.size():
		if inv[k] != null and str(inv[k]["id"]) == id:
			idx = k
			break
	if idx < 0:
		idx = _first_prefix(inv, _family(id))
	if idx < 0:
		_print(Langue.m("ecran.je_n_ai_plus_de", [Langue.petit(RpgData.label(id))]), "warn")
		return
	if _potion_attend(str(inv[idx]["id"])):
		return
	if not ParcheminsUi.lire(self, idx) and _send({"k": "use", "i": idx}) == "":
		_play("forage", -6.0)


func _drag_preview(sl: Dictionary) -> Control:
	var c := Control.new()
	var holder: Control
	if str(sl.get("t", "")) == "skill":
		holder = _skill_icon(str(sl["id"]), 48, true, false)
	else:
		holder = RpgItemIcon.new({"id": str(sl["id"]), "q": 1})
		holder.custom_minimum_size = Vector2(48, 48)
		holder.size = Vector2(48, 48)
	holder.position = Vector2(-24, -24)
	holder.modulate = Color(1, 1, 1, 0.8)
	c.add_child(holder)
	return c

func _update_party() -> void:
	var g: Array = _me.get("groupe", [])
	var full := str(_me.get("partage", "normal")) == "full"
	# le joueur choisi : dans mon groupe, ou bien en vue
	var ami := ""
	if _sel_ami != 0:
		var ar := view.row(_sel_ami)
		ami = str(ar[11]) if not ar.is_empty() else ""
		for m: Array in g:
			if int(m[0]) == _sel_ami:
				ami = str(m[1])
		if ami == "":
			_sel_ami = 0
	# sans les positions : sinon le panneau serait refait à chaque pas, et ses boutons ne répondraient plus
	var sig := JSON.stringify(g.map(func(m: Array) -> Array: return m.slice(0, 6))) + str(full) + str(_me.get("chef", false)) + ami
	if party_box.get_meta("sig", "") != sig:
		party_box.set_meta("sig", sig)
		for c in party_box.get_children():
			c.queue_free()
		if ami != "":
			var ab := UiTheme.button("✕  " + Langue.m("ecran.mes_buffs_vont_sur", [ami]), func() -> void: _sel_ami = 0, Color("0277bd"))
			ab.tooltip_text = Langue.m("ecran.ne_plus_le_choisir")
			ab.focus_mode = Control.FOCUS_NONE
			ab.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
			party_box.add_child(ab)
		if not g.is_empty():
			party_box.add_child(UiTheme.label(Langue.m("ecran.mon_groupe") + (Langue.m("ecran.full_share") if full else Langue.m("ecran.normal")), 13, UiTheme.WARN))
			for m in g:
				var p := UiTheme.panel(Color(UiTheme.PANEL, 0.85), 4)
				p.custom_minimum_size.x = 200
				party_box.add_child(p)
				var v := UiTheme.vbox(1)
				p.add_child(v)
				v.add_child(UiTheme.label(Langue.m("ecran.niv", [m[1], RpgData.niveau_txt(int(m[4])), "  (K.O.)" if bool(m[5]) else ""]), 12,
					UiTheme.BAD if bool(m[5]) else UiTheme.TEXT))
				var b := _bar(Color("43a047"))
				b.custom_minimum_size.y = 8
				b.max_value = float(m[3])
				b.value = float(m[2])
				v.add_child(b)
				var mid := int(m[0])
				p.gui_input.connect(func(ev: InputEvent) -> void:
					if ev is InputEventMouseButton and ev.pressed:
						_pick_pc(mid))
			if bool(_me.get("chef", false)):
				var mb := UiTheme.button(Langue.m("ecran.passer_en_normal") if full else Langue.m("ecran.passer_en_full_share"), func() -> void:
					_send({"k": "party_mode", "mode": "normal" if full else "full"}), UiTheme.ACCENT.darkened(0.3))
				mb.tooltip_text = Langue.m("ecran.normal_l_xp_est_partagee_entre")
				party_box.add_child(mb)
			party_box.add_child(UiTheme.button(Langue.m("ecran.quitter_le_groupe"), func() -> void: _send({"k": "party_leave"}), UiTheme.BAD.darkened(0.4)))
	var inv := str(_me.get("invite", ""))
	var duel := str(_me.get("duel_demande", ""))
	var trade := str(_me.get("echange_demande", ""))
	var guilde: Array = _me.get("guilde_demande", ["", ""])
	if trade != "" and not ask_box.visible:
		ask_kind = "trade"
		ask_lbl.text = Langue.m("ecran.te_propose_un_echange_chacun", [trade])
		ask_box.visible = true
	elif inv != "" and not ask_box.visible:
		ask_kind = "party"
		ask_lbl.text = Langue.m("ecran.t_invite_dans_son_groupe_on", [inv])
		ask_box.visible = true
	elif duel != "" and not ask_box.visible:
		ask_kind = "duel"
		ask_lbl.text = Langue.m("ecran.te_propose_un_duel_amical_le", [duel])
		ask_box.visible = true
	elif str(guilde[0]) != "" and not ask_box.visible:
		ask_kind = "guild"
		ask_lbl.text = Langue.m("ecran.guilde_invite", [guilde[0], guilde[1]])
		ask_box.visible = true
	elif inv == "" and duel == "" and trade == "" and str(guilde[0]) == "":
		ask_box.visible = false


func _travel_price(a: String, b: String) -> int:
	return RpgWorld.travel_price(a, b, int(_me.get("niveau", 1)))


## Un joueur, comme un monstre : le premier clic le choisit (sa vie et ses effets en haut), le deuxieme ouvre son menu.
func _pick_pc(id: int) -> void:
	if _sel_pc == id or view.row(id).is_empty():
		_open_pc_menu(id)
		return
	_sel_pc = id
	_play("ui_snap", -12.0)
	_update_hud()


func _open_pc_menu(id: int) -> void:
	_menu_pc = id
	var r := view.row(id)
	var dead := not r.is_empty() and int(r[8]) & 1 != 0
	pc_buffs.clear()
	for sid in _ally_skills("buff"):
		pc_buffs.add_item(Langue.lire(str(RpgData.skill(sid)["label"])))
		pc_buffs.set_item_metadata(-1, sid)
	for pair in [[3, not dead], [1, dead], [4, dead], [5, dead], [6, not GuildeUi.droits(self)[0]], [7, dead or pc_buffs.item_count == 0], [8, id == _sel_ami]]:
		pc_menu.set_item_disabled(pc_menu.get_item_index(pair[0]), pair[1])
	pc_menu.position = Vector2i(get_viewport().get_mouse_position())
	pc_menu.popup()


func _on_pc_menu(i: int) -> void:
	match i:
		0: _send({"k": "party_invite", "t": _menu_pc})
		1: _send({"k": "duel_ask", "t": _menu_pc})
		2:
			for sid in _ally_skills("soin"):
				_send({"k": "skill", "s": sid, "t": _menu_pc})
				return
			_print(Langue.m("ecran.je_ne_connais_pas_encore_de"), "warn")
		3: _send({"k": "revive", "t": _menu_pc})
		4: _order({"k": "follow", "t": _menu_pc})
		5: _send({"k": "trade_ask", "t": _menu_pc})
		6: _send({"k": "guild_ask", "t": _menu_pc})
		8:
			_sel_ami = _menu_pc
			_play("ui_snap", -12.0)


## Toutes mes compétences de ce type que je peux lancer sur quelqu'un.
func _ally_skills(type: String) -> Array:
	return RpgData.section("competences").keys().filter(func(sid: String) -> bool:
		return (_me.get("competences", {}) as Dictionary).has(sid) and str(RpgData.skill(sid)["type"]) == type and _on_ally(sid))


## Ce buff ou ce soin peut-il viser un autre joueur ?
func _on_ally(sid: String) -> bool:
	return str(RpgData.skill(sid).get("type", "")) in ["buff", "soin"] and float(RpgData.skill(sid).get("portee", 0)) > 0.0


func _use_skill(sid: String) -> void:
	var t := _sel_target
	var r := view.row(t)
	if r.is_empty() or int(r[8]) & 1 != 0:
		t = int(_me.get("target", 0))
	if _sel_ami != 0 and _on_ally(sid):
		t = _sel_ami
	_order({"k": "skill", "s": sid, "t": t})


func m_inv() -> Array:
	return _me.get("inv", [])


func _count_prefix(inv: Array, k: String) -> int:
	var n := 0
	for s in inv:
		if s != null and str(s["id"]).begins_with(k):
			n += int(s["q"])
	return n


func _first_prefix(inv: Array, k: String) -> int:
	for i in inv.size():
		if inv[i] != null and str(inv[i]["id"]).begins_with(k):
			return i
	return -1


func _update_trade() -> void:
	var t: Dictionary = _me.get("echange", {})
	if t.is_empty():
		_trade_sig = ""
		if win_trade.visible:
			win_trade.visible = false
		return
	var sig := JSON.stringify(t)
	if sig == _trade_sig:
		return
	if _trade_sig == "":
		win_char.visible = true   # le sac ouvert, pour deposer des objets
		_inv_sig = ""
	_trade_sig = sig
	win_trade.visible = true
	for c in trade_box.get_children():
		c.queue_free()
	var other := str(t.get("avec", "?"))
	var help := UiTheme.label(Langue.m("ecran.1_glisse_des_objets_de_ton_sac") +
		(Langue.m("ecran.2_tu_confirmes_en_premier_puis", [other]) if bool(t.get("init", false)) \
		else Langue.m("ecran.2_confirme_en_premier_puis_toi", [other])), 13, UiTheme.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trade_box.add_child(help)
	var mine: Dictionary = t.get("moi", {})
	var his: Dictionary = t.get("lui", {})
	var cols := UiTheme.hbox(16)
	trade_box.add_child(cols)
	for side in [[Langue.m("ecran.mon_offre"), mine, true], [Langue.m("ecran.offre_de") + other, his, false]]:
		var v := UiTheme.vbox(6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(v)
		var d: Dictionary = side[1]
		var head := UiTheme.label(str(side[0]) + ("  ✔" if bool(d.get("ok", false)) else ""), 15,
			UiTheme.GOOD if bool(d.get("ok", false)) else UiTheme.TEXT)
		v.add_child(head)
		var g := GridContainer.new()
		g.columns = 5
		v.add_child(g)
		var its: Array = d.get("items", [])
		for i in RpgWorld.TRADE_MAX:
			var it = its[i] if i < its.size() else null
			var b := _slot_button(it, 46)
			if it != null:
				b.tooltip_text = RpgItemIcon.tooltip(it) + (Langue.m("ecran.clic_reprendre") if side[2] else "")
				if side[2]:
					var uid := int(it.get("uid", 0))
					b.pressed.connect(func() -> void: _send({"k": "trade_take", "u": uid}))
			elif side[2]:
				b.tooltip_text = Langue.m("ecran.glisse_ici_un_objet_de_ton_sac")
			if side[2]:
				b.set_drag_forwarding(Callable(),
					func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and data.has("inv"),
					func(_p: Vector2, data: Variant) -> void: _send({"k": "trade_put", "i": int(data["inv"])}))
			g.add_child(b)
		if side[2]:
			var h := UiTheme.hbox(6)
			v.add_child(h)
			h.add_child(UiTheme.label(Langue.m("ecran.or_2"), 14))
			var typed := _trade_gold.text if _trade_gold != null and is_instance_valid(_trade_gold) and _trade_gold.has_focus() else ""
			_trade_gold = LineEdit.new()
			_trade_gold.text = typed if typed != "" else str(int(d.get("or", 0)))
			_trade_gold.custom_minimum_size.x = 100
			_trade_gold.tooltip_text = Langue.m("ecran.tape_la_somme_puis_entree_ou")
			_trade_gold.text_submitted.connect(func(_t: String) -> void: _send_trade_gold())
			h.add_child(_trade_gold)
			if typed != "":
				_trade_gold.grab_focus.call_deferred()
				_trade_gold.caret_column = typed.length()
			h.add_child(UiTheme.label(Langue.m("ecran.j_ai_or", [int(_me.get("or", 0))]), 12, UiTheme.TEXT_DIM))
		else:
			v.add_child(UiTheme.label(Langue.m("ecran.or_3", [int(d.get("or", 0))]), 14, UiTheme.WARN))
	# confirmation : celui qui a propose d'abord, puis l'autre
	var init := bool(t.get("init", false))
	var i_ok := bool(mine.get("ok", false))
	var he_ok := bool(his.get("ok", false))
	var msg := ""
	var can := false
	if init:
		can = not i_ok
		msg = Langue.m("ecran.prepare_ton_offre_puis_confirme") if not i_ok else Langue.m("ecran.tu_as_confirme_doit_confirmer_a", [other])
	else:
		can = he_ok
		msg = Langue.m("ecran.attends_que_confirme_en_premier", [other]) if not he_ok else Langue.m("ecran.a_confirme_verifie_son_offre_et", [other])
	var ml := UiTheme.label(msg, 14, UiTheme.TEXT_DIM)
	ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trade_box.add_child(ml)
	var bh := UiTheme.hbox(10)
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	trade_box.add_child(bh)
	var okb := UiTheme.button(Langue.m("ecran.confirmer_l_echange"), func() -> void:
		if _send_trade_gold():
			_send({"k": "trade_ok"}), UiTheme.GOOD.darkened(0.2))
	okb.disabled = not can
	bh.add_child(okb)
	bh.add_child(UiTheme.button(Langue.m("ecran.annuler"), func() -> void: _send({"k": "trade_cancel"}), UiTheme.BAD.darkened(0.3)))


## Envoie la somme tapee si elle a change. Faux si elle est invalide.
func _send_trade_gold() -> bool:
	if _trade_gold == null or not is_instance_valid(_trade_gold):
		return true
	var txt := _trade_gold.text.strip_edges().replace(" ", "")
	if txt == "":
		txt = "0"
	if not txt.is_valid_int() or int(txt) < 0:
		_print(Langue.m("ecran.tape_un_nombre_de_pieces_d_or"), "warn")
		return false
	var cur := int(((_me.get("echange", {}) as Dictionary).get("moi", {}) as Dictionary).get("or", 0))
	if int(txt) == cur:
		return true
	if int(txt) > int(_me.get("or", 0)):
		_print(Langue.m("ecran.je_n_ai_que_pieces_d_or", [int(_me.get("or", 0))]), "warn")
		return false
	_send({"k": "trade_gold", "n": int(txt)})
	_trade_gold.release_focus()
	return true


func _update_windows() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not watch and not view.suit_la_souris():
		return   # un clic est en cours : on reconstruit apres (sinon le bouton disparait sous la souris)
	if get_viewport().gui_is_dragging():
		return
	_update_trade()
	if progs_dlg != null and progs_dlg.visible:
		_fill_progs()
	var sig := JSON.stringify([_me.get("inv"), _me.get("eq"), _me.get("st"), _me.get("str"), _me.get("int"), _me.get("points"), _me.get("niveau"),
		_me.get("quetes"), _me.get("stock"), _me.get("coffre"), _guilde_sig(true), MarcheUi.sig(self, false), MarcheUi.sig(self, true), _me.get("fam"), win_pet.visible, _me.get("or"), _me.get("dispo"), _me.get("pretes"), _npc, win_npc.visible, _suivi_sig(), win_recit.visible,
		_me.get("sp"), _me.get("maitrises"), _me.get("competences"), _alc_eq, _alc_tool, win_alc.visible,
		_me.get("metier"), _me.get("tenue"), _me.get("metier_pts"), _me.get("cours"),
		(_me.get("transport", {}) as Dictionary).get("cargo"), (_me.get("transport", {}) as Dictionary).get("type")])
	if sig == _inv_sig:
		return
	if _inv_sig == "":   # demande de tout refaire
		for win in [win_quests, win_npc, win_skills, win_alc, win_recit]:
			win.set_meta("sig", "")
	_inv_sig = sig
	if skills_btn != null:
		var ups := _ups_in(false, "") + _ups_in(true, "")
		skills_btn.text = Langue.m("ecran.competences_k") + ("  ▲%d" % ups if ups > 0 else "")
		skills_btn.add_theme_color_override("font_color", Color("69f0ae") if ups > 0 else UiTheme.TEXT)
	if win_char.visible:
		_fill_char()
	if win_pet.visible:
		_fill_pet()
	# chaque fenetre ne se refait que si ce qu'elle montre a change : en combat, l'usure, l'XP et l'or bougent sans arret
	var inv := m_inv()
	var bag: Array = inv.map(func(it: Variant) -> Variant: return [it["id"], it.get("q", 1), it.get("plus", 0)] if it != null else null)
	_refill(win_quests, [_me.get("quetes"), _me.get("dispo"), _me.get("pretes"), _me.get("niveau"), bag, _suivi_sig(), _ordre], [], _fill_quests)
	_refill(win_recit, [_recit, _me.get("quetes"), _ordre], [], _fill_recit)
	_fill_tracker()
	_refill(win_npc, [_npc, _npc_mots, _ordre, bag, _me.get("quetes"), _me.get("dispo"), _me.get("pretes"), _me.get("niveau"), _me.get("stock"), _me.get("coffre"), _guilde_sig(false), MarcheUi.sig(self, false), _me.get("or"),
		_me.get("sp"), _me.get("metier"), _me.get("tenue"), _me.get("metier_pts"), _me.get("cours"),
		_me.get("metier_niv"), (_me.get("transport", {}) as Dictionary).get("cargo"), (_me.get("transport", {}) as Dictionary).get("type"),
		(_me.get("cheval", {}) as Dictionary).get("id"), win_alc.visible], [_me.get("reparation"), _guilde_sig(true), MarcheUi.sig(self, true)], _fill_npc)
	_refill(win_skills, [_me.get("maitrises"), _me.get("competences"), _me.get("niveau")], [_me.get("sp")], _fill_skills)
	_refill(win_alc, [_alc_eq, _alc_tool, inv[_alc_eq] if _alc_eq >= 0 and _alc_eq < inv.size() else null,
		inv[_alc_tool] if _alc_tool >= 0 and _alc_tool < inv.size() else null,
		RpgWorld.POCHE.map(func(id: String) -> int: return RpgWorld.count_in(inv, id))], [], _fill_alc)


## Ce que la fenetre du maitre de guilde montre. points : avec ceux de la guilde, qui montent a chaque combat d'un membre.
func _guilde_sig(points: bool) -> Array:
	if not win_npc.visible or not RpgData.npc(_npc).get("guilde", false):
		return []
	var g: Dictionary = _me.get("guilde", {})
	if points:
		return [g, _me.get("guilde_attente"), _guilde_onglet]
	return [g.get("nom"), g.get("niveau"), g.get("stock"), g.get("coffre"), g.get("or"), _guilde_onglet, g.get("droits"),
		(g.get("membres", []) as Array).map(func(m: Array) -> Array: return m.slice(4)) if _guilde_onglet == "membres" else []]


## Refait une fenetre ouverte si main a change. later (moins important) attend que la souris ne soit plus dessus,
## pour ne pas fermer l'infobulle qu'on lit.
func _refill(win: Control, main: Array, later: Array, fill: Callable) -> void:
	if not win.visible:
		win.set_meta("sig", "")
		return
	var a := JSON.stringify(main)
	var b := JSON.stringify(later)
	if str(win.get_meta("sig", "")) == a:
		if str(win.get_meta("later", "")) == b:
			return
		var over := get_viewport().gui_get_hovered_control()
		if over != null and win.is_ancestor_of(over):
			_inv_sig = "-"   # on y revient a la prochaine vue
			return
	win.set_meta("sig", a)
	win.set_meta("later", b)
	fill.call()


## Cases du sac et de l'equipement : gardees d'une vue a l'autre (infobulle, glisser), refaites seulement si l'objet change.
static func _cell_key(it: Variant) -> String:
	return "%s/%d" % [it["id"], int(it.get("uid", 0))] if it != null else "vide"


## La case n convient deja : on met a jour son objet et son texte. false s'il faut la refaire.
func _keep_cell(grid: Container, n: int, key: String, it: Variant, tip: String) -> bool:
	if n >= grid.get_child_count() or str(grid.get_child(n).get_meta("key", "")) != key:
		return false
	var b: RpgTipButton = grid.get_child(n).get_meta("case")
	var now: Dictionary = it if it is Dictionary else {}
	if b.item != now:
		b.item = now
		(b.get_child(0) as RpgItemIcon).set_item(now)
	if b.tooltip_text != tip:
		b.tooltip_text = tip
	return true


func _put_cell(grid: Container, n: int, cell: Control, b: Button, key: String) -> void:
	cell.set_meta("key", key)
	cell.set_meta("case", b)
	if n < grid.get_child_count():
		var old := grid.get_child(n)
		grid.remove_child(old)
		old.queue_free()
	grid.add_child(cell)
	grid.move_child(cell, n)


## « Maitrise en retard de 5 niveaux : XP -50 %, SP +50 % », ou rien si ma plus haute maitrise est a mon niveau.
func _ecart_txt() -> String:
	var n := RpgData.ecart_maitrise(_me)
	if n == 0:
		return ""
	var ec := RpgData.effet_ecart(_me)
	return Langue.m("ecran.ecart_maitrise_1" if n == 1 else "ecran.ecart_maitrise", [n, roundi((1.0 - float(ec[0])) * 100.0), roundi((float(ec[1]) - 1.0) * 100.0)])


func _fill_skills() -> void:
	for c in skills_box.get_children():
		c.queue_free()
	var sp := int(_me.get("sp", 0))
	var lvl := int(_me.get("niveau", 1))
	var mast: Dictionary = _me.get("maitrises", {})
	var known: Dictionary = _me.get("competences", {})
	var arbres := RpgData.section("arbres")
	if _ecart_txt() != "":
		skills_box.add_child(UiTheme.label(_ecart_txt(), 14, UiTheme.WARN))
		var aide := UiTheme.label(Langue.m("ecran.ecart_maitrise_aide"), 13, UiTheme.TEXT_DIM)
		aide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		aide.custom_minimum_size.x = 520
		skills_box.add_child(aide)
	# onglets : Armes / Magie
	var tabs_h := UiTheme.hbox(4)
	skills_box.add_child(tabs_h)
	for cat in [["armes", Langue.m("ecran.armes")], ["magie", Langue.m("ecran.magie")]]:
		var cc: String = cat[0]
		var tb := UiTheme.button(str(cat[1]) + ("  ▲" if _ups_in(cc == "magie", "") > 0 else ""), func() -> void:
			_sk_cat = cc
			_sk_tree = ""
			_inv_sig = "", UiTheme.ACCENT if _sk_cat == cc else UiTheme.PANEL_LIGHT)
		tb.custom_minimum_size.x = 120
		tabs_h.add_child(tb)
	var trees: Array = []
	for a in arbres:
		if bool(arbres[a].get("magie", false)) == (_sk_cat == "magie"):
			trees.append(a)
	if not trees.has(_sk_tree):
		_sk_tree = str(trees[0])
	# sous-onglets : une maitrise par onglet
	var sub := HFlowContainer.new()
	skills_box.add_child(sub)
	for a in trees:
		var aa: String = a
		var col := Color(str(arbres[a]["couleur"]))
		var sb := UiTheme.button("%s  %d%s" % [arbres[a]["label"], int(mast.get(a, 0)), "  ▲" if _ups_in(false, aa) > 0 else ""], func() -> void:
			_sk_tree = aa
			_inv_sig = "", col.darkened(0.25) if _sk_tree == aa else col.darkened(0.7))
		sb.add_theme_font_size_override("font_size", 13)
		sub.add_child(sb)
	# en-tete de la maitrise
	var tree: Dictionary = arbres[_sk_tree]
	var n := int(mast.get(_sk_tree, 0))
	var head := UiTheme.panel(Color(Color(str(tree["couleur"])), 0.22), 8)
	skills_box.add_child(head)
	var hh := UiTheme.hbox(10)
	head.add_child(hh)
	hh.add_child(_skill_icon("arbre:" + _sk_tree, 48, true, false))
	var armes: Array = tree.get("armes", [])
	var ht := UiTheme.label(Langue.m("ecran.maitrise", [tree["label"], (Langue.m("ecran.arme") + ", ".join(armes.map(func(x) -> String:
		return str(RpgData.weapon_kind(str(x)).get("label", x))))) if not armes.is_empty() else Langue.m("ecran.magie_aucune_arme_necessaire")]), 15)
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(ht)
	var lv := UiTheme.label(Langue.m("ecran.niv_2", [n]), 22, UiTheme.WARN)
	hh.add_child(lv)
	var cost := RpgData.sp_mastery(n)
	var tt: String = _sk_tree
	var up := UiTheme.button("▲", func() -> void:
		if _send({"k": "mastery_up", "a": tt}) == "":
			_play("research", -8.0), UiTheme.GOOD.darkened(0.2))
	up.custom_minimum_size = Vector2(44, 44)
	up.disabled = sp < cost or n >= lvl
	up.tooltip_text = Langue.m("ecran.monter_la_maitrise_au_niveau_sp", [n + 1, cost]) + (Langue.m("ecran.une_maitrise_ne_depasse_pas_mon") if n >= lvl else "")
	hh.add_child(up)
	# grille des competences : une ligne par palier de maitrise
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var gp := UiTheme.panel(Color(0, 0, 0, 0.3), 10)
	skills_box.add_child(gp)
	gp.add_child(grid)
	var detail := UiTheme.label(Langue.m("ecran.clique_sur_une_competence_pour"), 13, UiTheme.TEXT_DIM)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(520, 60)
	var tree_skills: Array = []
	for sid in RpgData.section("competences"):
		if str(RpgData.skill(sid)["arbre"]) == _sk_tree:
			tree_skills.append(sid)
	var order := tree_skills.duplicate()   # a maitrise egale : l'ordre des regles (l'impregnation en premier)
	tree_skills.sort_custom(func(a, b) -> bool:
		var ma := int(RpgData.skill(a)["maitrise"])
		var mb := int(RpgData.skill(b)["maitrise"])
		return ma < mb or (ma == mb and order.find(a) < order.find(b)))
	for sid in tree_skills:
		var d := RpgData.skill(sid)
		var has := known.has(sid)
		var rank := RpgWorld.rank_of(_me, sid)
		var rmax := int(d.get("rangs", 1))
		var open := n >= RpgWorld.rank_mastery(d, rank + 1) and rank < rmax
		var ib := _skill_icon(sid, 60, has or open, has)
		if RpgWorld.can_learn(_me, sid) == "":
			# ameliorable maintenant (maitrise et SP suffisants) : cadre et fleche verts
			ib.add_theme_stylebox_override("normal", UiTheme.box(Color(0.15, 0.45, 0.2, 0.55), 6, 3, Color("69f0ae")))
			var upl := UiTheme.label("▲", 16, Color("69f0ae"))
			upl.position = Vector2(4, 0)
			upl.add_theme_color_override("font_outline_color", Color.BLACK)
			upl.add_theme_constant_override("outline_size", 4)
			upl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ib.add_child(upl)
		var info := "%s%s\n%s\n%s" % [d["label"], (Langue.m("ecran.rang", [rank, rmax])) if has else "", d.get("desc", ""),
			(Langue.m("ecran.toujours_active") if str(d["type"]) == "passif" else
			Langue.m("ecran.mana_recharge_s", [int(RpgWorld.skill_mana(_me, sid) if has else float(d["mana"])), str(d["recharge"])]))]
		if str(d["type"]) == "buff" and _on_ally(sid):
			info += "\n" + Langue.m("ecran.sur_moi_ou_sur_un_allie")
		if rank >= rmax:
			info += Langue.m("ecran.rang_maximum")
		elif not open:
			info += Langue.m("ecran.il_faut_la_maitrise_au_niveau", [Langue.m("ecran.rang_2", [(rank + 1)]) if has else Langue.m("ecran.pour_l_apprendre"), RpgWorld.rank_mastery(d, rank + 1)])
		elif has:
			info += Langue.m("ecran.rang_20_de_puissance_sp_clic", [rank + 1, RpgWorld.rank_sp(d, rank + 1), roundi(RpgData.num("progression", "rang_puissance", 0.2) * 100.0)])
		else:
			info += Langue.m("ecran.apprendre_sp_clic", [RpgWorld.rank_sp(d, 1)])
		ib.tooltip_text = info
		var ss: String = sid
		if has and str(d["type"]) != "passif":
			ib.tooltip_text += Langue.m("ecran.glisse_la_sur_la_barre_du_bas")
			ib.set_drag_forwarding(func(_p: Vector2) -> Variant:
				var hs := {"t": "skill", "id": ss}
				ib.set_drag_preview(_drag_preview(hs))
				return {"hot": hs}, Callable(), Callable())
		var txt := info
		ib.mouse_entered.connect(func() -> void: detail.text = Langue.lire(txt).replace("\n", " — "))
		ib.pressed.connect(func() -> void:
			detail.text = Langue.lire(txt).replace("\n", " — ")
			if open and _send({"k": "learn", "s": ss}) == "":
				_play("victory", -10.0))
		grid.add_child(ib)
	skills_box.add_child(detail)
	var total := 0
	for a in mast:
		total += int(mast[a])
	var foot := UiTheme.hbox(10)
	skills_box.add_child(foot)
	var f1 := UiTheme.label(Langue.m("ecran.points_de_competence_sp", [sp]), 15, Color("80deea"))
	f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(f1)
	foot.add_child(UiTheme.label(Langue.m("ecran.total_des_maitrises", [total, int(RpgData.num("progression", "maitrise_totale", 300))]), 15, UiTheme.WARN))


## Nombre de competences ameliorables maintenant : dans une maitrise (tree), ou dans la famille Armes / Magie.
func _ups_in(magic: bool, tree: String) -> int:
	var arbres := RpgData.section("arbres")
	var n := 0
	for sid in RpgData.section("competences"):
		var a := str(RpgData.skill(sid)["arbre"])
		if (tree != "" and a != tree) or (tree == "" and bool(arbres.get(a, {}).get("magie", false)) != magic):
			continue
		if RpgWorld.can_learn(_me, sid) == "":
			n += 1
	return n


## Icone de competence (ou de maitrise si id commence par "arbre:") : image assets/rpg/competences/<id>.png
## (ou assets/rpg/arbres/<id>.png), sinon carre de la couleur de l'arbre avec les initiales.
func _skill_icon(id: String, px: int, lit: bool, learned: bool, rang := true) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(px, px)
	b.focus_mode = Control.FOCUS_NONE
	var is_tree := id.begins_with("arbre:")
	var key := id.trim_prefix("arbre:")
	var d := {} if is_tree else RpgData.skill(key)
	var tree_id := key if is_tree else str(d.get("arbre", ""))
	var col := Color(str(RpgData.section("arbres").get(tree_id, {}).get("couleur", "#888888")))
	var path := "res://assets/rpg/%s/%s.png" % ["arbres" if is_tree else "competences", key]
	var dim := Color(1, 1, 1) if lit else Color(0.35, 0.35, 0.35)
	b.add_theme_stylebox_override("normal", UiTheme.box(col.darkened(0.55) if lit else Color(0.1, 0.1, 0.12), 6, 2,
		Color("ffd740") if learned else col.darkened(0.2)))
	b.add_theme_stylebox_override("hover", UiTheme.box(col.darkened(0.3), 6, 2, Color.WHITE))
	b.add_theme_stylebox_override("pressed", UiTheme.box(col.darkened(0.2), 6, 2, Color.WHITE))
	if ResourceLoader.exists(path):
		var tr := TextureRect.new()
		tr.texture = load(path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 3
		tr.offset_top = 3
		tr.offset_right = -3
		tr.offset_bottom = -3
		tr.modulate = dim
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)
	else:
		var words := Langue.lire(str(RpgData.section("arbres")[tree_id]["label"]) if is_tree else str(d.get("label", "?"))).split(" ")
		var ini := ""
		for wd in words:
			if wd.length() > 2 and ini.length() < 2:
				ini += wd.left(1).to_upper()
		var l := UiTheme.label(ini, int(px * 0.36), Color(col.lightened(0.5), 1.0) * dim)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
	if not is_tree and rang:
		var rk := RpgWorld.rank_of(_me, key)
		var badge := UiTheme.label(("%d/%d" % [rk, int(d.get("rangs", 1))]) if learned else ("M%d" % int(d.get("maitrise", 1))), 11,
			Color("ffd740") if learned else UiTheme.TEXT_DIM)
		badge.position = Vector2(px - 30, px - 17)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_color_override("font_outline_color", Color.BLACK)
		badge.add_theme_constant_override("outline_size", 3)
		b.add_child(badge)
	return b

## Mes stats completes (niveau, force, intelligence et tout l'equipement porte), comme dans Silkroad.
func _stat_lines(st: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var f := func(k: String) -> float: return float(st.get(k, 0.0))
	var lv := int(_me.get("niveau", 1))
	out.append(Langue.m("ecran.attaque_physique", [roundi(f.call("phys") * 0.9), roundi(f.call("phys") * 1.1)]))
	out.append(Langue.m("ecran.attaque_magique", [roundi(f.call("mag") * 0.9), roundi(f.call("mag") * 1.1)]))
	out.append(Langue.m("ecran.defense_physique_magique", [roundi(f.call("def_phys")), roundi(f.call("def_mag"))]))
	out.append(Langue.m("ecran.absorption_physique_magique", [f.call("abs_phys"), f.call("abs_mag")]))
	# contre un monstre de mon niveau (parade d'un monstre : taux_base + niveau)
	var hit := 1.0 - RpgWorld.dodge_chance(RpgData.num("stats", "esquive"), RpgData.num("stats", "taux_base") + lv, f.call("taux_attaque"))
	out.append(Langue.m("ecran.taux_d_attaque_touche_a_mon", [roundi(f.call("taux_attaque")), roundi(hit * 100.0)]))
	out.append(Langue.m("ecran.taux_de_parade_esquive_a_mon", [roundi(f.call("parade")),
		RpgWorld.dodge_chance(f.call("esquive"), f.call("parade"), RpgWorld.mob_rate(lv)) * 100.0]))
	out.append(Langue.m("ecran.critique_blocage", [f.call("critique") * 100.0, f.call("blocage") * 100.0]))
	out.append(Langue.m("ecran.distance_d_attaque_un_coup", [roundi(f.call("portee")), str(snappedf(f.call("cadence"), 0.01))]))
	if f.call("crit_parade") > 0.0:
		out.append(Langue.m("ecran.resistance_aux_critiques", [roundi(f.call("crit_parade"))]))
	var res: PackedStringArray = []
	for el in RpgWorld.RESISTANCES:
		var v: float = f.call(RpgWorld.RESISTANCES[el])
		if v > 0.0:
			res.append("%s %d %%" % [el, roundi(v)])
	if not res.is_empty():
		out.append(Langue.m("ecran.resistances") + ", ".join(res))
	return out


func _slot_button(it, size_px := 54.0) -> Button:
	var b := RpgTipButton.new()
	b.item = it if it is Dictionary else {}
	b.custom_minimum_size = Vector2(size_px, size_px)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.35), 6, 2, Color(1, 1, 1, 0.12)))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color(1, 1, 1, 0.12), 6, 2, Color(1, 1, 1, 0.4)))
	var icon := RpgItemIcon.new(it if it is Dictionary else {})
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(icon)
	return b


func _fill_char() -> void:
	var n := 0
	var eq: Dictionary = _me.get("eq", {})
	var labels: Dictionary = RpgData.rules().get("emplacements_labels", {})
	for slot in RpgData.rules().get("emplacements", []):
		var it = eq.get(slot, null)
		var tip := (RpgItemIcon.tooltip(it) + Langue.m("ecran.clic_enlever_glisser_vers_une")) if it != null else str(labels.get(slot, slot))
		n += 1
		if _keep_cell(eq_grid, n - 1, _cell_key(it), it, tip):
			continue
		var v := UiTheme.vbox(0)
		var b := _slot_button(it, 50)
		b.tooltip_text = tip
		var s: String = slot
		b.pressed.connect(func() -> void: _send({"k": "unequip", "slot": s}))
		var has_it: bool = it != null
		b.set_drag_forwarding(
			func(_p: Vector2) -> Variant:
				if not has_it:
					return null
				b.set_drag_preview(_drag_preview({"t": "item", "id": str(it["id"])}))
				return {"eq": s},
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and data.has("inv"),
			func(_p: Vector2, data: Variant) -> void:
				if _send({"k": "equip", "i": int(data["inv"]), "slot": s}) == "":
					_play("ui_snap", -8.0))
		v.add_child(b)
		var l := UiTheme.label(str(labels.get(slot, slot)), 10, UiTheme.TEXT_DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 60
		l.clip_text = true
		v.add_child(l)
		_put_cell(eq_grid, n - 1, v, b, _cell_key(it))
	_fill_stats()
	_fill_bag()


## Ce que mon équipement porté ajoute à STR ou à INT.
func _stat_portee(k: String) -> int:
	var n := 0
	for sl in (_me.get("eq", {}) as Dictionary).values():
		n += int((sl.get("opt", {}) as Dictionary).get(k, 0))
	return n


## Le petit « + » à côté de STR ou de INT : un clic pose un point.
func _plus(k: String) -> Button:
	var b := UiTheme.button("+", func() -> void:
		if _send({"k": "stat", "s": k, "n": 1}) == "":
			_play("ui_snap", -10.0), UiTheme.GOOD.darkened(0.25))
	for etat in ["normal", "hover", "pressed"]:
		var s: StyleBoxFlat = b.get_theme_stylebox(etat)
		s.set_content_margin_all(0)
		s.set_corner_radius_all(4)
	b.custom_minimum_size = Vector2(20, 20)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 15)
	b.tooltip_text = Langue.m("ecran.plus_str" if k == "str" else "ecran.plus_int")
	return b


func _fill_stats() -> void:
	var st: Dictionary = _me.get("st", {})
	var sig := JSON.stringify([st, _me.get("points"), _me.get("str"), _me.get("int")])
	if str(stats_box.get_meta("sig", "")) == sig:
		return
	stats_box.set_meta("sig", sig)
	for c in stats_box.get_children():
		c.queue_free()
	var pts := int(_me.get("points", 0))
	for k in ["str", "int"]:
		var h := UiTheme.hbox(6)
		stats_box.add_child(h)
		var eqb := _stat_portee(k)
		var l := UiTheme.label("%s : %d%s" % [Langue.m("ecran.str_force") if k == "str" else Langue.m("ecran.int_intelligence"), int(_me[k]) + eqb,
			("  (+%d)" % eqb) if eqb > 0 else ""], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if pts > 0:
			h.add_child(_plus(k))
	if pts > 0:
		stats_box.add_child(UiTheme.label(Langue.m("ecran.point_s_a_repartir", [pts]), 14, UiTheme.WARN))
	for line in _stat_lines(st):
		stats_box.add_child(UiTheme.label(line, 13, UiTheme.TEXT_DIM))


## Le sac de mon familier : memes gestes que le mien (glisser, Ctrl + clic pour separer), un clic reprend l'objet.
func _open_pet() -> void:
	win_pet.visible = true
	win_char.visible = true
	win_pet.move_to_front()
	_inv_sig = ""
	_play("ui_open", -8.0)


## Touche F : ouvre ou ferme le sac de mon familier.
func _toggle_pet() -> void:
	if win_pet.visible:
		win_pet.visible = false
	elif (_me.get("fam", {}) as Dictionary).is_empty():
		_print(Langue.m("jeu.mon_familier_n_est_pas_la"), "warn")
	else:
		_open_pet()


func _pet_sac() -> Array:
	return (_me.get("fam", {}) as Dictionary).get("sac", [])


func _fill_pet() -> void:
	var f: Dictionary = _me.get("fam", {})
	if f.is_empty():   # il est parti se reposer
		win_pet.visible = false
		return
	var d: Dictionary = RpgData.section("familiers").get(str(f.get("type", "")), {})
	(win_pet.get_meta("title") as Label).text = Langue.m("ecran.sac_de_mon_familier", [d.get("label", "")])
	pet_check.visible = float(d.get("portee", 0)) > 0.0   # la luciole ne ramasse rien
	pet_check.set_pressed_no_signal(bool(f.get("garde", false)))
	var sac := _pet_sac()
	for i in sac.size():
		var it = sac[i]
		var tip := ""
		if it != null:
			tip = RpgItemIcon.tooltip(it) + Langue.m("ecran.clic_reprendre_au_familier") + Langue.m("ecran.glisser_sur_une_autre_case")
			if int(it.get("q", 1)) > 1:
				tip += Langue.m("ecran.ctrl_clic_separer_la_pile")
		var key := _cell_key(it)
		if _keep_cell(pet_grid, i, key, it, tip):
			continue
		var b := _slot_button(it, 50)
		b.tooltip_text = tip
		var idx := i
		b.set_drag_forwarding(
			func(_p: Vector2) -> Variant:
				if idx >= _pet_sac().size() or _pet_sac()[idx] == null:
					return null
				_dragged = true
				b.set_drag_preview(_drag_preview({"t": "item", "id": str(_pet_sac()[idx]["id"])}))
				return {"fam": idx},
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and (data.has("inv") or data.has("fam")),
			func(_p: Vector2, data: Variant) -> void:
				if data.has("fam"):
					_send({"k": "pet_move", "a": int(data["fam"]), "b": idx})
				else:
					_send({"k": "pet_put", "i": int(data["inv"]), "to": idx})
				_play("ui_snap", -10.0))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if not (ev is InputEventMouseButton) or ev.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				return
			if ev.pressed:
				_dragged = false
			elif not _dragged and idx < _pet_sac().size() and _pet_sac()[idx] != null:
				if ev.ctrl_pressed:
					_ask_split(idx, true)
				elif _send({"k": "pet_take", "i": idx}) == "":
					_play("ui_snap", -8.0))
		_put_cell(pet_grid, i, b, b, key)


func _fill_bag() -> void:
	var inv: Array = m_inv()
	var shop := win_npc.visible and RpgData.npc(_npc).has("vend")
	var stock := _coffre_ouvert()
	for i in inv.size():
		var it = inv[i]
		var pk := i - RpgWorld.bag_places()   # case de la sacoche d'alchimie (0 ou plus)
		if pk >= RpgWorld.POCHE.size():
			continue
		var tip := ""
		if it != null:
			var price := RpgWorld.sell_price(it)
			var ity := str(RpgData.item(str(it["id"])).get("type", ""))
			var is_elixir := ity in ["elixir", "tablette"]
			var to_alc := win_alc.visible and (is_elixir or ity in ["arme", "armure", "bijou"])
			tip = RpgItemIcon.tooltip(it, price if shop else -1) + Langue.m("ecran.clic_utiliser_equiper") + \
				(Langue.m("ecran.clic_droit_vendre") if shop else (Langue.m("ecran.clic_droit_ranger_dans_le") if stock else \
				Langue.m("ecran.clic_droit_donner_au_familier") if win_pet.visible else \
				(Langue.m("ecran.clic_droit_mettre_dans_l") if to_alc or is_elixir else \
				(Langue.m("ecran.clic_droit_casser_donne_des") if _breakable(it) else ""))))
			tip += Langue.m("ecran.glisser_vers_la_barre_du_bas") + (Langue.m("ecran.ou_sur_le_marchand_pour_vendre") if shop else "")
			tip += Langue.m("ecran.glisser_sur_une_autre_case")
			if int(it.get("q", 1)) > 1:
				tip += Langue.m("ecran.ctrl_clic_separer_la_pile")
		elif pk >= 0:
			tip = Langue.m("ecran.case_reservee", [RpgData.label(RpgWorld.POCHE[pk])])
		var lit := i == _alc_eq or i == _alc_tool
		var grid := poche_grid if pk >= 0 else inv_grid
		var at := pk if pk >= 0 else i
		var key := _cell_key(it) + (" alchimie" if lit else "")
		if _keep_cell(grid, at, key, it, tip):
			continue
		var b := _slot_button(it)
		b.tooltip_text = tip
		if it != null and str(RpgData.item(str(it["id"])).get("type", "")) == "potion":
			_add_recharge(b, "potion", float(RpgData.item(str(it["id"])).get("recharge", 1.0)), str(it["id"]))
		if lit:
			b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.6, 0.3, 0.9, 0.5), 6, 2, Color.WHITE))
		var idx := i   # l'objet se relit dans le sac au moment du clic : la case reste, le sac change
		b.set_drag_forwarding(
			func(_p: Vector2) -> Variant:
				if m_inv()[idx] == null:
					return null
				_dragged = true
				var hs := {"t": "item", "id": str(m_inv()[idx]["id"])}
				b.set_drag_preview(_drag_preview(hs))
				return {"hot": hs, "inv": idx},
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and (data.has("inv") or data.has("eq") or data.has("stock") or data.has("fam")),
			func(_p: Vector2, data: Variant) -> void:
				if data.has("stock"):
					_coffre_send({"k": "stock_take", "i": int(data["stock"])}, data)
				elif data.has("fam"):
					_send({"k": "pet_take", "i": int(data["fam"]), "to": idx})
				elif data.has("eq"):
					_send({"k": "unequip", "slot": str(data["eq"]), "to": idx})
				else:
					_send({"k": "inv_move", "a": int(data["inv"]), "b": idx})
				_play("ui_snap", -10.0))
		b.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				_dragged = false
			if ev is InputEventMouseButton and m_inv()[idx] != null and (ev.pressed or ev.button_index == MOUSE_BUTTON_LEFT):
				if ev.button_index == MOUSE_BUTTON_LEFT:
					if ev.pressed or _dragged:
						return
					if ev.ctrl_pressed:
						_ask_split(idx)
					elif not _potion_attend(str(m_inv()[idx]["id"])) and not ParcheminsUi.lire(self, idx) and _send({"k": "use", "i": idx}) == "":
						_play("ui_snap", -8.0)
				elif ev.button_index == MOUSE_BUTTON_RIGHT:
					if not (_me.get("echange", {}) as Dictionary).is_empty():
						_send({"k": "trade_put", "i": idx})
					elif win_npc.visible and RpgData.npc(_npc).has("vend"):
						_ask_sell(idx)
					elif _coffre_ouvert():
						_coffre_send({"k": "stock_put", "i": idx})
					elif win_pet.visible:
						if _send({"k": "pet_put", "i": idx}) == "":
							_play("ui_snap", -8.0)
					elif _alc_put(idx, str(RpgData.item(str(m_inv()[idx]["id"])).get("type", "")) in ["elixir", "tablette"] or win_alc.visible):
						pass
					elif _breakable(m_inv()[idx]):
						_ask_break(idx))
		if pk >= 0:
			b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.25, 0.15, 0.35, 0.45), 6, 2, Color(0.8, 0.6, 1, 0.35)))
			if it == null:
				var ghost := RpgItemIcon.new({"id": RpgWorld.POCHE[pk], "q": 1})
				ghost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				ghost.modulate = Color(1, 1, 1, 0.25)
				ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_child(ghost)
		_put_cell(grid, at, b, b, key)


## Compteur de l'étape en cours ("" quand il n'y a rien à compter).
func _quest_progress_text(q: String, _st: Dictionary) -> String:
	var s: Dictionary = (_me.get("suivi", {}) as Dictionary).get(q, {})
	if s.is_empty() or int(s.get("sur", 1)) <= 1 or (_me.get("pretes", []) as Array).has(q):
		return ""
	return "%d / %d" % [int(s["n"]), int(s["sur"])]


## Ce qui change dans le suivi des quêtes, sans le chronomètre ni les positions (ils bougent sans arrêt).
func _suivi_sig() -> Array:
	var out: Array = []
	var suivi: Dictionary = _me.get("suivi", {})
	for q in suivi:
		out.append([q, suivi[q].get("n"), suivi[q].get("suit"), suivi[q].has("reste")])
	return out


## Ce qu'il faut faire maintenant pour cette quête.
func _quest_now(q: String) -> String:
	if (_me.get("pretes", []) as Array).has(q):
		return Langue.m("ecran.va_voir_qui", [RpgData.label(RpgQuetes.receveur(q))])
	var o := RpgQuetes.objectif(q, (_me.get("quetes", {}) as Dictionary).get(q, {}))
	return str(o.get("texte", RpgData.quest(q).get("texte", "")))


## La même chose avec son compteur : « → Battre 8 crapouilles  3 / 8 ».
func _quest_todo(q: String) -> String:
	var prog := _quest_progress_text(q, {})
	return "→ " + _quest_now(q) + ("  " + prog if prog != "" else "")


## Le nom d'une quête dans une liste : « • Pim s'est perdu », puis « ✓ Pim s'est perdu  (3/3) » quand toutes les étapes sont faites.
func _quest_title(q: String, done: bool) -> String:
	var n := (RpgData.quest(q).get("etapes", []) as Array).size()
	return ("✓ " if done else "• ") + RpgData.label(q) + ("  (%d/%d)" % [n, n] if done and n > 0 else "")


## Ce qu'on a fait, pour une quête finie qui n'a pas d'étapes : « ✓ Battre 30 loupiots  30 / 30 ».
func _quest_done_line(q: String) -> String:
	var o: Dictionary = RpgData.quest(q).get("objectif", {})
	var n := RpgQuetes.besoin(o)
	return "✓ " + str(o.get("texte", "")) + ("  %d / %d" % [n, n] if n > 1 else "")


## Un petit cadre par quête : son nom en haut et, dessous, un peu décalé, tout ce qui la concerne. Renvoie la boîte du dessous.
func _quest_card(box: Control, q: String, done: bool, taille: int, large: float) -> VBoxContainer:
	var cadre := UiTheme.panel()
	cadre.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.05), 6, 5, Color(UiTheme.GOOD if done else UiTheme.TEXT, 0.3)))
	box.add_child(cadre)
	var v := UiTheme.vbox(2)
	cadre.add_child(v)
	_quest_line(v, _quest_title(q, done), taille, UiTheme.GOOD if done else UiTheme.TEXT, large - 12.0)
	var decale := MarginContainer.new()
	decale.add_theme_constant_override("margin_left", 10)
	v.add_child(decale)
	var dedans := UiTheme.vbox(2)
	dedans.set_meta("large", large - 22.0)
	decale.add_child(dedans)
	return dedans


## Une ligne de texte qui passe à la ligne ; sans largeur donnée, celle de sa boîte.
func _quest_line(box: Control, txt: String, taille: int, col: Color, large := 0.0) -> Label:
	var l := UiTheme.label(txt, taille, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = large if large > 0.0 else float(box.get_meta("large", 380.0))
	box.add_child(l)
	return l


func _quest_chrono(box: Control, q: String, taille: int) -> void:
	if (_me.get("suivi", {}) as Dictionary).get(q, {}).has("reste"):
		var l := UiTheme.label("", taille, UiTheme.BAD)
		box.add_child(l)
		_chronos.append([q, l])
		_update_chronos()


func _update_chronos() -> void:
	_chronos = _chronos.filter(func(c: Array) -> bool: return is_instance_valid(c[1]) and not c[1].is_queued_for_deletion())
	for c in _chronos:
		var reste := int((_me.get("suivi", {}) as Dictionary).get(c[0], {}).get("reste", 0))
		(c[1] as Label).text = Langue.m("ecran.temps_restant", ["%d:%02d" % [reste / 60, reste % 60]])


## La question ou l'énigme de l'étape en cours, avec ses réponses.
func _quest_choice(box: Control, q: String) -> void:
	var o := RpgQuetes.objectif(q, (_me.get("quetes", {}) as Dictionary).get(q, {}))
	if str(o.get("k", "")) != "choix" or (_me.get("pretes", []) as Array).has(q):
		return
	if o.has("aide"):
		_quest_line(box, str(o["aide"]), 13, UiTheme.TEXT_DIM)
	var l: Array = o["choix"]
	var pris: Array = _ordre.get(q, [])
	var rang := range(l.size())
	if o.get("ordre", false):
		_quest_line(box, Langue.m("ecran.dans_l_ordre"), 13, UiTheme.TEXT)
		for i in pris.size():
			_quest_line(box, "%d. %s" % [i + 1, l[pris[i]]["texte"]], 14, UiTheme.GOOD)
		var hasard := RandomNumberGenerator.new()   # mélangées, mais toujours pareil pour une quête
		hasard.seed = hash(q)
		for i in range(rang.size() - 1, 0, -1):
			var j := hasard.randi_range(0, i)
			var t: int = rang[i]
			rang[i] = rang[j]
			rang[j] = t
		if rang == range(l.size()):
			rang.reverse()
	for i: int in rang:
		if pris.has(i):
			continue
		var b := UiTheme.button(str(l[i]["texte"]), func() -> void: _quest_answer(q, i, l.size() if o.get("ordre", false) else 0), UiTheme.ACCENT)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = box.get_meta("large", 380.0)
		b.focus_mode = Control.FOCUS_NONE
		box.add_child(b)
	if not pris.is_empty():
		box.add_child(UiTheme.button(Langue.m("ecran.reprendre_au_debut"), func() -> void:
			_ordre.erase(q)
			_inv_sig = "", UiTheme.PANEL_LIGHT))


func _quest_answer(q: String, i: int, combien: int) -> void:
	_inv_sig = ""
	if combien == 0:
		_send({"k": "quest_choix", "q": q, "c": i})
		return
	var pris: Array = _ordre.get(q, []) + [i]
	_ordre[q] = pris
	if pris.size() == combien:
		_ordre.erase(q)
		_send({"k": "quest_choix", "q": q, "c": pris})


## Les répliques à lire, puis ce qu'il faut faire ensuite.
func _quest_story(box: Control, mots: Array) -> void:
	var suite: Array = []
	for m in mots:
		var q := str(m[0])
		_quest_line(box, RpgData.label(q), 15, UiTheme.WARN)
		_quest_line(box, str(m[1]), 15, UiTheme.TEXT)
		if not suite.has(q):
			suite.append(q)
	for q: String in suite:
		if str((_me.get("quetes", {}) as Dictionary).get(q, {}).get("etat", "")) == "en_cours":
			_quest_line(box, "→ " + _quest_now(q), 14, UiTheme.GOOD)
			_quest_chrono(box, q, 13)
			_quest_choice(box, q)


func _fill_recit() -> void:
	for c in recit_box.get_children():
		c.queue_free()
	_quest_story(recit_box, _recit)
	recit_box.add_child(UiTheme.button(Langue.m("ecran.fermer"), func() -> void: win_recit.visible = false, UiTheme.PANEL_LIGHT))


## Les étapes déjà faites à montrer dans le suivi : {quête : ["✓ …"]}. S'il n'y a pas la place pour toutes, les plus anciennes restent dans la fenêtre des quêtes.
func _quest_done_steps(qs: Dictionary, combien: int) -> Dictionary:
	var place := int(_tracker_height() / 18.0) - 2
	var out := {}
	var reste := {}
	for q in qs:
		if str(qs[q].get("etat", "")) != "en_cours" or reste.size() >= combien:
			continue
		var etapes: Array = RpgData.quest(q).get("etapes", [])
		reste[q] = etapes.slice(0, int(qs[q].get("e", 0)))
		out[q] = []
		place -= 5
	while reste.values().any(func(l: Array) -> bool: return not l.is_empty()):
		for q in reste:   # une de plus pour chaque quête, en partant de la dernière faite
			if (reste[q] as Array).is_empty():
				continue
			var t := "✓ " + str((reste[q] as Array).pop_back().get("texte", ""))
			place -= 1 + Langue.lire(t).length() / 40
			if place < 0:
				return out
			(out[q] as Array).push_front(t)
	return out


## La hauteur libre sous les boutons, pour le suivi des quêtes.
func _tracker_height() -> float:
	return get_viewport_rect().size.y - maxf(tracker.global_position.y, 370.0)


func _fill_tracker() -> void:
	for c in tracker.get_children():
		c.queue_free()
	var qs: Dictionary = _me.get("quetes", {})
	var ready: Array = _me.get("pretes", [])
	var n := 0
	tracker.add_child(UiTheme.label(Langue.m("ecran.quetes_en_cours"), 13, UiTheme.WARN))
	var combien := clampi(int(_tracker_height() / 80.0), 3, 7)   # les autres sont dans la fenêtre des quêtes
	var faites := _quest_done_steps(qs, combien)
	for q in qs:
		if str(qs[q].get("etat", "")) != "en_cours":
			continue
		n += 1
		if n > combien:
			continue
		var done := ready.has(q)
		var etapes: Array = RpgData.quest(q).get("etapes", [])
		var b := _quest_card(tracker, q, done, 12, 244.0)
		if not etapes.is_empty() and not done:
			b.add_child(UiTheme.label(Langue.m("ecran.etape_sur", [int(qs[q].get("e", 0)) + 1, etapes.size()]), 11, UiTheme.WARN))
		if etapes.is_empty() and done:
			_quest_line(b, _quest_done_line(q), 11, UiTheme.TEXT_DIM)
		for t: String in faites.get(q, []):
			_quest_line(b, t, 11, UiTheme.TEXT_DIM)
		_quest_line(b, _quest_todo(q), 11, UiTheme.GOOD)
		_quest_chrono(b, q, 12)
	if n > combien:
		tracker.add_child(UiTheme.label(Langue.m("ecran.et_autres_quetes", [n - combien]), 11, UiTheme.TEXT_DIM))
	if n == 0:
		tracker.add_child(UiTheme.label(Langue.m("ecran.aucune_va_voir_le_maitre_des"), 11, UiTheme.TEXT_DIM))


func _fill_quests() -> void:
	for c in quests_box.get_children():
		c.queue_free()
	var qs: Dictionary = _me.get("quetes", {})
	var any := false
	for q in qs:
		var st: Dictionary = qs[q]
		if str(st.get("etat", "")) != "en_cours":
			continue
		any = true
		var d := RpgData.quest(q)
		var done := (_me.get("pretes", []) as Array).has(q)
		var b := _quest_card(quests_box, q, done, 15, 384.0)
		var etapes: Array = d.get("etapes", [])
		_quest_line(b, str(d.get("texte", "")), 13, UiTheme.TEXT_DIM)
		if etapes.is_empty() and done:
			_quest_line(b, _quest_done_line(q), 12, UiTheme.TEXT_DIM)
		for i in mini(int(st.get("e", 0)), etapes.size()):
			_quest_line(b, "✓ " + str(etapes[i].get("texte", "")), 12, UiTheme.TEXT_DIM)
		if not etapes.is_empty() and not done:
			b.add_child(UiTheme.label(Langue.m("ecran.etape_sur", [int(st.get("e", 0)) + 1, etapes.size()]), 12, UiTheme.WARN))
		_quest_line(b, _quest_todo(q), 14, UiTheme.GOOD)
		if not done and RpgQuetes.cache(str(RpgQuetes.objectif(q, st).get("pnj", ""))):
			_quest_line(b, Langue.m("ecran.le_repaire_est_cache"), 12, UiTheme.TEXT_DIM)
		_quest_chrono(b, q, 13)
		_quest_choice(b, q)
	if not any:
		quests_box.add_child(UiTheme.label(Langue.m("ecran.aucune_quete_en_cours_va_voir"), 14, UiTheme.TEXT_DIM))
	var finished := 0
	for q in qs:
		if str(qs[q].get("etat", "")) == "finie":
			finished += 1
	if finished > 0:
		quests_box.add_child(UiTheme.label(Langue.m("ecran.quetes_terminees", [finished]), 13, UiTheme.TEXT_DIM))


## Le parchemin de refonte : la version 3D ouvre sa page de création (rpg_screen_3d.gd).
var en_3d := false


func _refaire_mon_corps() -> void:
	_print(Langue.m("jeu.parchemin_en_3d"), "warn")


## Onglet de boutique d'un objet : type d'arme, type d'armure, bouclier, bijou, elixirs, potions, pilules, parchemins et familiers.
func _shop_group(id: String) -> String:
	var it := RpgData.item(id)
	match str(it.get("type", "")):
		"arme":
			return str(RpgData.section("armes").get(str(it.get("arme", "")), {}).get("label", "Armes"))
		"armure":
			if str(it.get("slot", "")) == "secondaire":
				return Langue.m("ecran.bouclier")
			return Langue.m("ecran.armure", [Langue.petit(str(RpgData.section("armures").get(str(it.get("armure", "")), {}).get("label", "")))])
		"bijou":
			var sl := str(it.get("slot", ""))
			var labs := RpgData.section("emplacements_labels")
			return str(labs.get(sl, labs.get(sl + "1", "Bijoux")))
		"elixir":
			return Langue.m("ecran.elixirs")
		"potion":
			return Langue.m("ecran.potions")
		"pilule":
			return Langue.m("ecran.pilules")
		"parchemin", "familier":
			return Langue.m("ecran.parchemins_et_familiers")
	return Langue.m("ecran.tout")


## Descendre de cheval, c'est le perdre : on demande d'abord.
var _dismount_dlg: ConfirmationDialog


func _ask_dismount() -> void:
	if _dismount_dlg == null:
		_dismount_dlg = ConfirmationDialog.new()
		_dismount_dlg.title = Langue.m("ecran.descendre_de_cheval")
		_dismount_dlg.ok_button_text = Langue.m("ecran.descendre")
		_dismount_dlg.cancel_button_text = Langue.m("ecran.rester_en_selle")
		_dismount_dlg.confirmed.connect(func() -> void: _order({"k": "horse_ride", "on": false}))
		add_child(_dismount_dlg)
	var lab := RpgData.label(str((_me.get("cheval", {}) as Dictionary).get("id", "")))
	_dismount_dlg.dialog_text = Langue.m("ecran.si_je_descends_mon_s_en_va", [Langue.petit(lab)])
	_dismount_dlg.popup_centered()


func _toggle_ride() -> void:
	_order({"k": "cart_ride", "on": not bool((_me.get("transport", {}) as Dictionary).get("monte", false))})


## Metier et transport sous les barres de vie.
func _update_job() -> void:
	var job := str(_me.get("metier", ""))
	job_lbl.get_parent().visible = job != ""
	if job != "":
		var jd: Dictionary = (RpgData.section("commerce").get("metiers", {}) as Dictionary).get(job, {})
		var nxt := int(_me.get("metier_suivant", 0))
		var prot := int(float(_me.get("protege", 0.0)))
		job_lbl.text = Langue.m("ecran.niv_3", [str(jd.get("label", job)), int(_me.get("metier_niv", 1)), int(_me.get("metier_pts", 0)),
			(" / %d" % nxt) if nxt > 0 else "", (Langue.m("ecran.protege_s", [prot])) if prot > 0 else ""])
		var left := int(float(_me.get("repaire", 0.0)))
		if left > 0:
			job_lbl.text += Langue.m("ecran.repaire_dans", [left / 60, left % 60])
		job_lbl.add_theme_color_override("font_color", Color.html(str(jd.get("couleur", "#ffd54f"))))
		var on := bool(_me.get("tenue", false))
		job_btn.text = Langue.m("ecran.enlever_la_tenue") if on else Langue.m("ecran.mettre_la_tenue")
		job_btn.tooltip_text = Langue.m("ecran.en_tenue_le_combat_entre")
	var tr: Dictionary = _me.get("transport", {})
	cart_bar.get_parent().visible = not tr.is_empty()
	ride_btn.visible = not tr.is_empty()
	stow_btn.visible = not tr.is_empty()
	var hv: Dictionary = _me.get("cheval", {})
	var mounted := bool(hv.get("monte", false))
	horse_btn.visible = not hv.is_empty()
	horse_btn.text = Langue.m("ecran.descendre_de_cheval") if mounted else Langue.m("ecran.monter_a_cheval")
	horse_bar.get_parent().visible = mounted
	if mounted:
		horse_bar.max_value = maxf(1.0, float(hv.get("vie_max", 1.0)))
		horse_bar.value = float(hv.get("vie", 0.0))
		horse_lbl.text = "%s : %d / %d" % [RpgData.label(str(hv.get("id", ""))), int(float(hv.get("vie", 0.0))), int(float(hv.get("vie_max", 0.0)))]
	# le groupe se place sous le panneau, quelle que soit sa hauteur
	var high := top_panel.get_combined_minimum_size().y
	top_panel.size.y = high
	party_box.position.y = maxf(120.0, high + 16.0)
	ride_btn.text = Langue.m("ecran.descendre") if bool(tr.get("monte", false)) else Langue.m("ecran.monter_dessus")
	if not tr.is_empty():
		var n := 0
		for g in tr.get("cargo", {}):
			n += int(tr["cargo"][g])
		cart_bar.max_value = maxf(1.0, float(tr.get("vie_max", 1.0)))
		cart_bar.value = float(tr.get("vie", 0.0))
		cart_lbl.text = Langue.m("ecran.caisses", [str(RpgData.section("transports").get(str(tr.get("type", "")), {}).get("label", "Transport")),
			n, int(tr.get("caisses", 0)), Langue.m("ecran.trop_loin") if bool(tr.get("loin", false)) else ""])


## Fenetre des PNJ du commerce : maitre des metiers, comptoir, vendeur de transports, receleur.
func _fill_trade_npc(d: Dictionary) -> void:
	var com: Dictionary = RpgData.section("commerce")
	var job := str(_me.get("metier", ""))
	var tr: Dictionary = _me.get("transport", {})
	var cargo: Dictionary = tr.get("cargo", {})
	if d.get("metiers", false):
		npc_box.add_child(UiTheme.label(Langue.m("ecran.choisis_ton_metier_tu_peux_en"), 13, UiTheme.TEXT_DIM))
		for m in com.get("metiers", {}):
			var md: Dictionary = com["metiers"][m]
			var h := UiTheme.hbox(8)
			npc_box.add_child(h)
			var l := UiTheme.label("%s\n%s" % [str(md["label"]), str(md["desc"])], 13, Color.html(str(md.get("couleur", "#ffffff"))))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 380
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var mm := str(m)
			if mm == job:
				h.add_child(UiTheme.label(Langue.m("ecran.mon_metier_niveau", [int(_me.get("metier_niv", 1))]), 13, UiTheme.GOOD))
			else:
				h.add_child(UiTheme.button(Langue.m("ecran.devenir", [Langue.petit(str(md["label"]))]), func() -> void:
					_send({"k": "job_set", "m": mm}), UiTheme.ACCENT.darkened(0.3)))
		if job != "":
			npc_box.add_child(UiTheme.button(Langue.m("ecran.quitter_mon_metier"), func() -> void: _send({"k": "job_set", "m": ""}), UiTheme.BAD.darkened(0.4)))
	if d.get("transports", false):
		npc_box.add_child(UiTheme.label(Langue.m("ecran.tu_achetes_une_carte_elle_va"), 13, UiTheme.TEXT_DIM))
		for t in RpgData.section("transports"):
			var td: Dictionary = RpgData.section("transports")[t]
			var h := UiTheme.hbox(8)
			npc_box.add_child(h)
			var low := int(_me.get("metier_niv", 0)) < int(td.get("niveau_metier", 1)) or not (job in ["marchand", "voleur"])
			var l := UiTheme.label(Langue.m("ecran.caisses_vie_or_metier_niveau", [str(td["label"]), int(td["caisses"]), float(td["vie"]),
				int(td["prix"]), int(td["niveau_metier"])]), 13, UiTheme.BAD if low else UiTheme.TEXT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var tt := str(t)
			h.add_child(UiTheme.button(Langue.m("ecran.acheter"), func() -> void: _send({"k": "cart_buy", "t": tt}), UiTheme.GOOD.darkened(0.3)))
		if not tr.is_empty():
			npc_box.add_child(UiTheme.button(Langue.m("ecran.ranger_mon_transport_dans_mon"), func() -> void: _send({"k": "cart_dismiss"}), UiTheme.BAD.darkened(0.4)))
		# chevaux : pour tout le monde (pas besoin de métier), selon le niveau
		npc_box.add_child(UiTheme.label(Langue.m("ecran.chevaux_pour_tout_le_monde_je"), 14, UiTheme.WARN))
		var lvl := int(_me.get("niveau", 1))
		for hk in RpgData.section("chevaux"):
			var hd: Dictionary = RpgData.section("chevaux")[hk]
			var h := UiTheme.hbox(8)
			npc_box.add_child(h)
			var ic := RpgItemIcon.new({"id": str(hk), "q": 1})
			ic.custom_minimum_size = Vector2(48, 48)
			h.add_child(ic)
			var low := lvl < int(hd["niveau"])
			var l := UiTheme.label(Langue.m("ecran.plus_vite_qu_a_pied_or_niveau", [str(hd["label"]),
				"×%s" % str(hd["vitesse"]), int(hd["prix"]), int(hd["niveau"])]), 13, UiTheme.BAD if low else UiTheme.TEXT)
			l.tooltip_text = str(hd.get("desc", ""))
			l.mouse_filter = Control.MOUSE_FILTER_STOP
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var hh := str(hk)
			var b := UiTheme.button(Langue.m("ecran.acheter"), func() -> void:
				if _send({"k": "horse_buy", "h": hh}) == "":
					_play("deposit", -6.0), UiTheme.GOOD.darkened(0.3))
			b.disabled = low
			h.add_child(b)
			var b10 := UiTheme.button("×10", func() -> void:
				if _send({"k": "horse_buy", "h": hh, "n": 10}) == "":
					_play("deposit", -6.0), UiTheme.GOOD.darkened(0.4))
			b10.disabled = low
			h.add_child(b10)
	if d.get("comptoir", false):
		var here := str(d.get("ville", ""))
		npc_box.add_child(UiTheme.label(Langue.m("ecran.marchandises_de_pour_les", [str(RpgData.town(here).get("label", ""))]), 13, UiTheme.TEXT_DIM))
		for g in RpgData.section("objets"):
			var gd := RpgData.item(str(g))
			if str(gd.get("type", "")) != "marchandise" or str(gd.get("ville", "")) != here:
				continue
			var h := UiTheme.hbox(6)
			npc_box.add_child(h)
			var l := UiTheme.label(Langue.m("ecran.or_la_caisse", [str(gd["label"]), int(gd["prix"])]), 14)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var gg := str(g)
			for n in [1, 10, 100]:
				var nn: int = n
				h.add_child(UiTheme.button(Langue.m("ecran.charger_2", [("tout" if nn == 100 else str(nn))]), func() -> void:
					if _send({"k": "goods_buy", "g": gg, "n": nn}) == "":
						_play("deposit", -6.0), UiTheme.GOOD.darkened(0.3 if nn == 1 else 0.4)))
	if d.get("comptoir", false) or d.get("receleur", false):
		if d.get("receleur", false):
			npc_box.add_child(UiTheme.label(Langue.m("ecran.le_receleur_rachete_aux_voleurs", [float(com.get("prix_receleur", 2.2))]), 13, UiTheme.TEXT_DIM))
		npc_box.add_child(UiTheme.label(Langue.m("ecran.ma_cargaison") if not cargo.is_empty() else Langue.m("ecran.mon_transport_est_vide"), 14, UiTheme.WARN))
		var cours: Dictionary = _me.get("cours", {})
		var total := 0
		for g in cargo:
			var p := int(cours.get(g, 0))
			total += p * int(cargo[g])
			npc_box.add_child(UiTheme.label("%d × %s — %s" % [int(cargo[g]), RpgData.label(str(g)),
				(Langue.m("ecran.or_la_caisse_2", [p])) if p > 0 else Langue.m("ecran.pas_a_vendre_ici")], 13, UiTheme.TEXT if p > 0 else UiTheme.TEXT_DIM))
		if total > 0:
			npc_box.add_child(UiTheme.button(Langue.m("ecran.tout_vendre_environ_or", [total]), func() -> void:
				if _send({"k": "goods_sell"}) == "":
					_play("deposit", -4.0), UiTheme.GOOD.darkened(0.2)))


## Quêtes que ce PNJ propose, et celles qu'il attend.
func _npc_dispo() -> Array:
	return (_me.get("dispo", []) as Array).filter(func(q: Variant) -> bool: return str(RpgData.quest(str(q)).get("pnj", "")) == _npc)


func _npc_pretes() -> Array:
	return (_me.get("pretes", []) as Array).filter(func(q: Variant) -> bool: return RpgQuetes.receveur(str(q)) == _npc)


## Les quêtes de ce PNJ : ce qu'il me répond, ce que je lui rends, ce qu'il propose.
func _fill_npc_quests(d: Dictionary) -> void:
	_quest_story(npc_box, _npc_mots)
	if not RpgQuetes.attendu(_me, _npc).is_empty():   # il a encore quelque chose à me dire
		npc_box.add_child(UiTheme.button(Langue.m("ecran.continuer"), func() -> void: _order({"k": "talk", "t": _npc_id}), UiTheme.ACCENT))
	for q in _npc_pretes():
		var h := UiTheme.hbox(6)
		npc_box.add_child(h)
		var l := UiTheme.label("✓ " + RpgData.label(str(q)), 15, UiTheme.GOOD)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var qq := str(q)
		h.add_child(UiTheme.button(Langue.m("ecran.rendre"), func() -> void:
			_send({"k": "quest_done", "q": qq}), UiTheme.GOOD))
	for q in _npc_dispo():
		var qd := RpgData.quest(str(q))
		var r := qd.get("recompense", {}) as Dictionary
		var v := UiTheme.vbox(2)
		npc_box.add_child(v)
		v.add_child(UiTheme.label(RpgData.label(str(q)), 15, UiTheme.WARN))
		_quest_line(v, Langue.m("ecran.recompense_xp_or", [qd.get("texte", ""), int(r.get("xp", 0)), int(r.get("or", 0))]), 13, UiTheme.TEXT_DIM)
		_quest_line(v, "→ " + str(RpgQuetes.objectif(str(q), {}).get("texte", "")), 13, UiTheme.GOOD)
		var cadeaux: Array = (r.get("objets", []) as Array).map(func(x: Array) -> String: return "%d × %s" % [int(x[1]), RpgData.label(str(x[0]))])
		if not cadeaux.is_empty():
			_quest_line(v, Langue.m("ecran.recompense_objets", [", ".join(cadeaux)]), 13, UiTheme.TEXT_DIM)
		var qq := str(q)
		v.add_child(UiTheme.button(Langue.m("ecran.accepter"), func() -> void: _send({"k": "quest_accept", "q": qq}), UiTheme.ACCENT))
	if d.get("quetes", false) and _npc_mots.is_empty() and _npc_pretes().is_empty() and _npc_dispo().is_empty():
		npc_box.add_child(UiTheme.label(Langue.m("ecran.pas_de_nouvelle_quete_pour_l"), 14, UiTheme.TEXT_DIM))


func _fill_npc() -> void:
	for c in npc_box.get_children():
		c.queue_free()
	var d := RpgData.npc(_npc)
	(win_npc.get_meta("title") as Label).text = "%s — %s" % [d.get("label", ""), d.get("role_nom", "")]
	MarcheUi.taille(self, d.get("marche", false))
	_fill_npc_quests(d)
	_fill_trade_npc(d)
	if d.has("vend"):
		npc_box.add_child(UiTheme.label(Langue.m("ecran.glisse_un_objet_de_ton_sac_ici"), 13, UiTheme.TEXT_DIM))
		# onglets par type (comme dans les boutiques de Silkroad)
		var tabs: Array = []
		for id in d["vend"]:
			var g := _shop_group(str(id))
			if not tabs.has(g):
				tabs.append(g)
		if _shop_npc != _npc or not tabs.has(_shop_tab):
			_shop_npc = _npc
			_shop_tab = str(tabs[0]) if not tabs.is_empty() else ""
		if tabs.size() > 1:
			var fl := HFlowContainer.new()
			fl.add_theme_constant_override("h_separation", 4)
			fl.add_theme_constant_override("v_separation", 4)
			npc_box.add_child(fl)
			for g in tabs:
				var gg := str(g)
				var on := gg == _shop_tab
				var tb := UiTheme.button(gg, func() -> void:
					_shop_tab = gg
					_fill_npc(), UiTheme.ACCENT if on else UiTheme.PANEL_LIGHT)
				tb.focus_mode = Control.FOCUS_NONE
				tb.add_theme_font_size_override("font_size", 13)
				fl.add_child(tb)
		for id in d["vend"]:
			if _shop_group(str(id)) != _shop_tab:
				continue
			var it := RpgData.item(str(id))
			if str(it.get("effet", "")) == "apparence" and not en_3d:   # il ne sert que dans la version 3D
				continue
			var h := UiTheme.hbox(6)
			npc_box.add_child(h)
			var ic := _slot_button({"id": str(id), "q": 1, "dur": float(it.get("durabilite", 1))}, 40)
			ic.tooltip_text = RpgItemIcon.tooltip({"id": str(id), "q": 1, "dur": float(it.get("durabilite", 1))})
			h.add_child(ic)
			var too_low := int(it.get("niveau", 1)) > int(_me.get("niveau", 1))
			var l := UiTheme.label(Langue.m("ecran.or_4", [RpgData.label(str(id)), int(it.get("prix", 0)),
				(Langue.m("ecran.niveau_3", [int(it["niveau"])])) if too_low else ""]), 13, UiTheme.BAD if too_low else UiTheme.TEXT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var sid := str(id)
			h.add_child(UiTheme.button(Langue.m("ecran.acheter"), func() -> void:
				if _send({"k": "buy", "it": sid, "n": 1}) == "":
					_play("deposit", -6.0), UiTheme.GOOD.darkened(0.3)))
			if RpgData.stack_max(sid) > 1 and not it.get("a_la_main", false):
				h.add_child(UiTheme.button("×10", func() -> void:
					if _send({"k": "buy", "it": sid, "n": 10}) == "":
						_play("deposit", -6.0), UiTheme.GOOD.darkened(0.4)))
	if d.get("repare", false):
		var cost := int(_me.get("reparation", 0))
		npc_box.add_child(UiTheme.label(Langue.m("ecran.reparer_tout_mon_equipement_or", [cost]) if cost > 0 else Langue.m("ecran.ton_equipement_est_en_parfait"), 15))
		if cost > 0:
			npc_box.add_child(UiTheme.button(Langue.m("ecran.reparer"), func() -> void:
				if _send({"k": "repair"}) == "":
					_play("hammer", -6.0), UiTheme.GOOD.darkened(0.2)))
	if d.get("stockage", false):
		_fill_coffre()
	if d.get("guilde", false):
		GuildeUi.remplir(self)
	if d.get("marche", false):
		MarcheUi.remplir(self)
	if d.get("teleport", false):
		npc_box.add_child(UiTheme.label(Langue.m("ecran.ou_veux_tu_aller_pouf_tu_y"), 14))
		var here := ""
		for tid in _map_towns():
			if RpgData.npc(_npc).get("ville", "") == tid:
				here = tid
		for tid in _map_towns():
			if tid == here:
				continue
			var t: Dictionary = _map_towns()[tid]
			var h := UiTheme.hbox(6)
			npc_box.add_child(h)
			var price := _travel_price(here, tid)
			var l := UiTheme.label(Langue.m("ecran.niveaux_or", [t["label"], t.get("niveaux", ""), price]), 14)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(l)
			var tt: String = tid
			var b := UiTheme.button(Langue.m("ecran.voyager"), func() -> void:
				if _send({"k": "travel", "ville": tt}) == "":
					_play("victory", -10.0)
					win_npc.visible = false, UiTheme.ACCENT)
			b.disabled = int(_me.get("or", 0)) < price
			h.add_child(b)
	if d.get("entraineur", false):
		npc_box.add_child(UiTheme.label(Langue.m("ecran.je_t_apprends_a_te_battre_monte"), 14))
		npc_box.add_child(UiTheme.button(Langue.m("ecran.ouvrir_mes_competences_k"), func() -> void:
			win_skills.visible = true
			_inv_sig = "", UiTheme.ACCENT))
	if d.has("vend") or _coffre_ouvert():
		_sell_drop_on(win_npc)


## Le contenu du coffre ouvert : le mien (son gardien) ou celui de ma guilde (le maitre de guilde).
func _fill_coffre() -> void:
	npc_box.add_child(UiTheme.label(Langue.m("ecran.glisse_un_objet_de_ton_sac_ici_2"), 13, UiTheme.TEXT_DIM))
	var pages := UiTheme.hbox(4)
	npc_box.add_child(pages)
	var vue := _coffre_vue()
	var combien: Array = vue[1] if not vue.is_empty() else []
	for p in combien.size():
		pages.add_child(_coffre_tab(p, int(combien[p])))
	var g := GridContainer.new()
	g.columns = 6
	npc_box.add_child(g)
	var st: Array = (_me.get("guilde", {}) as Dictionary).get("stock", []) if _coffre_de_guilde() else _me.get("stock", [])
	for i in st.size():
		var b := _slot_button(st[i], 50)
		b.tooltip_text = RpgItemIcon.tooltip(st[i])
		var idx := i
		var cle := _cell_key(st[i])
		b.pressed.connect(func() -> void: _coffre_send({"k": "stock_take", "i": idx}, {"cle": cle}))
		b.set_meta("own_drag", true)
		b.set_drag_forwarding(
			func(_p: Vector2) -> Variant:
				b.set_drag_preview(_drag_preview({"t": "item", "id": str(st[idx]["id"])}))
				return {"stock": idx, "cle": cle},
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and (data.has("inv") or data.has("stock")),
			func(_p: Vector2, data: Variant) -> void:
				if data.has("stock"):
					_coffre_send({"k": "stock_move", "a": int(data["stock"]), "b": idx}, data)
				else:
					_coffre_send({"k": "stock_put", "i": int(data["inv"])})
				_play("ui_snap", -10.0))
		b.tooltip_text += Langue.m("ecran.clic_reprendre_glisser_sur_un")
		g.add_child(b)
	if st.is_empty():
		npc_box.add_child(UiTheme.label(Langue.m("ecran.le_coffre_est_vide"), 13, UiTheme.TEXT_DIM))


func _coffre_de_guilde() -> bool:
	return RpgData.npc(_npc).get("guilde", false)


## Un coffre est-il ouvert devant moi ?
func _coffre_ouvert() -> bool:
	return win_npc.visible and (RpgData.npc(_npc).get("stockage", false) \
		or _coffre_de_guilde() and _guilde_onglet == "coffre" and not (_me.get("guilde", {}) as Dictionary).is_empty())


## [page affichee, [objets sur chaque page]]
func _coffre_vue() -> Array:
	return (_me.get("guilde", {}) as Dictionary).get("coffre", []) if _coffre_de_guilde() else _me.get("coffre", [])


## Ordre pour le coffre ouvert ; vu : l'objet pris (sa cle, pour qu'un coffre partage ne donne jamais l'objet d'a cote).
func _coffre_send(cmd: Dictionary, vu := {}) -> String:
	if not cmd.has("p"):
		cmd["p"] = _coffre_page()
	if _coffre_de_guilde():
		cmd["g"] = true
		cmd["cle"] = str(vu.get("cle", ""))
	return _send(cmd)


## Page du coffre affichee.
func _coffre_page() -> int:
	var v := _coffre_vue()
	return int(v[0]) if not v.is_empty() else 0


## Onglet d'une page du coffre : un clic l'affiche, un objet lache dessus y va.
func _coffre_tab(p: int, n: int) -> Button:
	var places := int(RpgData.section("inventaire").get("stockage", 200))
	var b := UiTheme.button(Langue.m("ecran.coffre_page", [p + 1]), func() -> void:
		_coffre_send({"k": "stock_page", "p": p}), UiTheme.ACCENT if p == _coffre_page() else UiTheme.PANEL_LIGHT)
	b.tooltip_text = Langue.m("ecran.coffre_page_aide", [n, places])
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("own_drag", true)
	b.set_drag_forwarding(Callable(),
		func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and (data.has("inv") or data.has("stock")),
		func(_p: Vector2, data: Variant) -> void:
			if data.has("stock"):
				_coffre_send({"k": "stock_vers", "a": int(data["stock"]), "vers": p}, data)
			else:
				_coffre_send({"k": "stock_put", "i": int(data["inv"]), "p": p})
			_play("ui_snap", -10.0))
	return b


## Rend un controle (et tout son contenu) capable de recevoir un objet du sac : vendre au marchand, ranger au coffre.
func _sell_drop_on(c: Control) -> void:
	if not c.has_meta("own_drag"):
		c.set_drag_forwarding(Callable(),
			func(_p: Vector2, data: Variant) -> bool:
				return win_npc.visible and (RpgData.npc(_npc).has("vend") or _coffre_ouvert()) \
					and data is Dictionary and data.has("inv"),
			func(_p: Vector2, data: Variant) -> void:
				if RpgData.npc(_npc).has("vend"):
					_ask_sell(int(data["inv"]))
				else:
					_coffre_send({"k": "stock_put", "i": int(data["inv"])}))
	for ch in c.get_children():
		if ch is Control:
			_sell_drop_on(ch)


## Objet que l'on peut casser en elements : butin de monstre (sauf tresors) ou equipement.
func _breakable(it) -> bool:
	if not (it is Dictionary):
		return false
	var d := RpgData.item(str(it["id"]))
	var t := str(d.get("type", ""))
	return (t == "butin" and not d.get("tresor", false)) or t in ["arme", "armure", "bijou"]


func _ask_break(i: int) -> void:
	var inv := m_inv()
	if i < 0 or i >= inv.size() or inv[i] == null:
		return
	var it: Dictionary = inv[i]
	var eqp := str(RpgData.item(str(it["id"])).get("type", "")) in ["arme", "armure", "bijou"]
	_break_idx = i
	break_confirm.dialog_text = Langue.m("ecran.casser_tu_obtiendras_des", [RpgData.item_name(it),
		(" ×%d" % int(it["q"])) if int(it.get("q", 1)) > 1 else "",
		Langue.m("ecran.et_parfois_des_tablettes_de_ses") if eqp else ""])
	break_confirm.popup_centered()


## Met un objet du sac dans la fenetre d'alchimie (equipement ou elixir / tablette). false si ca ne va pas.
func _alc_put(i: int, open: bool) -> bool:
	var inv := m_inv()
	if not open or i < 0 or i >= inv.size() or inv[i] == null:
		return false
	var t := str(RpgData.item(str(inv[i]["id"])).get("type", ""))
	if t in ["arme", "armure", "bijou"]:
		_alc_eq = i
	elif t in ["elixir", "tablette"]:
		_alc_tool = i
	else:
		return false
	if not win_alc.visible:
		win_alc.visible = true
	win_alc.move_to_front()
	_play("ui_snap", -10.0)
	_inv_sig = ""
	return true


func _fill_alc() -> void:
	for c in alc_box.get_children():
		c.queue_free()
	var inv := m_inv()
	if _alc_eq >= inv.size() or (_alc_eq >= 0 and (inv[_alc_eq] == null
			or not str(RpgData.item(str(inv[_alc_eq]["id"])).get("type", "")) in ["arme", "armure", "bijou"])):
		_alc_eq = -1
	if _alc_tool >= inv.size() or (_alc_tool >= 0 and (inv[_alc_tool] == null
			or not str(RpgData.item(str(inv[_alc_tool]["id"])).get("type", "")) in ["elixir", "tablette"])):
		_alc_tool = -1
	var help := UiTheme.label(Langue.m("ecran.glisse_ou_clic_droit_un"), 13, UiTheme.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 340
	alc_box.add_child(help)
	var h := UiTheme.hbox(18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	alc_box.add_child(h)
	for k in 2:
		var v := UiTheme.vbox(4)
		h.add_child(v)
		v.add_child(UiTheme.label(Langue.m("ecran.equipement") if k == 0 else Langue.m("ecran.elixir_tablette"), 13, UiTheme.TEXT_DIM))
		var at := _alc_eq if k == 0 else _alc_tool
		var b := _slot_button(inv[at] if at >= 0 else null, 64)
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.35, 0.2, 0.5, 0.45), 6, 2, Color(0.8, 0.6, 1, 0.6)))
		b.tooltip_text = (RpgItemIcon.tooltip(inv[at]) + Langue.m("ecran.clic_retirer")) if at >= 0 else Langue.m("ecran.glisse_un_objet_de_ton_sac_ici_3")
		var kk := k
		b.pressed.connect(func() -> void:
			if kk == 0:
				_alc_eq = -1
			else:
				_alc_tool = -1
			_inv_sig = "")
		b.set_drag_forwarding(Callable(),
			func(_p: Vector2, data: Variant) -> bool: return data is Dictionary and data.has("inv"),
			func(_p: Vector2, data: Variant) -> void: _alc_put(int(data["inv"]), true))
		v.add_child(b)
	var pn := RpgWorld.count_in(inv, "poudre_chance")
	var pb := float(RpgData.section("alchimie").get("poudre_bonus", 0.15))
	if _alc_eq < 0 or _alc_tool < 0:
		alc_box.add_child(UiTheme.label(Langue.m("ecran.poudre_de_chance", [pn]), 13, UiTheme.TEXT_DIM))
		return
	var it: Dictionary = inv[_alc_eq]
	var tool: Dictionary = inv[_alc_tool]
	var d := RpgData.item(str(it["id"]))
	var dt := RpgData.item(str(tool["id"]))
	var info := ""
	var ok := true
	var ch := 0.0
	var tab := str(dt.get("type", "")) == "tablette"
	if not tab:
		var plus := int(it.get("plus", 0))
		ch = RpgWorld.with_luck(it, RpgWorld.enhance_chance(plus))
		if str(d.get("type", "")) != str(dt.get("pour", "?")):
			info = Langue.m("ecran.cet_elixir_ne_va_pas_sur_cet", [Langue.m("jeu.pour_" + str(dt.get("pour", "?")))])
			ok = false
		elif int(dt.get("degre", 1)) < int(d.get("degre", 1)):
			info = Langue.m("ecran.elixir_trop_faible_il_faut_un", [int(d.get("degre", 1))])
			ok = false
		elif plus >= 10:
			info = Langue.m("ecran.cet_objet_est_deja_au_maximum")
			ok = false
		else:
			info = Langue.m("ecran.amelioration", [plus, plus + 1, Langue.m("ecran.si_ca_rate_l_objet_redescend_a", [(plus - 1)])
				if plus >= int(RpgData.section("alchimie").get("recul_a_partir_de", 4)) else Langue.m("ecran.si_ca_rate_seul_l_elixir_est")])
			if plus >= int(RpgData.section("alchimie").get("abime_a_partir_de", 5)) and d.has("durabilite"):
				info += Langue.m("ecran.la_solidite_maximum_est") if int((it.get("opt", {}) as Dictionary).get("stable", 0)) > 0 \
					else Langue.m("ecran.une_fois_sur_deux_sa_solidite")
	else:
		var k := str(dt["option"])
		var od: Dictionary = RpgData.section("options").get(k, {})
		var charge := RpgWorld.is_charge(k)
		var el := "elem_" + str(od.get("element", "feu"))
		var have := RpgWorld.count_in(inv, el)
		var cost := RpgWorld.imbue_cost()
		ch = RpgWorld.imbue_chance(k)
		var opt: Dictionary = it.get("opt", {})
		var unit := " %" if od.get("pct", false) else ""
		if not (od.get("pour", []) as Array).has(RpgWorld.opt_kind(d)):
			info = Langue.m("ecran.ne_va_pas_sur_cet_objet", [str(od.get("label", k))])
			ok = false
		elif charge and int(opt.get(k, 0)) >= int(RpgData.section("alchimie").get("charges_max", 6)):
			info = Langue.m("ecran.a_deja_toutes_ses_charges_sur", [str(od.get("label", k))])
			ok = false
		else:
			if charge:
				info = Langue.m("ecran.une_charge_de_plus", [od["label"], int(opt.get(k, 0)), int(RpgData.section("alchimie").get("charges_max", 6))])
			else:
				info = Langue.m("ecran.une_valeur_au_hasard_de_a", [od["label"], RpgWorld.option_value(k, d, 0.0), RpgWorld.option_value(k, d, 100.0), unit])
				if opt.has(k):
					info += Langue.m("ecran.maintenant_reussi_l_ancienne", [RpgItemIcon.option_text(it, k, true)])
			info += Langue.m("ecran.coute_j_en_ai", [cost, Langue.petit(RpgData.label(el)), have])
			if have < cost:
				ok = false
	var l := UiTheme.label(info, 14, UiTheme.TEXT if ok else UiTheme.BAD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 340
	alc_box.add_child(l)
	var use_p := pn > 0 and ch < 1.0
	var total := minf(1.0, ch + (pb if use_p and not tab else 0.0))   # tablette : la poudre joue sur la valeur, pas sur la reussite
	alc_box.add_child(UiTheme.label(Langue.m("ecran.chances_de_reussite", [int(round(total * 100))]), 16, UiTheme.GOOD if total >= 0.5 else UiTheme.WARN))
	var ptxt := Langue.m("ecran.poudre_de_chance", [pn])
	if use_p:
		ptxt = Langue.m("ecran.poudre_de_chance_utilisee_il_m", [Langue.m("ecran.deux_tirages_le_meilleur_compte") if tab else "+%d %%" % int(pb * 100), pn])
	alc_box.add_child(UiTheme.label(ptxt, 13, UiTheme.TEXT_DIM))
	if ok:
		var ie := _alc_eq
		var ix := _alc_tool
		alc_box.add_child(UiTheme.button(Langue.m("ecran.lancer_l_alchimie"), func() -> void:
			var k := str(dt.get("option", ""))
			var q := RpgWorld.option_quality(it, k) if tab and not RpgWorld.is_charge(k) and (it.get("opt", {}) as Dictionary).has(k) else 0
			if q >= int(RpgData.section("alchimie").get("qualite_belle", 61)):
				_imbue_cmd = {"i": ie, "x": ix, "eq": str(it["id"]), "tab": str(tool["id"])}
				imbue_confirm.dialog_text = Langue.m("ecran.cet_objet_a_deja_une_belle", [RpgItemIcon.option_text(it, k, true)])
				imbue_confirm.popup_centered()
			else:
				_alc_launch("imbue" if tab else "enhance", ie, ix), Color("7e57c2")))


func _alc_launch(cmd: String, ie: int, ix: int) -> void:
	var r := _send({"k": cmd, "i": ie, "x": ix})
	_play("victory" if r == "" else "hammer", -8.0)
	_inv_sig = ""


func _ask_split(i: int, fam := false) -> void:
	var inv := _pet_sac() if fam else m_inv()
	if i < 0 or i >= inv.size() or inv[i] == null or int(inv[i].get("q", 1)) < 2:
		return
	_split_idx = i
	_split_fam = fam
	var q := int(inv[i]["q"])
	split_dlg.dialog_text = ""
	split_dlg.title = Langue.m("ecran.separer_2", [RpgData.label(str(inv[i]["id"])), q])
	_split_n.text = str(q / 2)
	split_dlg.popup_centered()
	_split_n.grab_focus()
	_split_n.select_all()


func _do_split() -> void:
	var t := _split_n.text.strip_edges()
	if _split_idx < 0 or not t.is_valid_int():
		_split_idx = -1
		return
	if _send({"k": "pet_split" if _split_fam else "inv_split", "i": _split_idx, "n": int(t)}) == "":
		_play("ui_snap", -8.0)
	_split_idx = -1


func _ask_throw(i: int) -> void:
	var inv := m_inv()
	if i < 0 or i >= inv.size() or inv[i] == null:
		return
	var it: Dictionary = inv[i]
	var q := int(it.get("q", 1))
	_throw_idx = i
	throw_confirm.dialog_text = Langue.m("ecran.jeter_par_terre_n_importe_qui", [
		RpgData.item_name(it), (" ×%d" % q) if q > 1 else "", int(RpgData.num("butin", "duree_sol", 90.0))])
	throw_confirm.popup_centered()


func _ask_sell(i: int) -> void:
	var inv := m_inv()
	if i < 0 or i >= inv.size() or inv[i] == null:
		return
	var it: Dictionary = inv[i]
	var q := int(it["q"])
	var gold := RpgWorld.sell_price(it) * q
	_sell_idx = i
	sell_confirm.dialog_text = Langue.m("ecran.vendre_pour_or", [RpgData.label(str(it["id"])), (" ×%d" % q) if q > 1 else "", gold])
	sell_confirm.popup_centered()


# ================================================================ evenements

func _on_event(ev: Dictionary) -> void:
	if str(ev.get("k", "")) == "prog_loaded":
		_prog_cache = BlockDefs.sanitize(ev.get("prog", []))
		if win_prog.visible and editor != null:
			editor.set_program(_prog_cache.duplicate(true))
		return
	if str(ev.get("k", "")) == "ping":
		_pings = _pings.filter(func(pg: Dictionary) -> bool: return str(pg["nom"]) != str(ev.get("nom", "")))
		_pings.append({"x": float(ev.get("x", 0)), "y": float(ev.get("y", 0)), "nom": str(ev.get("nom", "")), "t": Time.get_ticks_msec() / 1000.0})
		_print(Langue.m("ecran.a_place_un_point_sur_la_carte", [str(ev.get("nom", ""))]), "info")
		if win_map != null and win_map.visible:
			big_dot.queue_redraw()
		return
	if str(ev.get("k", "")) == "prof":
		_toast(Langue.m("ecran.message_du_professeur") + str(ev.get("txt", "")))
		return
	if str(ev.get("k", "")) == "etape":
		_annonces.append(ev)
		if _annonce == null:
			_annonce_suivante()
		return
	if str(ev.get("k", "")) == "quete":
		if not win_recit.visible or _recit.size() >= 3:
			_recit = []
		_recit = _recit + [[str(ev.get("q", "")), str(ev.get("txt", ""))]]
		win_recit.visible = true
		win_recit.move_to_front()
		_inv_sig = ""
		_play("ui_open", -8.0)
		return
	if str(ev.get("k", "")) == "npc":
		_npc = str(ev["npc"])
		_guilde_onglet = "guilde"
		_guilde_ecrit = {}
		if RpgData.npc(_npc).get("marche", false):
			MarcheUi.ouvrir(self)
		else:
			MarcheUi.fermer(self)
		_npc_id = int(ev.get("id", 0))
		_npc_mots = ev.get("mots", [])
		view.play_greeting(_npc_id)
		win_npc.visible = true
		_inv_sig = ""
		_play("ui_open", -8.0)
		if RpgData.npc(_npc).get("alchimie", false):
			win_npc.visible = not (_npc_mots.is_empty() and _npc_dispo().is_empty() and _npc_pretes().is_empty() and RpgQuetes.attendu(_me, _npc).is_empty())
			win_alc.visible = true
			win_char.visible = true
			win_alc.move_to_front()
		if RpgData.npc(_npc).has("vend") or RpgData.npc(_npc).get("stockage", false):
			win_char.visible = true


## Une étape de quête est faite, ou une quête validée : un grand message en haut de l'écran, avec un son, qui part tout seul.
func _annonce_suivante() -> void:
	_annonce = null
	if _annonces.is_empty() or game_root == null:
		return
	var ev: Dictionary = _annonces.pop_front()
	var q := str(ev.get("q", ""))
	var gain: Array = ev.get("gain", [])
	var suite := str(ev.get("suite", ""))
	var titre := "ecran.quete_validee" if not gain.is_empty() else ("ecran.quete_etape_faite" if suite != "" else "ecran.quete_finie")
	var p := UiTheme.panel(Color(0.05, 0.06, 0.1, 0.93), 14)
	var s: StyleBoxFlat = p.get_theme_stylebox("panel")
	s.border_color = UiTheme.WARN.darkened(0.15)
	s.set_border_width_all(2)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	p.offset_left = -260
	p.offset_right = 260
	p.offset_top = 120
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.z_index = 60
	p.modulate.a = 0.0
	game_root.add_child(p)
	_annonce = p
	var v := UiTheme.vbox(4)
	p.add_child(v)
	v.add_child(UiTheme.label(Langue.m(titre), 26, UiTheme.WARN))
	v.add_child(UiTheme.label(RpgData.label(q), 17))
	if str(ev.get("fait", "")) != "":
		v.add_child(UiTheme.label("✓ " + Langue.lire(str(ev["fait"])), 15, UiTheme.GOOD))
	if not gain.is_empty():
		v.add_child(UiTheme.label(Langue.m("ecran.quete_gain", [int(gain[0]), int(gain[1])]), 15, UiTheme.GOOD))
	elif suite != "":
		v.add_child(UiTheme.label(Langue.m("ecran.quete_suite", [Langue.lire(suite)]), 15))
	else:
		v.add_child(UiTheme.label(Langue.m("ecran.quete_a_valider", [RpgData.label(RpgQuetes.receveur(q))]), 15))
	for l: Label in v.get_children():
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for n: Control in [p, v] + v.get_children():
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE   # on clique au travers
	if gain.is_empty():
		_play("finish", -7.0, 0.0)
	else:
		_play("victory", -8.0, 0.0)
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.2)
	t.tween_interval(3.6 if _annonces.is_empty() else 2.2)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(func() -> void:
		p.queue_free()
		_annonce_suivante())


func _on_click_ent(id: int, kind: String) -> void:
	match kind:
		"mob":
			# 1er clic : selectionner (pour choisir un sort) ; 2e clic sur le meme : attaquer
			var r := view.row(id)
			if _sel_target != id or _sel_pc != 0:
				_sel_pc = 0
				_sel_target = id
				_play("ui_snap", -12.0)
				_update_hud()
			elif int(r[8]) & 1 == 0:
				_order({"k": "attack", "t": id})
		"drop": _order({"k": "pickup", "t": id})
		"pc":
			var pr := view.row(id)
			var enemy := pr.size() > 22 and bool(_me.get("tenue", false)) \
				and RpgWorld.jobs_enemies(str(_me.get("metier", "")), str(pr[22]))
			if id == int(_me.get("duel", 0)) or enemy:
				_sel_pc = 0
				_sel_target = id
				_order({"k": "attack", "t": id})
			else:
				_pick_pc(id)
		"pet":
			# transport d'un autre joueur : on l'attaque (le serveur dit si c'est permis)
			# le mien : on monte dessus (pour descendre : le bouton, sinon un clic a cote de soi ferait descendre)
			var cr := view.row(id)
			if id != 0 and id == int((_me.get("fam", {}) as Dictionary).get("id", 0)):
				_open_pet()   # mon familier : son sac
			elif id == int((_me.get("transport", {}) as Dictionary).get("id", 0)) and id != 0:
				if not bool((_me.get("transport", {}) as Dictionary).get("monte", false)):
					_toggle_ride()
			elif not cr.is_empty() and float(cr[6]) > 1.0 and id != int((_me.get("transport", {}) as Dictionary).get("id", 0)):
				_sel_pc = 0
				_sel_target = id
				_order({"k": "attack", "t": id})
		"npc": _order({"k": "talk", "t": id})


func _print(txt: String, lvl: String) -> void:
	var col := {"ok": "#9ccc65", "warn": "#ffb74d", "bad": "#ef5350", "error": "#ef5350"}.get(lvl, "#e0e0e0") as String
	console.append_text("[color=%s]%s[/color]\n" % [col, Langue.lire(txt).replace("[", "(")])


func _input(ev: InputEvent) -> void:
	if watch:
		return
	if game_root != null and game_root.visible and not win_prog.visible and ev is InputEventMouseButton and ev.pressed \
			and ev.button_index == MOUSE_BUTTON_MIDDLE:
		if win_map != null and win_map.visible and map_frame.get_global_rect().has_point(ev.position):
			return
		_hot_use(9)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(ev: InputEvent) -> void:
	if watch:
		return
	if game_root == null or not (ev is InputEventKey) or not ev.pressed or win_prog.visible and ev.keycode != KEY_ESCAPE:
		return
	# chiffres : touche physique (en AZERTY, la rangee du haut donne & é " ' …) ou pave numerique
	var pk: int = ev.physical_keycode
	if pk >= KEY_1 and pk <= KEY_9:
		_hot_use(pk - KEY_1)
		get_viewport().set_input_as_handled()
		return
	if ev.keycode >= KEY_KP_1 and ev.keycode <= KEY_KP_9:
		_hot_use(ev.keycode - KEY_KP_1)
		get_viewport().set_input_as_handled()
		return
	match ev.keycode:
		KEY_C, KEY_I: _toggle(win_char)
		KEY_J: _toggle(win_quests)
		KEY_K: _toggle(win_skills)
		KEY_M: _toggle_map()
		KEY_F: _toggle_pet()
		KEY_P: _toggle_prog()
		KEY_ESCAPE:
			if win_prog.visible:
				_toggle_prog()
			else:
				win_char.visible = false
				win_quests.visible = false
				win_recit.visible = false
				win_debut.visible = false
				win_npc.visible = false
				win_skills.visible = false
				win_map.visible = false
				win_alc.visible = false
				win_pet.visible = false
		_: return
	get_viewport().set_input_as_handled()


# ================================================================ mini-carte

## Ma position avec les nombres des briques (« aller a x y », « ma position x ») : y monte vers le haut de la carte (RpgWorld.block_y).
func _coords() -> Vector2i:
	var p := view.me_pos()
	var repere := float((map_layout.get("monde", RpgData.section("monde")) as Dictionary).get("repere_y", view.h))
	return Vector2i(roundi(p.x), roundi(repere * view.tile - p.y))


func _draw_mini() -> void:
	if view == null or view.w == 0:
		return
	var s := mini.size / Vector2(view.w * view.tile, view.h * view.tile)
	for r in view.rows:
		var k := str(r[1])
		var col := Color("ff5252") if k == "mob" else (Color("ffd740") if k == "npc" else (Color.WHITE if k == "pc" else Color.TRANSPARENT))
		if col.a > 0.0 and int(r[8]) & 1 == 0:
			mini_dot.draw_circle(Vector2(float(r[3]), float(r[4])) * s, 1.5, col)
	for m: Dictionary in (_me.get("suivi", {}) as Dictionary).values():
		if m.has("x"):
			mini_dot.draw_arc(Vector2(float(m["x"]), float(m["y"])) * s, 4.0, 0.0, TAU, 16, Color("ffd740"), 1.5)
	mini_dot.draw_circle(view.me_pos() * s, 3.0, Color("69f0ae"))
	for tid in _map_towns():
		var t: Dictionary = _map_towns()[tid]
		var p := Vector2((float(t["x"]) + 0.5) * view.tile, (float(t["y"]) + 0.5) * view.tile) * s
		mini_dot.draw_string(ThemeDB.fallback_font, p + Vector2(-20, -10), Langue.lire(str(t["label"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	_draw_party(mini_dot, s, 11, 2.5)


func _on_mini_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = ev.position / mini.size * Vector2(view.w * view.tile, view.h * view.tile)
		_order({"k": "move", "x": p.x, "y": p.y})


func _draw_bridges(layer: Node2D) -> void:
	var v2d = view   # sans type : la vue 3D de Ben-TPS n'a ni zoom ni to_screen
	var unit: float = v2d.tile * v2d.zoom
	for bridge: Vector2i in Routes.BRIDGES:
		var middle: Vector2 = v2d.to_screen(Vector2(Routes._cell(bridge)) * v2d.tile)
		if not Rect2(Vector2.ZERO, view.size).grow(12 * unit).has_point(middle):
			continue
		layer.draw_set_transform(middle, PI / 2 if bridge == Routes.BRIDGES[0] else 0.0, Vector2.ONE * unit)
		layer.draw_rect(Rect2(-6, -7, 12, 14), Color("4a3124"))
		for i in 28:
			var shade := Color("bd8852") if i % 3 else Color("ad7548")
			layer.draw_rect(Rect2(-6, -7 + i * 0.5, 12, 0.46), shade)
		for side in [-1, 1]:
			layer.draw_line(Vector2(side * 5.85, -7), Vector2(side * 5.85, 7), Color("704328"), 0.24)
			for y in range(-6, 7, 3):
				layer.draw_circle(Vector2(side * 5.85, y), 0.25, Color("533421"))
				layer.draw_circle(Vector2(side * 5.85, y - 0.08), 0.17, Color("e1b473"))
