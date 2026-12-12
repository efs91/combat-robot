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
	check(ed._lists.size() == 2, "zones de depot : racine + interieur de la boucle")
	# glisser-deposer simule : ajout d'un bloc "sauter" a la fin
	var jb := BlockDefs.make("jump")
	ed._drag = {"block": jb, "blocks": [jb], "new": true, "off": Vector2.ZERO}
	ed._drop = {"L": ed._lists.back(), "index": 1}
	ed._end_drag()
	check(ed.program.size() == 2 and ed.program[1]["t"] == "jump", "ajout par glisser-deposer")
	# deplacement du bloc "sauter" dans la boucle
	await frames(1)
	var inner: Dictionary = {}
	for L in ed._lists:
		if L["depth"] == 1:
			inner = L
	ed._drag = {"block": ed.program[1], "blocks": [ed.program[1]], "new": false, "off": Vector2.ZERO}
	ed._drop = {"L": inner, "index": 0}
	ed._end_drag()
	check(ed.program.size() == 1 and ed.program[0]["c"][0]["t"] == "jump", "imbrication dans la boucle")
	# suppression du dernier bloc de la boucle
	await frames(1)
	ed._drag = {"block": ed.program[0]["c"][1], "blocks": [ed.program[0]["c"][1]], "new": false, "off": Vector2.ZERO}
	ed._drop = {"delete": true}
	ed._end_drag()
	check(ed.program[0]["c"].size() == 1, "suppression")
	# sortir un bloc de la boucle (comme Scratch : il emporte ceux du dessous)
	await frames(1)
	ed.program[0]["c"].append(BlockDefs.make("move", {"n": "5"}))
	ed._render()
	await frames(1)
	var w_in: Control = ed._widgets[int(ed.program[0]["c"][0]["id"])]
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ed._on_block_gui(ev, int(ed.program[0]["c"][0]["id"]), w_in)
	ed._on_block_gui(ev.duplicate(), int(ed.program[0]["id"]), ed._widgets[int(ed.program[0]["id"])])
	check(ed._press["id"] == int(ed.program[0]["c"][0]["id"]), "clic sur un bloc interieur : c'est lui qui est pris")
	ed._begin_drag()
	check(ed._drag["blocks"].size() == 2, "il emporte le bloc du dessous")
	ed._drop = {"L": ed._lists.back(), "index": 1}
	ed._end_drag()
	check(ed.program.size() == 3 and ed.program[0]["c"].is_empty(), "blocs sortis de la boucle")
	ed.program = [ed.program[0]]
	ed.program[0]["c"].append(BlockDefs.make("move", {"n": "20"}))
	ed._render()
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
