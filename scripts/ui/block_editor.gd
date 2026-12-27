class_name BlockEditor
extends HBoxContainer
## Editeur de blocs facon Scratch : palette a gauche, plan de travail libre a droite.
## Les blocs forment des piles posees ou l'on veut. Attraper un bloc emporte ceux du dessous.
## Seules les piles sous "quand le programme est lance" s'executent.
## Glisser sur la palette pour supprimer.

signal program_changed

const HIGHLIGHT := Color("ffe14d")
const BODY_ARM := 14       # largeur du bras gauche des blocs en C

var program: Array = []
## Mode strategie : groupes existants de la civilisation (rempli par l'ecran RTS).
var group_names: Array = []
## Mode strategie : variables / listes communes creees dans les AUTRES programmes.
var shared_vars: Array = []
var shared_lists: Array = []


## Variables de ce programme + variables communes des autres programmes.
func _my_vars() -> Array:
	var out := BlockDefs.user_vars(program)
	for n in shared_vars:
		if not out.has(n):
			out.append(n)
	return out


func _my_lists() -> Array:
	var out := BlockDefs.user_lists(program)
	for n in shared_lists:
		if not out.has(n):
			out.append(n)
	return out
var _lg := Langue.langue
var read_only := false
var level := "dev"            # "dev" ou "auto" (categories de la palette)
var scope_ctx: Array = []     # mode strategie : contextes du programme (global, unit, gatherer, worker, building)
var palier := BlockDefs.BRIQUES.size()   # jeu de role : briques deja donnees par les quetes (toutes, par defaut)
var mode := ""                # mode de la carte (race, combat, harvest) : "" = tout montrer

var palette_panel: PanelContainer
var palette_scroll: ScrollContainer
var palette_box: VBoxContainer
var palette_cats: HFlowContainer
var _cats_side: VBoxContainer     # mode strategie : categories en colonne (beaucoup de categories)
var _cats_side_scroll: ScrollContainer
var level_select: OptionButton
var ws_panel: PanelContainer
var ws_scroll: ScrollContainer
var ws_root: Control
var trash_label: Label

var _lists: Array = []        # zones de depot : {node, arr, depth, anc}
var _widgets := {}            # id -> PanelContainer
var _last_vars: Array = []
var _menu_frame := -1
var _hist: Array = []          # annuler / retablir : etats successifs du programme (JSON)
var _hist_i := -1
var _hist_t := 0.0             # les modifications rapprochees (frappe) ne font qu'une etape
var _restoring := false
var _split: HSplitContainer
var _ws_holder: Control
var _zoom := 1.0
var _pan := {}                # deplacement du plan de travail en cours : {m, s}
var _hl_target: Control = null   # case eclairee pendant qu'on glisse un bloc rond / hexagonal
var _rep_drag := {}           # bloc rond / hexagonal en cours de deplacement : {node, holder, key}
var _cat_headers := {}        # categorie -> Label (palette)
var _highlight: Array = []
var _press := {}
var _drag := {}
var _drop := {}
var _overlay: Control
var _ghost: Control = null
var _line: ColorRect


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	theme = UiTheme.get_theme()
	# palette | plan de travail : separation a faire glisser (position retenue)
	_split = HSplitContainer.new()
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_split)
	_build_palette()
	_build_workspace()
	var cfg := ConfigFile.new()
	if cfg.load("user://ecran.cfg") == OK:
		_split.split_offset = int(cfg.get_value("editeur", _split_key(), 0))
	_split.drag_ended.connect(func() -> void:
		var c := ConfigFile.new()
		c.load("user://ecran.cfg")
		c.set_value("editeur", _split_key(), _split.split_offset)
		c.save("user://ecran.cfg"))
	_overlay = Control.new()
	_overlay.top_level = true
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.z_index = 100
	add_child(_overlay)
	_line = ColorRect.new()
	_line.color = Color("ffffff")
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.visible = false
	_overlay.add_child(_line)
	_render()
	program_changed.connect(func() -> void:
		if not _restoring:
			_hist_t = 0.4)


# ================================================================ annuler / retablir

func _hist_reset() -> void:
	_hist = [JSON.stringify(program)]
	_hist_i = 0
	_hist_t = 0.0


func _hist_push() -> void:
	_hist_t = 0.0
	var s := JSON.stringify(program)
	if _hist_i >= 0 and _hist_i < _hist.size() and _hist[_hist_i] == s:
		return
	_hist.resize(_hist_i + 1)   # on oublie ce qui avait ete annule
	_hist.append(s)
	if _hist.size() > 100:
		_hist.pop_front()
	_hist_i = _hist.size() - 1


func undo() -> void:
	if read_only:
		return
	if _hist_t > 0.0:
		_hist_push()
	if _hist_i <= 0:
		return
	_hist_i -= 1
	_hist_restore()


func redo() -> void:
	if read_only:
		return
	if _hist_t > 0.0:
		_hist_push()
	if _hist_i >= _hist.size() - 1:
		return
	_hist_i += 1
	_hist_restore()


func _hist_restore() -> void:
	_restoring = true
	_drag = {}
	_press = {}
	program = BlockDefs.sanitize(JSON.parse_string(_hist[_hist_i]))
	set_level(BlockDefs.level_of(program))
	_last_vars = _my_vars() + _my_lists()
	_fill_palette()
	_render()
	program_changed.emit()
	_restoring = false


func _unhandled_input(event: InputEvent) -> void:
	if read_only or not is_visible_in_tree() or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo or not (k.ctrl_pressed or k.meta_pressed):
		return
	if k.keycode == KEY_Z and not k.shift_pressed:
		undo()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_Y or (k.keycode == KEY_Z and k.shift_pressed):
		redo()
		get_viewport().set_input_as_handled()


# ================================================================ construction

func _build_palette() -> void:
	palette_panel = UiTheme.panel(UiTheme.PANEL, 6)
	palette_panel.custom_minimum_size.x = 150
	palette_panel.size_flags_horizontal = Control.SIZE_FILL
	_split.add_child(palette_panel)
	var v := UiTheme.vbox(6)
	palette_panel.add_child(v)
	level = BlockDefs.level_of(program)
	level_select = OptionButton.new()
	level_select.focus_mode = Control.FOCUS_NONE
	for i in BlockDefs.LEVELS.size():
		level_select.add_item(BlockDefs.LEVELS[i][1])
		if BlockDefs.LEVELS[i][0] == level:
			level_select.select(i)
	level_select.item_selected.connect(func(i: int) -> void: set_level(BlockDefs.LEVELS[i][0], true))
	v.add_child(level_select)
	palette_cats = HFlowContainer.new()
	palette_cats.add_theme_constant_override("h_separation", 4)
	palette_cats.add_theme_constant_override("v_separation", 4)
	v.add_child(palette_cats)
	var ph := UiTheme.hbox(4)
	ph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(ph)
	_cats_side_scroll = ScrollContainer.new()
	_cats_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cats_side_scroll.custom_minimum_size.x = 104
	_cats_side_scroll.visible = false
	ph.add_child(_cats_side_scroll)
	_cats_side = UiTheme.vbox(3)
	_cats_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cats_side_scroll.add_child(_cats_side)
	palette_scroll = ScrollContainer.new()
	palette_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ph.add_child(palette_scroll)
	palette_box = UiTheme.vbox(6)
	palette_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_scroll.add_child(palette_box)
	_fill_palette()
	trash_label = UiTheme.label(Langue.m("editeur.lache_le_bloc_ici_pour_le"), 15, UiTheme.BAD.lightened(0.3))
	trash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trash_label.visible = false
	v.add_child(trash_label)


## Change de niveau (Dev / Auto) : la palette ne montre que ses categories.
## by_user : l'eleve a choisi dans la liste -> chaque niveau a son propre programme.
func set_level(l: String, by_user: bool = false) -> void:
	if not BlockDefs.LEVEL_CATS.has(l) or l == level:
		return
	level = l
	for i in BlockDefs.LEVELS.size():
		if BlockDefs.LEVELS[i][0] == level:
			level_select.select(i)
	if by_user and not read_only:
		BlockDefs.switch_level(program, level)
		program_changed.emit()
		_render()
	_fill_palette()


## Mode de la carte choisie : la palette ne montre que les blocs utiles ici.
## Mode strategie : ne montrer que les blocs utiles pour ce type de programme.
func set_scope_ctx(ctx: Array) -> void:
	if ctx == scope_ctx:
		return
	scope_ctx = ctx
	if palette_box != null:
		_fill_palette()


## Jeu de role : ou en est le joueur dans les quetes qui donnent les briques (voir BlockDefs.BRIQUES).
func set_palier(n: int) -> void:
	if n == palier:
		return
	palier = n
	if palette_box != null:
		_fill_palette()


## L'aide d'une brique, quand la souris passe dessus. Une infobulle ne va pas a la ligne toute seule.
func _aide(type: String) -> String:
	var code := "aide." + type
	var texte := Langue.texte(code)
	if mode != "rpg" or texte == code:
		return ""
	var out := ""
	var n := 0
	for mot in texte.split(" "):
		if n > 0 and n + mot.length() > 46 and mot.length() > 1:   # « ? » et « : » restent avec le mot d'avant
			out += "\n"
			n = 0
		elif n > 0:
			out += " "
		out += mot
		n += mot.length() + 1
	return out


func _split_key() -> String:
	return "palette_rts" if mode in ["rts", "rpg"] else "palette"


func set_mode(m: String) -> void:
	if m == mode:
		return
	mode = m
	if _split != null:
		var cfg := ConfigFile.new()
		cfg.load("user://ecran.cfg")
		_split.split_offset = int(cfg.get_value("editeur", _split_key(), 0))
	if palette_panel != null:
		palette_panel.custom_minimum_size.x = 340 if mode in ["rts", "rpg"] else 150
	if palette_box != null:
		_fill_palette()
		_render()


func _palette_entries(cid: String) -> Array:
	var out: Array = []
	for entry in BlockDefs.PALETTE[cid]:
		if entry.size() > 2 and entry[2] != level:
			continue
		if not BlockDefs.mode_ok(entry[0], entry[1], mode, cid):
			continue
		if not BlockDefs.scope_ok(str(entry[0]), scope_ctx):
			continue
		if mode == "rpg" and palier < BlockDefs.BRIQUES.size():   # au debut : peu de briques, et une seule de chaque
			if not BlockDefs.brique_ok(str(entry[0]), palier) or out.any(func(o: Array) -> bool: return o[0] == entry[0]):
				continue
		out.append(entry)
	return out


func _fill_palette() -> void:
	for ch in palette_cats.get_children():
		ch.queue_free()
	for ch in _cats_side.get_children():
		ch.queue_free()
	var side := mode in ["rts", "rpg"]
	palette_cats.visible = not side
	_cats_side_scroll.visible = side
	for ch in palette_box.get_children():
		ch.queue_free()
	_cat_headers.clear()
	var cats_on: Array = BlockDefs.LEVEL_CATS[level]
	for c in BlockDefs.CATEGORIES:
		var cid: String = c["id"]
		if not cats_on.has(cid) or _palette_entries(cid).is_empty():
			continue
		var cb := UiTheme.button(c["name"], func() -> void: _scroll_palette_to(cid), Color.html(c["color"]))
		cb.add_theme_font_size_override("font_size", 12 if side else 13)
		if side:
			cb.clip_text = true
			cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			cb.tooltip_text = str(c["name"])
			_cats_side.add_child(cb)
		else:
			palette_cats.add_child(cb)
	if mode == "rpg" and palier < BlockDefs.BRIQUES.size():
		var q := str(BlockDefs.BRIQUES[palier][0])
		var suite := UiTheme.label(Langue.m("editeur.briques_a_venir", [RpgData.label(q), int(RpgData.quest(q).get("niveau", 1)), RpgData.label(str(RpgData.quest(q).get("pnj", "")))]), 13, UiTheme.TEXT_DIM)
		suite.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		palette_box.add_child(suite)
	for c in BlockDefs.CATEGORIES:
		var cid: String = c["id"]
		if not cats_on.has(cid) or _palette_entries(cid).is_empty():
			continue
		var h := UiTheme.label(c["name"], 16, Color.html(c["color"]).lightened(0.2))
		palette_box.add_child(h)
		_cat_headers[cid] = h
		if cid == "variables":
			var nb := UiTheme.button(Langue.m("editeur.creer_une_variable"), _ask_new_var, Color.html(c["color"]).darkened(0.25))
			nb.add_theme_font_size_override("font_size", 13)
			nb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			nb.disabled = read_only
			palette_box.add_child(nb)
			var vars: Array = _my_vars()
			for n in BlockDefs.BUILTIN_VARS:
				if BlockDefs.value_ok(BlockDefs.VAR_MODES, n, mode):
					vars.append(n)
			var watch: Array = BlockDefs.watched(program)
			for n in vars:
				# case a cocher : la valeur s'affiche dans la console
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 4)
				var cb := CheckBox.new()
				cb.focus_mode = Control.FOCUS_NONE
				cb.button_pressed = watch.has(n)
				cb.disabled = read_only
				cb.tooltip_text = Langue.m("editeur.afficher_valeur_dans_la_console", [BlockDefs.nom(n)])
				var vn: String = n
				cb.toggled.connect(func(on: bool) -> void:
					BlockDefs.set_watch(program, vn, on)
					program_changed.emit())
				row.add_child(cb)
				var vw := _palette_rep("var", {"v": n})
				row.add_child(vw)
				_var_row_extras(row, vw, vn, false)
				palette_box.add_child(row)
			# listes
			var lb := UiTheme.button(Langue.m("editeur.creer_une_liste"), _ask_new_list, Color.html(c["color"]).darkened(0.25))
			lb.add_theme_font_size_override("font_size", 13)
			lb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			lb.disabled = read_only
			palette_box.add_child(lb)
			var lists: Array = _my_lists()
			for n in BlockDefs.BUILTIN_LISTS:
				if BlockDefs.value_ok(BlockDefs.LIST_MODES, n, mode):
					lists.append(n)
			for n in lists:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 4)
				var cb := CheckBox.new()
				cb.focus_mode = Control.FOCUS_NONE
				cb.button_pressed = watch.has(n)
				cb.disabled = read_only
				cb.tooltip_text = Langue.m("editeur.afficher_la_liste_dans_la", [BlockDefs.nom(n)])
				var ln: String = n
				cb.toggled.connect(func(on: bool) -> void:
					BlockDefs.set_watch(program, ln, on)
					program_changed.emit())
				row.add_child(cb)
				var lw := _palette_rep("list", {"l": n})
				row.add_child(lw)
				_var_row_extras(row, lw, ln, true)
				palette_box.add_child(row)
		for entry in _palette_entries(cid):
			if BlockDefs.REPORTERS.has(entry[0]):
				palette_box.add_child(_palette_rep(entry[0], entry[1]))
				continue
			var b := BlockDefs.make(entry[0], entry[1])
			var w := _build_block(b, false, 0, [])
			w.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			w.gui_input.connect(_on_palette_gui.bind(entry[0], entry[1], w))
			palette_box.add_child(w)
		palette_box.add_child(Control.new())


func _build_workspace() -> void:
	ws_panel = UiTheme.panel(UiTheme.WORKSPACE, 0)
	ws_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(ws_panel)
	ws_scroll = ScrollContainer.new()
	ws_panel.add_child(ws_scroll)
	ws_scroll.resized.connect(func() -> void: _fit_canvas.call_deferred())
	# ws_holder (taille zoomee, pour les barres de defilement) > ws_root (agrandi par le zoom)
	_ws_holder = Control.new()
	_ws_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	ws_scroll.add_child(_ws_holder)
	ws_root = Control.new()   # plan de travail libre : les piles y sont placees en x, y
	ws_root.mouse_filter = Control.MOUSE_FILTER_PASS
	ws_root.custom_minimum_size = Vector2(900, 700)
	_ws_holder.add_child(ws_root)
	# clic dans le vide + glisser : deplace le plan de travail (comme Scratch)
	ws_root.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT \
				and (ev as InputEventMouseButton).pressed and _press.get("frame", -1) != Engine.get_process_frames():
			_pan = {"m": get_global_mouse_position(), "s": Vector2(ws_scroll.scroll_horizontal, ws_scroll.scroll_vertical)})
	# un bloc rond / hexagonal lache dans le vide reste pose la (comme Scratch)
	ws_root.set_drag_forwarding(Callable(), func(_at: Vector2, data: Variant) -> bool:
		return not read_only and data is Dictionary and BlockDefs.is_rep(data.get("rep")), func(at: Vector2, data: Variant) -> void:
		var n: Dictionary = data["rep"]
		_take_from_source(n)
		program.append({"t": "rep", "id": BlockDefs.new_id(), "x": maxf(0.0, at.x - 12.0), "y": maxf(0.0, at.y - 12.0), "n": n})
		program_changed.emit()
		_render.call_deferred())


func _scroll_palette_to(cid: String) -> void:
	if _cat_headers.has(cid):
		palette_scroll.scroll_vertical = int(_cat_headers[cid].position.y)


func _block_style(col: Color, hl: bool, hat: bool = false) -> StyleBox:
	if hl:
		return PuzzleStyle.new(col, HIGHLIGHT, 3.0, hat)
	return PuzzleStyle.new(col, col.darkened(0.3), 1.5, hat)


func _block_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	l.add_theme_constant_override("outline_size", 2)
	return l


## Construit le widget d'un bloc. interactive = champs modifiables (programme), sinon apercu (palette, fantome).
func _build_block(b: Dictionary, interactive: bool, depth: int, anc: Array) -> PanelContainer:
	var type: String = b["t"]
	var col := BlockDefs.color_of(type)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", _block_style(col, false, BlockDefs.shape_of(type) == "hat"))
	panel.set_meta("bid", int(b["id"]))
	panel.tooltip_text = _aide(type)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(v)
	v.add_child(_build_header(b, interactive, col))
	var shape := BlockDefs.shape_of(type)
	if shape == "c" or shape == "c2":
		var a2 := anc.duplicate()
		a2.append(int(b["id"]))
		var mouths: Array = [_build_body(b["c"], interactive, depth + 1, a2)]
		v.add_child(mouths[0])
		if shape == "c2":
			v.add_child(_block_label(Langue.m("editeur.sinon")))
			mouths.append(_build_body(b["e"], interactive, depth + 1, a2))
			v.add_child(mouths[1])
		# forme en C dessinee par le bloc lui-meme (les bouches dependent de la mise en page)
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 8
		empty.content_margin_right = 8
		empty.content_margin_top = 6
		empty.content_margin_bottom = PuzzleStyle.TH + 12.0
		panel.add_theme_stylebox_override("panel", empty)
		panel.set_meta("mouths", mouths)
		panel.set_meta("cap", BlockDefs.is_cap(type))
		panel.set_meta("col", col)
		panel.set_meta("hl", false)
		panel.draw.connect(_draw_c.bind(panel))
		for m in mouths:
			(m as Control).item_rect_changed.connect(panel.queue_redraw)
	if interactive:
		_widgets[int(b["id"])] = panel
		panel.gui_input.connect(_on_block_gui.bind(int(b["id"]), panel))
	return panel


func _build_header(b: Dictionary, interactive: bool, col: Color) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	var txt := Langue.lire(BlockDefs.DEFS[b["t"]]["text"])
	var p: Dictionary = b["p"]
	if b.get("bp", false):
		var dot := _block_label("●")
		dot.add_theme_color_override("font_color", Color("ff1744"))
		dot.tooltip_text = Langue.m("editeur.point_d_arret_le_programme_s")
		head.add_child(dot)
	while txt != "":
		var i := txt.find("{")
		if i < 0:
			head.add_child(_block_label(txt.strip_edges()))
			break
		if i > 0:
			head.add_child(_block_label(txt.substr(0, i).strip_edges()))
		var j := txt.find("}", i)
		var key := txt.substr(i + 1, j - i - 1)
		txt = txt.substr(j + 1)
		if key == "cond":
			head.add_child(_build_slot(p, "cond", "bool", interactive))
		else:
			head.add_child(_build_field(p, key, interactive, str(b["t"])))
	return head


func _build_field(p: Dictionary, key: String, interactive: bool, bt: String = "") -> Control:
	if interactive and key == "g" and mode == "rts":
		return _group_option(p, key)
	if interactive and key == "fn" and bt == "call":
		return _fn_option(p, key)
	if interactive and key == "fn" and bt == "fn_def":
		return _fn_def_input(p, key)
	if interactive and key == "v":
		return _var_option(p, key)
	if key == "l":
		return _list_option(p, key, false, interactive)
	if BlockDefs.CHOICES.has(key):
		var all: Array = BlockDefs.CHOICES[key]
		var idx := maxi(0, BlockDefs.choice_index(key, str(p[key])))
		if not interactive:
			return _block_label(all[idx][1])
		var items: Array = []   # seulement les choix utiles dans ce mode (+ la valeur actuelle)
		for it in all:
			if it[0] == str(p[key]) or (BlockDefs.value_ok(BlockDefs.CHOICE_MODES, it[0], mode) and BlockDefs.choice_ok(bt, key, it[0])):
				items.append(it)
		var labels: Array = []
		var sel := 0
		for i in items.size():
			labels.append(items[i][1])
			if items[i][0] == str(p[key]):
				sel = i
		return _option(labels, sel, func(i: int) -> void:
			p[key] = items[i][0]
			program_changed.emit())
	return _build_slot(p, key, "num", interactive)


## Case blanche ou l'on tape un nombre (ou ou l'on pose un bloc rond).
func _num_input(p: Dictionary, key: String, interactive: bool) -> Control:
	if not interactive:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s := UiTheme.box(Color.WHITE, 10, 2)
		s.content_margin_left = 8
		s.content_margin_right = 8
		chip.add_theme_stylebox_override("panel", s)
		var l := Label.new()
		l.text = BlockDefs.nom(str(p[key])) if key == "v" else str(p[key])
		l.add_theme_color_override("font_color", Color("333333"))
		l.add_theme_font_size_override("font_size", 13)
		chip.add_child(l)
		return chip
	var le := LineEdit.new()
	le.text = str(p[key])
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.expand_to_text_length = true
	le.custom_minimum_size.x = 70 if key == "s" else 44
	le.max_length = 60 if key == "s" else 20
	le.editable = not read_only
	le.add_theme_font_size_override("font_size", 13)
	var s := UiTheme.box(Color.WHITE, 10, 2)
	s.content_margin_left = 6
	s.content_margin_right = 6
	le.add_theme_stylebox_override("normal", s)
	le.add_theme_stylebox_override("read_only", s)
	le.add_theme_stylebox_override("focus", UiTheme.box(Color.WHITE, 10, 2, UiTheme.ACCENT))
	le.add_theme_color_override("font_color", Color("222222"))
	le.add_theme_color_override("font_uneditable_color", Color("222222"))
	le.add_theme_color_override("caret_color", Color("222222"))
	le.text_changed.connect(func(t: String) -> void:
		p[key] = t
		program_changed.emit())
	_accept_rep(le, p, key, "value")
	return le


## Liste des variables (comme Scratch). with_builtin : ajoute vie, sac, bois, x, y...
func _var_option(p: Dictionary, key: String) -> OptionButton:
	var names: Array = _my_vars()
	var cur := str(p[key]).strip_edges()
	if cur.to_lower() == "energie":
		cur = "énergie"
	if not names.has(cur) and cur != "":
		names.append(cur)
	var o := _option(names.map(BlockDefs.nom), maxi(0, names.find(cur)), func(i: int) -> void:
		p[key] = names[i]
		program_changed.emit())
	o.add_theme_color_override("font_color", Color.WHITE)
	var st := UiTheme.box(Color("ff7a1a"), 10, 3)
	st.content_margin_left = 8
	for sn in ["normal", "hover", "pressed", "disabled"]:
		o.add_theme_stylebox_override(sn, st)
	return o


## Liste des groupes : ceux de la civilisation + ceux deja ecrits dans le programme + « Nouveau groupe… ».
func _group_option(p: Dictionary, key: String) -> OptionButton:
	var names: Array = []
	for g in group_names + BlockDefs.param_values(program, "g"):
		if not names.has(str(g)):
			names.append(str(g))
	var cur := str(p[key]).strip_edges()
	if cur != "" and not names.has(cur):
		names.append(cur)
	var labels: Array = names.duplicate()
	labels.append(Langue.m("editeur.nouveau_groupe"))
	var o := _option(labels, maxi(0, names.find(cur)), func(i: int) -> void:
		if i < names.size():
			p[key] = names[i]
			program_changed.emit()
		else:
			_ask_name(Langue.m("editeur.nouveau_groupe_2"), Langue.m("editeur.nom_du_groupe"), "", func(nm: String) -> void:
				p[key] = nm
				_hist_push()
				program_changed.emit()
				_render()))
	_style_name_option(o, Color("f06292"))
	return o


## Appeler : seulement les fonctions definies dans ce programme.
func _fn_option(p: Dictionary, key: String) -> OptionButton:
	var names: Array = BlockDefs.param_values(program, "fn", "fn_def")
	var cur := str(p[key]).strip_edges()
	if cur != "" and not names.has(cur):
		names.append(cur)
	if names.is_empty():
		names.append(Langue.lire(Langue.m("bloc.ex_ma_fonction")))
	var o := _option(names, maxi(0, names.find(cur)), func(i: int) -> void:
		p[key] = names[i]
		program_changed.emit())
	o.tooltip_text = Langue.m("editeur.les_fonctions_viennent_des")
	_style_name_option(o, Color("e0457b"))
	return o


## Definir la fonction : on tape le nom ; les blocs « appeler » suivent le changement de nom.
func _fn_def_input(p: Dictionary, key: String) -> Control:
	var le := _num_input(p, key, true) as LineEdit
	le.custom_minimum_size.x = 90
	var old := [str(p[key]), str(p[key])]   # [nom courant, nom au debut]
	le.text_changed.connect(func(t: String) -> void:
		var nm := t.strip_edges()
		if nm != "" and old[0] != "":
			BlockDefs.rename_param(program, "fn", "call", old[0], nm)
		if nm != "":
			old[0] = nm)
	le.focus_exited.connect(func() -> void:
		if old[0] != old[1]:   # les blocs « appeler » affichent le nouveau nom
			_render.call_deferred())
	return le


func _style_name_option(o: OptionButton, col: Color) -> void:
	o.add_theme_color_override("font_color", Color.WHITE)
	var st := UiTheme.box(col.darkened(0.25), 10, 3)
	st.content_margin_left = 8
	for sn in ["normal", "hover", "pressed", "disabled"]:
		o.add_theme_stylebox_override(sn, st)


func _ask_name(title: String, prompt: String, initial: String, cb: Callable) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = title
	dlg.ok_button_text = "OK"
	dlg.cancel_button_text = Langue.m("editeur.annuler")
	var v := VBoxContainer.new()
	v.add_child(UiTheme.label(prompt, 15))
	var le := LineEdit.new()
	le.text = initial
	le.max_length = 20
	le.custom_minimum_size.x = 260
	v.add_child(le)
	dlg.add_child(v)
	dlg.register_text_enter(le)
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		var nm := le.text.strip_edges()
		if nm != "":
			cb.call(nm)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()
	le.grab_focus.call_deferred()


## Bouton "Créer une variable" : demande un nom, l'ajoute au programme.
## Liste des listes. with_builtin : ajoute ennemis, vie des ennemis... (lecture seule)
func _list_option(p: Dictionary, key: String, with_builtin: bool, interactive: bool) -> Control:
	var cur := str(p[key]).strip_edges()
	if not interactive:
		return _block_label(BlockDefs.nom(cur))
	var names: Array = _my_lists()
	if with_builtin:
		for n in BlockDefs.BUILTIN_LISTS:
			if BlockDefs.value_ok(BlockDefs.LIST_MODES, n, mode):
				names.append(n)
	if not names.has(cur) and cur != "":
		names.append(cur)
	var o := _option(names.map(BlockDefs.nom), maxi(0, names.find(cur)), func(i: int) -> void:
		p[key] = names[i]
		program_changed.emit())
	o.add_theme_color_override("font_color", Color.WHITE)
	var st := UiTheme.box(Color("e0601a"), 10, 3)
	st.content_margin_left = 8
	for sn in ["normal", "hover", "pressed", "disabled"]:
		o.add_theme_stylebox_override(sn, st)
	return o


func _ask_new_list() -> void:
	_ask_new_var(true)


func _ask_new_var(is_list: bool = false) -> void:
	if read_only:
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = Langue.m("editeur.nouvelle_liste") if is_list else Langue.m("editeur.nouvelle_variable")
	dlg.ok_button_text = Langue.m("editeur.creer")
	dlg.cancel_button_text = Langue.m("editeur.annuler")
	var v := VBoxContainer.new()
	v.add_child(UiTheme.label(Langue.m("editeur.nom_de_la_liste") if is_list else Langue.m("editeur.nom_de_la_variable"), 15))
	var le := LineEdit.new()
	le.max_length = 20
	le.custom_minimum_size.x = 260
	v.add_child(le)
	var shared := CheckBox.new()
	shared.text = Langue.m("editeur.commune_a_toute_la_civilisation")
	shared.tooltip_text = Langue.m("editeur.cochee_une_seule_valeur")
	shared.visible = mode == "rts"
	v.add_child(shared)
	var err := UiTheme.label("", 13, UiTheme.BAD.lightened(0.3))
	v.add_child(err)
	dlg.add_child(v)
	dlg.register_text_enter(le)
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		var n := BlockDefs.add_list(program, le.text) if is_list else BlockDefs.add_var(program, le.text)
		if n != "" and mode == "rts":
			BlockDefs.set_shared(program, n, shared.button_pressed)
		if n != "":
			program_changed.emit()
			_render()
			_fill_palette()
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()
	le.grab_focus.call_deferred()


func _option(items: Array, selected: int, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	o.add_theme_font_size_override("font_size", 13)
	for it in items:
		o.add_item(str(it))
	o.select(selected)
	o.disabled = read_only
	var s := UiTheme.box(Color(0, 0, 0, 0.25), 10, 3)
	s.content_margin_left = 8
	for st in ["normal", "hover", "pressed", "disabled"]:
		o.add_theme_stylebox_override(st, s)
	o.add_theme_color_override("font_disabled_color", Color.WHITE)
	o.item_selected.connect(cb)
	return o


# ================================================================ blocs ronds / hexagonaux

## Case d'un bloc : kind "bool" (hexagone vide ou condition posee) ou "num" (nombre ou bloc rond).
func _build_slot(holder: Dictionary, key: String, kind: String, interactive: bool) -> Control:
	var v = holder.get(key)
	if BlockDefs.is_rep(v):
		return _build_rep(v, holder, key, interactive)
	if kind == "num":
		return _num_input(holder, key, interactive)
	var hole := PanelContainer.new()   # case vide en forme d'hexagone
	hole.custom_minimum_size = Vector2(44, 24)
	hole.add_theme_stylebox_override("panel", ReporterStyle.new(Color(0, 0, 0, 0.22), true, Color(0, 0, 0, 0.3)))
	hole.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	if interactive:
		_accept_rep(hole, holder, key, "bool")
	return hole


## Widget d'un bloc rond / hexagonal. holder[key] = n (holder vide : palette ou apercu).
func _build_rep(n: Dictionary, holder: Dictionary, key: String, interactive: bool) -> PanelContainer:
	var t: String = n["t"]
	var def: Dictionary = BlockDefs.REPORTERS[t]
	var col := BlockDefs.color_of(t)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ReporterStyle.new(col, def["shape"] == "bool"))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	panel.tooltip_text = _aide(t)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_PASS if interactive else Control.MOUSE_FILTER_IGNORE
	panel.add_child(h)
	var txt := Langue.lire(def["text"])
	var ks: Dictionary = def["k"]
	while txt != "":
		var i := txt.find("{")
		if i < 0:
			if txt.strip_edges() != "":
				h.add_child(_block_label(txt.strip_edges()))
			break
		if txt.substr(0, i).strip_edges() != "":
			h.add_child(_block_label(txt.substr(0, i).strip_edges()))
		var j := txt.find("}", i)
		var k := txt.substr(i + 1, j - i - 1)
		txt = txt.substr(j + 1)
		match ks[k]:
			"num", "bool":
				h.add_child(_build_slot(n, k, ks[k], interactive))
			"v":
				h.add_child(_block_label(BlockDefs.nom(str(n.get("v", "")))))
			"l":
				if t == "list":
					h.add_child(_block_label(BlockDefs.nom(str(n.get("l", "")))))
				else:
					h.add_child(_list_option(n, "l", true, interactive))
			"w":
				h.add_child(_what_option(n, interactive))
			"z":
				h.add_child(_zone_option(n, interactive))
			"zd":
				h.add_child(_zone_option(n, interactive, true))
			"ch":
				h.add_child(_rep_choice(n, k, interactive))
	if interactive and not holder.is_empty():
		_make_rep_draggable(panel, n, holder, key)
	return panel


## Menu deroulant dans un bloc rond (choix de BlockDefs.CHOICES[k]).
func _rep_choice(n: Dictionary, k: String, interactive: bool) -> Control:
	var all: Array = BlockDefs.CHOICES[k]
	var idx := maxi(0, BlockDefs.choice_index(k, str(n.get(k, ""))))
	if not interactive:
		return _block_label(all[idx][1])
	var items: Array = all.filter(func(it: Array) -> bool:
		return it[0] == all[idx][0] or BlockDefs.choice_ok(str(n["t"]), k, it[0]))
	return _option(items.map(func(it: Array) -> String: return it[1]), items.find(all[idx]), func(i: int) -> void:
		n[k] = items[i][0]
		program_changed.emit())


func _what_option(n: Dictionary, interactive: bool) -> Control:
	var w := str(n.get("w", "mur"))
	if not interactive:
		return _block_label(BlockDefs.what_label(w))
	var opts: Array = []   # seulement ce qui existe dans ce mode (+ la valeur actuelle)
	for wo in BlockDefs.WHAT_OPTIONS:
		if wo[0] == w or BlockDefs.value_ok(BlockDefs.WHAT_MODES, wo[0], mode):
			opts.append(wo)
	var labels: Array = []
	var sel := 0
	for i in opts.size():
		labels.append(opts[i][1])
		if opts[i][0] == w:
			sel = i
	return _option(labels, sel, func(i: int) -> void:
		n["w"] = opts[i][0]
		program_changed.emit())


func _zone_option(n: Dictionary, interactive: bool, dirs_only: bool = false) -> Control:
	var z := clampi(int(n.get("z", 0)), 0, BlockDefs.ZONE_OPTIONS.size() - 1)
	if not interactive:
		return _block_label(BlockDefs.ZONE_OPTIONS[z])
	var zs: Array = []
	if dirs_only:   # devant, derriere, a gauche... (la distance est donnee a part)
		for i in range(1, BlockDefs.ZONE_VISIBLE, 2):
			zs.append(i)
	else:
		zs.append(BlockDefs.ZONE_ON)   # "sur la case" en premier ; "visible" : niveau Auto seulement
		for i in BlockDefs.ZONE_OPTIONS.size():
			if i == BlockDefs.ZONE_ON:
				continue
			if i != BlockDefs.ZONE_VISIBLE or level == "auto" or i == z:
				zs.append(i)
	var labels: Array = []
	for i in zs:
		labels.append(BlockDefs.ZONE_OPTIONS[i])
	return _option(labels, maxi(0, zs.find(z)), func(i: int) -> void:
		n["z"] = zs[i]
		program_changed.emit())


## Bloc rond / hexagonal de la palette : on le glisse pour en poser un nouveau.
## Variable / liste de l'eleve dans la palette : marque « commune » et menu du clic droit.
func _var_row_extras(row: Control, w: Control, n: String, is_list: bool) -> void:
	var mine: Array = BlockDefs.user_lists(program) if is_list else BlockDefs.user_vars(program)
	if not mine.has(n):
		if (shared_lists if is_list else shared_vars).has(n):
			var ftag := UiTheme.label(Langue.m("editeur.commune"), 11, Color("8be9a8"))
			ftag.tooltip_text = Langue.m("editeur.commune_a_toute_la_civilisation_2")
			row.add_child(ftag)
			w.tooltip_text = Langue.m("editeur.creee_dans_un_autre_programme")
		return   # variable du jeu (vie, x...) ou d'un autre programme : ni renommer ni supprimer
	var shared := mode == "rts" and BlockDefs.shared_names(program).has(n)
	if shared:
		var tag := UiTheme.label(Langue.m("editeur.commune"), 11, Color("8be9a8"))
		tag.tooltip_text = Langue.m("editeur.une_seule_valeur_pour_toute_la")
		row.add_child(tag)
	w.tooltip_text = Langue.m("editeur.clic_droit_renommer_supprimer") + (Langue.m("editeur.commune_ou_pas") if mode == "rts" else "")
	w.gui_input.connect(func(ev: InputEvent) -> void:
		if read_only or not (ev is InputEventMouseButton):
			return
		var mb := ev as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_RIGHT or not mb.pressed:
			return
		var items: Array = [
			[Langue.m("editeur.renommer"), func() -> void: _ask_rename(n, is_list)],
			[Langue.m("editeur.supprimer"), func() -> void: _ask_delete(n, is_list)],
		]
		if mode == "rts":
			if shared:
				items.append([Langue.m("editeur.rendre_propre_a_chaque_unite"), func() -> void: _set_shared(n, false)])
			else:
				items.append([Langue.m("editeur.rendre_commune_a_toute_la"), func() -> void: _set_shared(n, true)])
		_context_menu(items))


func _set_shared(n: String, on: bool) -> void:
	BlockDefs.set_shared(program, n, on)
	_hist_push()
	program_changed.emit()
	_fill_palette()


func _ask_rename(n: String, is_list: bool) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = Langue.m("editeur.renommer_la_liste") if is_list else Langue.m("editeur.renommer_la_variable")
	dlg.ok_button_text = Langue.m("editeur.renommer_2")
	dlg.cancel_button_text = Langue.m("editeur.annuler")
	var v := VBoxContainer.new()
	v.add_child(UiTheme.label(Langue.m("editeur.nouveau_nom_de", [n]), 15))
	var le := LineEdit.new()
	le.text = n
	le.max_length = 20
	le.custom_minimum_size.x = 260
	v.add_child(le)
	dlg.add_child(v)
	dlg.register_text_enter(le)
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		if BlockDefs.rename_name(program, n, le.text, is_list) != "":
			_hist_push()
			program_changed.emit()
			_render()
			_fill_palette()
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()
	le.select_all.call_deferred()
	le.grab_focus.call_deferred()


func _ask_delete(n: String, is_list: bool) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = Langue.m("editeur.supprimer")
	dlg.dialog_text = Langue.m("editeur.supprimer_la_les_blocs_qui_la", [Langue.m("editeur.liste") if is_list else Langue.m("editeur.variable"), n])
	dlg.ok_button_text = Langue.m("editeur.supprimer")
	dlg.cancel_button_text = Langue.m("editeur.annuler")
	add_child(dlg)
	dlg.confirmed.connect(func() -> void:
		BlockDefs.delete_name(program, n, is_list)
		_hist_push()
		program_changed.emit()
		_render()
		_fill_palette()
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	dlg.popup_centered()


func _palette_rep(type: String, preset: Dictionary) -> Control:
	var n := BlockDefs.make_rep(type, preset)
	var w := _build_rep(n, {}, "", false)
	w.mouse_filter = Control.MOUSE_FILTER_STOP
	w.mouse_default_cursor_shape = Control.CURSOR_DRAG
	w.set_drag_forwarding(func(_at: Vector2) -> Variant:
		if read_only:
			return null
		var fresh := BlockDefs.make_rep(type, preset)
		w.set_drag_preview(_rep_preview(fresh))
		_rep_drag = {}
		return {"rep": fresh}, Callable(), Callable())
	return w


func _rep_preview(n: Dictionary) -> Control:
	var pv := _build_rep(n.duplicate(true), {}, "", false)
	pv.modulate.a = 0.85
	return pv


## Bloc deja pose : on peut le sortir de sa case (et le jeter sur la palette pour le supprimer).
func _make_rep_draggable(w: Control, n: Dictionary, holder: Dictionary, key: String) -> void:
	w.mouse_default_cursor_shape = Control.CURSOR_DRAG
	w.set_drag_forwarding(func(_at: Vector2) -> Variant:
		if read_only:
			return null
		w.set_drag_preview(_rep_preview(n))
		_rep_drag = {"node": n, "holder": holder, "key": key}
		return {"rep": n}, Callable(), Callable())
	w.gui_input.connect(func(ev: InputEvent) -> void:
		if read_only or not (ev is InputEventMouseButton):
			return
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			w.accept_event()
			_context_menu([[Langue.m("editeur.dupliquer"), func() -> void: _dup_rep(n)]]))


## La case accepte un bloc de cette forme ("bool" ou "value") : il y est pose.
func _accept_rep(target: Control, holder: Dictionary, key: String, shape: String) -> void:
	target.set_drag_forwarding(Callable(), func(_at: Vector2, data: Variant) -> bool:
		if read_only or not (data is Dictionary) or not data.has("rep"):
			return false
		var n: Dictionary = data["rep"]
		var ok := BlockDefs.is_rep(n, shape) and not _rep_contains(n, holder)
		if ok:
			_drop_hl(target)
		return ok, func(_at: Vector2, data: Variant) -> void:
		var n: Dictionary = data["rep"]
		_take_from_source(n)
		holder[key] = n
		program_changed.emit()
		_render.call_deferred())


## Retire le bloc deplace de son ancienne case.
func _take_from_source(n: Dictionary) -> void:
	if _rep_drag.is_empty() or not is_same(_rep_drag["node"], n):
		_rep_drag = {}
		return
	var h: Dictionary = _rep_drag["holder"]
	var k: String = _rep_drag["key"]
	if str(h.get("t", "")) == "rep" and h.has("x"):
		program.erase(h)   # il etait pose seul : on enleve l'entree
	elif is_same(h.get(k), n):
		h[k] = null if BlockDefs.is_rep(n, "bool") else ""
	_rep_drag = {}


## n contient-il ce dictionnaire (pour ne pas poser un bloc dans lui-meme) ?
func _rep_contains(n, target: Dictionary) -> bool:
	if not (n is Dictionary):
		return false
	if is_same(n, target):
		return true
	for k in n:
		if n[k] is Dictionary and _rep_contains(n[k], target):
			return true
	return false


## Repere visuel : la case sous la souris, qui accepte le bloc, s'eclaire (contour en surbrillance).
func _drop_hl(target: Control) -> void:
	if is_same(_hl_target, target):
		return
	_drop_hl_off()
	_hl_target = target
	var on: StyleBox
	if target is LineEdit:
		on = UiTheme.box(Color("fff7c2"), 10, 2, HIGHLIGHT)
		(on as StyleBoxFlat).set_border_width_all(3)
		target.add_theme_stylebox_override("normal", on)
	else:
		on = ReporterStyle.new(Color(1, 1, 1, 0.75), true, HIGHLIGHT)
		target.add_theme_stylebox_override("panel", on)


func _drop_hl_off() -> void:
	if _hl_target != null and is_instance_valid(_hl_target):
		if _hl_target is LineEdit:
			var s := UiTheme.box(Color.WHITE, 10, 2)
			s.content_margin_left = 6
			s.content_margin_right = 6
			_hl_target.add_theme_stylebox_override("normal", s)
		else:
			_hl_target.add_theme_stylebox_override("panel", ReporterStyle.new(Color(0, 0, 0, 0.22), true, Color(0, 0, 0, 0.3)))
	_hl_target = null


func _process_drop_hl() -> void:
	if _hl_target == null:
		return
	if not is_instance_valid(_hl_target) or not get_viewport().gui_is_dragging() \
			or not _hl_target.get_global_rect().has_point(_hl_target.get_global_mouse_position()):
		_drop_hl_off()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _lg != Langue.langue:
		_lg = Langue.langue   # les blocs sont découpés autour de leurs cases : à refaire dans la nouvelle langue
		_fill_palette()
		_render()
	if what == NOTIFICATION_DRAG_END:
		_drop_hl_off()
	if what == NOTIFICATION_DRAG_END and not _rep_drag.is_empty():
		# lache sur la palette : supprime (comme les blocs) ; ailleurs : ne change rien
		if not get_viewport().gui_is_drag_successful() and palette_panel.get_global_rect().has_point(get_global_mouse_position()):
			_take_from_source(_rep_drag["node"])
			program_changed.emit()
			_render.call_deferred()
		_rep_drag = {}


## Vrai si la souris est sur la partie dessinee du bloc (un C n'occupe pas tout son rectangle).
func _in_shape(w: Control) -> bool:
	if not w.has_meta("mouths"):
		return true
	var mouths: Array = []
	for m in w.get_meta("mouths"):
		var mc := m as Control
		var r := Rect2(mc.position + (mc.get_parent() as Control).position, mc.size)
		mouths.append([r.position.x + BODY_ARM, r.position.y, r.end.y])
	var pts := PuzzleStyle.c_shape(w.size, mouths, bool(w.get_meta("cap", false)))
	return Geometry2D.is_point_in_polygon(w.get_local_mouse_position(), pts)


func _draw_c(panel: PanelContainer) -> void:
	var mouths: Array = []
	for m in panel.get_meta("mouths"):
		var mc := m as Control
		var r := Rect2(mc.position + (mc.get_parent() as Control).position, mc.size)
		mouths.append([r.position.x + BODY_ARM, r.position.y, r.end.y])
	var col: Color = panel.get_meta("col")
	var hl: bool = panel.get_meta("hl")
	var pts := PuzzleStyle.c_shape(panel.size, mouths, bool(panel.get_meta("cap", false)))
	panel.draw_colored_polygon(pts, col)
	var ol := pts.duplicate()
	ol.append(pts[0])
	panel.draw_polyline(ol, HIGHLIGHT if hl else col.darkened(0.3), 3.0 if hl else 1.5, true)


## Interieur d'un "repeter" / "si" : la bouche du C, ou deposer des blocs.
func _build_body(arr: Array, interactive: bool, depth: int, anc: Array) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", BODY_ARM)
	m.add_theme_constant_override("margin_top", 0)
	m.add_theme_constant_override("margin_bottom", 4)
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	var holder := PanelContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	m.add_child(holder)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	v.custom_minimum_size = Vector2(60, 22)
	holder.add_child(v)
	if interactive:
		for b in arr:
			v.add_child(_build_block(b, true, depth, anc))
		_lists.append({"node": v, "arr": arr, "depth": depth, "anc": anc})
	if arr.is_empty() or not interactive:
		var l := UiTheme.label("..." if not interactive else Langue.m("editeur.glisse_des_blocs_ici"), 12, Color("8a93a3"))
		v.add_child(l)
	return m


# ================================================================ rendu

func set_program(p: Array) -> void:
	program = p if BlockDefs.is_stacks(p) else BlockDefs.sanitize(p)
	set_level(BlockDefs.level_of(program))
	var vars := _my_vars() + _my_lists()
	if palette_box != null and vars != _last_vars:
		_fill_palette()
	_last_vars = vars
	_render()
	_hist_reset()


func set_read_only(ro: bool) -> void:
	if ro == read_only:
		return
	read_only = ro
	_render()


func _render() -> void:
	if ws_root == null:
		return
	for c in ws_root.get_children():
		ws_root.remove_child(c)
		c.queue_free()
	_lists.clear()
	_widgets.clear()
	var has_start := false
	for st in program:
		if str(st.get("t", "")) == "rep" and BlockDefs.is_rep(st.get("n")):
			# bloc rond / hexagonal pose seul sur le plan de travail
			var lw := _build_rep(st["n"], st, "n", true)
			lw.position = Vector2(float(st["x"]), float(st["y"]))
			lw.set_meta("stack", int(st["id"]))
			ws_root.add_child(lw)
			continue
		if str(st.get("t", "")) != "stack":
			continue   # liste des variables
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		box.position = Vector2(float(st["x"]), float(st["y"]))
		box.set_meta("stack", int(st["id"]))
		ws_root.add_child(box)
		for b in st["c"]:
			box.add_child(_build_block(b, true, 0, []))
			has_start = has_start or BlockDefs.is_hat(b["t"])
		_lists.append({"node": box, "arr": st["c"], "depth": 0, "anc": [], "stack": st})
	if not has_start:
		var hint := UiTheme.label(Langue.m("editeur.pour_que_ton_robot_bouge_colle"), 14, Color("8a93a3"))
		hint.position = Vector2(12, 4)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size = Vector2(maxf(200.0, ws_scroll.size.x - 30.0), 0)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ws_root.add_child(hint)
	_fit_canvas.call_deferred()
	_apply_highlight()


## Agrandit le plan de travail pour contenir toutes les piles (+ de la marge).
func _fit_canvas() -> void:
	for ch in ws_root.get_children():
		if ch is Label:   # phrase d'aide : tient dans la largeur visible
			ch.size = Vector2(maxf(200.0, ws_scroll.size.x / _zoom - 30.0), 0)
	var need := ws_scroll.size / _zoom
	for ch in ws_root.get_children():
		if ch.has_meta("stack"):
			var c := ch as Control
			need = need.max(c.position + c.get_combined_minimum_size() + Vector2(300, 300))
	ws_root.custom_minimum_size = need
	ws_root.size = need
	ws_root.scale = Vector2(_zoom, _zoom)
	_ws_holder.custom_minimum_size = need * _zoom


## Molette : zoom autour de la souris.
func _zoom_at(factor: float) -> void:
	var nz := clampf(_zoom * factor, 0.4, 2.0)
	if is_equal_approx(nz, _zoom):
		return
	var p := ws_root.get_local_mouse_position()   # point du plan sous la souris
	var m := get_global_mouse_position() - ws_scroll.global_position
	_zoom = nz
	_fit_canvas()
	var target := p * _zoom - m
	(func() -> void:
		ws_scroll.scroll_horizontal = int(maxf(0.0, target.x))
		ws_scroll.scroll_vertical = int(maxf(0.0, target.y))).call_deferred()


## Pile (dict) qui contient cette liste, ou {}.
func _stack_of(arr: Array) -> Dictionary:
	for st in program:
		if str(st.get("t", "")) == "stack" and is_same(st["c"], arr):
			return st
	return {}


func _remove_empty_stacks() -> void:
	for i in range(program.size() - 1, -1, -1):
		if str(program[i].get("t", "")) == "stack" and (program[i]["c"] as Array).is_empty():
			program.remove_at(i)


## Blocs en cours d'execution (un par fil) : surlignes en jaune.
func set_highlight(ids) -> void:
	var arr: Array = ids if ids is Array else ([ids] if int(ids) != 0 else [])
	if arr == _highlight:
		return
	_highlight = arr.duplicate()
	_apply_highlight()


func _apply_highlight() -> void:
	for id in _widgets:
		var w: PanelContainer = _widgets[id]
		if is_instance_valid(w) and w.has_meta("mouths"):
			w.set_meta("hl", _highlight.has(id))
			w.queue_redraw()
		elif is_instance_valid(w):
			var type := str(_find_type(id))
			w.add_theme_stylebox_override("panel", _block_style(BlockDefs.color_of(type), _highlight.has(id), BlockDefs.is_hat(type)))


func _find_type(id: int) -> String:
	var fp := BlockDefs.find_parent(program, id)
	if fp.is_empty():
		return ""
	return fp[0][fp[1]]["t"]


func get_ui_state() -> Dictionary:
	var dt := ""
	if not _drag.is_empty():
		dt = BlockDefs.block_text(_drag["block"])
	return {"ws": ws_scroll.scroll_vertical, "wsx": ws_scroll.scroll_horizontal, "pal": palette_scroll.scroll_vertical, "drag": dt, "lvl": level}


func apply_ui_state(st: Dictionary) -> void:
	ws_scroll.scroll_vertical = int(st.get("ws", 0))
	ws_scroll.scroll_horizontal = int(st.get("wsx", 0))
	set_level(str(st.get("lvl", level)))
	palette_scroll.scroll_vertical = int(st.get("pal", 0))


# ================================================================ glisser-deposer

func _on_palette_gui(event: InputEvent, type: String, preset: Dictionary, w: Control) -> void:
	if read_only or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _press.get("ev") != event:
		_press = {"ev": event, "kind": "pal", "type": type, "preset": preset,
			"pos": get_global_mouse_position(), "off": get_global_mouse_position() - w.global_position}


func _on_block_gui(event: InputEvent, id: int, w: Control) -> void:
	if read_only or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and not _in_shape(w):
		return   # zone vide d'un "repeter" / "si" (a droite des blocs) : le clic va au plan de travail
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		# le clic remonte aux blocs parents : seul le premier (le plus a l'interieur) compte
		if _menu_frame == Engine.get_process_frames():
			return
		_menu_frame = Engine.get_process_frames()
		var items: Array = [
			[Langue.m("editeur.dupliquer_ce_bloc"), func() -> void: _dup_block(id, false)],
			[Langue.m("editeur.dupliquer_toute_la_pile"), func() -> void: _dup_block(id, true)],
		]
		if mode in ["rts", "rpg"] and not BlockDefs.is_hat(_find_type(id)):
			items.append([Langue.m("editeur.point_d_arret_oui_non"), func() -> void: _toggle_bp(id)])
		_context_menu(items)
		return
	# le clic remonte aussi aux blocs parents ("repeter", "si"...) : on garde le premier,
	# c'est-a-dire le bloc le plus a l'interieur, celui qui est vraiment sous la souris.
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _press.get("frame", -1) != Engine.get_process_frames():
		_press = {"ev": event, "kind": "ws", "id": id, "frame": Engine.get_process_frames(),
			"pos": get_global_mouse_position(), "off": get_global_mouse_position() - w.global_position}


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and is_visible_in_tree():
		var wb := event as InputEventMouseButton
		if wb.pressed and (wb.button_index == MOUSE_BUTTON_WHEEL_UP or wb.button_index == MOUSE_BUTTON_WHEEL_DOWN) \
				and ws_panel.get_global_rect().has_point(get_global_mouse_position()) and _drag.is_empty():
			_zoom_at(1.1 if wb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1)
			get_viewport().set_input_as_handled()
			return
		if wb.button_index == MOUSE_BUTTON_LEFT and not wb.pressed:
			_pan = {}
	if event is InputEventMouseMotion and not _pan.is_empty():
		if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			_pan = {}
		else:
			var d: Vector2 = get_global_mouse_position() - _pan["m"]
			ws_scroll.scroll_horizontal = int(_pan["s"].x - d.x)
			ws_scroll.scroll_vertical = int(_pan["s"].y - d.y)
		return
	if event is InputEventMouseMotion:
		if _drag.is_empty() and not _press.is_empty():
			if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
				_press = {}
			elif get_global_mouse_position().distance_to(_press["pos"]) > 6.0:
				_begin_drag()
		if not _drag.is_empty():
			_update_drag()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if not _drag.is_empty():
				_end_drag()
				get_viewport().set_input_as_handled()
			_press = {}


func _begin_drag() -> void:
	# Comme Scratch : on emporte le bloc et tous ceux colles en dessous de lui.
	var blocks: Array = []
	if _press["kind"] == "pal":
		blocks = [BlockDefs.make(_press["type"], _press["preset"])]
		_drag = {"block": blocks[0], "blocks": blocks, "new": true, "off": _press["off"]}
	else:
		var fp := BlockDefs.find_parent(program, _press["id"])
		if fp.is_empty():
			_press = {}
			return
		blocks = (fp[0] as Array).slice(fp[1])
		_drag = {"block": blocks[0], "blocks": blocks, "new": false, "off": _press["off"],
			"src_arr": fp[0], "src_i": fp[1]}
		for b in blocks:
			if _widgets.has(int(b["id"])):
				_widgets[int(b["id"])].modulate.a = 0.35
	_press = {}
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 0)
	gv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in blocks:
		gv.add_child(_build_block(b, false, 0, []))
	_ghost = gv
	_ghost.modulate.a = 0.9
	_ghost.scale = Vector2(_zoom, _zoom)
	_overlay.add_child(_ghost)
	trash_label.visible = not _drag["new"]
	_update_drag()


func _update_drag() -> void:
	var mp := get_global_mouse_position()
	if _ghost != null:
		_ghost.position = mp - _drag["off"]
		_ghost.size = _ghost.get_combined_minimum_size()
	_drop = _compute_drop(mp)
	if _drop.has("line"):
		var r: Rect2 = _drop["line"]
		_line.position = r.position
		_line.size = r.size
		_line.color = Color("3a86ff")
		_line.visible = true
	else:
		_line.visible = false
	if _ghost != null:
		_ghost.modulate = Color(1, 0.5, 0.5, 0.7) if _drop.has("delete") else Color(1, 1, 1, 0.9)


func _process(delta: float) -> void:
	_process_drop_hl()
	if _hist_t > 0.0:
		_hist_t -= delta
		if _hist_t <= 0.0:
			_hist_push()
	if _drag.is_empty():
		return
	# defilement automatique pres des bords
	var mp := get_global_mouse_position()
	var r := ws_scroll.get_global_rect()
	if r.has_point(mp) or (mp.x > r.position.x and mp.x < r.end.x):
		if mp.y < r.position.y + 30:
			ws_scroll.scroll_vertical -= int(600 * delta)
		elif mp.y > r.end.y - 30:
			ws_scroll.scroll_vertical += int(600 * delta)
	if mp.y > r.position.y and mp.y < r.end.y and mp.x > r.end.x - 30 and mp.x < r.end.x:
		ws_scroll.scroll_horizontal += int(600 * delta)


func _compute_drop(mp: Vector2) -> Dictionary:
	if palette_panel.get_global_rect().has_point(mp):
		return {"delete": true}
	if not ws_panel.get_global_rect().has_point(mp):
		return {}
	var new_pos: Vector2 = ((mp - _drag["off"] - ws_root.global_position) / _zoom).max(Vector2.ZERO)
	var drag_ids: Array = []
	for b in _drag["blocks"]:
		drag_ids.append(int(b["id"]))
	var whole_stack: bool = not _drag["new"] and int(_drag.get("src_i", -1)) == 0 \
		and not _stack_of(_drag.get("src_arr", [])).is_empty()
	# un evenement se pose seul, ou au-dessus d'une pile qui n'en a pas
	if BlockDefs.is_hat(_drag["blocks"][0]["t"]):
		for L in _lists:
			if not L.has("stack") or L["arr"].is_empty() or BlockDefs.is_hat(L["arr"][0]["t"]):
				continue
			if not _drag["new"] and is_same(L["arr"], _drag.get("src_arr")):
				continue
			var node: Control = L["node"]
			var top := Rect2(node.global_position + Vector2(-30, -60), Vector2(node.get_global_rect().size.x + 60, 80))
			if top.has_point(mp):
				return {"top": L, "line": Rect2(node.global_position.x, node.global_position.y - 3.0, maxf(node.get_global_rect().size.x, 160.0), 4.0)}
		return {"new": new_pos}
	var best: Dictionary = {}
	for L in _lists:
		var node: Control = L["node"]
		if not is_instance_valid(node) or not node.is_visible_in_tree():
			continue
		if not _drag["new"] and _shares(L["anc"], drag_ids):
			continue
		if whole_stack and is_same(L["arr"], _drag["src_arr"]):
			continue   # on deplace toute la pile : elle ne se colle pas a elle-meme
		var rect := node.get_global_rect().grow(3)
		if L.has("stack"):
			rect = node.get_global_rect().grow_individual(16, 10, 16, 34)
		if rect.has_point(mp) and (best.is_empty() or L["depth"] > best["depth"]):
			best = L
	if best.is_empty():
		return {"new": new_pos}
	var node: Control = best["node"]
	var kids: Array = []
	for ch in node.get_children():
		if ch.has_meta("bid"):
			kids.append(ch)
	var idx := kids.size()
	var y := node.global_position.y + 2.0
	if not kids.is_empty():
		var last: Control = kids.back()
		y = last.get_global_rect().end.y + 1.0
	for k in kids.size():
		var r: Rect2 = kids[k].get_global_rect()
		if mp.y < r.get_center().y:
			idx = k
			y = r.position.y - 2.0
			break
	var arr: Array = best["arr"]
	if idx == 0 and not arr.is_empty() and BlockDefs.is_hat(arr[0]["t"]):
		idx = 1   # rien au-dessus d'un evenement
		y = kids[0].get_global_rect().end.y + 1.0 if kids.size() > 0 else y
	# rien sous un « répéter indéfiniment », et lui ne se glisse pas au-dessus d'autres blocs
	var rest: Array = []   # blocs qui seront sous les blocs deposes
	for k in range(idx, arr.size()):
		if _drag["new"] or not (is_same(arr, _drag.get("src_arr")) and k >= int(_drag["src_i"]) and k < int(_drag["src_i"]) + _drag["blocks"].size()):
			rest.append(arr[k])
	var before_i := idx - 1
	if not _drag["new"] and is_same(arr, _drag.get("src_arr")) and before_i >= int(_drag["src_i"]) and before_i < int(_drag["src_i"]) + _drag["blocks"].size():
		before_i = int(_drag["src_i"]) - 1
	if before_i >= 0 and BlockDefs.is_cap(str(arr[before_i]["t"])):
		return {"new": new_pos}
	for k in _drag["blocks"].size() - 1:
		if BlockDefs.is_cap(str(_drag["blocks"][k]["t"])):
			return {"new": new_pos}
	if BlockDefs.is_cap(str(_drag["blocks"].back()["t"])) and not rest.is_empty():
		return {"new": new_pos}
	return {"L": best, "index": idx, "line": Rect2(node.global_position.x, y - 1.0, maxf(node.get_global_rect().size.x, 160.0), 4.0)}


func _shares(a: Array, b: Array) -> bool:
	for x in a:
		if b.has(x):
			return true
	return false


func _end_drag() -> void:
	var blocks: Array = _drag["blocks"]
	var n := blocks.size()
	var is_new: bool = _drag["new"]
	var src_arr: Array = _drag.get("src_arr", [])
	var src_i: int = _drag.get("src_i", -1)
	var changed := false
	if _drop.has("delete"):
		if not is_new:
			for k in n:
				src_arr.remove_at(src_i)
			changed = true
			Sfx.play("ui_delete", -4.0)
	elif _drop.has("L") or _drop.has("top"):
		Sfx.play("ui_snap", -3.0)
	if _drop.has("delete"):
		pass
	elif _drop.has("new"):
		var pos: Vector2 = _drop["new"]
		var src_stack := _stack_of(src_arr) if not is_new else {}
		if not is_new and src_i == 0 and not src_stack.is_empty():
			src_stack["x"] = pos.x   # toute la pile : on la deplace
			src_stack["y"] = pos.y
		else:
			if not is_new:
				for k in n:
					src_arr.remove_at(src_i)
			program.append(BlockDefs.make_stack(blocks, pos.x, pos.y))
		changed = true
	elif _drop.has("top"):
		var arr: Array = _drop["top"]["arr"]
		if not is_new:
			for k in n:
				src_arr.remove_at(src_i)
		for k in n:
			arr.insert(k, blocks[k])
		changed = true
	elif _drop.has("L"):
		var arr: Array = _drop["L"]["arr"]
		var idx: int = _drop["index"]
		var ok := true
		if not is_new:
			if is_same(src_arr, arr) and idx >= src_i and idx <= src_i + n:
				ok = false   # depose a sa propre place : rien ne change
			else:
				if is_same(src_arr, arr) and src_i < idx:
					idx -= n
				for k in n:
					src_arr.remove_at(src_i)
		if ok:
			idx = clampi(idx, 0, arr.size())
			for k in n:
				arr.insert(idx + k, blocks[k])
			changed = true
	_remove_empty_stacks()
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_line.visible = false
	trash_label.visible = false
	_drag = {}
	_drop = {}
	if changed:
		program_changed.emit()
	_render()


# ================================================================ clic droit : dupliquer

func _context_menu(items: Array) -> void:
	var pm := PopupMenu.new()
	for i in items.size():
		pm.add_item(items[i][0], i)
	pm.id_pressed.connect(func(i: int) -> void: items[i][1].call())
	pm.popup_hide.connect(pm.queue_free)
	add_child(pm)
	pm.position = Vector2i(get_screen_position() + get_local_mouse_position())
	pm.popup()


## Point d'arret (mode RTS) : le programme se met en pause avant ce bloc.
func _toggle_bp(id: int) -> void:
	for st in program:
		if st is Dictionary and st.get("t", "") == "stack":
			var r := BlockDefs.find_parent(st["c"], id)
			if not r.is_empty():
				var b: Dictionary = r[0][r[1]]
				if b.get("bp", false):
					b.erase("bp")
				else:
					b["bp"] = true
				_hist_push()
				program_changed.emit()
				_render()
				return


## Ou poser une copie : pres de la souris, sur le plan de travail.
func _dup_pos() -> Vector2:
	var p := ws_root.get_local_mouse_position() + Vector2(24, 24)
	return Vector2(maxf(0.0, p.x), maxf(0.0, p.y))


## Copie profonde avec de nouveaux numeros de blocs.
func _renew_ids(arr: Array) -> void:
	for b in arr:
		if b is Dictionary:
			b["id"] = BlockDefs.new_id()
			for k in ["c", "e"]:
				if b.get(k) is Array:
					_renew_ids(b[k])


## whole = false : ce bloc seulement (avec ce qu'il contient) ; true : toute la pile.
func _dup_block(id: int, whole: bool) -> void:
	var blocks: Array = []
	if whole:
		for st in program:
			if str(st.get("t", "")) == "stack" and not BlockDefs.find_parent(st["c"], id).is_empty():
				blocks = (st["c"] as Array).duplicate(true)
				break
	else:
		var fp := BlockDefs.find_parent(program, id)
		if fp.is_empty():
			return
		blocks = [(fp[0][fp[1]] as Dictionary).duplicate(true)]
	if blocks.is_empty():
		return
	_renew_ids(blocks)
	var pos := _dup_pos()
	program.append(BlockDefs.make_stack(blocks, pos.x, pos.y))
	program_changed.emit()
	_render()


func _dup_rep(n: Dictionary) -> void:
	var pos := _dup_pos()
	program.append({"t": "rep", "id": BlockDefs.new_id(), "x": pos.x, "y": pos.y, "n": n.duplicate(true)})
	program_changed.emit()
	_render.call_deferred()
