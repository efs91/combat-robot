class_name StudentScreen
extends Control
## Ecran de l'eleve : editeur de blocs + arene + infos.
## En mode miroir (mirror_key != ""), le meme ecran est reconstruit chez le maitre
## a partir des donnees envoyees par l'eleve (programme, defilement, souris...).

signal quit_requested

var mirror_key := ""          # non vide = ecran miroir (lecture seule, chez le maitre)
var key := ""
var editor: BlockEditor
var arena: ArenaView
var info: RichTextLabel
var console: RichTextLabel
var _con_mid := -2
var _con_lines: Array = []
var _con_seq := 0
var _con_text := ""
var name_label: Label
var status_label: Label
var speed_label: Label
var map_select: OptionButton
var btn_test: Button
var btn_stop: Button
var btn_live: Button
var btn_quit: Button
var btn_next: Button
var _end_menu: Control
var _end_title: Label
var _end_next: Button
var _campaign: SoloCampaign
var _campaign_map := ""
var _map_ids := Maps.ids()

var _send_t := 0.0
var _ui_t := 0.0
var _info_t := 0.0
var _last_ui := {}
var _dirty_program := false
var _mode_f := ""                # cartes du mode choisi ("race" / "combat"), "" = toutes
var _auto_mid := -1              # match du professeur pour lequel on a deja choisi la carte
var _end_mid := -1               # menu de fin affiche pour cette partie
var _m_modes: ModeMenu = null    # (miroir) ecran de choix du mode, comme chez l'eleve


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	key = mirror_key if mirror_key != "" else Net.my_key
	if mirror_key == "" and Net.offline and Net.offline_mode != "":
		# jeu seul : seulement les cartes du mode choisi dans le menu
		var keep: Array[String] = []
		for id in _map_ids:
			if (Maps.mode_of(id) == "race") == (Net.offline_mode == "race"):
				keep.append(id)
		if not keep.is_empty():
			_map_ids = keep
	_build()
	if mirror_key == "":
		Net.rts_started.connect(_on_rts_started)
		if not Net.rts.is_empty():
			_on_rts_started.call_deferred()
	if mirror_key != "":
		editor.set_read_only(true)
		for b in [btn_test, btn_stop, btn_live, btn_quit]:
			b.disabled = true
		Net.program_changed.connect(_on_mirror_program)
		Net.ui_changed.connect(_on_mirror_ui)
		if Net.programs.has(key):
			editor.set_program(Net.programs[key])
		if Net.ui_states.has(key):
			_on_mirror_ui(key)
	else:
		if Net.offline:
			_campaign = SoloCampaign.new(Net.my_name)
			_campaign_map = _campaign.selected_map()
			if not _map_ids.has(_campaign_map):
				_campaign_map = _map_ids[0]
			map_select.select(_map_ids.find(_campaign_map))
			editor.set_program(_campaign.program(_campaign_map, _legacy_course_program()))
			_refresh_campaign()
		else:
			editor.set_program(_load_local())
		editor.program_changed.connect(_on_program_edited)
		if not (Net.offline and Net.offline_mode != ""):
			_show_modes.call_deferred()   # en classe : on choisit d'abord son mode de jeu
		else:
			Sfx.music("")
		Net.my_program_received.connect(_on_my_program)
		Net.error_msg.connect(_flash)
	Net.lobby_changed.connect(_refresh)
	Net.sim_started.connect(_on_sim_event)
	Net.sim_ended.connect(_on_sim_ended)
	_update_speed()
	_refresh()


func _on_sim_event(_mid: int) -> void:
	_refresh()


func _on_sim_ended(mid: int) -> void:
	if _campaign != null and Net.sims.has(mid):
		var sim: Dictionary = Net.sims[mid]
		if sim["info"]["kind"] == "test":
			for entry in sim["res"]["ranking"]:
				if entry["id"] == key and entry.has("time"):
					_campaign.record_time(sim["info"]["map"], float(entry["time"]))
					_refresh_campaign()
					break
	if Net.sims.has(mid) and Net.sims[mid]["info"]["kind"] == "test" and mirror_key == "":
		_show_end_menu(mid)
	_refresh()


func _show_end_menu(mid: int) -> void:
	var sim: Dictionary = Net.sims[mid]
	var time := -1.0
	for entry in sim["res"].get("ranking", []):
		if entry["id"] == key and entry.has("time"):
			time = float(entry["time"])
	if Maps.mode_of(sim["info"]["map"]) != "race":
		_end_title.text = "Partie terminée !"
	elif time >= 0.0:
		_end_title.text = "Bravo ! Arrivé en %.2f s" % time
	else:
		_end_title.text = "Pas encore arrivé... Essaie encore !"
	_end_next.visible = _next_course() != ""
	_end_menu.visible = true
	_end_mid = mid


func _build_end_menu() -> void:
	_end_menu = CenterContainer.new()
	_end_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_menu.visible = false
	var p := UiTheme.panel(UiTheme.PANEL, 16)
	var v := UiTheme.vbox(10)
	_end_title = UiTheme.label("", 18)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_title)
	var h := UiTheme.hbox(8)
	h.add_child(UiTheme.button("Recommencer", func() -> void:
		_end_menu.visible = false
		_on_test(), UiTheme.GOOD))
	_end_next = UiTheme.button("Course suivante", func() -> void:
		_end_menu.visible = false
		_advance_campaign(), UiTheme.ACCENT)
	h.add_child(_end_next)
	h.add_child(UiTheme.button("Fermer", func() -> void: _end_menu.visible = false))
	v.add_child(h)
	p.add_child(v)
	_end_menu.add_child(p)
	arena.add_child(_end_menu)


func _build() -> void:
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
	# barre du haut
	var top := UiTheme.panel(UiTheme.PANEL, 6)
	root.add_child(top)
	var h := UiTheme.hbox(8)
	top.add_child(h)
	name_label = UiTheme.label("", 17)
	h.add_child(name_label)
	status_label = UiTheme.label("", 15, UiTheme.WARN)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.clip_text = true
	h.add_child(status_label)
	speed_label = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	h.add_child(speed_label)
	map_select = OptionButton.new()
	if mirror_key == "":
		var bu := UiTheme.button("Annuler", func() -> void: editor.undo(), UiTheme.PANEL_LIGHT)
		bu.tooltip_text = "Annuler (Ctrl+Z)"
		h.add_child(bu)
		var br := UiTheme.button("Rétablir", func() -> void: editor.redo(), UiTheme.PANEL_LIGHT)
		br.tooltip_text = "Rétablir (Ctrl+Y)"
		h.add_child(br)
	map_select.focus_mode = Control.FOCUS_NONE
	for id in _map_ids:
		map_select.add_item(Maps.display_name(id))
	map_select.item_selected.connect(_select_map)
	h.add_child(map_select)
	btn_test = UiTheme.button("Tester", _on_test, UiTheme.GOOD)
	h.add_child(btn_test)
	btn_stop = UiTheme.button("Stop", func() -> void: Net.stop_test(), UiTheme.PANEL_LIGHT)
	h.add_child(btn_stop)
	btn_live = UiTheme.button("Envoyer au robot", _on_live, UiTheme.WARN.darkened(0.15))
	btn_live.tooltip_text = "Combat : ton robot recommence avec ton nouveau programme"
	h.add_child(btn_live)
	if mirror_key == "":
		var bmode := UiTheme.button("Modes de jeu", _show_modes, UiTheme.ACCENT.darkened(0.15))
		bmode.tooltip_text = "Changer de mode : Simple, Combat ou Stratégie"
		h.add_child(bmode)
	btn_quit = UiTheme.button("Quitter", func() -> void:
		if mirror_key == "":
			_flush_program()
		quit_requested.emit(), UiTheme.BAD.darkened(0.3))
	h.add_child(btn_quit)
	# corps
	# corps : code | arene, separation a faire glisser (position retenue)
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	editor = BlockEditor.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.custom_minimum_size.x = 420
	body.add_child(editor)
	var right := UiTheme.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size.x = 320
	body.add_child(right)
	var cfg := ConfigFile.new()
	if cfg.load("user://ecran.cfg") == OK:
		body.split_offset = int(cfg.get_value("eleve", "separation", 0))
	body.drag_ended.connect(func() -> void:
		var c := ConfigFile.new()
		c.load("user://ecran.cfg")
		c.set_value("eleve", "separation", body.split_offset)
		c.save("user://ecran.cfg"))
	arena = ArenaView.new()
	arena.custom_minimum_size = Vector2(320, 320)
	arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena.size_flags_stretch_ratio = 4.0
	var arena_tools := UiTheme.hbox(6)
	var grid_toggle := CheckButton.new()
	grid_toggle.text = "Repères"
	grid_toggle.button_pressed = true
	grid_toggle.focus_mode = Control.FOCUS_NONE
	grid_toggle.toggled.connect(func(on: bool) -> void:
		arena.show_grid = on
		arena.queue_redraw())
	grid_toggle.disabled = mirror_key != ""
	arena_tools.add_child(grid_toggle)
	btn_next = UiTheme.button("Niveau suivant", _advance_campaign, UiTheme.ACCENT.darkened(0.3))
	btn_next.visible = false
	arena_tools.add_child(btn_next)
	right.add_child(arena_tools)
	right.add_child(arena)
	_build_end_menu()
	var ip := UiTheme.panel(UiTheme.PANEL, 8)
	ip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ip.custom_minimum_size.y = 90
	right.add_child(ip)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.scroll_active = true
	info.add_theme_font_size_override("normal_font_size", 14)
	info.add_theme_font_size_override("bold_font_size", 14)
	ip.add_child(info)
	# console : "ecrire dans la console" + variables cochees
	var cp := UiTheme.panel(Color("101216"), 8)
	cp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cp.custom_minimum_size.y = 90
	right.add_child(cp)
	console = RichTextLabel.new()
	console.bbcode_enabled = true
	console.scroll_active = true
	console.scroll_following = true
	console.add_theme_font_size_override("normal_font_size", 14)
	console.add_theme_font_size_override("bold_font_size", 14)
	cp.add_child(console)


# ================================================================ programme

func _load_local() -> Array:
	var path := _save_path()
	if path == "" or not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	return BlockDefs.sanitize(JSON.parse_string(f.get_as_text()))


static func load_saved_program(p_name: String) -> Array:
	var path := "user://programme_%s.json" % p_name.to_lower().validate_filename()
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	return BlockDefs.sanitize(JSON.parse_string(f.get_as_text()))


func _save_path() -> String:
	if Net.my_name == "":
		return ""
	return "user://programme_%s.json" % Net.my_name.to_lower().validate_filename()


func _save_local() -> void:
	if _campaign != null:
		_campaign.save_program(_campaign_map, editor.program)
		return
	var path := _save_path()
	if path == "":
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(editor.program))


func _on_program_edited() -> void:
	_dirty_program = true
	_send_t = 0.35
	_update_speed()


func _on_my_program(program: Array) -> void:
	if _campaign == null and not program.is_empty():
		editor.set_program(program.duplicate(true))
		_update_speed()


func _update_speed() -> void:
	var n := BlockDefs.count_blocks(BlockDefs.runnable(editor.program))
	speed_label.text = "%d bloc%s - vitesse en course x%.1f" % [n, "s" if n > 1 else "", BlockDefs.speed_factor(n)]


func _on_test() -> void:
	_end_menu.visible = false
	var map_id := _map_ids[map_select.selected]
	if _campaign != null:
		if not _campaign.unlocked(map_id):
			return
		if map_id != _campaign_map:
			_select_map(map_select.selected)
	_flush_program(_campaign != null)
	Net.request_test(map_id)


func _on_live() -> void:
	_flush_program()
	Net.send_live()
	_flash("Nouveau programme envoyé à ton robot !")


func _flush_program(force_send: bool = false) -> void:
	if _dirty_program or force_send:
		Net.send_program(editor.program)
	if _dirty_program:
		_dirty_program = false
		_save_local()


func _legacy_course_program() -> Array:
	return _load_local() if _campaign_map == _campaign.courses[0] else []


func _select_map(index: int) -> void:
	_end_menu.visible = false
	if _campaign != null:
		var id := _map_ids[index]
		if not _campaign.unlocked(id):
			map_select.select(_map_ids.find(_campaign_map))
			return
		if id != _campaign_map:
			_flush_program()
			Net.stop_test()
			_campaign_map = id
			_campaign.select(id)
			editor.set_program(_campaign.program(id, _legacy_course_program()))
			_update_speed()
	_refresh_campaign()
	_refresh()


func _refresh_campaign() -> void:
	if _campaign == null:
		return
	for i in _map_ids.size():
		var id := _map_ids[i]
		var unlocked := _campaign.unlocked(id)
		var done := _campaign.best_time(id) >= 0.0
		var suffix := " [verrouillé]" if not unlocked else (" ✓" if done else "")
		map_select.set_item_text(i, Maps.display_name(id) + suffix)
		map_select.set_item_disabled(i, not unlocked)
	var index := _campaign.courses.find(_campaign_map)
	btn_next.visible = index >= 0 and index + 1 < _campaign.courses.size() and _campaign.best_time(_campaign_map) >= 0.0


## Course qui suit la carte choisie ("" s'il n'y en a pas, ou si la course
## n'est pas encore reussie en solo).
func _next_course() -> String:
	var courses := Maps.course_ids()
	var cur := _campaign_map if _campaign != null else _map_ids[map_select.selected]
	var index := courses.find(cur)
	if index < 0 or index + 1 >= courses.size():
		return ""
	if _campaign != null and _campaign.best_time(cur) < 0.0:
		return ""
	return courses[index + 1]


func _advance_campaign() -> void:
	var id := _next_course()
	if id != "":
		var next := _map_ids.find(id)
		map_select.select(next)
		_select_map(next)


var _flash_t := 0.0
var _flash_msg := ""


func _flash(msg: String) -> void:
	_flash_msg = msg
	_flash_t = 3.0
	_refresh()


# ================================================================ miroir

func _on_mirror_program(k: String) -> void:
	if k == key:
		editor.set_program(Net.programs[k])
		_update_speed()


func _on_mirror_ui(k: String) -> void:
	if k != key:
		return
	var st: Dictionary = Net.ui_states[k]
	editor.apply_ui_state(st)
	# ecran de choix du mode
	var modes := str(st.get("scr", "")) == "modes"
	if modes and _m_modes == null:
		_m_modes = ModeMenu.new()
		add_child(_m_modes)
	elif not modes and _m_modes != null:
		_m_modes.queue_free()
		_m_modes = null
	# memes cartes (filtre du mode) et meme carte choisie que l'eleve
	var mf := str(st.get("mf", ""))
	if mf != "" and mf != _mode_f:
		_apply_mode_filter(mf)
	var id := str(st.get("map_id", ""))
	var mi := _map_ids.find(id) if id != "" else int(st.get("map", 0))
	if mi != map_select.selected and mi >= 0 and mi < map_select.item_count:
		map_select.select(mi)
		_refresh()
	# menu de fin de partie
	var em := int(st.get("end", -1))
	if em >= 0 and Net.sims.has(em) and Net.sims[em].get("res") != null:
		if not _end_menu.visible or _end_mid != em:
			_show_end_menu(em)
	elif _end_menu.visible:
		_end_menu.visible = false
		_end_mid = -1


# ================================================================ boucle

func _process(delta: float) -> void:
	if mirror_key == "":
		if _send_t > 0.0:
			_send_t -= delta
			if _send_t <= 0.0:
				_flush_program()
		_ui_t -= delta
		if _ui_t <= 0.0:
			_ui_t = 0.1
			var st := editor.get_ui_state()
			var mp := get_global_mouse_position()
			st["m"] = Vector2(roundf(mp.x), roundf(mp.y))
			st["map"] = map_select.selected
			st["map_id"] = _map_ids[map_select.selected] if map_select.selected >= 0 and map_select.selected < _map_ids.size() else ""
			st["mf"] = _mode_f
			st["vs"] = get_viewport_rect().size
			st["end"] = _end_mid if _end_menu.visible else -1
			for ch in get_children():
				if ch is ModeMenu and not ch.is_queued_for_deletion():
					st["scr"] = "modes"
			for ch in get_children():
				if (ch is RpgScreen or ch is RtsScreen) and not ch.is_queued_for_deletion():
					st.merge(ch.mirror_state(), true)
			if st != _last_ui:
				_last_ui = st
				Net.send_ui(st)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_refresh()
	_info_t -= delta
	if _info_t <= 0.0:
		_info_t = 0.25
		_refresh_status()
		_refresh_info()
	_update_console()
	# bloc en cours d'execution
	var mid := arena.mid
	var hl: Variant = 0
	if mid >= 0 and Net.sims.has(mid):
		var idx := _my_index(mid)
		var snap: Dictionary = Net.sims[mid]["snap"]
		if idx >= 0 and not snap.is_empty() and snap["ph"] == "running" and idx < snap["r"].size():
			hl = snap["r"][idx][6]
	editor.set_highlight(hl)


# ================================================================ console

## Recupere les nouvelles lignes de console de mon robot et affiche les variables cochees.
func _update_console() -> void:
	var mid := arena.mid
	if mid != _con_mid:
		_con_mid = mid
		_con_lines = []
		_con_seq = 0
	var r: Array = []
	if mid >= 0 and Net.sims.has(mid):
		var idx := _my_index(mid)
		var snap: Dictionary = Net.sims[mid]["snap"]
		if idx >= 0 and not snap.is_empty() and idx < snap["r"].size():
			r = snap["r"][idx]
	if r.size() > 20:
		for e in r[20]:
			if int(e[0]) > _con_seq:
				_con_seq = int(e[0])
				_con_lines.append(str(e[1]))
		if _con_lines.size() > 200:
			_con_lines = _con_lines.slice(_con_lines.size() - 200)
	var t := "[b]Console[/b]\n"
	for n in BlockDefs.watched(editor.program):
		var lv = _list_value(str(n), r)
		if lv != null:
			t += "[color=#ffb347]%s = %s[/color]\n" % [n, lv]
		else:
			t += "[color=#ffb347]%s = %s[/color]\n" % [n, _var_value(str(n), r)]
	for l in _con_lines:
		t += l.replace("[", "[lb]") + "\n"
	if t != _con_text:
		_con_text = t
		console.text = t


## Contenu d'une liste cochee, en texte ; null si ce n'est pas une liste.
func _list_value(n: String, r: Array):
	if not BlockDefs.BUILTIN_LISTS.has(n) and not BlockDefs.user_lists(editor.program).has(n):
		return null
	var items: Array = []
	if BlockDefs.BUILTIN_LISTS.has(n):
		var mid := arena.mid
		if mid >= 0 and Net.sims.has(mid) and not r.is_empty():
			var meta: Array = Net.sims[mid]["info"]["meta"]
			var rs: Array = Net.sims[mid]["snap"].get("r", [])
			var me := _my_index(mid)
			var allies := n.ends_with("alliés")
			for i in mini(meta.size(), rs.size()):
				if i == me:
					continue
				var m: Dictionary = meta[i]
				var enemy: bool = int(m["team"]) != int(meta[me]["team"]) or m.get("dummy", false)
				var ok: bool = enemy if not allies else (not m.get("dummy", false) and int(m["team"]) == int(meta[me]["team"]))
				if not ok:
					continue
				if n.begins_with("vie"):
					items.append(str(int(rs[i][3])) if int(rs[i][4]) & 1 else "0")
				elif n.begins_with("énergie"):
					items.append(str(int(rs[i][5])))
				else:
					items.append(str(m["name"]))
	elif r.size() > 21:
		for x in (r[21] as Dictionary).get(n, []):
			items.append(Simulation.fmt_num(x) if (x is float or x is int) else str(x))
	return "[" + ", ".join(items) + "]"


func _var_value(n: String, r: Array) -> String:
	if r.size() < 20:
		return "-"
	match n:
		"x": return Simulation.fmt_num(float(r[0]))
		"y": return Simulation.fmt_num(Maps.SIZE - float(r[1]))
		"direction": return Simulation.fmt_num(float(r[2]))
		"vie": return str(int(r[3]))
		"énergie": return str(int(r[5]))
		"sac": return str(int(r[16]))
	var vs: Dictionary = r[19]
	return Simulation.fmt_num(float(vs.get(n, 0.0)))


func _my_index(mid: int) -> int:
	var meta: Array = Net.sims[mid]["info"]["meta"]
	for i in meta.size():
		if meta[i]["id"] == key:
			return i
	return -1


func _refresh() -> void:
	if not is_inside_tree():
		return
	var st: Dictionary = Net.lobby["students"].get(key, {})
	var gname := ""
	if st.has("group") and Net.lobby["groups"].has(st["group"]):
		gname = "  (" + str(Net.lobby["groups"][st["group"]]["name"]) + ")"
	var display_name: String = st.get("name", Net.my_name if mirror_key == "" else key)
	name_label.text = display_name + gname
	# le professeur cree un match : l'eleve passe tout seul sur la bonne carte (une fois par match)
	var mm := Net.match_for(key)
	if mirror_key == "" and _campaign == null and mm >= 0 and mm != _auto_mid:
		_auto_mid = mm
		var mp := str(Net.lobby["matches"][mm]["map"])
		for c in get_children():
			if c is ModeMenu:
				c.queue_free()
		if not _map_ids.has(mp):
			_apply_mode_filter(Maps.mode_of(mp))
		var mi := _map_ids.find(mp)
		if mi >= 0 and mi != map_select.selected:
			map_select.select(mi)
			_select_map(mi)
			return
	var mid := Net.active_sim_for(key)
	if _campaign != null and mid >= 0 and Net.sims[mid]["info"]["map"] != _campaign_map:
		mid = -1
	# un test d'une autre carte : on montre la carte choisie, pas l'ancien test
	if mid >= 0 and Net.sims[mid]["info"]["kind"] == "test" \
			and Net.sims[mid]["info"]["map"] != _map_ids[map_select.selected]:
		mid = -1
	arena.focus_id = key
	if mid >= 0:
		arena.set_sim(mid)
		editor.set_mode(Maps.mode_of(str(Net.sims[mid]["info"]["map"])) if Net.sims.has(mid) else "")
	else:
		arena.set_sim(-1)
		arena.set_map(_map_ids[map_select.selected])
		editor.set_mode(Maps.mode_of(_map_ids[map_select.selected]))
	var running_match := false
	var live := false
	var testing := false
	if mid >= 0 and Net.lobby["matches"].has(mid):
		var m: Dictionary = Net.lobby["matches"][mid]
		running_match = m["kind"] == "match" and m["phase"] == "run"
		live = m["phase"] == "run" and (m["live"] or m["kind"] == "test")
		testing = m["kind"] == "test" and m["phase"] == "run"
		if _campaign != null and Maps.mode_of(m["map"]) == "race":
			live = false
	if mirror_key == "":
		editor.set_read_only(Net.lobby["locked"])
		btn_test.disabled = running_match
		btn_stop.visible = testing
		btn_live.visible = live
	else:
		btn_stop.visible = testing
		btn_live.visible = live
	_refresh_status()
	_refresh_info()


func _refresh_status() -> void:
	if _flash_t > 0.0:
		status_label.text = _flash_msg
		status_label.add_theme_color_override("font_color", UiTheme.GOOD)
		return
	var txt := "Entraînement libre : programme ton robot puis clique sur Tester."
	var col := UiTheme.TEXT_DIM
	if Net.offline:
		txt = "Campagne solo · hors ligne"
	var mm := Net.match_for(key)
	if mm >= 0:
		var m: Dictionary = Net.lobby["matches"][mm]
		if m["phase"] == "prep":
			var left := Net.prep_left(mm)
			if left >= 0.0:
				txt = "Préparation %s - %s : prépare et teste ton programme !" % [UiTheme.fmt_time(left), m["title"]]
			else:
				txt = "Préparation - %s : prépare ton programme, attends le GO !" % m["title"]
			col = UiTheme.WARN
		elif m["phase"] == "run":
			txt = "Match en cours : " + str(m["title"])
			if m["live"]:
				txt += "  (modifie ton programme puis Envoyer au robot)"
			col = UiTheme.GOOD
	if Net.lobby["locked"]:
		txt = "Le professeur a verrouillé les programmes. " + txt
		col = UiTheme.BAD.lightened(0.2)
	status_label.text = txt
	status_label.add_theme_color_override("font_color", col)


func _refresh_info() -> void:
	var mid := arena.mid
	var t := ""
	if mid < 0 or not Net.sims.has(mid):
		var map_id := _map_ids[map_select.selected]
		t += "[b]%s[/b]\n%s\n" % [Maps.display_name(map_id), Maps.objective(map_id)]
		if _campaign != null and _campaign.best_time(map_id) >= 0.0:
			t += "Meilleur temps : %.2f s\n" % _campaign.best_time(map_id)
		t += "\n"
		t += "[b]Aide[/b]\n"
		t += "- Glisse les blocs de la palette vers la zone blanche.\n"
		t += "- Mets des blocs [b]dans[/b] « répéter » ou « si » pour les imbriquer.\n"
		t += "- Pour supprimer un bloc, glisse-le sur la palette.\n"
		t += "- [b]Course[/b] : moins tu utilises de blocs, plus ton robot est rapide !\n"
		t += "- Capteurs : « juste devant » = au contact (30 pas), « devant » = plus loin.\n"
		t += "- « au-dessus » / « en dessous » = le haut / le bas de l'écran.\n"
		info.text = t
		return
	var sim: Dictionary = Net.sims[mid]
	var snap: Dictionary = sim["snap"]
	var meta: Array = sim["info"]["meta"]
	t += "[b]%s[/b]\n" % sim["info"]["title"]
	var idx := _my_index(mid)
	if idx >= 0 and not snap.is_empty():
		var r: Array = snap["r"][idx]
		if Maps.mode_of(sim["info"]["map"]) == "race":
			t += "Vitesse x%.1f (%d blocs)" % [float(meta[idx]["sf"]), int(meta[idx]["nb"])]
			if int(r[11]) > 0:
				t += " - tombé %d fois" % int(r[11])
			if int(r[4]) & 8:
				t += " - [color=#8ac926]ARRIVÉ en %.2f s ![/color]" % float(r[10])
			t += "\n"
		else:
			t += "Vie %d - Énergie %d - Détruits : %d - Détruit %d fois\n" % [int(r[3]), int(r[5]), int(r[7]), int(r[9])]
	var res = sim["res"]
	if res != null:
		t += "\n[b]Résultats[/b]\n"
		var pos := 1
		for e in res["ranking"]:
			var line := "%d. %s : %s" % [int(e.get("rank", pos)), e["name"], e["txt"]]
			if e["id"] == key:
				line = "[color=#ffe14d]" + line + "[/color]"
			t += line + "\n"
			pos += 1
		if res["teams"].size() > 1 and res["ranking"].size() > res["teams"].size():
			t += "\n[b]Équipes[/b]\n"
			for e in res["teams"]:
				t += "%s : %d points\n" % [e["name"], e["score"]]
	info.text = t


## Mode strategie (RTS) par-dessus l'ecran de l'eleve.
## Ecran de choix du mode (Simple / Combat / Strategie), par-dessus l'ecran eleve.
func _show_modes() -> void:
	for c in get_children():
		if c is ModeMenu or c is RtsScreen or c is RpgScreen:
			return   # deja ouvert, ou partie de strategie lancee par le professeur
	var mm := ModeMenu.new()
	mm.back_text = "Quitter"
	add_child(mm)
	mm.chosen.connect(func(m: String) -> void:
		mm.queue_free()
		if m == "rts":
			_open_rts()
		elif m == "rpg":
			var rpg := RpgScreen.new()
			rpg.remote = not Net.offline   # en classe : le monde de la classe, sur le serveur
			rpg.account = "eleve_" + Net.my_name.to_lower().validate_filename()
			rpg.quit_requested.connect(func() -> void:
				rpg.queue_free()
				_show_modes.call_deferred())
			add_child(rpg)
		else:
			Sfx.music("")   # on programme : pas de musique
			_apply_mode_filter(m))
	mm.back.connect(func() -> void:
		mm.queue_free()
		_flush_program()
		quit_requested.emit())


## Ne garde dans la liste des cartes que celles du mode choisi ("race" ou "combat").
func _apply_mode_filter(m: String) -> void:
	_mode_f = m
	var keep: Array[String] = []
	for id in Maps.ids():
		if (Maps.mode_of(id) == "race") == (m == "race"):
			keep.append(id)
	if keep.is_empty():
		return
	var cur := _campaign_map if _campaign != null else _map_ids[map_select.selected]
	_map_ids = keep
	map_select.clear()
	for id in _map_ids:
		map_select.add_item(Maps.display_name(id))
	var idx := _map_ids.find(cur)
	if idx < 0 and _campaign != null:
		idx = maxi(0, _map_ids.find(_campaign.selected_map()))
	idx = maxi(idx, 0)
	map_select.select(idx)
	_select_map(idx)


func _open_rts() -> RtsScreen:
	var rts := RtsScreen.new()
	rts.quit_requested.connect(func() -> void:
		rts.queue_free()
		if mirror_key == "":
			_show_modes.call_deferred())   # retour au choix du mode
	add_child(rts)
	return rts


## Le professeur lance une partie de strategie pour la classe : elle s'ouvre.
func _on_rts_started() -> void:
	if mirror_key != "":
		return
	for c in get_children():
		if c is RtsScreen:
			c.queue_free()
	var rts := _open_rts()
	rts.start_remote.call_deferred()
