extends Node
## Test d'interface (sans fenetre) :
##   godot --headless --path . res://tests/test_ui.tscn

var failures := 0
var net: Node


func check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func stack_list(ed: BlockEditor, arr: Array) -> Dictionary:
	for L in ed._lists:
		if L.has("stack") and is_same(L["arr"], arr):
			return L
	return {}


func inner_list(ed: BlockEditor, arr: Array) -> Dictionary:
	for L in ed._lists:
		if is_same(L["arr"], arr):
			return L
	return {}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	net = get_node("/root/Net")
	var main: Control = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await frames(2)

	print("Hors ligne")
	main.name_edit.text = "TestEleve"
	main._offline()
	await frames(5)
	check(net.role == "student" and net.offline, "mode hors ligne")
	var scr = main.screen
	check(scr is StudentScreen, "ecran eleve affiche")
	var ed: BlockEditor = scr.editor
	# programme : repeter jusqu'a mur juste devant { avancer de 20 }
	var rep := BlockDefs.make("until", {"cond": {"w": "mur", "z": 0}})
	rep["c"].append(BlockDefs.make("move", {"n": "20"}))
	ed.set_program([rep])
	ed.program_changed.emit()
	await frames(3)
	check(ed.program.size() == 1 and ed.program[0]["c"][0]["t"] == "start", "ancien programme : place sous l'evenement")
	check(ed._lists.size() == 2, "zones de depot : pile + interieur de la boucle")
	var S: Array = ed.program[0]["c"]
	var loop: Dictionary = S[1]
	# ajout d'un bloc "sauter" a la fin de la pile
	var jb := BlockDefs.make("jump")
	ed._drag = {"block": jb, "blocks": [jb], "new": true, "off": Vector2.ZERO}
	ed._drop = {"L": stack_list(ed, S), "index": 3}
	ed._end_drag()
	check(S.size() == 3 and S[2]["t"] == "jump", "ajout par glisser-deposer")
	# deplacement du bloc "sauter" dans la boucle
	await frames(1)
	ed._drag = {"block": S[2], "blocks": [S[2]], "new": false, "off": Vector2.ZERO, "src_arr": S, "src_i": 2}
	ed._drop = {"L": inner_list(ed, loop["c"]), "index": 0}
	ed._end_drag()
	check(S.size() == 2 and loop["c"][0]["t"] == "jump", "imbrication dans la boucle")
	# suppression du dernier bloc de la boucle
	await frames(1)
	ed._drag = {"block": loop["c"][1], "blocks": [loop["c"][1]], "new": false, "off": Vector2.ZERO, "src_arr": loop["c"], "src_i": 1}
	ed._drop = {"delete": true}
	ed._end_drag()
	check(loop["c"].size() == 1, "suppression")
	# sortir des blocs de la boucle et les poser a cote (nouvelle pile, qui ne s'execute pas)
	await frames(1)
	loop["c"].append(BlockDefs.make("move", {"n": "5"}))
	ed._render()
	await frames(1)
	var jid := int(loop["c"][0]["id"])
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ed._on_block_gui(ev, jid, ed._widgets[jid])
	ed._on_block_gui(ev.duplicate(), int(loop["id"]), ed._widgets[int(loop["id"])])
	check(ed._press["id"] == jid, "clic sur un bloc interieur : c'est lui qui est pris")
	ed._begin_drag()
	check(ed._drag["blocks"].size() == 2, "il emporte le bloc du dessous")
	ed._drop = {"new": Vector2(300, 250)}
	ed._end_drag()
	check(ed.program.size() == 2 and loop["c"].is_empty(), "blocs poses a part (nouvelle pile)")
	check(BlockDefs.runnable(ed.program).size() == 1, "une pile sans evenement ne s'execute pas")
	# detacher la boucle de l'evenement
	ed._drag = {"block": S[1], "blocks": [S[1]], "new": false, "off": Vector2.ZERO, "src_arr": S, "src_i": 1}
	ed._drop = {"new": Vector2(40, 400)}
	ed._end_drag()
	check(ed.program.size() == 3 and BlockDefs.runnable(ed.program).is_empty(), "boucle detachee de l'evenement")
	# recoller toute la pile "sauter / avancer" sous l'evenement
	await frames(1)
	var loose: Dictionary = ed.program[1]
	ed._drag = {"block": loose["c"][0], "blocks": (loose["c"] as Array).slice(0), "new": false, "off": Vector2.ZERO, "src_arr": loose["c"], "src_i": 0}
	ed._drop = {"L": stack_list(ed, S), "index": 1}
	ed._end_drag()
	check(ed.program.size() == 2 and S.size() == 3 and BlockDefs.runnable(ed.program).size() == 2, "pile recollee sous l'evenement")
	# deplacer toute une pile
	var sx: float = ed.program[0]["x"]
	ed._drag = {"block": S[0], "blocks": S.slice(0), "new": false, "off": Vector2.ZERO, "src_arr": S, "src_i": 0}
	ed._drop = {"new": Vector2(sx + 100, 80)}
	ed._end_drag()
	check(ed.program.size() == 2 and float(ed.program[0]["x"]) == sx + 100, "pile deplacee")
	# programme pour la suite : repeter jusqu'a mur { avancer de 20 }
	var rep2 := BlockDefs.make("until", {"cond": {"w": "mur", "z": 0}})
	rep2["c"].append(BlockDefs.make("move", {"n": "20"}))
	ed.set_program([rep2])
	ed.program_changed.emit()
	scr._flush_program()
	scr.map_select.select(0)
	scr._on_test()
	await get_tree().create_timer(0.5).timeout
	var mid: int = net.active_sim_for(net.my_key)
	check(mid >= 0, "un test est lance (mid=%d)" % mid)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
		if mid >= 0 and net.sims.has(mid) and net.sims[mid]["res"] != null:
			break
	check(mid >= 0 and net.sims[mid]["res"] != null, "le test se termine avec un resultat")
	if mid >= 0 and net.sims[mid]["res"] != null:
		print("     ", net.sims[mid]["res"]["ranking"])
		var saved := SoloCampaign.new(net.my_name)
		check(saved.best_time("course_1") > 0.0 and saved.unlocked("course_2"), "victoire et niveau suivant sauvegardes")
		check(BlockDefs.count_blocks(BlockDefs.runnable(saved.program("course_1"))) > 0, "programme du niveau 1 sauvegarde")
		scr._advance_campaign()
		check(scr.map_select.selected == 1 and scr.arena.map_id == "course_2", "niveau suivant ouvert")
		scr.map_select.select(0)
		scr._select_map(0)
		check(BlockDefs.count_blocks(BlockDefs.runnable(ed.program)) > 0, "programme du niveau 1 retrouve")
	main._quit_to_menu()
	await frames(3)

	print("Maitre (heberge)")
	var err: int = net.host("prof", true)
	check(err == OK, "serveur ouvert")
	await frames(5)
	check(main.screen is MasterScreen, "ecran maitre affiche")
	# un eleve "virtuel" ajoute directement cote serveur
	net._students["lea"] = {"key": "lea", "name": "Léa", "peer": 999, "online": true, "group": "", "program": [rep.duplicate(true)], "ui": {"m": Vector2(300, 300), "ws": 0, "pal": 0, "drag": ""}}
	net._students["tom"] = {"key": "tom", "name": "Tom", "peer": 998, "online": true, "group": "", "program": [], "ui": {}}
	net.programs["lea"] = net._students["lea"]["program"]
	net.ui_states["lea"] = net._students["lea"]["ui"]
	net._room["dirty"] = true
	await get_tree().create_timer(0.5).timeout
	var ms: MasterScreen = main.screen
	check(ms.thumbs.size() == 2, "2 miniatures d'eleves")
	net.m_groups_auto(1)
	await get_tree().create_timer(0.5).timeout
	check(net.lobby["groups"].size() == 2, "groupes au hasard")
	net.m_create_matches({"map": "combat_1", "format": "groups", "groups": net.lobby["groups"].keys(),
		"pair_groups": true, "duration": 30, "prep": 0})
	await get_tree().create_timer(0.5).timeout
	var ids: Array = net.lobby["matches"].keys()
	check(ids.size() == 1 and net.lobby["matches"][ids[0]]["phase"] == "prep", "match cree en preparation")
	net.m_go(-1)
	await get_tree().create_timer(0.5).timeout
	check(net.lobby["matches"][ids[0]]["phase"] == "run", "GO : match lance")
	check(net.sims.has(ids[0]), "le maitre recoit la partie")
	ms._open_zoom("lea")
	await frames(5)
	check(ms.zoom_view != null, "vue agrandie d'un eleve")
	net.m_stop(-1)
	await get_tree().create_timer(0.5).timeout
	check(net.sims[ids[0]]["res"] != null, "arret : resultats")
	net.reset()
	await frames(2)
	print("TESTS UI: %s" % ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures else 0)
