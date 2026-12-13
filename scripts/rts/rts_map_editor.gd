class_name RtsMapEditor
extends Control
## Editeur de cartes du mode RTS : peindre le terrain, poser les ressources et les departs,
## enregistrer (user://cartes_rts). Les cartes enregistrees apparaissent dans la preparation de partie.

signal closed

const TOOLS := [["terre", "Terre"], ["eau", "Eau"], ["montagne", "Montagne"], ["arbre", "Arbre"], ["buisson", "Buisson"],
	["poisson", "Poissons"], ["carriere", "Pierre"], ["mine", "Métal"], ["depart", "Départ"], ["gomme", "Gomme"]]

var view: RtsView
var map := {}
var tool := "terre"
var brush := 1
var name_edit: LineEdit
var o_size: OptionButton
var o_biome: OptionButton
var status: Label
var _tool_btns := {}
var _next_id := 1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = UiTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := UiTheme.vbox(4)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var top := UiTheme.panel(UiTheme.PANEL, 5)
	root.add_child(top)
	var h := UiTheme.hbox(8)
	top.add_child(h)
	h.add_child(UiTheme.label("Éditeur de cartes", 18, UiTheme.WARN))
	o_size = OptionButton.new()
	for s in ["Petite", "Moyenne", "Grande"]:
		o_size.add_item(s)
	o_size.select(1)
	o_size.focus_mode = Control.FOCUS_NONE
	h.add_child(o_size)
	o_biome = OptionButton.new()
	for b in RtsData.biomes():
		o_biome.add_item(str(RtsData.biomes()[b].get("label", b)).capitalize())
	o_biome.focus_mode = Control.FOCUS_NONE
	h.add_child(o_biome)
	h.add_child(UiTheme.button("Carte vide", _new_empty, UiTheme.PANEL_LIGHT))
	h.add_child(UiTheme.button("Carte au hasard", _new_random, UiTheme.PANEL_LIGHT))
	h.add_child(UiTheme.button("Ouvrir…", _open_menu, UiTheme.PANEL_LIGHT))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "nom de la carte"
	name_edit.custom_minimum_size.x = 180
	name_edit.max_length = 32
	h.add_child(name_edit)
	h.add_child(UiTheme.button("Enregistrer", _save, UiTheme.GOOD))
	h.add_child(UiTheme.button("Fermer", func() -> void: closed.emit(), UiTheme.BAD.darkened(0.3)))
	var body := UiTheme.hbox(4)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var tp := UiTheme.panel(UiTheme.PANEL, 6)
	body.add_child(tp)
	var tv := UiTheme.vbox(4)
	tp.add_child(tv)
	tv.add_child(UiTheme.label("Outil", 14, UiTheme.TEXT_DIM))
	for t in TOOLS:
		var b := UiTheme.button(str(t[1]), _set_tool.bind(str(t[0])), UiTheme.PANEL_LIGHT)
		_tool_btns[str(t[0])] = b
		tv.add_child(b)
	tv.add_child(UiTheme.label("Taille du pinceau", 14, UiTheme.TEXT_DIM))
	var bo := OptionButton.new()
	for s in ["1 case", "3 cases", "5 cases"]:
		bo.add_item(s)
	bo.focus_mode = Control.FOCUS_NONE
	bo.item_selected.connect(func(i: int) -> void: brush = [1, 3, 5][i])
	tv.add_child(bo)
	var help := UiTheme.label("Clic gauche : peindre\nMolette : zoom\nBouton du milieu\nou Espace + glisser :\ndéplacer la carte", 12, UiTheme.TEXT_DIM)
	tv.add_child(help)
	view = RtsView.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.paint_mode = true
	view.painted.connect(_on_paint)
	body.add_child(view)
	status = UiTheme.label("", 14, UiTheme.TEXT_DIM)
	root.add_child(status)
	_set_tool("terre")
	_new_random.call_deferred()


func _set_tool(t: String) -> void:
	tool = t
	for k in _tool_btns:
		(_tool_btns[k] as Button).modulate = Color(1.6, 1.6, 1.0) if k == t else Color.WHITE


func _size_name() -> String:
	return ["petite", "moyenne", "grande"][o_size.selected]


func _biome() -> String:
	return RtsData.biomes().keys()[o_biome.selected]


func _new_empty() -> void:
	var nn: int = RtsMapGen.SIZES[_size_name()]
	var tr := PackedByteArray()
	tr.resize(nn * nn)
	_set_map({"n": nn, "terr": tr, "biome": _biome(), "seed": 0, "nodes": [], "starts": [], "ents": []})


func _new_random() -> void:
	_set_map(RtsMapGen.generate(randi_range(1, 99999), _size_name(), _biome(), 2))


func _set_map(m: Dictionary) -> void:
	map = m
	view.set_map(m)
	view.zoom = clampf(view.size.y / maxf(1.0, float(int(m["n"]) * view.tile)), 0.35, 1.0) if view.size.y > 0 else 0.5
	view.center_on(Vector2(int(m["n"]), int(m["n"])) * view.tile / 2.0)
	_sync()


## Les ressources sont montrees comme dans le jeu.
func _sync() -> void:
	var rows: Array = []
	_next_id = 1
	for nd in map["nodes"]:
		rows.append([_next_id, str(nd[0]), -1, float(nd[1]), float(nd[2]), 1, 1, 0, 0, 0, "", "", 0])
		_next_id += 1
	view.ents = rows
	view.starts = map["starts"]
	view.queue_redraw()
	status.text = "%d × %d cases · %d ressources · %d départs (il en faut au moins 2 pour jouer à plusieurs)" % [
		int(map["n"]), int(map["n"]), (map["nodes"] as Array).size(), (map["starts"] as Array).size()]


func _on_paint(w: Vector2, first: bool) -> void:
	if map.is_empty():
		return
	var nn := int(map["n"])
	var ts := float(view.tile)
	var c := Vector2i(int(floor(w.x / ts)), int(floor(w.y / ts)))
	if c.x < 0 or c.y < 0 or c.x >= nn or c.y >= nn:
		return
	var terr: PackedByteArray = map["terr"]
	match tool:
		"terre", "eau", "montagne":
			var v: int = {"terre": 0, "eau": 1, "montagne": 2}[tool]
			var cells: Array = []
			var r := brush / 2
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					var cc := c + Vector2i(x, y)
					if cc.x >= 0 and cc.y >= 0 and cc.x < nn and cc.y < nn and terr[cc.y * nn + cc.x] != v:
						terr[cc.y * nn + cc.x] = v
						cells.append(cc)
			if cells.is_empty():
				return
			map["terr"] = terr
			view.terr = terr
			# les ressources sur une case devenue impossible disparaissent
			map["nodes"] = (map["nodes"] as Array).filter(func(nd: Array) -> bool:
				var nc := Vector2i(int(float(nd[1]) / ts), int(float(nd[2]) / ts))
				var want := 1 if str(nd[0]) == "poisson" else 0
				return terr[nc.y * nn + nc.x] == want)
			view.update_tiles(cells)
			_sync()
		"gomme":
			var p := (Vector2(c) + Vector2(0.5, 0.5)) * ts
			var before := (map["nodes"] as Array).size() + (map["starts"] as Array).size()
			map["nodes"] = (map["nodes"] as Array).filter(func(nd: Array) -> bool:
				return Vector2(float(nd[1]), float(nd[2])).distance_to(p) > ts * (brush * 0.5 + 0.3))
			map["starts"] = (map["starts"] as Array).filter(func(st: Array) -> bool:
				return Vector2(float(st[0]), float(st[1])).distance_to(p) > ts * 2.0)
			if before != (map["nodes"] as Array).size() + (map["starts"] as Array).size():
				_sync()
		"depart":
			if not first:
				return
			if (map["starts"] as Array).size() >= 8:
				status.text = "8 départs au maximum."
				return
			for y in range(-2, 3):
				for x in range(-2, 3):
					var cc := c + Vector2i(x, y)
					if cc.x < 0 or cc.y < 0 or cc.x >= nn or cc.y >= nn or terr[cc.y * nn + cc.x] != 0:
						status.text = "Un départ a besoin de terre tout autour (5 × 5 cases)."
						return
			map["starts"].append([(c.x + 0.5) * ts, (c.y + 0.5) * ts])
			_sync()
		_:
			var want := 1 if tool == "poisson" else 0
			if terr[c.y * nn + c.x] != want:
				return
			var p := (Vector2(c) + Vector2(0.5, 0.5)) * ts
			for nd in map["nodes"]:
				if Vector2(float(nd[1]), float(nd[2])).distance_to(p) < ts * 0.9:
					return
			map["nodes"].append([tool, p.x, p.y])
			_sync()


func _save() -> void:
	var nm := name_edit.text.strip_edges()
	if nm == "":
		status.text = "Donne un nom à la carte."
		return
	if (map["starts"] as Array).is_empty():
		status.text = "Place au moins un départ (outil « Départ »)."
		return
	var err := RtsMapGen.save_map(nm, map)
	status.text = err if err != "" else "Carte « %s » enregistrée : elle est maintenant dans la liste des cartes." % nm


func _open_menu() -> void:
	var pop := PopupPanel.new()
	var v := UiTheme.vbox(6)
	pop.add_child(v)
	var lst := ItemList.new()
	lst.custom_minimum_size = Vector2(320, 240)
	v.add_child(lst)
	var names := RtsMapGen.list_saved()
	for n in names:
		lst.add_item(str(n))
	var h := UiTheme.hbox(6)
	v.add_child(h)
	h.add_child(UiTheme.button("Ouvrir", func() -> void:
		var s := lst.get_selected_items()
		if s.is_empty():
			return
		var m := RtsMapGen.load_map(str(names[s[0]]))
		pop.hide()
		if m.is_empty():
			status.text = "Impossible de lire cette carte."
			return
		name_edit.text = str(names[s[0]])
		_set_map(m), UiTheme.GOOD))
	h.add_child(UiTheme.button("Supprimer", func() -> void:
		var s := lst.get_selected_items()
		if s.is_empty():
			return
		DirAccess.remove_absolute("%s/%s.json" % [RtsMapGen.DIR, str(names[s[0]]).validate_filename()])
		names.remove_at(s[0])
		lst.remove_item(s[0]), UiTheme.BAD.darkened(0.3)))
	h.add_child(UiTheme.button("Fermer", func() -> void: pop.hide(), UiTheme.PANEL_LIGHT))
	pop.popup_hide.connect(pop.queue_free)
	add_child(pop)
	pop.popup_centered()
