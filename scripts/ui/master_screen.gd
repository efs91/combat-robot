class_name MasterScreen
extends Control
## Ecran du maitre : ecrans des eleves en direct, groupes, matchs, arene.

signal quit_requested

const FORMATS := [
	["solo", "Individuel (chacun seul sur sa carte)"],
	["ffa", "Tous contre tous"],
	["groups", "Équipe contre équipe"],
	["random", "Équipes au hasard (1v1, 2v2, 3v3...)"],
]
const PREPS := [[0, "Départ manuel (bouton GO)"], [30, "30 secondes"], [60, "1 minute"],
	[120, "2 minutes"], [180, "3 minutes"], [300, "5 minutes"]]
const DURATIONS := [[60, "1 minute"], [120, "2 minutes"], [180, "3 minutes"], [300, "5 minutes"]]

var tabs: TabContainer
var info_label: Label
var lock_btn: CheckButton

# Eleves
var thumbs_scroll: ScrollContainer
var thumbs_grid: GridContainer
var thumbs := {}               # key -> {box, view, label}
var zoom_layer: Control
var zoom_view: MirrorView = null
var zoom_title: Label
var zoom_key := ""

# Groupes
var groups_students: VBoxContainer
var groups_list: VBoxContainer
var group_name_edit: LineEdit
var group_size_spin: SpinBox

# Matchs
var map_opt: OptionButton
var fmt_opt: OptionButton
var size_opt: OptionButton
var size_row: Control
var pair_check: CheckBox
var prep_opt: OptionButton
var dur_opt: OptionButton
var pool_opt: OptionButton
var students_box: GridContainer
var students_section: Control
var groups_box: VBoxContainer
var groups_section: Control
var matches_list: VBoxContainer
var tests_label: Label
var sel_students := {}
var sel_groups := {}
var _phase_labels := {}        # mid -> Label

# Arene
var arena: ArenaView
var watch_opt: OptionButton
var watch_ids: Array = []
var score_text: RichTextLabel

var _t := 0.0
# strategie (RTS)
var rts_students: GridContainer
var rts_checks := {}
var rts_opts := {}
var rts_status: Label
# jeu de role
var rpg_list: VBoxContainer
var rpg_opts := {}
var rpg_state: Label
var rpg_msg: LineEdit
var _rpg_sig := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UiTheme.vbox(6)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 6
	root.offset_top = 6
	root.offset_right = -6
	root.offset_bottom = -6
	add_child(root)
	var top := UiTheme.panel(UiTheme.PANEL, 6)
	root.add_child(top)
	var h := UiTheme.hbox(10)
	top.add_child(h)
	h.add_child(UiTheme.label("Professeur", 18, UiTheme.WARN))
	info_label = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.clip_text = true
	h.add_child(info_label)
	lock_btn = CheckButton.new()
	lock_btn.text = "Verrouiller les programmes"
	lock_btn.focus_mode = Control.FOCUS_NONE
	lock_btn.toggled.connect(func(on: bool) -> void: Net.master_cmd("m_lock", [on]))
	h.add_child(lock_btn)
	h.add_child(UiTheme.button("Quitter", func() -> void: quit_requested.emit(), UiTheme.BAD.darkened(0.3)))
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	_build_students_tab()
	_build_groups_tab()
	_build_matches_tab()
	_build_arena_tab()
	_build_rts_tab()
	_build_rpg_tab()
	Net.rpg_status_changed.connect(_refresh_rpg)
	Net.rpg_prog_received.connect(_show_rpg_prog)
	tabs.tab_changed.connect(func(i: int) -> void:
		if tabs.get_tab_title(i) == "Jeu de rôle":
			Net.master_cmd("m_rpg_ctl", ["open", {}]))
	Net.lobby_changed.connect(_on_lobby)
	Net.sim_started.connect(_on_sim_event)
	Net.sim_ended.connect(_on_sim_event)
	Net.error_msg.connect(_on_error)
	_update_info()
	_on_lobby()


func _update_info() -> void:
	var ips := Net.local_addresses()
	var ip: String = ips[0] if not ips.is_empty() else "IP-DU-PC"
	var t := ""
	if Net.is_host:
		t = "Les élèves ouvrent : http://%s:%d   (serveur %s:%d)" % [ip, Net.HTTP_PORT, ip, Net.WS_PORT]
		if Net.web != null and not Net.web.has_files():
			t += "  - export Web introuvable dans %s" % Net.web.root
	else:
		t = "Connecté au serveur du groupe."
	var n_on := 0
	for k in Net.lobby["students"]:
		if Net.lobby["students"][k]["online"]:
			n_on += 1
	info_label.text = "%d élève(s) connecté(s) - %s" % [n_on, t]


func _on_error(msg: String) -> void:
	var d := AcceptDialog.new()
	d.title = "Attention"
	d.dialog_text = msg
	add_child(d)
	d.popup_centered()
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)


func _on_sim_event(_mid: int) -> void:
	_refresh_watch()


# ================================================================ eleves

func _build_students_tab() -> void:
	var page := Control.new()
	page.name = "Écrans des élèves"
	tabs.add_child(page)
	thumbs_scroll = ScrollContainer.new()
	thumbs_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumbs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(thumbs_scroll)
	thumbs_grid = GridContainer.new()
	thumbs_grid.add_theme_constant_override("h_separation", 8)
	thumbs_grid.add_theme_constant_override("v_separation", 8)
	thumbs_scroll.add_child(thumbs_grid)
	zoom_layer = Control.new()
	zoom_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zoom_layer.visible = false
	page.add_child(zoom_layer)
	var zbg := ColorRect.new()
	zbg.color = UiTheme.BG
	zbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zoom_layer.add_child(zbg)
	var zv := UiTheme.vbox(4)
	zv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zoom_layer.add_child(zv)
	var zb := UiTheme.hbox(8)
	zv.add_child(zb)
	zb.add_child(UiTheme.button("< Précédent", func() -> void: _zoom_step(-1)))
	zoom_title = UiTheme.label("", 17)
	zoom_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zb.add_child(zoom_title)
	zb.add_child(UiTheme.button("Suivant >", func() -> void: _zoom_step(1)))
	zb.add_child(UiTheme.button("Plein écran", func() -> void:
		var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)))
	zb.add_child(UiTheme.button("Fermer", _close_zoom, UiTheme.PANEL_LIGHT))
	var holder := Control.new()
	holder.name = "ZoomHolder"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	zv.add_child(holder)


func _sorted_keys() -> Array:
	var keys: Array = Net.lobby["students"].keys()
	keys.sort_custom(func(a, b) -> bool:
		var sa: Dictionary = Net.lobby["students"][a]
		var sb: Dictionary = Net.lobby["students"][b]
		if sa["online"] != sb["online"]:
			return sa["online"]
		return str(sa["name"]).naturalnocasecmp_to(str(sb["name"])) < 0)
	return keys


func _refresh_thumbs() -> void:
	var keys := _sorted_keys()
	for k in thumbs.keys():
		if not keys.has(k):
			thumbs[k]["box"].queue_free()
			thumbs.erase(k)
	var n := keys.size()
	var cols := 1
	if n > 1: cols = 2
	if n > 4: cols = 3
	if n > 9: cols = 4
	if n > 16: cols = 5
	if n > 25: cols = 6
	thumbs_grid.columns = cols
	var avail := 1240.0
	var w := floorf((avail - (cols - 1) * 8.0) / cols)
	var hgt := floorf(w * 9.0 / 16.0)
	var i := 0
	for k in keys:
		var st: Dictionary = Net.lobby["students"][k]
		if not thumbs.has(k):
			var box := UiTheme.vbox(2)
			var lbl := UiTheme.label("", 14)
			box.add_child(lbl)
			var mv := MirrorView.new()
			mv.setup(k, false)
			mv.clicked.connect(_open_zoom)
			box.add_child(mv)
			thumbs_grid.add_child(box)
			thumbs[k] = {"box": box, "view": mv, "label": lbl}
		var t: Dictionary = thumbs[k]
		t["view"].custom_minimum_size = Vector2(w, hgt)
		var gname := ""
		if Net.lobby["groups"].has(st["group"]):
			gname = " - " + str(Net.lobby["groups"][st["group"]]["name"])
		t["label"].text = str(st["name"]) + gname + ("" if st["online"] else " (déconnecté)")
		t["label"].add_theme_color_override("font_color", UiTheme.TEXT if st["online"] else UiTheme.TEXT_DIM)
		thumbs_grid.move_child(t["box"], i)
		i += 1
	if n == 0 and thumbs_grid.get_child_count() == 0:
		pass


func _open_zoom(k: String) -> void:
	zoom_key = k
	if zoom_view != null:
		zoom_view.queue_free()
	zoom_view = MirrorView.new()
	zoom_view.setup(k, true)
	var holder: Control = zoom_layer.find_child("ZoomHolder", true, false)
	zoom_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(zoom_view)
	zoom_title.text = str(Net.lobby["students"].get(k, {}).get("name", k))
	# l'ecran de l'eleve prend toute la fenetre (par-dessus les onglets)
	if zoom_layer.get_parent() != self:
		zoom_layer.reparent(self, false)
		zoom_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zoom_layer.move_to_front()
	zoom_layer.visible = true


func _close_zoom() -> void:
	zoom_layer.visible = false
	if zoom_view != null:
		zoom_view.queue_free()
		zoom_view = null
	zoom_key = ""


func _zoom_step(d: int) -> void:
	var keys := _sorted_keys()
	if keys.is_empty():
		return
	var i := keys.find(zoom_key)
	_open_zoom(keys[(i + d + keys.size()) % keys.size()])


# ================================================================ groupes

func _build_groups_tab() -> void:
	var page := UiTheme.hbox(12)
	page.name = "Équipes"
	tabs.add_child(page)
	var left := UiTheme.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(left)
	left.add_child(UiTheme.label("Élèves et leur équipe", 17, UiTheme.WARN))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	groups_students = UiTheme.vbox(4)
	groups_students.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(groups_students)
	var right := UiTheme.vbox(8)
	right.custom_minimum_size.x = 520
	page.add_child(right)
	right.add_child(UiTheme.label("Équipes", 17, UiTheme.WARN))
	var r1 := UiTheme.hbox(6)
	right.add_child(r1)
	group_name_edit = LineEdit.new()
	group_name_edit.placeholder_text = "Nom de la nouvelle équipe"
	group_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(group_name_edit)
	r1.add_child(UiTheme.button("Créer l'équipe", _create_group, UiTheme.GOOD))
	var r2 := UiTheme.hbox(6)
	right.add_child(r2)
	r2.add_child(UiTheme.label("Équipes au hasard de"))
	group_size_spin = SpinBox.new()
	group_size_spin.min_value = 1
	group_size_spin.max_value = 15
	group_size_spin.value = 2
	r2.add_child(group_size_spin)
	r2.add_child(UiTheme.label("élève(s)"))
	r2.add_child(UiTheme.button("Mélanger", _auto_groups, UiTheme.ACCENT))
	right.add_child(UiTheme.button("Oublier les élèves déconnectés", func() -> void:
		Net.master_cmd("m_kick_offline")))
	var sc2 := ScrollContainer.new()
	sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sc2)
	groups_list = UiTheme.vbox(6)
	groups_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(groups_list)


func _create_group() -> void:
	Net.master_cmd("m_group_create", [group_name_edit.text])
	group_name_edit.text = ""


func _auto_groups() -> void:
	Net.master_cmd("m_groups_auto", [int(group_size_spin.value)])


func _sorted_groups() -> Array:
	var gids: Array = Net.lobby["groups"].keys()
	gids.sort_custom(func(a, b) -> bool: return int(str(a).substr(1)) < int(str(b).substr(1)))
	return gids


func _refresh_groups() -> void:
	for c in groups_students.get_children():
		c.queue_free()
	var gids := _sorted_groups()
	for k in _sorted_keys():
		var st: Dictionary = Net.lobby["students"][k]
		var row := UiTheme.hbox(8)
		var nl := UiTheme.label(str(st["name"]), 15, UiTheme.TEXT if st["online"] else UiTheme.TEXT_DIM)
		nl.custom_minimum_size.x = 220
		row.add_child(nl)
		var o := OptionButton.new()
		o.focus_mode = Control.FOCUS_NONE
		o.add_item("- aucune équipe -")
		var sel := 0
		for i in gids.size():
			o.add_item(str(Net.lobby["groups"][gids[i]]["name"]))
			if st["group"] == gids[i]:
				sel = i + 1
		o.select(sel)
		var key: String = k
		o.item_selected.connect(func(i: int) -> void:
			Net.master_cmd("m_group_set", [key, "" if i == 0 else gids[i - 1]]))
		row.add_child(o)
		groups_students.add_child(row)
	for c in groups_list.get_children():
		c.queue_free()
	for gid in gids:
		var g: Dictionary = Net.lobby["groups"][gid]
		var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 6)
		var row := UiTheme.hbox(8)
		p.add_child(row)
		var sw := ColorRect.new()
		sw.color = Simulation.team_color(int(g["color"]))
		sw.custom_minimum_size = Vector2(14, 14)
		row.add_child(sw)
		var members: Array = []
		for k in Net.lobby["students"]:
			if Net.lobby["students"][k]["group"] == gid:
				members.append(str(Net.lobby["students"][k]["name"]))
		var l := UiTheme.label("%s : %s" % [g["name"], ", ".join(PackedStringArray(members)) if not members.is_empty() else "(vide)"], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		var g_id: String = gid
		row.add_child(UiTheme.button("Supprimer", func() -> void: Net.master_cmd("m_group_delete", [g_id])))
		groups_list.add_child(p)
	if gids.is_empty():
		groups_list.add_child(UiTheme.label("Aucune équipe pour l'instant.", 14, UiTheme.TEXT_DIM))


# ================================================================ matchs

func _row(parent: Control, title: String, ctrl: Control) -> HBoxContainer:
	var r := UiTheme.hbox(8)
	var l := UiTheme.label(title)
	l.custom_minimum_size.x = 150
	r.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(ctrl)
	parent.add_child(r)
	return r


func _opt(items: Array) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for it in items:
		o.add_item(str(it[1]) if it is Array else str(it))
	return o


func _build_matches_tab() -> void:
	var page := UiTheme.hbox(12)
	page.name = "Matchs"
	tabs.add_child(page)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size.x = 600
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(lsc)
	var form := UiTheme.vbox(8)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lsc.add_child(form)
	form.add_child(UiTheme.label("Nouveau match", 17, UiTheme.WARN))
	var maps: Array = []
	for id in Maps.ids():
		maps.append(Maps.display_name(id))
	map_opt = _opt(maps)
	map_opt.item_selected.connect(_match_map_selected)
	_row(form, "Jeu", map_opt)
	fmt_opt = _opt(FORMATS)
	fmt_opt.select(1)
	fmt_opt.set_item_text(1, "Course de classe")
	fmt_opt.item_selected.connect(func(_i: int) -> void: _update_form())
	_row(form, "Format", fmt_opt)
	size_opt = _opt(["1 contre 1", "2 contre 2", "3 contre 3", "4 contre 4", "5 contre 5"])
	size_row = _row(form, "Équipes", size_opt)
	pair_check = CheckBox.new()
	pair_check.text = "Tirer au sort les rencontres (sinon toutes les équipes ensemble)"
	pair_check.button_pressed = true
	form.add_child(pair_check)
	prep_opt = _opt(PREPS)
	prep_opt.select(2)
	_row(form, "Préparation", prep_opt)
	dur_opt = _opt(DURATIONS)
	dur_opt.select(1)
	_row(form, "Durée max", dur_opt)
	students_section = UiTheme.vbox(6)
	form.add_child(students_section)
	var pr := UiTheme.hbox(6)
	students_section.add_child(pr)
	pr.add_child(UiTheme.label("Participants"))
	pr.add_child(UiTheme.button("Tous", func() -> void: _select_all(true)))
	pr.add_child(UiTheme.button("Aucun", func() -> void: _select_all(false)))
	pool_opt = OptionButton.new()
	pool_opt.focus_mode = Control.FOCUS_NONE
	pool_opt.item_selected.connect(_on_pool)
	pr.add_child(pool_opt)
	students_box = GridContainer.new()
	students_box.columns = 3
	students_section.add_child(students_box)
	groups_section = UiTheme.vbox(6)
	form.add_child(groups_section)
	groups_section.add_child(UiTheme.label("Équipes qui jouent"))
	groups_box = UiTheme.vbox(4)
	groups_section.add_child(groups_box)
	form.add_child(UiTheme.button("Créer le(s) match(s)", _create_matches, UiTheme.GOOD))
	form.add_child(UiTheme.label("Pendant la préparation, les élèves peuvent tester leur programme.\nAu GO, le programme de chacun est envoyé à son robot.\nEn combat, ils peuvent renvoyer un nouveau programme pendant le match.", 13, UiTheme.TEXT_DIM))
	# liste des matchs
	var right := UiTheme.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(right)
	var rb := UiTheme.hbox(6)
	right.add_child(rb)
	rb.add_child(UiTheme.label("Matchs", 17, UiTheme.WARN))
	rb.add_child(UiTheme.spacer())
	rb.add_child(UiTheme.button("GO pour tous !", func() -> void: Net.master_cmd("m_go", [-1]), UiTheme.GOOD))
	rb.add_child(UiTheme.button("Tout arrêter", func() -> void: Net.master_cmd("m_stop", [-1]), UiTheme.BAD.darkened(0.2)))
	rb.add_child(UiTheme.button("Effacer terminés", func() -> void: Net.master_cmd("m_clear_ended")))
	var msc := ScrollContainer.new()
	msc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(msc)
	matches_list = UiTheme.vbox(6)
	matches_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msc.add_child(matches_list)
	tests_label = UiTheme.label("", 13, UiTheme.TEXT_DIM)
	tests_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(tests_label)
	_update_form()


func _update_form() -> void:
	var fmt: String = FORMATS[fmt_opt.selected][0]
	size_row.visible = fmt == "random"
	pair_check.visible = fmt == "groups"
	students_section.visible = fmt != "groups"
	groups_section.visible = fmt == "groups"


func _match_map_selected(index: int) -> void:
	var race := Maps.mode_of(Maps.ids()[index]) == "race"
	fmt_opt.set_item_text(1, "Course de classe" if race else FORMATS[1][1])
	_update_form()


func _select_all(on: bool) -> void:
	for k in Net.lobby["students"]:
		sel_students[k] = on
	_refresh_match_form()


func _on_pool(i: int) -> void:
	if i == 0:
		return
	var gids := _sorted_groups()
	var gid = gids[i - 1]
	for k in Net.lobby["students"]:
		sel_students[k] = Net.lobby["students"][k]["group"] == gid
	pool_opt.select(0)
	_refresh_match_form()


func _refresh_match_form() -> void:
	for c in students_box.get_children():
		c.queue_free()
	for k in _sorted_keys():
		var st: Dictionary = Net.lobby["students"][k]
		if not st["online"]:
			continue
		if not sel_students.has(k):
			sel_students[k] = true
		var cb := CheckBox.new()
		cb.text = str(st["name"])
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = sel_students[k]
		var key: String = k
		cb.toggled.connect(func(on: bool) -> void: sel_students[key] = on)
		students_box.add_child(cb)
	pool_opt.clear()
	pool_opt.add_item("Parmi l'équipe...")
	var gids := _sorted_groups()
	for gid in gids:
		pool_opt.add_item(str(Net.lobby["groups"][gid]["name"]))
	for c in groups_box.get_children():
		c.queue_free()
	for gid in gids:
		if not sel_groups.has(gid):
			sel_groups[gid] = true
		var cb := CheckBox.new()
		var n := 0
		for k in Net.lobby["students"]:
			if Net.lobby["students"][k]["group"] == gid and Net.lobby["students"][k]["online"]:
				n += 1
		cb.text = "%s (%d connecté%s)" % [Net.lobby["groups"][gid]["name"], n, "s" if n > 1 else ""]
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = sel_groups[gid]
		var g_id: String = gid
		cb.toggled.connect(func(on: bool) -> void: sel_groups[g_id] = on)
		groups_box.add_child(cb)
	if gids.is_empty():
		groups_box.add_child(UiTheme.label("Crée d'abord des équipes dans l'onglet Équipes.", 13, UiTheme.TEXT_DIM))


func _create_matches() -> void:
	var studs: Array = []
	for k in sel_students:
		if sel_students[k] and Net.lobby["students"].has(k) and Net.lobby["students"][k]["online"]:
			studs.append(k)
	var grps: Array = []
	for g in sel_groups:
		if sel_groups[g] and Net.lobby["groups"].has(g):
			grps.append(g)
	var cfg := {
		"map": Maps.ids()[map_opt.selected],
		"format": FORMATS[fmt_opt.selected][0],
		"students": studs,
		"groups": grps,
		"pair_groups": pair_check.button_pressed,
		"team_size": size_opt.selected + 1,
		"duration": DURATIONS[dur_opt.selected][0],
		"prep": PREPS[prep_opt.selected][0],
	}
	Net.master_cmd("m_create_matches", [cfg])


func _phase_text(mid: int, m: Dictionary) -> String:
	match str(m["phase"]):
		"prep":
			var left := Net.prep_left(mid)
			return "Préparation " + (UiTheme.fmt_time(left) if left >= 0.0 else "(attend le GO)")
		"run":
			return "En cours"
		"end":
			return "Terminé"
	return ""


func _refresh_matches() -> void:
	for c in matches_list.get_children():
		c.queue_free()
	_phase_labels.clear()
	var ids: Array = Net.lobby["matches"].keys()
	ids.sort()
	var tests: Array = []
	var any := false
	for mid in ids:
		var m: Dictionary = Net.lobby["matches"][mid]
		if m["kind"] == "test":
			var nm: String = Net.lobby["students"].get(m["owner"], {}).get("name", m["owner"])
			tests.append("%s (%s)" % [nm, Maps.display_name(m["map"])])
			continue
		any = true
		var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 6)
		var row := UiTheme.hbox(8)
		p.add_child(row)
		var v := UiTheme.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		var tl := UiTheme.label(str(m["title"]), 15)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(tl)
		var pl := UiTheme.label(_phase_text(mid, m), 13,
			UiTheme.WARN if m["phase"] == "prep" else (UiTheme.GOOD if m["phase"] == "run" else UiTheme.TEXT_DIM))
		v.add_child(pl)
		_phase_labels[mid] = pl
		var id: int = mid
		if m["phase"] == "prep":
			row.add_child(UiTheme.button("GO !", func() -> void: Net.master_cmd("m_go", [id]), UiTheme.GOOD))
		else:
			row.add_child(UiTheme.button("Regarder", func() -> void: _watch(id), UiTheme.ACCENT))
		if m["phase"] != "end":
			row.add_child(UiTheme.button("Arrêter", func() -> void: Net.master_cmd("m_stop", [id])))
		matches_list.add_child(p)
	if not any:
		matches_list.add_child(UiTheme.label("Aucun match. Crée-en un avec le formulaire à gauche.", 14, UiTheme.TEXT_DIM))
	tests_label.text = ("Tests en cours : " + ", ".join(PackedStringArray(tests))) if not tests.is_empty() else ""


# ================================================================ arene

func _build_arena_tab() -> void:
	var page := UiTheme.hbox(12)
	page.name = "Arène"
	tabs.add_child(page)
	arena = ArenaView.new()
	arena.custom_minimum_size = Vector2(620, 620)
	page.add_child(arena)
	var right := UiTheme.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(right)
	watch_opt = OptionButton.new()
	watch_opt.focus_mode = Control.FOCUS_NONE
	watch_opt.item_selected.connect(_on_watch_selected)
	right.add_child(watch_opt)
	var p := UiTheme.panel(UiTheme.PANEL, 8)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(p)
	score_text = RichTextLabel.new()
	score_text.bbcode_enabled = true
	p.add_child(score_text)


func _on_watch_selected(i: int) -> void:
	if i >= 0 and i < watch_ids.size():
		arena.set_sim(watch_ids[i])


func _watch(mid: int) -> void:
	_refresh_watch()
	arena.set_sim(mid)
	var i := watch_ids.find(mid)
	if i >= 0:
		watch_opt.select(i)
	tabs.current_tab = 3


func _refresh_watch() -> void:
	watch_ids.clear()
	watch_opt.clear()
	var ids: Array = Net.sims.keys()
	ids.sort()
	for mid in ids:
		watch_ids.append(mid)
		watch_opt.add_item(str(Net.sims[mid]["info"]["title"]))
	var i := watch_ids.find(arena.mid)
	if i >= 0:
		watch_opt.select(i)
	elif not watch_ids.is_empty():
		var last: int = watch_ids.back()
		arena.set_sim(last)
		watch_opt.select(watch_ids.size() - 1)
	else:
		arena.set_sim(-1)


func _refresh_scores() -> void:
	var mid := arena.mid
	if mid < 0 or not Net.sims.has(mid):
		score_text.text = "Aucune partie à regarder."
		return
	var sim: Dictionary = Net.sims[mid]
	var snap: Dictionary = sim["snap"]
	var meta: Array = sim["info"]["meta"]
	var race := Maps.mode_of(sim["info"]["map"]) == "race"
	var t := "[b]%s[/b]\n\n" % sim["info"]["title"]
	if not snap.is_empty():
		for i in mini(meta.size(), snap["r"].size()):
			var r: Array = snap["r"][i]
			var line := "[color=#%s]■[/color] %s : " % [meta[i]["color"], meta[i]["name"]]
			if race:
				line += "x%.1f (%d blocs)" % [float(meta[i]["sf"]), int(meta[i]["nb"])]
				if int(r[4]) & 8:
					line += " - arrivé en %.2f s" % float(r[10])
				else:
					line += " - x %d, y %d" % [int(r[0]), int(Maps.SIZE - float(r[1]))]
				if int(r[11]) > 0:
					line += " - %d chute(s)" % int(r[11])
			else:
				line += "vie %d, détruits %d, détruit %d fois" % [int(r[3]), int(r[7]), int(r[9])]
			t += line + "\n"
	var res = sim["res"]
	if res != null:
		t += "\n[b]Classement[/b]\n"
		var pos := 1
		for e in res["ranking"]:
			t += "%d. %s : %s\n" % [int(e.get("rank", pos)), e["name"], e["txt"]]
			pos += 1
		if res["teams"].size() > 1:
			t += "\n[b]Équipes[/b]\n"
			for e in res["teams"]:
				t += "%s : %d points\n" % [e["name"], e["score"]]
	score_text.text = t


# ================================================================ mises a jour

func _on_lobby() -> void:
	lock_btn.set_pressed_no_signal(Net.lobby["locked"])
	_update_info()
	_refresh_thumbs()
	_refresh_groups()
	_refresh_match_form()
	_refresh_matches()
	_refresh_watch()
	_refresh_rts()


# ================================================================ strategie (RTS)

func _build_rts_tab() -> void:
	var page := UiTheme.hbox(12)
	page.name = "Stratégie"
	tabs.add_child(page)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = 620
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(sc)
	var form := UiTheme.vbox(8)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(form)
	form.add_child(UiTheme.label("Partie de stratégie pour la classe", 17, UiTheme.WARN))
	var opts := {
		"teams": [["solo", "Chacun pour soi"], ["groups", "Par équipes (onglet Équipes)"]],
		"size": [["petite", "Petite carte"], ["moyenne", "Carte moyenne"], ["grande", "Grande carte"]],
		"biome": [],
		"ais": [[0, "Aucun ordinateur"], [1, "1 ordinateur"], [2, "2 ordinateurs"]],
		"ai_level": [["facile", "Ordinateur facile"], ["moyen", "Ordinateur moyen"], ["difficile", "Ordinateur difficile"]],
		"start": [[0, "Peu de ressources"], [1, "Ressources normales"], [2, "Beaucoup de ressources"]],
		"res_mult": [[1, "Ressources faibles (×1)"], [2, "Ressources normales (×2)"], [4, "Ressources élevées (×4)"],
			[10, "Ressources énormes (×10)"]],
		"pop_max": [[50, "50 habitants max"], [100, "100 habitants max"], [200, "200 habitants max"]],
		"time_limit": [[0, "Sans limite de temps"], [900, "15 minutes (meilleur score)"], [1800, "30 minutes (meilleur score)"]],
		"control": [["libre", "Souris et programmes"], ["programmes", "Programmes seulement"]],
	}
	for b in RtsData.biomes():
		opts["biome"].append([b, str(RtsData.biomes()[b].get("label", b)).capitalize()])
	var titles := {"teams": "Équipes", "size": "Carte", "biome": "Paysage", "ais": "Ordinateurs", "ai_level": "Niveau",
		"start": "Départ", "res_mult": "Sur la carte", "pop_max": "Population", "time_limit": "Durée", "control": "Commandes"}
	for k in opts:
		var o := _opt(opts[k])
		o.set_meta("vals", opts[k])
		if k in ["size", "start", "pop_max", "res_mult"]:
			o.select(1 if k != "pop_max" else 2)
		elif k == "control":
			o.select(1)   # par defaut : programmes seulement
		rts_opts[k] = o
		_row(form, titles[k], o)
	var pr := UiTheme.hbox(6)
	form.add_child(pr)
	pr.add_child(UiTheme.label("Joueurs"))
	pr.add_child(UiTheme.button("Tous", func() -> void:
		for c in rts_checks.values():
			(c as CheckBox).button_pressed = true))
	pr.add_child(UiTheme.button("Aucun", func() -> void:
		for c in rts_checks.values():
			(c as CheckBox).button_pressed = false))
	rts_students = GridContainer.new()
	rts_students.columns = 3
	form.add_child(rts_students)
	form.add_child(UiTheme.button("Lancer la partie de stratégie", _rts_create, UiTheme.GOOD))
	form.add_child(UiTheme.label("Chaque élève dirige une civilisation avec la souris et ses programmes.\nLe serveur fait tourner la partie : chacun ne voit que ce que ses unités voient.", 13, UiTheme.TEXT_DIM))
	var right := UiTheme.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(right)
	right.add_child(UiTheme.label("Partie en cours", 17, UiTheme.WARN))
	rts_status = UiTheme.label("Aucune partie.", 15, UiTheme.TEXT_DIM)
	rts_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(rts_status)
	var rb := UiTheme.hbox(6)
	right.add_child(rb)
	rb.add_child(UiTheme.button("Regarder", _rts_watch, UiTheme.ACCENT))
	rb.add_child(UiTheme.button("Pause", func() -> void: Net.master_cmd("m_rts_ctl", ["pause", 0.0])))
	rb.add_child(UiTheme.button("Reprendre", func() -> void: Net.master_cmd("m_rts_ctl", ["resume", 0.0])))
	rb.add_child(UiTheme.button("Arrêter la partie", func() -> void: Net.master_cmd("m_rts_ctl", ["stop", 0.0]), UiTheme.BAD.darkened(0.2)))
	right.add_child(UiTheme.label("« Regarder » : tu vois toute la carte, ou une civilisation au choix\n(avec ses programmes et sa console).", 13, UiTheme.TEXT_DIM))


func _build_rpg_tab() -> void:
	var page := UiTheme.hbox(12)
	page.name = "Jeu de rôle"
	tabs.add_child(page)
	var form := UiTheme.vbox(8)
	form.custom_minimum_size.x = 380
	page.add_child(form)
	form.add_child(UiTheme.label("Monde de la classe", 17, UiTheme.WARN))
	rpg_state = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	rpg_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(rpg_state)
	var mults := [[0.5, "×0,5"], [1.0, "×1"], [2.0, "×2"], [3.0, "×3"], [5.0, "×5"]]
	var titles := {"xp": "XP gagnée", "sp": "SP gagnés", "or": "Or gagné", "butin": "Butin"}
	for k in ["xp", "sp", "or", "butin"]:
		var o := _opt(mults)
		o.set_meta("vals", mults)
		o.select(1)
		o.item_selected.connect(func(_i: int) -> void: _rpg_send_settings())
		rpg_opts[k] = o
		_row(form, titles[k], o)
	var ctl := [["libre", "Souris et programmes"], ["programmes", "Programmes seulement"]]
	var oc := _opt(ctl)
	oc.set_meta("vals", ctl)
	oc.item_selected.connect(func(_i: int) -> void: _rpg_send_settings())
	rpg_opts["control"] = oc
	_row(form, "Commandes", oc)
	var b1 := UiTheme.hbox(6)
	form.add_child(b1)
	b1.add_child(UiTheme.button("Pause", func() -> void: Net.master_cmd("m_rpg_ctl", ["settings", {"paused": true}])))
	b1.add_child(UiTheme.button("Reprendre", func() -> void: Net.master_cmd("m_rpg_ctl", ["settings", {"paused": false}]), UiTheme.GOOD.darkened(0.2)))
	var b2 := UiTheme.hbox(6)
	form.add_child(b2)
	b2.add_child(UiTheme.button("Tout le monde en ville", func() -> void: Net.master_cmd("m_rpg_ctl", ["home_all", {}])))
	b2.add_child(UiTheme.button("Arrêter tous les programmes", func() -> void: Net.master_cmd("m_rpg_ctl", ["stop_all", {}]), UiTheme.BAD.darkened(0.3)))
	var b3 := UiTheme.hbox(6)
	form.add_child(b3)
	b3.add_child(UiTheme.button("Donner à tous", func() -> void: _rpg_give_dialog("", "classe", ""), UiTheme.GOOD.darkened(0.2)))
	var mh := UiTheme.hbox(6)
	form.add_child(mh)
	rpg_msg = LineEdit.new()
	rpg_msg.placeholder_text = "Message à toute la classe"
	rpg_msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rpg_msg.text_submitted.connect(func(_t: String) -> void: _rpg_say())
	mh.add_child(rpg_msg)
	mh.add_child(UiTheme.button("Envoyer", _rpg_say, UiTheme.ACCENT))
	form.add_child(UiTheme.label("Les élèves entrent dans ce monde avec la carte « Jeu de rôle ».\nLeurs Gloupons sont sauvegardés sur le serveur.", 13, UiTheme.TEXT_DIM))
	var right := UiTheme.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(right)
	right.add_child(UiTheme.label("Gloupons connectés", 17, UiTheme.WARN))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	rpg_list = UiTheme.vbox(4)
	rpg_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(rpg_list)


func _rpg_send_settings() -> void:
	var m := {}
	for k in ["xp", "sp", "or", "butin"]:
		var o: OptionButton = rpg_opts[k]
		m[k] = float((o.get_meta("vals") as Array)[o.selected][0])
	var oc: OptionButton = rpg_opts["control"]
	Net.master_cmd("m_rpg_ctl", ["settings", {"mult": m, "control": (oc.get_meta("vals") as Array)[oc.selected][0]}])


func _rpg_say() -> void:
	var t := rpg_msg.text.strip_edges()
	if t != "":
		Net.master_cmd("m_rpg_ctl", ["say", {"txt": t}])
		rpg_msg.text = ""


func _refresh_rpg() -> void:
	if rpg_list == null:
		return
	var st: Dictionary = Net.rpg_status.get("settings", {})
	var rows: Array = Net.rpg_status.get("rows", [])
	rpg_state.text = ("❚❚ Monde en PAUSE" if st.get("paused", false) else "▶ Le monde tourne") + " · %d Gloupon(s) connecté(s)" % rows.size()
	# reglages actuels dans les listes
	var m: Dictionary = st.get("mult", {})
	for k in ["xp", "sp", "or", "butin"]:
		var o: OptionButton = rpg_opts[k]
		var vals: Array = o.get_meta("vals")
		for i in vals.size():
			if is_equal_approx(float(vals[i][0]), float(m.get(k, 1.0))):
				o.select(i)
	var oc: OptionButton = rpg_opts["control"]
	oc.select(1 if str(st.get("control", "libre")) == "programmes" else 0)
	var sig := JSON.stringify(rows)
	if sig == _rpg_sig:
		return
	_rpg_sig = sig
	for c in rpg_list.get_children():
		c.queue_free()
	if rows.is_empty():
		rpg_list.add_child(UiTheme.label("Personne dans le monde pour l'instant.", 14, UiTheme.TEXT_DIM))
	for r in rows:
		var p := UiTheme.panel(UiTheme.PANEL_LIGHT, 6)
		rpg_list.add_child(p)
		var h := UiTheme.hbox(8)
		p.add_child(h)
		var who := str(r["compte"]).trim_prefix("eleve_").trim_prefix("compte_")
		var monde := str(r.get("monde", "classe"))
		var l := UiTheme.label("%s (%s)%s — niv. %s · %s\nvie %d %% · %s · %d monstres · %d or · %s" % [r["nom"], who, "  [monde principal]" if monde == "main" else "", RpgData.niveau_txt(int(r["niveau"])),
			r["lieu"], int(r["vie"]), "K.O." if bool(r["mort"]) else str(r["tache"]), int(r["monstres"]), int(r["or"]),
			("programme ● (%d blocs)" % int(r["blocs"])) if bool(r["prog"]) else ("programme arrêté (%d blocs)" % int(r["blocs"]))], 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var cid := str(r["cid"])
		h.add_child(UiTheme.button("Programme", func() -> void: Net.master_cmd("m_rpg_ctl", ["prog", {"cid": cid, "monde": monde}]), UiTheme.ACCENT))
		if bool(r["prog"]):
			h.add_child(UiTheme.button("Arrêter", func() -> void: Net.master_cmd("m_rpg_ctl", ["stop_prog", {"cid": cid, "monde": monde}]), UiTheme.BAD.darkened(0.3)))
		h.add_child(UiTheme.button("En ville", func() -> void: Net.master_cmd("m_rpg_ctl", ["home", {"cid": cid, "monde": monde}])))
		var nom := str(r["nom"])
		h.add_child(UiTheme.button("Donner", func() -> void: _rpg_give_dialog(cid, monde, nom), UiTheme.GOOD.darkened(0.2)))
		if int(r.get("memoire", 0)) > 0:
			var fb := UiTheme.button("Effacer sa sauvegarde (%d)" % int(r["memoire"]), func() -> void:
				Net.master_cmd("m_rpg_ctl", ["forget", {"cid": cid, "monde": monde}]), UiTheme.BAD.darkened(0.5))
			fb.tooltip_text = "Variables et listes sauvegardées par son programme (blocs « sauvegarder »)."
			h.add_child(fb)


const GIVE_CATS := [["", "Toutes les catégories"], ["arme", "Armes"], ["armure", "Armures"], ["bijou", "Bijoux"],
	["potion", "Potions"], ["elixir", "Élixirs"], ["parchemin", "Parchemins"], ["poudre", "Poudres"],
	["element", "Éléments"], ["tablette", "Tablettes"], ["butin", "Butins et trophées"], ["familier", "Familiers"],
	["transport", "Transports (cartes)"], ["marchandise", "Marchandises"]]


## Donner un objet, de l'or, de l'XP ou des SP a un Gloupon (cid vide = a tous les Gloupons connectes).
func _rpg_give_dialog(cid: String, monde: String, nom: String) -> void:
	var win := ConfirmationDialog.new()
	win.title = "Donner à tous les Gloupons connectés" if cid == "" else "Donner à %s" % nom
	win.ok_button_text = "Donner"
	win.cancel_button_text = "Fermer"
	win.size = Vector2i(760, 640)
	var v := UiTheme.vbox(8)
	win.add_child(v)
	var top := UiTheme.hbox(6)
	v.add_child(top)
	var cat := _opt(GIVE_CATS)
	top.add_child(cat)
	var find := LineEdit.new()
	find.placeholder_text = "Chercher un objet…"
	find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(find)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(720, 380)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2i(32, 32)
	v.add_child(list)
	var ids: Array = []
	var fill := func() -> void:
		list.clear()
		ids.clear()
		var want := str(GIVE_CATS[cat.selected][0])
		var q := find.text.strip_edges().to_lower()
		var objs: Dictionary = RpgData.section("objets")
		var keys: Array = objs.keys()
		keys.sort_custom(func(a: String, b: String) -> bool:
			var la := int(objs[a].get("niveau", 0))
			var lb := int(objs[b].get("niveau", 0))
			return la < lb if la != lb else str(objs[a].get("label", a)) < str(objs[b].get("label", b)))
		for id: String in keys:
			var d: Dictionary = objs[id]
			if want != "" and str(d.get("type", "")) != want:
				continue
			var lbl := str(d.get("label", id))
			if q != "" and not lbl.to_lower().contains(q):
				continue
			var t := lbl + ("   (niv. %d)" % int(d["niveau"]) if d.has("niveau") else "")
			var ix := list.add_item(t)
			var path := RpgItemIcon.image_path(id)
			if path != "":
				var tex: Texture2D = load(path)
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = RpgItemIcon.image_region(id, tex)
				list.set_item_icon(ix, at)
			ids.append(id)
	cat.item_selected.connect(func(_i: int) -> void: fill.call())
	find.text_changed.connect(func(_t: String) -> void: fill.call())
	fill.call()
	var g := GridContainer.new()
	g.columns = 4
	v.add_child(g)
	var spins := {}
	for k in [["n", "Quantité de l'objet", 1, 100000, 1], ["or", "Or", 0, 100000000, 0], ["xp", "XP", 0, 1000000000, 0], ["sp", "SP", 0, 10000000, 0]]:
		g.add_child(UiTheme.label(str(k[1]), 14))
		var sb := SpinBox.new()
		sb.min_value = k[2]
		sb.max_value = k[3]
		sb.value = k[4]
		sb.custom_minimum_size.x = 160
		g.add_child(sb)
		spins[k[0]] = sb
	var note := UiTheme.label("Choisis un objet dans la liste (ou aucun), et/ou de l'or, de l'XP, des SP.", 13, UiTheme.TEXT_DIM)
	v.add_child(note)
	add_child(win)
	win.get_ok_button().pressed.connect(func() -> void:
		var arg := {"cid": cid, "monde": monde, "or": int(spins["or"].value), "xp": int(spins["xp"].value), "sp": int(spins["sp"].value)}
		var sel := list.get_selected_items()
		if not sel.is_empty():
			arg["item"] = ids[sel[0]]
			arg["n"] = int(spins["n"].value)
		if not arg.has("item") and arg["or"] == 0 and arg["xp"] == 0 and arg["sp"] == 0:
			note.text = "Rien à donner : choisis un objet, ou mets de l'or, de l'XP ou des SP."
			return
		Net.master_cmd("m_rpg_ctl", ["give_all" if cid == "" else "give", arg])
		note.text = "Donné ! (%s)" % ("à tous" if cid == "" else nom))
	win.dialog_hide_on_ok = false
	win.canceled.connect(win.queue_free)
	win.close_requested.connect(win.queue_free)
	win.popup_centered()


func _show_rpg_prog(_cid: String, nom: String, prog: Array) -> void:
	var win := AcceptDialog.new()
	win.title = "Programme de %s" % nom
	win.ok_button_text = "Fermer"
	win.size = Vector2i(1000, 640)
	var ed := BlockEditor.new()
	ed.read_only = true
	ed.custom_minimum_size = Vector2(960, 560)
	win.add_child(ed)
	add_child(win)
	ed.set_mode("rpg")
	ed.set_program(prog if not prog.is_empty() else BlockDefs.sanitize([]))
	win.confirmed.connect(win.queue_free)
	win.canceled.connect(win.queue_free)
	win.popup_centered()


func _refresh_rts() -> void:
	if rts_students == null:
		return
	var keys := _sorted_keys()
	var online: Array = keys.filter(func(k: String) -> bool: return bool(Net.lobby["students"][k]["online"]))
	if online != rts_checks.keys():
		var old := {}
		for k in rts_checks:
			old[k] = (rts_checks[k] as CheckBox).button_pressed
		for c in rts_students.get_children():
			c.queue_free()
		rts_checks = {}
		for k in online:
			var cb := CheckBox.new()
			cb.text = str(Net.lobby["students"][k]["name"])
			cb.button_pressed = old.get(k, true)
			cb.focus_mode = Control.FOCUS_NONE
			rts_students.add_child(cb)
			rts_checks[k] = cb
	rts_status.text = "Une partie est en cours." if Net.lobby.get("rts", false) else "Aucune partie."


func _rts_val(k: String) -> Variant:
	var o: OptionButton = rts_opts[k]
	return (o.get_meta("vals") as Array)[o.selected][0]


func _rts_create() -> void:
	var studs: Array = []
	for k in rts_checks:
		if (rts_checks[k] as CheckBox).button_pressed:
			studs.append(k)
	var cfg := {"students": studs}
	for k in rts_opts:
		cfg[k] = _rts_val(k)
	Net.master_cmd("m_rts_create", [cfg])


func _rts_watch() -> void:
	if Net.rts.is_empty():
		_on_error("Aucune partie de stratégie en cours.")
		return
	var scr := RtsScreen.new()
	scr.quit_requested.connect(scr.queue_free)
	add_child(scr)
	scr.start_remote.call_deferred()


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.3
	for mid in _phase_labels:
		if is_instance_valid(_phase_labels[mid]) and Net.lobby["matches"].has(mid):
			_phase_labels[mid].text = _phase_text(mid, Net.lobby["matches"][mid])
	if tabs.current_tab == 3:
		_refresh_scores()
