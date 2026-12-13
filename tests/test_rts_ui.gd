extends Node
## Test de l'interface du mode RTS (sans fenetre) :
##   godot --headless --path . res://tests/test_rts_ui.tscn

var failures := 0


func check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	get_window().size = Vector2i(1400, 900)
	var scr := RtsScreen.new()
	get_tree().root.add_child(scr)
	await frames(3)
	print("Preparation et lancement")
	check(scr.setup_root.visible, "l'ecran de preparation s'affiche")
	scr.o_size.select(0)
	scr.o_seed.value = 11
	scr.o_type.select(0)
	scr._update_setup()
	scr._start_new()
	await frames(20)
	check(scr.sim != null and scr.game_root.visible, "la partie demarre")
	check(scr.view.ents.size() > 10, "la carte montre des entites (%d)" % scr.view.ents.size())
	check(scr.res_labels["bois"].text == "200", "barre des ressources : bois = %s" % scr.res_labels["bois"].text)
	print("Selection et ordres")
	var vill: Array = []
	var hall: Array = []
	for e in scr.view.ents:
		if int(e[2]) == 0 and str(e[1]) == "villageois":
			vill = e
		if int(e[2]) == 0 and str(e[1]) == "hotel_de_ville":
			hall = e
	scr._on_click(Vector2(float(vill[3]), float(vill[4])), false, false)
	check(scr.sel == [int(vill[0])], "clic : le villageois est selectionne")
	var labels: Array = []
	for c in scr.actions.get_children():
		if c is Button:
			labels.append((c as Button).text)
	check(labels.has("Construire…") and labels.has("Programme…"), "boutons d'actions du villageois")
	var tree: Array = []
	var bd := INF
	for e in scr.view.ents:
		if str(e[1]) == "arbre":
			var d := Vector2(float(e[3]), float(e[4])).distance_to(Vector2(float(vill[3]), float(vill[4])))
			if d < bd:
				bd = d
				tree = e
	scr._on_right(Vector2(float(tree[3]), float(tree[4])), false)
	await frames(2)
	var u: RtsSim.Ent = scr.sim.ents[int(vill[0])]
	check(str(u.task.get("k", "")) == "gather" and str(u.task.get("res", "")) == "bois", "clic droit sur un arbre : recolte du bois")
	scr._on_rect(Rect2(Vector2(float(vill[3]) - 50, float(vill[4]) - 50), Vector2(100, 100)), false)
	check(scr.sel.has(int(vill[0])), "selection en rectangle")
	var ev := InputEventKey.new()
	ev.keycode = KEY_1
	ev.pressed = true
	ev.ctrl_pressed = true
	scr._unhandled_key_input(ev)
	scr._set_sel([])
	ev.ctrl_pressed = false
	scr._unhandled_key_input(ev)
	check(scr.sel.has(int(vill[0])), "groupe de controle Ctrl+1 puis 1")
	print("Construction")
	scr._open_build_menu(false)
	await frames(2)
	check(scr.build_grid.get_child_count() > 5, "menu de construction (%d batiments)" % scr.build_grid.get_child_count())
	var house: Button = null
	for c in scr.build_grid.get_children():
		if c is Button and c.accessibility_name == RtsData.label("maison"):
			house = c
			break
	check(house != null, "maison proposée dans le menu")
	if house != null:
		var pictures := house.find_children("*", "TextureRect", true, false)
		var tint: Color = scr.view.colors.get(0, Color.WHITE)
		check(not pictures.is_empty() and pictures[0].texture == RtsArt.texture("buildings", "maison", tint),
			"le menu réutilise le sprite de la maison")
		house.pressed.emit()
	var spot := scr.sim.find_spot(0, "maison", Vector2(float(hall[3]), float(hall[4])))
	await frames(2)
	check(not scr.view.ghost.is_empty(), "fantome de construction")
	scr._on_placed((Vector2(spot) + Vector2(1, 1)) * scr.view.tile)
	await frames(3)
	var sites := 0
	for e in scr.sim.ents.values():
		if e.owner == 0 and e.type == "maison":
			sites += 1
	check(sites == 1, "maison posee par la souris")
	check(str(u.task.get("k", "")) == "build", "le villageois va construire")
	print("Batiment : production")
	scr._set_sel([int(hall[0])])
	await frames(2)
	var prod: Button = null
	var research := 0
	for c in scr.actions.get_children():
		if c is Button and c.tooltip_text.begins_with("Produire : villageois"):
			prod = c
		if c is Button and c.tooltip_text.begins_with("villageois plus rapides"):
			research += 1
	check(prod != null, "bouton de production du villageois")
	check(research == 2, "les deux niveaux de vitesse sont proposés une seule fois")
	if prod != null:
		check(prod.text.is_empty() and prod.icon != null and prod.tooltip_text.contains("Coût :"),
			"production par icône avec coût en infobulle")
		prod.pressed.emit()
		await frames(2)
		check(not scr.sim.ents[int(hall[0])].queue.is_empty(), "villageois en production")
		if scr.sim.ents[int(hall[0])].queue.is_empty():
			print("    ", scr.sim.pl(0)["log"].slice(-3), " ", scr.sim.pl(0)["stock"], " ", scr.sel, " ", scr.sim.command(0, {"k": "produce", "ids": [int(hall[0])], "ut": "villageois"}))
	print("Programmes et debogage")
	scr._set_sel([int(vill[0])])
	scr._open_program_for_sel()
	await frames(3)
	check(scr.prog_root.visible, "editeur de programmes ouvert")
	check(str(scr._scopes[scr._scope_i][0]) == "family" and str(scr._scopes[scr._scope_i][1]) == "villageois", "portee : famille Villageois")
	var prog := [BlockDefs.make_stack([BlockDefs.make("ev_created"), BlockDefs.make("gather", {"rs": "pierre"})], 20, 20)]
	scr.editor.set_program(BlockDefs.sanitize(prog))
	scr._apply_program()
	check(not scr.sim.vm.get_program(0, "family", "villageois").is_empty(), "programme de famille applique")
	scr._dbg_toggle()
	check(bool(scr.sim.pl(0)["debug"]["paused"]), "pause des programmes")
	scr._dbg_step()
	scr._update_debug()
	scr._dbg_toggle()
	check(not bool(scr.sim.pl(0)["debug"]["paused"]), "reprise des programmes")
	scr.editor._toggle_bp(int(scr.editor.program.filter(func(s: Dictionary) -> bool: return s.get("t", "") == "stack")[0]["c"][1]["id"]))
	check(JSON.stringify(scr.editor.program).contains("\"bp\":true"), "point d'arret pose dans l'editeur")
	scr._toggle_programs()
	check(not scr.prog_root.visible, "editeur ferme (programme applique)")
	print("Sauvegarde")
	for i in 60:
		scr.sim.step()
	scr._save_game()
	var d := DirAccess.open(RtsScreen.SAVE_DIR)
	var saves := 0
	var last := ""
	if d != null:
		for f in d.get_files():
			saves += 1
			last = f
	check(saves > 0, "partie enregistree")
	var txt := FileAccess.get_file_as_string(RtsScreen.SAVE_DIR + "/" + last)
	var loaded := RtsSim.from_text(txt)
	check(loaded != null and loaded.ents.size() == scr.sim.ents.size(), "partie rechargee")
	if loaded != null:
		scr._start_game(loaded, 0)
		await frames(5)
		check(scr.view.ents.size() > 10, "partie rechargee affichee")
	DirAccess.remove_absolute(RtsScreen.SAVE_DIR + "/" + last)
	print("Editeur de cartes")
	scr._back_to_setup()
	scr._open_map_editor()
	await frames(5)
	var ed: RtsMapEditor = null
	for c in scr.get_children():
		if c is RtsMapEditor:
			ed = c
	check(ed != null, "editeur de cartes ouvert")
	if ed != null:
		ed._new_empty()
		ed._set_tool("eau")
		ed._on_paint(Vector2(100, 100), true)
		check((ed.map["terr"] as PackedByteArray)[3 * int(ed.map["n"]) + 3] == 1, "peindre de l'eau")
		ed._set_tool("arbre")
		ed._on_paint(Vector2(600, 600), true)
		check((ed.map["nodes"] as Array).size() == 1, "poser un arbre")
		ed._set_tool("depart")
		ed._on_paint(Vector2(400, 400), true)
		ed._on_paint(Vector2(1500, 1500), true)
		check((ed.map["starts"] as Array).size() == 2, "poser deux departs")
		ed.name_edit.text = "test_auto"
		ed._save()
		check(RtsMapGen.list_saved().has("test_auto"), "carte enregistree")
		var m := RtsMapGen.load_map("test_auto")
		var s := RtsSim.new()
		s.setup({"map": m, "players": [{"name": "A", "team": 0}, {"name": "B", "team": 1}]})
		check(s.count_of(0, "hotel_de_ville") == 1 and s.count_of(1, "hotel_de_ville") == 1, "partie sur la carte de l'editeur")
		DirAccess.remove_absolute(RtsMapGen.DIR + "/test_auto.json")
		ed.closed.emit()
	await frames(2)
	scr.queue_free()
	await frames(2)
	print("TESTS RTS UI: " + ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
