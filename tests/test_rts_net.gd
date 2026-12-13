extends Node
## Partie de strategie de la classe (serveur + professeur + eleve dans le meme programme) :
##   godot --headless --path . res://tests/test_rts_net.tscn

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
	var net: Node = get_node("/root/Net")
	check(net.host("prof", true, false, "127.0.0.1") == OK, "serveur + professeur")
	await frames(3)
	var me: int = net.multiplayer.get_unique_id()
	net._use_room("")
	net._peers[me] = {"role": "master", "key": "", "room": ""}
	for k in ["lea", "tom"]:
		net._students[k] = {"key": k, "name": k.capitalize(), "peer": -5, "online": true, "group": "", "program": [], "ui": {}, "acc": ""}
	print("Creation par le professeur")
	net.m_rts_create({"students": ["lea", "tom"], "ais": 1, "ai_level": "facile", "size": "petite", "biome": "plaine",
		"start": 1, "pop_max": 100, "time_limit": 0, "control": "libre", "teams": "solo"})
	var rg: Dictionary = net._room.get("rts", {})
	check(not rg.is_empty() and rg["sim"].players.size() == 3, "partie creee : 2 eleves + 1 ordinateur")
	check(not net.rts.is_empty() and bool(net.rts["info"]["observer"]) and int(net.rts["info"]["pid"]) == -1, "le professeur recoit la partie (spectateur)")
	await frames(30)
	check(not (net.rts["view"] as Dictionary).is_empty(), "le professeur recoit la vue")
	check((net.rts["fog"] as PackedByteArray).size() == int(net.rts["info"]["n"]) * int(net.rts["info"]["n"]), "brouillard recu")
	var obs := RtsScreen.new()
	add_child(obs)
	await frames(2)
	obs.start_remote()
	await frames(10)
	check(obs.remote and obs.observer and obs.view.ents.size() > 10, "ecran du professeur : toute la carte")
	check(obs._g_cmd({"k": "stop", "ids": []}) != "", "le professeur ne donne pas d'ordres")
	obs._on_follow(1)
	await frames(15)
	check(int(net._room["rts"]["follow"][me]) == 0, "le professeur suit Lea")
	obs.queue_free()
	print("Eleve")
	net._peers[me] = {"role": "student", "key": "lea", "room": ""}
	net._students["lea"]["peer"] = me
	net._rts_send_start(me, 0)
	await frames(10)
	check(int(net.rts["info"]["pid"]) == 0 and not bool(net.rts["info"]["observer"]), "Lea recoit sa partie")
	var scr := RtsScreen.new()
	add_child(scr)
	await frames(2)
	scr.start_remote()
	await frames(10)
	var sim: RtsSim = net._room["rts"]["sim"]
	var vill: Array = []
	var tom_seen := false
	for e in scr.view.ents:
		if int(e[2]) == 0 and str(e[1]) == "villageois":
			vill = e
		if int(e[2]) == 1:
			tom_seen = true
	check(not vill.is_empty(), "Lea voit son villageois")
	check(not tom_seen, "brouillard : Lea ne voit pas Tom")
	scr._on_click(Vector2(float(vill[3]), float(vill[4])), false, false)
	var t0 := Time.get_ticks_msec()
	while int(net.rts["detail"].get("id", 0)) != int(vill[0]) and Time.get_ticks_msec() - t0 < 3000:
		await frames(1)
	check(int(net.rts["detail"].get("id", 0)) == int(vill[0]), "details de la selection envoyes par le serveur")
	var tree: Array = []
	var bd := INF
	for e in scr.view.ents:
		if str(e[1]) == "arbre":
			var d := Vector2(float(e[3]), float(e[4])).distance_to(Vector2(float(vill[3]), float(vill[4])))
			if d < bd:
				bd = d
				tree = e
	check(not tree.is_empty(), "les ressources sont envoyees")
	if not tree.is_empty():
		scr._on_right(Vector2(float(tree[3]), float(tree[4])), false)
		await frames(3)
		check(str(sim.ents[int(vill[0])].task.get("k", "")) == "gather", "clic droit : l'ordre arrive au serveur")
	scr._open_program_for_sel()
	await frames(2)
	scr.editor.set_program(BlockDefs.sanitize([BlockDefs.make_stack([BlockDefs.make("ev_created"),
		BlockDefs.make("gather", {"rs": "bois"})], 20, 20)]))
	scr._apply_program()
	await frames(3)
	check(not sim.vm.get_program(0, "family", "villageois").is_empty(), "programme envoye au serveur")
	scr._dbg_toggle()
	await frames(2)
	check(bool(sim.pl(0)["debug"]["paused"]), "pause des programmes sur le serveur")
	scr._dbg_toggle()
	await frames(10)
	check(not (net.rts["progs"] as Dictionary).is_empty(), "programmes renvoyes par le serveur")
	print("Fin")
	net._peers[me] = {"role": "master", "key": "", "room": ""}
	net.m_rts_ctl("stop", 0.0)
	await frames(5)
	check(net.rts.is_empty() and net._room.get("rts", {}).is_empty(), "le professeur arrete la partie")
	check(not is_instance_valid(scr) or scr.is_queued_for_deletion() or not scr.remote, "l'ecran de l'eleve se ferme")
	net.reset()
	await frames(2)
	print("TESTS RTS RESEAU: " + ("OK" if failures == 0 else "%d ECHEC(S)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
