extends Node
## Coffre à 3 pages, serveur et fenêtre (sans affichage) : godot --headless --path . res://tests/test_coffre.tscn

var fails := 0
var s: RpgScreen
var w: RpgWorld


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func vue() -> void:
	for i in 2:
		w.step()
		s._refresh()
		s._update_windows()
		await get_tree().process_frame


func cmd(k: String, p := {}) -> String:
	p["k"] = k
	return w.command("p", p)


func total(id: String) -> int:
	var n := w.count_item("p", id)
	for p in RpgWorld.stock_pages():
		n += RpgWorld.count_in(w.stock_page("p", p), id)
	return n


func onglets() -> Array:
	return s.npc_box.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return Langue.lire(b.text).begins_with("Page "))


func _ready() -> void:
	await get_tree().process_frame
	s = load("res://scripts/rpg/rpg_screen.gd").new()
	s.solo_save_dir = "user://test_coffre"   # jamais les vraies sauvegardes
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	await get_tree().process_frame
	s.remote = false
	if s.select_root == null:
		s.select_root = Control.new()
		s.add_child(s.select_root)
	var c := RpgWorld.new_character("p", "a", "P", "#ff0000", {})
	c["stock"] = [{"id": "arc_1", "q": 1, "uid": 900}]   # un ancien coffre, d'avant les pages
	s._start(c)
	s.set_process(false)
	w = s.world
	c = w.chars["p"]
	var e := w.pc("p")
	var g: RpgWorld.Ent
	for o: RpgWorld.Ent in w.ents.values():
		if o.kind == "npc" and o.type == "stockage":
			g = o
	print("serveur")
	var places := int(RpgData.section("inventaire")["stockage"])
	check(RpgWorld.stock_pages() == 3 and places == 200, "3 pages de 200 places")
	e.pos = g.pos + Vector2(1500, 0)
	w._regrid(e)
	var loin: Dictionary = w.view("p")["c"]
	check((loin["stock"] as Array).is_empty() and (loin["coffre"] as Array).is_empty(), "loin du gardien, le coffre n'est pas envoyé")
	check(cmd("stock_put", {"i": 0}) != "", "loin du gardien, on ne range rien")
	e.pos = g.pos + Vector2(40, 0)
	w._regrid(e)
	check(w.near_npc(e, "stockage") != null, "à côté de Coffrin")
	var pres: Dictionary = w.view("p")["c"]
	check(str(pres["stock"][0]["id"]) == "arc_1" and pres["coffre"] == [0, [1, 0, 0]], "l'ancien coffre est en page 1")
	w._add_item("p", {"id": "potion_vie_1", "q": 30, "plus": 0, "rar": 0})
	var pv := total("potion_vie_1")
	var i := w.find_item("p", "potion_vie_1")
	check(cmd("stock_put", {"i": i, "p": 2}) == "" and RpgWorld.count_in(w.stock_page("p", 2), "potion_vie_1") > 0 and w.stock_page("p", 0).size() == 1, "ranger en page 3")
	cmd("stock_page", {"p": 2})
	check(w.view("p")["c"]["coffre"][0] == 2 and str(w.view("p")["c"]["stock"][0]["id"]) == "potion_vie_1", "afficher la page 3")
	check(cmd("stock_vers", {"a": 0, "p": 2, "vers": 1}) == "" and w.stock_page("p", 2).is_empty() and RpgWorld.count_in(w.stock_page("p", 1), "potion_vie_1") > 0, "de la page 3 à la page 2")
	check(total("potion_vie_1") == pv, "aucune potion perdue ni doublée")
	check(cmd("stock_take", {"i": 0, "p": 1}) == "" and total("potion_vie_1") == pv and w.stock_page("p", 1).is_empty(), "reprendre")
	for n in places:
		w.stock_page("p", 1).append({"id": "arc_1", "q": 1, "uid": 1000 + n})
	check(cmd("stock_vers", {"a": 0, "p": 0, "vers": 1}) != "" and w.stock_page("p", 0).size() == 1, "page 2 pleine : refusé, l'objet reste en page 1")
	check(cmd("stock_put", {"i": w.find_item("p", "potion_vie_1"), "p": 1}) != "" and total("potion_vie_1") == pv, "page 2 pleine : on n'y range plus rien")
	check(cmd("stock_put", {"i": w.find_item("p", "potion_vie_1"), "p": 2}) == "" and total("potion_vie_1") == pv, "mais la page 3 a de la place")
	for mauvais in [{"a": 0, "p": 0, "vers": 9}, {"a": 0, "p": -1, "vers": 1}, {"a": 99, "p": 0, "vers": 2}, {"a": 0, "p": 0, "vers": 0}]:
		cmd("stock_vers", mauvais)
	cmd("stock_page", {"p": 50})
	check(w.stock_page("p", 0).size() == 1 and w.stock_page("p", 1).size() == places and e.coffre == 2, "les demandes fausses ne font rien")
	var relu: Dictionary = JSON.parse_string(JSON.stringify(c))
	check((relu["stock_pages"] as Array).size() == 2 and (relu["stock_pages"][0] as Array).size() == places, "les pages sont sauvegardées avec le personnage")
	print("fenêtre")
	cmd("stock_page", {"p": 0})
	s._npc = "stockage"
	s._npc_id = g.id
	s.win_npc.visible = true
	s.win_char.visible = true
	await vue()
	var o := onglets()
	check(o.size() == 3 and Langue.lire(str(o[1].tooltip_text)).contains("200"), "3 onglets : %s" % [o.map(func(b: Button) -> String: return Langue.lire(b.text))])
	(o[2] as Button).pressed.emit()
	await vue()
	check(s._coffre_page() == 2, "un clic sur l'onglet affiche la page 3")
	i = w.find_item("p", "potion_vie_1")
	if i < 0:
		w._add_item("p", {"id": "potion_vie_1", "q": 5, "plus": 0, "rar": 0})
		i = w.find_item("p", "potion_vie_1")
	var avant := RpgWorld.count_in(w.stock_page("p", 2), "potion_vie_1")
	await vue()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	(s.inv_grid.get_child(i) as Control).gui_input.emit(ev)
	await vue()
	check(RpgWorld.count_in(w.stock_page("p", 2), "potion_vie_1") > avant and w.find_item("p", "potion_vie_1") != i, "clic droit dans le sac : rangé dans la page affichée")
	print("RESULTAT : %d echec(s)" % fails)
	get_tree().quit(fails)
